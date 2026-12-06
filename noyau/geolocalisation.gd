# Position réelle de l'ordinateur (1.19.0, 1.20.1). D'abord le service de localisation de Windows, qui
# choisit lui-même la meilleure source : GPS (puce GPS / module 4G du portable), sinon Wi-Fi (bornes
# alentour), sinon antennes mobiles, sinon adresse IP. Il est interrogé par PowerShell dans un fil, sans
# service extérieur, avec l'API moderne Windows.Devices.Geolocation (Geolocator, précision « haute » = GPS
# permis), qui dit aussi QUELLE source a servi ; si elle manque, l'ancienne (GeoCoordinateWatcher).
# Il faut que la localisation de Windows soit activée, ainsi que « Autoriser les applications de bureau à
# accéder à votre position » (Paramètres > Confidentialité et sécurité > Localisation). En dernier secours,
# la position d'après la connexion Internet (adresse IP), demandée au service gratuit ipwho.is (sans compte) :
# à la ville près, parfois à plusieurs dizaines de kilomètres.
# Redemandée à chaque ouverture de la carte, au plus une fois par minute (un portable se déplace).
extends Node

const ADRESSE := "https://ipwho.is/?fields=success,latitude,longitude,city"   # seulement ce qui sert
const DELAI := 60.0                 # secondes au moins entre deux demandes
const ATTENTE_WINDOWS := 30         # secondes laissées à Windows (un GPS à froid met du temps à trouver)
# Script PowerShell : écrit « lat;lon;précision;source » (point décimal), ou REFUS / INCONNUE. %d = attente (s).
# Il est passé encodé (-EncodedCommand) : aucun souci de guillemets dans la ligne de commande.
const SCRIPT := """
$i = [cultureinfo]::InvariantCulture
try {
	Add-Type -AssemblyName System.Runtime.WindowsRuntime
	$null = [Windows.Devices.Geolocation.Geolocator, Windows.Devices.Geolocation, ContentType = WindowsRuntime]
	$m = [System.WindowsRuntimeSystemExtensions].GetMethods() | Where-Object { $_.Name -eq 'AsTask' -and $_.GetParameters().Count -eq 1 -and $_.GetParameters()[0].ParameterType.Name -eq 'IAsyncOperation`1' } | Select-Object -First 1
	$g = New-Object Windows.Devices.Geolocation.Geolocator
	$g.DesiredAccuracy = [Windows.Devices.Geolocation.PositionAccuracy]::High
	$op = $g.GetGeopositionAsync([TimeSpan]::FromSeconds(30), [TimeSpan]::FromSeconds(%d))
	$t = $m.MakeGenericMethod([Windows.Devices.Geolocation.Geoposition]).Invoke($null, @($op))
	$null = $t.Wait(%d000)
	$c = $t.Result.Coordinate
	$c.Point.Position.Latitude.ToString($i) + ';' + $c.Point.Position.Longitude.ToString($i) + ';' + $c.Accuracy.ToString($i) + ';' + $c.PositionSource
	exit 0
} catch {
	$e = $_.Exception.ToString()
	if ($e -match 'Access is denied|Accès refusé|0x80070005') { 'REFUS' ; exit 0 }
	'API moderne : ' + $_.Exception.GetBaseException().Message
}
Add-Type -AssemblyName System.Device
$w = New-Object System.Device.Location.GeoCoordinateWatcher('High')
[void]$w.TryStart($false, [TimeSpan]::FromSeconds(5))
$n = 0
while ($w.Permission -ne 'Denied' -and $w.Position.Location.IsUnknown -and $n -lt 100) { Start-Sleep -Milliseconds 100; $n++ }
$c = $w.Position.Location
if ($w.Permission -eq 'Denied') { 'REFUS' } elseif ($c.IsUnknown) { 'INCONNUE' }
else { $c.Latitude.ToString($i) + ';' + $c.Longitude.ToString($i) + ';' + $c.HorizontalAccuracy.ToString($i) + ';Ancienne' }
$w.Stop()
"""
# Sources possibles (PositionSource de Windows) → nom affiché.
const SOURCES := {"Satellite": "GPS", "WiFi": "Wi-Fi", "Cellular": "antennes mobiles", "IPAddress": "adresse IP",
	"Obfuscated": "position floutée", "Default": "Windows", "Unknown": "Windows", "Ancienne": "Windows"}

var position := Vector2(NAN, NAN)   # latitude, longitude ; NAN tant qu'elle est inconnue
var moyen := ""                     # source vue par Windows : "GPS", "Wi-Fi", "adresse IP"… ("" : inconnue)
var precision := NAN                # rayon d'incertitude (m) ; NAN si inconnu (position d'après la connexion)
var source := ""                    # "windows", "connexion" ou "" (rien encore)
var ville := ""                     # ville indiquée par le service de la connexion
var etat_windows := ""              # ce que Windows a répondu : "", "en cours", "ok", "refus", "inconnue", "indisponible"
var _requete := HTTPRequest.new()
var _derniere := -1000.0            # instant de la dernière demande (s)
var _tache := -1                    # tâche qui interroge Windows (-1 : aucune)
var _sortie: Array = []             # ce que PowerShell a écrit
var code_windows := -999            # code de sortie de PowerShell (-999 : jamais lancé), pour la commande geoloc
var brut_windows := ""              # texte brut écrit par PowerShell (erreurs comprises), pour la commande geoloc
var duree_windows := 0.0            # secondes mises par Windows pour répondre
var erreur_connexion := ""          # pourquoi ipwho.is n'a rien donné ("" : pas d'erreur connue)
var _debut_windows := 0             # instant du lancement de PowerShell (ms)


func _ready() -> void:
	_requete.timeout = 10.0
	add_child(_requete)
	_requete.request_completed.connect(_recue)


## Demande la position (au plus une fois par minute) : Windows, et la connexion en même temps (secours).
## forcer : sans attendre la minute (commande geoloc).
func demander(forcer: bool = false) -> void:
	var maintenant := Time.get_ticks_msec() / 1000.0
	if not forcer and maintenant - _derniere < DELAI:
		return
	_derniere = maintenant
	if source != "windows" and _requete.get_http_client_status() == HTTPClient.STATUS_DISCONNECTED:
		_requete.request(ADRESSE)                       # secours, tant que Windows n'a rien donné
	if OS.get_name() == "Windows" and _tache < 0:
		etat_windows = "en cours"
		_debut_windows = Time.get_ticks_msec()
		_sortie = []
		_tache = WorkerThreadPool.add_task(_tache_windows.bind(_sortie))


# (Fil) Interroge la localisation de Windows par PowerShell (attend au plus ATTENTE_WINDOWS s).
func _tache_windows(sortie: Array) -> void:
	var lignes: Array = []                              # ce que la commande écrit
	var script := SCRIPT % [ATTENTE_WINDOWS - 5, ATTENTE_WINDOWS - 3]   # Windows cherche 25 s, on l'attend 27 s
	var encode := Marshalls.raw_to_base64(script.to_utf16_buffer())   # UTF-16 en base 64, comme le veut -EncodedCommand
	var code := OS.execute("powershell.exe", ["-NoProfile", "-NonInteractive", "-ExecutionPolicy", "Bypass", "-EncodedCommand", encode], lignes, true)   # true : erreurs comprises
	sortie.append(code)
	sortie.append("\n".join(PackedStringArray(lignes)))


func _process(_delta: float) -> void:
	if _tache < 0 or not WorkerThreadPool.is_task_completed(_tache):
		return
	WorkerThreadPool.wait_for_task_completion(_tache)
	_tache = -1
	var code: int = _sortie[0] if _sortie.size() > 0 else -1
	var texte: String = str(_sortie[1]) if _sortie.size() > 1 else ""
	code_windows = code                                 # gardés pour la commande geoloc
	brut_windows = texte.strip_edges()
	duree_windows = (Time.get_ticks_msec() - _debut_windows) / 1000.0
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
	moyen = str(lu[3])
	source = "windows"


## Logique pure : lit la réponse du script PowerShell → [latitude, longitude, précision (m), moyen
## ("GPS", "Wi-Fi"… ou "" si non dit)], ou [] si Windows n'a pas donné de position (refus, inconnue, texte inattendu).
static func lire_windows(texte: String) -> Array:
	for ligne: String in texte.split("\n"):
		var morceaux := ligne.strip_edges().split(";")
		if morceaux.size() < 3 or not morceaux[0].is_valid_float() or not morceaux[1].is_valid_float():
			continue
		var lat := morceaux[0].to_float()
		var lon := morceaux[1].to_float()
		if absf(lat) > 90.0 or absf(lon) > 180.0 or (lat == 0.0 and lon == 0.0):
			continue                                    # valeur absurde : ignorée
		var p := morceaux[2].to_float() if morceaux[2].is_valid_float() else NAN
		var m := ""                                     # source vue par Windows
		if morceaux.size() >= 4:
			m = str(SOURCES.get(morceaux[3].strip_edges(), morceaux[3].strip_edges()))
		return [lat, lon, p, m]
	return []


## Texte court de l'origine de la position (carte).
func libelle() -> String:
	if source == "windows":
		var par := "Windows" if moyen == "" or moyen == "Windows" else "Windows, " + moyen   # ex. « Windows, GPS »
		return "Toi (%s, ± %d m)" % [par, roundi(precision)] if is_finite(precision) and precision > 0.0 else "Toi (" + par + ")"
	var cause := ""                                     # pourquoi Windows n'a pas servi
	if etat_windows == "refus":
		cause = " ; localisation de Windows refusée"
	elif etat_windows == "inconnue":
		cause = " ; Windows n'a pas trouvé"
	elif etat_windows == "en cours":
		cause = " ; Windows cherche…"
	return ("Toi (≈ " + ville + ", d'après ta connexion" if ville != "" else "Toi (approximatif") + cause + ")"


## Détail pour la commande geoloc : ce que Windows et la connexion ont répondu (pour trouver une panne).
func detail() -> String:
	var lignes: PackedStringArray = []
	if is_nan(position.x):
		lignes.append("Position : aucune pour l'instant")
	else:
		lignes.append("Position : %.5f ; %.5f, source %s%s" % [position.x, position.y, source + (" (" + moyen + ")" if moyen != "" else ""),
			(", ± %d m" % roundi(precision)) if is_finite(precision) else (" (≈ " + ville + ")" if ville != "" else "")])
	if OS.get_name() != "Windows":
		lignes.append("Windows : pas sur Windows (%s)" % OS.get_name())
	elif code_windows == -999:
		lignes.append("Windows : " + ("en cours (30 s au plus)…" if etat_windows == "en cours" else "jamais demandé"))
	else:
		lignes.append("Windows : %s%s, PowerShell code %d en %.1f s" % [etat_windows, " (nouvelle demande en cours)" if etat_windows == "en cours" else "", code_windows, duree_windows])
		lignes.append("Réponse brute : " + (brut_windows.left(400) if brut_windows != "" else "(rien)"))
	lignes.append("Connexion (ipwho.is) : " + (("erreur, " + erreur_connexion) if erreur_connexion != "" else ("≈ " + ville if ville != "" else "pas de réponse encore")))
	return "\n".join(lignes)


func _recue(resultat: int, code: int, _entetes: PackedStringArray, corps: PackedByteArray) -> void:
	if resultat != HTTPRequest.RESULT_SUCCESS or code != 200:
		erreur_connexion = "pas de réseau (résultat %d)" % resultat if resultat != HTTPRequest.RESULT_SUCCESS else "réponse %d" % code
		return                                          # pas de réseau : on ne touche à rien
	var json = JSON.parse_string(corps.get_string_from_utf8())
	if typeof(json) != TYPE_DICTIONARY or not json.get("success", false):
		erreur_connexion = "réponse refusée : " + corps.get_string_from_utf8().left(120)
		return
	erreur_connexion = ""
	if source == "windows":
		return                                          # Windows a déjà mieux : on garde sa position
	var lat = json.get("latitude")
	var lon = json.get("longitude")
	if typeof(lat) in [TYPE_FLOAT, TYPE_INT] and typeof(lon) in [TYPE_FLOAT, TYPE_INT]:
		position = Vector2(float(lat), float(lon))
		ville = str(json.get("city", ""))
		precision = NAN
		source = "connexion"
