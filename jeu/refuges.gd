# Refuges souterrains (1.88.0) : avec une pelle, des branches et de la corde, on creuse une pièce SOUS le sol.
# Une trappe de bois reste au ras du sol (on la pose à 1 m devant soi) ; E dessus descend l'échelle, E près de
# l'échelle remonte. La pièce (3 m × 4 m, 2,3 m sous plafond) est une boîte fermée à REFUGE_PROFOND sous le sol de la
# trappe : la collision du sol est à une face (comme les tunnels, 1.86.0), on est dessous sans rien percer. Elle porte
# une paillasse (on y dort), sa dalle de plafond est sur la couche 1 (precipitations.abrite : à l'abri), et l'obscurité
# y est réelle : `sous_terre` (0 dehors, 1 bien enterré) baisse la lumière ambiante (monde/ciel.gd) et coupe la pluie.
# `sous_terre` vaut aussi dans les tunnels d'OpenStreetMap (1.86.0) : plus on est sous le relief, plus il fait noir.
# Les refuges sont gardés dans la sauvegarde ([monde] refuges). Pas de limite de durée : c'est de la terre creusée.
extends Node3D

const GEO := preload("res://noyau/geo.gd")                # mètres ↔ latitude / longitude
const CHARTE := preload("res://interface/charte.gd")      # couleurs (bois, béton de tunnel, bitume)

## Profondeur (m) du plancher de la pièce sous le sol de la trappe.
const PROFOND := 4.0
## Dimensions intérieures (m) : largeur (x), longueur (z, devant la trappe), hauteur.
const LARGEUR := 3.0
const LONGUEUR := 4.0
const HAUTEUR := 2.3
## Épaisseur (m) des murs, du plancher et de la dalle de plafond.
const EPAISSEUR := 0.4
## Début de la pièce le long de z (m) : un peu derrière la trappe, où se dresse l'échelle.
const DEBUT := -0.5
## Écart de sol toléré (m) sur l'emprise de la pièce (sinon elle sortirait de terre ou serait trop enterrée).
const PENTE_MAX := 0.8
## Altitude minimale (m) du sol de la trappe : plus bas, la nappe d'eau suinte dans la pièce.
const ALTITUDE_MIN := 3.0
## Distance (m) à la trappe ou à l'échelle pour qu'E serve.
const PORTEE := 1.8
## Distance (m) minimale entre deux refuges.
const ECART := 8.0
## Profondeur (m) sous le sol : au-dessus de DEBUT_NOIR on y voit comme dehors, au-delà de FIN_NOIR c'est noir.
const DEBUT_NOIR := 0.8
const FIN_NOIR := 2.4
## Part de la lumière ambiante qui reste dans le noir complet (le reste vient des torches).
const RESTE_LUMIERE := 0.08

## Refuges : [latitude, longitude, hauteur du sol à la trappe (m), angle (rad, vers le fond), instant de creusement (s, UTC)].
var refuges: Array = []
## Texte de l'indice à l'écran (vide : rien à proposer ici).
var indice := ""
## 0 dehors, 1 bien enterré : lu par le ciel (lumière) et les précipitations.
var sous_terre := 0.0

var _monde: Node                                          # le nœud Monde
var _joueur: CharacterBody3D                              # le personnage
var _noeuds: Array[Node3D] = []                           # dessin et collision de chaque refuge (même ordre)
var _origine := Vector2.INF                               # origine du monde lors du dernier placement (téléportation)


func _ready() -> void:
	_monde = get_parent()
	_joueur = _monde.get_node("Joueur")
	_monde.get_node("Interface/Console").ajouter("refuge",
		"refuge : refuges creusés ; refuge creuser : en creuse un devant toi sans matériaux (essai) ; refuge oublier : les rebouche tous ; refuge profondeur : obscurité ici", _cmd_refuge)


# ---------------------------------------------------------------- logique pure

## Obscurité (0 à 1) à cette profondeur sous le sol (m ; négative ou nulle : dehors).
static func obscurite(profondeur: float) -> float:
	return smoothstep(DEBUT_NOIR, FIN_NOIR, profondeur)


## Facteur de la lumière ambiante pour une obscurité donnée.
static func lumiere(noir: float) -> float:
	return lerpf(1.0, RESTE_LUMIERE, noir)


## Altitude du plancher de la pièce pour un sol de hauteur h à la trappe.
static func plancher(h: float) -> float:
	return h - PROFOND


## Vrai si le sol d'un point de l'emprise reste assez haut au-dessus de la dalle du plafond (sinon la pièce sortirait de terre).
static func enterre(h_sol: float, h_trappe: float) -> bool:
	return absf(h_sol - h_trappe) <= PENTE_MAX


# ---------------------------------------------------------------- construction

# Trappe (au sol), direction vers le fond de la pièce (devant le personnage, à plat).
func _centre() -> Array:
	var dir := -_joueur.global_transform.basis.z
	dir.y = 0.0
	dir = dir.normalized()
	var p := _joueur.global_position + dir * 1.0
	p.y = float(_monde.get_node("Sol").altitude.hauteur(p.x, p.z))
	return [p, dir]


## Message de refus si on ne peut pas creuser ici (vide : on peut).
func peut_creuser() -> String:
	if _joueur.nage or _joueur.vol:
		return "On ne creuse pas dans l'eau ni en l'air."
	if _joueur.global_position.y < float(_monde.get_node("Sol").altitude.hauteur(_joueur.global_position.x, _joueur.global_position.z)) - 0.5:
		return "Pas de refuge dans un refuge : remonte d'abord."
	var c := _centre()
	var p: Vector3 = c[0]
	var dir: Vector3 = c[1]
	if p.y < ALTITUDE_MIN:
		return "Le sol est trop près de la mer : la pièce se remplirait d'eau."
	var sol := _monde.get_node("Sol")
	var droite := Vector3(dir.z, 0.0, -dir.x)
	for dz: float in [DEBUT, LONGUEUR + DEBUT]:
		for dx: float in [-LARGEUR * 0.5, 0.0, LARGEUR * 0.5]:
			var q := p + dir * dz + droite * dx
			var h := float(sol.altitude.hauteur(q.x, q.z))
			if not enterre(h, p.y):
				return "Le sol est trop en pente ici pour un refuge."
	var autre := _plus_proche(p)
	if not autre.is_empty() and float(autre["distance"]) < ECART:
		return "Il y a déjà un refuge tout près."
	return ""


## Creuse un refuge devant le personnage ; rend le message.
func creuser() -> String:
	var c := _centre()
	var p: Vector3 = c[0]
	var dir: Vector3 = c[1]
	var ll := GEO.lat_lon(p.x, p.z)
	refuges.append([ll.x, ll.y, p.y, atan2(dir.x, dir.z), _maintenant()])
	_noeuds.append(_construire_noeud())
	_placer(refuges.size() - 1)
	var couchages := _monde.get_node_or_null("Couchages")   # une paillasse au fond (on peut y dormir)
	if couchages != null:
		var fond := p + dir * (DEBUT + LONGUEUR - 0.9)
		fond.y = plancher(p.y)
		couchages.call("poser_en", "paillasse", fond, atan2(dir.x, dir.z))
	_monde.get_node("Precipitations").refaire_carte()
	return "Tu creuses un refuge sous le sol. Sa trappe est devant toi : E pour descendre."


# Position du monde d'un point local (x : à droite de la trappe, y : hauteur relative à son sol, z : vers le fond).
func _monde_de(k: int, local: Vector3) -> Vector3:
	var a: Array = refuges[k]
	var q := GEO.xz(float(a[0]), float(a[1]))
	return Vector3(q.x, float(a[2]), q.y) + Basis(Vector3.UP, float(a[3])) * local


# Refuge le plus proche d'un point du monde : {numero, distance (à plat)} ; vide si aucun.
func _plus_proche(p: Vector3) -> Dictionary:
	var r := {}
	var meilleur := INF
	for k: int in refuges.size():
		var a: Array = refuges[k]
		var q := GEO.xz(float(a[0]), float(a[1]))
		var d := Vector2(q.x - p.x, q.y - p.z).length()
		if d < meilleur:
			meilleur = d
			r = {"numero": k, "distance": d}
	return r


# Dessin et collision d'un refuge (origine : la trappe, au ras du sol ; +z local vers le fond de la pièce).
func _construire_noeud() -> Node3D:
	var n := Node3D.new()
	add_child(n)
	var corps := StaticBody3D.new()                       # couche 1 : murs, toits, planchers
	corps.collision_layer = 1
	corps.collision_mask = 0
	n.add_child(corps)
	var z0 := DEBUT
	var z1 := DEBUT + LONGUEUR
	var bas := -PROFOND
	var haut := bas + HAUTEUR
	var demi := LARGEUR * 0.5
	var long_tot := LONGUEUR + EPAISSEUR * 2.0
	var large_tot := LARGEUR + EPAISSEUR * 2.0
	var milieu_z := (z0 + z1) * 0.5
	# Plancher, dalle de plafond, quatre murs.
	_bloc(n, corps, Vector3(large_tot, EPAISSEUR, long_tot), Vector3(0.0, bas - EPAISSEUR * 0.5, milieu_z), CHARTE.TUNNEL_SOL)
	_bloc(n, corps, Vector3(large_tot, EPAISSEUR, long_tot), Vector3(0.0, haut + EPAISSEUR * 0.5, milieu_z), CHARTE.TUNNEL_TOIT)
	var milieu_y := (bas + haut) * 0.5
	for cote: float in [-1.0, 1.0]:
		_bloc(n, corps, Vector3(EPAISSEUR, HAUTEUR, long_tot), Vector3(cote * (demi + EPAISSEUR * 0.5), milieu_y, milieu_z), CHARTE.TUNNEL_MUR)
	_bloc(n, corps, Vector3(LARGEUR, HAUTEUR, EPAISSEUR), Vector3(0.0, milieu_y, z0 - EPAISSEUR * 0.5), CHARTE.TUNNEL_MUR)
	_bloc(n, corps, Vector3(LARGEUR, HAUTEUR, EPAISSEUR), Vector3(0.0, milieu_y, z1 + EPAISSEUR * 0.5), CHARTE.TUNNEL_MUR)
	# Échelle contre le mur de la trappe : deux montants et des barreaux, de la pièce jusqu'au ras du sol.
	var long_echelle := PROFOND - 0.1
	for cote: float in [-0.3, 0.3]:
		_decor(n, Vector3(0.07, long_echelle, 0.07), Vector3(cote, -PROFOND + long_echelle * 0.5, z0 + 0.12), CHARTE.ABRI_BOIS)
	for i in 10:
		_decor(n, Vector3(0.66, 0.05, 0.05), Vector3(0.0, -PROFOND + 0.4 + float(i) * (long_echelle - 0.5) / 9.0, z0 + 0.12), CHARTE.ABRI_BOIS)
	# Trappe de bois à plat, au ras du sol (sans collision : on marche dessus), et un petit tas de terre autour.
	_decor(n, Vector3(1.0, 0.1, 1.0), Vector3(0.0, 0.05, 0.0), CHARTE.ABRI_BOIS)
	_decor(n, Vector3(1.1, 0.04, 0.1), Vector3(0.0, 0.12, 0.0), CHARTE.ABRI_TOIT)
	return n


# Une boîte pleine avec sa collision.
func _bloc(n: Node3D, corps: StaticBody3D, taille: Vector3, place: Vector3, couleur: Color) -> void:
	_decor(n, taille, place, couleur)
	var forme := CollisionShape3D.new()
	var boite := BoxShape3D.new()
	boite.size = taille
	forme.shape = boite
	forme.position = place
	corps.add_child(forme)


# Une boîte de couleur unie, sans collision.
static func _decor(n: Node3D, taille: Vector3, place: Vector3, couleur: Color) -> void:
	var mi := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = taille
	mi.mesh = b
	mi.position = place
	var m := StandardMaterial3D.new()
	m.albedo_color = couleur
	mi.material_override = m
	n.add_child(mi)


# Place le dessin du refuge k.
func _placer(k: int) -> void:
	var a: Array = refuges[k]
	var p := GEO.xz(float(a[0]), float(a[1]))
	_noeuds[k].global_transform = Transform3D(Basis(Vector3.UP, float(a[3])), Vector3(p.x, float(a[2]), p.y))


## Replace tous les refuges (téléportation : l'origine du monde a changé).
func replacer() -> void:
	for k: int in _noeuds.size():
		_placer(k)


# ---------------------------------------------------------------- vie du refuge

func _process(delta: float) -> void:
	while _noeuds.size() < refuges.size():               # refuges relus de la sauvegarde
		_noeuds.append(_construire_noeud())
		_placer(_noeuds.size() - 1)
	if GEO.origine != _origine:
		_origine = GEO.origine
		replacer()
	# Obscurité : profondeur du personnage sous le relief (lissée : on s'habitue au noir).
	var cible := 0.0
	var sol := _monde.get_node("Sol")
	if not _joueur.gele and not _joueur.vol:
		cible = obscurite(float(sol.altitude.hauteur(_joueur.global_position.x, _joueur.global_position.z)) - _joueur.global_position.y - 1.6)
	sous_terre = lerpf(sous_terre, cible, clampf(delta * 4.0, 0.0, 1.0))
	indice = _chercher()


# Indice de E : descendre à la trappe, remonter à l'échelle (vide : rien).
func _chercher() -> String:
	if _joueur.gele or _joueur.vol or _joueur.nage or not _joueur.commandes_actives or refuges.is_empty():
		return ""
	var p := _joueur.global_position
	for k: int in refuges.size():
		var haut := _monde_de(k, Vector3.ZERO)
		var pied := _monde_de(k, Vector3(0.0, -PROFOND, DEBUT + 0.5))
		if Vector2(haut.x - p.x, haut.z - p.z).length() < PORTEE and absf(p.y - haut.y) < 1.5:
			return "E : descendre dans le refuge"
		if Vector2(pied.x - p.x, pied.z - p.z).length() < PORTEE and absf(p.y - pied.y) < 2.0:
			return "E : remonter à l'air libre"
	return ""


func _unhandled_input(event: InputEvent) -> void:
	if not event.is_action_pressed("activer") or event.is_echo() or not _joueur.commandes_actives:
		return
	if indice == "":
		return
	var descend := indice.begins_with("E : descendre")
	var p := _joueur.global_position
	for k: int in refuges.size():
		var haut := _monde_de(k, Vector3.ZERO)
		var pied := _monde_de(k, Vector3(0.0, -PROFOND, DEBUT + 0.5))
		var ref := haut if descend else pied
		if Vector2(ref.x - p.x, ref.z - p.z).length() >= PORTEE:
			continue
		var cible := _monde_de(k, Vector3(0.0, -PROFOND + 0.1, 1.0)) if descend else _sortie(k)
		_joueur.global_position = cible
		_joueur.velocity = Vector3.ZERO
		get_viewport().set_input_as_handled()
		return


# Où l'on sort : à côté de la trappe, côté de l'entrée, posé sur le sol réel.
func _sortie(k: int) -> Vector3:
	var q := _monde_de(k, Vector3(0.0, 0.0, -1.2))
	q.y = float(_monde.get_node("Sol").altitude.hauteur(q.x, q.z)) + 0.15
	return q


# Instant du jeu (s, UTC).
func _maintenant() -> float:
	return float(_monde.get_node("Temps").maintenant())


## Refuges à sauvegarder.
func pour_sauvegarde() -> Array:
	return refuges.duplicate(true)


## Refuges relus à la sauvegarde (dessinés à l'image suivante).
func reprendre(a: Array) -> void:
	for n: Node3D in _noeuds:
		n.queue_free()
	_noeuds.clear()
	refuges = []
	for e: Variant in a:
		if e is Array and (e as Array).size() == 5:
			refuges.append((e as Array).duplicate())


# Commande « refuge ».
func _cmd_refuge(m: PackedStringArray) -> String:
	if m.size() == 1 and m[0] == "creuser":
		var refus := peut_creuser()
		return refus if refus != "" else creuser()
	if m.size() == 1 and m[0] == "oublier":
		reprendre([])
		return "Refuges rebouchés (les paillasses restent)."
	if m.size() == 1 and m[0] == "profondeur":
		return "Obscurité ici : %.2f (lumière ambiante ×%.2f)" % [sous_terre, lumiere(sous_terre)]
	var p := _joueur.global_position
	var lignes: Array[String] = []
	for a: Array in refuges:
		var q := GEO.xz(float(a[0]), float(a[1]))
		lignes.append("à %.0f m" % Vector2(q.x - p.x, q.y - p.z).length())
	return "%d refuges : %s" % [refuges.size(), "; ".join(lignes) if not lignes.is_empty() else "aucun"]
