# État réel de la mer au lieu du personnage, partout dans le monde : Open-Meteo Marine (gratuit,
# sans compte ni clé) donne heure par heure la houle principale et secondaire, la mer du vent,
# la marée (niveau de la mer), la température de l'eau et le courant. Lu à l'heure du jeu (UTC).
# Hors ligne : la dernière série reçue est gardée (user://mer.json) ; sinon mer simulée d'après
# le vent de la météo (sans marée : elle serait fausse). Le jeu ne plante jamais à cause du réseau.
extends Node

const SERIE := preload("res://noyau/serie_horaire.gd")  # lecture des séries d'Open-Meteo

const CACHE := "user://mer.json"                       # dernière série reçue
const INTERVALLE := 900.0                              # nouvelle demande toutes les 15 minutes
const RELANCE := 60.0                                  # après un échec : nouvel essai chaque minute
const RAYON := 0.1                                     # lieu couvert par une série (≈ 10 km)
const MESURES := "wave_height,wave_direction,wave_period,swell_wave_height,swell_wave_direction,swell_wave_period,secondary_swell_wave_height,secondary_swell_wave_direction,secondary_swell_wave_period,wind_wave_height,wind_wave_direction,wind_wave_period,sea_level_height_msl,sea_surface_temperature,ocean_current_velocity,ocean_current_direction"
const MESURES_SIMPLES := "wave_height,wave_direction,wave_period,sea_level_height_msl"   # si la demande complète est refusée

## Trois systèmes de vagues : [hauteur significative (m), période (s), d'où elles viennent (degrés, 0 = nord)].
var houle := Vector3(0.8, 9.0, 270.0)                  # houle du large (tempêtes lointaines)
var houle2 := Vector3(0.0, 7.0, 240.0)                 # 2e houle (0 s'il n'y en a pas)
var mer_vent := Vector3(0.3, 3.5, 270.0)               # mer du vent : vagues levées par le vent local
var hauteur_vagues := 0.9                              # hauteur significative de toutes les vagues ensemble (m)
## Marée : niveau de la mer au-dessus du niveau moyen (m), et s'il monte.
var niveau := 0.0
var montante := true
var temperature_eau := NAN                             # °C (NAN si inconnue)
var montee := 0.0                                  # vitesse de la marée (m/h ; > 0 montante) : courant des estuaires
var courant := Vector2.ZERO                            # courant de surface vers où il va (m/s, x = est, y = sud)
## « réelle », « gardée », « simulée », « test », ou « aucune ici » (Open-Meteo Marine a bien répondu :
## pas de mer à cet endroit ; c'est une vraie réponse, pas une simulation).
var source := "simulée"
var erreur := ""                                       # dernier échec de la demande, "" si tout va bien
## Vrai si Open-Meteo Marine a bien répondu pour ce lieu, mais sans vagues (loin dans les terres,
## lac, polder…) : la mer simulée est alors l'état normal, pas un chargement en retard.
var sans_donnees := false
var hors_ligne := false                                # suit la commande « hors_ligne »
## Mer de test : "" = réelle, « calme », « forte » ou « tempete ».
var test := ""

var lieu := Vector2.ZERO                               # lieu du personnage (réglé par le monde)
var _serie: SERIE = null                               # série en cours (serie_horaire.gd)
var _recue_a := -INF                                   # instant réel de la dernière série reçue
var _attente := INF                                    # secondes depuis la dernière demande
var _requete := HTTPRequest.new()
var _en_cours := false
var _simple := false                                   # vrai : demande réduite (si la complète est refusée)
var _lieu_demande := Vector2.ZERO


func _ready() -> void:
	_requete.timeout = 15.0
	add_child(_requete)
	_requete.request_completed.connect(_recue)
	_lire_cache()


func _process(delta: float) -> void:
	_attente += delta
	var couvert := _serie != null and lieu.distance_to(_serie.lieu) < RAYON
	var vieille := Time.get_unix_time_from_system() - _recue_a > INTERVALLE
	# (lieu encore à zéro = pas encore donné par le monde : on attend, sinon série demandée pour 0 ; 0)
	if not _en_cours and not hors_ligne and lieu != Vector2.ZERO and _attente >= RELANCE and (not couvert or vieille):
		demander()
	_mettre_a_jour()


## Envoie la demande pour le lieu du personnage (la case de mer la plus proche : cell_selection=sea).
func demander() -> void:
	if hors_ligne:
		erreur = "hors ligne (essai)"
		return
	_attente = 0.0
	_en_cours = true
	_lieu_demande = lieu
	var adresse := "https://marine-api.open-meteo.com/v1/marine?latitude=%.2f&longitude=%.2f&hourly=%s&past_days=1&forecast_days=7&timeformat=unixtime&timezone=GMT&cell_selection=sea" % [lieu.x, lieu.y, MESURES_SIMPLES if _simple else MESURES]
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
		erreur = "Open-Meteo Marine répond %d" % code_http
		if code_http == 400 and not _simple:
			_simple = true                             # mesure refusée : on redemande l'essentiel
			_attente = RELANCE
		return
	var texte := corps.get_string_from_utf8()
	var s := SERIE.new()
	if not s.lire(texte, _lieu_demande, MESURES.split(",")):
		erreur = "réponse illisible"
		return
	_serie = s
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
	var s := SERIE.new()
	if s.lire(str(d.get("reponse", "")), Vector2(float(l[0]), float(l[1])), MESURES.split(",")):
		_serie = s
		_recue_a = float(d.get("recue", -INF))


# Instant du jeu (UTC), lu sur l'horloge du monde.
func _maintenant() -> float:
	var horloge := get_node_or_null("../Temps")
	if horloge == null:
		return Time.get_unix_time_from_system()
	return float(horloge.call("maintenant"))


# Lit un système de vagues dans la série : Vector3(hauteur, période, provenance) ; hauteur 0 si inconnu.
func _systeme(prefixe: String, t: float) -> Vector3:
	var h := _serie.valeur(prefixe + "height", t)
	var p := _serie.valeur(prefixe + "period", t)
	var d := _serie.proche(prefixe + "direction", t)
	if is_nan(h) or is_nan(p) or is_nan(d) or p < 0.5:
		return Vector3(0.0, 6.0, 270.0)
	return Vector3(maxf(h, 0.0), p, d)


# Recalcule l'état actuel : test, sinon série (réelle ou gardée), sinon simulation d'après le vent.
func _mettre_a_jour() -> void:
	var t := _maintenant()
	sans_donnees = false                               # recalculé plus bas
	if test != "":
		_appliquer_test()
		source = "test"
		return
	if _serie != null and lieu.distance_to(_serie.lieu) < RAYON and not is_nan(_serie.valeur("wave_height", t)):
		hauteur_vagues = maxf(_serie.valeur("wave_height", t), 0.0)
		houle = _systeme("swell_wave_", t)
		houle2 = _systeme("secondary_swell_wave_", t)
		mer_vent = _systeme("wind_wave_", t)
		if houle.x + houle2.x + mer_vent.x < 0.05:     # demande simple : un seul système, celui de l'ensemble
			houle = _systeme("wave_", t)
		var n := _serie.valeur("sea_level_height_msl", t)
		niveau = 0.0 if is_nan(n) else n
		var n2 := _serie.valeur("sea_level_height_msl", t + 600.0)   # dans 10 minutes
		montante = is_nan(n2) or n2 >= niveau
		var avant := _serie.valeur("sea_level_height_msl", t - 900.0)   # un quart d'heure avant…
		var apres := _serie.valeur("sea_level_height_msl", t + 900.0)   # …et après
		montee = 0.0 if is_nan(avant) or is_nan(apres) else (apres - avant) * 2.0   # mètres par heure
		temperature_eau = _serie.valeur("sea_surface_temperature", t)
		var v := _serie.valeur("ocean_current_velocity", t) / 3.6     # km/h → m/s
		var vers := deg_to_rad(_serie.proche("ocean_current_direction", t))   # direction VERS où il va
		courant = Vector2(sin(vers), -cos(vers)) * v if not is_nan(v) and not is_nan(vers) else Vector2.ZERO
		var fraiche := Time.get_unix_time_from_system() - _recue_a < 2.0 * INTERVALLE
		source = "réelle" if fraiche and not hors_ligne else "gardée"
		return
	_simuler()                                          # valeurs de secours (il faut bien une mer à afficher)
	# Réponse reçue pour ce lieu, à jour, mais sans aucune vague : c'est la vraie réponse (pas de mer ici).
	sans_donnees = _serie != null and lieu.distance_to(_serie.lieu) < RAYON and _serie.couvre(t)
	source = "aucune ici" if sans_donnees else "simulée"


# Mer simulée d'après le vent de la météo (mer du vent) et une houle d'ouest modérée ; pas de marée.
func _simuler() -> void:
	var meteo := get_node_or_null("../Meteo")
	var u := 6.0                                       # vent (m/s)
	var de := 270.0
	var air := 12.0
	if meteo != null:
		u = float(meteo.get("vent_vitesse"))
		de = float(meteo.get("vent_provenance"))
		air = float(meteo.get("temperature"))
	mer_vent = Vector3(clampf(0.017 * u * u, 0.05, 8.0), maxf(2.0, 0.6 * u), de)   # vagues de vent (mer pas tout à fait formée)
	houle = Vector3(0.8, 9.0, 270.0)
	houle2 = Vector3(0.0, 7.0, 240.0)
	hauteur_vagues = sqrt(mer_vent.x * mer_vent.x + houle.x * houle.x)
	niveau = 0.0
	montante = true
	montee = 0.0
	temperature_eau = maxf(-1.8, 0.5 * air + 6.0)
	courant = Vector2.ZERO


# Mers de test (commande « mer »).
func _appliquer_test() -> void:
	niveau = 0.0
	montante = true
	montee = 0.0
	temperature_eau = 14.0
	courant = Vector2.ZERO
	houle2 = Vector3(0.0, 7.0, 240.0)
	match test:
		"calme":
			houle = Vector3(0.2, 8.0, 270.0); mer_vent = Vector3(0.05, 2.0, 270.0)
		"forte":
			houle = Vector3(2.5, 11.0, 280.0); houle2 = Vector3(0.8, 8.0, 240.0); mer_vent = Vector3(1.2, 5.0, 250.0)
		_:                                             # « tempete »
			houle = Vector3(6.0, 14.0, 280.0); houle2 = Vector3(2.0, 9.0, 240.0); mer_vent = Vector3(3.5, 7.5, 250.0)
	hauteur_vagues = sqrt(houle.x * houle.x + houle2.x * houle2.x + mer_vent.x * mer_vent.x)


# Nombre à la française, une décimale.
static func _virgule(v: float) -> String:
	return ("%.1f" % v).replace(".", ",")


# Direction abrégée d'où viennent les vagues : N, NE, E, SE, S, SO, O, NO.
static func _d_ou(deg: float) -> String:
	const NOMS := ["N", "NE", "E", "SE", "S", "SO", "O", "NO"]
	return NOMS[roundi(fposmod(deg, 360.0) / 45.0) % 8]


## Détail pour la console « mer ».
func detail() -> String:
	var lignes := PackedStringArray()
	lignes.append("Mer %s : vagues %s m en tout." % [source, _virgule(hauteur_vagues)])
	for s: Array in [["houle", houle], ["2e houle", houle2], ["mer du vent", mer_vent]]:
		var v: Vector3 = s[1]
		if v.x >= 0.05:
			lignes.append("  %s : %s m, toutes les %s s, venant du %s (%d°)" % [s[0], _virgule(v.x), _virgule(v.y), _d_ou(v.z), roundi(v.z)])
	lignes.append("Marée : %s m, %s%s." % [_virgule(niveau), "montante" if montante else "descendante", "" if source in ["réelle", "gardée"] else " (inconnue : pas de marée simulée)"])
	if not is_nan(temperature_eau):
		lignes.append("Eau : %d °C ; courant %s m/s." % [roundi(temperature_eau), _virgule(courant.length())])
	if erreur != "":
		lignes.append("Réseau : " + erreur + (" (nouvel essai chaque minute)" if not hors_ligne else ""))
	return "\n".join(lignes)
