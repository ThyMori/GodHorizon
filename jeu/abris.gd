# Abris de fortune (1.57.0) : construits depuis le sac (jeu/fabrication.gd, 8 branches + 2 cordes), posés devant
# le personnage, ouverts vers lui. Un appentis de branches : deux poteaux à l'avant, une perche, un toit de
# branches en pente jusqu'au sol à l'arrière. Le toit a une collision (couche 1, comme les toits des bâtiments) :
# sous l'avant de l'abri on est « à l'abri » (precipitations.abrite) : la pluie ne mouille plus, on peut y
# dormir (E), il compte comme refuge et protège le feu. On tient debout sous l'avant ; accroupi (C), on va au fond.
# Un abri tient DUREE (temps réel, même jeu fermé), puis tombe. Gardés dans la sauvegarde ([monde] abris).
extends Node3D

const GEO := preload("res://noyau/geo.gd")                # mètres ↔ latitude / longitude
const CHARTE := preload("res://interface/charte.gd")      # couleurs du bois et des branchages

## Durée d'un abri (s, temps réel) : la nature reprend vite ses droits.
const DUREE := 14.0 * 86400.0
## Distance (m) entre le personnage et l'avant de l'abri.
const DEVANT := 0.8
## Dimensions (m) : largeur, profondeur, hauteur à l'avant, hauteur à l'arrière.
const LARGEUR := 2.6
const PROFONDEUR := 2.4
const HAUT_AVANT := 2.6
const HAUT_ARRIERE := 0.2
## Pente du sol au-delà de laquelle on ne construit pas (m de différence sur la profondeur).
const PENTE_MAX := 0.8

## Abris : [latitude, longitude, hauteur du sol (m), angle (rad, vers l'arrière), instant de construction (s, UTC)].
var abris: Array = []

var _monde: Node                                          # le nœud Monde
var _joueur: CharacterBody3D                              # le personnage
var _noeuds: Array[Node3D] = []                           # dessin et collision de chaque abri (même ordre)
var _origine := Vector2.INF                               # origine du monde lors du dernier placement (téléportation)


func _ready() -> void:
	_monde = get_parent()
	_joueur = _monde.get_node("Joueur")
	_monde.get_node("Interface/Console").ajouter("abris",
		"abris : abris de fortune et leur âge ; abris construire : en construit un devant toi sans matériaux (essai) ; abris oublier : les retire tous", _cmd_abris)


## Logique pure : vrai si un abri construit à « debut » tient encore à cet instant.
static func debout(debut: float, instant: float) -> bool:
	return instant - debut < DUREE and instant >= debut - 60.0


## Message de refus si on ne peut pas construire ici (vide : on peut).
func peut_construire() -> String:
	if _joueur.nage or _joueur.vol:
		return "Pas d'abri dans l'eau ni en l'air."
	var c := _centre()
	var sol := _monde.get_node("Sol")
	var avant := c[0] as Vector3
	var arriere := avant + (c[1] as Vector3) * PROFONDEUR
	if absf(float(sol.altitude.hauteur(arriere.x, arriere.z)) - avant.y) > PENTE_MAX:
		return "Le sol est trop en pente ici pour un abri."
	return ""


## Construit un abri devant le personnage ; rend le message.
func construire() -> String:
	var c := _centre()
	var avant: Vector3 = c[0]
	var dir: Vector3 = c[1]
	var ll := GEO.lat_lon(avant.x, avant.z)
	abris.append([ll.x, ll.y, avant.y, atan2(dir.x, dir.z), _maintenant()])
	_noeuds.append(_construire_noeud())
	_placer(abris.size() - 1)
	_monde.get_node("Precipitations").refaire_carte()   # la pluie s'arrêtera sous son toit
	var couchages := _monde.get_node_or_null("Couchages")   # (1.66.0) une paillasse au fond : on peut y dormir
	if couchages != null:
		var fond := avant + dir * 1.3
		fond.y = float(_monde.get_node("Sol").altitude.hauteur(fond.x, fond.z))
		couchages.call("poser_en", "paillasse", fond, atan2(dir.x, dir.z))
	return "Tu construis un abri de fortune avec sa paillasse (il tiendra %d jours)." % int(DUREE / 86400.0)


# Avant de l'abri (au sol) et direction vers son fond (devant le personnage, à plat).
func _centre() -> Array:
	var dir := -_joueur.global_transform.basis.z
	dir.y = 0.0
	dir = dir.normalized()
	var p := _joueur.global_position + dir * DEVANT
	p.y = float(_monde.get_node("Sol").altitude.hauteur(p.x, p.z))
	return [p, dir]


func _process(_delta: float) -> void:
	var instant := _maintenant()
	for k: int in range(abris.size() - 1, -1, -1):
		var a: Array = abris[k]
		if not debout(float(a[4]), instant):
			abris.remove_at(k)                            # l'abri est tombé
			if k < _noeuds.size():
				_noeuds[k].queue_free()
				_noeuds.remove_at(k)
	while _noeuds.size() < abris.size():                 # abris relus de la sauvegarde
		_noeuds.append(_construire_noeud())
		_placer(_noeuds.size() - 1)
	if GEO.origine != _origine:                           # téléportation : l'origine a changé, on replace tout
		_origine = GEO.origine
		replacer()


## Replace tous les abris (téléportation : l'origine du monde a changé).
func replacer() -> void:
	for k: int in _noeuds.size():
		_placer(k)


# Place le dessin de l'abri k (son origine : milieu de l'avant, au sol ; il regarde vers +z local = le fond).
func _placer(k: int) -> void:
	var a: Array = abris[k]
	var p := GEO.xz(float(a[0]), float(a[1]))
	_noeuds[k].global_transform = Transform3D(Basis(Vector3.UP, float(a[3])), Vector3(p.x, float(a[2]), p.y))


# Dessin et collision d'un abri : poteaux, perche, toit de branchages, quelques branches posées dessus.
func _construire_noeud() -> Node3D:
	var n := Node3D.new()
	add_child(n)
	var bois := _matiere(CHARTE.ABRI_BOIS)
	var feuillage := _matiere(CHARTE.ABRI_TOIT)
	for cote: float in [-1.0, 1.0]:                       # deux poteaux à l'avant
		_boite(n, Vector3(0.09, HAUT_AVANT, 0.09), Transform3D(Basis(), Vector3(cote * (LARGEUR * 0.5 - 0.1), HAUT_AVANT * 0.5, 0.05)), bois)
	_boite(n, Vector3(LARGEUR + 0.3, 0.08, 0.08), Transform3D(Basis(), Vector3(0.0, HAUT_AVANT, 0.05)), bois)   # perche
	var chute := HAUT_AVANT - HAUT_ARRIERE
	var longueur := sqrt(chute * chute + PROFONDEUR * PROFONDEUR)
	var angle := atan2(chute, PROFONDEUR)                 # pente du toit
	var milieu := Vector3(0.0, (HAUT_AVANT + HAUT_ARRIERE) * 0.5, PROFONDEUR * 0.5)
	var base := Basis(Vector3.RIGHT, angle)               # le toit descend vers le fond (+z)
	_boite(n, Vector3(LARGEUR, 0.06, longueur), Transform3D(base, milieu), feuillage)   # toit de branchages
	for i in 6:                                           # branches posées sur le toit
		var x := lerpf(-LARGEUR * 0.45, LARGEUR * 0.45, float(i) / 5.0)
		_boite(n, Vector3(0.06, 0.06, longueur + 0.3), Transform3D(base, milieu + base * Vector3(x, 0.05, 0.0)), bois)
	var corps := StaticBody3D.new()                       # collision du toit seulement (couche 1 : toits, murs)
	corps.collision_layer = 1
	corps.collision_mask = 0
	var forme := CollisionShape3D.new()
	var plaque := BoxShape3D.new()
	plaque.size = Vector3(LARGEUR, 0.1, longueur)
	forme.shape = plaque
	forme.transform = Transform3D(base, milieu)
	corps.add_child(forme)
	n.add_child(corps)
	return n


# Une boîte (forme simple) dans le dessin d'un abri.
static func _boite(parent: Node3D, taille: Vector3, t: Transform3D, m: StandardMaterial3D) -> void:
	var mi := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = taille
	mi.mesh = b
	mi.transform = t
	mi.material_override = m
	parent.add_child(mi)


# Matière simple (comme les pierres du feu : déjà compilée).
func _matiere(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	return m


# Instant du jeu (s, UTC).
func _maintenant() -> float:
	return float(_monde.get_node("Temps").maintenant())


## Abris à sauvegarder.
func pour_sauvegarde() -> Array:
	return abris.duplicate(true)


## Abris relus à la sauvegarde (dessinés à l'image suivante).
func reprendre(a: Array) -> void:
	for n: Node3D in _noeuds:
		n.queue_free()
	_noeuds.clear()
	abris = []
	for e: Variant in a:
		if e is Array and (e as Array).size() == 5:
			abris.append((e as Array).duplicate())


# Commande « abris ».
func _cmd_abris(m: PackedStringArray) -> String:
	if m.size() == 1 and m[0] == "construire":
		var refus := peut_construire()
		return refus if refus != "" else construire()
	if m.size() == 1 and m[0] == "oublier":
		reprendre([])
		return "Abris retirés."
	var instant := _maintenant()
	var p := _joueur.global_position
	var lignes: Array[String] = []
	for a: Array in abris:
		var q := GEO.xz(float(a[0]), float(a[1]))
		lignes.append("à %.0f m, encore %.1f j" % [Vector2(q.x - p.x, q.y - p.z).length(), (DUREE - (instant - float(a[4]))) / 86400.0])
	return "%d abris : %s" % [abris.size(), "; ".join(lignes) if not lignes.is_empty() else "aucun"]
