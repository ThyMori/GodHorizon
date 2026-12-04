# Vie animale autour du joueur :
# - vols d'oiseaux, selon le lieu, l'heure et la météo : mouettes qui tournoient au-dessus de la côte,
#   corbeaux qui traversent la campagne, nuées d'étourneaux au crépuscule l'hiver, chauves-souris la nuit ;
# - troupeaux dans les prés (troupeaux.gd, posés par le terrain avec chaque morceau), gardés ici pour le son.
# Les oiseaux sont tous dans un seul MultiMesh (un seul dessin) ; leurs ailes battent dans le shader.
extends Node3D

const SHADER := preload("res://shaders/oiseau.gdshader")
const OCC := preload("res://scripts/occupation.gd")   # numéros des sols
const MAXI := 180                  # oiseaux au plus en même temps
const DISTANCE_MAXI := 700.0       # un vol plus loin que ça disparaît
enum { MOUETTE, CORBEAU, ETOURNEAU, CHAUVE_SOURIS }
# Taille (envergure, m), battements par seconde, vitesse du vol (m/s).
const ENVERGURE := [1.2, 0.95, 0.38, 0.3]
const BATTEMENTS := [2.2, 3.2, 9.0, 11.0]

@onready var _monde := get_parent()
@onready var _ambiance = _monde.get_node("Ambiance_meteo")
@onready var _meteo = _monde.get_node("Meteo")
@onready var _terrain = _monde.get_node("Terrain")
@onready var _occupation = _monde.get_node("Occupation")
@onready var _camera: Camera3D = _monde.get_node("Joueur/Tete/Camera")

var _multi := MultiMesh.new()
var _vue := MultiMeshInstance3D.new()
var _vols := []                     # chaque vol : {"espece", "centre", "vitesse", "oiseaux", "age", "duree"}
var _attente := 1.0                 # secondes avant de revoir quels vols il faut
var _temps := 0.0
var _troupeaux := {}                # Vector2i (morceau) → [[centre, genre], …]


func _ready() -> void:
	_multi.transform_format = MultiMesh.TRANSFORM_3D
	_multi.use_custom_data = true                        # battement, vitesse des ailes, vol plané, espèce
	_multi.mesh = _modele()
	_multi.instance_count = MAXI
	_multi.visible_instance_count = 0
	_vue.multimesh = _multi
	_vue.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF   # trop petits pour une ombre visible
	_vue.extra_cull_margin = 2000.0                      # les oiseaux bougent : la boîte du MultiMesh ne suit pas
	var m := ShaderMaterial.new()
	m.shader = SHADER
	_vue.material_override = m
	add_child(_vue)


# Petit modèle d'oiseau d'un mètre d'envergure, bec vers -z : corps en double cône, deux ailes, queue.
# Couleur des points : r = 1 sur les ailes, g = 1 au bout des ailes (lu par oiseau.gdshader).
func _modele() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var corps := Color(0, 0, 0)
	var aile := Color(1, 0, 0)
	var bout := Color(1, 1, 0)
	var bec := Vector3(0, 0, -0.25)
	var queue := Vector3(0, 0, 0.2)
	var anneau := [Vector3(0.05, 0, -0.05), Vector3(0, 0.045, -0.05), Vector3(-0.05, 0, -0.05), Vector3(0, -0.04, -0.05)]
	for i in 4:
		var a: Vector3 = anneau[i]
		var b: Vector3 = anneau[(i + 1) % 4]
		for tri: Array in [[bec, a, b], [queue, b, a]]:            # avant et arrière du corps
			var n: Vector3 = (tri[1] - tri[0]).cross(tri[2] - tri[0]).normalized()
			for q in tri:
				st.set_color(corps)
				st.set_normal(n)
				st.add_vertex(q)
	# Ailes (deux parties : intérieur, puis bout) et queue en éventail, à plat.
	var morceaux := []
	for c: float in [-1.0, 1.0]:
		morceaux.append([Vector3(0.03 * c, 0, -0.08), Vector3(0.33 * c, 0, -0.05), Vector3(0.33 * c, 0, 0.09), Vector3(0.03 * c, 0, 0.08), aile, aile])
		morceaux.append([Vector3(0.33 * c, 0, -0.05), Vector3(0.5 * c, 0, 0.0), Vector3(0.5 * c, 0, 0.07), Vector3(0.33 * c, 0, 0.09), aile, bout])
	morceaux.append([Vector3(0.02, 0, 0.12), Vector3(0.07, 0, 0.3), Vector3(-0.07, 0, 0.3), Vector3(-0.02, 0, 0.12), corps, corps])
	for m in morceaux:
		var couleurs := [m[4], m[5], m[5], m[4]]             # dégradé vers le bout de l'aile
		for i: int in [0, 1, 2, 0, 2, 3]:
			st.set_color(couleurs[i])
			st.set_normal(Vector3.UP)
			st.add_vertex(m[i])
	return st.commit()


## Troupeaux d'un morceau (troupeaux.gd), pour les entendre de près.
func ajouter_troupeaux(k: Vector2i, liste: Array) -> void:
	_troupeaux[k] = liste


## Oublie les troupeaux d'un morceau retiré.
func retirer_troupeaux(k: Vector2i) -> void:
	_troupeaux.erase(k)


## Oublie tout (téléportation) : troupeaux et vols repartent du nouveau lieu.
func vider() -> void:
	_troupeaux.clear()
	_vols.clear()
	_attente = 1.0


## Un animal proche du joueur, au hasard (moins de « portee » mètres) : [position, genre], ou [] s'il n'y en a pas.
## Genres : « mouette », « corbeau », « vache », « mouton », « cheval ».
func animal_proche(p: Vector3, portee: float) -> Array:
	var choix := []
	for v in _vols:
		if v["espece"] <= CORBEAU and (v["centre"] as Vector3).distance_to(p) < portee:
			choix.append([v["centre"], "mouette" if v["espece"] == MOUETTE else "corbeau"])
	for k in _troupeaux:
		for t in _troupeaux[k]:
			if (t[0] as Vector3).distance_to(p) < portee:
				choix.append(t)
	return choix[randi() % choix.size()] if not choix.is_empty() else []


func _process(delta: float) -> void:
	_temps += delta
	var p := _camera.global_position
	_attente -= delta
	if _attente <= 0.0:
		_attente = 4.0
		_renouveler(p)
	var n := 0
	for v in _vols:
		v["age"] += delta
		v["centre"] += v["vitesse"] * delta
		var ici: Vector3 = v["centre"]
		for o in v["oiseaux"]:
			if n >= MAXI:
				break
			var avant: Vector3 = o["pos"]
			var pos := _position(v, o, delta)
			o["pos"] = pos
			var vers := pos - avant
			if vers.length() > 0.001:
				o["cap"] = (o["cap"] as Vector3).lerp(vers.normalized(), clampf(delta * 6.0, 0.0, 1.0))   # tourne en douceur
			var cap: Vector3 = o["cap"]
			if cap.length() < 0.01 or absf(cap.normalized().y) > 0.97:
				cap = Vector3(cap.x, 0.0, cap.z) if Vector2(cap.x, cap.z).length() > 0.01 else Vector3.FORWARD   # jamais à la verticale
			var base := Basis.looking_at(cap.normalized(), Vector3.UP)   # le bec (-z) dans le sens du vol
			var taille: float = ENVERGURE[v["espece"]] * o["taille"]
			_multi.set_instance_transform(n, Transform3D(base.scaled(Vector3.ONE * taille), pos))
			_multi.set_instance_custom_data(n, o["donnees"])     # les places changent quand un vol disparaît
			n += 1
		if ici.distance_to(p) > DISTANCE_MAXI:
			v["age"] = v["duree"] + 1.0                       # trop loin : il sera retiré
	_multi.visible_instance_count = n
	_vols = _vols.filter(func(v): return v["age"] < v["duree"])


# Position d'un oiseau selon le vol de son espèce.
func _position(v: Dictionary, o: Dictionary, delta: float) -> Vector3:
	var c: Vector3 = v["centre"]
	o["angle"] += o["tour"] * delta
	var a: float = o["angle"]
	match v["espece"]:
		MOUETTE:                                             # grands cercles lents, montées et descentes
			return c + Vector3(cos(a) * o["rayon"], o["haut"] + sin(a * 0.6 + o["phase"]) * 4.0, sin(a) * o["rayon"])
		CORBEAU:                                             # en file lâche, qui ondule un peu
			return c + o["place"] + Vector3(sin(_temps * 0.8 + o["phase"]) * 2.0, sin(_temps * 1.3 + o["phase"]) * 1.5, 0)
		ETOURNEAU:                                           # nuée qui se déforme sans cesse
			var place: Vector3 = o["place"]
			var tourne := Basis(Vector3.UP, _temps * 0.35 + sin(_temps * 0.2) * 1.5) * Basis(Vector3.RIGHT, sin(_temps * 0.27) * 0.8)
			var souffle := 1.0 + 0.45 * sin(_temps * 0.6 + place.x * 0.08)
			return c + tourne * place * souffle
		_:                                                   # chauve-souris : vol rapide et haché
			return c + Vector3(cos(a) * o["rayon"] + sin(_temps * 5.0 + o["phase"]) * 1.2,
				o["haut"] + sin(_temps * 3.1 + o["phase"]) * 1.5, sin(a * 1.3) * o["rayon"])


# Revoit les vols nécessaires selon le lieu, l'heure, la saison et la météo.
func _renouveler(p: Vector3) -> void:
	var hauteur: float = _ambiance.hauteur_soleil
	var jour := hauteur > -2.0
	var mauvais: bool = _meteo.pluie > 0.4 or _ambiance.force_vent > 15.0
	var compte := [0, 0, 0, 0]
	for v in _vols:
		compte[v["espece"]] += 1
	if mauvais:
		return                                               # tempête, grosse pluie : tout le monde s'abrite
	# Mouettes : au-dessus de la mer ou de la côte, si la mer est à moins de 500 m.
	if jour and compte[MOUETTE] < 2:
		var mer = _mer_proche(p)
		if mer != null and randf() < 0.6:
			_ajouter(MOUETTE, mer + Vector3(randf_range(-60, 60), 0, randf_range(-60, 60)), randi_range(4, 12), 240.0)
	# Corbeaux : traversent la campagne de temps en temps.
	if jour and compte[CORBEAU] < 1 and randf() < 0.25 and _campagne(p):
		var a := randf() * TAU
		var depart := p + Vector3(cos(a), 0, sin(a)) * 380.0
		var vitesse := (p - depart).normalized() * 11.0 + Vector3(randf_range(-2, 2), 0, randf_range(-2, 2))
		vitesse.y = 0.0
		_ajouter(CORBEAU, depart, randi_range(3, 9), 90.0, vitesse)
	# Étourneaux : grandes nuées au crépuscule, d'octobre à mars.
	var mois: int = Time.get_datetime_dict_from_unix_time(int(_monde.get_node("Temps").maintenant()))["month"]
	if hauteur > -5.0 and hauteur < 4.0 and (mois >= 10 or mois <= 3) and compte[ETOURNEAU] < 1 and randf() < 0.3:
		var a := randf() * TAU
		_ajouter(ETOURNEAU, p + Vector3(cos(a), 0, sin(a)) * randf_range(250, 400), 90, 300.0,
			Vector3(cos(a + 1.6), 0, sin(a + 1.6)) * 3.0)
	# Chauves-souris : la nuit par temps calme, en ville ou près des arbres.
	if hauteur < -6.0 and _meteo.temperature > 8.0 and compte[CHAUVE_SOURIS] < 1 and randf() < 0.4:
		var a := randf() * TAU
		_ajouter(CHAUVE_SOURIS, p + Vector3(cos(a), 0, sin(a)) * randf_range(15, 40), randi_range(2, 5), 120.0)


# Crée un vol de « nombre » oiseaux autour de « lieu » (posé au-dessus du sol), qui dure « duree » secondes.
func _ajouter(espece: int, lieu: Vector3, nombre: int, duree: float, vitesse := Vector3.ZERO) -> void:
	var sol: float = maxf(_terrain.hauteur(lieu.x, lieu.z), 0.0)
	var altitude: float = [randf_range(14, 35), randf_range(25, 50), randf_range(40, 80), randf_range(4, 9)][espece]   # hauteur du vol
	var centre := Vector3(lieu.x, sol + altitude, lieu.z)
	var oiseaux := []
	for i in nombre:
		var o := {"angle": randf() * TAU, "phase": randf() * TAU, "taille": randf_range(0.85, 1.15),
			"tour": randf_range(0.08, 0.2) * (1.0 if randf() < 0.5 else -1.0), "rayon": randf_range(15, 55),
			"haut": randf_range(-6, 6), "place": Vector3.ZERO, "pos": centre, "cap": Vector3.FORWARD}
		# Données du shader : décalage du battement, battements par seconde, vol plané (les mouettes planent surtout), espèce.
		var plane := 1.0 if espece == MOUETTE and randf() < 0.7 else 0.0
		o["donnees"] = Color(randf(), BATTEMENTS[espece] * randf_range(0.85, 1.15), plane, espece / 8.0)
		if espece == CORBEAU:
			o["place"] = Vector3(randf_range(-12, 12), randf_range(-4, 4), randf_range(-12, 12))
		elif espece == ETOURNEAU:
			o["place"] = Vector3(randf_range(-1, 1), randf_range(-0.5, 0.5), randf_range(-1, 1)).normalized() * randf_range(5, 35)
		elif espece == CHAUVE_SOURIS:
			o["tour"] = randf_range(1.5, 3.0) * (1.0 if randf() < 0.5 else -1.0)
			o["rayon"] = randf_range(3, 9)
			o["haut"] = randf_range(-1, 2)
		oiseaux.append(o)
	var n := 0
	for v in _vols:
		n += v["oiseaux"].size()
	if n + nombre > MAXI:
		return                                               # déjà assez d'oiseaux à l'écran
	_vols.append({"espece": espece, "centre": centre, "vitesse": vitesse, "oiseaux": oiseaux, "age": 0.0, "duree": duree})


# Un point de mer (altitude < 0,3 m) à moins de 500 m, ou null.
func _mer_proche(p: Vector3):
	for d: float in [0.0, 150.0, 300.0, 500.0]:
		for i in 8:
			var a := i * TAU / 8.0
			var q := p + Vector3(cos(a), 0, sin(a)) * d
			if _terrain.hauteur(q.x, q.z) < 0.3 and _occupation.classe(q.x, q.z) in [OCC.MER, OCC.INCONNU, OCC.SABLE]:
				return q
	return null


# Vrai si les alentours sont surtout des champs et des prés.
func _campagne(p: Vector3) -> bool:
	var champs := 0
	for i in 8:
		var a := i * TAU / 8.0
		var cl: int = _occupation.classe(p.x + cos(a) * 120.0, p.z + sin(a) * 120.0)
		if cl == OCC.CHAMP or cl == OCC.PRAIRIE or cl == OCC.INCONNU:
			champs += 1
	return champs >= 4
