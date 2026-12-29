# Chef d'orchestre de la scène : relie les parties entre elles, pose le joueur quand le sol
# est prêt, gère la téléportation et déclare les commandes de console du monde et du temps.
extends Node3D

const STYLES_BATIMENTS := preload("res://noyau/styles_batiments.gd")   # (1.52.0) styles des bâtiments par région (commande style)
const GEO := preload("res://noyau/geo.gd")             # latitude / longitude ↔ mètres
const PROFIL := preload("res://noyau/profil.gd")       # tailles des zones selon le déplacement
const RIVIERES := preload("res://noyau/rivieres.gd")     # courant de marée des estuaires
const CHARTE := preload("res://interface/charte.gd")     # couleurs du sol réel (déclarées une seule fois, dans la charte)
const RENDU := preload("res://jeu/rendu.gd")             # (1.87.0) réglages d'affichage et F11
const CHRONO := preload("res://monde/chrono.gd")         # mesure des saccades
const FRUITS := preload("res://noyau/fruits.gd")         # calendrier des fleurs et des fruits (commande fruits)
const CORPS := preload("res://joueur/corps.gd")          # emplacements des habits du personnage (commande habits)

@onready var _joueur: CharacterBody3D = $Joueur
@onready var _sol: Node3D = $Sol
@onready var _mer: Node3D = $Mer                       # mer visible (vagues, marée)
@onready var _etat_mer: Node = $EtatMer                # état réel de la mer
@onready var _cotes: Node = $Cotes                      # carte terre / mer (trait de côte)
@onready var _lacs: Node = $Lacs                        # lacs réels (OpenStreetMap)
@onready var _sol_reel: Node = $SolReel                  # sol réel : forêts, champs, routes… (tuiles OSM)
@onready var _foret: Node3D = $Foret                     # arbres des forêts (formes simples)
@onready var _herbe: Node3D = $Herbe                     # herbe des prairies et champs (formes simples)
@onready var _batiments: Node3D = $Batiments             # bâtiments en boîtes (1.32.0)
@onready var _interieurs: Node3D = $Interieurs           # intérieurs des bâtiments proches (1.33.0)
@onready var _rivieres: Node = $Rivieres                # rivières réelles (OpenStreetMap)
@onready var _cache: Node = $Cache                      # zones gardées sur le disque (taille, purge)
@onready var _temps: Node = $Temps
@onready var _tuiles: Node = $Tuiles
@onready var _meteo: Node = $Meteo
@onready var _console: Control = $Interface/Console
@onready var _menu: Control = $Interface/Menu
@onready var _carte: Control = $Interface/Carte
@onready var _fenetre_sac: Control = $Interface/FenetreSac   # (1.41.0) fenêtre du sac (touche I)
@onready var _fenetre_contenant: Control = $Interface/FenetreContenant   # (1.74.0) contenu d'un meuble (E)
@onready var _table_a_cartes: Control = $Interface/TableACartes   # (1.98.0) table à cartes du voilier
@onready var _fenetre_repere: Control = $Interface/FenetreRepere   # (1.44.0) poser un repère personnel (touche B)
@onready var _fenetre_personnage: Control = $Interface/FenetrePersonnage   # (1.88.0) feuille de personnage (touche K)
@onready var _fenetre_visage: Control = $Interface/FenetreVisage   # (1.79.0) écran du miroir (changer de visage)
var _legende: Control = preload("res://interface/legende_sol.gd").new()   # couleurs du sol (commande legende)
var _chrono := CHRONO.new()                              # temps de chaque système par image (commande saccades)
var _saisons: Node = preload("res://monde/saisons.gd").new()   # (1.46.0) saisons de la végétation (commande saison)
@onready var _horizon: MeshInstance3D = $Horizon
@onready var _camera: Camera3D = $Joueur/Tete/Camera3D
@onready var _ambiance: Environment = ($Ambiance as WorldEnvironment).environment

const VUE_DEPART := 30.0                                 # distance de vue au lancement (km)
const ECHOUEE := 2                                       # état d'une tuile introuvable (tuiles.gd)
const CHUTE_MAX := 20.0                                   # plus bas que ça sous le sol : tombé à travers, remis dessus (m)

## Message affiché quelques secondes au milieu de l'écran (mur invisible…) ; "" sinon.
var avertissement := ""
var _avertissement_fin := 0.0                            # instant (s) où le message s'efface
var _dernier_bon := Vector3.INF                          # dernière position où le relief réel était là
var _textures_actives := true                            # (1.62.0) textures de détail des bâtiments (commande textures)
var _textures_distance := -1.0                           # (1.62.0) distance voulue (m) ; -1 : celle du profil
var _textures_reglees := Vector2(-1.0, -1.0)             # (1.62.0) (force, distance) déjà envoyées aux matières
var _version_sol_reel := -1                              # fenêtre du sol réel déjà envoyée aux shaders
var _version_nette := -1                                 # carte nette (1 m) déjà envoyée aux shaders


func _ready() -> void:
	_sol.cible = _joueur                                 # le sol se construit autour du joueur
	_joueur.mer = _mer                                   # le joueur nage dans la mer
	_lacs.case_prete.connect(func(_k: Vector2i) -> void:
		_sol.refaire_tout()                              # des lacs arrivent : morceaux refaits avec leur eau
		_foret.refaire_tout()                            # et arbres replantés
		_herbe.refaire_tout()                            # et herbe
		_batiments.refaire_tout()                        # et bâtiments reposés sur le relief
		$Ponts.refaire_tout())                           # et ponts (le relief passe sous eux ?)
	_joueur.lacs = _lacs                                 # le joueur nage aussi dans les lacs
	_rivieres.case_prete.connect(func(_k: Vector2i) -> void:
		_sol.refaire_tout()                              # des rivières arrivent : lit creusé et eau
		_foret.refaire_tout()                            # et arbres replantés
		_herbe.refaire_tout()                            # et herbe
		_batiments.refaire_tout()                        # et bâtiments reposés sur le relief
		$Ponts.refaire_tout())                           # et ponts (le relief passe sous eux ?)
	_joueur.rivieres = _rivieres                         # et dans les rivières
	_cotes.case_prete.connect(func(_k: Vector2i) -> void:
		_sol.refaire_tout()                              # une carte terre / mer arrive : le sol en tient compte
		_foret.refaire_tout()                            # (et les arbres replantés à la bonne hauteur)
		_herbe.refaire_tout()                            # (et l'herbe)
		_batiments.refaire_tout()                        # (et les bâtiments)
		$Ponts.refaire_tout()                            # (et les ponts)
		$Horizon.refaire())
	_horizon.sol = _sol                                  # l'horizon lit l'altitude et la zone du sol proche
	_foret.sol = _sol                                    # les arbres : altitude du relief,
	_foret.sol_reel = _sol_reel                          # où est la forêt,
	_foret.cible = _joueur                               # et autour de qui planter
	_foret.temps = _temps                                # et leur âge (d'après l'heure du jeu)
	_herbe.temps = _temps                                # (fleurs et mûres des ronces selon la saison)
	_herbe.sol = _sol                                    # l'herbe : pareil
	_herbe.sol_reel = _sol_reel
	_herbe.cible = _joueur
	_batiments.sol = _sol                                # bâtiments : relief sous les murs,
	_batiments.tuiles_osm = $TuilesOsm                   # tuiles OSM (contours, hauteurs),
	_batiments.cible = _joueur                           # autour du joueur
	$Ponts.sol = _sol                                    # ponts : relief sous les tabliers,
	$Ponts.tuiles_osm = $TuilesOsm                       # tuiles OSM (ponts « bridge »),
	$Ponts.cible = _joueur                               # autour du joueur
	_interieurs.batiments = _batiments                   # intérieurs : bâtiments à porte proches
	_interieurs.cible = _joueur                          # du joueur
	_sol_reel.carte_changee.connect(_regler_sol_reel)    # nouvelle carte : coin et image réglés dans la même image (sinon saute)
	_sol_reel.carte_changee.connect(func() -> void: _chrono.signaler("carte du sol envoyée"))   # noté pour « saccades »
	_sol_reel.palette = PackedColorArray(CHARTE.PALETTE_SOL)   # couleurs du sol réel (déclarées dans la charte)
	for m: ShaderMaterial in [_sol.materiau(), _horizon.material_override as ShaderMaterial]:
		var palette := PackedColorArray(CHARTE.PALETTE_SOL)   # les mêmes pour les bords lissés de près…
		palette.resize(32)                               # …complétées jusqu'à la taille du tableau des shaders
		m.set_shader_parameter("sol_palette", palette)
	_horizon.cible = _joueur
	regler_vue(VUE_DEPART)                               # distance de vue, brume, mer, caméra
	$Interface/Ecran.monde = self                        # l'écran lit l'état du monde
	_console.ouverte_change.connect(_fenetre_change)     # console ouverte : le joueur ne bouge plus
	_menu.ouvert_change.connect(_fenetre_change)
	_carte.ouvert_change.connect(_fenetre_change)
	_fenetre_sac.ouvert_change.connect(_fenetre_change)  # (1.41.0) sac ouvert : le joueur ne bouge plus
	_fenetre_contenant.ouvert_change.connect(_fenetre_change)   # (1.74.0) meuble ouvert : pareil
	_table_a_cartes.ouvert_change.connect(_fenetre_change)   # (1.98.0) assis à la table à cartes : pareil
	_fenetre_repere.ouvert_change.connect(_fenetre_change)   # (1.44.0) fenêtre des repères : pareil
	_fenetre_visage.ouvert_change.connect(_fenetre_change)   # (1.79.0) écran du miroir : pareil
	_fenetre_personnage.ouvert_change.connect(_fenetre_change)   # (1.88.0) feuille de personnage : pareil
	_legende.name = "LegendeSol"
	$Interface/Ecran.add_child(_legende)                 # panneau des couleurs du sol, fermé au départ
	_chrono.name = "Chrono"
	add_child(_chrono)                                   # mesure des saccades (commande saccades)
	_chrono.installer(self, _joueur)
	_saisons.name = "Saisons"
	_saisons.temps = _temps                              # (1.46.0) jour de l'année au lieu du personnage
	_saisons.foret = _foret                              # feuillus
	_saisons.meteo = _meteo                              # (1.50.0) neige tombée (météo réelle)
	_saisons.herbe = _herbe                              # herbe, fougères
	_saisons.materiaux = [_sol.materiau(), _horizon.material_override as ShaderMaterial]   # sol de loin
	add_child(_saisons)
	var rendu := RENDU.new()                             # (1.87.0) menu Affichage, plein écran F11
	rendu.name = "Rendu"
	add_child(rendu)
	_declarer_commandes()
	_poser_joueur()                                      # attend le sol, puis pose le joueur


# Console ou menu ouvert : le joueur ignore le clavier.
func _fenetre_change(_ouvert: bool) -> void:
	_joueur.commandes_actives = not (_console.ouverte() or _menu.visible or _carte.visible or _fenetre_sac.visible or _fenetre_contenant.visible or _fenetre_repere.visible or _fenetre_visage.visible or _fenetre_personnage.visible or _table_a_cartes.visible)


# (1.62.0) Distance (m) des textures de détail : celle de la commande, sinon celle du profil.
func _distance_textures() -> float:
	return _textures_distance if _textures_distance > 0.0 else PROFIL.valeur("textures")


func _process(_delta: float) -> void:
	var voulu := Vector2(1.0 if _textures_actives else 0.0, _distance_textures())
	if voulu != _textures_reglees:                           # (1.62.0) textures : envoyées aux matières seulement si ça change
		_textures_reglees = voulu
		_batiments.regler_textures(voulu.x, voulu.y)
		_sol.regler_textures(voulu.x, PROFIL.valeur("textures_sol"))        # (1.63.0) sol et arbres : leur propre distance (profil)
		_foret.regler_textures(voulu.x, PROFIL.valeur("textures_arbres"))
		_herbe.regler_textures(voulu.x, PROFIL.valeur("textures_herbe"))    # (1.67.0) herbe, fougères, ronces, vigne
	_temps.lieu = GEO.lat_lon(_joueur.position.x, _joueur.position.z)   # l'heure locale est celle du lieu du personnage
	_meteo.lieu = _temps.lieu                            # la météo aussi
	_etat_mer.lieu = _temps.lieu                         # et l'état de la mer
	_cotes.lieu = _temps.lieu                            # et la carte terre / mer autour de lui
	_lacs.lieu = _temps.lieu                             # et les lacs
	_rivieres.lieu = _temps.lieu                         # et les rivières
	_rivieres.niveau_mer = _mer.niveau()                 # les rivières rejoignent la mer à la marée (nage)
	_rivieres.courant_maree = RIVIERES.courant_de_maree(_etat_mer.montee)   # la marée remonte ou descend les estuaires
	_sol.regler_courant_maree(_rivieres.courant_maree)
	_sol.regler_niveau_mer(_mer.niveau())                # (eau dessinée)
	_sol_reel.lieu = _temps.lieu                         # et le sol réel (forêts, champs, routes…)
	_herbe.regler_vent(_meteo.vent_vitesse)              # l'herbe ploie selon le vent réel
	_regler_sol_reel()
	_cache.lieu = _temps.lieu                            # et la zone visitée (gardée sur le disque)
	_mur_invisible()
	if avertissement != "" and Time.get_ticks_msec() / 1000.0 > _avertissement_fin:
		avertissement = ""                               # le message a fait son temps


# Fenêtre du sol réel → shaders du sol proche et de l'horizon (coin recalculé à chaque image : l'origine
# change à la téléportation ; cartes envoyées seulement quand elles changent).
func _regler_sol_reel() -> void:
	var ok: bool = _sol_reel.texture_couleurs != null
	for m: ShaderMaterial in [_sol.materiau(), _horizon.material_override as ShaderMaterial]:
		m.set_shader_parameter("sol_actif", ok)
		if not ok:
			continue
		m.set_shader_parameter("sol_origine_lat", GEO.origine.x)
		m.set_shader_parameter("sol_coin", _sol_reel.coin - GEO.origine)   # coin de la fenêtre, depuis l'origine (degrés)
		m.set_shader_parameter("sol_etendue", _sol_reel.etendue)
		if _version_sol_reel != _sol_reel.version:
			m.set_shader_parameter("sol_couleurs", _sol_reel.texture_couleurs)
			m.set_shader_parameter("sol_classes", _sol_reel.texture_classes)
	if ok:
		_version_sol_reel = _sol_reel.version
	var net: bool = _sol_reel.texture_nette != null      # carte nette (1 m) autour du joueur
	for m: ShaderMaterial in [_sol.materiau(), _horizon.material_override as ShaderMaterial]:
		m.set_shader_parameter("sol_net_actif", net)
		if not net:
			continue
		m.set_shader_parameter("sol_net_coin", _sol_reel.net_coin - GEO.origine)   # depuis l'origine (degrés)
		m.set_shader_parameter("sol_net_etendue", _sol_reel.net_etendue)
		if _version_nette != _sol_reel.version_nette:
			m.set_shader_parameter("sol_nette", _sol_reel.texture_nette)
	if net:
		_version_nette = _sol_reel.version_nette


# Mur invisible : là où le relief réel n'a jamais été téléchargé et ne peut pas l'être (hors ligne),
# le joueur est ramené à sa dernière position valable, avec un message.
func _mur_invisible() -> void:
	if _joueur.gele:
		_dernier_bon = Vector3.INF                       # il attend son sol : rien à surveiller
		return
	_rattraper_chute()
	var e: int = _tuiles.etat_point(13, _temps.lieu.x, _temps.lieu.y)
	if e == ECHOUEE:
		if _dernier_bon != Vector3.INF:
			_joueur.position = _dernier_bon              # demi-tour forcé
			_joueur.velocity = Vector3.ZERO
		avertir("Zone jamais visitée : connexion nécessaire pour aller plus loin.")
	elif e == 1:
		_dernier_bon = _joueur.position                  # relief réel là : position valable


# (1.52.1) Filet de sécurité : tombé à plus de CHUTE_MAX sous le sol (passé à travers, quelle qu'en soit
# la cause), le joueur est remis dessus. Jamais légitime : ni cave ni plancher si bas.
func _rattraper_chute() -> void:
	if _joueur.vol or not _sol.complet_en(_joueur.position.x, _joueur.position.z):
		return                                           # en vol libre on va où l'on veut ; sol pas encore réel (sa collision diffère)
	var h: float = _sol.hauteur(_joueur.position.x, _joueur.position.z)   # sol sous le joueur
	if _joueur.position.y < h - CHUTE_MAX:
		_joueur.position.y = maxf(h, 0.0) + 1.0          # au-dessus du sol (ou de la mer)
		_joueur.velocity = Vector3.ZERO
		avertir("Tombé sous le sol : remis dessus.")


## Affiche un message quelques secondes au milieu de l'écran.
func avertir(texte: String, secondes: float = 3.0) -> void:
	avertissement = texte
	_avertissement_fin = Time.get_ticks_msec() / 1000.0 + secondes


# Vrai si le jeu est sans réseau : commande « hors_ligne », ou la météo n'arrive pas à joindre Internet.
func _hors_ligne() -> bool:
	return _tuiles.hors_ligne or (str(_meteo.erreur).begins_with("pas de réseau") and str(_meteo.source) != "réelle")


# Fige le joueur au point x = 0, z = 0 jusqu'à ce que le sol y soit construit, puis le pose dessus.
func _poser_joueur() -> void:
	_joueur.gele = true
	_joueur.position = Vector3(0.0, 2000.0, 0.0)         # en l'air, en attendant
	while not _sol.pret_en(0.0, 0.0):
		await get_tree().process_frame                   # on réessaie à l'image suivante
	_joueur.position = Vector3(0.0, maxf(_sol.hauteur(0.0, 0.0), 0.0) + 1.0, 0.0)  # au-dessus du sol (ou de la mer)
	_joueur.gele = false


## Distance de vue en km : bord de l'horizon, brume, taille de la mer, portée de la caméra.
func regler_vue(km: float) -> void:
	var d := km * 1000.0                                 # en mètres
	_horizon.regler_distance(d)
	_ambiance.fog_depth_begin = d * 0.3                  # la brume commence à 30 % de la distance…
	_ambiance.fog_depth_end = d                          # …et cache tout au bord
	_camera.far = d * 1.05                               # au-delà, rien n'est dessiné
	_mer.regler_distance(d)                              # la mer couvre toute la vue


## Téléporte le joueur à une latitude / longitude : ce lieu devient l'origine du monde.
## Renvoie "" si c'est fait, sinon la raison du refus (hors ligne vers une zone jamais visitée).
func teleporter(lat: float, lon: float) -> String:
	if _hors_ligne() and not _tuiles.gardee(13, lat, lon):
		var refus := "Zone jamais visitée : connexion nécessaire pour y aller."
		avertir(refus)
		return refus
	GEO.origine = Vector2(lat, lon)
	_tuiles.vider_memoire()                              # les tuiles de l'ancien lieu quittent la mémoire (restent sur le disque)
	_sol.vider()                                         # tout le sol sera refait autour du nouveau lieu
	_foret.vider()                                       # et la forêt replantée
	_herbe.vider()                                       # et l'herbe
	_batiments.vider()                                   # et les bâtiments
	_interieurs.vider()                                  # et leurs intérieurs
	_horizon.vider()                                     # l'horizon aussi
	_tuiles.oublier_echecs()                             # on redemande les tuiles qui avaient échoué
	$TuilesOsm.oublier_echecs()                          # et les tuiles vectorielles
	_sol_reel.oublier_echecs()                           # et le sol réel
	_poser_joueur()
	return ""


# Commandes de console du monde, du joueur et du temps.
func _declarer_commandes() -> void:
	_console.ajouter("tp", "tp <lat> <lon> ou tp <lieu> : se téléporter (lieux : " + ", ".join(GEO.LIEUX.keys()) + ")", _cmd_tp)
	_console.ajouter("carte", "ouvre la carte du monde (clic sur un lieu pour s'y téléporter)", func(_m: PackedStringArray) -> String:
		_ouvrir_carte.call_deferred()                    # après la commande : la console se ferme, la carte s'ouvre
		return "Ouverture de la carte…")
	_console.ajouter("legende", "montre ou cache la légende des couleurs du sol (en haut à droite)", func(_m: PackedStringArray) -> String:
		return "Légende du sol affichée (retape « legende » pour la cacher)." if _legende.basculer() else "Légende du sol cachée.")
	_console.ajouter("saccades", "saccades : images lentes de la dernière minute et quel système les a ralenties ; saccades zero : repartir de zéro", func(m: PackedStringArray) -> String:
		if not m.is_empty() and m[0] == "zero":
			_chrono.vider()
			return "Mesures remises à zéro : déplace-toi, puis retape « saccades »."
		return _chrono.rapport() + "\n" + _sol.rapport_etapes())
	_console.ajouter("geoloc", "position réelle de l'ordinateur : redemande à Windows et affiche ce qu'il répond (retape-la 30 s plus tard)", func(_m: PackedStringArray) -> String:
		_carte._geo.demander(true)                       # nouvelle demande tout de suite (Windows et connexion)
		return _carte._geo.detail())
	_console.ajouter("base", "retour à la base (Canéjan)", func(_m: PackedStringArray) -> String:
		var refus: String = teleporter(GEO.BASE.x, GEO.BASE.y)
		return "Retour à la base." if refus == "" else refus)
	_console.ajouter("position", "affiche la position du joueur", func(_m: PackedStringArray) -> String:
		var p := _joueur.position
		return "%s, altitude %.1f m (x %.0f, z %.0f)" % [GEO.texte(GEO.lat_lon(p.x, p.z)), p.y, p.x, p.z])
	_console.ajouter("vol", "vol libre oui/non (Espace monte, Ctrl descend, Maj ×5)", func(_m: PackedStringArray) -> String:
		_joueur.vol = not _joueur.vol
		return "Vol libre " + ("activé." if _joueur.vol else "coupé."))
	_console.ajouter("camera", "camera : passe de la vue à la 1re personne à la 3e personne et inversement (comme la touche F)", func(_m: PackedStringArray) -> String:
		var corps := _joueur.get_node("Personnage")
		corps.basculer()
		return "Vue à la 3e personne." if corps.troisieme else "Vue à la 1re personne.")
	_console.ajouter("vue", "vue <km> : distance de vue (3 à 200 ; 30 au départ) ; vue : distance actuelle", _cmd_vue)
	_console.ajouter("courbure", "Terre ronde ou plate au loin (oui/non)", func(_m: PackedStringArray) -> String:
		var m_h: ShaderMaterial = _horizon.material_override
		var oui: bool = not m_h.get_shader_parameter("courbure")
		m_h.set_shader_parameter("courbure", oui)
		_mer.regler_courbure(oui)
		_sol.regler_courbure(oui)
		return "Courbure de la Terre : " + ("oui." if oui else "non (Terre plate)."))
	_console.ajouter("temps", "temps : heure du jeu ; temps +2 / -1,5 : avancer ou reculer (heures) ; temps 18:30 : régler l'heure du jour ; reel : revenir", _cmd_temps)
	_console.ajouter("vitesse", "vitesse <n> : le temps passe n fois plus vite (1 = réel, 60 = 1 min par seconde)", _cmd_vitesse)
	_console.ajouter("reel", "retour à l'heure réelle, vitesse normale", func(_m: PackedStringArray) -> String:
		_temps.revenir_au_reel()
		return "Heure réelle : " + _temps.heure_locale_texte())
	_console.ajouter("meteo", "meteo : temps qu'il fait ; meteo pluie / neige / orage / brouillard / clair : météo de test ; meteo reel : retour au vrai ; meteo maj : redemander", _cmd_meteo)
	_console.ajouter("profil", "profil : tailles des zones calculées ; profil a_pied / cheval / voiture / paquebot : essayer un autre profil de déplacement", _cmd_profil)
	_console.ajouter("cotes", "cotes : où en est la carte terre / mer (trait de côte d'OpenStreetMap) ; ici terre ou mer", func(_m: PackedStringArray) -> String:
		return _cotes.detail())
	_console.ajouter("reseau", "état de la connexion : relief, trait de côte, météo, mer (le voyant en bas à gauche le résume)", func(_m: PackedStringArray) -> String:
		return preload("res://interface/voyant.gd").detail(self))
	_console.ajouter("cache", "cache : zones gardées sur le disque (taille, nombre) ; cache purger : faire de la place ; cache max <Go> : taille maximale (2 au départ) ; cache age <jours> : oublier les zones pas visitées depuis (0 = jamais)", _cmd_cache)
	_console.ajouter("lacs", "lacs : où en sont les lacs (OpenStreetMap) ; niveau du lac ici", func(_m: PackedStringArray) -> String:
		var n: float = _lacs.niveau(_temps.lieu.x, _temps.lieu.y)
		return _lacs.detail() + ("\nIci : pas de lac." if is_nan(n) else "\nIci : lac, eau à %.1f m." % n))
	_console.ajouter("rivieres", "rivieres : où en sont les rivières (OpenStreetMap) ; eau de la rivière ici", func(_m: PackedStringArray) -> String:
		var e: Vector2 = _rivieres.eau(_temps.lieu.x, _temps.lieu.y)
		var ici := "\nIci : pas de rivière."
		if not is_nan(e.x):
			ici = "\nIci : rivière, eau à %.1f m, %s." % [e.x, "dans l'eau (%.1f m du bord)" % e.y if e.y > 0.0 else "berge (%.1f m de l'eau)" % -e.y]
			var v: Vector2 = _rivieres.courant_en(_joueur.position.x, _joueur.position.z)
			ici += "\nCourant : %.2f m/s vers %s (marée %+.2f m/s, part de mer %d %%)." % [v.length(), GEO.cap_texte(v), _rivieres.courant_maree, roundi(100.0 * float(_rivieres.part_mer_en(_joueur.position.x, _joueur.position.z)))]
		return _rivieres.detail() + ici)
	_console.ajouter("foret", "foret : où en est la forêt ; foret non / oui : la cacher / la montrer ; foret distance <m>|profil : jusqu'où planter ; foret vitesse <n> : vitesse du vieillissement (52 = un an par semaine)", func(m: PackedStringArray) -> String:
		if m.size() >= 1 and (m[0] == "non" or m[0] == "oui"):
			_foret.active = m[0] == "oui"
		elif m.size() >= 2 and m[0] == "distance":
			_foret.distance_voulue = -1.0 if m[1] == "profil" else maxf(0.0, m[1].to_float())
			_foret.vider()                               # replantée à la nouvelle distance
		elif m.size() >= 2 and m[0] == "vitesse":
			_foret.vitesse = clampf(m[1].to_float(), 1.0, 100000.0)   # la forêt entière prend l'âge de cette vitesse
			_foret.refaire_tout()                        # replantée peu à peu
		return _foret.detail())
	_console.ajouter("herbe", "herbe : où en est l'herbe des prairies et champs ; herbe non / oui : la cacher / la montrer ; herbe distance <m>|profil : jusqu'où", func(m: PackedStringArray) -> String:
		if m.size() >= 1 and (m[0] == "non" or m[0] == "oui"):
			_herbe.active = m[0] == "oui"
		elif m.size() >= 2 and m[0] == "distance":
			_herbe.distance_voulue = -1.0 if m[1] == "profil" else maxf(0.0, m[1].to_float())
			_herbe.vider()                               # replantée à la nouvelle distance
		return _herbe.detail())
	_console.ajouter("batiments", "batiments : où en sont les bâtiments (boîtes à la hauteur OSM) ; batiments non / oui : les cacher / les montrer ; batiments distance <m>|profil : jusqu'où", func(m: PackedStringArray) -> String:
		if m.size() >= 1 and (m[0] == "non" or m[0] == "oui"):
			_batiments.active = m[0] == "oui"
		elif m.size() >= 2 and m[0] == "distance":
			_batiments.distance_voulue = -1.0 if m[1] == "profil" else maxf(0.0, m[1].to_float())
		return _batiments.detail())
	_console.ajouter("interieurs", "interieurs : intérieurs construits autour de toi (bâtiments à porte, à moins de 40 m à pied) ; interieurs non / oui : les couper / les remettre", func(m: PackedStringArray) -> String:
		if m.size() >= 1 and (m[0] == "non" or m[0] == "oui"):
			_interieurs.active = m[0] == "oui"
		return _interieurs.detail())
	_console.ajouter("textures", "textures : textures de détail des murs, toits et planchers de près ; textures non / oui ; textures distance <m> (par défaut celle du profil) ; à comparer avec « saccades »", func(m: PackedStringArray) -> String:
		if m.size() >= 1 and (m[0] == "non" or m[0] == "oui"):
			_textures_actives = m[0] == "oui"
		elif m.size() >= 2 and m[0] == "distance":
			_textures_distance = -1.0 if m[1] == "profil" else maxf(10.0, m[1].to_float())
		return "Textures de détail : %s, jusqu'à %.0f m (profil : %.0f m)" % ["oui" if _textures_actives else "non", _distance_textures(), PROFIL.valeur("textures")])   # (1.62.0)
	_console.ajouter("ruines", "ruines : bâtiments en ruine autour de toi (brèches, bandes de toit manquantes) et part des ruines chargées", func(_m: PackedStringArray) -> String:
		return _batiments.detail_ruines(Vector2(_joueur.position.x, _joueur.position.z)))   # (1.59.0)
	_console.ajouter("fruits", "fruits : fleurs et fruits de chaque espèce aujourd'hui, ici (vrai calendrier, hémisphère du lieu)", func(_m: PackedStringArray) -> String:
		var j := FRUITS.jour_du_lieu(_temps.maintenant(), _temps.lieu.x)   # jour de l'année qui vaut ici
		var lignes := PackedStringArray()
		for espece: String in FRUITS.ESPECES:
			lignes.append(FRUITS.texte(espece, j))
		var f := FRUITS.feuillage("vigne", j)            # feuilles de la vigne (1.27.1)
		lignes.append("vigne : %s" % ("nue" if f.x < 0.05 else ("feuilles d'automne" if f.y > 0.5 else ("feuilles qui poussent" if f.x < 0.95 else "en feuilles"))))
		return "Jour %d de l'année%s : %s." % [int(j), " (hémisphère sud : six mois de décalage)" if _temps.lieu.x < 0.0 else "", ", ".join(lignes)])
	_console.ajouter("style", "style : style des bâtiments ici (région du monde et climat réels : couleurs, toits en pente ou plats) (1.52.0)", func(_m: PackedStringArray) -> String:
		var nom: String = _batiments.call("style_en", _joueur.global_position.x, _joueur.global_position.z)   # style du carreau du joueur
		return STYLES_BATIMENTS.texte(nom))
	_console.ajouter("cultures", "cultures : ce qui pousse dans les champs de la région (parts) et où en est chaque culture aujourd'hui (1.51.0)", func(m: PackedStringArray) -> String:
		return _saisons.commande_cultures(m))
	_console.ajouter("neige", "neige : neige au sol ici (climat et météo des dernières heures) ; neige <cm> : essai ; neige reel : la vraie (1.50.0)", func(m: PackedStringArray) -> String:
		return _saisons.commande_neige(m))
	_console.ajouter("climat", "climat : climat réel ici (carte de Köppen) et ce qu'il change : conifères, palmiers, densité des arbres, calendrier, sous-bois (1.49.0)", func(m: PackedStringArray) -> String:
		return _saisons.commande_climat(m))
	_console.ajouter("saison", "saison : où en est la végétation ici (feuillus, herbe) ; saison <mois> ou <jour 0-364> : aperçu d'un autre moment de l'année (végétation seulement) ; saison reel : retour", func(m: PackedStringArray) -> String:
		return _saisons.commande(m))
	_console.ajouter("sol", "sol : où en est le sol réel (forêts, champs, routes… d'OpenStreetMap) ; ce qu'il y a sous tes pieds ; sol net <m> : carte à 1 m sur <m> autour de toi (0 = aucune, profil = celle du profil)", func(m: PackedStringArray) -> String:
		if m.size() >= 2 and m[0] == "net":
			if m[1] == "profil":
				_sol_reel.net_voulu = -1.0               # retour à la taille du profil
			elif m[1].is_valid_float():
				_sol_reel.net_voulu = clampf(m[1].to_float(), 0.0, 4096.0)   # 0 = carte nette coupée
			else:
				return "sol net <m> : 0 à 4096, ou « profil »."
			var d: float = _sol_reel.demi_net()
			return "Carte nette (1 m) coupée : sol à 5 m seulement." if d <= 0.0 else "Carte nette (1 m) : %d m autour de toi (peinte dans quelques secondes)." % roundi(d)
		var c: int = _sol_reel.classe(_temps.lieu.x, _temps.lieu.y)
		return _sol_reel.detail() + ("\nIci : pas encore de carte." if c < 0 else "\nIci : %s." % str(_sol_reel.NOMS[c])))
	_console.ajouter("cote", "comme « cotes »", func(_m: PackedStringArray) -> String:
		return _cotes.detail())
	_console.ajouter("mer", "mer : état de la mer (houle, marée, eau) ; mer calme / forte / tempete : mer de test ; mer reel : retour au vrai ; mer maj : redemander", _cmd_mer)
	_console.ajouter("hors_ligne", "fait comme s'il n'y avait pas d'Internet (oui/non)", func(_m: PackedStringArray) -> String:
		_tuiles.hors_ligne = not _tuiles.hors_ligne
		_meteo.hors_ligne = _tuiles.hors_ligne           # la météo aussi n'utilise plus que ce qu'elle a gardé
		_etat_mer.hors_ligne = _tuiles.hors_ligne        # et l'état de la mer
		_cotes.hors_ligne = _tuiles.hors_ligne           # et le trait de côte
		_lacs.hors_ligne = _tuiles.hors_ligne            # et les lacs
		_rivieres.hors_ligne = _tuiles.hors_ligne        # et les rivières
		$TuilesOsm.hors_ligne = _tuiles.hors_ligne       # et les tuiles vectorielles OSM
		_sol_reel.hors_ligne = _tuiles.hors_ligne        # et le sol réel
		if not _tuiles.hors_ligne:
			_tuiles.oublier_echecs()                     # réseau revenu : on redemande ce qui manquait
			$TuilesOsm.oublier_echecs()
			_sol_reel.oublier_echecs()                   # le sol réel redemande ses cases sans données
		return "Hors ligne : " + ("oui (seules les tuiles et la météo déjà gardées servent ; essaie « tp » vers un lieu jamais visité)." if _tuiles.hors_ligne else "non.")
	)


# Ferme la console puis ouvre la carte.
func _ouvrir_carte() -> void:
	if _console.ouverte():
		_console.basculer()
	_carte.ouvrir()


# Lit un nombre tapé à la française ou à l'anglaise (« 44,76 » ou « 44.76 »).
static func _nombre(mot: String) -> float:
	return mot.replace(",", ".").to_float()


# « tp 44,76 -0,64 » ou « tp lannion ».
func _cmd_tp(mots: PackedStringArray) -> String:
	if mots.size() == 1 and GEO.LIEUX.has(mots[0].to_lower()):
		var lieu: Vector2 = GEO.LIEUX[mots[0].to_lower()]
		var refus: String = teleporter(lieu.x, lieu.y)
		return "Téléportation : %s (%s)" % [mots[0], GEO.texte(lieu)] if refus == "" else refus
	if mots.size() != 2 or not mots[0].replace(",", ".").is_valid_float() or not mots[1].replace(",", ".").is_valid_float():
		return "Utilisation : tp <latitude> <longitude> (ex. tp 44,76 -0,64) ou tp <lieu>."
	var lat := _nombre(mots[0])
	var lon := _nombre(mots[1])
	if absf(lat) > 85.0 or absf(lon) > 180.0:
		return "Latitude entre -85 et 85, longitude entre -180 et 180."
	var refus := teleporter(lat, lon)
	return "Téléportation : " + GEO.texte(Vector2(lat, lon)) if refus == "" else refus


# « cache », « cache purger », « cache max 5 », « cache age 365 ».
func _cmd_cache(mots: PackedStringArray) -> String:
	if mots.is_empty():
		return _cache.bilan()
	if mots[0] == "purger":
		_cache.purger()
		return "Purge lancée (zones les moins récemment visitées d'abord, jamais celle où tu es) ; « cache » pour le résultat."
	if mots.size() == 2 and mots[0] == "max" and mots[1].replace(",", ".").is_valid_float():
		_cache.regler_max(_nombre(mots[1]))
		return "Taille maximale du cache : %s Go (appliquée à la prochaine purge : « cache purger » ou au lancement)." % mots[1]
	if mots.size() == 2 and mots[0] == "age" and mots[1].is_valid_int():
		_cache.regler_age(mots[1].to_int())
		return "Zones oubliées après %s jours sans visite." % mots[1] if mots[1].to_int() > 0 else "Les zones ne sont jamais oubliées à cause de leur âge (seulement si le cache est plein)."
	return "Utilisation : cache, cache purger, cache max <Go>, cache age <jours>."


# « temps », « temps +2 », « temps -1,5 », « temps 18:30 ».
func _cmd_temps(mots: PackedStringArray) -> String:
	if mots.is_empty():
		return "%s %s, %s, %s, vitesse ×%s" % [_temps.date_locale_texte(), _temps.heure_locale_texte(), _temps.fuseau_texte(), _temps.heure_utc_texte(), (str(int(_temps.vitesse)) if _temps.vitesse == floorf(_temps.vitesse) else str(_temps.vitesse))]
	var m := mots[0]
	if m.contains(":") or m.contains("h"):               # heure à régler : « 18:30 » ou « 18h30 »
		var morceaux := m.replace("h", ":").split(":")
		var voulu := morceaux[0].to_int() * 3600 + (morceaux[1].to_int() * 60 if morceaux.size() > 1 else 0)
		var d := Time.get_datetime_dict_from_unix_time(int(_temps.maintenant()) + _temps.ecart_local())
		var actuel: int = d["hour"] * 3600 + d["minute"] * 60 + d["second"]
		_temps.avancer(voulu - actuel)                   # même jour du lieu du personnage (en avant ou en arrière)
		return "Il est %s le %s (temps de test, « reel » pour revenir)" % [_temps.heure_locale_texte(), _temps.date_locale_texte()]
	if not m.replace(",", ".").is_valid_float():
		return "Utilisation : temps, temps +2, temps -1,5 ou temps 18:30."
	_temps.avancer(_nombre(m) * 3600.0)
	return "Il est %s le %s (temps de test, « reel » pour revenir)" % [_temps.heure_locale_texte(), _temps.date_locale_texte()]


# « meteo », « meteo pluie »…, « meteo reel », « meteo maj ».
func _cmd_meteo(mots: PackedStringArray) -> String:
	if mots.is_empty():
		return _meteo.detail()
	var m := mots[0].to_lower()
	if m in ["pluie", "neige", "orage", "brouillard", "clair"]:
		_meteo.test = m
		return "Météo de test : %s (« meteo reel » pour revenir)." % m
	if m == "reel":
		_meteo.test = ""
		return "Retour à la météo réelle."
	if m == "maj":
		_meteo.demander()
		return "Météo redemandée à Open-Meteo…" if not _meteo.hors_ligne else "Hors ligne : rien à demander."
	return "Utilisation : meteo, meteo pluie|neige|orage|brouillard|clair, meteo reel, meteo maj."


# « mer », « mer calme|forte|tempete », « mer reel », « mer maj ».
func _cmd_mer(mots: PackedStringArray) -> String:
	if mots.is_empty():
		return _etat_mer.detail()
	var m := mots[0].to_lower()
	if m in ["calme", "forte", "tempete"]:
		_etat_mer.test = m
		return "Mer de test : %s (« mer reel » pour revenir)." % m
	if m == "reel":
		_etat_mer.test = ""
		return "Retour à la mer réelle."
	if m == "maj":
		_etat_mer.demander()
		return "État de la mer redemandé à Open-Meteo Marine…" if not _etat_mer.hors_ligne else "Hors ligne : rien à demander."
	return "Utilisation : mer, mer calme|forte|tempete, mer reel, mer maj."


# « profil voiture » : change les tailles des zones calculées (sol fin, préchargement, vagues).
func _cmd_profil(mots: PackedStringArray) -> String:
	if not mots.is_empty() and not PROFIL.choisir(mots[0].to_lower()):
		return "Profils : " + ", ".join(PROFIL.PROFILS.keys()) + "."
	var p: Dictionary = PROFIL.PROFILS[PROFIL.actuel]  # réglages du profil en cours
	return "Profil %s : sol fin sur %d morceau(x) de 256 m autour de toi, sol jusqu'à %d morceaux, préchargement %d s devant, mer à vagues %d m (vagues jusqu'à %d m), sol réel net (1 m) sur %d m autour de toi (0 = aucun, sol à 5 m)." % [
		PROFIL.actuel, int(p["rayon_fin"]), int(p["rayon"]), int(p["avance"]), int(p["mer"]), int(p["vagues_fin"]), int(p["sol_net"])]


# « vue 60 ».
func _cmd_vue(mots: PackedStringArray) -> String:
	if mots.is_empty():
		return "Distance de vue : %d km." % roundi(_horizon.distance / 1000.0)
	if mots.size() != 1 or not mots[0].replace(",", ".").is_valid_float():
		return "Utilisation : vue <km> (ex. vue 60)."
	var km := clampf(_nombre(mots[0]), 3.0, 200.0)
	regler_vue(km)
	return "Distance de vue : %d km (l'horizon se recalcule en quelques secondes)." % roundi(km)


# « vitesse 60 ».
func _cmd_vitesse(mots: PackedStringArray) -> String:
	if mots.size() != 1 or not mots[0].replace(",", ".").is_valid_float():
		return "Utilisation : vitesse <n> (1 = temps réel)."
	var v := clampf(_nombre(mots[0]), 0.0, 100000.0)
	_temps.regler_vitesse(v)
	return "Le temps passe ×%s." % mots[0]


