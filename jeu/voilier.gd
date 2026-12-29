# Le voilier « Joshua » (1.96.0, demande de Thierry) : ketch en acier à la Moitessier, modèle Blender `modeles/voilier/joshua.glb`
# (fabriqué par `outils/fabriquer_voilier.py`). Il est mouillé à un point (latitude, longitude), flotte sur la vraie mer (marée, vagues :
# tangage et roulis déduits de la hauteur de l'eau en 4 points), a un intérieur habitable (carré, cuisine, table à cartes, cabines, toilettes)
# et porte le joueur (corps animé : Godot emmène le personnage posé dessus). La mer n'est pas dessinée dans la coque (`mer.regler_voilier`).
# Dans le .glb : `Collision-colonly` (maillage de marche, devient une forme de collision), `Lampe_*` (repères des lumières),
# `Point_*` (apparition, roue, lits, pied de la descente). Commande `voilier`.
extends AnimatableBody3D

const GEO := preload("res://noyau/geo.gd")                  # mètres ↔ latitude / longitude
const SOLEIL := preload("res://noyau/soleil.gd")            # hauteur du soleil (lumières plus fortes la nuit)
const MODELE := "res://modeles/voilier/joshua.glb"          # le modèle (repère : -z = avant, flottaison y = 0)
const MOUILLAGE := Vector2(48.8405, -3.4925)                # devant Saint-Guirec (Ploumanac'h) : latitude, longitude
const ECHELLE := 1.0                                        # taille réelle (même valeur que outils/fabriquer_voilier.py et mer.gdshader)
const PORTEE := 3000.0                                      # au-delà (m), le bateau n'est ni dessiné ni solide
const LONGUEUR_VAGUES := 12.5                               # écart (m) entre l'avant et l'arrière pour mesurer le tangage
const LARGEUR_VAGUES := 3.75                                 # écart (m) entre bâbord et tribord pour mesurer le roulis
const RAIDEUR := 2.5                                        # vitesse (1/s) à laquelle le bateau rejoint la surface de l'eau
const ANGLE_DESCENTE := 54.0                                # pente maximale marchable (°) à bord : la descente est raide (≈ 50°)
const ANGLE_NORMAL := 45.0                                  # pente maximale marchable (°) ailleurs (valeur de Godot)

## Latitude et longitude du mouillage (modifiable : commande `voilier ici`).
var lat_lon := MOUILLAGE
## Cap du bateau (radians autour de y, 0 = proue au nord).
var cap := 0.0
## Vrai quand le modèle est chargé.
var pret := false
## Vrai quand le joueur est assis à la table à cartes (1.98.0).
var assis := false
## (1.99.1) Vrai quand le joueur est à bord (pont ou cabine) : pas d'indice « eau de mer » à la hauteur des pieds.
var a_bord := false
## Indice affiché au centre de l'écran (« E : … »), "" s'il n'y a rien à faire ici.
var indice := ""

var _monde: Node
var _joueur: CharacterBody3D
var _mer: Node
var _temps: Node
var _cotes: Node
var _modele: Node3D                                         # le modèle chargé
var _lampes: Array[OmniLight3D] = []                        # lumières de la cabine
var _pas_apparition := Vector3(0.0, 1.0, 3.7)               # où poser le joueur (repère du bateau)
var _hauteur := 0.0                                         # hauteur lissée du bateau
var _tangage := 0.0                                         # inclinaison lissée avant/arrière (rad)
var _roulis := 0.0                                          # inclinaison lissée bâbord/tribord (rad)
var _inclinaison := 0.0                                     # (1.99.4) part de l'inclinaison du bateau reprise par le regard (0 dehors, 1 à bord)
var _suivi := false                                         # faux à la 1re image : pas de position précédente à suivre
var _present := true                                        # faux au-delà de PORTEE
var _siege := Vector3.ZERO                                  # tabouret de la table à cartes (repère du bateau) ; ZERO si le modèle n'en a pas
var _fenetre: Control                                       # la table à cartes (fenêtre)


func _ready() -> void:
	_monde = get_parent()
	_joueur = _monde.get_node("Joueur")
	_joueur.platform_floor_layers = 0                          # (1.98.0) on emporte le joueur nous-mêmes (sinon il serait déplacé deux fois)
	_mer = _monde.get_node("Mer")
	_temps = _monde.get_node("Temps")
	_cotes = _monde.get_node("Cotes")
	sync_to_physics = true                                  # corps animé : le joueur posé dessus suit son mouvement
	if not ResourceLoader.exists(MODELE):
		push_warning("Voilier : modèle absent (%s), il sera importé au prochain lancement dans l'éditeur." % MODELE)
		return
	var scene: PackedScene = load(MODELE)
	_modele = scene.instantiate()
	_prendre_collision(_modele)                             # la forme de marche passe sur ce corps
	_trouver_reperes(_modele)                               # lampes et points d'apparition
	add_child(_modele)
	pret = true
	_fenetre = _monde.get_node("Interface/TableACartes")
	_fenetre.ouvert_change.connect(_table_change)
	_monde.get_node("Interface/Console").ajouter("voilier",
		"voilier : monte à bord ; voilier ici : mouiller le voilier là où tu es (sur la mer) ; voilier ou : où est-il", _cmd)


# Déplace les formes de collision du modèle (suffixe « -colonly » de Godot) sur ce corps, des deux faces.
func _prendre_collision(racine: Node) -> void:
	for noeud: Node in racine.find_children("*", "CollisionShape3D", true, false):
		var forme := (noeud as CollisionShape3D).shape
		if forme is ConcavePolygonShape3D:
			(forme as ConcavePolygonShape3D).backface_collision = true   # on marche aussi contre l'intérieur de la coque
		var cs := CollisionShape3D.new()
		cs.shape = forme
		add_child(cs)
	for corps: Node in racine.find_children("*", "StaticBody3D", true, false):
		corps.get_parent().remove_child(corps)
		corps.queue_free()                                  # le corps fixe du modèle ne sert plus


# Pose une lumière sur chaque repère « Lampe_* » et note le point d'apparition.
func _trouver_reperes(racine: Node) -> void:
	for n: Node in racine.find_children("Lampe_*", "Node3D", true, false):
		if n.name.ends_with("_globe"):
			continue                                        # la petite lampe visible, pas le repère
		var l := OmniLight3D.new()
		l.omni_range = 4.5
		l.light_energy = 0.8
		l.light_color = Color(1.0, 0.85, 0.6)               # ampoule chaude
		l.shadow_enabled = false                            # budget : pas d'ombre
		(n as Node3D).add_child(l)
		_lampes.append(l)
	var siege := racine.find_child("Point_siege", true, false)
	if siege != null:
		_siege = (siege as Node3D).position
	var p := racine.find_child("Point_apparition", true, false)
	if p != null:
		_pas_apparition = (p as Node3D).position


func _physics_process(delta: float) -> void:
	if not pret:
		return
	var xz := GEO.xz(lat_lon.x, lat_lon.y)                  # le monde se recentre à chaque téléportation
	var loin := Vector2(_joueur.position.x - xz.x, _joueur.position.z - xz.y).length() > PORTEE
	if loin == _present:
		_present = not loin
		_modele.visible = _present
		for cs: Node in get_children():
			if cs is CollisionShape3D:
				(cs as CollisionShape3D).disabled = loin    # pas de collision à 3 km
	if loin:
		a_bord = false
		_suivi = false
		_mer.regler_voilier(false, 0.0, 0.0, 0.0)
		return
	# Hauteur de l'eau en 4 points (avant, arrière, bâbord, tribord) dans le repère du cap.
	var base := Basis(Vector3.UP, cap)
	var avant := _eau(xz, base * Vector3(0, 0, -LONGUEUR_VAGUES / 2.0))
	var arriere := _eau(xz, base * Vector3(0, 0, LONGUEUR_VAGUES / 2.0))
	var babord := _eau(xz, base * Vector3(-LARGEUR_VAGUES / 2.0, 0, 0))
	var tribord := _eau(xz, base * Vector3(LARGEUR_VAGUES / 2.0, 0, 0))
	var f := minf(1.0, delta * RAIDEUR)
	_hauteur = lerpf(_hauteur, (avant + arriere + babord + tribord) / 4.0, f)
	_tangage = lerpf(_tangage, atan2(avant - arriere, LONGUEUR_VAGUES), f)
	_roulis = lerpf(_roulis, atan2(tribord - babord, LARGEUR_VAGUES), f)
	var b := base * Basis(Vector3.RIGHT, _tangage) * Basis(Vector3.BACK, _roulis)
	var ancien := global_transform                          # position du bateau à l'image d'avant
	var nouveau := Transform3D(b, Vector3(xz.x, _hauteur, xz.y))
	# (1.98.0) Le joueur à bord est emporté par le bateau (avance, houle, cap) : on garde sa place dans le repère du bateau.
	var avant_local := ancien.affine_inverse() * _joueur.global_position
	var a_bord_avant := _suivi and not assis and absf(avant_local.x) < 2.5 and absf(avant_local.z) < 8.0 and avant_local.y > -2.0 and avant_local.y < 3.5 and _joueur.is_on_floor()
	global_transform = nouveau
	if a_bord_avant:
		_joueur.global_position = nouveau * avant_local
		_joueur.rotation.y += nouveau.basis.get_euler().y - ancien.basis.get_euler().y   # le bateau tourne : le regard aussi (pas le tangage)
	_suivi = true
	_mer.regler_voilier(true, xz.x, xz.y, cap)
	if assis:
		_joueur.global_position = global_transform * _siege + Vector3(0.0, -0.25, 0.0)   # assis : on suit le bateau
	var pres_du_siege: bool = _siege != Vector3.ZERO and not assis and (global_transform.affine_inverse() * _joueur.global_position - _siege).length() < 1.7
	indice = "E : s'asseoir à la table à cartes" if pres_du_siege and _joueur.commandes_actives else ""
	# Pente marchable : la descente vers le carré est raide (≈ 50°) ; ailleurs, la valeur de Godot.
	var local := global_transform.affine_inverse() * _joueur.global_position
	a_bord = absf(local.x) < 2.5 and absf(local.z) < 8.0 and local.y > -2.0 and local.y < 3.5
	_joueur.floor_max_angle = deg_to_rad(ANGLE_DESCENTE if a_bord else ANGLE_NORMAL)
	# Lumières de la cabine : plus fortes la nuit, éteintes loin du joueur.
	var h := SOLEIL.hauteur(SOLEIL.direction(_temps.maintenant(), lat_lon.x, lat_lon.y))
	var nuit := clampf(-h / 8.0, 0.0, 1.0)
	for l in _lampes:
		l.light_energy = lerpf(0.9, 1.6, nuit)
		l.visible = local.length() < 30.0


# Hauteur de l'eau à un décalage du mouillage (le niveau de la mer si la carte des côtes dit « terre » ou n'est pas prête).
func _eau(xz: Vector2, decalage: Vector3) -> float:
	var y: float = _mer.surface_libre(xz.x + decalage.x, xz.y + decalage.z)
	return _mer.niveau() if is_inf(y) else y


## Point (monde) où poser le joueur à bord, sur le pont arrière près de la roue.
func point_apparition() -> Vector3:
	return global_transform * _pas_apparition


func _cmd(m: PackedStringArray) -> String:
	if not m.is_empty() and m.size() > 1 and m[1] == "ici":
		var ll := GEO.lat_lon(_joueur.position.x, _joueur.position.z)
		if int(_cotes.est_mer(ll.x, ll.y)) != 1:
			return "Ici, ce n'est pas la mer : le voilier ne peut pas y mouiller."
		lat_lon = ll
		return "Voilier mouillé ici (%.4f, %.4f)." % [ll.x, ll.y]
	if not m.is_empty() and m.size() > 1 and m[1] == "ou":
		return "Voilier à %.4f, %.4f (à %.0f m de toi)." % [lat_lon.x, lat_lon.y, Vector2(_joueur.position.x - position.x, _joueur.position.z - position.z).length()]
	_embarquer.call_deferred()                               # après la commande : la console se ferme
	return "En route vers le voilier…"


# Monte à bord : on se téléporte au mouillage si on en est loin, puis on se pose sur le pont.
func _embarquer() -> void:
	var xz := GEO.xz(lat_lon.x, lat_lon.y)
	if Vector2(_joueur.position.x - xz.x, _joueur.position.z - xz.y).length() > 400.0:
		var refus: String = _monde.teleporter(lat_lon.x, lat_lon.y)
		if refus != "":
			return
		var images := 0
		while _joueur.gele and images < 1800:                # on attend que le sol soit prêt
			await get_tree().process_frame
			images += 1
	_joueur.velocity = Vector3.ZERO
	_joueur.global_position = point_apparition()


# E près du tabouret : on s'assoit à la table à cartes (la fenêtre s'ouvre).
func _input(event: InputEvent) -> void:
	if indice == "" or assis or not event.is_action_pressed("activer") or event.is_echo():
		return
	get_viewport().set_input_as_handled()                       # E ne sert pas aussi à autre chose
	assis = true
	indice = ""
	_joueur.occupe = true                                       # pas de pas : on est assis
	_joueur.velocity = Vector3.ZERO
	_joueur.call("_accroupir", true)                            # les yeux plus bas, comme assis
	_joueur.global_position = global_transform * _siege + Vector3(0.0, -0.25, 0.0)
	_joueur.rotation.y = cap - PI / 2.0                         # face à la table (à tribord)
	_joueur.get_node("Tete").rotation.x = -0.5                  # regard vers la carte
	_fenetre.ouvrir()


# La fenêtre se ferme : on se lève et on se remet debout dans l'allée.
func _table_change(ouvert: bool) -> void:
	if ouvert or not assis:
		return
	assis = false
	_joueur.occupe = false
	_joueur.call("_accroupir", false)
	_joueur.global_position = global_transform * (_siege + Vector3(-0.7, -0.62, 0.0))
	_joueur.get_node("Tete").rotation.x = 0.0


# (1.99.4) À bord, le regard hérite de l'inclinaison complète du bateau (tangage et roulis), le regard libre se compose par-dessus.
func _process(delta: float) -> void:
	if not pret or _joueur == null:
		return
	var cible := 1.0 if (a_bord and _present) else 0.0
	_inclinaison = move_toward(_inclinaison, cible, delta * 2.0)   # entrée et sortie en douceur (0,5 s)
	var camera := _joueur.get_node_or_null("Tete/Camera3D") as Camera3D
	if camera == null:
		return
	if _inclinaison <= 0.0:
		if camera.basis != Basis.IDENTITY:
			camera.basis = Basis.IDENTITY                     # dehors : caméra comme avant
		return
	var base := Basis(Vector3.UP, cap)
	var monde_inclinaison := base * Basis(Vector3.RIGHT, _tangage) * Basis(Vector3.BACK, _roulis) * base.inverse()   # l'inclinaison du bateau, en axes du monde
	var tete: Basis = (_joueur.get_node("Tete") as Node3D).global_basis.orthonormalized()   # orientation du regard libre
	var voulu: Basis = tete.inverse() * monde_inclinaison * tete                            # la même inclinaison, vue depuis la tête
	camera.basis = Basis(Quaternion(Basis.IDENTITY).slerp(Quaternion(voulu.orthonormalized()), _inclinaison))
