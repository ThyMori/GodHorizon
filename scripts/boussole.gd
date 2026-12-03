# Boussole en bandeau, en haut au centre de l'écran : les points cardinaux défilent
# quand le joueur tourne, le trait central montre la direction du regard.
extends Control

const LARGEUR := 420.0       # largeur du bandeau (pixels)
const HAUTEUR := 34.0        # hauteur du bandeau (pixels)
const CHAMP := 120.0         # degrés visibles d'un bord à l'autre du bandeau
const NOMS := ["N", "NE", "E", "SE", "S", "SO", "O", "NO"]   # un nom tous les 45°

var cap := 0.0               # direction du regard en degrés (0 = nord, 90 = est), réglée par l'interface


func _process(_delta: float) -> void:
	var ecran := get_viewport().get_visible_rect().size     # taille de la fenêtre
	position = Vector2((ecran.x - LARGEUR) * 0.5, 12.0)     # centré en haut
	size = Vector2(LARGEUR, HAUTEUR + 22.0)                 # bandeau + valeur en degrés
	queue_redraw()                                          # redessine à chaque image


func _draw() -> void:
	var police := get_theme_default_font()                  # police par défaut de Godot
	var px_par_degre := LARGEUR / CHAMP                     # écart en pixels pour un degré
	draw_rect(Rect2(0, 0, LARGEUR, HAUTEUR), Color(0, 0, 0, 0.28))   # fond sombre translucide
	var premier := int(floor((cap - CHAMP * 0.5) / 15.0)) * 15       # premier repère (tous les 15°) à gauche
	var a := premier
	while a <= cap + CHAMP * 0.5:                            # chaque repère visible
		var x := LARGEUR * 0.5 + (a - cap) * px_par_degre    # position du repère dans le bandeau
		var bord := 1.0 - absf(x - LARGEUR * 0.5) / (LARGEUR * 0.5)  # 1 au centre, 0 aux bords
		var alpha := clampf(bord * 2.0, 0.0, 1.0)            # les repères s'effacent vers les bords
		var angle := posmod(a, 360)                          # ramené entre 0 et 359
		if angle % 45 == 0:                                  # point cardinal ou intermédiaire : un nom
			var nom: String = NOMS[angle / 45]
			var taille := 18 if angle % 90 == 0 else 14      # N, E, S, O plus gros
			var couleur := Color(1.0, 0.45, 0.35, alpha) if angle == 0 else Color(1, 1, 1, alpha)  # nord en rouge
			var largeur_nom := police.get_string_size(nom, HORIZONTAL_ALIGNMENT_LEFT, -1, taille).x
			draw_string_outline(police, Vector2(x - largeur_nom * 0.5, 24), nom, HORIZONTAL_ALIGNMENT_LEFT, -1, taille, 4, Color(0, 0, 0, 0.6 * alpha))
			draw_string(police, Vector2(x - largeur_nom * 0.5, 24), nom, HORIZONTAL_ALIGNMENT_LEFT, -1, taille, couleur)
		else:                                                # simple petit trait
			draw_line(Vector2(x, HAUTEUR - 10), Vector2(x, HAUTEUR - 2), Color(1, 1, 1, 0.7 * alpha), 1.5)
		a += 15
	draw_line(Vector2(LARGEUR * 0.5, 0), Vector2(LARGEUR * 0.5, HAUTEUR), Color(1.0, 0.85, 0.4), 2.0)  # trait central
	var texte := "%d°" % (roundi(cap) % 360)                 # direction en degrés sous le bandeau
	var largeur_texte := police.get_string_size(texte, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x
	draw_string_outline(police, Vector2((LARGEUR - largeur_texte) * 0.5, HAUTEUR + 17), texte, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, 4, Color(0, 0, 0, 0.6))
	draw_string(police, Vector2((LARGEUR - largeur_texte) * 0.5, HAUTEUR + 17), texte, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color.WHITE)
