# Où est la mer, où est la terre : d'après le vrai trait de côte d'OpenStreetMap (service Overpass,
# gratuit, sans compte), par cases de 0,05° (environ 5,5 km × 4 km en France) autour du personnage.
# Chaque case devient une carte terre / mer de 512 × 512 points (environ 10 m), gardée sur le disque
# (user://cotes) pour le hors ligne. Toutes les cases manquantes autour du personnage sont demandées
# en UNE seule fois (1.10.0) ; une case loin de toute mer d'après le relief (aucun point à moins de 2 m
# au zoom 10) est de la terre sans rien demander à Overpass, même hors ligne. Les polders et les terres sous le niveau de la mer restent au sec.
# Case sans trait de côte : pleine mer ou pleine terre selon le relief réel. Sans données (hors ligne,
# réseau en panne, trait incohérent) : « inconnu », et le jeu fait comme avant (la mer est partout à la
# hauteur de la marée). Les cartes des cases proches sont assemblées en une « fenêtre » pour la mer.
extends Node

const TRAIT := preload("res://noyau/trait_de_cote.gd")   # trait de côte → carte terre / mer (logique pure)

signal case_prete(k: Vector2i)                         # une case vient d'arriver : sol et mer à refaire

const CASE := 0.05                                     # côté d'une case (degrés)
const PIXELS := 512                                    # points par côté de la carte d'une case
const DOSSIER := "user://cotes/"                       # cartes gardées
const VERSION := "v1"                                  # change si le calcul change (tout est refait)
const SERVEURS := ["https://overpass-api.de/api/interpreter", "https://overpass.kumi.systems/api/interpreter", "https://overpass.private.coffee/api/interpreter"]   # essayés tour à tour après un refus
const RELANCE := 10.0                                  # après un échec : nouvel essai 10 s plus tard, puis 20, 40, 80…
const RELANCE_MAX := 120.0                             # … jamais plus de 2 minutes
const ENTRE_DEUX := 1.0                                # politesse envers Overpass : 1 s entre deux demandes
const AGENT := "User-Agent: GodHorizon (jeu personnel, Godot ; trait de cote par cases)"
const ATTENTE_RELIEF := 20.0                           # case sans côte : on attend le relief réel 20 s au plus
const TERRE_SURE := 2.0                                # aucun point du relief sous 2 m dans la case : pas de côte possible
const ECHANTILLONS := 40                               # points de relief regardés par côté de la case (≈ 140 m d'écart)
const ATTENTE_ZOOM10 := 10.0                           # on attend la tuile zoom 10 au plus 10 s avant de demander à Overpass
const LOT_MAX := 25                                    # cases au plus dans une même demande groupée
const ESSAIS_AVANT_RELIEF := 3                         # après 3 échecs de suite, la case est déduite du relief en attendant
const POINTS_RELIEF := 128                             # points par côté de la carte déduite du relief (≈ 43 m)

enum { ATTENTE, PRETE, ABSENTE }                       # mêmes numéros que les tuiles : 0 attendue, 1 prête, 2 inconnue

var lieu := Vector2.ZERO                               # lieu du personnage (latitude, longitude), réglé par le monde
var hors_ligne := false                                # suit la commande « hors_ligne »
var erreur := ""                                       # dernier échec, "" si tout va bien
## Fenêtre pour la mer : cartes des cases autour du personnage assemblées (255 = mer ou inconnu, 0 = terre).
var texture: ImageTexture
var coin := Vector2.ZERO                               # coin sud-ouest de la fenêtre (latitude, longitude)
var etendue := 0.0                                     # côté de la fenêtre (degrés)
var version := 0                                       # augmente à chaque nouvelle fenêtre

var _cartes := {}                                      # Vector2i → Image de la case
var _etats := {}                                       # Vector2i → ATTENTE, PRETE ou ABSENTE
var _echecs := {}                                      # Vector2i → instant (s) du prochain essai permis
var _essais := {}                                      # Vector2i → nombre d'échecs de suite (pour espacer les essais)
var _derniere_demande := -INF                          # instant (s) de la dernière demande envoyée
var _a_decider := {}                                   # Vector2i → [analyse, instant du début] : case sans côte
var _taches := {}                                      # Vector2i → [numéro de tâche, boîte du résultat]
var _requete := HTTPRequest.new()
var _demandees: Array[Vector2i] = []                   # cases en cours de téléchargement (une seule demande pour toutes)
var _vue_a := {}                                       # Vector2i → instant (s) où la case a été vue manquante
var _demandee_a := 0.0                                 # instant (s) où ce téléchargement a commencé
var _serveur := 0                                      # serveur Overpass essayé
var _a_deduire := {}                                   # Vector2i → vrai : à déduire du relief dès que ses tuiles sont lues
var _provisoires := {}                                 # Vector2i → vrai : carte déduite du relief (pas gardée, Overpass redemandé)
var _lot := LOT_MAX                                    # cases par demande : divisé par 2 après un refus, doublé après une réussite
var _centre := Vector2i(1 << 30, 0)                    # case du personnage lors de la dernière fenêtre
var _fenetre_a_refaire := true
var _attend_tuiles := {}                               # Vector2i → vrai : ses tuiles vectorielles arrivent (Overpass pas demandé)
@onready var _osm: Node = get_node_or_null("../TuilesOsm")   # tuiles vectorielles OSM : source principale (Overpass = secours)
@onready var _tuiles: Node = get_node_or_null("../Tuiles")   # relief réel (cases sans côte)


func _ready() -> void:
	_requete.timeout = 90.0
	add_child(_requete)
	_requete.request_completed.connect(_recue)
	DirAccess.make_dir_recursive_absolute(DOSSIER)


## Numéro de la case qui contient un lieu.
static func cle(lat: float, lon: float) -> Vector2i:
	return Vector2i(floori(lat / CASE), floori(lon / CASE))


# Rectangle d'une case en (longitude, latitude) : ouest, sud, largeur, hauteur.
static func _rect(k: Vector2i) -> Rect2:
	return Rect2(k.y * CASE, k.x * CASE, CASE, CASE)


# Cases à garder autour du personnage, de chaque côté (plus loin du pôle, les cases sont plus étroites).
func _rayon() -> int:
	return 1 if absf(lieu.x) < 60.0 else 2


## 1 = mer, 0 = terre, -1 = inconnu (pas de carte pour ce lieu).
func est_mer(lat: float, lon: float) -> int:
	var k := cle(lat, lon)
	if _etats.get(k, ABSENTE) != PRETE:
		return -1
	var carte: Image = _cartes[k]
	var x := clampi(int((lon - k.y * CASE) / CASE * PIXELS), 0, PIXELS - 1)
	var y := clampi(int(((k.x + 1) * CASE - lat) / CASE * PIXELS), 0, PIXELS - 1)   # ligne 0 au nord
	return 1 if carte.get_pixel(x, y).r > 0.5 else 0


## Part de mer en un lieu, de 0 (terre) à 1 (mer), lissée entre les points de la carte (même lecture
## que la carte graphique, qui coupe la mer à 0,5) ; -1 si une carte voisine manque. Les cases voisines
## se suivent sans couture : les 4 points lus peuvent venir de 2 ou 4 cases.
func part_mer(lat: float, lon: float) -> float:
	var u := lon / CASE * PIXELS - 0.5                  # colonne continue (tous les points du monde, d'ouest en est)
	var v := -lat / CASE * PIXELS - 0.5                 # ligne continue (du nord vers le sud)
	var x0 := floori(u)
	var y0 := floori(v)
	var fx := u - x0                                    # place entre les 4 points
	var fy := v - y0
	var a := _point_mer(x0, y0)
	var b := _point_mer(x0 + 1, y0)
	var c := _point_mer(x0, y0 + 1)
	var d := _point_mer(x0 + 1, y0 + 1)
	if a < 0.0 or b < 0.0 or c < 0.0 or d < 0.0:
		return -1.0                                     # une carte manque : inconnu
	return lerpf(lerpf(a, b, fx), lerpf(c, d, fx), fy)


# Valeur (0 à 1) d'un point de la grille mondiale des cartes (colonne gx d'ouest en est, ligne gy du
# nord vers le sud), -1 si sa case n'est pas prête.
func _point_mer(gx: int, gy: int) -> float:
	var k := Vector2i(-floori(float(gy) / PIXELS) - 1, floori(float(gx) / PIXELS))   # case (latitude, longitude)
	if _etats.get(k, ABSENTE) != PRETE:
		return -1.0
	var carte: Image = _cartes[k]
	return carte.get_pixel(gx - k.y * PIXELS, gy + (k.x + 1) * PIXELS).r


## Octets de la carte d'une case (PIXELS × PIXELS, ligne 0 au nord, 255 = mer), vide si elle n'est pas prête.
## Sert aux rivières : une rivière qui touche la mer la rejoint à son niveau.
func octets_case(k: Vector2i) -> PackedByteArray:
	if _etats.get(k, ABSENTE) != PRETE:
		return PackedByteArray()
	var carte: Image = _cartes[k]
	if carte.get_format() != Image.FORMAT_L8 or carte.get_width() != PIXELS:
		var copie := carte.duplicate() as Image         # autre format : converti (sans toucher l'original)
		copie.convert(Image.FORMAT_L8)
		copie.resize(PIXELS, PIXELS, Image.INTERPOLATE_BILINEAR)
		return copie.get_data()
	return carte.get_data()


## État de la carte d'un lieu : 0 = attendue (on patiente), 1 = prête, 2 = inconnue (on fait sans).
func etat_point(lat: float, lon: float) -> int:
	return int(_etats.get(cle(lat, lon), ABSENTE))


## Texte de la commande « cotes » : seulement les cases autour du personnage.
func detail() -> String:
	var n := [0, 0, 0]
	var c := cle(lieu.x, lieu.y)
	var r := _rayon()
	for dy: int in range(-r, r + 1):
		for dx: int in range(-r, r + 1):
			n[int(_etats.get(c + Vector2i(dy, dx), ATTENTE))] += 1
	var ici := est_mer(lieu.x, lieu.y)
	var lignes := PackedStringArray()
	lignes.append("Trait de côte (OpenStreetMap), %d cases autour de toi : %d prête(s), %d en chargement, %d inconnue(s)." % [(2 * r + 1) * (2 * r + 1), n[PRETE], n[ATTENTE], n[ABSENTE]])
	if not _demandees.is_empty():
		lignes.append("Téléchargement de %d case(s) en une demande, depuis %d s (souvent 2 à 20 s)." % [_demandees.size(), int(Time.get_ticks_msec() / 1000.0 - _demandee_a)])
	elif not _a_decider.is_empty():
		lignes.append("%d case(s) sans côte : on attend le relief réel pour savoir si c'est la terre ou la mer." % _a_decider.size())
	if not _provisoires.is_empty():
		lignes.append("%d case(s) déduite(s) du relief (Overpass n'a pas répondu) : la vraie côte la remplacera dès qu'il répondra." % _provisoires.size())
	if ici >= 0:
		lignes.append("Ici : " + ("mer." if ici == 1 else "terre.") + (" (déduit du relief)" if _provisoires.has(c) else ""))
	elif _etats.get(c, ATTENTE) == ATTENTE:
		lignes.append("Ici : pas encore chargé (en attendant, la mer est partout à la hauteur de la marée).")
	else:
		lignes.append("Ici : inconnu (pas de données : la mer est partout à la hauteur de la marée).")
	if hors_ligne:
		lignes.append("Hors ligne : seules les cases déjà gardées servent.")
	if erreur != "":
		lignes.append("Dernier échec : %s (nouvel essai automatique)" % erreur)
	return "\n".join(lignes)


func _process(_delta: float) -> void:
	var c := cle(lieu.x, lieu.y)
	var r := _rayon()
	for dy: int in range(-r, r + 1):
		for dx: int in range(-r, r + 1):
			_occuper(c + Vector2i(dy, dx))
	_suivre_taches()
	_par_tuiles(c, r)
	for k: Vector2i in _a_decider.keys():
		_decider(k)
	for k: Vector2i in _a_deduire.keys():
		if _etats.get(k, ABSENTE) == PRETE or _deduire_du_relief(k):
			_a_deduire.erase(k)                        # fait (ou vraie carte arrivée entre-temps)
	_telecharger(c, r)
	if c != _centre or _fenetre_a_refaire:
		_refaire_fenetre(c, r)


# Première rencontre d'une case : carte gardée sur le disque, sinon à télécharger.
func _occuper(k: Vector2i) -> void:
	if _etats.has(k):
		return
	var fichier := DOSSIER + "%s_%d_%d.png" % [VERSION, k.x, k.y]
	if FileAccess.file_exists(fichier):
		var carte := Image.load_from_file(fichier)
		if carte != null and carte.get_width() == PIXELS:
			carte.convert(Image.FORMAT_L8)
			_cartes[k] = carte
			_etats[k] = PRETE
			_fenetre_a_refaire = true
			return
	_etats[k] = ATTENTE                                # hors ligne, _telecharger décide avec le relief gardé


# Case loin de toute mer ? 1 = oui (aucun point du relief zoom 10 sous TERRE_SURE dans la case et un peu
# autour), 0 = non (mer ou côte possible : il faut Overpass), -1 = relief pas encore là.
func _terre_sure(k: Vector2i, sans_attendre: bool = false) -> int:
	if _tuiles == null:
		return 0
	var marge := CASE * 0.1                            # un peu au-delà de la case (côte juste au bord)
	var pret := true
	for i: int in ECHANTILLONS + 1:                    # d'abord : toutes les tuiles sont-elles là ?
		for j: int in [0, ECHANTILLONS / 2, ECHANTILLONS]:
			var lat := k.x * CASE - marge + (CASE + 2.0 * marge) * i / ECHANTILLONS
			var lon := k.y * CASE - marge + (CASE + 2.0 * marge) * float(j) / ECHANTILLONS
			var e: int = _tuiles.etat_point(10, lat, lon)   # demande la tuile si elle manque
			if e == 2:
				return 0                               # tuile introuvable (pas de réseau) : on ne peut pas savoir
			if e != 1:
				pret = false
	if not pret:
		return 0 if sans_attendre else -1
	for i: int in ECHANTILLONS + 1:
		for j: int in ECHANTILLONS + 1:
			var lat := k.x * CASE - marge + (CASE + 2.0 * marge) * i / ECHANTILLONS
			var lon := k.y * CASE - marge + (CASE + 2.0 * marge) * j / ECHANTILLONS
			var h: float = _tuiles.altitude(10, lat, lon)
			if is_nan(h) or h < TERRE_SURE:
				return 0                               # point bas (ou inconnu) : côte possible
	return 1


# Hors ligne : une case en attente devient terre sûre si le relief gardé le dit, sinon inconnue
# (on attend que les tuiles gardées soient relues, dans un fil, avant de trancher).
func _sans_reseau(c: Vector2i, r: int) -> void:
	for dy: int in range(-r, r + 1):
		for dx: int in range(-r, r + 1):
			var k := c + Vector2i(dy, dx)
			if _etats.get(k, PRETE) != ATTENTE or _a_decider.has(k) or _taches.has(k) or _attend_tuiles.has(k):
				continue
			var sure := _terre_sure(k)
			if sure == 1:
				_finir_terre(k)
			elif sure == 0:
				_etats[k] = ABSENTE                    # côte possible et pas de réseau : le sol fait sans…
				_a_deduire[k] = true                   # … puis le relief gardé, dès qu'il est relu


# Case de terre sûre : carte toute noire (terre), gardée comme les autres.
func _finir_terre(k: Vector2i) -> void:
	var carte := Image.create(PIXELS, PIXELS, false, Image.FORMAT_L8)
	carte.fill(Color.BLACK)
	_finir(k, carte)


# Source principale : les tuiles vectorielles OSM (la mer y est déjà en polygones fermés, classe « ocean »).
# Case en attente (ou déduite du relief) : si ses tuiles sont là, sa carte en est peinte ; si elles arrivent,
# Overpass n'est pas demandé ; si elles ont échoué (panne, hors ligne sans elles), Overpass et le relief prennent le relais.
func _par_tuiles(c: Vector2i, r: int) -> void:
	if _osm == null:
		return
	for dy: int in range(-r, r + 1):
		for dx: int in range(-r, r + 1):
			var k := c + Vector2i(dy, dx)
			if (_etats.get(k, PRETE) == PRETE and not _provisoires.has(k)) or _taches.has(k) or k in _demandees:
				continue
			var zone := _rect(k)
			var e: int = _osm.etat_rect(zone)
			if e == 0:
				_attend_tuiles[k] = true               # elles arrivent : on patiente
				continue
			_attend_tuiles.erase(k)
			if e != 1:
				continue                               # échec : Overpass (secours)
			_a_decider.erase(k)
			var surfaces: Array = []                   # [anneaux, bornes de la tuile] de chaque morceau de mer
			for o: Array in _osm.objets(zone, "water"):
				if str((o[0] as Dictionary).get("class", "")) == "ocean" and int(o[1]) == 3:
					surfaces.append([o[2], o[3]])
			var boite: Array = [null]
			var tache := WorkerThreadPool.add_task(func() -> void:
				boite[0] = peindre_surfaces(surfaces, zone, PIXELS))
			_taches[k] = [tache, boite]


## Logique pure : carte terre / mer d'une case (255 = mer) d'après des morceaux de surface [anneaux, bornes].
static func peindre_surfaces(surfaces: Array, r: Rect2, n: int) -> Image:
	var octets := PackedByteArray()
	octets.resize(n * n)
	for s: Array in surfaces:
		octets = TRAIT.peindre_dans(octets, s[0] as Array, r, n, 255, s[1] as Rect2)
	return Image.create_from_data(n, n, false, Image.FORMAT_L8, octets)


# Toutes les cases manquantes autour du personnage en UNE demande (avant : une case à la fois, 1 s entre
# deux, d'où plusieurs minutes après une téléportation). Les cases de terre sûre ne sont pas demandées.
func _telecharger(c: Vector2i, r: int) -> void:
	if hors_ligne:
		_sans_reseau(c, r)                             # seule la terre sûre (relief gardé) se décide
		return
	if not _demandees.is_empty():
		return
	var maintenant := Time.get_ticks_msec() / 1000.0
	if maintenant - _derniere_demande < ENTRE_DEUX:
		return                                         # on laisse souffler le serveur
	var choix: Array[Vector2i] = []
	for dy: int in range(-r, r + 1):
		for dx: int in range(-r, r + 1):
			var k := c + Vector2i(dy, dx)
			if (_etats.get(k, PRETE) == PRETE and not _provisoires.has(k)) or _a_decider.has(k) or _taches.has(k) or _attend_tuiles.has(k):
				continue                               # déjà là (pour de bon), ou en cours de calcul
			if maintenant < float(_echecs.get(k, -INF)):
				continue                               # échec récent : on attend son tour
			var vue: float = _vue_a.get_or_add(k, maintenant)
			var sure := _terre_sure(k, maintenant - vue > ATTENTE_ZOOM10)
			if sure == 1:
				_finir_terre(k)                        # loin de la mer : rien à demander
				continue
			if sure == -1:
				continue                               # relief zoom 10 en route : on repassera
			choix.append(k)
	if choix.is_empty():
		return
	choix.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return (a - c).length_squared() < (b - c).length_squared())   # les plus proches d'abord
	choix = choix.slice(0, _lot)                       # après un refus, des demandes plus petites (jusqu'à une case)
	var boite_rect := _rect(choix[0])
	for k: Vector2i in choix:
		boite_rect = boite_rect.merge(_rect(k))       # une seule boîte pour toutes les cases
	var boite := "(%.4f,%.4f,%.4f,%.4f)" % [boite_rect.position.y, boite_rect.position.x, boite_rect.end.y, boite_rect.end.x]   # sud, ouest, nord, est
	var requete := "[out:json][timeout:90];way[natural=coastline]%s;out geom;" % boite
	var entetes := PackedStringArray(["Content-Type: application/x-www-form-urlencoded", AGENT])
	_derniere_demande = maintenant
	if _requete.request(SERVEURS[_serveur], entetes, HTTPClient.METHOD_POST, "data=" + requete.uri_encode()) == OK:
		_demandees = choix
		_demandee_a = Time.get_ticks_msec() / 1000.0
	else:
		for k: Vector2i in choix:
			_echec(k, "demande impossible")


func _recue(resultat: int, code: int, _entetes: PackedStringArray, corps: PackedByteArray) -> void:
	var cases := _demandees
	_demandees = []
	if resultat != HTTPRequest.RESULT_SUCCESS or code != 200:
		_serveur = (_serveur + 1) % SERVEURS.size()   # l'autre serveur la prochaine fois
		for k: Vector2i in cases:
			_echec(k, "pas de réseau (code %d)" % resultat if resultat != HTTPRequest.RESULT_SUCCESS else "Overpass répond %d" % code)
		return
	var texte := corps.get_string_from_utf8()
	var traces: Variant = _traces(texte)
	if traces == null:
		_serveur = (_serveur + 1) % SERVEURS.size()   # serveur occupé : l'autre la prochaine fois
		if not panne_du_serveur(texte):
			_lot = maxi(1, cases.size() / 2)           # demande trop lourde ? la suivante sera deux fois plus petite
		var cause := "Overpass : %s (%d case(s) demandée(s) ; prochain essai avec %d)" % [cause_refus(texte), cases.size(), _lot]
		for k: Vector2i in cases:
			_echec(k, cause)
		return
	for k: Vector2i in cases:
		_analyser(k, traces as Array)                 # chaque case découpe sa part des mêmes tracés
		_essais.erase(k)                               # réussi : on repart de zéro
	_lot = mini(LOT_MAX, _lot * 2)                     # ça passe : on peut regrouper davantage
	erreur = ""


## Lit la réponse d'Overpass pour une case (aussi appelée par les essais avec une réponse fabriquée).
func reponse(k: Vector2i, texte: String) -> bool:
	var traces: Variant = _traces(texte)
	if traces == null:
		return false
	_analyser(k, traces as Array)
	erreur = ""
	return true


# Tracés de côte d'une réponse d'Overpass, en Vector2(latitude, longitude) ; null si la réponse est refusée.
static func _traces(texte: String) -> Variant:
	if not texte.strip_edges().begins_with("{"):
		return null                                    # page d'erreur HTML ou XML (pas du JSON)
	var json: Variant = JSON.parse_string(texte)
	if typeof(json) != TYPE_DICTIONARY:
		return null
	var d: Dictionary = json
	if str(d.get("remark", "")).contains("error") or not d.has("elements"):
		return null                                    # Overpass a manqué de temps ou de mémoire
	var traces: Array = []
	for el: Variant in d["elements"]:
		if not (el is Dictionary):
			continue
		var e: Dictionary = el
		var pts := PackedVector2Array()
		var geometrie: Variant = e.get("geometry", [])
		if geometrie is Array:
			for g: Variant in geometrie:
				if g is Dictionary and (g as Dictionary).has("lat"):
					pts.append(Vector2(float(g["lat"]), float(g["lon"])))
		if pts.size() >= 2:
			traces.append(pts)
	return traces


# Carte d'une case d'après les tracés reçus (qui peuvent déborder de la case : ils sont découpés).
func _analyser(k: Vector2i, traces: Array) -> void:
	var analyse := TRAIT.analyser(traces, _rect(k))
	match str(analyse["etat"]):
		"ok":
			_lancer(k, analyse["anneaux"], false)    # surfaces de mer et îles, fond de terre
		"sans_cote":
			if int(analyse["iles"]) > 0:
				_lancer(k, analyse["anneaux"], true) # des îles entières : mer autour
			else:
				_a_decider[k] = [analyse, Time.get_ticks_msec() / 1000.0]
		_:
			_echec(k, "trait de côte incohérent")
			_echecs[k] = INF                         # pas de nouvel essai pendant cette partie (même réponse)


# Case sans aucun trait de côte : pleine mer ou pleine terre ? On regarde le relief réel en 9 points :
# en mer, les tuiles fines valent 0 pile et les tuiles du zoom 10 donnent le fond. Un polder (sous le
# niveau de la mer mais pas à 0 pile) reste de la terre.
func _decider(k: Vector2i) -> void:
	if _tuiles == null:
		_a_decider.erase(k)
		_etats[k] = ABSENTE
		return
	var debut: float = (_a_decider[k] as Array)[1]
	var patient := Time.get_ticks_msec() / 1000.0 - debut < ATTENTE_RELIEF
	var mer := 0
	var connus := 0
	for i: int in 3:
		for j: int in 3:
			var lat := (k.x + (i + 0.5) / 3.0) * CASE
			var lon := (k.y + (j + 0.5) / 3.0) * CASE
			var e13: int = _tuiles.etat_point(13, lat, lon)   # demande les tuiles si elles manquent
			var e10: int = _tuiles.etat_point(10, lat, lon)
			if (e13 == 0 or e10 == 0) and patient:
				return                                 # relief pas encore là : on repassera
			var h13: float = _tuiles.altitude(13, lat, lon)
			var h10: float = _tuiles.altitude(10, lat, lon)
			if is_nan(h13) and is_nan(h10):
				continue
			connus += 1
			if (not is_nan(h13) and absf(h13) < 0.01) or (not is_nan(h10) and h10 <= -10.0):
				mer += 1
	_a_decider.erase(k)
	if connus == 0:
		_etats[k] = ABSENTE                            # rien pour décider : inconnu
		return
	var carte := Image.create(PIXELS, PIXELS, false, Image.FORMAT_L8)
	carte.fill(Color.WHITE if mer * 2 > connus else Color.BLACK)
	_finir(k, carte)


# Peint la carte d'une case dans un fil à part (quelques centaines de ms pour une côte compliquée).
func _lancer(k: Vector2i, anneaux: Array, fond_mer: bool) -> void:
	var boite: Array = [null]                          # le fil y dépose l'image
	var r := _rect(k)
	var tache := WorkerThreadPool.add_task(func() -> void:
		boite[0] = TRAIT.peindre(anneaux, r, PIXELS, fond_mer))
	_taches[k] = [tache, boite]


# Récupère les cartes peintes par les fils.
func _suivre_taches() -> void:
	for k: Vector2i in _taches.keys():
		var t: Array = _taches[k]
		var tache: int = t[0]
		if not WorkerThreadPool.is_task_completed(tache):
			continue
		WorkerThreadPool.wait_for_task_completion(tache)
		_taches.erase(k)
		var boite: Array = t[1]
		if boite[0] is Image:
			_finir(k, boite[0] as Image)
		else:
			_echec(k, "carte non peinte")


# Une case est prête : gardée sur le disque, fenêtre et sol à refaire.
func _finir(k: Vector2i, carte: Image) -> void:
	_provisoires.erase(k)                              # la vraie carte remplace celle déduite du relief
	_cartes[k] = carte
	_etats[k] = PRETE
	carte.save_png(DOSSIER + "%s_%d_%d.png" % [VERSION, k.x, k.y])
	_fenetre_a_refaire = true
	case_prete.emit(k)


# Overpass n'y arrive pas (ou pas de réseau) : carte de la case déduite du relief réel, en attendant.
# Mer là où la tuile zoom 13 vaut 0 pile (mer des tuiles) ou, sans elle, où le zoom 10 est sous -10 m ;
# un creux de terre (lac, carrière, polder) n'est donc pas inondé. Pas gardée sur le disque : Overpass
# reste redemandé et sa vraie carte la remplace. Faux si le relief n'est pas encore là.
func _deduire_du_relief(k: Vector2i) -> bool:
	if _tuiles == null:
		return false
	var connus := 0
	for i: int in 5:                                   # les tuiles de la case sont-elles là ?
		for j: int in 5:
			var lat := (k.x + i / 4.0) * CASE
			var lon := (k.y + j / 4.0) * CASE
			var e13: int = _tuiles.etat_point(13, lat, lon)   # demande la tuile si elle manque
			var e10: int = _tuiles.etat_point(10, lat, lon)
			if e13 == 0 or e10 == 0:
				return false                           # en route : on repassera
			if e13 == 1 or e10 == 1:
				connus += 1
	if connus == 0:
		return false                                   # aucun relief : rien à déduire
	var n := POINTS_RELIEF
	var mer := PackedByteArray()                       # 1 = mer d'après le relief, ligne 0 au nord comme les cartes d'Overpass
	mer.resize(n * n)
	for y: int in n:
		var lat := (k.x + 1.0 - (y + 0.5) / n) * CASE
		for x: int in n:
			var lon := (k.y + (x + 0.5) / n) * CASE
			var h13: float = _tuiles.altitude(13, lat, lon)
			if not is_nan(h13):
				mer[y * n + x] = 1 if absf(h13) < 0.01 else 0   # mer des tuiles : 0 pile
			else:
				var h10: float = _tuiles.altitude(10, lat, lon)
				mer[y * n + x] = 1 if not is_nan(h10) and h10 <= -10.0 else 0
	mer = garder_vraie_mer(mer, n)                     # trous du relief à 0 dans les terres : pas de la mer
	var petite := Image.create_from_data(n, n, false, Image.FORMAT_L8, _en_blanc(mer))   # 1 → 255 (mer), 0 → 0 (terre)
	petite.resize(PIXELS, PIXELS, Image.INTERPOLATE_BILINEAR)   # bords adoucis
	_provisoires[k] = true
	_cartes[k] = petite
	_etats[k] = PRETE
	_fenetre_a_refaire = true
	case_prete.emit(k)
	return true


# 0/1 → 0/255 (blanc = mer, comme les cartes d'Overpass).
static func _en_blanc(mer: PackedByteArray) -> PackedByteArray:
	var b := mer.duplicate()
	for i: int in b.size():
		b[i] = 255 if b[i] == 1 else 0
	return b


## Logique pure : ne garde que la mer reliée au bord de la case ou assez grande (au moins 2 % de la case).
## Les tuiles mettent parfois 0 pile dans des creux des terres (trous des données, bassins) : sans ce tri,
## ils devenaient des flaques de mer au milieu des terres.
static func garder_vraie_mer(mer: PackedByteArray, n: int) -> PackedByteArray:
	var sortie := PackedByteArray()
	sortie.resize(n * n)                               # tout en terre au départ
	var vu := PackedByteArray()
	vu.resize(n * n)
	for depart: int in n * n:
		if mer[depart] != 1 or vu[depart] == 1:
			continue
		var groupe: PackedInt32Array = [depart]        # une étendue de mer d'un seul tenant (remplissage)
		vu[depart] = 1
		var bord := false
		var i := 0
		while i < groupe.size():
			var p := groupe[i]
			i += 1
			var x := p % n
			var y := p / n
			if x == 0 or y == 0 or x == n - 1 or y == n - 1:
				bord = true                            # touche le bord : continue dans la case voisine
			for v: int in [p - 1 if x > 0 else -1, p + 1 if x < n - 1 else -1, p - n if y > 0 else -1, p + n if y < n - 1 else -1]:
				if v >= 0 and mer[v] == 1 and vu[v] == 0:
					vu[v] = 1
					groupe.append(v)
		if bord or groupe.size() >= n * n / 50:
			for p: int in groupe:
				sortie[p] = 1                          # vraie mer : gardée
	return sortie


# Début lisible d'une réponse refusée (Overpass répond parfois « serveur trop occupé » en HTML).
static func _extrait(texte: String) -> String:
	var r := RegEx.create_from_string("<[^>]*>")       # retire les balises
	var propre := r.sub(texte, " ", true).strip_edges()
	propre = " ".join(propre.split(" ", false))        # espaces resserrés
	propre = " ".join(propre.split("\n", false))      # lignes réunies
	return propre if propre != "" else "(vide)"


## Cause d'un refus d'Overpass, en clair : la ligne « Error: … » de la page (ou la remarque d'une réponse
## JSON), traduite quand on la connaît. Logique pure (essayée sur les pages d'erreur connues).
## Logique pure : vrai si le refus vient du serveur lui-même (en panne, occupé, trop de demandes) et pas de
## la taille de la demande : on change de serveur sans réduire la demande.
static func panne_du_serveur(texte: String) -> bool:
	var bas := texte.to_lower()
	for mot: String in ["open64", "osm3s", "unix_socket", "dispatcher", "too busy", "rate_limited", "too many"]:
		if bas.contains(mot):
			return true
	return false


static func cause_refus(texte: String) -> String:
	var brut := ""
	var json: Variant = JSON.parse_string(texte) if texte.strip_edges().begins_with("{") else null   # pas d'erreur JSON pour une page HTML
	if json is Dictionary:
		brut = str((json as Dictionary).get("remark", ""))   # réponse JSON avec une remarque d'erreur
	else:
		var propre := _extrait(texte)
		var i := propre.find("runtime error")          # page HTML ou XML : « Error: runtime error: … »
		if i < 0:
			i = propre.find("rror")                    # autre erreur (« Error : … »)
		brut = propre.substr(i).strip_edges() if i >= 0 else propre
	var bas := brut.to_lower()
	var clair := ""
	if bas.contains("rate_limited") or bas.contains("too many"):
		clair = "trop de demandes, Overpass demande d'attendre"
	elif bas.contains("too busy") or bas.contains("dispatcher"):
		clair = "serveur trop occupé"
	elif bas.contains("timed out") or bas.contains("timeout"):
		clair = "temps dépassé (serveur chargé ou demande trop lourde)"
	elif bas.contains("memory"):
		clair = "mémoire dépassée (demande trop lourde)"
	elif bas.contains("open64") or bas.contains("osm3s") or bas.contains("unix_socket"):
		clair = "serveur en panne (sa base de données ne répond pas), on essaie un autre serveur"
	brut = brut.left(160)                              # message d'origine, raccourci
	return clair + " [" + brut + "]" if clair != "" else (brut if brut != "" else "réponse vide")


## Nombre de cases de la carte terre / mer voulues autour du personnage (9, ou 25 près des pôles).
func cases_autour() -> int:
	var r := _rayon()
	return (2 * r + 1) * (2 * r + 1)


## Nombre de cases autour du personnage déduites du relief (Overpass n'a pas répondu).
func provisoires() -> int:
	return _provisoires.size()


## Nombre de cases autour du personnage pas encore prêtes (en chargement ou à réessayer).
func en_chargement() -> int:
	var c := cle(lieu.x, lieu.y)
	var r := _rayon()
	var n := 0
	for dy: int in range(-r, r + 1):
		for dx: int in range(-r, r + 1):
			if _etats.get(c + Vector2i(dy, dx), ATTENTE) != PRETE:
				n += 1
	return n


func _echec(k: Vector2i, cause: String) -> void:
	erreur = cause
	var n: int = int(_essais.get(k, 0)) + 1           # échecs de suite pour cette case
	_essais[k] = n
	_echecs[k] = Time.get_ticks_msec() / 1000.0 + minf(RELANCE_MAX, RELANCE * pow(2.0, n - 1))   # 10, 20, 40, 80, 120 s
	if _provisoires.has(k):
		return                                         # déjà déduite du relief : on garde, Overpass sera redemandé
	if n >= ESSAIS_AVANT_RELIEF:
		_a_deduire[k] = true                           # Overpass n'y arrive pas : le relief en attendant (dès qu'il est là)
	if _etats.get(k, ABSENTE) == ATTENTE:
		_etats[k] = ABSENTE                            # le sol n'attend plus : il fait sans


# Assemble les cartes des cases autour du personnage (nord en haut). Case inconnue = mer permise.
func _refaire_fenetre(c: Vector2i, r: int) -> void:
	_centre = c
	_fenetre_a_refaire = false
	var n := (2 * r + 1) * PIXELS
	var image := Image.create(n, n, false, Image.FORMAT_L8)
	image.fill(Color.WHITE)
	for dy: int in range(-r, r + 1):
		for dx: int in range(-r, r + 1):
			var k := c + Vector2i(dy, dx)
			if _etats.get(k, ABSENTE) == PRETE:
				image.blit_rect(_cartes[k] as Image, Rect2i(0, 0, PIXELS, PIXELS), Vector2i((dx + r) * PIXELS, (r - dy) * PIXELS))
	if texture == null or texture.get_width() != n:
		texture = ImageTexture.create_from_image(image)
	else:
		texture.update(image)
	coin = Vector2((c.x - r) * CASE, (c.y - r) * CASE)
	etendue = (2 * r + 1) * CASE
	version += 1
