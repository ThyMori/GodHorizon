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
var epaisseur_neige := 0.0    # neige au sol mesurée (m), donnée par Open-Meteo (0 tant qu'on ne sait pas)
var houle_hauteur := 1.0      # hauteur significative de la houle principale, en mètres
var houle_provenance := 285.0 # d'où vient la houle, en degrés
var houle_periode := 8.0      # temps entre deux vagues, en secondes
var houle2_hauteur := 0.0     # deuxième houle (une autre tempête, plus loin), 0 s'il n'y en a pas
var houle2_provenance := 250.0
var houle2_periode := 7.0
var vagues_vent_hauteur := 0.3      # mer du vent : vagues levées par le vent local
var vagues_vent_provenance := 270.0
var vagues_vent_periode := 3.5
var vagues_hauteur := 1.0     # hauteur significative de toutes les vagues ensemble (affichée)
var courant_vitesse := 0.0    # courant de surface (marée surtout), en m/s
var courant_vers := 0.0       # direction VERS laquelle va le courant, en degrés (0 = vers le nord)
var temperature_mer := NAN    # température de l'eau en surface (°C), NAN tant qu'on ne sait pas
## Niveau de la mer à cet instant (m, au-dessus du niveau moyen) : marée réelle, 0 si inconnue.
var niveau_mer := 0.0
## Plus haut niveau de la mer des 6 dernières heures (limite du sable mouillé).
var laisse := 0.0
## Vrai quand la mer monte.
var maree_montante := true
var maree_reelle := false     # vrai quand le niveau de la mer vient d'Open-Meteo
var mer_essayee := false      # vrai dès qu'Open-Meteo Marine a répondu (ou échoué) pour ce lieu
var _maree_temps := PackedFloat64Array()    # instants (temps unix) des niveaux connus, heure par heure
var _maree_niveaux := PackedFloat32Array()  # niveaux de la mer (m) à ces instants
var _mer_simple := false      # vrai : demande marine réduite (houle seule), si la complète est refusée
var _attente_maree := 0.0     # secondes avant de recalculer le niveau de la mer
var rafales := 8.0            # vitesse des rafales, en mètres par seconde
var orage := false            # vrai s'il y a de l'orage (éclairs)
## Météo de test (touche T) : 0 = réelle, 1 = pluie, 2 = neige, 3 = tempête.
var mode_test := 0
## Houle grossie pour essayer (touche G) : 1 = mer réelle.
var facteur_houle := 1.0
const FACTEURS_HOULE: Array[float] = [1.0, 1.5, 2.5, 4.0]
## Secondes restantes pendant lesquelles le ciel change vite (après la touche T).
var transition_rapide := 0.0
const NOMS_TEST := ["réelle", "pluie", "neige", "tempête"]   # noms des météos de test
var temps_reel := false       # vrai dès que le temps vient vraiment d'Open-Meteo
var mer_reelle := false       # vrai dès que la houle vient vraiment d'Open-Meteo

var _requete_temps := HTTPRequest.new()   # requête « temps »
var _requete_mer := HTTPRequest.new()     # requête « mer »
var _attente := 0.0                       # secondes depuis la dernière demande
var _simple := false                      # vrai : demande réduite (sans neige au sol ni fuseau), si la complète est refusée
## Dernier échec de la demande « temps » (affiché en bas de l'écran), "" si tout va bien.
var erreur := ""
## Dernier échec de la demande « mer », "" si tout va bien.
var erreur_mer := ""
## Instant (secondes depuis le lancement) de la dernière météo reçue, -1 tant que rien n'est arrivé.
var derniere_reponse := -1.0


func _ready() -> void:
	for r in [_requete_temps, _requete_mer]:
		r.timeout = 10.0                  # abandon après 10 secondes
		add_child(r)
	_requete_temps.request_completed.connect(_temps_recu)
	_requete_mer.request_completed.connect(_mer_recue)
	_demander()


func _process(delta: float) -> void:
	transition_rapide = maxf(0.0, transition_rapide - delta)   # le changement rapide s'arrête après quelques secondes
	_attente_maree -= delta
	if _attente_maree <= 0.0:
		_attente_maree = 1.0
		_suivre_maree()
	_attente += delta
	if _attente >= (INTERVALLE if temps_reel else 60.0):   # toutes les 15 minutes ; chaque minute tant que rien n'est arrivé
		_demander()


# T : passe à la météo de test suivante (réelle → pluie → neige → tempête → réelle).
# G : grossit la houle (×1 → ×1,5 → ×2,5 → ×4 → ×1) ; Maj + G : dans l'autre sens.
func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_G:
		var i := FACTEURS_HOULE.find(facteur_houle)
		i = (i + (FACTEURS_HOULE.size() - 1 if event.shift_pressed else 1)) % FACTEURS_HOULE.size()
		facteur_houle = FACTEURS_HOULE[i]
		return
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_T:
		mode_test = (mode_test + 1) % NOMS_TEST.size()
		transition_rapide = 5.0                       # le ciel change en quelques secondes au lieu de 20
		if mode_test == 0:
			_demander()                               # retour à la météo réelle : on la redemande
		else:
			_forcer()


# Remplace la météo réelle par celle du mode de test.
func _forcer() -> void:
	match mode_test:
		1:                                            # pluie franche
			nuages = 1.0
			pluie = 0.65
			neige = false
			brouillard = 0.1
			vent_vitesse = 7.0
			rafales = 12.0
			orage = false
			temperature = 11.0
		2:                                            # chute de neige
			nuages = 1.0
			pluie = 0.6
			neige = true
			brouillard = 0.25
			vent_vitesse = 4.0
			rafales = 7.0
			orage = false
			temperature = -1.0
		3:                                            # tempête d'ouest avec orage
			nuages = 1.0
			pluie = 0.9
			neige = false
			brouillard = 0.15
			vent_vitesse = 24.0                       # force 9 à 10 : traînées d'écume, crêtes blanches
			rafales = 34.0
			vent_provenance = 250.0
			orage = true
			temperature = 9.0
			houle_hauteur = 7.0                       # grosse houle d'ouest (tempête d'hiver en Atlantique)
			houle_periode = 13.0
			houle_provenance = 280.0
			houle2_hauteur = 2.0
			houle2_periode = 9.0
			houle2_provenance = 240.0
			vagues_vent_hauteur = 4.0
			vagues_vent_periode = 7.5
			vagues_vent_provenance = 250.0
			vagues_hauteur = 8.5


## Fuseau horaire du lieu (heure d'été comprise), donné par Open-Meteo : écart avec le temps universel.
var fuseau_secondes := 0
var fuseau_connu := false    # faux tant qu'Open-Meteo n'a pas répondu pour ce lieu (on estime alors par la longitude)


## Le monde a changé de lieu (téléportation) : redemande tout de suite la météo.
func changer_lieu() -> void:
	fuseau_connu = false                                  # l'ancien fuseau ne vaut plus ici
	_maree_temps = PackedFloat64Array()                  # la marée d'ailleurs ne vaut plus ici
	_maree_niveaux = PackedFloat32Array()
	maree_reelle = false
	mer_essayee = false
	niveau_mer = 0.0
	laisse = 0.0
	_demander()


# Envoie les deux demandes (sans cookie ni identifiant, seulement des coordonnées arrondies).
func _demander() -> void:
	_attente = 0.0
	var o := TERRAIN_REEL.origine                         # lieu du monde (change avec la téléportation)
	var lieu := "latitude=%.2f&longitude=%.2f" % [o.x, o.y]
	_demander_temps()
	var mer := lieu                                       # ailleurs : la mer la plus proche du lieu
	if o.distance_to(Vector2(ASTRO.LATITUDE, ASTRO.LONGITUDE)) < 0.3:   # autour de Lannion
		mer = "latitude=%.2f&longitude=%.2f" % [LATITUDE_MER, LONGITUDE_MER]
	_demander_mer(mer)


# Demande l'état de la mer : houles, mer du vent, courant, température de l'eau, et la marée
# (niveau de la mer heure par heure, d'hier à après-demain : la touche H peut décaler l'heure).
# Si Open-Meteo refuse la demande complète, on revient à la demande d'avant 0.40 (houle seule).
func _demander_mer(mer: String) -> void:
	_lieu_mer = mer
	var mesures := "wave_height,wave_direction,wave_period"
	var suite := "&timezone=GMT"
	if not _mer_simple:
		mesures += ",swell_wave_height,swell_wave_direction,swell_wave_period"
		mesures += ",secondary_swell_wave_height,secondary_swell_wave_direction,secondary_swell_wave_period"
		mesures += ",wind_wave_height,wind_wave_direction,wind_wave_period"
		mesures += ",ocean_current_velocity,ocean_current_direction,sea_surface_temperature"
		suite = "&hourly=sea_level_height_msl&past_days=1&forecast_days=2&timeformat=unixtime&timezone=GMT"
	_requete_mer.cancel_request()
	_requete_mer.request("https://marine-api.open-meteo.com/v1/marine?" + mer + "&current=" + mesures + suite)


var _lieu_mer := ""           # coordonnées de la dernière demande marine (pour la redemander en plus simple)


## Marée haute du lieu (m) : le plus haut niveau de la série reçue (trois jours), NAN sans série.
func haute_mer() -> float:
	if _maree_niveaux.size() < 4:
		return NAN
	var haut := -INF
	for v in _maree_niveaux:
		haut = maxf(haut, v)
	return haut


## Niveau de la mer (m) à un instant (temps unix), d'après la série heure par heure d'Open-Meteo,
## reliée par une courbe douce (la marée monte et descend en douceur). 0 si la série manque.
func niveau_a(t: float) -> float:
	var n := _maree_temps.size()
	if n < 4:
		return 0.0
	if t <= _maree_temps[0]:
		return _maree_niveaux[0]
	if t >= _maree_temps[n - 1]:
		return _maree_niveaux[n - 1]
	var i := 0
	while i < n - 2 and _maree_temps[i + 1] < t:
		i += 1                                                # heure juste avant t
	var u := (t - _maree_temps[i]) / maxf(_maree_temps[i + 1] - _maree_temps[i], 1.0)   # 0 à 1 dans l'heure
	var p0: float = _maree_niveaux[maxi(i - 1, 0)]
	var p1: float = _maree_niveaux[i]
	var p2: float = _maree_niveaux[i + 1]
	var p3: float = _maree_niveaux[mini(i + 2, n - 1)]
	# Courbe de Catmull-Rom : passe par chaque valeur horaire, sans cassure.
	return 0.5 * ((2.0 * p1) + (-p0 + p2) * u + (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * u * u + (-p0 + 3.0 * p1 - 3.0 * p2 + p3) * u * u * u)


# Recalcule le niveau de la mer, sa tendance et la laisse de haute mer (chaque seconde).
func _suivre_maree() -> void:
	var maintenant: float = get_parent().get_node("Temps").maintenant()   # heure de test comprise (touche H)
	niveau_mer = niveau_a(maintenant)
	maree_montante = niveau_a(maintenant + 600.0) > niveau_mer
	var haut := niveau_mer
	for i in range(1, 25):                                   # toutes les 15 minutes sur 6 heures
		haut = maxf(haut, niveau_a(maintenant - i * 900.0))
	laisse = haut


# Demande le temps actuel. Demande complète (neige au sol, fuseau horaire du lieu), ou réduite
# à ce qui marchait avant 0.25 si Open-Meteo a refusé la complète.
func _demander_temps() -> void:
	var o := TERRAIN_REEL.origine
	var lieu := "latitude=%.2f&longitude=%.2f" % [o.x, o.y]
	var mesures := "temperature_2m,cloud_cover,precipitation,snowfall,weather_code,wind_speed_10m,wind_direction_10m,wind_gusts_10m,visibility"
	var suite := "&wind_speed_unit=ms&timezone=GMT"
	if not _simple:
		mesures += ",snow_depth"                          # neige au sol (m)
		suite = "&wind_speed_unit=ms&timezone=auto"       # auto : la réponse donne le fuseau horaire du lieu
	_requete_temps.cancel_request()                       # annule une demande encore en cours
	var e := _requete_temps.request("https://api.open-meteo.com/v1/forecast?" + lieu + "&current=" + mesures + suite)
	if e != OK:
		erreur = "demande impossible (%d)" % e            # la demande n'a même pas pu partir


# Lit la série de la marée (niveau de la mer heure par heure) dans la réponse marine, si elle y est.
func _lire_maree(corps: PackedByteArray) -> void:
	var json = JSON.parse_string(corps.get_string_from_utf8())
	if typeof(json) != TYPE_DICTIONARY or typeof(json.get("hourly")) != TYPE_DICTIONARY:
		return
	var h: Dictionary = json["hourly"]
	var temps = h.get("time")
	var niveaux = h.get("sea_level_height_msl")
	if typeof(temps) != TYPE_ARRAY or typeof(niveaux) != TYPE_ARRAY:
		return
	var t := PackedFloat64Array()
	var v := PackedFloat32Array()
	for i in mini(temps.size(), niveaux.size()):
		var a = temps[i]
		var b = niveaux[i]
		if (typeof(a) == TYPE_INT or typeof(a) == TYPE_FLOAT) and (typeof(b) == TYPE_INT or typeof(b) == TYPE_FLOAT):
			t.append(float(a))
			v.append(clampf(float(b), -9.0, 9.0))             # valeurs manquantes (null) laissées de côté
	if t.size() >= 4:
		_maree_temps = t
		_maree_niveaux = v
		maree_reelle = true
		_suivre_maree()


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
		if resultat != HTTPRequest.RESULT_SUCCESS:
			erreur = "réseau, code %d" % resultat                    # pas de réponse (connexion, délai, certificat…)
		else:
			erreur = "Open-Meteo répond %d" % code                   # le serveur a répondu, mais pas « 200 OK »
			if code == 400 and not _simple:
				_simple = true                                        # demande refusée : on réessaie en plus simple
				_demander_temps.call_deferred()                       # juste après cette réponse
		return                                                        # on garde les valeurs actuelles
	erreur = ""
	derniere_reponse = Time.get_ticks_msec() / 1000.0                 # pour dire depuis quand on n'a plus rien reçu
	var json = JSON.parse_string(corps.get_string_from_utf8())       # réponse entière : on y lit le fuseau horaire
	var ecart = json.get("utc_offset_seconds")
	if typeof(ecart) == TYPE_FLOAT or typeof(ecart) == TYPE_INT:
		fuseau_secondes = clampi(int(ecart), -14 * 3600, 14 * 3600)  # de UTC−12 à UTC+14 sur Terre
		fuseau_connu = true
	temps_reel = true
	temperature = _nombre(c, "temperature_2m", temperature)
	epaisseur_neige = clampf(_nombre(c, "snow_depth", 0.0), 0.0, 10.0)   # neige déjà au sol (m)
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
	rafales = clampf(_nombre(c, "wind_gusts_10m", vent_vitesse), vent_vitesse, 60.0)   # jamais moins que le vent moyen
	orage = codemeteo >= 95                                            # codes 95 à 99 : orage
	if mode_test != 0:
		_forcer()                                                      # la météo de test reste prioritaire


func _mer_recue(resultat: int, code: int, _entetes: PackedStringArray, corps: PackedByteArray) -> void:
	mer_essayee = true                                        # réponse ou échec : le terrain n'attend plus
	var c := _lire(resultat, code, corps)
	if c.is_empty():
		erreur_mer = ("réseau, code %d" % resultat) if resultat != HTTPRequest.RESULT_SUCCESS else ("Open-Meteo Marine répond %d" % code)
		if code == 400 and not _mer_simple:
			_mer_simple = true                                # demande refusée : on réessaie en plus simple
			_demander_mer.call_deferred(_lieu_mer)
		return
	erreur_mer = ""
	mer_reelle = true
	# Toutes les vagues ensemble (sert aussi de houle si la décomposition manque).
	vagues_hauteur = clampf(_nombre(c, "wave_height", vagues_hauteur), 0.0, 15.0)
	var direction := _nombre(c, "wave_direction", houle_provenance)
	var periode := clampf(_nombre(c, "wave_period", houle_periode), 2.0, 20.0)
	# Houle principale (venue de loin), sinon toutes les vagues.
	houle_hauteur = clampf(_nombre(c, "swell_wave_height", vagues_hauteur), 0.0, 12.0)
	houle_provenance = _nombre(c, "swell_wave_direction", direction)
	houle_periode = clampf(_nombre(c, "swell_wave_period", periode), 3.0, 20.0)
	# Deuxième houle : absente de certains modèles (0 = pas de deuxième houle).
	houle2_hauteur = clampf(_nombre(c, "secondary_swell_wave_height", 0.0), 0.0, 8.0)
	houle2_provenance = _nombre(c, "secondary_swell_wave_direction", houle_provenance + 35.0)
	houle2_periode = clampf(_nombre(c, "secondary_swell_wave_period", houle_periode * 0.8), 3.0, 20.0)
	# Mer du vent : sinon, estimée d'après le vent local.
	vagues_vent_hauteur = clampf(_nombre(c, "wind_wave_height", 0.02 * vent_vitesse * vent_vitesse), 0.0, 10.0)
	vagues_vent_provenance = _nombre(c, "wind_wave_direction", vent_provenance)
	vagues_vent_periode = clampf(_nombre(c, "wind_wave_period", 1.5 + 0.35 * vent_vitesse), 1.5, 12.0)
	# Courant de surface : donné en km/h, vers où il va.
	courant_vitesse = clampf(_nombre(c, "ocean_current_velocity", 0.0) / 3.6, 0.0, 4.0)
	courant_vers = _nombre(c, "ocean_current_direction", courant_vers)
	temperature_mer = _nombre(c, "sea_surface_temperature", temperature_mer)
	_lire_maree(corps)
	if mode_test == 3:
		_forcer()                                                      # la houle de tempête reste prioritaire
