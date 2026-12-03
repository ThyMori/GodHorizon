# Pluie ou neige autour du joueur, selon la météo. Des particules tombent d'une zone
# de 50 m × 50 m placée au-dessus de la caméra, qui la suit.
extends GPUParticles3D

var _goutte := QuadMesh.new()                 # forme d'une goutte (trait fin)
var _flocon := QuadMesh.new()                 # forme d'un flocon (petit carré)
var _matiere_goutte := StandardMaterial3D.new()
var _matiere_flocon := StandardMaterial3D.new()
var _mouvement := ParticleProcessMaterial.new()  # règles de déplacement des particules
var _neige := false                           # mode actuel


func _ready() -> void:
	amount = 8000                              # nombre maximal de particules
	lifetime = 2.2                             # durée de vie d'une goutte (secondes)
	local_coords = false                       # les gouttes restent dans le monde quand la caméra bouge
	emitting = false
	visibility_aabb = AABB(Vector3(-30, -40, -30), Vector3(60, 60, 60))  # zone de visibilité
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_mouvement.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	_mouvement.emission_box_extents = Vector3(25, 1, 25)   # zone de départ
	_mouvement.gravity = Vector3(0, -2, 0)                 # légère accélération
	process_material = _mouvement
	_goutte.size = Vector2(0.015, 0.6)                     # trait fin et allongé
	_flocon.size = Vector2(0.05, 0.05)
	for m in [_matiere_goutte, _matiere_flocon]:
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED   # pas d'ombrage : juste une couleur
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA      # semi-transparent
	_matiere_goutte.albedo_color = Color(0.75, 0.8, 0.9, 0.35)
	_matiere_goutte.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y  # trait vertical tourné vers la caméra
	_matiere_flocon.albedo_color = Color(1, 1, 1, 0.85)
	_matiere_flocon.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED  # toujours face à la caméra
	_goutte.material = _matiere_goutte
	_flocon.material = _matiere_flocon
	_choisir(false)


# Passe en mode pluie ou neige.
func _choisir(neige: bool) -> void:
	_neige = neige
	draw_pass_1 = _flocon if neige else _goutte
	lifetime = 12.0 if neige else 2.2                          # la neige tombe lentement
	_mouvement.initial_velocity_min = 1.0 if neige else 9.0
	_mouvement.initial_velocity_max = 1.8 if neige else 11.0
	_mouvement.spread = 25.0 if neige else 3.0                 # la neige virevolte


## Met à jour selon la météo : intensité (0 à 1), neige ou non, vent (vers où, en m/s), position de la caméra.
func regler(intensite: float, neige: bool, vent: Vector2, camera: Vector3) -> void:
	if neige != _neige:
		_choisir(neige)
	emitting = intensite > 0.02                                # rien sous un seuil
	amount_ratio = clampf(intensite, 0.05, 1.0)                # part des particules utilisées
	var pousse := vent * (0.3 if neige else 0.08)              # le vent incline la pluie, emporte la neige
	_mouvement.direction = Vector3(pousse.x, -1.0, pousse.y).normalized()
	global_position = camera + Vector3(0, 14, 0)               # au-dessus de la caméra
