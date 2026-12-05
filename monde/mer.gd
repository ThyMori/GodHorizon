# La mer qu'on voit : une mer proche (1,2 km, un point tous les 4 m) avec les vagues réelles
# (noyau/etat_mer.gd → noyau/vagues.gd), et une mer lointaine plate jusqu'au bord de la vue,
# trouée sous la proche. Les deux suivent le joueur et montent ou descendent avec la marée réelle.
# Donne aussi la hauteur de l'eau en un point (pour nager) et dit si la caméra est sous l'eau.
extends Node3D

const VAGUES := preload("res://noyau/vagues.gd")       # calcul des vagues (le même que le shader)
const SHADER := preload("res://monde/mer.gdshader")

const TAILLE_PROCHE := 1200.0                          # côté de la mer proche (m)
const PAS_PROCHE := 4.0                                # un point tous les 4 m
const LISSAGE := 0.1                                   # part du chemin faite chaque seconde vers l'état voulu (≈ 10 s)

@onready var _etat: Node = $"../EtatMer"               # état réel de la mer
var _proche := MeshInstance3D.new()
var _loin := MeshInstance3D.new()
var _m_proche := ShaderMaterial.new()
var _m_loin := ShaderMaterial.new()
var _systemes: Array[Vector3] = []                     # houle, 2e houle, mer du vent, lissés
var _liste := []                                       # vagues en cours (vagues.gd)
var _phases := PackedFloat32Array()                    # avance de chaque vague (rad)
var _niveau := NAN                                     # niveau de la mer affiché (marée lissée)
var _attente := INF                                    # secondes depuis le dernier calcul des vagues


func _ready() -> void:
	for m: ShaderMaterial in [_m_proche, _m_loin]:
		m.shader = SHADER
	_m_proche.set_shader_parameter("proche", true)
	var plan := PlaneMesh.new()                        # mer proche, fine
	plan.size = Vector2.ONE * TAILLE_PROCHE
	plan.subdivide_width = int(TAILLE_PROCHE / PAS_PROCHE) - 1
	plan.subdivide_depth = int(TAILLE_PROCHE / PAS_PROCHE) - 1
	plan.material = _m_proche
	_proche.mesh = plan
	_proche.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_proche.extra_cull_margin = 30.0                   # les crêtes dépassent le plan au repos
	add_child(_proche)
	var grand := PlaneMesh.new()                       # mer lointaine, grossière
	grand.size = Vector2.ONE * 64000.0
	grand.subdivide_width = 127
	grand.subdivide_depth = 127
	grand.material = _m_loin
	_loin.mesh = grand
	_loin.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_loin)
	for i: int in VAGUES.MAX:
		_phases.append(randf() * TAU)                  # départs différents


## Taille de la mer lointaine pour une distance de vue (m).
func regler_distance(d: float) -> void:
	(_loin.mesh as PlaneMesh).size = Vector2.ONE * (2.0 * d + 4000.0)


## Terre ronde ou plate au loin.
func regler_courbure(oui: bool) -> void:
	_m_proche.set_shader_parameter("courbure", oui)
	_m_loin.set_shader_parameter("courbure", oui)


## Vrai si la courbure est appliquée.
func courbure() -> bool:
	return bool(_m_loin.get_shader_parameter("courbure"))


func _process(delta: float) -> void:
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return
	# Marée : le niveau suit la marée réelle en douceur.
	var voulu := float(_etat.niveau)
	_niveau = voulu if is_nan(_niveau) else lerpf(_niveau, voulu, minf(1.0, delta * LISSAGE * 3.0))
	var c := camera.global_position
	_proche.global_position = Vector3(snappedf(c.x, PAS_PROCHE), _niveau, snappedf(c.z, PAS_PROCHE))
	_loin.global_position = Vector3(snappedf(c.x, 64.0), _niveau - 0.25, snappedf(c.z, 64.0))   # un peu plus bas : pas de scintillement sous le bord de la proche
	var centre := Vector2(_proche.global_position.x, _proche.global_position.z)
	_m_proche.set_shader_parameter("centre_proche", centre)
	_m_loin.set_shader_parameter("centre_proche", centre)
	# Systèmes de vagues : suivent l'état réel en douceur (pas de saut d'une heure à l'autre).
	var cibles: Array[Vector3] = [_etat.houle, _etat.houle2, _etat.mer_vent]
	if _systemes.is_empty():
		_systemes = cibles.duplicate()
	var f := minf(1.0, delta * LISSAGE * (10.0 if _etat.source == "test" else 1.0))   # test : changement rapide
	for i: int in 3:
		var a := _systemes[i]
		var b := cibles[i]
		var dz := wrapf(b.z - a.z, -180.0, 180.0)      # direction : par le plus court chemin
		_systemes[i] = Vector3(lerpf(a.x, b.x, f), lerpf(a.y, b.y, f), a.z + dz * f)
	_attente += delta
	if _attente >= 0.5:                                # vagues recalculées deux fois par seconde
		_attente = 0.0
		_liste = VAGUES.fabriquer(_systemes)
	# Chaque vague avance à sa vitesse (on garde la phase : changer la période ne fait pas sauter la mer).
	var donnees := PackedVector4Array()
	var donnees_b := PackedVector4Array()
	for i: int in VAGUES.MAX:
		if i < _liste.size():
			var v: Array = _liste[i]
			_phases[i] = fposmod(_phases[i] + float(v[4]) * delta, TAU)
			var dir: Vector2 = v[0]
			donnees.append(Vector4(dir.x, dir.y, float(v[1]), float(v[2])))
			donnees_b.append(Vector4(float(v[3]), _phases[i], 0.0, 0.0))
		else:
			donnees.append(Vector4(1.0, 0.0, 0.0, 100.0))
			donnees_b.append(Vector4.ZERO)
	_m_proche.set_shader_parameter("nombre", _liste.size())
	_m_proche.set_shader_parameter("vagues", donnees)
	_m_proche.set_shader_parameter("vagues_b", donnees_b)


## Hauteur de la surface de la mer en (x, z) : marée + vague (sans vague au-delà de la mer proche).
func surface(x: float, z: float) -> float:
	var niveau := 0.0 if is_nan(_niveau) else _niveau
	if absf(x - _proche.global_position.x) > 350.0 or absf(z - _proche.global_position.z) > 350.0:
		return niveau
	return niveau + VAGUES.hauteur(_liste, _phases, x, z)


## Vrai si ce point est sous la surface de la mer.
func sous_l_eau(p: Vector3) -> bool:
	return p.y < surface(p.x, p.z)
