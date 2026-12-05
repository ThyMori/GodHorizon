# Vagues de la mer (vagues de Gerstner : la surface monte et descend, et les crêtes s'avancent un peu)
# fabriquées à partir de l'état réel de la mer : chaque système (houle, 2e houle, mer du vent) donne
# deux vagues un peu écartées l'une de l'autre. Même calcul ici (pour nager) et dans monde/mer.gdshader.
# Logique pure, sans nœud. Repère : x = est, z = sud (nord vers -z).
extends RefCounted

const G := 9.81                                        # pesanteur (m/s²)
const MAX := 6                                         # vagues au plus (même nombre dans le shader)
const RAIDEUR_TOTALE := 0.7                            # somme des raideurs (au-delà, les crêtes se replient)


## Liste des vagues pour des systèmes Vector3(hauteur significative, période, d'où elles viennent en degrés).
## Chaque vague : [direction (Vector2, vers où elle va), amplitude (m), longueur d'onde (m), raideur, pulsation (rad/s)].
static func fabriquer(systemes: Array[Vector3]) -> Array:
	var liste := []
	for s: Vector3 in systemes:
		if s.x < 0.03 or s.y < 0.5:
			continue                                   # pas de vagues dans ce système
		# Deux vagues : 3/4 de l'énergie dans la principale, 1/4 dans une plus courte, de biais.
		# Hauteur significative = 4 × écart type de la surface → somme des A² = H² / 8.
		for k: int in 2:
			var part := 0.75 if k == 0 else 0.25
			var angle := s.z + (-12.0 if k == 0 else 20.0)
			var periode := s.y * (1.0 if k == 0 else 0.8)
			var a := deg_to_rad(angle)
			var direction := Vector2(-sin(a), cos(a))   # vient du nord (0°) → va vers le sud (+z)
			var amplitude := sqrt(part * s.x * s.x / 8.0)
			var longueur := G * periode * periode / TAU # 1,56 × T²
			liste.append([direction, amplitude, longueur, 0.0, sqrt(G * TAU / longueur)])
	# Raideurs : la même part pour toutes, sans dépasser la raideur totale (sinon boucles).
	var n := liste.size()
	for v: Array in liste:
		var k: float = TAU / float(v[2])
		v[3] = minf(1.0, RAIDEUR_TOTALE / (k * float(v[1]) * maxf(n, 1)))
	if liste.size() > MAX:
		liste.resize(MAX)
	return liste


## Déplacement d'un point de la surface au repos (x, z) : Vector3(décalage x, hauteur, décalage z).
## « phases » : avance de chaque vague (rad), tenue par monde/mer.gd ; « force » : 0 à 1 (vagues effacées au loin).
static func deplacement(liste: Array, phases: PackedFloat32Array, x: float, z: float, force: float) -> Vector3:
	var d := Vector3.ZERO
	for i: int in liste.size():
		var v: Array = liste[i]
		var dir: Vector2 = v[0]
		var a: float = float(v[1]) * force
		var k: float = TAU / float(v[2])
		var q: float = v[3]
		var th := k * (dir.x * x + dir.y * z) - phases[i]
		d.x += q * a * dir.x * cos(th)
		d.z += q * a * dir.y * cos(th)
		d.y += a * sin(th)
	return d


## Hauteur de la surface (au-dessus du niveau de la mer) au point (x, z) : on cherche le point au repos
## qui, déplacé, arrive en (x, z) (trois essais suffisent), puis on prend sa hauteur.
static func hauteur(liste: Array, phases: PackedFloat32Array, x: float, z: float) -> float:
	var p := Vector2(x, z)
	for essai: int in 3:
		var d := deplacement(liste, phases, p.x, p.y, 1.0)
		p = Vector2(x, z) - Vector2(d.x, d.z)
	return deplacement(liste, phases, p.x, p.y, 1.0).y
