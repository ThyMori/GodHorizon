# Petit rond de couleur en bas à gauche : état de la connexion à la météo réelle.
# Vert = tout va bien, orange = en partie (mer ou dernière réponse manquante, météo de test),
# rouge = météo simulée (pas de connexion), gris = en attente de la première réponse.
extends Control

## Couleur du rond (réglée par interface.gd).
var couleur := Color(0.6, 0.6, 0.6):
	set(c):
		if c != couleur:
			couleur = c
			queue_redraw()                                  # on ne redessine que si la couleur change


func _draw() -> void:
	draw_circle(Vector2.ZERO, 7.0, Color(0, 0, 0, 0.6))     # contour sombre, lisible sur tous les fonds
	draw_circle(Vector2.ZERO, 5.5, couleur)                 # le voyant
