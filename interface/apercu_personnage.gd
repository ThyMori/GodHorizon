# Aperçu du personnage (1.68.0) pour la fenêtre du sac : le même modèle que dans le monde (joueur/corps.gd),
# dessiné à part dans un petit monde 3D (SubViewport) avec les habits portés, qu'on tourne en glissant la souris.
# Il ne dessine que fenêtre ouverte (`afficher`), jamais en jeu.
extends SubViewportContainer

const MODELE := "res://modeles/personnage_neuf/personnage.glb"   # le même modèle que le personnage du monde
const PEAU := preload("res://joueur/personnage.gdshader")    # peau du modèle + habits peints par-dessus
const CORPS := preload("res://joueur/corps.gd")              # emplacements d'habits peints
const APPARENCE := preload("res://joueur/apparence.gd")      # (1.79.0) cheveux, barbe, yeux, teint
const VISAGE := preload("res://noyau/visage.gd")             # (1.79.0) visage par défaut
const ACCESSOIRES := preload("res://joueur/accessoires.gd")   # bonnet, gants, manteau (comme dans le jeu)

var _vue: SubViewport                                     # le petit monde
var _pivot: Node3D                                        # tourne avec la souris
var _peau: Array[ShaderMaterial] = []                     # matières de la peau et des habits
var _apparence                                            # (1.79.0) cheveux, barbe, yeux, teint (joueur/apparence.gd)
var _camera: Camera3D                                     # sa position change pour le gros plan du visage
var _de_face := false                                     # gros plan du visage (écran du miroir)
var _squelette: Skeleton3D                                # squelette du modèle (accessoires)


func _ready() -> void:
	stretch = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	_vue = SubViewport.new()
	_vue.own_world_3d = true                              # monde à part : le soleil et la pluie du jeu n'y sont pas
	_vue.transparent_bg = true
	_vue.msaa_3d = Viewport.MSAA_2X
	_vue.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(_vue)
	var env := Environment.new()                          # lumière ambiante douce (pas de ciel)
	env.background_mode = Environment.BG_CLEAR_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.62, 0.64, 0.66)
	env.ambient_light_energy = 0.8
	var monde_env := WorldEnvironment.new()
	monde_env.environment = env
	_vue.add_child(monde_env)
	var soleil := DirectionalLight3D.new()                # lumière de face, un peu de côté
	soleil.rotation_degrees = Vector3(-30.0, 25.0, 0.0)
	soleil.light_energy = 1.1
	_vue.add_child(soleil)
	_camera = Camera3D.new()
	_camera.fov = 30.0
	_camera.position = Vector3(0.0, 0.95, 4.6)
	_vue.add_child(_camera)
	_pivot = Node3D.new()
	_vue.add_child(_pivot)
	var scene := load(MODELE) as PackedScene
	if scene == null:
		return                                            # pas de modèle : l'aperçu reste vide
	var modele := scene.instantiate() as Node3D
	_pivot.add_child(modele)
	for n: Node in modele.find_children("*", "MeshInstance3D", true, false):
		_habiller(n as MeshInstance3D)
	_apparence = APPARENCE.new(modele, _peau)             # (1.79.0) visage du personnage
	_apparence.appliquer(VISAGE.defaut())
	var squelettes := modele.find_children("*", "Skeleton3D", true, false)
	if not squelettes.is_empty():
		_squelette = squelettes[0] as Skeleton3D
	var anim := modele.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if anim != null:
		for nom: StringName in anim.get_animation_list():
			if String(nom).to_lower().begins_with("idle"):    # debout, au repos (le nom perd son « _Loop » à l'import)
				anim.get_animation(nom).loop_mode = Animation.LOOP_LINEAR
				anim.play(nom)
				break


## Montre l'aperçu avec ces habits (emplacement peint → couleur, comme `corps.habits`) et ce visage (rangs de noyau/visage.gd).
func afficher(habits: Dictionary, portes: Dictionary = {}, visage: Dictionary = {}) -> void:
	if not visage.is_empty() and _apparence != null:
		_apparence.appliquer(visage)
	for m: ShaderMaterial in _peau:
		for e: String in CORPS.EMPLACEMENTS:
			m.set_shader_parameter("porte_" + e, habits.has(e))
			if habits.has(e):
				m.set_shader_parameter("couleur_" + e, habits[e])
	ACCESSOIRES.mettre(_squelette, portes)                # (1.71.0) bonnet, gants, manteau
	if _apparence != null:
		_apparence.couvrir(portes.has("tete"))            # (1.79.0) bonnet : pas de cheveux qui dépassent
	_vue.render_target_update_mode = SubViewport.UPDATE_ALWAYS


## (1.79.0) Gros plan du visage (écran du miroir) ou personnage en pied (sac).
func gros_plan(oui: bool) -> void:
	_de_face = oui
	if oui:
		_camera.fov = 15.0
		_camera.look_at_from_position(Vector3(0.0, 1.66, 2.0), Vector3(0.0, 1.66, 0.0))   # un peu plus bas : la barbe longue tient dans le cadre
	else:
		_camera.fov = 30.0
		_camera.position = Vector3(0.0, 0.95, 4.6)
		_camera.rotation = Vector3.ZERO


## Arrête de dessiner (fenêtre fermée).
func arreter() -> void:
	_vue.render_target_update_mode = SubViewport.UPDATE_DISABLED


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and (event.button_mask & MOUSE_BUTTON_MASK_LEFT) != 0:
		_pivot.rotate_y((event as InputEventMouseMotion).relative.x * 0.012)   # glisser = tourner autour du personnage


# Peau texturée et habits peints (comme joueur/corps.gd).
func _habiller(mi: MeshInstance3D) -> void:
	if mi.mesh == null:
		return
	for s: int in mi.mesh.get_surface_count():
		var importee := mi.mesh.surface_get_material(s) as StandardMaterial3D
		if importee == null:
			continue
		if importee.resource_name.contains("Superhero"):
			var matiere := ShaderMaterial.new()
			matiere.shader = PEAU
			matiere.set_shader_parameter("peau", importee.albedo_texture)
			matiere.set_shader_parameter("relief_peau", importee.normal_texture)
			matiere.set_shader_parameter("rugosite", importee.roughness_texture)
			mi.set_surface_override_material(s, matiere)
			_peau.append(matiere)
