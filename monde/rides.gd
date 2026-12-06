# Motif des rides de l'eau douce, calculé une fois au lancement (logique pure, sans nœud) : une image
# qui se répète sans couture, lue par eau_douce.gdshader à la place d'un bruit calculé à chaque point
# de l'écran (1.16.1 : 6 bruits par point coûtaient cher quand une grande rivière remplit l'écran).
# Rouge = hauteur des rides (0 à 1), vert et bleu = pente est et sud (0,5 = plat), pour les reflets.
extends RefCounted

const TUILE := 32.0                                  # côté du motif dans le monde (m), répété partout
const POINTS := 128                                  # points par côté de l'image (25 cm)
const PENTE_MAX := 1.0                               # pente codée de -1 à +1 (par mètre)


## Image du motif (avec mipmaps : au loin, les rides s'effacent au lieu de scintiller).
static func image() -> Image:
	var hauteurs := PackedFloat32Array()
	hauteurs.resize(POINTS * POINTS)
	for y: int in POINTS:
		for x: int in POINTS:
			var p := Vector2(x, y) * (TUILE / POINTS)  # position dans le motif (m)
			# Deux tailles de rides (≈ 2,7 m et 0,9 m), comme le bruit d'avant (12 et 36 cases par motif : raccord exact).
			hauteurs[y * POINTS + x] = _bruit(p * (12.0 / TUILE), 12) * 0.65 + _bruit(p * (36.0 / TUILE) + Vector2(7.3, 7.3), 36) * 0.35
	var octets := PackedByteArray()
	octets.resize(POINTS * POINTS * 3)
	var pas := TUILE / POINTS                          # écart entre deux points (m)
	for y: int in POINTS:
		for x: int in POINTS:
			var dx := (hauteurs[y * POINTS + (x + 1) % POINTS] - hauteurs[y * POINTS + (x + POINTS - 1) % POINTS]) / (2.0 * pas)   # pente vers l'est
			var dz := (hauteurs[((y + 1) % POINTS) * POINTS + x] - hauteurs[((y + POINTS - 1) % POINTS) * POINTS + x]) / (2.0 * pas)   # vers le sud
			var o := (y * POINTS + x) * 3
			octets[o] = clampi(roundi(hauteurs[y * POINTS + x] * 255.0), 0, 255)
			octets[o + 1] = clampi(roundi((0.5 + 0.5 * dx / PENTE_MAX) * 255.0), 0, 255)
			octets[o + 2] = clampi(roundi((0.5 + 0.5 * dz / PENTE_MAX) * 255.0), 0, 255)
	var img := Image.create_from_data(POINTS, POINTS, false, Image.FORMAT_RGB8, octets)
	img.generate_mipmaps()
	return img


# Hasard d'un coin de case (le même à chaque lancement), cases repliées sur « periode » : sans couture.
static func _hasard(c: Vector2i, periode: int) -> float:
	var x := posmod(c.x, periode)
	var y := posmod(c.y, periode)
	return fposmod(sin(x * 127.1 + y * 311.7) * 43758.5453, 1.0)


# Bruit doux (valeur interpolée entre les coins de case).
static func _bruit(p: Vector2, periode: int) -> float:
	var c := Vector2i(floori(p.x), floori(p.y))
	var f := p - Vector2(c)
	f = f * f * (Vector2(3.0, 3.0) - 2.0 * f)          # raccord sans cassure
	var a := lerpf(_hasard(c, periode), _hasard(c + Vector2i(1, 0), periode), f.x)
	var b := lerpf(_hasard(c + Vector2i(0, 1), periode), _hasard(c + Vector2i(1, 1), periode), f.x)
	return lerpf(a, b, f.y)
