# Couchages (1.66.0) : on ne dort que sur une paillasse ou dans un sac de couchage.
# - La paillasse existe déjà dans la chambre de certains bâtiments (posée par jeu/fouilles.gd, qui rend
#   leur place par `lits()`), ou se construit devant soi (jeu/fabrication.gd, 14 jours) ; elle ne se reprend pas.
#   L'abri de fortune (jeu/abris.gd) en contient une.
# - Le sac de couchage se fabrique, se pose au sol depuis le sac (I, « Poser », 30 jours) et se reprend
#   (Maj + E). Posés, ils sont gardés dans la sauvegarde ([monde] couchages).
# E dessus : dormir (jeu/sommeil.gd lit `proche`). Pas de collision : on marche dessus (greybox).
extends Node3D

const GEO := preload("res://noyau/geo.gd")                # mètres ↔ latitude / longitude
const CHARTE := preload("res://interface/charte.gd")      # couleurs des couchages

## Durée (s) d'une paillasse et d'un sac laissés dehors (temps réel).
const DUREE_PAILLASSE := 14.0 * 86400.0
const DUREE_SAC := 30.0 * 86400.0
## Distance (m) du centre du couchage jusqu'où on peut s'y coucher, et écart en hauteur permis.
const PORTEE := 1.5
const ECART_HAUT := 1.0
## Taille (m) d'un couchage et distance devant le personnage où on le pose.
const LONG := 1.9
const LARGE := 0.85
const DEVANT := 1.3
## Pente maximale (m de dénivelé sur la longueur) pour poser un couchage.
const PENTE_MAX := 0.5

## Couchages posés : [type « paillasse » ou « sac », lat, lon, altitude, angle, instant de pose].
var posees: Array = []

var _monde: Node                                          # le nœud Monde
var _joueur: CharacterBody3D                              # le personnage
var _noeuds: Array[Node3D] = []                           # dessin de chaque couchage posé (même ordre)
var _des_batiments := {}                                  # clé → dessin d'une paillasse de chambre
var _revue := 0.0                                         # secondes avant la prochaine revue
var _origine := Vector2.INF                               # origine du monde lors du dernier placement


func _ready() -> void:
	_monde = get_parent()
	_joueur = _monde.get_node("Joueur")
	_monde.get_node("Interface/Console").ajouter("couchage",
		"couchage : couchages posés ; couchage poser <paillasse|sac> : en pose un devant toi sans matériaux (essai) ; couchage oublier", _cmd_couchage)


## Logique pure : vrai si un couchage posé à « debut » tient encore à cet instant.
static func debout(type: String, debut: float, instant: float) -> bool:
	var duree := DUREE_PAILLASSE if type == "paillasse" else DUREE_SAC
	return instant - debut < duree and instant >= debut - 60.0


## Logique pure : nom affiché du type de couchage.
static func nom(type: String) -> String:
	return "la paillasse" if type == "paillasse" else "ton sac de couchage"


## Message de refus si on ne peut pas poser un couchage ici (vide : on peut).
func peut_poser() -> String:
	if _joueur.nage or _joueur.vol:
		return "Pas de couchage dans l'eau ni en l'air."
	var c := _centre()
	var sol := _monde.get_node("Sol")
	var fond := (c[0] as Vector3) + (c[1] as Vector3) * LONG
	if absf(float(sol.altitude.hauteur(fond.x, fond.z)) - (c[0] as Vector3).y) > PENTE_MAX:
		return "Le sol est trop en pente ici pour te coucher."
	return ""


## Pose un couchage devant le personnage ; rend le message.
func poser(type: String) -> String:
	var c := _centre()
	var p: Vector3 = c[0]
	var dir: Vector3 = c[1]
	poser_en(type, p, atan2(dir.x, dir.z))
	return "Tu poses %s." % nom(type) if type == "sac" else "Tu construis une paillasse (elle tiendra %d jours)." % int(DUREE_PAILLASSE / 86400.0)


## Pose un couchage à cet endroit (sans matériaux) ; angle : direction où il s'allonge (autour de l'axe vertical).
func poser_en(type: String, p: Vector3, angle: float) -> void:
	var ll := GEO.lat_lon(p.x, p.z)
	posees.append([type, ll.x, ll.y, p.y, angle, _maintenant()])
	_noeuds.append(_dessiner(type))
	_placer(posees.size() - 1)


## Pose le sac de couchage du sac devant le personnage ; rend le message.
func poser_sac() -> String:
	var sac := _monde.get_node("Sac")
	if int(sac.contenu.get("sac_couchage", 0)) < 1:
		return "Tu n'as pas de sac de couchage."
	var refus := peut_poser()
	if refus != "":
		return refus
	sac.retirer("sac_couchage", 1)
	return poser("sac")


## Couchage à portée de dormir : {type, p (Vector3), numéro (posé : son rang ; sinon -1)} ; vide si aucun.
func proche(pos: Vector3) -> Dictionary:
	var meilleur := PORTEE
	var r := {}
	for k: int in posees.size():
		var a: Array = posees[k]
		var q := GEO.xz(float(a[1]), float(a[2]))
		var d := Vector2(q.x - pos.x, q.y - pos.z).length()
		if d < meilleur and absf(float(a[3]) - pos.y) < ECART_HAUT:
			meilleur = d
			r = {"type": str(a[0]), "p": Vector3(q.x, float(a[3]), q.y), "numero": k}
	for e: Array in _lits_des_batiments():
		var q: Vector3 = e[1]
		var d := Vector2(q.x - pos.x, q.z - pos.z).length()
		if d < meilleur and absf(q.y - pos.y) < ECART_HAUT:
			meilleur = d
			r = {"type": "paillasse", "p": q, "numero": -1}
	return r


## Reprend le sac de couchage posé le plus proche ; rend le message.
func reprendre_proche() -> String:
	var c := proche(_joueur.global_position)
	if c.is_empty():
		return ""
	if str(c["type"]) != "sac" or int(c["numero"]) < 0:
		return "On ne peut pas emporter une paillasse."
	if int(_monde.get_node("Sac").ajouter("sac_couchage", 1)) < 1:
		return "Plus de place dans ton sac."
	var k: int = c["numero"]
	posees.remove_at(k)
	_noeuds[k].queue_free()
	_noeuds.remove_at(k)
	return "Tu replies ton sac de couchage."


# Maj + E : reprend le sac de couchage d'à côté (sauf en dormant).
func _unhandled_input(event: InputEvent) -> void:
	if not event.is_action_pressed("activer") or event.is_echo() or not (event as InputEventKey).shift_pressed:
		return
	if not _joueur.commandes_actives or bool(_monde.get_node("Sommeil").get("couche")):
		return
	var m := reprendre_proche()
	if m != "":
		_monde.avertir(m, 3.0)
		get_viewport().set_input_as_handled()


# Place du couchage devant le personnage : [centre au sol, direction (le couchage s'allonge devant lui)].
func _centre() -> Array:
	var dir := -_joueur.global_transform.basis.z
	dir.y = 0.0
	dir = dir.normalized()
	var p := _joueur.global_position + dir * DEVANT
	p.y = float(_monde.get_node("Sol").altitude.hauteur(p.x, p.z))
	return [p, dir]


func _process(delta: float) -> void:
	var instant := _maintenant()
	for k: int in range(posees.size() - 1, -1, -1):
		var a: Array = posees[k]
		if not debout(str(a[0]), float(a[5]), instant):
			posees.remove_at(k)                            # le couchage est pourri
			if k < _noeuds.size():
				_noeuds[k].queue_free()
				_noeuds.remove_at(k)
	while _noeuds.size() < posees.size():                 # couchages relus de la sauvegarde
		_noeuds.append(_dessiner(str(posees[_noeuds.size()][0])))
		_placer(_noeuds.size() - 1)
	if GEO.origine != _origine:                           # téléportation : on replace tout
		_origine = GEO.origine
		for k: int in _noeuds.size():
			_placer(k)
	_revue -= delta
	if _revue <= 0.0:
		_revue = 0.5
		_suivre_batiments()


# Les paillasses des chambres des bâtiments posés (jeu/fouilles.gd).
func _lits_des_batiments() -> Array:
	var fouilles := _monde.get_node_or_null("Fouilles")
	return [] if fouilles == null else fouilles.call("lits")


# Dessine les paillasses des chambres posées, retire celles dont le bâtiment est parti.
func _suivre_batiments() -> void:
	var voulus := {}
	for e: Array in _lits_des_batiments():
		voulus[e[0]] = e
	for cle: String in _des_batiments.keys():
		if not voulus.has(cle):
			(_des_batiments[cle] as Node3D).queue_free()
			_des_batiments.erase(cle)
	for cle: String in voulus:
		if _des_batiments.has(cle):
			continue
		var e: Array = voulus[cle]
		var p: Vector3 = e[1]
		var dir: Vector2 = e[2]
		var n := _dessiner("paillasse")
		n.global_transform = Transform3D(Basis(Vector3.UP, atan2(dir.x, dir.y)), p)
		_des_batiments[cle] = n


# Place le dessin du couchage k posé.
func _placer(k: int) -> void:
	var a: Array = posees[k]
	var p := GEO.xz(float(a[1]), float(a[2]))
	_noeuds[k].global_transform = Transform3D(Basis(Vector3.UP, float(a[4])), Vector3(p.x, float(a[3]), p.y))


# Dessin d'un couchage (origine au sol, long de LONG le long de +z local) : un matelas et un oreiller.
func _dessiner(type: String) -> Node3D:
	var n := Node3D.new()
	add_child(n)
	var sac := type == "sac"
	var haut := 0.09 if sac else 0.14
	_boite(n, Vector3(LARGE, haut, LONG), Vector3(0.0, haut * 0.5, 0.0), CHARTE.COUCHAGE_SAC if sac else CHARTE.COUCHAGE_PAILLASSE)
	_boite(n, Vector3(LARGE * 0.7, 0.08, 0.4), Vector3(0.0, haut + 0.04, -LONG * 0.5 + 0.35), CHARTE.COUCHAGE_OREILLER)
	return n


# Une boîte de couleur unie.
static func _boite(parent: Node3D, taille: Vector3, place: Vector3, couleur: Color) -> void:
	var mi := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = taille
	mi.mesh = b
	mi.position = place
	var m := StandardMaterial3D.new()
	m.albedo_color = couleur
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)


# Instant du jeu (s, UTC).
func _maintenant() -> float:
	return float(_monde.get_node("Temps").maintenant())


## Couchages posés à sauvegarder.
func pour_sauvegarde() -> Array:
	return posees.duplicate(true)


## Couchages relus de la sauvegarde (dessinés à l'image suivante).
func reprendre(a: Array) -> void:
	for n: Node3D in _noeuds:
		n.queue_free()
	_noeuds.clear()
	posees = []
	for e: Variant in a:
		if e is Array and (e as Array).size() == 6:
			posees.append((e as Array).duplicate())


# Commande « couchage ».
func _cmd_couchage(m: PackedStringArray) -> String:
	if m.size() == 2 and m[0] == "poser" and (m[1] == "paillasse" or m[1] == "sac"):
		var refus := peut_poser()
		return refus if refus != "" else poser(m[1])
	if m.size() == 1 and m[0] == "oublier":
		reprendre([])
		return "Couchages retirés."
	var p := _joueur.global_position
	var lignes: Array[String] = []
	for a: Array in posees:
		var q := GEO.xz(float(a[1]), float(a[2]))
		lignes.append("%s à %.0f m" % [str(a[0]), Vector2(q.x - p.x, q.y - p.z).length()])
	return "%d couchages posés (%s), %d paillasses de chambre proches." % [posees.size(), ", ".join(lignes) if not lignes.is_empty() else "aucun", _des_batiments.size()]
