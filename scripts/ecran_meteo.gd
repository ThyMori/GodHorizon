# Gouttes et flocons sur l'écran (effet « objectif mouillé »), réglés par ambiance.gd.
# Un rectangle qui couvre toute la fenêtre, dessiné par shaders/ecran_meteo.gdshader.
extends ColorRect

const SHADER := preload("res://shaders/ecran_meteo.gdshader")   # dessin des gouttes et flocons


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE      # ne bloque pas la souris
	material = ShaderMaterial.new()
	(material as ShaderMaterial).shader = SHADER
	visible = false                                 # rien à dessiner par temps sec


## Quantité d'eau et de neige sur l'écran (0 à 1).
func regler(eau: float, neige: float) -> void:
	visible = eau > 0.01 or neige > 0.01            # pas de calcul du tout par temps sec
	if not visible:
		return
	position = Vector2.ZERO                         # couvre toute la fenêtre
	size = get_viewport().get_visible_rect().size
	(material as ShaderMaterial).set_shader_parameter("pluie", eau)
	(material as ShaderMaterial).set_shader_parameter("neige", neige)
