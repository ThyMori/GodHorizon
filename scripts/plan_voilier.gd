# Plan de formes du voilier (fonctions pures, sans nœud) : un ketch de croisière de 13 m en acier,
# coque « double-ender » (pointue aux deux bouts, comme Joshua), quille longue, bouchains ronds.
# Repère du bateau : x = vers tribord (droite), y = vers le haut (0 = ligne de flottaison),
# z = vers l'arrière (l'étrave est en z = -6,5 m, la pointe arrière en z = +6,5 m).
# « s » = place le long de la coque, de 0 (étrave) à 1 (arrière).
extends RefCounted

const LONGUEUR := 13.0          # longueur de coque (m)
const DEMI_BAU := 1.95          # demi-largeur maximale (bau 3,90 m)
const FOND_MILIEU := -0.72      # fond de la carène au milieu, sous la flottaison (m)
const BAS_QUILLE := -1.75       # dessous de la quille longue (tirant d'eau 1,75 m)
const BOUGE := 0.07             # bombé du pont au milieu (m), pour que l'eau s'écoule

# Emplacements le long de la coque (s) des grands éléments.
const S_GRAND_MAT := 0.275      # grand mât, juste devant le rouf
const S_ROUF := 0.30            # avant du rouf (toit de la cabine)
const S_PARE_BRISE := 0.49      # début du pare-brise de la timonerie
const S_TIMONERIE := 0.53       # timonerie (abri de veille) jusqu'à l'arrière du rouf
const S_FIN_ROUF := 0.60        # arrière du rouf (porte de la descente, étape 2)
const S_ARTIMON := 0.665        # mât d'artimon, sur le pont juste devant le cockpit (passage devant la descente)
const S_COCKPIT := 0.68         # avant du cockpit
const S_FIN_COCKPIT := 0.86     # arrière du cockpit (et bord de fuite de la quille)
const S_MECHE := 0.865          # mèche du safran (axe de la barre)

const HAUT_ROUF := 0.48         # hauteur du rouf au-dessus du pont (m)
const HAUT_TIMONERIE := 0.98    # hauteur de la timonerie au-dessus du pont (m)
const ASSISE := 0.38            # bancs du cockpit : sous le pont de tant (m)
const PLANCHER := 0.80          # fond du cockpit : sous le pont de tant (m)
const PUITS := 0.42             # demi-largeur du puits du cockpit, où l'on pose les pieds (m)


## Place s (0 à 1) d'un point de position z.
static func s_de(z: float) -> float:
	return (z + LONGUEUR * 0.5) / LONGUEUR


## Position z d'une place s.
static func z_de(s: float) -> float:
	return s * LONGUEUR - LONGUEUR * 0.5


## Hauteur du livet (bord du pont) au-dessus de l'eau : relevée à l'avant, un peu à l'arrière (tonture).
static func franc_bord(s: float) -> float:
	if s < 0.62:
		var a := (0.62 - s) / 0.62
		return 1.05 + 0.50 * a * a               # 1,55 m à l'étrave
	var b := (s - 0.62) / 0.38
	return 1.05 + 0.22 * b * b                   # 1,27 m à l'arrière


## Demi-largeur au livet : nulle aux deux pointes, la plus grande un peu en arrière du milieu.
static func demi_largeur(s: float) -> float:
	var t := clampf(s, 0.0, 1.0)
	return DEMI_BAU * pow(sin(PI * pow(t, 1.06)), 0.6)


## Fond de la carène dans l'axe (sans la quille) : rejoint le livet aux deux pointes (étrave courbe).
static func fond(s: float) -> float:
	var t := clampf(s, 0.0, 1.0)
	return lerpf(franc_bord(t), FOND_MILIEU, pow(sin(PI * t), 0.45))


## Dessous de la quille longue en s, ou le fond de carène là où il n'y a pas de quille.
static func bas_quille(s: float) -> float:
	var k := fond(s)
	if s <= 0.16 or s > S_FIN_COCKPIT:
		return k
	if s < 0.42:                                     # bord d'attaque arrondi, qui descend en pente
		var t := (s - 0.16) / 0.26
		return minf(k, lerpf(k, BAS_QUILLE, pow(sin(t * PI * 0.5), 0.8)))
	return lerpf(BAS_QUILLE, BAS_QUILLE + 0.10, (s - 0.42) / (S_FIN_COCKPIT - 0.42))   # remonte un peu vers l'arrière


## Demi-épaisseur de la quille (0 là où il n'y en a pas).
static func epaisseur_quille(s: float) -> float:
	return 0.17 * clampf((fond(s) - bas_quille(s)) / 0.25, 0.0, 1.0)


## Coupe de la coque en s : points (x, y) du livet jusqu'au dessous de la quille, dans l'axe (x ≥ 0).
## Toujours le même nombre de points (nb + 2), pour relier les coupes entre elles.
static func coupe(s: float, nb: int) -> PackedVector2Array:
	var b := demi_largeur(s)
	var f := franc_bord(s)
	var k := fond(s)
	var tk := minf(epaisseur_quille(s), b)
	var n := 2.0 + 0.8 * sin(PI * clampf(s, 0.0, 1.0))      # forme de la coupe : ronde au milieu, en V aux bouts
	var points := PackedVector2Array()
	for i in nb:
		var a := PI * 0.5 * float(i) / float(nb - 1)        # angle du livet (0) au fond (90°)
		var x := tk + (b - tk) * pow(cos(a), 2.0 / n)       # bordé presque droit en haut, bouchain rond
		var y := f - (f - k) * pow(sin(a), 2.0 / n)
		points.append(Vector2(x, y))
	var bq := bas_quille(s)
	points.append(Vector2(tk * 0.75, bq))                   # flanc de la quille
	points.append(Vector2(0.0, bq))                         # dessous de la quille, dans l'axe
	return points


## Hauteur du pont en (x, s) : livet + bombé.
static func pont(x: float, s: float) -> float:
	var b := maxf(demi_largeur(s), 0.001)
	var u := clampf(x / b, -1.0, 1.0)
	return franc_bord(s) + BOUGE * (b / DEMI_BAU) * (1.0 - u * u)


## Demi-largeur du rouf en s.
static func demi_rouf(s: float) -> float:
	return minf(1.05, demi_largeur(s) - 0.72)          # passavants d'au moins 72 cm de chaque côté


## Demi-largeur du cockpit en s.
static func demi_cockpit(s: float) -> float:
	return minf(0.95, demi_largeur(s) - 0.35)


## Demi-largeur de l'ouverture du pont en s (rouf, cockpit, sinon 0). « apres » : côté arrière d'une limite.
static func trou_pont(s: float, apres: bool) -> float:
	if (s > S_ROUF or (apres and is_equal_approx(s, S_ROUF))) and (s < S_FIN_ROUF or (not apres and is_equal_approx(s, S_FIN_ROUF))):
		return demi_rouf(s)
	if (s > S_COCKPIT or (apres and is_equal_approx(s, S_COCKPIT))) and (s < S_FIN_COCKPIT or (not apres and is_equal_approx(s, S_FIN_COCKPIT))):
		return demi_cockpit(s)
	return 0.0


## Hauteur du toit du rouf au-dessus du pont en s (rampe à l'avant, pare-brise, timonerie).
static func haut_rouf(s: float) -> float:
	if s < S_ROUF + 0.015:
		return lerpf(0.12, HAUT_ROUF, (s - S_ROUF) / 0.015)      # face avant inclinée
	if s < S_PARE_BRISE:
		return HAUT_ROUF
	if s < S_TIMONERIE:
		return lerpf(HAUT_ROUF, HAUT_TIMONERIE, (s - S_PARE_BRISE) / (S_TIMONERIE - S_PARE_BRISE))   # pare-brise
	return HAUT_TIMONERIE


# --- Intérieur (étape 2) -------------------------------------------------------------------------

const PLANCHER_CARRE := -0.38   # plancher du carré, de la timonerie et du passage (sous la flottaison)
const PLANCHER_AVANT := -0.10   # plancher de la cabine avant (une petite marche plus haut)
const SEUIL := 0.25             # seuil de la descente au-dessus du pont (on l'enjambe)
const DEMI_DESCENTE := 0.45     # demi-largeur de la descente et de l'ouverture du capot
const LONG_CAPOT := 0.88        # longueur de l'ouverture du capot dans le toit (m)
const Z_CLOISON_AVANT := -2.95  # cloison entre la cabine avant et le carré (au pied du grand mât)
const Z_PUITS_CHAINE := -5.05   # cloison du puits à chaîne, à l'avant de la cabine avant
const Z_TOILETTES := -2.0       # cloison arrière des toilettes (tribord)


## Demi-largeur intérieure de la coque à la hauteur y, en s (0 si la coque est plus haute).
static func largeur_a(s: float, y: float) -> float:
	var c := coupe(s, 22)
	for j in 21:                                         # du livet vers le fond : y descend
		var a := c[j]
		var b := c[j + 1]
		if y <= a.y and y >= b.y:
			var t := 0.0 if absf(a.y - b.y) < 1e-6 else (a.y - y) / (a.y - b.y)
			return maxf(lerpf(a.x, b.x, t) - 0.03, 0.0)  # 3 cm de doublage
	return maxf(c[0].x - 0.03, 0.0) if y > c[0].y else 0.0


## Hauteur du plafond (dessous du pont ou du toit du rouf) en (x, s).
static func plafond(x: float, s: float) -> float:
	var w := demi_rouf(s) - 0.07
	if s > S_ROUF + 0.015 and s < S_FIN_ROUF and absf(x) < w:
		var u := x / w
		return pont(0.0, s) + haut_rouf(s) - 0.06 * u * u - 0.04
	return pont(x, s) - 0.04
