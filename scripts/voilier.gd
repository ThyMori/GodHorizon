# Voilier habitable : ketch de 13 m en acier, mouillé devant Ploumanac'h, avec son intérieur (0.44.0).
# Il est fabriqué par script (fabrique_voilier.gd d'après plan_voilier.gd), évite au vent autour de
# son ancre et suit la houle réelle (houle.gd : pilonnement, tangage, roulis amortis).
# Le joueur marche dessus : joueur.gd le déplace avec le bateau à chaque pas de physique (porte()).
# Touche F (action « agir ») : ouvrir ou fermer la descente (capot coulissant + panneaux de porte),
# allumer ou éteindre les lampes de la cabine (interrupteur à la table à cartes).
extends AnimatableBody3D

const PLAN := preload("res://scripts/plan_voilier.gd")
const FABRIQUE := preload("res://scripts/fabrique_voilier.gd")
const INTERIEUR := preload("res://scripts/interieur_voilier.gd")
const FORMES := preload("res://scripts/formes.gd")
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
## Course du capot de descente quand il s'ouvre (m, vers l'avant).
const COURSE_CAPOT := 0.95
## Distance à laquelle on peut agir sur quelque chose (m).
const PORTEE := 2.2
## Les lampes de la cabine ne s'allument que si le joueur est à moins de tant (m) : elles coûtent cher.
const PORTEE_LAMPES := 25.0

## Déplacement du bateau pendant le dernier pas de physique (à appliquer à ce qu'il porte).
var deplacement := Transform3D.IDENTITY
## Rotation du cap pendant le dernier pas (radians, autour de la verticale).
var tour := 0.0
## Vrai quand le bateau est près du joueur (visible, solide, en mouvement).
var actif := false
## Descente ouverte (capot glissé vers l'avant, panneaux de porte rangés).
var ouvert := false
## Lampes de la cabine allumées.
var lampes := true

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
var _capot: Node3D                 # capot coulissant (maillage + collision), glisse vers l'avant
var _capot_ferme := Vector3.ZERO   # sa place fermé (repère du bateau)
var _ouverture := 0.0              # 0 fermé, 1 ouvert (glisse en douceur)
var _panneaux: MeshInstance3D      # panneaux de porte (« planches de descente »)
var _panneaux_forme: CollisionShape3D
var _lumieres: Array[OmniLight3D] = []
@onready var _monde: Node3D = get_parent()
@onready var _meteo = _monde.get_node("Meteo")
@onready var _ambiance = _monde.get_node("Ambiance_meteo")
@onready var _camera: Camera3D = _monde.get_node("Joueur/Tete/Camera")
@onready var _ocean: ShaderMaterial = (_monde.get_node("Ocean") as MeshInstance3D).mesh.material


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
	var forme: ConcavePolygonShape3D = solide.create_trimesh_shape()   # on marche sur la coque, le pont, les planchers…
	forme.backface_collision = true                # les faces se touchent des deux côtés (dedans comme dehors)
	_formes.shape = forme
	add_child(_formes)
	_descente()
	_creer_lampes()
	# Filières : murets invisibles de 65 cm le long du bord (on ne tombe pas à l'eau en marchant).
	for paire: Array in fabrique.filieres:
		var a: Vector3 = paire[0]
		var b: Vector3 = paire[1]
		var boite := BoxShape3D.new()
		boite.size = Vector3(0.04, 0.65, a.distance_to(b))
		var barriere := CollisionShape3D.new()
		barriere.shape = boite
		var milieu := (a + b) * 0.5 + Vector3(0, 0.325, 0)
		barriere.transform = Transform3D(Basis.looking_at(b - a, Vector3.UP), milieu)
		add_child(barriere)
		_barrieres.append(barriere)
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
	return absf(ici.x) < 2.4 and absf(ici.z) < 7.2 and ici.y > -0.6 and ici.y < 4.5   # dans la cabine aussi


## Vrai si le point p (pieds du joueur) est au pied ou sur l'échelle de descente (joueur.gd la fait monter).
func sur_echelle(p: Vector3) -> bool:
	if not actif:
		return false
	var ici := to_local(p)
	var zf := PLAN.z_de(PLAN.S_FIN_ROUF)
	return absf(ici.x) < PLAN.DEMI_DESCENTE and ici.z > zf - 1.15 and ici.z < zf - 0.02 \
		and ici.y > PLAN.PLANCHER_CARRE - 0.15 and ici.y < PLAN.pont(0.0, PLAN.S_FIN_ROUF) + PLAN.SEUIL + 0.05


## Point de départ du joueur à bord (dans le puits du cockpit), dans le monde.
func place_a_bord() -> Vector3:
	var s := (PLAN.S_COCKPIT + PLAN.S_FIN_COCKPIT) * 0.5 - 0.03
	return to_global(Vector3(0.0, PLAN.franc_bord(s) - PLAN.PLANCHER + 0.05, PLAN.z_de(s)))


## Cap du bateau (rotation autour de la verticale), pour orienter le joueur vers l'avant.
func cap() -> float:
	return _cap


## Texte de l'action possible là où le joueur regarde (« » s'il n'y en a pas), pour l'interface.
func action_visee() -> String:
	match _cible():
		1:
			return "F : fermer la descente" if ouvert else "F : ouvrir la descente"
		2:
			return "F : éteindre les lampes" if lampes else "F : allumer les lampes"
	return ""


## Fait l'action visée (touche F).
func agir() -> void:
	match _cible():
		1:
			ouvert = not ouvert
		2:
			lampes = not lampes


# Ce que vise la caméra : 0 rien, 1 la descente, 2 l'interrupteur des lampes.
func _cible() -> int:
	if not actif:
		return 0
	var oeil := _camera.global_position
	var regard := -_camera.global_basis.z
	var cibles: Array[Vector3] = [
		to_global(_capot_ferme + Vector3(0.0, -0.45, PLAN.LONG_CAPOT * 0.5)),   # porte de la descente
		to_global(_capot_ferme + Vector3(0.0, -0.9, PLAN.LONG_CAPOT * 0.5 - 0.5)),   # vue d'en bas (échelle)
		to_global(INTERIEUR.interrupteur()),
	]
	var meilleur := 0
	var angle_min := deg_to_rad(20.0)
	for i in cibles.size():
		var vers := cibles[i] - oeil
		if vers.length() > PORTEE:
			continue
		var angle := regard.angle_to(vers)
		if angle < angle_min:
			angle_min = angle
			meilleur = 2 if i == 2 else 1
	return meilleur


# Capot coulissant et panneaux de porte de la descente (mobiles : hors du maillage fixe).
func _descente() -> void:
	var sf := PLAN.S_FIN_ROUF
	var zf := PLAN.z_de(sf)
	var zc := zf - PLAN.LONG_CAPOT
	var d := PLAN.DEMI_DESCENTE
	var toit := PLAN.pont(0.0, sf) + PLAN.haut_rouf(sf)
	var bois := Color(0.45, 0.27, 0.14, 0.2)                         # teck verni
	# Capot : un couvercle en bois légèrement bombé, posé sur les hiloires.
	var f := FORMES.new()
	f.commencer()
	f.pave(Vector3(0.0, 0.0, 0.0), Vector3(d + 0.06, 0.02, PLAN.LONG_CAPOT * 0.5 + 0.03), bois)
	f.pave(Vector3(0.0, 0.03, 0.0), Vector3(d, 0.012, PLAN.LONG_CAPOT * 0.5), bois)
	for c: float in [-1.0, 1.0]:
		f.pave(Vector3((d + 0.07) * c, -0.04, 0.0), Vector3(0.012, 0.035, PLAN.LONG_CAPOT * 0.5 + 0.03), bois)   # joues
	f.cylindre(Vector3(-0.15, 0.04, PLAN.LONG_CAPOT * 0.5 - 0.06), Vector3(0.15, 0.04, PLAN.LONG_CAPOT * 0.5 - 0.06), 0.015, 0.015, 8, Color(0.62, 0.45, 0.22, 0.8))   # poignée
	var m := ArrayMesh.new()
	f.ajouter_a(m, null)
	_capot = Node3D.new()
	var mi := MeshInstance3D.new()
	mi.mesh = m
	mi.material_override = _matiere
	_capot.add_child(mi)
	add_child(_capot)
	var forme := CollisionShape3D.new()                              # une forme fille du corps du bateau
	var boite := BoxShape3D.new()
	boite.size = Vector3(2.0 * d + 0.12, 0.05, PLAN.LONG_CAPOT + 0.06)
	forme.shape = boite
	add_child(forme)
	_capot.set_meta("forme", forme)
	_capot_ferme = Vector3(0.0, toit + 0.035, (zc + zf) * 0.5)
	_capot.position = _capot_ferme
	forme.position = _capot_ferme
	# Panneaux de porte : trois planches empilées entre le seuil et le toit.
	var bas := PLAN.pont(0.0, sf) + PLAN.SEUIL
	var haut := toit - 0.06
	var p := FORMES.new()
	p.commencer()
	for k in 3:
		var y0 := lerpf(bas, haut, k / 3.0)
		var y1 := lerpf(bas, haut, (k + 1) / 3.0) - 0.006
		p.pave(Vector3(0.0, (y0 + y1) * 0.5, zf + 0.01), Vector3(d - 0.01, (y1 - y0) * 0.5, 0.018), bois)
	var mp := ArrayMesh.new()
	p.ajouter_a(mp, null)
	_panneaux = MeshInstance3D.new()
	_panneaux.mesh = mp
	_panneaux.material_override = _matiere
	add_child(_panneaux)
	_panneaux_forme = CollisionShape3D.new()
	var bp := BoxShape3D.new()
	bp.size = Vector3(2.0 * d, haut - bas, 0.04)
	_panneaux_forme.shape = bp
	_panneaux_forme.position = Vector3(0.0, (bas + haut) * 0.5, zf + 0.01)
	add_child(_panneaux_forme)


# Trois lampes chaudes dans la cabine (carré, timonerie, cabine avant), avec ombres (rien ne traverse la coque).
func _creer_lampes() -> void:
	for p: Vector3 in INTERIEUR.LAMPES:
		var l := OmniLight3D.new()
		l.position = Vector3(p.x, PLAN.plafond(p.x, PLAN.s_de(p.z)) - 0.15, p.z)
		l.light_color = Color(1.0, 0.78, 0.52)
		l.light_energy = 0.9
		l.omni_range = 3.4
		l.omni_attenuation = 1.2
		l.shadow_enabled = true
		l.shadow_bias = 0.05
		l.light_specular = 0.3
		l.visible = false
		add_child(l)
		_lumieres.append(l)


func _process(delta: float) -> void:
	if not actif:
		return
	if Input.is_action_just_pressed("agir") and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		agir()
	# Le capot glisse en une seconde ; les panneaux sont rangés dès qu'on ouvre.
	_ouverture = move_toward(_ouverture, 1.0 if ouvert else 0.0, delta)
	var place := _capot_ferme + Vector3(0.0, 0.0, -COURSE_CAPOT * smoothstep(0.0, 1.0, _ouverture))
	_capot.position = place
	(_capot.get_meta("forme") as CollisionShape3D).position = place
	_panneaux.visible = not ouvert
	_panneaux_forme.disabled = ouvert
	# Jour vu par les hublots, ampoules et lumières des lampes (seulement près du joueur).
	var soleil: float = _ambiance.hauteur_soleil
	_matiere.set_shader_parameter("jour", smoothstep(-6.0, 10.0, soleil))
	_matiere.set_shader_parameter("couleur_jour", _ambiance._env.fog_light_color)
	_matiere.set_shader_parameter("lampes", 1.0 if lampes else 0.0)
	# Les lumières (avec ombres) coûtent 4 ms par image chez Thierry : seulement de nuit et près du bateau.
	# Le jour, la cabine est éclairée par ses hublots ; les ampoules restent dessinées allumées.
	var pres := _camera.global_position.distance_to(global_position) < PORTEE_LAMPES
	for l in _lumieres:
		l.visible = lampes and pres and soleil < 4.0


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
		(_capot.get_meta("forme") as CollisionShape3D).disabled = not proche
		_panneaux_forme.disabled = not proche or ouvert
		_ocean.set_shader_parameter("voilier_present", proche)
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
	_ocean.set_shader_parameter("voilier_inverse", Projection(global_transform.affine_inverse()))   # l'eau ne monte pas dans la coque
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
