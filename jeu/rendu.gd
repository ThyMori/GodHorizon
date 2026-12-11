# Rendu (1.87.0) : applique au moteur les réglages d'affichage de noyau/affichage.gd (ombres, anticrénelage,
# résolution, SSAO, halo, synchronisation, limite d'images, plein écran) et gère la touche F11.
# Créé par monde._ready ; les réglages sont lus au départ et à chaque changement fait dans le menu Affichage.
extends Node

const AFFICHAGE := preload("res://noyau/affichage.gd")   # réglages et préréglages

var _soleil: DirectionalLight3D                          # soleil (ombres)
var _env: Environment                                    # environnement (SSAO, halo)
var _monde: Node                                         # chef d'orchestre (pour replanter forêt, herbe, bâtiments)
var _dernieres := {}                                     # distances déjà appliquées (pour ne replanter que si elles changent)


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS              # F11 marche aussi dans le menu (jeu en pause)
	_monde = get_parent()
	_soleil = _monde.get_node_or_null("Soleil") as DirectionalLight3D
	var amb := _monde.get_node_or_null("Ambiance") as WorldEnvironment
	if amb != null:
		_env = amb.environment
	AFFICHAGE.lire()
	appliquer(false)


## Applique tous les réglages ; replante forêt, herbe et bâtiments si leur distance a changé (replantes = vrai).
func appliquer(replanter: bool = true) -> void:
	var vp := get_viewport()
	# Ombres du soleil : taille de la carte d'ombres, distance, douceur des bords.
	var taille := int(AFFICHAGE.valeur("ombres"))
	if _soleil != null:
		_soleil.shadow_enabled = taille > 0
		_soleil.directional_shadow_max_distance = AFFICHAGE.valeur("ombres_distance")
	if taille > 0:
		RenderingServer.directional_shadow_atlas_set_size(taille, true)
	RenderingServer.directional_soft_shadow_filter_set_quality(int(AFFICHAGE.valeur("ombres_douces")) as RenderingServer.ShadowQuality)
	# Anticrénelage et résolution du rendu 3D.
	vp.msaa_3d = int(AFFICHAGE.valeur("msaa")) as Viewport.MSAA
	vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA if int(AFFICHAGE.valeur("fxaa")) == 1 else Viewport.SCREEN_SPACE_AA_DISABLED
	vp.scaling_3d_scale = AFFICHAGE.valeur("resolution")
	# Environnement : ombres de contact et halo.
	if _env != null:
		_env.ssao_enabled = int(AFFICHAGE.valeur("ssao")) == 1
		_env.glow_enabled = int(AFFICHAGE.valeur("lueur")) == 1
	# Synchronisation, limite d'images, plein écran.
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if int(AFFICHAGE.valeur("vsync")) == 1 else DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = int(AFFICHAGE.valeur("limite"))
	var plein := int(AFFICHAGE.valeur("plein_ecran")) == 1
	var mode := DisplayServer.window_get_mode()
	if plein and mode != DisplayServer.WINDOW_MODE_FULLSCREEN:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
	elif not plein and mode == DisplayServer.WINDOW_MODE_FULLSCREEN:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_MAXIMIZED)
	# Distances : forêt, herbe, bâtiments replantés seulement si leur facteur a bougé.
	var groupes := {"arbres": "Foret", "herbe": "Herbe", "batiments": "Batiments"}
	for g: String in groupes:
		var f: float = AFFICHAGE.valeur(g)
		if replanter and _dernieres.has(g) and not is_equal_approx(float(_dernieres[g]), f):
			var n := _monde.get_node_or_null(str(groupes[g]))
			if n != null and n.has_method("refaire_tout"):
				n.call("refaire_tout")
		_dernieres[g] = f


## Fixe un réglage, l'applique et le garde.
func regler(nom: String, indice: int) -> void:
	if AFFICHAGE.fixer(nom, indice):
		appliquer()
		AFFICHAGE.ecrire()


## Applique un préréglage, l'applique et le garde.
func prereglage(nom: String) -> void:
	if AFFICHAGE.appliquer_prereglage(nom):
		appliquer()
		AFFICHAGE.ecrire()


## Bascule le plein écran (F11, bouton du menu).
func basculer_plein_ecran() -> void:
	regler("plein_ecran", 1 - int(AFFICHAGE.choix.get("plein_ecran", 0)))


func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_F11:
		basculer_plein_ecran()
		get_viewport().set_input_as_handled()
