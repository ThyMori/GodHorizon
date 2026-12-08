# Sol réel en aplats de couleur (greybox) : forêts, champs, prairies, villes, zones d'activité, bâtiments,
# routes, chemins, voies ferrées, sable, roche, zones humides, d'après les couches landuse, landcover,
# building et transportation des tuiles vectorielles OpenStreetMap (OpenFreeMap, déjà téléchargées pour
# l'eau par tuiles_osm.gd : rien de plus à demander au réseau). Par cases de 0,05° (comme les côtes, les
# lacs et les rivières) autour du personnage : chaque case devient une carte de 1024 × 1024 « classes »
# (une par point, environ 5 m × 4 m en France), peinte dans un fil, gardée sur le disque (user://sol) pour
# le hors ligne. Chaque carte de classes devient une carte de couleurs (palette de la charte) ; celles des
# cases proches sont assemblées en une « fenêtre » avec mipmaps, lue par les shaders du sol (sol_reel.gdshaderinc).
# Les couleurs ne sont pas ici : elles sont dans la charte (interface/charte.gd), passées par le monde.
extends Node

const MVT := preload("res://noyau/mvt.gd")              # lecture des tuiles vectorielles (logique pure)
const TUILES_OSM := preload("res://noyau/tuiles_osm.gd")   # tuile ↔ latitude / longitude
const PEINTURE := preload("res://noyau/peinture_sol.gd")   # peinture avec distance exacte aux bords
const GEO := preload("res://noyau/geo.gd")              # mètres par degré
const PROFIL := preload("res://noyau/profil.gd")        # taille de la carte nette autour du joueur (sol_net)

signal case_prete(k: Vector2i)                          # une case vient d'arriver
signal carte_changee                                    # une carte vient de changer sur la carte graphique (coin compris)

const CASE := 0.05                                      # côté d'une case (degrés), comme les côtes
const PIXELS := 1024                                    # points par côté de la carte des classes d'une case
const DOSSIER := "user://sol/"                          # cartes gardées
const VERSION := "v4"                                   # change si le calcul change (tout est refait)
const REESSAI := 60.0                                   # tuiles indisponibles : nouvel essai 1 min plus tard
const COUCHES := ["landuse", "landcover", "building", "transportation"]   # couches lues dans les tuiles

enum { ATTENTE, PRETE, ABSENTE }                        # mêmes numéros que les côtes : 0 attendue, 1 prête, 2 inconnue

## Classes du sol (numéro écrit dans la carte ; même ordre que CHARTE.PALETTE_SOL).
enum { RIEN, CHAMP, PRAIRIE, FORET, HUMIDE, SABLE, ROCHE, GLACE, VILLE, ACTIVITE, EQUIPEMENT, BATI, ROUTE, CHEMIN, RAIL, VERGER, VIGNE, LANDE, ROSELIERE, MARECAGE }
const NOMS := ["rien de connu", "champ", "prairie", "forêt", "zone humide", "sable", "roche", "glace", "ville", "zone d'activité", "équipement (école, sport, cimetière…)", "bâtiment", "route", "chemin", "voie ferrée", "verger", "vigne", "lande (bruyère, broussailles)", "roselière, marais", "marécage boisé (saules, aulnes)"]

## landcover (classe OpenMapTiles) → classe du sol.
const COUVERTURES := {"farmland": CHAMP, "grass": PRAIRIE, "wood": FORET, "wetland": HUMIDE, "sand": SABLE, "rock": ROCHE, "ice": GLACE}
## landcover : sous-classes (subclass, 1.27.0) qui ont leur propre classe du sol, avant la classe générale.
## Zones humides (1.28.0) : marais et roselières à part, marécages boisés à part ; le reste (prairie humide,
## tourbière, pré salé, vasière…) reste HUMIDE (joncs et laîches).
const SOUS_CLASSES := {"orchard": VERGER, "vineyard": VIGNE, "heath": LANDE, "scrub": LANDE, "shrubbery": LANDE, "fell": LANDE,
	"marsh": ROSELIERE, "reedbed": ROSELIERE, "swamp": MARECAGE, "mangrove": MARECAGE}
## landuse (classe OpenMapTiles) → classe du sol. Les quartiers nommés (suburb, quarter, neighbourhood) sont ignorés : ils couvrent tout.
const USAGES := {"residential": VILLE, "commercial": ACTIVITE, "industrial": ACTIVITE, "retail": ACTIVITE, "garages": ACTIVITE,
	"railway": ACTIVITE, "military": ACTIVITE, "dam": ACTIVITE, "bus_station": ACTIVITE, "quarry": ROCHE,
	"cemetery": EQUIPEMENT, "school": EQUIPEMENT, "university": EQUIPEMENT, "kindergarten": EQUIPEMENT, "college": EQUIPEMENT,
	"library": EQUIPEMENT, "hospital": EQUIPEMENT, "stadium": EQUIPEMENT, "pitch": EQUIPEMENT, "playground": EQUIPEMENT,
	"track": EQUIPEMENT, "theme_park": EQUIPEMENT, "zoo": EQUIPEMENT}
## transportation (classe OpenMapTiles) → [largeur (m), classe du sol]. Les autres (ferry, téléphérique…) ne marquent pas le sol.
const VOIES := {"motorway": [12.0, ROUTE], "trunk": [10.0, ROUTE], "primary": [8.0, ROUTE], "secondary": [7.0, ROUTE],
	"tertiary": [6.0, ROUTE], "minor": [5.0, ROUTE], "busway": [6.0, ROUTE], "raceway": [8.0, ROUTE], "service": [3.5, ROUTE],
	"track": [3.0, CHEMIN], "path": [1.5, CHEMIN], "rail": [3.0, RAIL], "transit": [3.0, RAIL]}

var lieu := Vector2.ZERO                                # lieu du personnage (latitude, longitude), réglé par le monde
var hors_ligne := false                                 # suit la commande « hors_ligne »
var erreur := ""                                        # dernier échec, "" si tout va bien
var palette := PackedColorArray()                       # couleur de chaque classe (charte), réglée par le monde
## Fenêtre pour les shaders : couleurs des cases autour du personnage assemblées (ligne 0 au nord), avec mipmaps.
var texture_couleurs: ImageTexture
var texture_classes: ImageTexture                       # classe et proximité du vrai bord (RG8) : bords droits de près
var _couleurs_a_envoyer: Image                           # couleurs qui partiront à l'image suivante (envoi en deux fois), sinon nulle
var coin := Vector2.ZERO                                # coin sud-ouest de la fenêtre (latitude, longitude)
var etendue := 0.0                                      # côté de la fenêtre (degrés)
var version := 0                                        # augmente à chaque nouvelle fenêtre

var _classes := {}                                      # Vector2i → PackedByteArray 2 × PIXELS² (classe, proximité du bord)
var _couleurs := {}                                     # Vector2i → Image RGBA8 PIXELS² (couleur de chaque point)
var _etats := {}                                        # Vector2i → ATTENTE, PRETE ou ABSENTE
var _revoir := {}                                       # Vector2i → instant (s) du prochain essai (case ABSENTE)
var _taches := {}                                       # Vector2i → [numéro de tâche, boîte du résultat]
var _centre := Vector2i(1 << 30, 0)                     # case du personnage lors de la dernière fenêtre
var _fenetre_a_refaire := true
var _fenetre_tache := -1                                # tâche qui assemble la fenêtre (-1 : aucune)
var _fenetre_boite: Array = []                          # son résultat
var _fenetre_coin := Vector2.ZERO                       # coin et côté de la fenêtre en cours d'assemblage
var _fenetre_etendue := 0.0
# Carte nette (1.18.0) : classes à 1 m sur 2 × sol_net mètres autour du personnage, repeinte depuis les tuiles
# quand il s'éloigne de son centre ; seulement en mémoire (pas gardée sur le disque).
var texture_nette: ImageTexture                         # classes à 1 m et proximité du bord (RG8), nulle tant que pas peinte
var net_coin := Vector2.ZERO                            # coin sud-ouest (latitude, longitude)
var net_etendue := Vector2.ZERO                         # côtés (degrés de latitude, de longitude)
var version_nette := 0                                  # augmente à chaque nouvelle carte nette
var duree_nette := 0.0                                  # durée de la dernière peinture (s), pour « sol »
var _net_centre := Vector2(INF, INF)                    # lieu (latitude, longitude) au centre de la carte en cours
var _net_tache := -1                                    # tâche qui peint la carte nette (-1 : aucune)
var _net_boite: Array = []                              # son résultat
var _net_demande: Array = []                            # [centre, coin, étendue, côté] de la peinture en cours
var _net_debut := 0                                     # début de la peinture (ms)
var net_voulu := -1.0                # demi-côté choisi par « sol net <m> » (-1 : celui du profil)
var _net_a_refaire := false                             # vrai : repeindre même sans bouger (tuiles revenues)
@onready var _osm: Node = get_node_or_null("../TuilesOsm")   # tuiles vectorielles OSM


func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(DOSSIER)


## Numéro de la case qui contient un lieu (même découpage que les côtes).
static func cle(lat: float, lon: float) -> Vector2i:
	return Vector2i(floori(lat / CASE), floori(lon / CASE))


# Rectangle d'une case en (longitude, latitude) : ouest, sud, largeur, hauteur.
static func _rect(k: Vector2i) -> Rect2:
	return Rect2(k.y * CASE, k.x * CASE, CASE, CASE)


# Cases gardées autour du personnage, de chaque côté (plus loin du pôle, les cases sont plus étroites).
func _rayon() -> int:
	return 1 if absf(lieu.x) < 60.0 else 2


## Classe du sol en un lieu ; -1 si la carte de cette case n'est pas là.
func classe(lat: float, lon: float) -> int:
	var k := cle(lat, lon)
	if _etats.get(k, ABSENTE) != PRETE:
		return -1
	var x := clampi(int((lon - k.y * CASE) / CASE * PIXELS), 0, PIXELS - 1)
	var y := clampi(int(((k.x + 1) * CASE - lat) / CASE * PIXELS), 0, PIXELS - 1)   # ligne 0 au nord
	return (_classes[k] as PackedByteArray)[2 * (y * PIXELS + x)]   # 1er octet du point : la classe


## Cases autour du personnage pas encore prêtes (voyant).
func en_chargement() -> int:
	var c := cle(lieu.x, lieu.y)
	var r := _rayon()
	var n := 0
	for dy: int in range(-r, r + 1):
		for dx: int in range(-r, r + 1):
			if _etats.get(c + Vector2i(dy, dx), ATTENTE) == ATTENTE:
				n += 1
	return n


## Résumé pour les commandes « sol » et « reseau ».
func detail() -> String:
	var c := cle(lieu.x, lieu.y)
	var r := _rayon()
	var pretes := 0
	var absentes := 0
	for dy: int in range(-r, r + 1):
		for dx: int in range(-r, r + 1):
			var e: int = _etats.get(c + Vector2i(dy, dx), ATTENTE)
			pretes += 1 if e == PRETE else 0
			absentes += 1 if e == ABSENTE else 0
	var n := (2 * r + 1) * (2 * r + 1)
	var texte := "Sol réel (tuiles OSM) : %d case(s) prête(s) sur %d" % [pretes, n]
	if absentes > 0:
		texte += ", %d sans données (sol gris en attendant)" % absentes
	if not _taches.is_empty():
		texte += ", %d en peinture" % _taches.size()
	if texture_nette != null:
		texte += "\nCarte nette (1 m) : %d × %d m autour de toi, peinte en %.1f s" % [texture_nette.get_width(), texture_nette.get_width(), duree_nette]
	elif _net_tache >= 0:
		texte += "\nCarte nette (1 m) : en peinture"
	elif demi_net() <= 0.0:
		texte += "\nCarte nette (1 m) : coupée, sol à 5 m (« sol net 1024 » pour la remettre)"
	if erreur != "":
		texte += " ; dernier échec : " + erreur
	return texte


func _process(_delta: float) -> void:
	var avant := Vector2i(version, version_nette)       # versions des cartes au début de l'image
	var c := cle(lieu.x, lieu.y)
	var r := _rayon()
	for dy: int in range(-r, r + 1):
		for dx: int in range(-r, r + 1):
			_occuper(c + Vector2i(dy, dx))
	_suivre_taches()
	var envoi := _suivre_fenetre()                      # vrai : une grande image est partie à la carte graphique
	if c != _centre or _fenetre_a_refaire:
		_refaire_fenetre(c, r)
	if not envoi:
		_suivre_nette()                                 # pas deux grands envois dans la même image
	_verifier_nette()
	if Vector2i(version, version_nette) != avant:
		carte_changee.emit()                            # coin et image changés : les shaders suivent DANS CETTE image


## Demi-côté (m) de la carte nette : celui de la commande « sol net », sinon celui du profil (0 = aucune).
func demi_net() -> float:
	return net_voulu if net_voulu >= 0.0 else PROFIL.valeur("sol_net")


## Logique pure : rectangle (longitude, latitude) d'un carré de « cote » mètres centré sur un lieu.
static func rect_net(centre: Vector2, cote: float) -> Rect2:
	var my := GEO.METRES_PAR_DEGRE                      # mètres par degré de latitude
	var mx := my * maxf(0.01, cos(deg_to_rad(centre.x)))   # mètres par degré de longitude
	return Rect2(centre.y - cote * 0.5 / mx, centre.x - cote * 0.5 / my, cote / mx, cote / my)


# Carte nette : repeinte quand le personnage s'est éloigné d'un tiers du demi-côté de son centre (il reste
# alors au moins 2/3 de sol net devant lui), ou quand le profil change de taille ; attend ses tuiles.
func _verifier_nette() -> void:
	if _net_tache >= 0 or _osm == null:
		return                                          # une peinture est déjà en cours
	var demi := demi_net()                              # demi-côté voulu (m)
	if demi <= 0.0:
		if texture_nette != null:                       # carte nette coupée : libérée, le sol revient à la carte à 5 m
			texture_nette = null
			version_nette += 1
		return
	var cote := 2 * int(demi)                           # points par côté (1 m chacun)
	var ecart := Vector2((lieu.x - _net_centre.x) * GEO.METRES_PAR_DEGRE,
		(lieu.y - _net_centre.y) * GEO.METRES_PAR_DEGRE * cos(deg_to_rad(lieu.x)))   # écart au centre (m)
	var taille_ok := texture_nette != null and texture_nette.get_width() == cote
	if not _net_a_refaire and taille_ok and is_finite(ecart.x) and ecart.length() < demi / 3.0:
		return
	var r := rect_net(lieu, float(cote))
	var e: int = _osm.etat_rect(r)                      # 0 en route, 1 toutes là, 2 au moins une échouée
	if e == 0:
		return                                          # tuiles en route : on attend (le sol garde la carte d'avant)
	_net_a_refaire = false
	var fichiers: Array = []                            # [tuile, fichier] de chaque tuile qui touche le carré
	for t: Vector2i in TUILES_OSM.tuiles_de(r):
		fichiers.append([t, TUILES_OSM.DOSSIER + "%d_%d_%d.pbf" % [TUILES_OSM.ZOOM, t.x, t.y]])
	_net_boite = []
	_net_demande = [lieu, Vector2(r.position.y, r.position.x), Vector2(r.size.y, r.size.x), cote]
	_net_debut = Time.get_ticks_msec()
	_net_tache = WorkerThreadPool.add_task(_tache_nette.bind(fichiers, r, cote, _net_boite))


# (Fil) Peinture de la carte nette depuis les tuiles gardées (les tuiles échouées laissent « rien de connu »).
func _tache_nette(fichiers: Array, r: Rect2, cote: int, boite: Array) -> void:
	var tuiles: Array = []
	for f: Array in fichiers:
		var octets := FileAccess.get_file_as_bytes(str(f[1]))
		if octets.is_empty():
			continue                                    # tuile vide ou absente : rien à peindre là
		tuiles.append([f[0], MVT.lire(octets, PackedStringArray(COUCHES))])
	boite.append(Image.create_from_data(cote, cote, false, Image.FORMAT_RG8, peindre(tuiles, r, cote)))


# Carte nette peinte : envoyée à la carte graphique.
func _suivre_nette() -> void:
	if _net_tache < 0 or not WorkerThreadPool.is_task_completed(_net_tache):
		return
	WorkerThreadPool.wait_for_task_completion(_net_tache)
	_net_tache = -1
	if _net_boite.is_empty():
		return
	var image: Image = _net_boite[0]
	if texture_nette == null or texture_nette.get_width() != image.get_width():
		texture_nette = ImageTexture.create_from_image(image)
	else:
		texture_nette.update(image)
	_net_centre = _net_demande[0]
	net_coin = _net_demande[1]
	net_etendue = _net_demande[2]
	duree_nette = (Time.get_ticks_msec() - _net_debut) / 1000.0
	_net_boite = []                                     # l'image est sur la carte graphique : la mémoire est rendue
	version_nette += 1


# Une case autour du personnage : gardée sur le disque, sinon peinte depuis les tuiles (quand elles sont là).
func _occuper(k: Vector2i) -> void:
	if _taches.has(k) or _etats.get(k, ATTENTE) == PRETE:
		return
	var maintenant := Time.get_ticks_msec() / 1000.0
	if _etats.get(k, ATTENTE) == ABSENTE and maintenant < float(_revoir.get(k, 0.0)):
		return                                          # tuiles indisponibles : on réessaiera plus tard
	var fichier := DOSSIER + "%s_%d_%d.bin" % [VERSION, k.x, k.y]
	var boite: Array = []                               # le fil y range son résultat
	if FileAccess.file_exists(fichier):
		_etats[k] = ATTENTE
		_taches[k] = [WorkerThreadPool.add_task(_tache_relire.bind(fichier, palette.duplicate(), boite)), boite]
		return
	if _osm == null:
		return
	var e: int = _osm.etat_rect(_rect(k))               # 0 en route, 1 toutes là, 2 au moins une échouée
	if e == 0:
		_etats[k] = ATTENTE
		return
	if e == 2:
		_etats[k] = ABSENTE                             # pas de tuiles (hors ligne, panne) : sol gris ici pour l'instant
		_revoir[k] = maintenant + REESSAI
		erreur = "tuiles OSM indisponibles" + (" (hors ligne)" if hors_ligne else "")
		return
	_etats[k] = ATTENTE
	var fichiers: Array = []                            # [tuile, fichier] de chaque tuile qui touche la case
	for t: Vector2i in TUILES_OSM.tuiles_de(_rect(k)):
		fichiers.append([t, TUILES_OSM.DOSSIER + "%d_%d_%d.pbf" % [TUILES_OSM.ZOOM, t.x, t.y]])
	_taches[k] = [WorkerThreadPool.add_task(_tache_peindre.bind(fichiers, _rect(k), palette.duplicate(), boite, fichier)), boite]


# (Fil) Peinture d'une case depuis ses tuiles gardées : [classes, couleurs] ; la case est gardée sur le
# disque par le fil lui-même (1.27.1 : compresser 2 Mo prenait plusieurs ms sur l'image en cours).
func _tache_peindre(fichiers: Array, r: Rect2, couleurs_classes: PackedColorArray, boite: Array, fichier: String) -> void:
	var tuiles: Array = []
	for f: Array in fichiers:
		var octets := FileAccess.get_file_as_bytes(str(f[1]))
		if octets.is_empty():
			continue                                    # tuile vide ou absente : rien à peindre là
		tuiles.append([f[0], MVT.lire(octets, PackedStringArray(COUCHES))])
	var classes := peindre(tuiles, r, PIXELS)
	var f := FileAccess.open(fichier, FileAccess.WRITE)   # gardée pour la prochaine fois (et le hors ligne)
	if f != null:
		f.store_buffer(classes.compress(FileAccess.COMPRESSION_ZSTD))
		f.close()
	boite.append(classes)
	boite.append(couleurs(classes, PIXELS, couleurs_classes))


# (Fil) Relecture d'une case gardée : [classes, couleurs] (rien si le fichier est abîmé).
func _tache_relire(fichier: String, couleurs_classes: PackedColorArray, boite: Array) -> void:
	var serre := FileAccess.get_file_as_bytes(fichier)
	var classes := serre.decompress(2 * PIXELS * PIXELS, FileAccess.COMPRESSION_ZSTD) if not serre.is_empty() else PackedByteArray()
	if classes.size() != 2 * PIXELS * PIXELS:
		return
	boite.append(classes)
	boite.append(couleurs(classes, PIXELS, couleurs_classes))


# Range les cases peintes ou relues par les fils.
func _suivre_taches() -> void:
	for k: Vector2i in _taches.keys():
		var t: Array = _taches[k]
		if not WorkerThreadPool.is_task_completed(int(t[0])):
			continue
		WorkerThreadPool.wait_for_task_completion(int(t[0]))
		_taches.erase(k)
		var boite: Array = t[1]
		if boite.size() < 2:
			_etats[k] = ABSENTE                         # fichier abîmé : repeint depuis les tuiles au prochain essai
			_revoir[k] = 0.0
			DirAccess.remove_absolute(DOSSIER + "%s_%d_%d.bin" % [VERSION, k.x, k.y])
			continue
		var classes: PackedByteArray = boite[0]
		_classes[k] = classes
		_couleurs[k] = boite[1]
		_etats[k] = PRETE
		_fenetre_a_refaire = true
		case_prete.emit(k)
	_oublier_loin()


# Les cases loin du personnage quittent la mémoire (elles restent sur le disque).
func _oublier_loin() -> void:
	var c := cle(lieu.x, lieu.y)
	var r := _rayon() + 1
	for k: Vector2i in _classes.keys():
		if absi(k.x - c.x) > r or absi(k.y - c.y) > r:
			_classes.erase(k)
			_couleurs.erase(k)
			_etats.erase(k)


# Assemble les cartes de couleurs des cases autour du personnage (nord en haut), dans un fil : assembler et
# moyenner (mipmaps) 36 Mo prend ≈ 80 ms ; seul l'envoi à la carte graphique reste sur l'image en cours.
func _refaire_fenetre(c: Vector2i, r: int) -> void:
	if _fenetre_tache >= 0:
		return                                          # une fenêtre est déjà en cours : on refera après
	_centre = c
	_fenetre_a_refaire = false
	var morceaux: Array = []                            # [image de couleurs, place dans la fenêtre]
	for dy: int in range(-r, r + 1):
		for dx: int in range(-r, r + 1):
			var k := c + Vector2i(dy, dx)
			if _etats.get(k, ABSENTE) == PRETE:
				morceaux.append([_couleurs[k], Vector2i((dx + r) * PIXELS, (r - dy) * PIXELS), _classes[k]])
	var fond: Color = palette[RIEN] if not palette.is_empty() else Color(0.46, 0.46, 0.44)
	_fenetre_boite = []
	_fenetre_coin = Vector2((c.x - r) * CASE, (c.y - r) * CASE)
	_fenetre_etendue = (2 * r + 1) * CASE
	_fenetre_tache = WorkerThreadPool.add_task(_tache_fenetre.bind(morceaux, (2 * r + 1) * PIXELS, fond, _fenetre_boite))


# (Fil) Images de la fenêtre : couleurs avec mipmaps (de loin : couleurs moyennées, sans scintiller) et classes.
func _tache_fenetre(morceaux: Array, cote: int, fond: Color, boite: Array) -> void:
	var image := Image.create(cote, cote, false, Image.FORMAT_RGBA8)
	image.fill(fond)                                    # case absente : le gris d'avant
	var classes := Image.create(cote, cote, false, Image.FORMAT_RG8)   # classe et proximité du bord ; tout à 0 : rien de connu
	for m: Array in morceaux:
		image.blit_rect(m[0] as Image, Rect2i(0, 0, PIXELS, PIXELS), m[1] as Vector2i)
		classes.blit_rect(Image.create_from_data(PIXELS, PIXELS, false, Image.FORMAT_RG8, m[2] as PackedByteArray), Rect2i(0, 0, PIXELS, PIXELS), m[1] as Vector2i)
	# Couleurs de loin à 10 m (1.20.4) : de près c'est la carte des classes qui sert ; la moitié de la taille
	# = 4 fois moins à envoyer à la carte graphique d'un coup (saccade au changement de case).
	image.resize(cote / 2, cote / 2, Image.INTERPOLATE_BILINEAR)
	image.generate_mipmaps()
	boite.append(image)
	boite.append(classes)


# Fenêtre prête : envoyée à la carte graphique.
func _suivre_fenetre() -> bool:
	if _couleurs_a_envoyer != null:                     # 2e moitié d'un envoi en deux images
		texture_couleurs.update(_couleurs_a_envoyer)
		_couleurs_a_envoyer = null
		return true
	if _fenetre_tache < 0 or not WorkerThreadPool.is_task_completed(_fenetre_tache):
		return false
	WorkerThreadPool.wait_for_task_completion(_fenetre_tache)
	_fenetre_tache = -1
	var image: Image = _fenetre_boite[0]
	if texture_couleurs == null or texture_couleurs.get_width() != image.get_width():
		texture_couleurs = ImageTexture.create_from_image(image)
		texture_classes = ImageTexture.create_from_image(_fenetre_boite[1] as Image)
	elif _fenetre_coin == coin and etendue == _fenetre_etendue:
		# (1.27.1) Même place (une case de plus est arrivée) : les deux images partent en deux images
		# d'écran (la moitié de la saccade) ; l'une a une image d'avance, mais au même coin : rien ne saute.
		texture_classes.update(_fenetre_boite[1] as Image)
		_couleurs_a_envoyer = image
		return true
	else:
		texture_couleurs.update(image)
		texture_classes.update(_fenetre_boite[1] as Image)
	coin = _fenetre_coin
	etendue = _fenetre_etendue
	version += 1
	return true


## Pour la téléportation et la commande « hors_ligne » : on redemande les cases sans données.
func oublier_echecs() -> void:
	for k: Vector2i in _etats.keys():
		if _etats[k] == ABSENTE:
			_revoir[k] = 0.0
	_net_a_refaire = true                               # carte nette repeinte (nouveau lieu ou tuiles revenues)
	_net_centre = Vector2(INF, INF)


## Logique pure : carte d'une case (n × n, ligne 0 au nord ; 2 octets par point, classe puis proximité
## du vrai bord, voir noyau/peinture_sol.gd) depuis ses tuiles
## [[tuile, couches lues par MVT.lire]…]. Ordre de peinture (le dernier gagne) : usages du sol (villes,
## zones d'activité), couverture (champs, forêts…), équipements, bâtiments, puis voies de la plus étroite
## à la plus large et les voies ferrées par-dessus. Un morceau de surface ne vaut que dans sa tuile.
static func peindre(tuiles: Array, r: Rect2, n: int) -> PackedByteArray:
	var octets := PackedByteArray()
	octets.resize(2 * n * n)                            # tout à 0 : rien de connu, loin de tout bord
	var usages: Array = []                              # [anneaux (longitude, latitude), bornes de la tuile, classe]
	var couvertures: Array = []
	var equipements: Array = []
	var batis: Array = []
	var voies: Array = []                               # [rang, demi-largeur (m), classe, tracés]
	for e: Array in tuiles:
		var t: Vector2i = e[0]
		var couches: Dictionary = e[1]
		var b := TUILES_OSM.bornes(t)
		for nom: String in COUCHES:
			if not couches.has(nom):
				continue
			var c: Dictionary = couches[nom]
			var et: int = c["etendue"]
			for o: Dictionary in c["objets"]:
				var tags: Dictionary = o["tags"]
				var genre: int = o["genre"]
				var classe_osm := str(tags.get("class", ""))
				if nom == "landuse" and genre == MVT.SURFACE and USAGES.has(classe_osm):
					var v: int = USAGES[classe_osm]
					(equipements if v == EQUIPEMENT else usages).append([_en_lon_lat(o, t, et), b, v])
				elif nom == "landcover" and genre == MVT.SURFACE and COUVERTURES.has(classe_osm):
					var sous := str(tags.get("subclass", ""))   # verger, vigne, lande… (1.27.0)
					couvertures.append([_en_lon_lat(o, t, et), b, int(SOUS_CLASSES.get(sous, COUVERTURES[classe_osm]))])
				elif nom == "building" and genre == MVT.SURFACE:
					batis.append([_en_lon_lat(o, t, et), b, BATI])
				elif nom == "transportation" and genre == MVT.LIGNE and VOIES.has(classe_osm) and str(tags.get("brunnel", "")) != "tunnel":
					var voie: Array = VOIES[classe_osm]
					var largeur: float = voie[0]
					var v: int = voie[1]
					var rang := largeur + (100.0 if v == RAIL else 0.0)   # voies ferrées par-dessus les routes
					voies.append([rang, largeur * 0.5, v, _en_lon_lat(o, t, et)])
	var mx := GEO.METRES_PAR_DEGRE * cos(deg_to_rad(r.get_center().y))   # mètres par degré de longitude
	var sx := r.size.x * mx / n                         # taille d'un point (m), d'ouest en est
	var sy := r.size.y * GEO.METRES_PAR_DEGRE / n       # du nord au sud
	var atelier := PEINTURE.atelier(n, sx, sy)
	var taille: float = atelier["taille"]               # taille moyenne d'un point (m)
	for liste: Array in [usages, couvertures, equipements, batis]:
		for s: Array in liste:
			var b: Rect2 = s[1]
			var clip := Rect2(_en_points(Vector2(b.position.x, b.end.y), r, n), Vector2(b.size.x / r.size.x * n, b.size.y / r.size.y * n))
			PEINTURE.surface(octets, atelier, _points(s[0] as Array, r, n), int(s[2]), clip)
	voies.sort_custom(func(a: Array, b: Array) -> bool: return float(a[0]) < float(b[0]))
	for v: Array in voies:
		var demi := maxf(float(v[1]) / taille, 0.6)     # demi-largeur en points (au moins 0,6 : visible)
		PEINTURE.voie(octets, atelier, _points(v[3] as Array, r, n), demi, int(v[2]))
	return octets


# Un point (longitude, latitude) en points de carte (x vers l'est, y vers le sud, depuis le coin nord-ouest).
static func _en_points(p: Vector2, r: Rect2, n: int) -> Vector2:
	return Vector2((p.x - r.position.x) / r.size.x * n, (r.end.y - p.y) / r.size.y * n)


# Tracés (longitude, latitude) en points de carte.
static func _points(traces: Array, r: Rect2, n: int) -> Array:
	var sortie: Array = []
	for trace: PackedVector2Array in traces:
		var pts := PackedVector2Array()
		for p: Vector2 in trace:
			pts.append(_en_points(p, r, n))
		sortie.append(pts)
	return sortie


# Géométrie d'un objet de tuile en (longitude, latitude).
static func _en_lon_lat(o: Dictionary, t: Vector2i, etendue_tuile: int) -> Array:
	var geometrie: Array = []
	for trace: PackedVector2Array in (o["geometrie"] as Array):
		var ll := PackedVector2Array()
		for p: Vector2 in trace:
			ll.append(TUILES_OSM.en_lon_lat(p, t, etendue_tuile))
		geometrie.append(ll)
	return geometrie


## Logique pure : carte des couleurs (n × n, RGBA8) d'une carte (classe, proximité), d'après la palette de la charte.
static func couleurs(carte: PackedByteArray, n: int, couleurs_classes: PackedColorArray) -> Image:
	var table := PackedByteArray()                      # 4 octets par classe possible (0-255)
	table.resize(256 * 4)
	for i: int in 256:
		var col: Color = couleurs_classes[i] if i < couleurs_classes.size() else (couleurs_classes[0] if not couleurs_classes.is_empty() else Color(0.46, 0.46, 0.44))
		table[i * 4] = col.r8
		table[i * 4 + 1] = col.g8
		table[i * 4 + 2] = col.b8
		table[i * 4 + 3] = 255
	var sortie := PackedByteArray()
	sortie.resize(n * n * 4)
	for i: int in n * n:
		var c := carte[2 * i] * 4                        # classe du point (1er des 2 octets)
		var o := i * 4
		sortie[o] = table[c]
		sortie[o + 1] = table[c + 1]
		sortie[o + 2] = table[c + 2]
		sortie[o + 3] = 255
	return Image.create_from_data(n, n, false, Image.FORMAT_RGBA8, sortie)
