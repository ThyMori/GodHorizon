# Joueur à la première personne, en greybox (une capsule) : marcher, courir, sauter, regarder.
# Les touches sont définies par leur POSITION sur le clavier : la touche en haut à gauche
# des lettres est « Z » sur un clavier français (AZERTY).
# Mode « vol » (commande de console) : on traverse tout, Espace monte, Ctrl descend, pour explorer.
extends CharacterBody3D

## Vitesse de marche (m/s) : celle d'un vrai piéton (5 km/h).
@export var vitesse_marche: float = 1.4
## Vitesse de course, touche Maj (m/s).
@export var vitesse_course: float = 9.0
## Vitesse en mode vol (m/s), ×5 avec Maj.
@export var vitesse_vol: float = 20.0
## Vitesse verticale au moment du saut (m/s).
@export var force_saut: float = 5.0
## Sensibilité de la souris (radians par point d'écran).
@export var sensibilite_souris: float = 0.0025
## Vitesse de rotation avec les flèches (radians par seconde).
@export var vitesse_fleches: float = 1.8

## Faux quand une fenêtre (console, menu) prend le clavier : le joueur ne bouge plus.
var commandes_actives := true
## Vrai = figé en l'air (en attendant que le sol soit construit).
var gele := true
## Vrai = mode vol (pas de pesanteur, pas de collision).
var vol := false

var _gravite: float = ProjectSettings.get_setting("physics/3d/default_gravity")   # 9,8 m/s²
@onready var _tete: Node3D = $Tete                         # porte la caméra, ne bascule que de haut en bas


func _ready() -> void:
	_creer_touches()                                        # déclare les commandes du clavier


# Associe chaque commande à une touche (par position physique sur le clavier).
func _creer_touches() -> void:
	_ajouter("avancer", KEY_W)                              # Z sur AZERTY
	_ajouter("reculer", KEY_S)                              # S
	_ajouter("gauche", KEY_A)                               # Q sur AZERTY
	_ajouter("droite", KEY_D)                               # D
	_ajouter("sauter", KEY_SPACE)                           # barre d'espace
	_ajouter("courir", KEY_SHIFT)                           # Maj
	_ajouter("descendre", KEY_CTRL)                         # Ctrl : descendre en mode vol
	_ajouter("tourner_gauche", KEY_LEFT)                    # flèches : regarder
	_ajouter("tourner_droite", KEY_RIGHT)
	_ajouter("lever_tete", KEY_UP)
	_ajouter("baisser_tete", KEY_DOWN)


# Crée la commande si besoin et lui ajoute une touche (position physique).
func _ajouter(action: StringName, touche: Key) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action)
	var e := InputEventKey.new()
	e.physical_keycode = touche                             # position sur le clavier, pas la lettre
	InputMap.action_add_event(action, e)


func _unhandled_input(event: InputEvent) -> void:
	if not commandes_actives:
		return
	if event is InputEventMouseButton and event.pressed and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED        # un clic dans le jeu reprend la souris
	elif event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		_tourner(-event.relative.x * sensibilite_souris, -event.relative.y * sensibilite_souris)


# Tourne le corps (gauche-droite) et la tête (haut-bas, bornée à ±89°).
func _tourner(lacet: float, tangage: float) -> void:
	rotate_y(lacet)
	_tete.rotation.x = clampf(_tete.rotation.x + tangage, deg_to_rad(-89.0), deg_to_rad(89.0))


func _physics_process(delta: float) -> void:
	if gele:
		velocity = Vector3.ZERO                             # on attend le sol
		return
	var actif := commandes_actives
	# Flèches : regarder.
	if actif:
		var fl := Input.get_axis("tourner_droite", "tourner_gauche")
		var ht := Input.get_axis("baisser_tete", "lever_tete")
		_tourner(fl * vitesse_fleches * delta, ht * vitesse_fleches * delta)
	# Direction voulue, dans le repère du corps (devant = -z).
	var entree := Input.get_vector("gauche", "droite", "avancer", "reculer") if actif else Vector2.ZERO
	var direction := (transform.basis * Vector3(entree.x, 0.0, entree.y)).normalized()
	var court := actif and Input.is_action_pressed("courir")
	if vol:
		var v := vitesse_vol * (5.0 if court else 1.0)
		var monte := 0.0
		if actif:
			monte = Input.get_axis("descendre", "sauter")   # Espace monte, Ctrl descend
		velocity = direction * v + Vector3.UP * monte * v
		position += velocity * delta                        # on traverse tout
		return
	var v := vitesse_course if court else vitesse_marche
	velocity.x = direction.x * v
	velocity.z = direction.z * v
	if is_on_floor():
		if actif and Input.is_action_just_pressed("sauter"):
			velocity.y = force_saut                         # saut
	else:
		velocity.y -= _gravite * delta                      # chute
	move_and_slide()                                        # avance en glissant contre les obstacles
