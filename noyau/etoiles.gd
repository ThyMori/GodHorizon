# Carte des vraies étoiles (catalogue de Yale, 9 096 étoiles visibles à l'œil nu, donnees/etoiles.bin),
# dessinée une fois au lancement dans une image « équirectangulaire » : horizontalement l'ascension
# droite (0 à 24 h), verticalement la déclinaison (pôle nord en haut). Le shader du ciel la fait
# tourner selon l'heure et le lieu. Calcul pur : aucun nœud, aucun réseau.
extends RefCounted

const LARGEUR := 4096          # points pour 360° (0,09° par point, à peu près un point d'écran)
const HAUTEUR := 2048          # points pour 180°


## Lit le catalogue et renvoie l'image des étoiles (RGB, éclat déjà appliqué), ou null si illisible.
static func fabriquer(chemin: String) -> Image:
	var f := FileAccess.open(chemin, FileAccess.READ)
	if f == null:
		return null
	var nombre := f.get_32()                                   # nombre d'étoiles
	var octets := PackedByteArray()
	octets.resize(LARGEUR * HAUTEUR * 3)                       # image noire au départ
	octets.fill(0)
	var par_radian := LARGEUR / TAU                            # points par radian
	for i in nombre:
		var ad := f.get_float()                                # ascension droite (radians)
		var dec := f.get_float()                               # déclinaison (radians)
		var mag := f.get_float()                               # magnitude : plus elle est petite, plus l'étoile brille
		var temperature := f.get_float()                       # température (K) : rouge, jaune, blanche ou bleue
		var flux := pow(10.0, -0.4 * (mag - 1.0))              # éclat réel, 1 pour une étoile de magnitude 1
		var eclat := minf(sqrt(flux), 1.0)                     # racine : les faibles restent visibles à l'écran
		var sigma := 0.55 + 0.45 * clampf(sqrt(flux) - 1.0, 0.0, 2.5)   # les plus brillantes sont un peu plus grosses
		var c := _couleur(temperature) * eclat
		var cx := ad * par_radian                              # centre de l'étoile dans l'image
		var cy := (PI * 0.5 - dec) * par_radian
		var etirement := 1.0 / maxf(cos(dec), 0.01)            # près des pôles, l'image est étirée en largeur
		var ry := ceili(sigma * 3.0)
		var rx := mini(ceili(sigma * 3.0 * etirement), LARGEUR / 2)
		for dy in range(-ry, ry + 1):
			var y := floori(cy) + dy
			if y < 0 or y >= HAUTEUR:
				continue
			for dx in range(-rx, rx + 1):
				var x := floori(cx) + dx
				var ex := (x + 0.5 - cx) / etirement           # écart réel (en points d'équateur)
				var ey := y + 0.5 - cy
				var g := exp(-(ex * ex + ey * ey) / (2.0 * sigma * sigma))   # tache douce en cloche
				if g < 0.02:
					continue
				var j := (y * LARGEUR + posmod(x, LARGEUR)) * 3
				octets[j] = maxi(octets[j], mini(int(c.r * g * 255.0), 255))       # rouge
				octets[j + 1] = maxi(octets[j + 1], mini(int(c.g * g * 255.0), 255))   # vert
				octets[j + 2] = maxi(octets[j + 2], mini(int(c.b * g * 255.0), 255))   # bleu
	return Image.create_from_data(LARGEUR, HAUTEUR, false, Image.FORMAT_RGB8, octets)


# Couleur d'une étoile selon sa température : Bételgeuse orangée (3 500 K), Soleil blanc-jaune
# (5 800 K), Véga blanc bleuté (9 600 K), Rigel bleutée (12 000 K).
static func _couleur(k: float) -> Color:
	if k < 5800.0:
		return Color(1.0, 0.72, 0.5).lerp(Color(1.0, 0.95, 0.88), clampf((k - 3300.0) / 2500.0, 0.0, 1.0))
	return Color(1.0, 0.95, 0.88).lerp(Color(0.78, 0.86, 1.0), clampf((k - 5800.0) / 5000.0, 0.0, 1.0))
