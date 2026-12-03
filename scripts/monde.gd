# Chef d'orchestre de la scène : soleil, position de départ, océan qui suit le joueur,
# plein écran (F11).
extends Node3D

## Hauteur du soleil au-dessus de l'horizon, en degrés.
@export var hauteur_soleil: float = 22.0
## Direction du soleil (0 = nord), en degrés.
@export var direction_soleil: float = 120.0

@onready var _soleil: DirectionalLight3D = $Soleil   # lumière du soleil
@onready var _ocean: MeshInstance3D = $Ocean          # surface de la mer, autour du joueur
@onready var _ocean_lointain: MeshInstance3D = $OceanLointain  # mer plate jusqu'à l'horizon (20 km)
@onready var _ile = $Ile                               # terrain (script ile.gd)
@onready var _joueur: CharacterBody3D = $Joueur       # personnage

# Écart entre deux points de la grille de l'océan (taille 1600 m / 400 cases).
const PAS_OCEAN := 4.0


func _ready() -> void:
	_soleil.rotation_degrees = Vector3(-hauteur_soleil, direction_soleil, 0.0)  # oriente le soleil
	placer_joueur()                                                              # pose le joueur sur la plage


## Pose le joueur sur la plage, à l'est de l'île, face à la mer.
func placer_joueur() -> void:
	var x: float = _ile.taille * 0.5                        # part du bord de la zone, côté est
	while x > 0.0 and _ile.hauteur_a(x, 0.0) < 2.0:         # avance vers le centre tant qu'on est dans l'eau
		x -= 1.0
	x -= 4.0                                                # quelques pas plus haut sur la plage
	_joueur.global_position = Vector3(x, _ile.hauteur_a(x, 0.0) + 1.0, 0.0)  # un mètre au-dessus du sol
	_joueur.velocity = Vector3.ZERO                         # aucune vitesse résiduelle
	_joueur.rotation.y = -PI / 2.0                          # regarde vers l'est (la mer)


func _process(_delta: float) -> void:
	var p := _joueur.global_position
	# L'océan suit le joueur, par sauts d'une case pour que les vagues ne « glissent » pas.
	_ocean.global_position = Vector3(snappedf(p.x, PAS_OCEAN), 0.0, snappedf(p.z, PAS_OCEAN))
	_ocean_lointain.global_position = _ocean.global_position  # la mer lointaine suit aussi
	if p.y < -40.0:                                          # tombé hors du monde
		placer_joueur()                                      # retour sur la plage


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_F11:
		var fenetre := DisplayServer.window_get_mode()       # mode actuel de la fenêtre
		if fenetre == DisplayServer.WINDOW_MODE_FULLSCREEN:  # déjà en plein écran
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_MAXIMIZED)
		else:
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
