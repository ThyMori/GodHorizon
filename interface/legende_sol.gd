# Légende des couleurs du sol réel (1.21.0) : un petit panneau en haut à droite, ouvert et fermé par la
# commande « legende ». Les couleurs sont lues dans la charte (CHARTE.PALETTE_SOL, celles que le sol
# utilise vraiment) et les noms dans noyau/sol_reel.gd (NOMS, même ordre) : rien n'est recopié ici.
# Sous le soleil et la brume, le sol paraît un peu plus clair ou plus sombre que la pastille.
extends Control

const CHARTE := preload("res://interface/charte.gd")    # couleurs du sol et polices
const SOL_REEL := preload("res://noyau/sol_reel.gd")     # noms des classes du sol

const LIGNE := 22.0                  # hauteur d'une ligne (px)
const PASTILLE := 14.0               # côté du carré de couleur (px)
const MARGE := 12.0                  # marge intérieure du panneau (px)
const LARGEUR := 300.0               # largeur du panneau (px)


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE           # les clics traversent
	visible = false                                      # fermée au départ (commande « legende »)


## Ouvre ou ferme la légende ; rend vrai si elle est maintenant ouverte.
func basculer() -> bool:
	visible = not visible
	queue_redraw()
	return visible


func _process(_d: float) -> void:
	if not visible:
		return
	var n := SOL_REEL.NOMS.size()                        # classes à montrer (la réserve de la palette ne l'est pas)
	size = Vector2(LARGEUR, MARGE * 2.0 + LIGNE * (n + 1))
	position = Vector2(get_viewport_rect().size.x - size.x - 12.0, 12.0)   # coin haut droit, recalé si la fenêtre change


func _draw() -> void:
	var police := CHARTE.texte()
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.0, 0.0, 0.0, 0.55))       # fond sombre translucide
	draw_string(CHARTE.titre(), Vector2(MARGE, MARGE + 16.0), "COULEURS DU SOL", HORIZONTAL_ALIGNMENT_LEFT, -1, 17, CHARTE.TEXTE)
	for i: int in SOL_REEL.NOMS.size():
		var y := MARGE + LIGNE * (i + 1)                 # haut de la ligne
		var couleur: Color = CHARTE.PALETTE_SOL[i]        # la couleur que le sol utilise
		draw_rect(Rect2(MARGE, y + (LIGNE - PASTILLE) * 0.5, PASTILLE, PASTILLE), couleur)
		draw_rect(Rect2(MARGE, y + (LIGNE - PASTILLE) * 0.5, PASTILLE, PASTILLE), Color(1, 1, 1, 0.35), false, 1.0)   # liseré (couleurs sombres)
		draw_string(police, Vector2(MARGE + PASTILLE + 8.0, y + LIGNE * 0.5 + 5.0), str(SOL_REEL.NOMS[i]), HORIZONTAL_ALIGNMENT_LEFT, LARGEUR - PASTILLE - MARGE * 2.0 - 8.0, 14, CHARTE.TEXTE)
