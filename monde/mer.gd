# La mer qu'on voit : une mer proche (1,2 km à pied, 300 points par côté : un tous les 4 m) avec les vagues réelles
# (noyau/etat_mer.gd → noyau/vagues.gd), et une mer lointaine plate jusqu'au bord de la vue,
# trouée sous la proche. Les deux suivent le joueur et montent ou descendent avec la marée réelle.
# Donne aussi la hauteur de l'eau en un point (pour nager) et dit si la caméra est sous l'eau.
extends Node3D

const VAGUES := preload("res://noyau/vagues.gd")       # calcul des vagues (le même que le shader)
const SHADER := preload("res://monde/mer.gdshader")

const PROFIL := preload("res://noyau/profil.gd")       # tailles selon le déplacement (à pied : 1 200 m, vagues jusqu'à 560 m)
const GEO := preload("res://noyau/geo.gd")             # latitude / longitude ↔ mètres
const POINTS := 300                                    # points par côté de la mer proche
const LISSAGE := 0.1                                   # part du chemin faite chaque seconde vers l'état voulu (≈ 10 s)

@onready var _etat: Node = $"../EtatMer"               # état réel de la mer
@onready var _cotes: Node = $"../Cotes"                # où est la terre (trait de côte)
var _version_cotes := -1                               # fenêtre terre / mer déjà envoyée aux matières
var _proche := MeshInstance3D.new()
var _loin := MeshInstance3D.new()
var _m_proche := ShaderMaterial.new()
var _m_loin := ShaderMaterial.new()
var _systemes: Array[Vector3] = []                     # houle, 2e houle, mer du vent, lissés
var _liste := []                                       # vagues en cours (vagues.gd)
var _phases := PackedFloat32Array()                    # avance de chaque vague (rad)
var _niveau := NAN                                     # niveau de la mer affiché (marée lissée)
var _attente := INF                                    # secondes depuis le dernier calcul des vagues
var _taille := 0.0                                     # côté de la mer proche (m), selon le profil
var _pas := 4.0                                        # écart entre deux points de la mer proche (m)
var _debut_fondu := 350.0                              # les vagues commencent à s'effacer à cette distance (m)


func _ready() -> void:
	for m: ShaderMaterial in [_m_proche, _m_loin]:
		m.shader = SHADER
	_m_proche.set_shader_parameter("proche", true)
	_regler_taille()                                   # maillage de la mer proche selon le profil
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


# Refait la mer proche aux tailles du profil de déplacement (au départ et quand le profil change).
func _regler_taille() -> void:
	_taille = PROFIL.valeur("mer")
	_pas = _taille / POINTS
	var fin := PROFIL.valeur("vagues_fin")             # vagues effacées à cette distance
	_debut_fondu = fin * 0.625                         # à pied : de 350 à 560 m
	var plan := PlaneMesh.new()                        # mer proche, fine
	plan.size = Vector2.ONE * _taille
	plan.subdivide_width = POINTS - 1
	plan.subdivide_depth = POINTS - 1
	plan.material = _m_proche
	_proche.mesh = plan
	_m_proche.set_shader_parameter("fondu_debut", _debut_fondu)
	_m_proche.set_shader_parameter("fondu_fin", fin)
	_m_loin.set_shader_parameter("trou", _taille / 2.0 - 20.0)   # la lointaine s'arrête 20 m sous le bord de la proche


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
	if PROFIL.valeur("mer") != _taille:
		_regler_taille()                               # le profil de déplacement a changé
	var c := camera.global_position
	_proche.global_position = Vector3(snappedf(c.x, _pas), _niveau, snappedf(c.z, _pas))
	_loin.global_position = Vector3(snappedf(c.x, 64.0), _niveau - 0.25, snappedf(c.z, 64.0))   # un peu plus bas : pas de scintillement sous le bord de la proche
	var centre := Vector2(_proche.global_position.x, _proche.global_position.z)
	_regler_cotes()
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


# Envoie la carte terre / mer aux deux mers : pas de mer sur la terre (polders, terres basses).
func _regler_cotes() -> void:
	var ok: bool = _cotes.texture != null
	for m: ShaderMaterial in [_m_proche, _m_loin]:
		m.set_shader_parameter("masque_actif", ok)
		m.set_shader_parameter("origine_lat", GEO.origine.x)
		if ok:
			m.set_shader_parameter("masque_coin", _cotes.coin - GEO.origine)   # coin de la fenêtre, depuis l'origine (degrés)
			m.set_shader_parameter("masque_etendue", _cotes.etendue)
			if _version_cotes != _cotes.version:
				m.set_shader_parameter("masque_cotes", _cotes.texture)
	if ok:
		_version_cotes = _cotes.version


## Niveau de la mer affiché (marée lissée, sans vague) ; 0 tant qu'aucun état de la mer n'est connu.
func niveau() -> float:
	return 0.0 if is_nan(_niveau) else _niveau


## (1.99.1) Demi-largeur de la flottaison du voilier tous les 0,3025 m (même table que dans mer.gdshader), de l'arrière à l'étrave.
const FLOTTAISON: PackedFloat32Array = [0.45, 0.45, 0.45, 0.669, 0.846, 0.983, 1.096, 1.192, 1.277, 1.351, 1.414, 1.471, 1.521, 1.564, 1.601, 1.631, 1.655, 1.673, 1.686, 1.694, 1.696, 1.692, 1.68, 1.659, 1.629, 1.588, 1.536, 1.472, 1.396, 1.307, 1.203, 1.076, 0.932, 0.761, 0.558, 0.321, 0.3, 0.45, 0.45, 0.45, 0.45]
const MARGE_COQUE := 0.2                                 # marge (m) autour de la flottaison, comme dans le shader
var _voilier_present := false                            # un voilier est tout près
var _voilier_xz := Vector2.ZERO                          # son milieu (x, z)
var _voilier_cap := 0.0                                  # son cap (rad)


## (1.99.1) Vrai si (x, z) est dans la coque du voilier : là, il n'y a pas d'eau (ni pour le jeu : on n'y nage pas, on n'y est pas mouillé).
func dans_coque(x: float, z: float) -> bool:
	if not _voilier_present:
		return false
	var d := Vector2(x, z) - _voilier_xz
	var c := cos(_voilier_cap)
	var sn := sin(_voilier_cap)
	var lx := c * d.x - sn * d.y                         # repère du bateau (même calcul que le shader)
	var ly := sn * d.x + c * d.y
	var k := (-ly + 6.05) / 0.3025                       # numéro de station (0 arrière, 40 étrave)
	if k <= 0.0 or k >= 40.0:
		return false
	var i := int(floor(k))
	var demi: float = lerpf(FLOTTAISON[i], FLOTTAISON[i + 1], k - float(i))
	return absf(lx) < demi + MARGE_COQUE


## Hauteur de la surface de la mer en (x, z) pour le jeu : comme `surface_libre`, mais -INF dans la coque du voilier.
func surface(x: float, z: float) -> float:
	if dans_coque(x, z):
		return -INF
	return surface_libre(x, z)


## Hauteur de la surface de la mer en (x, z) : marée + vague (sans vague au-delà de la mer proche).
## -INF sur la terre (d'après le trait de côte) : on n'y nage pas.
func surface_libre(x: float, z: float) -> float:
	var ll := GEO.lat_lon(x, z)
	if _cotes.est_mer(ll.x, ll.y) == 0:
		return -INF
	var n := niveau()                                  # marée, sans vague
	if absf(x - _proche.global_position.x) > _debut_fondu or absf(z - _proche.global_position.z) > _debut_fondu:
		return n
	return n + VAGUES.hauteur(_liste, _phases, x, z)


## Le voilier est (ou n'est plus) près du joueur : la mer n'est pas dessinée dans sa coque (x, z du milieu, cap en radians).
func regler_voilier(present: bool, x: float, z: float, cap: float) -> void:
	_voilier_present = present
	_voilier_xz = Vector2(x, z)
	_voilier_cap = cap
	for m: ShaderMaterial in [_m_proche, _m_loin]:
		m.set_shader_parameter("voilier_present", present)
		m.set_shader_parameter("voilier", Vector3(x, z, cap))


## Vrai si ce point est sous la surface de la mer.
func sous_l_eau(p: Vector3) -> bool:
	return p.y < surface(p.x, p.z)
