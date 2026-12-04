# Lumières de la nuit : lampadaires, fenêtres allumées et lampe torche (touche L).
# - Les lampes des lampadaires (lampadaires.gd) brillent dès que le soleil se couche. Pour qu'elles
#   éclairent vraiment la rue, on pose de vraies lumières (OmniLight3D, sans ombre) sur les plus proches
#   du joueur seulement : beaucoup de lumières coûteraient cher sur un portable.
# - Les lampes des lampadaires abandonnés clignotent par deux groupes : la lampe et sa lumière ensemble.
# - Une part des fenêtres s'allume selon l'heure locale (beaucoup le soir, peu au milieu de la nuit).
# - La lampe torche est un projecteur (SpotLight3D) accroché à la caméra, avec ombres.
extends Node

const NOMBRE := 14                 # vraies lumières posées autour du joueur au plus
const PORTEE := 85.0               # au-delà, les lampes brillent mais n'éclairent plus le sol
const SHADER_LAMPE := preload("res://shaders/lampadaire.gdshader")
# Part des fenêtres allumées selon l'heure locale : [heure, part], reliés en ligne droite.
const FENETRES := [[0.0, 0.15], [1.0, 0.08], [5.0, 0.06], [6.5, 0.3], [8.5, 0.25], [12.0, 0.1],
	[17.0, 0.35], [19.0, 0.5], [22.0, 0.45], [24.0, 0.15]]

## Matière des mâts (couleur des points), partagée par tous les lampadaires.
var matiere_metal := StandardMaterial3D.new()
## Matière des lampes (shaders/lampadaire.gdshader), partagée : un seul réglage les allume toutes.
var matiere_lampe := ShaderMaterial.new()
## 0 le jour, 1 la nuit : lampes et fenêtres.
var allumage := 0.0

@onready var _monde: Node3D = get_parent()
@onready var _ambiance = _monde.get_node("Ambiance_meteo")         # hauteur du soleil
@onready var _temps = _monde.get_node("Temps")                     # heure locale (fenêtres)
@onready var _camera: Camera3D = _monde.get_node("Joueur/Tete/Camera")

var _lampes := {}                   # Vector2i (morceau) → [[position, couleur, groupe], …]
var _lumieres: Array[OmniLight3D] = []
var _choisies := []                 # lampe suivie par chaque vraie lumière : [position, couleur, groupe] ou null
var _limite := PORTEE               # distance où les vraies lumières s'éteignent (fondu sans saut)
var _attente_choix := 0.0           # secondes avant de rechoisir les lampes les plus proches
var _attente_fenetres := 0.0        # secondes avant de recalculer les fenêtres allumées
var _groupes := [1.0, 1.0]          # état des deux groupes de lampes qui clignotent
var _bascule := [0.0, 0.0]          # secondes avant que chaque groupe change d'état
var _torche := SpotLight3D.new()


func _ready() -> void:
	matiere_metal.vertex_color_use_as_albedo = true      # la couleur vient des sommets (gris, noir, rouille)
	matiere_metal.vertex_color_is_srgb = true
	matiere_metal.roughness = 0.6
	matiere_metal.metallic = 0.5
	matiere_lampe.shader = SHADER_LAMPE
	for i in NOMBRE:
		var l := OmniLight3D.new()
		l.shadow_enabled = false                         # pas d'ombres : elles coûteraient trop
		l.light_specular = 0.4
		l.light_volumetric_fog_energy = 0.6              # halo dans la brume
		l.visible = false
		add_child(l)
		_lumieres.append(l)
		_choisies.append(null)
	# Lampe torche : faisceau de 44°, portée 35 m, ombres (les objets éclairés en projettent).
	_torche.spot_range = 35.0
	_torche.spot_angle = 22.0
	_torche.spot_angle_attenuation = 0.8                 # bord du faisceau adouci
	_torche.light_energy = 5.0
	_torche.light_color = Color(1.0, 0.93, 0.82)         # ampoule à incandescence, un peu jaune
	_torche.shadow_enabled = true
	_torche.light_volumetric_fog_energy = 0.4
	_torche.position = Vector3(0.12, -0.12, 0.0)         # tenue un peu à droite, sous les yeux
	_torche.visible = false
	_camera.add_child.call_deferred(_torche)
	var touche := InputEventKey.new()
	touche.physical_keycode = KEY_L                      # même place sur AZERTY et QWERTY
	if not InputMap.has_action("lampe"):
		InputMap.add_action("lampe")
	InputMap.action_add_event("lampe", touche)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("lampe") and not event.is_echo():
		_torche.visible = not _torche.visible            # allume ou éteint la lampe torche


## Lampes d'un morceau (lampadaires.lumieres), remplace les précédentes de ce morceau.
func ajouter(k: Vector2i, liste: Array) -> void:
	_lampes[k] = liste
	_attente_choix = 0.0


## Oublie les lampes d'un morceau retiré.
func retirer(k: Vector2i) -> void:
	_lampes.erase(k)


## Oublie toutes les lampes (téléportation).
func vider() -> void:
	_lampes.clear()
	_attente_choix = 0.0


func _process(delta: float) -> void:
	# Les lampes s'allument quand le soleil passe sous l'horizon, s'éteignent quand il remonte.
	allumage = 1.0 - smoothstep(-3.0, 3.0, _ambiance.hauteur_soleil)
	_clignoter(delta)
	matiere_lampe.set_shader_parameter("allumage", allumage)
	matiere_lampe.set_shader_parameter("groupe_1", _groupes[0])
	matiere_lampe.set_shader_parameter("groupe_2", _groupes[1])
	_attente_fenetres -= delta
	if _attente_fenetres <= 0.0:
		_attente_fenetres = 1.0
		var t: float = _temps.maintenant() + _temps.ecart_local()
		var heure := fposmod(t / 3600.0, 24.0)           # heure locale, avec les minutes
		_monde.get_node("Terrain").regler_fenetres_bati(allumage, part_fenetres(heure))
	if allumage <= 0.0:
		for l in _lumieres:
			l.visible = false                            # en plein jour : aucune lumière à calculer
		return
	_attente_choix -= delta
	if _attente_choix <= 0.0:
		_attente_choix = 0.25
		_choisir()
	var oeil := _camera.global_position
	for i in NOMBRE:
		var l := _lumieres[i]
		var lampe = _choisies[i]
		if lampe == null:
			l.visible = false
			continue
		var d := oeil.distance_to(lampe[0])
		var fondu := 1.0 - smoothstep(_limite * 0.7, _limite, d)   # s'éteint doucement avant d'être remplacée
		var marche: float = 1.0 if lampe[2] == 0 else _groupes[lampe[2] - 1]
		l.light_energy = (1.6 if lampe[1].g < 0.7 else 2.6) * allumage * fondu * marche
		l.visible = l.light_energy > 0.01


# Pose les vraies lumières sur les lampes les plus proches du joueur.
func _choisir() -> void:
	var oeil := _camera.global_position
	var proches := []                                    # [distance, lampe]
	for k in _lampes:
		var centre := Vector2((k.x + 0.5) * 256.0, (k.y + 0.5) * 256.0)
		if centre.distance_to(Vector2(oeil.x, oeil.z)) > PORTEE + 190.0:
			continue                                     # morceau trop loin (190 m = demi-diagonale)
		for lampe in _lampes[k]:
			var d: float = oeil.distance_to(lampe[0])
			if d < PORTEE:
				proches.append([d, lampe])
	proches.sort_custom(func(a, b): return a[0] < b[0])
	# S'il y a plus de lampes que de lumières, celles-ci s'éteignent avant la première lampe laissée de côté.
	_limite = proches[NOMBRE][0] if proches.size() > NOMBRE else PORTEE
	for i in NOMBRE:
		var l := _lumieres[i]
		if i >= proches.size():
			_choisies[i] = null
			continue
		var lampe: Array = proches[i][1]
		_choisies[i] = lampe
		l.position = lampe[0]
		l.light_color = lampe[1]
		var lanterne: bool = lampe[1].g < 0.7            # lanterne : lumière plus orangée, plus basse
		l.omni_range = 11.0 if lanterne else 19.0


# Fait clignoter les deux groupes de lampes abandonnées : longs moments allumés, coupures brèves.
func _clignoter(delta: float) -> void:
	for g in 2:
		_bascule[g] -= delta
		if _bascule[g] <= 0.0:
			_groupes[g] = 0.0 if _groupes[g] > 0.5 else 1.0
			if _groupes[g] > 0.5:
				_bascule[g] = randf_range(0.05, 2.5) if randf() < 0.7 else randf_range(0.04, 0.12)   # allumée
			else:
				_bascule[g] = randf_range(0.03, 0.35)    # coupure


## Part des fenêtres allumées (0 à 1) à une heure locale donnée (0 à 24).
static func part_fenetres(heure: float) -> float:
	for i in FENETRES.size() - 1:
		var a: Array = FENETRES[i]
		var b: Array = FENETRES[i + 1]
		if heure >= a[0] and heure <= b[0]:
			return lerpf(a[1], b[1], (heure - a[0]) / (b[0] - a[0]))
	return 0.15
