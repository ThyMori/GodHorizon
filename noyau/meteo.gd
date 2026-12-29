# Météo réelle au lieu du personnage, partout dans le monde : Open-Meteo (gratuit, sans compte,
# sans clé) donne heure par heure, d'hier à dans 7 jours, la température, les nuages, la pluie,
# la neige, le vent, la visibilité. Le jeu lit ces séries à l'heure du jeu (UTC), en interpolant.
# Hors ligne : la dernière série reçue est gardée sur le disque (user://meteo.json) et sert
# tant que l'heure et le lieu y entrent (jusqu'à une semaine) ; sinon, météo simulée (vraisemblable
# pour la latitude et la saison). Le jeu ne plante jamais à cause du réseau.
# Commandes de test (console) : « meteo pluie », « neige », « orage », « brouillard », « clair », « reel ».
extends Node

const NEIGE_SOL := preload("res://noyau/neige_sol.gd")  # (1.50.0) neige tombée qui tient au sol
const CACHE := "user://meteo.json"                     # dernière série reçue (texte d'Open-Meteo + lieu)
const INTERVALLE := 900.0                              # nouvelle demande toutes les 15 minutes
const RELANCE := 60.0                                  # après un échec : nouvel essai chaque minute
const RAYON := 0.1                                     # lieu couvert par une série : 0,1° (≈ 10 km) autour
const MESURES := "temperature_2m,relative_humidity_2m,precipitation,snowfall,weather_code,cloud_cover,visibility,wind_speed_10m,wind_direction_10m,wind_gusts_10m,pressure_msl"

## Valeurs actuelles (au lieu du personnage, à l'heure du jeu).
var temperature := 12.0        # °C
var humidite := 70.0           # humidité relative, %
var nuages := 0.3              # couverture nuageuse, 0 à 1
var pluie := 0.0               # précipitations, mm par heure (pluie ou neige fondue)
var neige := false             # vrai si elles tombent en neige
var code := 1                  # code météo international (WMO) : 0 ciel clair … 95 orage
var visibilite := 30000.0      # m
var vent_vitesse := 4.0        # m/s
var vent_provenance := 270.0   # d'où vient le vent, degrés (0 = nord, 90 = est)
var rafales := 7.0             # m/s
var pression := 1015.0         # hPa, au niveau de la mer
## D'où viennent les valeurs : « réelle », « gardée » (dernière série reçue, hors ligne), « simulée », « test ».
var source := "simulée"
## Dernier échec de la demande, "" si tout va bien.
var erreur := ""
## Vrai = on fait comme s'il n'y avait pas d'Internet (commande « hors_ligne ») : seule la série gardée sert.
var hors_ligne := false
## Météo de test (console) : "" = réelle, sinon « pluie », « neige », « orage », « brouillard », « clair ».
var test := ""
var _neige_test := 0.0          # (1.88.0) cm de neige d'essai (météo « neige » de la console)
var _t_prec := -1.0            # instant du jeu à l'image précédente (s)

var lieu := Vector2.ZERO       # lieu du personnage (latitude, longitude), réglé par le monde
var _serie := {}               # série en cours : {lieu: Vector2, temps: PackedFloat64Array, <mesure>: PackedFloat32Array…}
var _recue_a := -INF           # instant réel (s) de la dernière série reçue du réseau
var _attente := INF            # secondes depuis la dernière demande (INF : demander tout de suite)
var _requete := HTTPRequest.new()
var _en_cours := false         # une demande est partie et n'a pas encore répondu
var _lieu_demande := Vector2.ZERO


## (1.50.0) Épaisseur de neige au sol (cm) d'après la série des dernières heures (chutes et fonte,
## noyau/neige_sol.gd) ; en météo de test « neige » : 0,8 cm/h de jeu qui s'entassent, 0,5 cm/h qui fondent ensuite ; 0 sans série pour ce lieu.
func neige_au_sol() -> float:
	if _neige_test > 0.0 or test == "neige":
		return _neige_test                             # (1.88.0) essai : la neige s'entasse puis fond heure de jeu après heure de jeu
	if _serie.is_empty() or lieu.distance_to(_serie["lieu"]) >= RAYON or not _serie.has("snowfall") or not _serie.has("temperature_2m"):
		return 0.0                                     # pas de série pour ce lieu (simulée : seulement le climat)
	return NEIGE_SOL.epaisseur(_serie["temps"], _serie["snowfall"], _serie["temperature_2m"], _maintenant())


func _ready() -> void:
	_requete.timeout = 15.0                            # abandon après 15 secondes
	add_child(_requete)
	_requete.request_completed.connect(_recue)
	_lire_cache()


func _process(delta: float) -> void:
	_attente += delta
	var couvert := not _serie.is_empty() and lieu.distance_to(_serie["lieu"]) < RAYON
	var vieille := Time.get_unix_time_from_system() - _recue_a > INTERVALLE
	# On redemande : lieu pas couvert (téléportation, long voyage), série vieille de 15 min, ou après un échec.
	if not _en_cours and not hors_ligne and _attente >= RELANCE and (not couvert or vieille):
		demander()
	_mettre_a_jour()


## Envoie la demande pour le lieu du personnage (coordonnées arrondies à 0,01°, sans rien d'autre).
func demander() -> void:
	if hors_ligne:
		erreur = "hors ligne (essai)"
		return
	_attente = 0.0
	_en_cours = true
	_lieu_demande = lieu
	var adresse := "https://api.open-meteo.com/v1/forecast?latitude=%.2f&longitude=%.2f&hourly=%s&past_days=1&forecast_days=7&timeformat=unixtime&timezone=GMT&wind_speed_unit=ms" % [lieu.x, lieu.y, MESURES]
	_requete.cancel_request()
	if _requete.request(adresse) != OK:
		_en_cours = false
		erreur = "demande impossible"


func _recue(resultat: int, code_http: int, _entetes: PackedStringArray, corps: PackedByteArray) -> void:
	_en_cours = false
	if resultat != HTTPRequest.RESULT_SUCCESS:
		erreur = "pas de réseau (code %d)" % resultat
		return
	if code_http != 200:
		erreur = "Open-Meteo répond %d" % code_http
		return
	var texte := corps.get_string_from_utf8()
	var serie := _decoder(texte, _lieu_demande)
	if serie.is_empty():
		erreur = "réponse illisible"
		return
	_serie = serie
	_recue_a = Time.get_unix_time_from_system()
	erreur = ""
	var f := FileAccess.open(CACHE, FileAccess.WRITE)  # gardée pour jouer hors ligne
	if f != null:
		f.store_string(JSON.stringify({"lieu": [_lieu_demande.x, _lieu_demande.y], "recue": _recue_a, "reponse": texte}))


# Relit la dernière série gardée sur le disque.
func _lire_cache() -> void:
	if not FileAccess.file_exists(CACHE):
		return
	var donnees: Variant = JSON.parse_string(FileAccess.get_file_as_string(CACHE))
	if typeof(donnees) != TYPE_DICTIONARY:
		return
	var d: Dictionary = donnees
	var l: Array = d.get("lieu", [0.0, 0.0])
	_serie = _decoder(str(d.get("reponse", "")), Vector2(float(l[0]), float(l[1])))
	_recue_a = float(d.get("recue", -INF))


# Transforme le texte d'Open-Meteo en série : instants et valeurs heure par heure.
static func _decoder(texte: String, ou: Vector2) -> Dictionary:
	var json: Variant = JSON.parse_string(texte)
	if typeof(json) != TYPE_DICTIONARY or typeof(json.get("hourly")) != TYPE_DICTIONARY:
		return {}
	var h: Dictionary = json["hourly"]
	var temps := PackedFloat64Array()
	for t: Variant in h.get("time", []):
		temps.append(float(t))
	if temps.size() < 2:
		return {}
	var serie := {"lieu": ou, "temps": temps}
	for nom: String in MESURES.split(","):
		var valeurs := PackedFloat32Array()
		for v: Variant in h.get(nom, []):
			valeurs.append(NAN if v == null else float(v))   # valeur manquante : NAN
		if valeurs.size() != temps.size():
			return {}
		serie[nom] = valeurs
	return serie


# Valeur d'une mesure à l'instant t, entre les deux heures qui l'encadrent ; NAN si hors de la série.
func _valeur(nom: String, t: float) -> float:
	var temps: PackedFloat64Array = _serie["temps"]
	var valeurs: PackedFloat32Array = _serie[nom]
	if t < temps[0] or t > temps[temps.size() - 1]:
		return NAN
	var i := clampi(temps.bsearch(t) - 1, 0, temps.size() - 2)   # heure juste avant t
	var a := valeurs[i]
	var b := valeurs[i + 1]
	if is_nan(a) or is_nan(b):
		return b if is_nan(a) else a
	return lerpf(a, b, (t - temps[i]) / (temps[i + 1] - temps[i]))


# Recalcule les valeurs actuelles : test, sinon série (réelle ou gardée), sinon simulation.
func _mettre_a_jour() -> void:
	var t := _maintenant()
	if _t_prec >= 0.0:                                 # (1.88.0) neige d'essai : s'entasse sous « meteo neige », fond ensuite
		var heures := clampf(t - _t_prec, 0.0, 3600.0) / 3600.0
		if heures > 0.0 and (test == "neige" or _neige_test > 0.0):
			_neige_test = NEIGE_SOL.neige_d_essai(_neige_test, test == "neige", heures)
	_t_prec = t
	if test != "":
		_appliquer_test()
		source = "test"
		return
	if not _serie.is_empty() and lieu.distance_to(_serie["lieu"]) < RAYON and not is_nan(_valeur("temperature_2m", t)):
		temperature = _valeur("temperature_2m", t)
		humidite = _valeur("relative_humidity_2m", t)
		nuages = clampf(_valeur("cloud_cover", t) / 100.0, 0.0, 1.0)
		pluie = maxf(_valeur("precipitation", t), 0.0)
		neige = _valeur("snowfall", t) > 0.0 or (pluie > 0.0 and temperature < 0.5)
		code = int(_valeur_proche("weather_code", t))
		visibilite = _valeur("visibility", t) if not is_nan(_valeur("visibility", t)) else 30000.0
		vent_vitesse = _valeur("wind_speed_10m", t)
		vent_provenance = _angle_proche("wind_direction_10m", t)
		rafales = _valeur("wind_gusts_10m", t)
		pression = _valeur("pressure_msl", t)
		var fraiche := Time.get_unix_time_from_system() - _recue_a < 2.0 * INTERVALLE
		source = "réelle" if fraiche and not hors_ligne else "gardée"
		return
	_simuler(t)
	source = "simulée"


# Valeur de l'heure la plus proche (pour les codes, qu'on ne mélange pas).
func _valeur_proche(nom: String, t: float) -> float:
	var temps: PackedFloat64Array = _serie["temps"]
	var valeurs: PackedFloat32Array = _serie[nom]
	var i := clampi(temps.bsearch(t + 1800.0) - 1, 0, temps.size() - 1)
	return 0.0 if is_nan(valeurs[i]) else valeurs[i]


# Direction du vent de l'heure la plus proche (un angle ne s'interpole pas simplement : 350° → 10°).
func _angle_proche(nom: String, t: float) -> float:
	return _valeur_proche(nom, t)


# Instant du jeu (UTC) : lu sur l'horloge du monde si elle existe (le temps de test compte).
func _maintenant() -> float:
	var horloge := get_node_or_null("../Temps")
	if horloge == null:
		return Time.get_unix_time_from_system()
	return float(horloge.call("maintenant"))


# Météo simulée : vraisemblable pour la latitude, la saison et l'heure, changeante d'un jour à l'autre.
func _simuler(t: float) -> void:
	var jour := t / 86400.0                                   # jours depuis 1970
	var saison := cos(TAU * (jour - 196.0) / 365.25)           # +1 vers le 15 juillet, -1 vers le 15 janvier
	if lieu.x < 0.0:
		saison = -saison                                      # hémisphère sud : saisons inversées
	var lat := absf(lieu.x)
	var moyenne := 27.0 - 0.0075 * lat * lat                  # ≈ 27 °C à l'équateur, 12 °C à 45°, -20 °C au pôle
	var ecart := 0.13 * lat                                   # écart été / hiver plus grand loin de l'équateur
	var heure := fposmod(t / 3600.0 + lieu.y / 15.0, 24.0)    # heure solaire
	var journee := -cos(TAU * (heure - 3.0) / 24.0) * 4.0     # plus froid vers 3 h, plus chaud vers 15 h
	var temps_lent := _bruit(jour / 2.5)                      # situations de quelques jours (0 à 1)
	temperature = moyenne + ecart * saison + journee + (temps_lent - 0.5) * 8.0
	nuages = clampf(_bruit(jour / 1.3 + 17.0) * 1.3 - 0.1, 0.0, 1.0)
	pluie = maxf(0.0, (nuages - 0.8) * 10.0 * _bruit(jour * 3.0 + 5.0))
	neige = pluie > 0.0 and temperature < 0.5
	code = (73 if neige else 63) if pluie > 0.5 else ((71 if neige else 61) if pluie > 0.0 else (3 if nuages > 0.85 else (2 if nuages > 0.4 else 0)))
	humidite = 55.0 + 40.0 * nuages
	visibilite = 30000.0 if pluie <= 0.0 else 8000.0
	vent_vitesse = 2.0 + 9.0 * _bruit(jour / 1.7 + 41.0)
	rafales = vent_vitesse * 1.6
	vent_provenance = fposmod(240.0 + 160.0 * (_bruit(jour / 4.0 + 3.0) - 0.5), 360.0)
	pression = 1013.0 + 25.0 * (0.5 - nuages)


# Bruit doux à une dimension (0 à 1) : valeurs au hasard aux entiers, reliées en douceur.
static func _bruit(x: float) -> float:
	var i := floorf(x)
	var f := x - i
	f = f * f * (3.0 - 2.0 * f)
	var a := fposmod(sin(i * 12.9898) * 43758.5453, 1.0)
	var b := fposmod(sin((i + 1.0) * 12.9898) * 43758.5453, 1.0)
	return lerpf(a, b, f)


# Météos de test (commande « meteo »).
func _appliquer_test() -> void:
	temperature = 11.0
	humidite = 90.0
	vent_provenance = 250.0
	pression = 1000.0
	visibilite = 30000.0
	neige = false
	match test:
		"pluie":
			nuages = 1.0; pluie = 4.0; code = 63; visibilite = 6000.0; vent_vitesse = 7.0; rafales = 12.0
		"neige":
			nuages = 1.0; pluie = 2.0; neige = true; code = 73; temperature = -2.0; visibilite = 3000.0; vent_vitesse = 3.0; rafales = 6.0
		"orage":
			nuages = 1.0; pluie = 12.0; code = 95; visibilite = 4000.0; vent_vitesse = 18.0; rafales = 30.0; pression = 985.0
		"brouillard":
			nuages = 0.9; pluie = 0.0; code = 45; visibilite = 300.0; vent_vitesse = 1.0; rafales = 2.0; humidite = 100.0
		_:                                                    # « clair »
			nuages = 0.0; pluie = 0.0; code = 0; temperature = 18.0; humidite = 50.0; vent_vitesse = 2.0; rafales = 4.0; pression = 1025.0


## Vrai s'il y a de l'orage (codes 95 à 99).
func orage() -> bool:
	return code >= 95


## Nom du temps qu'il fait, d'après le code météo international.
func nom_temps() -> String:
	return nom_du_code(code, nuages)


## (1.98.0) Même chose pour un code et une couverture nuageuse donnés (prévisions).
static func nom_du_code(c: int, nuag: float) -> String:
	if c >= 95:
		return "orage"
	if c >= 85:
		return "averses de neige"
	if c >= 80:
		return "averses"
	if c >= 71:
		return "neige"
	if c >= 66:
		return "pluie verglaçante"
	if c >= 61:
		return "pluie"
	if c >= 51:
		return "bruine"
	if c >= 45:
		return "brouillard"
	if nuag > 0.85:
		return "couvert"
	if nuag > 0.5:
		return "nuageux"
	if nuag > 0.15:
		return "éclaircies"
	return "ciel clair"


## (1.98.0) Prévisions de la série reçue (météo réelle ou gardée) : une ligne toutes les `pas_h` heures, `n` lignes,
## à partir de maintenant. Chaque ligne : {t, temperature, pluie, vent, rafales, provenance, nuages, pression, code}.
## Vide s'il n'y a pas de série pour ce lieu (météo simulée, test ou hors ligne sans cache).
func previsions(n: int, pas_h: float) -> Array[Dictionary]:
	var res: Array[Dictionary] = []
	if test != "" or _serie.is_empty() or lieu.distance_to(_serie["lieu"]) >= RAYON:
		return res
	var t0 := _maintenant()
	for k in n:
		var t := t0 + float(k) * pas_h * 3600.0
		var temp := _valeur("temperature_2m", t)
		if is_nan(temp):
			break                                          # au-delà de la série
		res.append({"t": t, "temperature": temp, "pluie": maxf(_valeur("precipitation", t), 0.0),
				"vent": _valeur("wind_speed_10m", t), "rafales": _valeur("wind_gusts_10m", t),
				"provenance": _valeur_proche("wind_direction_10m", t), "nuages": clampf(_valeur("cloud_cover", t) / 100.0, 0.0, 1.0),
				"pression": _valeur("pressure_msl", t), "code": int(_valeur_proche("weather_code", t))})
	return res


## (1.98.0) Direction abrégée d'où vient le vent (N, NE…), utilisable de l'extérieur.
static func direction_abregee(deg: float) -> String:
	return _d_ou(deg)


## Ligne courte pour l'écran : « 12 °C · pluie 0,4 mm/h · vent SO 25 km/h · météo réelle ».
func texte() -> String:
	var t := "%d °C · %s" % [roundi(temperature), nom_temps()]
	if pluie > 0.05:
		t += (" %s mm/h" % _virgule(pluie))
	t += " · vent %s %d km/h" % [_d_ou(vent_provenance), roundi(vent_vitesse * 3.6)]
	if rafales > vent_vitesse * 1.3 and rafales * 3.6 > 30.0:
		t += " (rafales %d)" % roundi(rafales * 3.6)
	return t + " · météo " + source


# Nombre à la française, une décimale.
static func _virgule(v: float) -> String:
	return ("%.1f" % v).replace(".", ",")


# Direction abrégée d'où vient le vent : N, NE, E, SE, S, SO, O, NO.
static func _d_ou(deg: float) -> String:
	const NOMS := ["N", "NE", "E", "SE", "S", "SO", "O", "NO"]
	return NOMS[roundi(fposmod(deg, 360.0) / 45.0) % 8]


## Détail pour la console « meteo ».
func detail() -> String:
	var lignes := PackedStringArray()
	lignes.append(texte())
	lignes.append("Nuages %d %%, humidité %d %%, visibilité %s km, pression %d hPa, vent venant du %s (%d°)." % [roundi(nuages * 100.0), roundi(humidite), _virgule(visibilite / 1000.0), roundi(pression), _d_ou(vent_provenance), roundi(vent_provenance)])
	if _recue_a > 0.0:
		lignes.append("Dernière météo reçue il y a %d min (pour %s)." % [roundi((Time.get_unix_time_from_system() - _recue_a) / 60.0), ("%.2f ; %.2f" % [_serie["lieu"].x, _serie["lieu"].y]).replace(".", ",") if not _serie.is_empty() else "?"])
	if erreur != "":
		lignes.append("Réseau : " + erreur + (" (nouvel essai chaque minute)" if not hors_ligne else ""))
	return "\n".join(lignes)
