# Chef d'orchestre de la scène : départ à Lannion, terrain, océan et herbe qui suivent le joueur,
# téléportation (depuis la carte), plein écran (F11), et reprise au dernier endroit visité
# (position gardée toutes les 10 secondes et à la fermeture dans user://sauvegarde.cfg).
extends Node3D

const TERRAIN_REEL := preload("res://scripts/terrain_reel.gd")   # origine du monde (latitude, longitude)
const TEXTURES := preload("res://scripts/textures.gd")           # photos de détail (sol, maisons, écorces)
const VOILIER := preload("res://scripts/voilier.gd")             # place de l'ancre du voilier

## Essai du voilier (choix de Thierry) : à chaque lancement, on part à bord, mouillé devant Ploumanac'h.
const DEPART_A_BORD := true
const NOM_VOILIER := "Ploumanac'h (voilier)"

@onready var _ocean: MeshInstance3D = $Ocean          # surface de la mer, autour du joueur
@onready var _ocean_lointain: MeshInstance3D = $OceanLointain  # mer plate jusqu'à l'horizon (20 km)
@onready var _terrain = $Terrain                       # monde réel par morceaux (script terrain.gd)
@onready var _joueur: CharacterBody3D = $Joueur       # personnage
@onready var _arbres = $Arbres                         # arbres (script arbres.gd)
@onready var _occupation = $Occupation                 # sol réel d'OpenStreetMap (script occupation.gd)
@onready var _herbe = $Herbe                           # herbe autour du joueur (script herbe.gd)

# Écart entre deux points de la grille de l'océan (taille 1000 m / 250 cases).
const PAS_OCEAN := 4.0

## Vrai tant que le sol autour du point de départ n'est pas encore construit.
var en_chargement := true
## Nom du lieu où l'on est arrivé (affiché pendant le chargement).
var nom_lieu := "Lannion"

const SAUVEGARDE := "user://sauvegarde.cfg"            # dernière position du joueur
var _regard_garde := 0.0                               # direction du regard retrouvée au lancement
var _attente_sauvegarde := 10.0                        # secondes avant la prochaine sauvegarde
var _a_bord := false                                   # vrai : poser le joueur sur le voilier à l'arrivée


# Avant tout le reste (les enfants démarrent après) : on reprend le dernier endroit visité,
# pour que le terrain, la météo et le soleil partent directement de là.
func _enter_tree() -> void:
	if DEPART_A_BORD:                                    # essai du voilier : départ à bord, devant Ploumanac'h
		TERRAIN_REEL.origine = VOILIER.ANCRE
		nom_lieu = NOM_VOILIER
		_a_bord = true
		return
	var f := ConfigFile.new()
	if f.load(SAUVEGARDE) != OK:
		return                                           # premier lancement : départ à Lannion
	var lat: float = f.get_value("joueur", "latitude", TERRAIN_REEL.origine.x)
	var lon: float = f.get_value("joueur", "longitude", TERRAIN_REEL.origine.y)
	TERRAIN_REEL.origine = Vector2(lat, lon)             # le dernier endroit devient le point zéro
	nom_lieu = f.get_value("joueur", "lieu", "dernière position")
	_regard_garde = f.get_value("joueur", "regard", 0.0)


# Garde la position réelle du joueur (latitude, longitude), sa direction et le nom du lieu.
func _sauvegarder() -> void:
	if en_chargement:
		return                                           # pas encore posé : rien de nouveau à garder
	var p := _joueur.global_position
	var ll: Vector2 = TERRAIN_REEL.lat_lon(p.x, p.z)     # mètres → latitude, longitude
	var f := ConfigFile.new()
	f.set_value("joueur", "latitude", ll.x)
	f.set_value("joueur", "longitude", ll.y)
	f.set_value("joueur", "regard", _joueur.rotation.y)
	f.set_value("joueur", "lieu", nom_lieu)
	f.save(SAUVEGARDE)


# Fermeture de la fenêtre : dernière sauvegarde.
func _notification(quoi: int) -> void:
	if quoi == NOTIFICATION_WM_CLOSE_REQUEST:
		_sauvegarder()


func _ready() -> void:
	_arbres.preparer()                                   # formes d'arbres
	_herbe.preparer()                                    # grille d'herbe
	# Ombres de contact (SSAO) en qualité basse, calculées sur une image deux fois plus petite :
	# mesure de Thierry en ville, le SSAO coûtait 5 i/s en qualité moyenne.
	RenderingServer.environment_set_ssao_quality(RenderingServer.ENV_SSAO_QUALITY_LOW, true, 0.5, 2, 50.0, 300.0)
	_joueur.global_position = Vector3(0.0, 400.0, 0.0)   # en attendant le sol : au-dessus de Lannion
	_joueur.set_physics_process(false)                   # immobile tant que le sol n'existe pas
	WorkerThreadPool.add_task(_preparer_textures)        # photos lues à part : le jeu démarre sans attendre


# Lit les photos de détail (fil à part), puis les confie au fil principal.
func _preparer_textures() -> void:
	call_deferred("_poser_textures", TEXTURES.preparer())


# Donne les photos au sol, aux bâtiments et aux arbres.
func _poser_textures(images: Dictionary) -> void:
	var sol := TEXTURES.tableau(images["sol"])
	var normales := TEXTURES.tableau(images["sol_normales"])
	if sol != null and normales != null:
		for m in [_terrain.materiau, _terrain.materiau_lointain]:
			m.set_shader_parameter("textures_sol", sol)
			m.set_shader_parameter("normales_sol", normales)
			m.set_shader_parameter("textures_pretes", true)
	_terrain.regler_textures_bati(TEXTURES.tableau(images["bati"]))
	$Voilier.regler_textures(TEXTURES.tableau(images["bateau"]), TEXTURES.tableau(images["bateau_normales"]))   # coque, pont, bois
	_arbres.regler_ecorces(TEXTURES.simple(images["ecorce_feuillu"]), TEXTURES.simple(images["ecorce_feuillu_normale"]),
		TEXTURES.simple(images["ecorce_sapin"]), TEXTURES.simple(images["ecorce_sapin_normale"]))


## Pose le joueur à l'origine (x = 0, z = 0), ou sur la terre la plus proche si c'est la mer.
## Regard vers le nord.
func placer_joueur() -> void:
	$Evtol.poser_pres_du_joueur()                        # l'eVTOL attend à quelques mètres
	if _a_bord and $Voilier.actif:                       # départ sur le voilier, dans le cockpit, face à l'avant
		_a_bord = false
		_joueur.global_position = $Voilier.place_a_bord()
		_joueur.velocity = Vector3.ZERO
		_joueur.rotation.y = $Voilier.cap()
		_regard_garde = 0.0
		return
	_a_bord = false
	var p := _point_a_terre()                            # point de départ (x, z)
	_joueur.global_position = Vector3(p.x, _terrain.hauteur(p.x, p.y) + 1.0, p.y)
	_joueur.velocity = Vector3.ZERO                      # aucune vitesse résiduelle
	_joueur.rotation.y = _regard_garde                   # regarde vers le nord (-z), ou comme à la dernière partie
	_regard_garde = 0.0                                  # après une téléportation : vers le nord


# Cherche, en cercles de plus en plus grands autour de l'origine, un point au-dessus de la mer.
# On reste à moins de 250 m : seul le sol proche est solide.
func _point_a_terre() -> Vector2:
	if _terrain.hauteur(0.0, 0.0) > 0.5:                 # l'origine est déjà à terre
		return Vector2.ZERO
	for r in range(8, 250, 8):                           # rayons de 8 m en 8 m
		for i in 24:                                     # 24 directions par cercle
			var a := TAU * i / 24.0
			var p := Vector2(cos(a), sin(a)) * r
			if _terrain.hauteur(p.x, p.y) > 0.5:
				return p
	return Vector2.ZERO                                  # que de la mer : on reste à l'origine


## Emmène le monde à une autre latitude / longitude (carte, touche M).
## Le nouveau lieu devient l'origine x = 0, z = 0 : tout est reconstruit autour de lui.
func teleporter(lat: float, lon: float, nom: String) -> void:
	nom_lieu = nom
	$Evtol.abandonner()                                  # téléporté en vol : on quitte l'eVTOL
	TERRAIN_REEL.origine = Vector2(lat, lon)             # nouveau point zéro du monde
	_terrain.vider()                                     # l'ancien sol disparaît
	_occupation.vider()                                  # l'ancienne carte des forêts et champs aussi
	$Ambiance_meteo.rafraichir_saison()                 # climat du nouveau lieu : herbe, neige, feuillages
	_herbe.oublier_carte()                               # herbe cachée jusqu'au nouveau sol
	for mer: ShaderMaterial in _occupation.matieres_vagues():
		mer.set_shader_parameter("carte_prete", false)   # profondeurs de l'ancien lieu oubliées
	en_chargement = true                                 # on attend le sol avant de poser le joueur
	_joueur.set_physics_process(false)                   # immobile en attendant
	_joueur.velocity = Vector3.ZERO
	_joueur.global_position = Vector3(0.0, 400.0, 0.0)
	$Meteo.changer_lieu()                                # météo du nouveau lieu


## Fige le joueur pendant que la carte est ouverte (et le libère à sa fermeture).
func mettre_en_pause(pause: bool) -> void:
	_joueur.set_physics_process(not pause and not en_chargement and not $Evtol.pilote)   # assis : l'eVTOL le porte
	$Evtol.set_physics_process(not pause)                # l'eVTOL se fige aussi


func _process(delta: float) -> void:
	var p := _joueur.global_position
	if en_chargement:
		p = Vector3.ZERO                                 # on construit d'abord autour du départ
	_terrain.suivre(p)                                   # charge le terrain autour du joueur
	_occupation.suivre(p, delta)                         # forêts, champs, routes et eau autour du joueur
	if en_chargement and _terrain.pret:                  # le sol est là : on pose le joueur
		en_chargement = false
		placer_joueur()
		_joueur.set_physics_process(not get_node("Interface").carte_ouverte())
		$Evtol.set_physics_process(not get_node("Interface").carte_ouverte())
	# L'océan suit le joueur, par sauts d'une case pour que les vagues ne « glissent » pas.
	# Elle est posée à la hauteur de la marée réelle (meteo.gd ; 0 = niveau moyen si la marée est inconnue).
	_ocean.global_position = Vector3(snappedf(p.x, PAS_OCEAN), $Meteo.niveau_mer, snappedf(p.z, PAS_OCEAN))
	_ocean_lointain.global_position = _ocean.global_position  # la mer lointaine suit aussi
	_herbe.suivre(p)                                     # l'herbe suit le joueur
	_attente_sauvegarde -= delta
	if _attente_sauvegarde <= 0.0:                       # toutes les 10 secondes : position gardée
		_attente_sauvegarde = 10.0
		_sauvegarder()
	if not en_chargement and p.y < _terrain.hauteur(p.x, p.z) - 30.0:   # passé sous le sol
		_joueur.global_position.y = _terrain.hauteur(p.x, p.z) + 1.0    # remis dessus


## Retour à bord du voilier (touche B) : directement s'il est près, sinon par téléportation.
func retour_a_bord() -> void:
	if en_chargement:
		return
	$Evtol.abandonner()                                  # on quitte l'eVTOL si on y était
	if $Voilier.actif:
		_a_bord = true
		placer_joueur()
		_joueur.set_physics_process(not get_node("Interface").carte_ouverte())   # libre de marcher (même sorti de l'eVTOL)
	else:
		teleporter(VOILIER.ANCRE.x, VOILIER.ANCRE.y, NOM_VOILIER)
		_a_bord = true                                   # posé à bord quand le sol sera prêt


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_B:
		retour_a_bord()
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_F11:
		var fenetre := DisplayServer.window_get_mode()       # mode actuel de la fenêtre
		if fenetre == DisplayServer.WINDOW_MODE_FULLSCREEN:  # déjà en plein écran
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_MAXIMIZED)
		else:
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
