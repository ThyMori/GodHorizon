# Aménagement intérieur du voilier (étape 2), ajouté aux maillages de fabrique_voilier.gd :
# planchers, cloisons, cabine avant (couchette en V), toilettes, carré (banquettes et table),
# cuisine, table à cartes, échelle de descente, cabine arrière (couchette de quart sous le cockpit),
# capot moteur, épontille du grand mât, lampes. Les faces de la coque, du pont et du rouf vues de
# l'intérieur sont dessinées par le shader (doublage en bois, plafond crème) : rien à ajouter pour elles.
extends RefCounted

const PLAN := preload("res://scripts/plan_voilier.gd")

# Matières (alpha) : mêmes valeurs que fabrique_voilier.gd et voilier.gdshader.
const PONT := 0.1
const BOIS := 0.2
const PEINTURE := 0.3
const METAL := 0.4
const TOILE := 0.5
const NOIR := 0.6
const BRONZE := 0.8
const AMPOULE := 1.0

# Couleurs (sRGB).
const PLANCHER := Color(0.55, 0.40, 0.25)      # plancher en teck et filets clairs
const ACAJOU := Color(0.45, 0.24, 0.12)        # meubles en bois verni
const CREME := Color(0.86, 0.83, 0.74)
const COUSSIN := Color(0.20, 0.28, 0.42)       # coussins bleu marine
const MATELAS := Color(0.62, 0.55, 0.42)       # matelas en toile écrue
const INOX := Color(0.70, 0.71, 0.70)
const SOMBRE := Color(0.12, 0.12, 0.12)
const FAIENCE := Color(0.92, 0.92, 0.90)
const LAITON := Color(0.62, 0.45, 0.22)
const ROUGE := Color(0.55, 0.12, 0.08)

## Lampes de la cabine (repère du bateau) : voilier.gd y pose ses lumières.
const LAMPES: Array[Vector3] = [Vector3(0.0, 1.50, -1.0), Vector3(0.0, 1.95, 0.55), Vector3(0.0, 1.12, -3.9)]

var _b                                          # le constructeur (fabrique_voilier.gd) : solide, fin, _quad…


# Couleur + matière, alpha décalé de 0,04 : le shader sait que c'est un meuble de l'intérieur (lumière du ciel réduite).
static func _c(rgb: Color, couche: float) -> Color:
	return Color(rgb.r, rgb.g, rgb.b, couche - 0.04 if couche > 0.95 else couche + 0.04)


## Point du tableau électrique (interrupteur des lampes), à la table à cartes, dans le repère du bateau.
static func interrupteur() -> Vector3:
	var bureau := PLAN.PLANCHER_CARRE + 0.75
	return Vector3(_l(0.5, bureau + 0.45) - 0.07, bureau + 0.45, 0.5)


## Ajoute tout l'intérieur aux maillages du constructeur b.
func fabriquer(b) -> void:
	_b = b
	_planchers()
	_cabine_avant()
	_toilettes()
	_carre()
	_timonerie()
	_arriere()
	_lampes()


# Pavé entre deux coins (repère du bateau).
func _boite(f: RefCounted, x0: float, x1: float, y0: float, y1: float, z0: float, z1: float, couleur: Color) -> void:
	f.pave(Vector3((x0 + x1) * 0.5, (y0 + y1) * 0.5, (z0 + z1) * 0.5), Vector3(absf(x1 - x0) * 0.5, absf(y1 - y0) * 0.5, absf(z1 - z0) * 0.5), couleur)


# Demi-largeur intérieure à la position z et à la hauteur y.
static func _l(z: float, y: float) -> float:
	return PLAN.largeur_a(PLAN.s_de(z), y)


# --- Planchers ---------------------------------------------------------------------------------

# Plancher plat à la hauteur y, de za à zb, d'un bord de la coque à l'autre (suit la courbe de la coque).
func _plancher(y: float, za: float, zb: float, couleur: Color) -> void:
	var pas := 0.2
	var z := za
	while z < zb - 1e-4:
		var z1 := minf(z + pas, zb)
		var w0 := _l(z, y)
		var w1 := _l(z1, y)
		_b._quad(_b.solide, Vector3(-w0, y, z), Vector3(w0, y, z), Vector3(w1, y, z1), Vector3(-w1, y, z1), Vector3.UP, couleur)
		z = z1


func _planchers() -> void:
	var p := _c(PLANCHER, BOIS)
	_plancher(PLAN.PLANCHER_CARRE, PLAN.Z_CLOISON_AVANT, 2.3, p)          # toilettes, carré, timonerie, passage
	_plancher(PLAN.PLANCHER_AVANT, -3.55, PLAN.Z_CLOISON_AVANT, p)        # cabine avant
	# Marche entre les deux planchers (face avant du plancher du carré).
	var z := PLAN.Z_CLOISON_AVANT
	var w := _l(z, PLAN.PLANCHER_AVANT)
	_b._quad(_b.solide, Vector3(-w, PLAN.PLANCHER_CARRE, z), Vector3(w, PLAN.PLANCHER_CARRE, z),
		Vector3(w, PLAN.PLANCHER_AVANT, z), Vector3(-w, PLAN.PLANCHER_AVANT, z), Vector3.BACK, p)


# --- Cloisons ----------------------------------------------------------------------------------

# Coupe intérieure complète en s : coque fermée par le pont, plus le volume du rouf au-dessus.
func _section(s: float) -> PackedVector2Array:
	var c := PLAN.coupe(s, 22)
	var coque := PackedVector2Array()
	for p: Vector2 in c:
		coque.append(p)
	for i in range(c.size() - 2, -1, -1):                 # côté bâbord (le point dans l'axe n'est pas doublé)
		coque.append(Vector2(-c[i].x, c[i].y))
	coque.append(Vector2(0.0, PLAN.plafond(0.0, s)))       # bombé du pont, dans l'axe
	if s > PLAN.S_ROUF + 0.015 and s < PLAN.S_FIN_ROUF:
		var w := PLAN.demi_rouf(s) - 0.07
		var bas := PLAN.franc_bord(s) - 0.05
		var rouf := PackedVector2Array([Vector2(-w, bas), Vector2(w, bas), Vector2(w, PLAN.plafond(w * 0.999, s)),
			Vector2(0.0, PLAN.plafond(0.0, s)), Vector2(-w, PLAN.plafond(-w * 0.999, s))])
		var union := Geometry2D.merge_polygons(coque, rouf)
		if not union.is_empty():
			coque = union[0]
	return coque


# Cloison à la position z : la coupe, limitée au rectangle [x0, x1] × [y0, y1], moins les portes.
func _cloison(z: float, x0: float, x1: float, y0: float, y1: float, portes: Array[Rect2], couleur: Color) -> void:
	var s := PLAN.s_de(z)
	var cadre := PackedVector2Array([Vector2(x0, y0), Vector2(x1, y0), Vector2(x1, y1), Vector2(x0, y1)])
	var morceaux: Array = Geometry2D.intersect_polygons(_section(s), cadre)
	for porte: Rect2 in portes:
		var trou := PackedVector2Array([porte.position, Vector2(porte.end.x, porte.position.y), porte.end, Vector2(porte.position.x, porte.end.y)])
		var restes: Array = []
		for m: PackedVector2Array in morceaux:
			restes.append_array(Geometry2D.clip_polygons(m, trou))
		morceaux = restes
	for m: PackedVector2Array in morceaux:                  # les portes touchent le bas : jamais de trou fermé
		_b._fermer(_b.solide, m, s, true, couleur)


# --- Cabine avant ------------------------------------------------------------------------------

func _cabine_avant() -> void:
	var bois := _c(ACAJOU, BOIS)
	var haut := 0.45                                         # dessus de la couchette en V
	# Couchette en V : dessus (matelas) qui épouse la coque, face avant verticale.
	var z := PLAN.Z_PUITS_CHAINE
	while z < -3.55 - 1e-4:
		var z1 := minf(z + 0.2, -3.55)
		var w0 := _l(z, haut)
		var w1 := _l(z1, haut)
		_b._quad(_b.solide, Vector3(-w0, haut, z), Vector3(w0, haut, z), Vector3(w1, haut, z1), Vector3(-w1, haut, z1), Vector3.UP, _c(MATELAS, TOILE))
		z = z1
	_cloison(-3.55, -3.0, 3.0, PLAN.PLANCHER_AVANT - 0.01, haut, [], bois)          # devant de la couchette
	_cloison(PLAN.Z_PUITS_CHAINE, -3.0, 3.0, haut, 3.0, [], bois)                   # cloison du puits à chaîne
	# Cloison entre la cabine avant et le carré, avec la porte à bâbord (on s'accroupit pour passer).
	var porte := Rect2(-0.90, PLAN.PLANCHER_CARRE - 1.0, 0.76, 1.0 + 1.35 - PLAN.PLANCHER_CARRE)   # 1,60 m de haut
	_cloison(PLAN.Z_CLOISON_AVANT, -3.0, 3.0, PLAN.PLANCHER_CARRE - 0.01, 3.0, [porte], bois)
	# Épontille sous le pied du grand mât (elle reprend sa poussée jusqu'à la quille).
	var zm := PLAN.z_de(PLAN.S_GRAND_MAT)
	_b.solide.cylindre(Vector3(0.0, PLAN.PLANCHER_AVANT, zm), Vector3(0.0, PLAN.plafond(0.0, PLAN.S_GRAND_MAT) + 0.02, zm), 0.06, 0.06, 10, _c(INOX, METAL))
	# Équipets (petites étagères) au-dessus de la couchette, le long de la coque.
	for c: float in [-1.0, 1.0]:
		var w := _l(-4.3, 0.95)
		_boite(_b.solide, (w - 0.18) * c, (w - 0.02) * c, 0.88, 0.92, -4.7, -3.8, bois)
		_boite(_b.solide, (w - 0.18) * c, (w - 0.16) * c, 0.92, 1.0, -4.7, -3.8, bois)


# --- Toilettes (tribord, devant le carré) ------------------------------------------------------

func _toilettes() -> void:
	var bois := _c(ACAJOU, BOIS)
	var y0 := PLAN.PLANCHER_CARRE
	var x := 0.1                                             # cloison qui sépare des toilettes le passage bâbord
	var z := PLAN.Z_CLOISON_AVANT
	while z < PLAN.Z_TOILETTES - 1e-4:                       # cloison longitudinale, jusqu'au plafond
		var z1 := minf(z + 0.1, PLAN.Z_TOILETTES)
		var h0 := PLAN.plafond(x, PLAN.s_de(z))
		var h1 := PLAN.plafond(x, PLAN.s_de(z1))
		_b._quad(_b.solide, Vector3(x, y0, z), Vector3(x, y0, z1), Vector3(x, h1, z1), Vector3(x, h0, z), Vector3.LEFT, bois)
		z = z1
	var porte := Rect2(0.32, y0 - 1.0, 0.58, 1.0 + 1.80)
	_cloison(PLAN.Z_TOILETTES, x, 3.0, y0 - 0.01, 3.0, [porte], bois)
	# Cuvette (faïence) contre la coque, et lavabo dans un petit meuble.
	var zt := -2.7
	var wt := _l(zt, 0.2)
	_boite(_b.solide, wt - 0.55, wt - 0.15, y0, y0 + 0.32, zt - 0.17, zt + 0.17, _c(FAIENCE, PEINTURE))
	_b.solide.cylindre(Vector3(wt - 0.35, y0 + 0.32, zt), Vector3(wt - 0.35, y0 + 0.42, zt), 0.19, 0.2, 14, _c(FAIENCE, PEINTURE))
	_b.fin.cylindre(Vector3(wt - 0.35, y0 + 0.42, zt), Vector3(wt - 0.35, y0 + 0.44, zt), 0.2, 0.2, 14, _c(SOMBRE, NOIR))   # abattant
	var zl := -2.25
	var wl := _l(zl, 0.55)
	_boite(_b.solide, wl - 0.45, wl, y0, y0 + 0.8, zl - 0.2, zl + 0.2, bois)
	_b.fin.cylindre(Vector3(wl - 0.22, y0 + 0.74, zl), Vector3(wl - 0.22, y0 + 0.81, zl), 0.13, 0.15, 14, _c(INOX, METAL))   # vasque
	_b.fin.cylindre(Vector3(wl - 0.05, y0 + 0.8, zl), Vector3(wl - 0.12, y0 + 1.0, zl), 0.012, 0.012, 6, _c(INOX, METAL))   # robinet


# --- Carré ---------------------------------------------------------------------------------------

func _carre() -> void:
	var bois := _c(ACAJOU, BOIS)
	var coussin := _c(COUSSIN, TOILE)
	var y0 := PLAN.PLANCHER_CARRE
	var assise := y0 + 0.45
	# Banquettes des deux bords, en tronçons qui suivent la coque, avec leur dossier.
	for c: float in [-1.0, 1.0]:
		var za := -1.95 if c > 0.0 else -1.75
		var z := za
		while z < -0.15 - 1e-4:
			var z1 := minf(z + 0.45, -0.15)
			var w := minf(_l(z, assise + 0.1), _l(z1, assise + 0.1))
			_boite(_b.solide, (w - 0.55) * c, w * c, y0, assise - 0.1, z, z1, bois)                     # coffre
			_boite(_b.solide, (w - 0.55) * c, (w - 0.1) * c, assise - 0.1, assise, z, z1, coussin)      # assise
			var wd := minf(_l(z, assise + 0.45), _l(z1, assise + 0.45))
			_boite(_b.solide, (wd - 0.14) * c, wd * c, assise, assise + 0.42, z, z1, coussin)            # dossier
			z = z1
		# Équipets au-dessus des dossiers, le long du bord (vaisselle, livres).
		var we := _l(-1.0, 1.15)
		_boite(_b.solide, (we - 0.25) * c, we * c, 1.05, 1.08, -1.9, -0.2, bois)
		_boite(_b.solide, (we - 0.25) * c, (we - 0.23) * c, 1.08, 1.2, -1.9, -0.2, bois)
	# Table du carré sur son pied, avec un rebord (violon) contre le roulis.
	var dessus := y0 + 0.72
	_boite(_b.solide, -0.35, 0.35, dessus - 0.035, dessus, -1.75, -0.45, bois)   # étroite : on passe debout sous le rouf
	for c: float in [-1.0, 1.0]:
		_boite(_b.fin, 0.34 * c, 0.35 * c, dessus, dessus + 0.025, -1.75, -0.45, bois)
	_b.solide.cylindre(Vector3(0.0, y0, -1.1), Vector3(0.0, dessus - 0.035, -1.1), 0.06, 0.06, 10, _c(INOX, METAL))
	_b.fin.cylindre(Vector3(0.0, y0, -1.1), Vector3(0.0, y0 + 0.02, -1.1), 0.2, 0.2, 12, _c(INOX, METAL))
	# Lampe à pétrole en laiton sur la table (décor).
	_b.fin.cylindre(Vector3(0.15, dessus, -0.8), Vector3(0.15, dessus + 0.08, -0.8), 0.06, 0.05, 10, _c(LAITON, BRONZE), true)
	_b.fin.cylindre(Vector3(0.15, dessus + 0.08, -0.8), Vector3(0.15, dessus + 0.22, -0.8), 0.035, 0.03, 10, _c(Color(1, 0.9, 0.7), AMPOULE))


# --- Timonerie : cuisine à bâbord, table à cartes à tribord, échelle de descente --------------

func _timonerie() -> void:
	var bois := _c(ACAJOU, BOIS)
	var y0 := PLAN.PLANCHER_CARRE
	# Cuisine en L contre la coque bâbord : plan de travail, réchaud à cardan, évier.
	var plan := y0 + 0.9
	var w := minf(_l(0.05, plan), _l(1.15, plan))
	_boite(_b.solide, -w, -(w - 0.6), y0, plan - 0.04, 0.05, 1.15, bois)                 # meuble
	_boite(_b.solide, -w, -(w - 0.62), plan - 0.04, plan, 0.03, 1.17, _c(CREME, PEINTURE))   # plan de travail
	_boite(_b.solide, -(w - 0.6), -(w - 0.75), y0, plan, 0.95, 1.15, bois)               # retour du L (on passe à côté de l'échelle)
	_boite(_b.solide, -(w - 0.05), -(w - 0.52), plan, plan + 0.2, 0.25, 0.7, _c(INOX, METAL))   # réchaud
	for k in 2:
		_b.fin.cylindre(Vector3(-(w - 0.28), plan + 0.2, 0.36 + 0.22 * k), Vector3(-(w - 0.28), plan + 0.215, 0.36 + 0.22 * k), 0.08, 0.08, 12, _c(SOMBRE, NOIR))
	_b.fin.pave(Vector3(-(w - 0.3), plan + 0.002, 0.88), Vector3(0.18, 0.005, 0.14), _c(INOX, METAL))   # évier
	_b.fin.cylindre(Vector3(-(w - 0.08), plan, 0.88), Vector3(-(w - 0.15), plan + 0.25, 0.88), 0.012, 0.012, 6, _c(INOX, METAL))   # robinet
	var we := _l(0.6, plan + 0.5)
	_boite(_b.solide, -we, -(we - 0.3), plan + 0.45, plan + 0.48, 0.05, 1.15, bois)       # étagère au-dessus
	# Table à cartes contre la coque tribord, avec son siège et le tableau électrique.
	var bureau := y0 + 0.75
	var wc := minf(_l(0.1, bureau), _l(0.95, bureau))
	_boite(_b.solide, wc - 0.62, wc, y0, bureau - 0.04, 0.1, 0.95, bois)
	_boite(_b.solide, wc - 0.64, wc, bureau - 0.04, bureau, 0.08, 0.97, bois)
	_b.fin.pave(Vector3(wc - 0.33, bureau + 0.003, 0.5), Vector3(0.22, 0.003, 0.3), _c(Color(0.85, 0.82, 0.7), TOILE))   # carte marine
	_boite(_b.solide, wc - 1.05, wc - 0.7, y0, y0 + 0.45, 0.25, 0.75, bois)              # siège
	_boite(_b.solide, wc - 1.05, wc - 0.7, y0 + 0.45, y0 + 0.5, 0.25, 0.75, _c(COUSSIN, TOILE))
	var wt := _l(0.5, bureau + 0.45)
	_boite(_b.solide, wt - 0.06, wt, bureau + 0.15, bureau + 0.6, 0.2, 0.8, _c(SOMBRE, NOIR))   # tableau électrique et radio
	for k in 4:
		_b.fin.pave(Vector3(wt - 0.065, bureau + 0.45, 0.3 + 0.14 * k), Vector3(0.006, 0.03, 0.04), _c(Color(0.9, 0.5, 0.1), AMPOULE))
	# Échelle de descente : quatre marches de la porte au plancher, raide comme à bord.
	var sf := PLAN.S_FIN_ROUF
	var zf := PLAN.z_de(sf)
	var haut := PLAN.pont(0.0, sf) + PLAN.SEUIL
	var marche := (haut - y0) / 5.0
	for k in range(1, 5):
		var ym := haut - marche * k
		var zm := zf - 0.13 - 0.17 * (k - 1)                # échelle raide : on descend sous l'ouverture du capot
		_boite(_b.solide, -0.32, 0.32, ym - 0.045, ym, zm - 0.09, zm + 0.09, bois)
	for c: float in [-1.0, 1.0]:                             # limons (montants) de l'échelle
		var a := Vector3(0.34 * c, haut, zf - 0.02)
		var bas := Vector3(0.34 * c, y0, zf - 0.13 - 0.17 * 4)
		_b.fin.cylindre(a, bas, 0.03, 0.03, 6, bois)
	# Main courante sous le toit de la timonerie.
	for c: float in [-1.0, 1.0]:
		_b.fin.cylindre(Vector3(0.45 * c, 1.9, -0.3), Vector3(0.45 * c, 1.9, 1.0), 0.018, 0.018, 8, bois)


# --- Sous le pont arrière : capot moteur, cabine arrière ---------------------------------------

func _arriere() -> void:
	var bois := _c(ACAJOU, BOIS)
	var y0 := PLAN.PLANCHER_CARRE
	# Capot moteur à tribord, sous le pont entre la timonerie et le cockpit.
	_boite(_b.solide, 0.35, 1.15, y0, y0 + 0.55, 1.35, 2.25, bois)
	_b.fin.pave(Vector3(0.75, y0 + 0.56, 1.8), Vector3(0.3, 0.01, 0.3), _c(SOMBRE, NOIR))
	# Cabine arrière à bâbord : couchette de quart qui s'enfonce sous le banc du cockpit.
	var dessus := 0.05
	var z := 1.6
	while z < 3.9 - 1e-4:
		var z1 := minf(z + 0.3, 3.9)
		var w0 := _l(z, dessus)
		var w1 := _l(z1, dessus)
		_b._quad(_b.solide, Vector3(-0.47, dessus, z), Vector3(-w0, dessus, z), Vector3(-w1, dessus, z1), Vector3(-0.47, dessus, z1), Vector3.UP, _c(MATELAS, TOILE))
		z = z1
	_boite(_b.solide, -0.49, -0.45, y0, dessus, 1.6, 3.9, bois)                           # devant de la couchette
	_boite(_b.solide, -0.47, -0.43, dessus, PLAN.franc_bord(0.75) - PLAN.PLANCHER, 2.34, 3.9, _c(CREME, PEINTURE))   # sous le puits
	_boite(_b.solide, -1.2, -0.49, y0, dessus, 1.58, 1.6, bois)                           # bout de la couchette
	# Fond du passage sous le pont : cloison jusqu'au puits du cockpit (on ne tombe pas dans la cale).
	_cloison(2.32, -0.47, 3.0, -2.0, PLAN.franc_bord(0.75) - PLAN.PLANCHER, [], bois)
	# Rideau en toile pour fermer la cabine (relevé).
	_b.fin.pave(Vector3(-0.8, 0.95, 1.4), Vector3(0.32, 0.05, 0.02), _c(ROUGE, TOILE))


# --- Lampes ------------------------------------------------------------------------------------

func _lampes() -> void:
	for p: Vector3 in LAMPES:
		var plafond := PLAN.plafond(p.x, PLAN.s_de(p.z))
		_b.fin.cylindre(Vector3(p.x, plafond + 0.01, p.z), Vector3(p.x, plafond - 0.04, p.z), 0.07, 0.07, 12, _c(LAITON, BRONZE))
		_b.fin.cylindre(Vector3(p.x, plafond - 0.04, p.z), Vector3(p.x, plafond - 0.07, p.z), 0.06, 0.04, 12, _c(Color(1, 0.92, 0.75), AMPOULE), true)
