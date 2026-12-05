# Joueur à la première personne : marcher, courir, sauter, regarder.
# Les touches sont définies par leur POSITION sur le clavier : la touche
# en haut à gauche des lettres est « Z » sur un clavier français (AZERTY).
extends CharacterBody3D

## Vitesse de marche, en mètres par seconde : celle d'un vrai piéton (5 km/h).
@export var vitesse_marche: float = 1.4
## Vitesse de sprint (touche Maj), en mètres par seconde : 9 m/s (32 km/h), un très bon sprinteur.
## (12,4 m/s, la pointe d'Usain Bolt, essayée en 0.32.0, ne faisait pas réaliste.)
@export var vitesse_course: float = 9.0
## Vitesse verticale au moment du saut.
@export var force_saut: float = 5.0
## Sensibilité de la souris (rotation par pixel déplacé).
@export var sensibilite_souris: float = 0.0025
## Vitesse de rotation avec les flèches, en radians par seconde.
@export var vitesse_fleches: float = 1.8
## Vitesse de nage, en mètres par seconde (Maj : nage rapide, deux fois plus).
@export var vitesse_nage: float = 1.4
## Profondeur d'eau au-dessus des pieds à partir de laquelle on nage (mètres).
@export var profondeur_nage: float = 1.3
## Hauteur des yeux au-dessus de l'eau quand on nage (mètres).
@export var yeux_hors_eau: float = 0.3
## Plus haute marche franchie sans sauter (m) : bancs et hiloires du voilier, marches, trottoirs.
@export var vitesse_echelle := 1.1          # vitesse de montée d'une échelle (m/s)
@export var hauteur_marche: float = 0.45
## Vitesse accroupi (touche Ctrl maintenue), en mètres par seconde.
@export var vitesse_accroupi: float = 0.9

## Hauteur du corps et des yeux, debout et accroupi (mètres).
const TAILLE_DEBOUT := 1.8
const TAILLE_ACCROUPI := 1.15
const YEUX_DEBOUT := 1.65
const YEUX_ACCROUPI := 1.05

## Vrai quand le joueur nage (lu par l'interface).
var nage := false
## Vrai quand le joueur est accroupi (lu par corps.gd pour l'animation).
var accroupi := false
var _accroupi_bloque := false   # double appui sur Ctrl : on reste accroupi sans tenir la touche
var _baisse := 0.0                 # secondes pendant lesquelles on reste baissé tout seul (linteau bas)
var _dernier_ctrl := -10000     # instant (ms) du dernier appui sur Ctrl

# Pesanteur lue dans les réglages du projet (9,8 m/s² par défaut).
var _gravite: float = ProjectSettings.get_setting("physics/3d/default_gravity")

# Nœud « Tête » : il porte la caméra et ne bascule que de haut en bas.
@onready var _tete: Node3D = $Tete
# Terrain : donne le niveau de l'eau (mer ou rivière) sous le joueur.
@onready var _terrain = get_parent().get_node("Terrain")
@onready var _ambiance = get_parent().get_node("Ambiance_meteo")   # courant de la mer
@onready var _voilier = get_parent().get_node_or_null("Voilier")   # bateau qui peut nous porter
@onready var _forme: CapsuleShape3D = ($Corps as CollisionShape3D).shape   # capsule de collision du corps


func _ready() -> void:
	_creer_touches()                                 # déclare les commandes du clavier
	collision_mask |= 2                              # on marche aussi sur le voilier (couche 2)…
	platform_floor_layers = 0xFFFFFFFF & ~2          # …mais c'est nous qui suivons ses mouvements (pas Godot)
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
	_ajouter("regard_libre", KEY_ALT)      # Alt maintenu : regarder autour sans tourner le corps
	_ajouter("accroupir", KEY_CTRL)        # Ctrl maintenu : s'accroupir
	_ajouter("agir", KEY_F)                # F : ouvrir, fermer, allumer ce qu'on regarde (voilier.gd)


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
# Alt maintenu (regard libre, comme dans Skyrim) : seule la tête tourne, jusqu'à 100° de chaque côté.
func _regarder(lacet: float, tangage: float) -> void:
	if Input.is_action_pressed("regard_libre"):
		_tete.rotation.y = clampf(_tete.rotation.y + lacet, -1.75, 1.75)   # la tête tourne, le corps garde son cap
	else:
		rotate_y(lacet)                                              # tout le corps pivote
	_tete.rotation.x = clampf(_tete.rotation.x + tangage, -1.4, 1.4) # la tête bascule, sans se retourner


func _physics_process(delta: float) -> void:
	# À bord du voilier : on bouge avec lui (houle, évitage), avant de marcher.
	if _voilier != null and _voilier.porte(global_position):
		global_position = _voilier.deplacement * global_position
		rotate_y(_voilier.tour)                         # le regard tourne avec le bateau
	# Eau sous le joueur : la mer (niveau 0) ou une rivière ou un lac plus haut.
	var niveau: float = _terrain.niveau_eau(global_position.x, global_position.z)
	nage = niveau - global_position.y > profondeur_nage     # assez d'eau au-dessus des pieds pour nager

	if nage:                                                # dans l'eau : on flotte, les yeux hors de l'eau
		var cible := niveau + yeux_hors_eau - _tete.position.y   # hauteur des pieds qui met les yeux à 30 cm
		if Input.is_action_pressed("sauter"):
			cible += 0.25                                   # Espace : on se hisse un peu (pour sortir sur la rive)
		velocity.y = clampf((cible - global_position.y) * 3.0, -2.0, 2.0)  # remonte ou descend en douceur
	elif not is_on_floor():                     # en l'air
		velocity.y -= _gravite * delta          # la pesanteur fait tomber
	if Input.is_action_just_pressed("sauter") and is_on_floor() and not nage and not accroupi:
		velocity.y = force_saut                 # saut, seulement les pieds au sol
	_accroupir(delta)

	# Alt relâché : la tête revient doucement dans l'axe du corps (environ un quart de seconde).
	if not Input.is_action_pressed("regard_libre"):
		_tete.rotation.y = lerp_angle(_tete.rotation.y, 0.0, 1.0 - exp(-12.0 * delta))

	# Rotation au clavier avec les flèches.
	var lacet := Input.get_axis("tourner_droite", "tourner_gauche") * vitesse_fleches * delta
	var tangage := Input.get_axis("baisser_tete", "lever_tete") * vitesse_fleches * delta
	_regarder(lacet, tangage)

	# Direction voulue : x = gauche/droite, y = avant/arrière.
	var entree := Input.get_vector("gauche", "droite", "avancer", "reculer")
	var direction := (transform.basis * Vector3(entree.x, 0.0, entree.y)).normalized()  # dans le sens du regard
	var vitesse := vitesse_course if Input.is_action_pressed("courir") else vitesse_marche
	if nage:                                    # à la nage : bien plus lent qu'à pied
		vitesse = vitesse_nage * (2.0 if Input.is_action_pressed("courir") else 1.0)
	elif accroupi:
		vitesse = vitesse_accroupi              # accroupi : à petits pas
	if direction != Vector3.ZERO:               # une touche de déplacement est appuyée
		velocity.x = direction.x * vitesse
		velocity.z = direction.z * vitesse
	else:                                       # aucune touche : on s'arrête en douceur
		velocity.x = move_toward(velocity.x, 0.0, vitesse)
		velocity.z = move_toward(velocity.z, 0.0, vitesse)
	# En mer, le courant réel emporte le nageur (la rivière garde son propre comportement).
	var derive := Vector3.ZERO
	if nage and absf(niveau - _terrain.niveau_mer) < 0.05:
		var c: Vector2 = _ambiance.courant                 # courant de surface (m/s), x = est, y = sud
		derive = Vector3(c.x, 0.0, c.y)
	velocity += derive                          # le courant s'ajoute à la nage
	if direction != Vector3.ZERO and not nage:
		_se_baisser(direction)                  # tête contre un linteau bas : on se baisse tout seul
		_echelle(direction)                     # au pied de l'échelle du voilier : on la monte
	move_and_slide()                            # déplace le corps en glissant contre le sol et les pentes
	if direction != Vector3.ZERO and not nage:
		_monter_marche(direction)               # bloqué par une marche basse : on monte dessus
	velocity -= derive                          # retiré aussitôt : seule la nage s'amortit à l'image suivante


# Ctrl maintenu : on s'accroupit (corps plus court, yeux plus bas). Relâché : on se relève, seulement
# s'il y a la place au-dessus de la tête (sous un toit bas, on reste accroupi).
# Double appui sur Ctrl (choix de Thierry, 0.43.1) : on reste accroupi ; un nouvel appui relève.
func _accroupir(delta: float) -> void:
	if Input.is_action_just_pressed("accroupir"):
		var maintenant := Time.get_ticks_msec()
		if _accroupi_bloque:
			_accroupi_bloque = false                        # un appui : on ne reste plus accroupi
			maintenant = -10000                             # cet appui ne compte pas pour un double appui
		elif maintenant - _dernier_ctrl < 350:
			_accroupi_bloque = true                         # deux appuis en moins de 0,35 s : bloqué accroupi
		_dernier_ctrl = maintenant
	if nage:
		_accroupi_bloque = false                            # dans l'eau, on nage
	_baisse = maxf(_baisse - delta, 0.0)
	var veut := (Input.is_action_pressed("accroupir") or _accroupi_bloque or _baisse > 0.0) and not nage
	if veut and not accroupi:
		accroupi = true
		_forme.height = TAILLE_ACCROUPI                     # capsule raccourcie, pieds au même endroit
		($Corps as CollisionShape3D).position.y = TAILLE_ACCROUPI * 0.5
	elif not veut and accroupi:
		if not test_move(global_transform, Vector3(0.0, TAILLE_DEBOUT - TAILLE_ACCROUPI, 0.0)):   # place libre ?
			accroupi = false
			_forme.height = TAILLE_DEBOUT
			($Corps as CollisionShape3D).position.y = TAILLE_DEBOUT * 0.5
	var yeux := YEUX_ACCROUPI if accroupi else YEUX_DEBOUT
	_tete.position.y = move_toward(_tete.position.y, yeux, delta * 3.0)   # les yeux descendent en 0,2 s


# Tête contre un obstacle bas (porte, bord du capot) alors qu'accroupi on passerait : on se baisse
# tout seul pendant au moins 0,4 s (puis on se relève dès qu'il y a la place, comme en lâchant Ctrl).
func _se_baisser(direction: Vector3) -> void:
	if not is_on_wall() and _baisse <= 0.0:
		return                                              # rien touché au dernier pas : pas d'essai (0.45.1, coûteux à bord)
	var pas := direction * 0.15
	var corps := $Corps as CollisionShape3D
	if accroupi:
		if _baisse > 0.0:                                   # baissé tout seul : debout, passerait-on ?
			_forme.height = TAILLE_DEBOUT
			corps.position.y = TAILLE_DEBOUT * 0.5
			var bloque := test_move(global_transform, pas) or test_move(global_transform, Vector3.ZERO)
			_forme.height = TAILLE_ACCROUPI
			corps.position.y = TAILLE_ACCROUPI * 0.5
			if bloque:
				_baisse = 0.4                               # toujours sous l'obstacle : on reste baissé
		return
	if _voilier == null or not _voilier.porte(global_position):
		return                                              # seulement à bord (0.45.1 : dehors, on s'accroupissait en courant)
	var choc := KinematicCollision3D.new()
	if not test_move(global_transform, pas, choc):
		return                                              # rien devant : on avance debout
	if choc.get_position().y - global_position.y < TAILLE_ACCROUPI:
		return                                              # l'obstacle est bas (marche, banc) : ce n'est pas un linteau
	_forme.height = TAILLE_ACCROUPI                         # essai avec le corps baissé
	corps.position.y = TAILLE_ACCROUPI * 0.5
	var passe := not test_move(global_transform, pas)
	_forme.height = TAILLE_DEBOUT
	corps.position.y = TAILLE_DEBOUT * 0.5
	if passe:
		_baisse = 0.4
		accroupi = true
		_forme.height = TAILLE_ACCROUPI
		corps.position.y = TAILLE_ACCROUPI * 0.5


# Échelle de descente du voilier : en avançant vers le haut de l'échelle (vers l'arrière du bateau),
# on monte à vitesse_echelle ; pour descendre, on avance simplement vers la cabine.
func _echelle(direction: Vector3) -> void:
	if _voilier == null or not _voilier.sur_echelle(global_position):
		return
	var vers_bateau: Vector3 = _voilier.global_basis.inverse() * direction   # sens de la marche dans le repère du bateau
	if vers_bateau.z > 0.3:
		velocity.y = vitesse_echelle


# Marche basse devant soi (moins de « hauteur_marche ») : si la place est libre au-dessus et juste
# devant, on se pose dessus, comme on enjambe une marche. Seulement pieds au sol et contre un obstacle.
# Sous un plafond bas (porte de cabine, accroupi), on essaie aussi de lever moins haut.
func _monter_marche(direction: Vector3) -> void:
	if not is_on_floor() or not is_on_wall():
		return
	for levee: float in [hauteur_marche, 0.3, 0.2]:         # de la plus haute marche à la plus petite
		var haut := Vector3(0.0, levee, 0.0)
		if test_move(global_transform, haut):                # plafond trop bas pour lever autant
			continue
		var leve := global_transform.translated(haut)
		var avance := direction * 0.2
		if test_move(leve, avance):                          # toujours bloqué à cette hauteur : marche plus haute ou mur
			continue
		var choc := KinematicCollision3D.new()
		var pose := leve.translated(avance)
		if test_move(pose, -haut, choc) and choc.get_normal().y > 0.7:   # un dessus plat où se poser
			var arrivee := pose.origin + choc.get_travel()
			if arrivee.y > global_position.y + 0.05:          # c'est bien une marche, pas une descente
				global_position = arrivee
		return
