# Cache la tête du personnage en vue à la première personne (la caméra est dans la tête :
# sans cela on verrait l'intérieur du crâne). Modificateur du squelette : il passe après
# l'animation à chaque image et réduit l'os de la tête à presque rien.
extends SkeletonModifier3D

## Vrai : tête cachée (1re personne) ; faux : tête visible (3e personne).
var cachee := true
var _os := -1   # numéro de l'os de la tête dans le squelette


func _process_modification() -> void:
	var squelette := get_skeleton()
	if squelette == null:
		return
	if _os < 0:
		_os = squelette.find_bone("DEF-head")              # trouvé une fois pour toutes
	if _os >= 0 and cachee:
		squelette.set_bone_pose_scale(_os, Vector3(0.001, 0.001, 0.001))   # tête réduite à un point
