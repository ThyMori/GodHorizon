# Météo réelle : interroge Open-Meteo (temps et mer) au démarrage puis toutes les 15 minutes.
# En cas d'échec (pas de réseau, serveur muet), les dernières valeurs restent, ou une météo
# simulée par défaut. Le jeu ne plante jamais à cause du réseau.
extends Node

const ASTRO := preload("res://scripts/astro.gd")   # lieu de départ (Lannion)
const TERRAIN_REEL := preload("res://scripts/terrain_reel.gd")  # lieu où se trouve le monde (origine)
## Point en mer pour la houle près de Lannion (au large de Trébeurden) : la grille marine n'a pas de valeur sur la terre.
const LATITUDE_MER := 48.86
const LONGITUDE_MER := -3.6
## Intervalle entre deux mises à jour, en secondes.
const INTERVALLE := 900.0

var nuages := 0.4             # couverture nuageuse, 0 à 1
var pluie := 0.0              # intensité des précipitations, 0 à 1 (1 = averse violente)
var neige := false            # vrai s'il neige plutôt qu'il ne pleut
var brouillard := 0.0         # 0 = clair, 1 = brouillard épais
var vent_vitesse := 6.0       # vitesse du vent, en mètres par seconde
var vent_provenance := 270.0  # d'où vient le vent, en degrés (270 = ouest)
var temperature := 10.0       # en degrés Celsius
var houle_hauteur := 1.0      # hauteur significative de la houle, en mètres
var houle_provenance := 285.0 # d'où vient la houle, en degrés
var houle_periode := 8.0      # temps entre deux vagues, en secondes
var temps_reel := false       # vrai dès que le temps vient vraiment d'Open-Meteo
var mer_reelle := false       # vrai dès que la houle vient vraiment d'Open-Meteo

var _requete_temps := HTTPRequest.new()   # requête « temps »
var _requete_mer := HTTPRequest.new()     # requête « mer »
var _attente := 0.0                       # secondes depuis la dernière demande


func _ready() -> void:
	for r in [_requete_temps, _requete_mer]:
		r.timeout = 10.0                  # abandon après 10 secondes
		add_child(r)
	_requete_temps.request_completed.connect(_temps_recu)
	_requete_mer.request_completed.connect(_mer_recue)
	_demander()


func _process(delta: float) -> void:
	_attente += delta
	if _attente >= INTERVALLE:            # toutes les 15 minutes
		_demander()


## Le monde a changé de lieu (téléportation) : redemande tout de suite la météo.
func changer_lieu() -> void:
	_demander()


# Envoie les deux demandes (sans cookie ni identifiant, seulement des coordonnées arrondies).
func _demander() -> void:
	_attente = 0.0
	var o := TERRAIN_REEL.origine                         # lieu du monde (change avec la téléportation)
	var lieu := "latitude=%.2f&longitude=%.2f" % [o.x, o.y]
	_requete_temps.cancel_request()       # annule une demande encore en cours
	_requete_temps.request("https://api.open-meteo.com/v1/forecast?" + lieu
		+ "&current=temperature_2m,cloud_cover,precipitation,snowfall,weather_code,wind_speed_10m,wind_direction_10m,visibility"
		+ "&wind_speed_unit=ms&timezone=GMT")
	var mer := lieu                                       # ailleurs : la mer la plus proche du lieu
	if o.distance_to(Vector2(ASTRO.LATITUDE, ASTRO.LONGITUDE)) < 0.3:   # autour de Lannion
		mer = "latitude=%.2f&longitude=%.2f" % [LATITUDE_MER, LONGITUDE_MER]
	_requete_mer.cancel_request()
	_requete_mer.request("https://marine-api.open-meteo.com/v1/marine?" + mer
		+ "&current=wave_height,wave_direction,wave_period&timezone=GMT")


# Lit la partie « current » d'une réponse, ou un dictionnaire vide si elle est inutilisable.
func _lire(resultat: int, code: int, corps: PackedByteArray) -> Dictionary:
	if resultat != HTTPRequest.RESULT_SUCCESS or code != 200:   # réseau coupé ou erreur du serveur
		return {}
	var json = JSON.parse_string(corps.get_string_from_utf8())   # texte → données
	if typeof(json) != TYPE_DICTIONARY or typeof(json.get("current")) != TYPE_DICTIONARY:
		return {}
	return json["current"]


# Un nombre de la réponse, ou la valeur actuelle s'il manque (jamais cru sur parole).
func _nombre(d: Dictionary, cle: String, defaut: float) -> float:
	var v = d.get(cle)
	return float(v) if typeof(v) == TYPE_FLOAT or typeof(v) == TYPE_INT else defaut


func _temps_recu(resultat: int, code: int, _entetes: PackedStringArray, corps: PackedByteArray) -> void:
	var c := _lire(resultat, code, corps)
	if c.is_empty():
		return                                                        # on garde les valeurs actuelles
	temps_reel = true
	temperature = _nombre(c, "temperature_2m", temperature)
	nuages = clampf(_nombre(c, "cloud_cover", nuages * 100.0) / 100.0, 0.0, 1.0)
	var mm := _nombre(c, "precipitation", 0.0)                         # millimètres par heure
	pluie = sqrt(clampf(mm / 8.0, 0.0, 1.0))                           # racine : la bruine se voit aussi
	var codemeteo := int(_nombre(c, "weather_code", 0.0))              # code météo international
	neige = _nombre(c, "snowfall", 0.0) > 0.0 or (codemeteo >= 71 and codemeteo <= 77) or codemeteo == 85 or codemeteo == 86
	var visibilite := _nombre(c, "visibility", 20000.0)                # en mètres
	brouillard = pow(clampf((4000.0 - visibilite) / 4000.0, 0.0, 1.0), 2.0)  # brouillard sous environ 1 km
	if codemeteo == 45 or codemeteo == 48:                             # codes « brouillard »
		brouillard = maxf(brouillard, 0.7)
	vent_vitesse = clampf(_nombre(c, "wind_speed_10m", vent_vitesse), 0.0, 40.0)
	vent_provenance = _nombre(c, "wind_direction_10m", vent_provenance)


func _mer_recue(resultat: int, code: int, _entetes: PackedStringArray, corps: PackedByteArray) -> void:
	var c := _lire(resultat, code, corps)
	if c.is_empty():
		return
	mer_reelle = true
	houle_hauteur = clampf(_nombre(c, "wave_height", houle_hauteur), 0.0, 12.0)
	houle_provenance = _nombre(c, "wave_direction", houle_provenance)
	houle_periode = clampf(_nombre(c, "wave_period", houle_periode), 2.0, 20.0)
