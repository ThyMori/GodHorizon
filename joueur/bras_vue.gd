# Bras et mains visibles en bas de l'écran à la 1re personne (comme dans Road to Vostok).
# Modificateur du squelette : après l'animation (marche, course…), chaque bras est replié par
# « cinématique inverse à deux os » (épaule → coude → poignet) pour que le poignet arrive à un
# point fixe devant la caméra. Les mains suivent ainsi le regard haut-bas, mais pas le regard
# libre (Alt) : elles restent devant le corps. Pose réglée dans un rendu de test (Three.js).
extends SkeletonModifier3D

## Point du poignet droit dans le repère du regard (x à droite, y en haut, -z devant), en mètres.
## Le gauche est le symétrique.
const POIGNET := Vector3(0.20, -0.25, -0.37)
## Direction vers laquelle pointent les coudes (vers le bas, un peu dehors, un peu en arrière).
const COUDE := Vector3(0.5, -1.0, 0.3)
## Rotation de l'avant-bras sur lui-même (dos de la main vers le haut), en degrés.
const ROULIS := -30.0

## Petit décalage des mains à chaque image (balancement de la marche), réglé par corps.gd.
var balancement := Vector3.ZERO
var _joueur: Node3D                 # le joueur (cap du corps)
var _tete: Node3D                   # la tête (inclinaison haut-bas du regard)
var _os := {}                       # numéros des os : bras, avant-bras, main de chaque côté


## Donne au modificateur le joueur et sa tête (appelé par corps.gd).
func regler(joueur: Node3D, tete: Node3D) -> void:
	_joueur = joueur
	_tete = tete


func _process_modification() -> void:
	var squelette := get_skeleton()
	if squelette == null or _joueur == null:
		return
	if _os.is_empty():                                         # numéros cherchés une fois pour toutes
		for cote in ["l", "r"]:
			_os[cote] = [squelette.find_bone("upperarm_" + cote), squelette.find_bone("lowerarm_" + cote),
					squelette.find_bone("hand_" + cote)]
	# Repère du regard : cap du corps et inclinaison de la tête (sans le regard libre).
	var regard := Transform3D(_joueur.global_basis * Basis(Vector3.RIGHT, _tete.rotation.x), _tete.global_position)
	var vers_squelette := squelette.global_transform.affine_inverse()   # monde → repère du squelette
	for cote in ["r", "l"]:
		var signe := 1.0 if cote == "r" else -1.0             # le bras gauche est le symétrique
		var os_: Array = _os[cote]
		if os_[0] < 0 or os_[1] < 0 or os_[2] < 0:
			continue                                           # squelette inattendu : on ne touche à rien
		var cible := vers_squelette * (regard * (Vector3(POIGNET.x * signe, POIGNET.y, POIGNET.z) + balancement))
		var coude := vers_squelette.basis * (_joueur.global_basis * Vector3(COUDE.x * signe, COUDE.y, COUDE.z))
		_plier(squelette, os_[0], os_[1], os_[2], cible, coude, signe)


# Plie un bras pour que le poignet atteigne « cible » (repère du squelette), coude vers « pole ».
func _plier(sq: Skeleton3D, bras: int, avant_bras: int, main: int, cible: Vector3, pole: Vector3, signe: float) -> void:
	# Main droite dans le prolongement de l'avant-bras (sa pose de repos), poing de la marche gardé.
	sq.set_bone_pose_rotation(main, sq.get_bone_rest(main).basis.get_rotation_quaternion())
	var epaule := sq.get_bone_global_pose(bras).origin
	var coude0 := sq.get_bone_global_pose(avant_bras).origin
	var poignet0 := sq.get_bone_global_pose(main).origin
	var a := epaule.distance_to(coude0)                         # longueur du bras
	var b := coude0.distance_to(poignet0)                       # longueur de l'avant-bras
	var vers := cible - epaule
	# Distance épaule-poignet ramenée à ce que le bras peut atteindre.
	var d := clampf(vers.length(), absf(a - b) + 0.01, a + b - 0.01)
	var x := vers.normalized()                                  # axe épaule → poignet
	var y := (pole - x * pole.dot(x)).normalized()              # direction du coude, perpendiculaire
	var cos_a := (a * a + d * d - b * b) / (2.0 * a * d)         # loi des cosinus : angle à l'épaule
	var coude := epaule + x * (a * cos_a) + y * (a * sqrt(maxf(0.0, 1.0 - cos_a * cos_a)))
	_orienter(sq, bras, coude0 - epaule, coude - epaule)        # le bras pointe vers le nouveau coude
	var coude1 := sq.get_bone_global_pose(avant_bras).origin
	var poignet1 := sq.get_bone_global_pose(main).origin
	_orienter(sq, avant_bras, poignet1 - coude1, cible - coude1)   # l'avant-bras pointe vers la cible
	# Avant-bras tourné sur lui-même : dos de la main vers le haut, pouces vers l'intérieur.
	var pose := sq.get_bone_global_pose(avant_bras)
	var axe := (cible - coude1).normalized()
	pose.basis = Basis(axe, deg_to_rad(ROULIS * signe)) * pose.basis
	sq.set_bone_global_pose(avant_bras, pose)


# Tourne l'os « n » (repère du squelette) pour que la direction « de » devienne « vers ».
func _orienter(sq: Skeleton3D, n: int, de: Vector3, vers: Vector3) -> void:
	if de.length() < 0.0001 or vers.length() < 0.0001:
		return
	var pose := sq.get_bone_global_pose(n)
	pose.basis = Basis(Quaternion(de.normalized(), vers.normalized())) * pose.basis
	sq.set_bone_global_pose(n, pose)
