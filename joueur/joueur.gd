# Joueur à la première personne, en greybox (une capsule) : marcher, courir, sprinter, se faufiler,
# sauter, regarder. Touches de Skyrim par défaut (joueur/touches.gd), modifiables dans le menu Échap.
# Les touches sont définies par leur POSITION sur le clavier : la touche en haut à gauche
# des lettres est « Z » sur un clavier français (AZERTY).
# Allure comme Skyrim : on court par défaut ; Maj maintenue = marcher ; Verr. Maj = toujours marcher
# (ou toujours courir) ; Alt maintenue = sprint ; Ctrl = discrétion (accroupi, lent) ; C = avance auto.
# Mode « vol » (commande de console) : on traverse tout, Espace monte, Ctrl descend, pour explorer.
# Dans la mer, on nage : on flotte la tête hors de l'eau et on suit les vagues ; Ctrl = plonger.
extends CharacterBody3D

const TOUCHES := preload("res://joueur/touches.gd")    # liste des commandes et touches choisies

## Vitesse de marche (m/s) : celle d'un vrai piéton (5 km/h).
@export var vitesse_marche: float = 1.4
## Vitesse de course (m/s) : petite foulée qu'on tient longtemps (12,6 km/h), allure par défaut.
@export var vitesse_course: float = 3.5
## Vitesse de sprint, Alt maintenue (m/s) : 9 m/s, choisi par Thierry dans l'ancien jeu.
@export var vitesse_sprint: float = 9.0
## En discrétion, la vitesse (marche ou course) est multipliée par ce nombre.
@export var facteur_discretion: float = 0.5
## Vitesse en mode vol (m/s), ×5 avec le sprint.
@export var vitesse_vol: float = 20.0
## Vitesse de nage (m/s), ×2 avec le sprint (brasse tranquille / crawl).
@export var vitesse_nage: float = 1.0
## Vitesse verticale au moment du saut (m/s).
@export var force_saut: float = 5.0
## Sensibilité de la souris (radians par point d'écran).
@export var sensibilite_souris: float = 0.0025
## Vitesse de rotation avec les flèches (radians par seconde).
@export var vitesse_fleches: float = 1.8

## Faux quand une fenêtre (console, menu) prend le clavier : le joueur ne bouge plus.
var commandes_actives := true
## (1.45.0) Vrai pendant le sommeil (jeu/sommeil.gd) : le personnage reste assis, immobile.
var endormi := false
## (1.69.0) Vrai pendant un travail chronométré (jeu/travail.gd) : le personnage reste sur place, accroupi à l'ouvrage.
var occupe := false
## (1.88.0) Animation du travail en cours (vide : accroupi à l'ouvrage, « Fixing_Kneeling ») : « Sword_Attack » pour la hache.
var geste := ""
## Vrai = figé en l'air (en attendant que le sol soit construit).
var gele := true
## Vrai = mode vol (pas de pesanteur, pas de collision).
var vol := false
## La mer (monde/mer.gd), réglée par le monde : hauteur de l'eau en chaque point.
var mer: Node3D = null
## Les lacs (noyau/lacs.gd), réglés par le monde : niveau de l'eau douce en chaque point.
var lacs: Node = null
## Les rivières (noyau/rivieres.gd), réglées par le monde : niveau de l'eau qui coule en chaque point.
var rivieres: Node = null
## Vrai quand on nage (l'eau dépasse la poitrine).
var nage := false
## Vrai = accroupi, en discrétion (Ctrl).
var discretion := false
## Vrai = on avance tout seul (C) ; avancer ou reculer l'arrête.
var avance_auto := false
## Faux quand le corps n'en peut plus (jeu/survie.gd : soif ou fatigue fortes) : pas de sprint.
var peut_sprinter := true
## Faux quand le corps est à bout (jeu/survie.gd) : on ne peut que marcher.
var peut_courir := true
## Allure de la dernière image, pour l'écran : "marche", "course", "sprint", "discrétion", "nage", "vol" ou "" (arrêté).
var allure := ""

const PROFONDEUR_NAGE := 1.25                               # on nage quand l'eau dépasse les pieds de 1,25 m
const TETE_HORS_DE_L_EAU := 0.25                            # en nageant, les yeux restent 25 cm au-dessus de l'eau
const YEUX_DEBOUT := 1.65                                   # hauteur des yeux debout (m)
const YEUX_ACCROUPI := 1.05                                 # hauteur des yeux accroupi (m)
const TAILLE_DEBOUT := 1.8                                  # hauteur de la capsule debout (m)
const TAILLE_ACCROUPI := 1.2                                # hauteur de la capsule accroupi (m)

var _gravite: float = ProjectSettings.get_setting("physics/3d/default_gravity")   # 9,8 m/s²
@onready var _tete: Node3D = $Tete                         # porte la caméra, ne bascule que de haut en bas
@onready var _corps: CollisionShape3D = $Corps             # capsule de collision (rapetisse accroupi)
@onready var _silhouette: MeshInstance3D = $Silhouette     # capsule visible, remplacée par le corps (joueur/corps.gd)


func _ready() -> void:
	TOUCHES.charger()                                       # touches choisies (sinon celles de Skyrim)
	TOUCHES.appliquer()                                     # posées dans le moteur
	_corps.shape = _corps.shape.duplicate()                 # capsule à soi (on change sa hauteur)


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
	if endormi:
		velocity = Vector3.ZERO                             # (1.45.0) on dort : on ne bouge pas
		allure = "sommeil"
		return
	if occupe:
		velocity = Vector3.ZERO                             # (1.69.0) à l'ouvrage : sur place
		allure = ""
		return
	var actif := commandes_actives
	# Flèches : regarder.
	if actif:
		var fl := Input.get_axis("tourner_droite", "tourner_gauche")
		var ht := Input.get_axis("baisser_tete", "lever_tete")
		_tourner(fl * vitesse_fleches * delta, ht * vitesse_fleches * delta)
	# Bascules (un appui) : verrou de course, avance auto, discrétion.
	if actif and Input.is_action_just_pressed("verrou_course"):
		TOUCHES.toujours_courir = not TOUCHES.toujours_courir   # comme Verr. Maj dans Skyrim
		TOUCHES.enregistrer()                               # gardé pour la prochaine partie
	if actif and Input.is_action_just_pressed("avance_auto"):
		avance_auto = not avance_auto
	if actif and (Input.is_action_just_pressed("avancer") or Input.is_action_just_pressed("reculer")):
		avance_auto = false                                 # reprendre la main arrête l'avance auto
	if actif and Input.is_action_just_pressed("discretion") and not vol and not nage:
		_accroupir(not discretion)                          # Ctrl : se baisser ou se relever
	# Direction voulue, dans le repère du corps (devant = -z).
	var entree := Input.get_vector("gauche", "droite", "avancer", "reculer") if actif else Vector2.ZERO
	if avance_auto and entree.y == 0.0:
		entree.y = -1.0                                     # avance seul (on peut encore aller de côté)
	var direction := (transform.basis * Vector3(entree.x, 0.0, entree.y)).normalized()
	var sprint := actif and Input.is_action_pressed("sprinter") and entree.y < 0.0   # sprint seulement vers l'avant
	var sprint_terre := sprint and peut_sprinter               # à pied, le corps doit pouvoir sprinter (en vol et à la nage : toujours)
	if vol:
		nage = false                                        # en vol on ne nage pas
		_accroupir(false)
		var v := vitesse_vol * (5.0 if actif and Input.is_action_pressed("sprinter") else 1.0)   # sprint = ×5, dans tous les sens
		var monte := 0.0
		if actif:
			monte = Input.get_axis("discretion", "sauter")  # Espace monte, Ctrl descend
		velocity = direction * v + Vector3.UP * monte * v
		position += velocity * delta                        # on traverse tout
		allure = "vol"
		return
	# Nage : l'eau dépasse la poitrine.
	var eau: float = mer.surface(position.x, position.z) if mer != null else -INF
	if lacs != null:
		var n: float = lacs.niveau_en(position.x, position.z)
		if not is_nan(n):
			eau = maxf(eau, n)                              # dans un lac : on y nage aussi
	if rivieres != null:
		var r: float = rivieres.niveau_en(position.x, position.z)
		if not is_nan(r):
			eau = maxf(eau, r)                              # dans une rivière aussi
	nage = position.y < eau - PROFONDEUR_NAGE + (0.5 if nage else 0.0)   # marge : on ne sort pas de l'eau à chaque vague
	if nage:
		_accroupir(false)                                   # on ne nage pas accroupi
		_nager(direction, sprint, actif, eau, delta)
		allure = "nage"
		return
	var court := TOUCHES.toujours_courir
	if actif and Input.is_action_pressed("marcher_courir"):
		court = not court                                   # Maj maintenue : l'autre allure
	court = court and peut_courir                           # à bout de forces : marche seule
	sprint = sprint_terre and peut_courir                    # à pied : sprint seulement si le corps le permet
	if sprint and discretion:
		_accroupir(false)                                   # sprinter relève (comme Skyrim)
	var v := vitesse_sprint if sprint else (vitesse_course if court else vitesse_marche)
	if discretion:
		v *= facteur_discretion                             # accroupi : lent et discret
	velocity.x = direction.x * v
	velocity.z = direction.z * v
	allure = "" if direction == Vector3.ZERO else ("discrétion" if discretion else ("sprint" if sprint else ("course" if court else "marche")))
	if is_on_floor():
		if actif and Input.is_action_just_pressed("sauter"):
			_accroupir(false)                               # on se relève pour sauter
			velocity.y = force_saut                         # saut
	else:
		velocity.y -= _gravite * delta                      # chute
	move_and_slide()                                        # avance en glissant contre les obstacles


# Se baisse (capsule plus petite, yeux plus bas) ou se relève.
func _accroupir(oui: bool) -> void:
	if oui == discretion:
		return                                              # déjà dans cette position
	discretion = oui
	var taille := TAILLE_ACCROUPI if oui else TAILLE_DEBOUT
	var capsule := _corps.shape as CapsuleShape3D
	capsule.height = taille                                 # capsule plus basse, pieds au même endroit
	_corps.position.y = taille / 2.0
	_silhouette.scale.y = taille / TAILLE_DEBOUT            # silhouette tassée de même
	_silhouette.position.y = taille / 2.0
	_tete.position.y = YEUX_ACCROUPI if oui else YEUX_DEBOUT   # yeux plus bas


# Nage : on avance à vitesse de nageur ; on remonte vers la surface (les yeux juste au-dessus de
# l'eau, qui suit les vagues) sauf si on plonge (Ctrl) ; Espace = remonter plus vite ; sprint = crawl.
func _nager(direction: Vector3, sprint: bool, actif: bool, eau: float, delta: float) -> void:
	var v := vitesse_nage * (2.0 if sprint else 1.0)
	var flot := Vector2.ZERO                                # courant de la rivière (et de la marée dans un estuaire)
	if rivieres != null and not is_nan(float(rivieres.niveau_en(position.x, position.z))):
		flot = rivieres.courant_en(position.x, position.z)
	velocity.x = direction.x * v + flot.x                   # le courant emporte le nageur
	velocity.z = direction.z * v + flot.y
	var plonge := actif and Input.is_action_pressed("discretion")
	var cible := eau + TETE_HORS_DE_L_EAU - _tete.position.y  # pieds pour avoir les yeux juste hors de l'eau
	velocity.y = maxf(velocity.y, -2.0)                     # l'eau freine aussitôt une chute (plongeon)
	if plonge:
		velocity.y = move_toward(velocity.y, -1.2, 4.0 * delta)   # on descend en plongée
	else:
		var monte := 4.0 if actif and Input.is_action_pressed("sauter") else 3.0   # assez vite pour suivre une vague de tempête
		velocity.y = clampf((cible - position.y) * 2.0, -2.0, monte)   # on remonte et on suit la vague
	move_and_slide()                                        # le fond et les rochers arrêtent le nageur
