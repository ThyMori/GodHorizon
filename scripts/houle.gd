# Hauteur de la mer en un point, calculée par le processeur (fonctions pures) : la même houle du large
# que shaders/vagues.gdshaderinc (vagues de Gerstner, trains de vagues), pour que le voilier monte et
# descende avec les vagues qu'on voit. Seule la houle du large est reprise (pas les vagues de la côte
# ni la vague scélérate) : le bateau est mouillé en eau profonde.
extends RefCounted


# Variation lente de la force d'une vague (même formule que train() dans le shader).
static func _train(p: Vector2, dir: Vector2, decalage: float, temps: float, taille_trains: float) -> float:
	var travers := Vector2(-dir.y, dir.x)
	var f := p.dot((travers + dir * 0.3).normalized()) / taille_trains + temps * 0.04 + decalage
	return 0.9 + 0.4 * sin(f) * sin(f * 0.61 + decalage * 2.3)


## Déplacement de la surface (x, y, z) pour le point de départ p, à l'instant « temps ».
## « vagues » : les 5 Vector4 de ambiance.gd ; « att » : affaiblissement (1 près du joueur).
static func deplacement(p: Vector2, temps: float, vagues: Array, att: float, taille_trains := 180.0) -> Vector3:
	var dep := Vector3.ZERO
	var decalages: Array[float] = [0.0, 1.7, 3.1]                  # trains des trois premières vagues
	for i in mini(vagues.size(), 5):
		var v: Vector4 = vagues[i]
		var dir := Vector2(v.x, v.y).normalized()
		var m := att
		if i < 3:
			m *= _train(p, Vector2(v.x, v.y), decalages[i], temps, taille_trains)
		var k := TAU / v.w                                          # nombre d'onde
		var c := sqrt(9.8 / k)                                      # vitesse en eau profonde
		var a := v.z * m / k                                        # amplitude
		var f := k * (dir.dot(p) - c * temps)                       # phase
		dep += Vector3(dir.x * a * cos(f), a * sin(f), dir.y * a * cos(f))   # Gerstner, q = 1
	return dep


## Hauteur de l'eau (au-dessus du niveau moyen) au point (x, z) : on cherche d'abord le point de départ
## dont la vague arrive ici (les crêtes de Gerstner avancent un peu).
static func hauteur(ici: Vector2, temps: float, vagues: Array, att: float) -> float:
	var depart := ici
	for _i in 3:
		var d := deplacement(depart, temps, vagues, att)
		depart = ici - Vector2(d.x, d.z)
	return deplacement(depart, temps, vagues, att).y
