# Chef d'orchestre de la scène : départ à Lannion, terrain, océan et herbe qui suivent le joueur,
# plein écran (F11).
extends Node3D

@onready var _ocean: MeshInstance3D = $Ocean          # surface de la mer, autour du joueur
@onready var _ocean_lointain: MeshInstance3D = $OceanLointain  # mer plate jusqu'à l'horizon (20 km)
@onready var _terrain = $Terrain                       # monde réel par morceaux (script terrain.gd)
@onready var _joueur: CharacterBody3D = $Joueur       # personnage
@onready var _arbres = $Arbres                         # arbres (script arbres.gd)
@onready var _herbe = $Herbe                           # herbe autour du joueur (script herbe.gd)

# Écart entre deux points de la grille de l'océan (taille 1600 m / 400 cases).
const PAS_OCEAN := 4.0

## Vrai tant que le sol autour du point de départ n'est pas encore construit.
var en_chargement := true


func _ready() -> void:
	_arbres.preparer()                                   # formes d'arbres
	_herbe.preparer()                                    # grille d'herbe
	_joueur.global_position = Vector3(0.0, 400.0, 0.0)   # en attendant le sol : au-dessus de Lannion
	_joueur.set_physics_process(false)                   # immobile tant que le sol n'existe pas


## Pose le joueur au centre de Lannion (x = 0, z = 0), regard vers le nord (la mer).
func placer_joueur() -> void:
	_joueur.global_position = Vector3(0.0, _terrain.hauteur(0.0, 0.0) + 1.0, 0.0)
	_joueur.velocity = Vector3.ZERO                      # aucune vitesse résiduelle
	_joueur.rotation.y = 0.0                             # regarde vers le nord (-z)


func _process(_delta: float) -> void:
	var p := _joueur.global_position
	if en_chargement:
		p = Vector3.ZERO                                 # on construit d'abord autour du départ
	_terrain.suivre(p)                                   # charge le terrain autour du joueur
	if en_chargement and _terrain.pret:                  # le sol est là : on pose le joueur
		en_chargement = false
		placer_joueur()
		_joueur.set_physics_process(true)
	# L'océan suit le joueur, par sauts d'une case pour que les vagues ne « glissent » pas.
	_ocean.global_position = Vector3(snappedf(p.x, PAS_OCEAN), 0.0, snappedf(p.z, PAS_OCEAN))
	_ocean_lointain.global_position = _ocean.global_position  # la mer lointaine suit aussi
	_herbe.suivre(p)                                     # l'herbe suit le joueur
	if not en_chargement and p.y < _terrain.hauteur(p.x, p.z) - 30.0:   # passé sous le sol
		_joueur.global_position.y = _terrain.hauteur(p.x, p.z) + 1.0    # remis dessus


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_F11:
		var fenetre := DisplayServer.window_get_mode()       # mode actuel de la fenêtre
		if fenetre == DisplayServer.WINDOW_MODE_FULLSCREEN:  # déjà en plein écran
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_MAXIMIZED)
		else:
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
