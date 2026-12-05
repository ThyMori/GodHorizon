# Tuiles d'altitude réelles (« Terrain Tiles » d'AWS, format Terrarium, gratuites, sans compte).
# Chaque tuile est une image PNG de 256 × 256 points dont la couleur code l'altitude.
# Téléchargées à la demande, gardées en mémoire et sur le disque (user://tuiles) : une zone
# déjà visitée remarche hors ligne. Jamais de plantage : une tuile introuvable est marquée
# « échouée » et le terrain prend alors le relief de secours (relief.gd).
# Le décodage d'une tuile (lecture du PNG + 65 536 altitudes) se fait dans un fil à part
# (WorkerThreadPool) : relire une zone déjà visitée ne fait plus d'à-coups à l'image.
extends Node

const ADRESSE := "https://s3.amazonaws.com/elevation-tiles-prod/terrarium/%d/%d/%d.png"
const SIMULTANEES := 4          # téléchargements en même temps
const DOSSIER := "user://tuiles/"
const REESSAI := 30.0           # une tuile échouée (réseau) est redemandée 30 s plus tard
const ZOOMS_PRIORITAIRES := [13, 10]   # relief proche et fond de la mer : avant les tuiles de l'horizon

enum { ABSENTE, PRETE, ECHOUEE }

var _tuiles := {}               # clé entière → PackedFloat32Array (altitudes) ou false (échec)
var _a_telecharger: Array[int] = []   # clés en attente de téléchargement
var _en_cours := {}             # HTTPRequest → clé
var _libres: Array[HTTPRequest] = []  # requêtes disponibles
var _textures := {}             # clé → image des altitudes prête pour l'écran (carte)
var _demandees := {}            # clé → vrai : en attente ou en cours (recherche rapide, au lieu de parcourir les listes)
var _echouee_a := {}            # clé → instant (s) de l'échec (pour redemander plus tard)
var _decodages := 0             # tuiles en cours de décodage dans un fil
var _finies: Array = []         # décodages terminés : [clé, altitudes, octets à garder sur le disque ou vide]
var _verrou := Mutex.new()      # protège _finies (écrit par les fils, lu par le jeu)

## Vrai = on fait comme s'il n'y avait pas d'Internet (commande de console « hors_ligne ») :
## seules les tuiles déjà gardées sur le disque servent, les autres passent au relief de secours.
var hors_ligne := false


func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(DOSSIER)          # crée le dossier de cache si besoin
	for i in SIMULTANEES:
		var r := HTTPRequest.new()
		r.timeout = 20.0                                    # abandon après 20 secondes
		add_child(r)
		r.request_completed.connect(_recue.bind(r))
		_libres.append(r)


# Clé unique d'une tuile (zoom, colonne, ligne) sous forme d'un seul nombre (plus rapide qu'un texte).
static func _cle(z: int, tx: int, ty: int) -> int:
	return (z << 48) | (tx << 24) | ty


## Position en points (pixels) dans la carte du monde entière à ce zoom (projection de Mercator, comme les cartes web).
static func pixel(z: int, lat: float, lon: float) -> Vector2:
	var n := float(1 << z) * 256.0                          # largeur du monde en points
	var r := deg_to_rad(clampf(lat, -85.0, 85.0))
	return Vector2((lon + 180.0) / 360.0 * n, (1.0 - log(tan(r) + 1.0 / cos(r)) / PI) * 0.5 * n)


## État de la tuile qui contient ce point ; la demande si elle manque.
func etat_point(z: int, lat: float, lon: float) -> int:
	var p := pixel(z, lat, lon)
	return etat(z, int(p.x) >> 8, int(p.y) >> 8)


## État d'une tuile ; la demande (disque, sinon Internet) si elle manque.
func etat(z: int, tx: int, ty: int) -> int:
	var k := _cle(z, tx, ty)
	if _tuiles.has(k):
		if _tuiles[k] is PackedFloat32Array:
			return PRETE
		if hors_ligne or Time.get_ticks_msec() / 1000.0 - float(_echouee_a.get(k, 0.0)) < REESSAI:
			return ECHOUEE
		_tuiles.erase(k)                                    # échec ancien et réseau permis : on réessaie
	if _demandees.has(k):
		return ABSENTE                                      # déjà en lecture, en attente ou en téléchargement
	var fichier := DOSSIER + "%d_%d_%d.png" % [z, tx, ty]
	if FileAccess.file_exists(fichier):                     # déjà téléchargée un autre jour : lue dans un fil
		_demandees[k] = true
		_decodages += 1
		WorkerThreadPool.add_task(_lire_disque.bind(k, fichier))
		return ABSENTE                                      # prête dans une image ou deux
	if hors_ligne:                                          # pas de réseau : échec tout de suite
		_echouer(k)
		return ECHOUEE
	_demandees[k] = true
	if z in ZOOMS_PRIORITAIRES:
		_a_telecharger.push_front(k)                        # le sol proche d'abord (le joueur l'attend)
	else:
		_a_telecharger.append(k)
	return ABSENTE


# Marque une tuile échouée (relief de secours ; redemandée après REESSAI secondes si le réseau revient).
func _echouer(k: int) -> void:
	_tuiles[k] = false
	_echouee_a[k] = Time.get_ticks_msec() / 1000.0


## Vrai si la tuile est déjà en mémoire, demandée, ou en cours de téléchargement (rien à faire).
func connue(z: int, tx: int, ty: int) -> bool:
	var k := _cle(z, tx, ty)
	return _tuiles.has(k) or _demandees.has(k)


## Image des altitudes d'une tuile (un nombre par point, en mètres) pour la carte ; null si pas prête.
func texture(z: int, tx: int, ty: int) -> Texture2D:
	var k := _cle(z, tx, ty)
	if _textures.has(k):                                    # déjà fabriquée
		return _textures[k]
	var t = _tuiles.get(k)
	if not (t is PackedFloat32Array):                       # pas encore arrivée (ou échouée)
		return null
	var image := Image.create_from_data(256, 256, false, Image.FORMAT_RF, t.to_byte_array())
	var tex := ImageTexture.create_from_image(image)        # envoyée à la carte graphique
	_textures[k] = tex
	return tex


## Vrai si la tuile qui contient ce point est en mémoire ou gardée sur le disque (utilisable hors ligne).
func gardee(z: int, lat: float, lon: float) -> bool:
	var p := pixel(z, lat, lon)
	var tx := int(p.x) >> 8
	var ty := int(p.y) >> 8
	if _tuiles.get(_cle(z, tx, ty)) is PackedFloat32Array:
		return true
	return FileAccess.file_exists(DOSSIER + "%d_%d_%d.png" % [z, tx, ty])


## Vide la mémoire des tuiles (après une téléportation) : elles restent sur le disque et seront relues
## si on revient. Sinon, après beaucoup de voyages, des centaines de Mo restaient en mémoire.
func vider_memoire() -> void:
	for k: int in _tuiles.keys():
		if _tuiles[k] is PackedFloat32Array:
			_tuiles.erase(k)
	_textures.clear()                                       # images de la carte : refaites à la demande


## Oublie les tuiles échouées pour les redemander (retour du réseau, téléportation).
func oublier_echecs() -> void:
	for k: int in _tuiles.keys():                           # copie des clés : on peut effacer en parcourant
		if not (_tuiles[k] is PackedFloat32Array):
			_tuiles.erase(k)


## Nombre de tuiles en attente ou en cours de téléchargement (affiché pendant le chargement).
func en_attente() -> int:
	return _a_telecharger.size() + _en_cours.size() + _decodages


func _process(_delta: float) -> void:
	_ranger_decodages()
	while not _libres.is_empty() and not _a_telecharger.is_empty():
		var k: int = _a_telecharger.pop_front()
		var r: HTTPRequest = _libres.pop_back()
		var z := k >> 48
		var tx := (k >> 24) & 0xFFFFFF
		var ty := k & 0xFFFFFF
		_en_cours[r] = k
		if r.request(ADRESSE % [z, tx, ty]) != OK:          # impossible de lancer la demande
			_en_cours.erase(r)
			_libres.append(r)
			_demandees.erase(k)
			_echouer(k)


func _recue(resultat: int, code: int, _entetes: PackedStringArray, corps: PackedByteArray, r: HTTPRequest) -> void:
	var k: int = _en_cours.get(r, -1)
	_en_cours.erase(r)
	_libres.append(r)
	_demandees.erase(k)
	if k < 0:
		return
	if resultat == HTTPRequest.RESULT_SUCCESS and code == 200:
		_demandees[k] = true                                # reste « demandée » pendant le décodage
		_decodages += 1
		WorkerThreadPool.add_task(_decoder_recue.bind(k, corps))   # décodée dans un fil
		return
	_echouer(k)                                             # échec : le relief de secours prendra le relais


# Dans un fil : lit une tuile gardée sur le disque et la décode.
func _lire_disque(k: int, fichier: String) -> void:
	var h := _decoder(FileAccess.get_file_as_bytes(fichier))   # vide si le fichier a disparu (purge) ou est abîmé
	_verrou.lock()
	_finies.append([k, h, PackedByteArray(), fichier])
	_verrou.unlock()


# Dans un fil : décode une tuile reçue d'Internet (gardée sur le disque ensuite, par le jeu).
func _decoder_recue(k: int, corps: PackedByteArray) -> void:
	var h := _decoder(corps)
	_verrou.lock()
	_finies.append([k, h, corps, ""])
	_verrou.unlock()


# Dans le jeu : range les tuiles décodées par les fils (mémoire, disque, échecs).
func _ranger_decodages() -> void:
	_verrou.lock()
	var lot := _finies
	_finies = []
	_verrou.unlock()
	for f: Array in lot:
		var k: int = f[0]
		var h: PackedFloat32Array = f[1]
		var corps: PackedByteArray = f[2]
		var fichier: String = f[3]
		_decodages -= 1
		_demandees.erase(k)
		if h.size() > 0:
			_tuiles[k] = h                                  # prête
			if not corps.is_empty():
				var ecrit := FileAccess.open(DOSSIER + "%d_%d_%d.png" % [k >> 48, (k >> 24) & 0xFFFFFF, k & 0xFFFFFF], FileAccess.WRITE)
				if ecrit != null:
					ecrit.store_buffer(corps)               # gardée pour la prochaine fois
		elif fichier != "":
			if FileAccess.file_exists(fichier):
				DirAccess.remove_absolute(fichier)          # fichier abîmé : jeté (re-téléchargé à la prochaine demande)
		else:
			_echouer(k)                                     # image reçue illisible


# Image Terrarium → altitudes en mètres : altitude = rouge × 256 + vert + bleu / 256 − 32 768.
# Appelée dans un fil : ne touche à rien d'autre que ses arguments.
static func _decoder(octets: PackedByteArray) -> PackedFloat32Array:
	var image := Image.new()
	if image.load_png_from_buffer(octets) != OK or image.get_width() != 256 or image.get_height() != 256:
		return PackedFloat32Array()
	image.convert(Image.FORMAT_RGB8)
	var d := image.get_data()
	var h := PackedFloat32Array()
	h.resize(65536)
	for i in 65536:
		var o := i * 3
		h[i] = d[o] * 256.0 + d[o + 1] + d[o + 2] / 256.0 - 32768.0
	return h


# Altitude d'un point de la carte du monde (coordonnées entières) ; NAN si sa tuile n'est pas prête.
func _point(z: int, gx: int, gy: int) -> float:
	var t = _tuiles.get(_cle(z, gx >> 8, gy >> 8))
	if not (t is PackedFloat32Array):
		return NAN
	return t[(gy & 255) * 256 + (gx & 255)]


## Altitude réelle (mètres) à une latitude / longitude, moyennée entre les 4 points voisins ; NAN si indisponible.
func altitude(z: int, lat: float, lon: float) -> float:
	var p := pixel(z, lat, lon) - Vector2(0.5, 0.5)         # centre des points
	var x0 := int(floor(p.x))
	var y0 := int(floor(p.y))
	var fx := p.x - x0
	var fy := p.y - y0
	var a := _point(z, x0, y0)
	var b := _point(z, x0 + 1, y0)
	var c := _point(z, x0, y0 + 1)
	var d := _point(z, x0 + 1, y0 + 1)
	if is_nan(a) or is_nan(b) or is_nan(c) or is_nan(d):
		return NAN
	return lerpf(lerpf(a, b, fx), lerpf(c, d, fx), fy)
