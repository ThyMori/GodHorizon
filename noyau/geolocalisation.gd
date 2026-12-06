# Position réelle de l'ordinateur (1.19.0). D'abord la localisation de Windows (Wi-Fi, parfois GPS :
# quelques dizaines de mètres), demandée par PowerShell (GeoCoordinateWatcher de .NET) dans un fil,
# sans réseau ni service extérieur ; il faut que la localisation de Windows soit activée, ainsi que
# « Autoriser les applications de bureau à accéder à votre position » (Paramètres > Confidentialité et
# sécurité > Localisation). En secours, la position d'après la connexion Internet (adresse IP), demandée au
# service gratuit ipwho.is (sans compte) : à la ville près, parfois à plusieurs dizaines de kilomètres.
# Redemandée à chaque ouverture de la carte, au plus une fois par minute (un portable se déplace).
extends Node

const ADRESSE := "https://ipwho.is/?fields=success,latitude,longitude,city"   # seulement ce qui sert
const DELAI := 60.0                 # secondes au moins entre deux demandes
const ATTENTE_WINDOWS := 15         # secondes laissées à Windows pour trouver la position
# Script PowerShell : affiche « lat;lon;précision » (point décimal), ou REFUS / INCONNUE.
const SCRIPT := "Add-Type -AssemblyName System.Device; " \
	+ "$w = New-Object System.Device.Location.GeoCoordinateWatcher('High'); " \
	+ "[void]$w.TryStart($false, [TimeSpan]::FromSeconds(5)); " \
	+ "$n = 0; " \
	+ "while ($w.Permission -ne 'Denied' -and $w.Position.Location.IsUnknown -and $n -lt %d) { Start-Sleep -Milliseconds 100; $n++ }; " \
	+ "$c = $w.Position.Location; $i = [cultureinfo]::InvariantCulture; " \
	+ "if ($w.Permission -eq 'Denied') { 'REFUS' } elseif ($c.IsUnknown) { 'INCONNUE' } " \
	+ "else { $c.Latitude.ToString($i) + ';' + $c.Longitude.ToString($i) + ';' + $c.HorizontalAccuracy.ToString($i) }; " \
	+ "$w.Stop()"

var position := Vector2(NAN, NAN)   # latitude, longitude ; NAN tant qu'elle est inconnue
var precision := NAN                # rayon d'incertitude (m) ; NAN si inconnu (position d'après la connexion)
var source := ""                    # "windows", "connexion" ou "" (rien encore)
var ville := ""                     # ville indiquée par le service de la connexion
var etat_windows := ""              # ce que Windows a répondu : "", "en cours", "ok", "refus", "inconnue", "indisponible"
var _requete := HTTPRequest.new()
var _derniere := -1000.0            # instant de la dernière demande (s)
var _tache := -1                    # tâche qui interroge Windows (-1 : aucune)
var _sortie: Array = []             # ce que PowerShell a écrit


func _ready() -> void:
	_requete.timeout = 10.0
	add_child(_requete)
	_requete.request_completed.connect(_recue)


## Demande la position (au plus une fois par minute) : Windows, et la connexion en même temps (secours).
func demander() -> void:
	var maintenant := Time.get_ticks_msec() / 1000.0
	if maintenant - _derniere < DELAI:
		return
	_derniere = maintenant
	if source != "windows" and _requete.get_http_client_status() == HTTPClient.STATUS_DISCONNECTED:
		_requete.request(ADRESSE)                       # secours, tant que Windows n'a rien donné
	if OS.get_name() == "Windows" and _tache < 0:
		etat_windows = "en cours"
		_sortie = []
		_tache = WorkerThreadPool.add_task(_tache_windows.bind(_sortie))


# (Fil) Interroge la localisation de Windows par PowerShell (attend au plus ATTENTE_WINDOWS s).
func _tache_windows(sortie: Array) -> void:
	var lignes: Array = []                              # ce que la commande écrit
	var code := OS.execute("powershell.exe", ["-NoProfile", "-NonInteractive", "-ExecutionPolicy", "Bypass", "-Command", SCRIPT % (ATTENTE_WINDOWS * 10)], lignes)
	sortie.append(code)
	sortie.append("\n".join(PackedStringArray(lignes)))


func _process(_delta: float) -> void:
	if _tache < 0 or not WorkerThreadPool.is_task_completed(_tache):
		return
	WorkerThreadPool.wait_for_task_completion(_tache)
	_tache = -1
	var code: int = _sortie[0] if _sortie.size() > 0 else -1
	var texte: String = str(_sortie[1]) if _sortie.size() > 1 else ""
	var lu := lire_windows(texte)                       # [lat, lon, précision] ou [] ; sinon raison dans etat
	if code != 0 and lu.is_empty():
		etat_windows = "indisponible"                   # PowerShell absent ou en erreur
		return
	if lu.is_empty():
		etat_windows = "refus" if texte.contains("REFUS") else "inconnue"
		return
	etat_windows = "ok"
	position = Vector2(float(lu[0]), float(lu[1]))
	precision = float(lu[2])
	source = "windows"


## Logique pure : lit la réponse du script PowerShell → [latitude, longitude, précision (m)], ou [] si
## Windows n'a pas donné de position (refus, inconnue, texte inattendu).
static func lire_windows(texte: String) -> Array:
	for ligne: String in texte.split("\n"):
		var morceaux := ligne.strip_edges().split(";")
		if morceaux.size() != 3 or not morceaux[0].is_valid_float() or not morceaux[1].is_valid_float():
			continue
		var lat := morceaux[0].to_float()
		var lon := morceaux[1].to_float()
		if absf(lat) > 90.0 or absf(lon) > 180.0 or (lat == 0.0 and lon == 0.0):
			continue                                    # valeur absurde : ignorée
		var p := morceaux[2].to_float() if morceaux[2].is_valid_float() else NAN
		return [lat, lon, p]
	return []


## Texte court de l'origine de la position (carte).
func libelle() -> String:
	if source == "windows":
		return "Toi (Windows, ± %d m)" % roundi(precision) if is_finite(precision) and precision > 0.0 else "Toi (Windows)"
	var cause := ""                                     # pourquoi Windows n'a pas servi
	if etat_windows == "refus":
		cause = " ; localisation de Windows refusée"
	elif etat_windows == "inconnue":
		cause = " ; Windows n'a pas trouvé"
	elif etat_windows == "en cours":
		cause = " ; Windows cherche…"
	return ("Toi (≈ " + ville + ", d'après ta connexion" if ville != "" else "Toi (approximatif") + cause + ")"


func _recue(resultat: int, code: int, _entetes: PackedStringArray, corps: PackedByteArray) -> void:
	if resultat != HTTPRequest.RESULT_SUCCESS or code != 200 or source == "windows":
		return                                          # pas de réseau, ou Windows a déjà mieux : on ne touche à rien
	var json = JSON.parse_string(corps.get_string_from_utf8())
	if typeof(json) != TYPE_DICTIONARY or not json.get("success", false):
		return
	var lat = json.get("latitude")
	var lon = json.get("longitude")
	if typeof(lat) in [TYPE_FLOAT, TYPE_INT] and typeof(lon) in [TYPE_FLOAT, TYPE_INT]:
		position = Vector2(float(lat), float(lon))
		ville = str(json.get("city", ""))
		precision = NAN
		source = "connexion"
