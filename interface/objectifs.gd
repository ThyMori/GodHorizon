# Liste des objectifs en haut à gauche (1.47.0) : titre, puis une ligne par objectif, ✓ en ambre quand
# il est atteint, ○ en gris sinon. Lit jeu/objectifs.gd ; cachée pendant le chargement ou quand J la replie.
extends Control

const CHARTE := preload("res://interface/charte.gd")   # couleurs et polices
const OBJECTIFS := preload("res://jeu/objectifs.gd")   # la liste
const MARGE := 14.0                                    # écart au bord de l'écran (px)
const LIGNE := 20.0                                    # hauteur d'une ligne (px)

## Le nœud des objectifs (jeu/objectifs.gd), posé par ecran.gd.
var objectifs: Node


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE          # les clics traversent
	position = Vector2(MARGE, MARGE)
	size = Vector2(420.0, LIGNE * (OBJECTIFS.LISTE.size() + 2))


func _process(_delta: float) -> void:
	queue_redraw()                                       # (quelques lignes : redessinées à chaque image)


func _draw() -> void:
	if objectifs == null:
		return
	var police := CHARTE.texte()
	var faits: Dictionary = objectifs.get("faits")
	draw_rect(Rect2(Vector2(-8.0, -6.0), size + Vector2(8.0, 0.0)), CHARTE.JAUGE_FOND)   # fond discret
	draw_string(police, Vector2(0.0, 14.0), "%s   %d / %d   (J)" % [OBJECTIFS.TITRE, OBJECTIFS.nombre_faits(faits), OBJECTIFS.LISTE.size()],
		HORIZONTAL_ALIGNMENT_LEFT, -1, 15, CHARTE.AMBRE)
	var y := 14.0 + LIGNE + 4.0
	for o: Array in OBJECTIFS.LISTE:
		var fait := bool(faits.get(str(o[0]), false))
		draw_string(police, Vector2(0.0, y), ("✓  " if fait else "○  ") + str(o[1]), HORIZONTAL_ALIGNMENT_LEFT, -1, 14,
			CHARTE.AMBRE if fait else CHARTE.TEXTE)
		y += LIGNE
