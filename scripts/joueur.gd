# Joueur à la première personne : marcher, courir, sauter, regarder.
# Les touches sont définies par leur POSITION sur le clavier : la touche
# en haut à gauche des lettres est « Z » sur un clavier français (AZERTY).
extends CharacterBody3D

## Vitesse de marche, en mètres par seconde.
@export var vitesse_marche: float = 4.5
## Vitesse de course (touche Maj), en mètres par seconde.
@export var vitesse_course: float = 9.0
## Vitesse verticale au moment du saut.
@export var force_saut: float = 5.0
## Sensibilité de la souris (rotation par pixel déplacé).
@export var sensibilite_souris: float = 0.0025
## Vitesse de rotation avec les flèches, en radians par seconde.
@export var vitesse_fleches: float = 1.8

# Pesanteur lue dans les réglages du projet (9,8 m/s² par défaut).
var _gravite: float = ProjectSettings.get_setting("physics/3d/default_gravity")

# Nœud « Tête » : il porte la caméra et ne bascule que de haut en bas.
@onready var _tete: Node3D = $Tete


func _ready() -> void:
	_creer_touches()                                 # déclare les commandes du clavier
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED     # cache et bloque la souris pour regarder


# Associe chaque commande à une touche (par position physique sur le clavier).
func _creer_touches() -> void:
	_ajouter("avancer", KEY_W)        # Z sur AZERTY
	_ajouter("reculer", KEY_S)        # S
	_ajouter("gauche", KEY_A)         # Q sur AZERTY
	_ajouter("droite", KEY_D)         # D
	_ajouter("sauter", KEY_SPACE)     # barre d'espace
	_ajouter("courir", KEY_SHIFT)     # Maj
	_ajouter("tourner_gauche", KEY_LEFT)   # flèche gauche : tourner la tête
	_ajouter("tourner_droite", KEY_RIGHT)  # flèche droite
	_ajouter("lever_tete", KEY_UP)         # flèche haut : regarder vers le haut
	_ajouter("baisser_tete", KEY_DOWN)     # flèche bas


# Crée la commande si besoin et lui ajoute une touche.
func _ajouter(action: StringName, touche: Key) -> void:
	if not InputMap.has_action(action):      # la commande n'existe pas encore
		InputMap.add_action(action)          # on la crée
	var evenement := InputEventKey.new()     # description d'un appui de touche
	evenement.physical_keycode = touche      # position de la touche, quel que soit le clavier
	InputMap.action_add_event(action, evenement)


func _unhandled_input(event: InputEvent) -> void:
	var capturee := Input.mouse_mode == Input.MOUSE_MODE_CAPTURED   # la souris sert-elle à regarder ?
	if event is InputEventMouseMotion and capturee:                  # la souris bouge
		_regarder(-event.relative.x * sensibilite_souris, -event.relative.y * sensibilite_souris)
	elif event is InputEventMouseButton and event.pressed and not capturee:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED                 # un clic reprend la main
	elif event.is_action_pressed("ui_cancel"):                        # Échap
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE                  # libère la souris


# Tourne le corps (gauche-droite) et la tête (haut-bas).
func _regarder(lacet: float, tangage: float) -> void:
	rotate_y(lacet)                                                  # tout le corps pivote
	_tete.rotation.x = clampf(_tete.rotation.x + tangage, -1.4, 1.4) # la tête bascule, sans se retourner


func _physics_process(delta: float) -> void:
	if not is_on_floor():                       # en l'air
		velocity.y -= _gravite * delta          # la pesanteur fait tomber
	if Input.is_action_just_pressed("sauter") and is_on_floor():
		velocity.y = force_saut                 # saut, seulement les pieds au sol

	# Rotation au clavier avec les flèches.
	var lacet := Input.get_axis("tourner_droite", "tourner_gauche") * vitesse_fleches * delta
	var tangage := Input.get_axis("baisser_tete", "lever_tete") * vitesse_fleches * delta
	_regarder(lacet, tangage)

	# Direction voulue : x = gauche/droite, y = avant/arrière.
	var entree := Input.get_vector("gauche", "droite", "avancer", "reculer")
	var direction := (transform.basis * Vector3(entree.x, 0.0, entree.y)).normalized()  # dans le sens du regard
	var vitesse := vitesse_course if Input.is_action_pressed("courir") else vitesse_marche
	if global_position.y < -1.0:                # les pieds dans l'eau profonde
		vitesse *= 0.4                          # on avance beaucoup moins vite
	if direction != Vector3.ZERO:               # une touche de déplacement est appuyée
		velocity.x = direction.x * vitesse
		velocity.z = direction.z * vitesse
	else:                                       # aucune touche : on s'arrête en douceur
		velocity.x = move_toward(velocity.x, 0.0, vitesse)
		velocity.z = move_toward(velocity.z, 0.0, vitesse)
	move_and_slide()                            # déplace le corps en glissant contre le sol et les pentes
