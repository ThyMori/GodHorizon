# Où est la mer, où est la terre : d'après le vrai trait de côte d'OpenStreetMap (service Overpass,
# gratuit, sans compte), par cases de 0,05° (environ 5,5 km × 4 km en France) autour du personnage.
# Chaque case devient une carte terre / mer de 512 × 512 points (environ 10 m), gardée sur le disque
# (user://cotes) pour le hors ligne. Les polders et les terres sous le niveau de la mer restent au sec.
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
const SERVEURS := ["https://overpass-api.de/api/interpreter", "https://overpass.kumi.systems/api/interpreter"]
const RELANCE := 10.0                                  # après un échec : nouvel essai 10 s plus tard, puis 20, 40, 80…
const RELANCE_MAX := 120.0                             # … jamais plus de 2 minutes
const ENTRE_DEUX := 1.0                                # politesse envers Overpass : 1 s entre deux demandes
const AGENT := "User-Agent: GodHorizon (jeu personnel, Godot ; trait de cote par cases)"
const ATTENTE_RELIEF := 20.0                           # case sans côte : on attend le relief réel 20 s au plus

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
var _demandee := Vector2i(1 << 30, 0)                  # case en cours de téléchargement (aucune)
var _demandee_a := 0.0                                 # instant (s) où ce téléchargement a commencé
var _serveur := 0                                      # serveur Overpass essayé
var _centre := Vector2i(1 << 30, 0)                    # case du personnage lors de la dernière fenêtre
var _fenetre_a_refaire := true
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
	if _demandee.x != 1 << 30:
		lignes.append("Téléchargement en cours depuis %d s (une case à la fois, souvent 2 à 20 s chacune)." % int(Time.get_ticks_msec() / 1000.0 - _demandee_a))
	elif not _a_decider.is_empty():
		lignes.append("%d case(s) sans côte : on attend le relief réel pour savoir si c'est la terre ou la mer." % _a_decider.size())
	if ici >= 0:
		lignes.append("Ici : " + ("mer." if ici == 1 else "terre."))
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
	for k: Vector2i in _a_decider.keys():
		_decider(k)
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
	_etats[k] = ABSENTE if hors_ligne else ATTENTE


# Une demande à la fois, la case du personnage d'abord.
func _telecharger(c: Vector2i, r: int) -> void:
	if hors_ligne or _demandee.x != 1 << 30:
		return
	var maintenant := Time.get_ticks_msec() / 1000.0
	if maintenant - _derniere_demande < ENTRE_DEUX:
		return                                         # on laisse souffler le serveur
	var choix := Vector2i(1 << 30, 0)
	var meilleur := INF
	for dy: int in range(-r, r + 1):
		for dx: int in range(-r, r + 1):
			var k := c + Vector2i(dy, dx)
			if _etats.get(k, PRETE) == PRETE or _a_decider.has(k) or _taches.has(k):
				continue                               # déjà là, ou en cours de calcul
			if maintenant < float(_echecs.get(k, -INF)):
				continue                               # échec récent : on attend son tour
			var d := float(dy * dy + dx * dx)
			if d < meilleur:
				meilleur = d
				choix = k
	if choix.x == 1 << 30:
		return
	var rc := _rect(choix)
	var boite := "(%.4f,%.4f,%.4f,%.4f)" % [rc.position.y, rc.position.x, rc.end.y, rc.end.x]   # sud, ouest, nord, est
	var requete := "[out:json][timeout:60];way[natural=coastline]%s;out geom;" % boite
	var entetes := PackedStringArray(["Content-Type: application/x-www-form-urlencoded", AGENT])
	_derniere_demande = maintenant
	if _requete.request(SERVEURS[_serveur], entetes, HTTPClient.METHOD_POST, "data=" + requete.uri_encode()) == OK:
		_demandee = choix
		_demandee_a = Time.get_ticks_msec() / 1000.0
	else:
		_echec(choix, "demande impossible")


func _recue(resultat: int, code: int, _entetes: PackedStringArray, corps: PackedByteArray) -> void:
	var k := _demandee
	_demandee = Vector2i(1 << 30, 0)
	if resultat != HTTPRequest.RESULT_SUCCESS or code != 200:
		_serveur = (_serveur + 1) % SERVEURS.size()   # l'autre serveur la prochaine fois
		_echec(k, "pas de réseau (code %d)" % resultat if resultat != HTTPRequest.RESULT_SUCCESS else "Overpass répond %d" % code)
		return
	var texte := corps.get_string_from_utf8()
	if not reponse(k, texte):
		_serveur = (_serveur + 1) % SERVEURS.size()   # serveur occupé : l'autre la prochaine fois
		_echec(k, "réponse refusée par Overpass : " + _extrait(texte))
	else:
		_essais.erase(k)                               # réussi : on repart de zéro


## Lit la réponse d'Overpass pour une case (aussi appelée par les essais avec une réponse fabriquée).
func reponse(k: Vector2i, texte: String) -> bool:
	var json: Variant = JSON.parse_string(texte)
	if typeof(json) != TYPE_DICTIONARY:
		return false
	var d: Dictionary = json
	if str(d.get("remark", "")).contains("error") or not d.has("elements"):
		return false                                   # Overpass a manqué de temps ou de mémoire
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
	erreur = ""
	return true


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
	_cartes[k] = carte
	_etats[k] = PRETE
	carte.save_png(DOSSIER + "%s_%d_%d.png" % [VERSION, k.x, k.y])
	_fenetre_a_refaire = true
	case_prete.emit(k)


# Début lisible d'une réponse refusée (Overpass répond parfois « serveur trop occupé » en HTML).
static func _extrait(texte: String) -> String:
	var r := RegEx.create_from_string("<[^>]*>")       # retire les balises
	var propre := r.sub(texte, " ", true).strip_edges()
	propre = " ".join(propre.split(" ", false))        # espaces resserrés
	return propre.left(140) if propre != "" else "(vide)"


## Nombre de cases autour du personnage pas encore prêtes (en chargement ou à réessayer).
## Nombre de cases de la carte terre / mer voulues autour du personnage (9, ou 25 près des pôles).
func cases_autour() -> int:
	var r := _rayon()
	return (2 * r + 1) * (2 * r + 1)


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
