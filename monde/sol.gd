# Sol du monde en greybox : des morceaux carrés de 256 m construits autour du joueur.
# Près du joueur (3 × 3 morceaux) : 65 × 65 points (4 m) avec collision ; plus loin : 17 × 17 points (16 m).
# Chaque morceau attend ses tuiles d'altitude réelles (15 s au plus) ; construit avec le relief
# de secours, il est refait dès que ses tuiles arrivent. Une « jupe » de 10 m pend sous les bords
# pour cacher les fentes entre un morceau fin et un morceau grossier.
extends Node3D

const ALTITUDE := preload("res://noyau/altitude.gd")      # calcul de l'altitude
const RELIEF := preload("res://noyau/relief.gd")          # relief de secours (ETOPO)
const TAILLE := 256.0                                     # côté d'un morceau (m)
const POINTS_FIN := 65                                    # points par côté, morceaux proches
const POINTS_GROSSIER := 17                               # points par côté, morceaux lointains
const RAYON_FIN := 1                                      # morceaux fins : jusqu'à 1 morceau du joueur
const RAYON := 7                                          # morceaux affichés : jusqu'à 7 (≈ 1,8 km)
const JUPE := 10.0                                        # hauteur de la jupe des morceaux fins (m)
const JUPE_LOIN := 80.0                                   # jupe des morceaux grossiers : cache la marche avec l'horizon
const ATTENTE_MAX := 15.0                                 # secondes d'attente des tuiles avant le secours
const BUDGET_MS := 6                                      # temps de construction par image (ms)

## Calcul de l'altitude (altitude.gd), partagé avec le reste du jeu (monde.gd, joueur).
var altitude
## Le nœud qu'on suit (le joueur).
var cible: Node3D

var _morceaux := {}                                       # Vector2i → {noeud, fin, complet}
var _attente := {}                                        # Vector2i → instant (s) de la 1re demande de tuiles
var _materiau: ShaderMaterial                             # matière grise quadrillée, commune
var _revoir := 0.0                                        # minuterie : on regarde si des tuiles sont arrivées


func _ready() -> void:
	var relief := RELIEF.new()                            # relief mondial de secours
	if not relief.charger("res://donnees/relief.bin"):   # absent : altitude.gd fera une plaine
		push_warning("Relief de secours introuvable (donnees/relief.bin)")
	altitude = ALTITUDE.new(relief, 7, get_parent().get_node_or_null("Tuiles"))
	_materiau = ShaderMaterial.new()                      # une seule matière pour tous les morceaux
	_materiau.shader = preload("res://monde/grille.gdshader")


## Efface tout (téléportation) : les morceaux seront reconstruits autour de la nouvelle origine.
func vider() -> void:
	for cle: Vector2i in _morceaux:
		(_morceaux[cle]["noeud"] as Node).queue_free()    # retire le morceau de la scène
	_morceaux.clear()
	_attente.clear()


## Vrai quand le morceau sous ce point est construit (on peut y poser le joueur).
func pret_en(x: float, z: float) -> bool:
	return _morceaux.has(_cle_de(x, z))


## Altitude du sol en un point (mètres).
func hauteur(x: float, z: float) -> float:
	return altitude.hauteur(x, z)


## Carré couvert par les morceaux autour du joueur (l'horizon lointain ne se dessine pas dedans).
func zone_proche() -> Rect2:
	if cible == null:
		return Rect2()
	var c := _cle_de(cible.position.x, cible.position.z)  # morceau du joueur
	return Rect2((c.x - RAYON) * TAILLE, (c.y - RAYON) * TAILLE, (2 * RAYON + 1) * TAILLE, (2 * RAYON + 1) * TAILLE)


## Nombre de morceaux construits et voulus (écran de chargement, mesures).
func avancement() -> Vector2i:
	return Vector2i(_morceaux.size(), (2 * RAYON + 1) * (2 * RAYON + 1))


# Numéro du morceau qui contient un point.
func _cle_de(x: float, z: float) -> Vector2i:
	return Vector2i(floori(x / TAILLE), floori(z / TAILLE))


func _process(delta: float) -> void:
	if cible == null:
		return
	var centre := _cle_de(cible.position.x, cible.position.z)   # morceau du joueur
	# 1. On retire les morceaux trop loin.
	for cle: Vector2i in _morceaux.keys():
		if maxi(absi(cle.x - centre.x), absi(cle.y - centre.y)) > RAYON + 1:   # 1 de marge : pas d'aller-retour
			(_morceaux[cle]["noeud"] as Node).queue_free()
			_morceaux.erase(cle)
	# 2. Liste des morceaux à (re)construire, les plus proches d'abord.
	_revoir -= delta
	var regarder_tuiles := _revoir <= 0.0                 # toutes les 2 s : des tuiles arrivées ?
	if regarder_tuiles:
		_revoir = 2.0
	var a_faire: Array[Vector2i] = []
	for dz in range(-RAYON, RAYON + 1):
		for dx in range(-RAYON, RAYON + 1):
			var cle := centre + Vector2i(dx, dz)
			var fin := maxi(absi(dx), absi(dz)) <= RAYON_FIN
			if not _morceaux.has(cle) or _morceaux[cle]["fin"] != fin:
				a_faire.append(cle)                       # absent, ou finesse à changer
			elif regarder_tuiles and not _morceaux[cle]["complet"] and _etat_tuiles(cle) == 1:
				a_faire.append(cle)                       # fait avec le secours, tuiles enfin là
	a_faire.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		return (a - centre).length_squared() < (b - centre).length_squared())
	# 3. On construit dans le temps permis.
	var debut := Time.get_ticks_msec()
	for cle in a_faire:
		if Time.get_ticks_msec() - debut > BUDGET_MS:
			break                                         # la suite à l'image d'après
		var etat := _etat_tuiles(cle)
		if etat == 0:                                     # tuiles demandées, pas encore là
			var t0: float = _attente.get_or_add(cle, Time.get_ticks_msec() / 1000.0)
			if Time.get_ticks_msec() / 1000.0 - t0 < ATTENTE_MAX:
				continue                                  # on patiente encore
		var fin := maxi(absi(cle.x - centre.x), absi(cle.y - centre.y)) <= RAYON_FIN
		_construire(cle, fin, etat == 1)


# État des tuiles aux 4 coins du morceau : 1 = toutes prêtes, 0 = au moins une attendue, 2 = secours.
func _etat_tuiles(cle: Vector2i) -> int:
	var resultat := 1
	for coin: Vector2 in [Vector2(0, 0), Vector2(1, 0), Vector2(0, 1), Vector2(1, 1)]:
		var e: int = altitude.etat((cle.x + coin.x) * TAILLE, (cle.y + coin.y) * TAILLE)
		if e == 0:
			return 0                                      # une tuile attendue : on attend
		if e == 2:
			resultat = 2                                  # une tuile manquante : secours
	return resultat


# Construit (ou refait) un morceau : maillage, matière, collision s'il est fin.
func _construire(cle: Vector2i, fin: bool, complet: bool) -> void:
	var n := POINTS_FIN if fin else POINTS_GROSSIER       # points par côté
	var pas := TAILLE / (n - 1)                           # écart entre deux points (m)
	var x0 := cle.x * TAILLE                              # coin nord-ouest du morceau
	var z0 := cle.y * TAILLE
	var m := n + 2                                        # une rangée de plus autour, pour les normales
	var h := PackedFloat32Array()
	h.resize(m * m)
	for j in m:
		for i in m:
			h[j * m + i] = altitude.hauteur(x0 + (i - 1) * pas, z0 + (j - 1) * pas)
	var sommets := PackedVector3Array()                   # positions des points (repère du morceau)
	var normales := PackedVector3Array()                  # orientation du sol en chaque point
	var indices := PackedInt32Array()                     # triangles (3 numéros de points chacun)
	for j in n:
		for i in n:
			var c := (j + 1) * m + (i + 1)                # le point dans la grille élargie
			sommets.append(Vector3(i * pas, h[c], j * pas))
			normales.append(Vector3(h[c - 1] - h[c + 1], 2.0 * pas, h[c - m] - h[c + m]).normalized())
	for j in n - 1:
		for i in n - 1:
			var a := j * n + i                            # coin nord-ouest de la case
			indices.append_array([a, a + 1, a + n, a + 1, a + n + 1, a + n])   # deux triangles (sens horaire vu du ciel)
	# Jupe : chaque point du bord est recopié 10 m plus bas, et relié à sa copie.
	var nord := PackedInt32Array()                        # numéros des points de chaque bord, dans l'ordre
	var sud := PackedInt32Array()
	var ouest := PackedInt32Array()
	var est := PackedInt32Array()
	for k in n:
		nord.append(k)
		sud.append((n - 1) * n + k)
		ouest.append(k * n)
		est.append(k * n + n - 1)
	var bords: Array[PackedInt32Array] = [nord, sud, ouest, est]
	for bord in bords:
		var premier := sommets.size()                     # numéro de la 1re copie
		for k in bord:
			sommets.append(sommets[k] - Vector3(0.0, JUPE if fin else JUPE_LOIN, 0.0))
			normales.append(normales[k])
		for k in n - 1:
			var haut := bord[k]
			var bas := premier + k
			indices.append_array([haut, bord[k + 1], bas, bord[k + 1], bas + 1, bas])
	var tableaux := []
	tableaux.resize(Mesh.ARRAY_MAX)
	tableaux[Mesh.ARRAY_VERTEX] = sommets
	tableaux[Mesh.ARRAY_NORMAL] = normales
	tableaux[Mesh.ARRAY_INDEX] = indices
	var maillage := ArrayMesh.new()
	maillage.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, tableaux)
	var noeud := MeshInstance3D.new()                     # le morceau dans la scène
	noeud.mesh = maillage
	noeud.material_override = _materiau
	noeud.position = Vector3(x0, 0.0, z0)
	noeud.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if fin else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if fin:                                               # collision : seulement près du joueur
		var corps := StaticBody3D.new()
		var forme := CollisionShape3D.new()
		forme.shape = maillage.create_trimesh_shape()     # la forme exacte du maillage
		corps.add_child(forme)
		noeud.add_child(corps)
	if _morceaux.has(cle):                                # remplace l'ancienne version
		(_morceaux[cle]["noeud"] as Node).queue_free()
	add_child(noeud)
	_morceaux[cle] = {"noeud": noeud, "fin": fin, "complet": complet}
	_attente.erase(cle)
