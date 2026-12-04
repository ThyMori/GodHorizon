# Voilier habitable (étape 1 : extérieur) : ketch de 13 m en acier, mouillé devant Ploumanac'h.
# Il est fabriqué par script (fabrique_voilier.gd d'après plan_voilier.gd), évite au vent autour de
# son ancre et suit la houle réelle (houle.gd : pilonnement, tangage, roulis amortis).
# Le joueur marche dessus : joueur.gd le déplace avec le bateau à chaque pas de physique (porte()).
extends AnimatableBody3D

const PLAN := preload("res://scripts/plan_voilier.gd")
const FABRIQUE := preload("res://scripts/fabrique_voilier.gd")
const HOULE := preload("res://scripts/houle.gd")
const TERRAIN_REEL := preload("res://scripts/terrain_reel.gd")
const ASTRO := preload("res://scripts/astro.gd")
const MATIERE := preload("res://shaders/voilier.gdshader")

## Ancre (latitude, longitude) : au large de la plage de Saint-Guirec, par environ 17 m de fond.
const ANCRE := Vector2(48.8405, -3.4925)
## Longueur de chaîne entre l'ancre et le milieu du bateau, à plat (m).
const EVITAGE := 30.0
## Couche de collision du bateau (2) : le joueur la touche, mais ne la prend pas pour un « plateau mobile »
## (c'est joueur.gd qui le transporte, sinon il serait déplacé deux fois).
const COUCHE := 2
## Au-delà de cette distance du joueur, le bateau est caché et figé (m).
const DISTANCE_MAX := 3000.0

## Déplacement du bateau pendant le dernier pas de physique (à appliquer à ce qu'il porte).
var deplacement := Transform3D.IDENTITY
## Rotation du cap pendant le dernier pas (radians, autour de la verticale).
var tour := 0.0
## Vrai quand le bateau est près du joueur (visible, solide, en mouvement).
var actif := false

var _matiere := ShaderMaterial.new()
var _cap := 0.0                   # cap actuel (radians, rotation autour de y)
var _cap_pret := false
var _pilon := 0.0                 # hauteur (m) et vitesse du pilonnement
var _v_pilon := 0.0
var _tangage := 0.0               # angles (radians) et vitesses du tangage et du roulis
var _v_tangage := 0.0
var _roulis := 0.0
var _v_roulis := 0.0
var _formes: CollisionShape3D
var _barrieres: Array[CollisionShape3D] = []
@onready var _monde: Node3D = get_parent()
@onready var _meteo = _monde.get_node("Meteo")
@onready var _ambiance = _monde.get_node("Ambiance_meteo")
@onready var _camera: Camera3D = _monde.get_node("Joueur/Tete/Camera")


func _ready() -> void:
	sync_to_physics = false                       # on le place nous-mêmes à chaque pas de physique
	process_physics_priority = -10                # bouge avant le joueur (qui en a besoin)
	collision_layer = 1 << (COUCHE - 1)
	collision_mask = 0                            # il ne cherche rien lui-même
	_matiere.shader = MATIERE
	var fabrique := FABRIQUE.new()
	var maillages: Dictionary = fabrique.fabriquer()
	var solide: ArrayMesh = maillages["solide"]
	var fin: ArrayMesh = maillages["fin"]
	for m: ArrayMesh in [solide, fin]:
		var mi := MeshInstance3D.new()
		mi.mesh = m
		mi.material_override = _matiere
		add_child(mi)
	_formes = CollisionShape3D.new()
	_formes.shape = solide.create_trimesh_shape()  # on marche sur la coque, le pont, le rouf, le cockpit
	add_child(_formes)
	# Filières : murets invisibles de 65 cm le long du bord (on ne tombe pas à l'eau en marchant).
	for paire: Array in fabrique.filieres:
		var a: Vector3 = paire[0]
		var b: Vector3 = paire[1]
		var boite := BoxShape3D.new()
		boite.size = Vector3(0.04, 0.65, a.distance_to(b))
		var forme := CollisionShape3D.new()
		forme.shape = boite
		var milieu := (a + b) * 0.5 + Vector3(0, 0.325, 0)
		forme.transform = Transform3D(Basis.looking_at(b - a, Vector3.UP), milieu)
		add_child(forme)
		_barrieres.append(forme)
	visible = false


## Donne les photos de détail (monde.gd, quand elles sont lues).
func regler_textures(couleurs: Texture2DArray, normales: Texture2DArray) -> void:
	if couleurs == null or normales == null:
		return
	_matiere.set_shader_parameter("textures_bateau", couleurs)
	_matiere.set_shader_parameter("normales_bateau", normales)
	_matiere.set_shader_parameter("textures_pretes", true)


## Position de l'ancre dans le monde (x, z), d'après l'origine actuelle.
func ancre_xz() -> Vector2:
	return TERRAIN_REEL.xz(ANCRE.x, ANCRE.y)


## Vrai si le point p (pieds du joueur) est à bord : au-dessus de l'eau, dans l'emprise du bateau.
func porte(p: Vector3) -> bool:
	if not actif:
		return false
	var ici := to_local(p)
	return absf(ici.x) < 2.4 and absf(ici.z) < 7.2 and ici.y > 0.15 and ici.y < 4.5


## Point de départ du joueur à bord (dans le puits du cockpit), dans le monde.
func place_a_bord() -> Vector3:
	var s := (PLAN.S_COCKPIT + PLAN.S_FIN_COCKPIT) * 0.5 - 0.03
	return to_global(Vector3(0.0, PLAN.franc_bord(s) - PLAN.PLANCHER + 0.05, PLAN.z_de(s)))


## Cap du bateau (rotation autour de la verticale), pour orienter le joueur vers l'avant.
func cap() -> float:
	return _cap


func _physics_process(delta: float) -> void:
	var avant := global_transform
	var cap_avant := _cap
	var ancre := ancre_xz()
	var vue := _camera.global_position
	var proche := Vector2(vue.x, vue.z).distance_to(ancre) < DISTANCE_MAX
	var reveil := proche and not actif              # il vient d'apparaître : rien à transporter cette fois
	if proche != actif:
		actif = proche
		visible = proche
		_formes.disabled = not proche
		for b in _barrieres:
			b.disabled = not proche
	if not actif:
		deplacement = Transform3D.IDENTITY
		tour = 0.0
		return
	# Évitage : l'étrave face au vent (d'où il vient), avec une lente embardée de ± 10°.
	var vers_vent: Vector2 = -ASTRO.vers_ou_ca_va(_meteo.vent_provenance)   # direction d'où vient le vent
	var voulu := atan2(-vers_vent.x, -vers_vent.y) + deg_to_rad(10.0) * sin(Time.get_ticks_msec() / 1000.0 * TAU / 75.0)
	if not _cap_pret:
		_cap = voulu
		_cap_pret = true
	_cap = lerp_angle(_cap, voulu, 1.0 - exp(-delta / 40.0))      # tourne en une minute environ
	var etrave := Vector2(-sin(_cap), -cos(_cap))                  # direction de l'étrave (x, z)
	var centre := ancre - etrave * EVITAGE                         # le bateau est sous le vent de son ancre
	# Houle sous le bateau : 4 points (étrave, arrière, bâbord, tribord), comme le shader de la mer.
	var vagues: Array = _ambiance.vagues()
	var t: float = _ambiance.temps_vagues
	var d := Vector2(vue.x, vue.z).distance_to(centre)
	var att := 1.0 - smoothstep(470.0 * 0.6, 470.0, d)            # la houle s'aplatit loin du joueur (shader)
	var travers := Vector2(-etrave.y, etrave.x)                    # vers tribord
	var h_av := HOULE.hauteur(centre + etrave * 5.0, t, vagues, att)
	var h_ar := HOULE.hauteur(centre - etrave * 5.0, t, vagues, att)
	var h_bd := HOULE.hauteur(centre - travers * 1.6, t, vagues, att)
	var h_td := HOULE.hauteur(centre + travers * 1.6, t, vagues, att)
	var pilon_voulu := (h_av + h_ar + h_bd + h_td) * 0.25
	var tangage_voulu := atan((h_av - h_ar) / 10.0)              # étrave plus haute : nez en l'air
	var roulis_voulu := atan((h_td - h_bd) / 3.2)                # tribord plus haut : penche sur bâbord
	# Ressorts amortis : le bateau a sa propre inertie (période et amortissement de chaque mouvement).
	var r := _ressort(_pilon, _v_pilon, pilon_voulu, 3.0, 0.5, delta)
	_pilon = r.x
	_v_pilon = r.y
	r = _ressort(_tangage, _v_tangage, tangage_voulu, 3.5, 0.35, delta)
	_tangage = r.x
	_v_tangage = r.y
	r = _ressort(_roulis, _v_roulis, roulis_voulu, 4.5, 0.15, delta)
	_roulis = r.x
	_v_roulis = r.y
	var niveau: float = _meteo.niveau_mer
	global_transform = Transform3D(Basis.from_euler(Vector3(_tangage, _cap, _roulis)), Vector3(centre.x, niveau + _pilon, centre.y))
	deplacement = Transform3D.IDENTITY if reveil else global_transform * avant.affine_inverse()
	tour = 0.0 if reveil else angle_difference(cap_avant, _cap)


# Un pas d'un ressort amorti : position x, vitesse v, cible, période (s), amortissement (0 à 1).
# Renvoie (nouvelle position, nouvelle vitesse).
static func _ressort(x: float, v: float, cible: float, periode: float, amorti: float, delta: float) -> Vector2:
	var w := TAU / periode
	var acc := w * w * (cible - x) - 2.0 * amorti * w * v
	v += acc * delta
	x += v * delta
	return Vector2(x, v)
