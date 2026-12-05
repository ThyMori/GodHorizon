# Horloge du jeu : l'heure réelle par défaut, qu'on peut avancer ou accélérer pour tester
# (commandes de console « temps », « vitesse », « reel »). Tout le jeu lit l'heure ici.
extends Node

const GEO := preload("res://noyau/geo.gd")          # lieux connus (la base)
const FUSEAUX := preload("res://noyau/fuseaux.gd")  # vrais fuseaux horaires, hors ligne

## Vitesse du temps : 1 = temps réel, 60 = une minute de jeu par seconde.
var vitesse := 1.0

## Latitude (x) et longitude (y) du personnage : l'heure locale affichée est celle de ce lieu.
## Réglé par le monde à chaque image ; tout le reste du jeu raisonne en temps universel (UTC).
var lieu := GEO.BASE

var _fuseau := -1                                   # numéro du fuseau du lieu (-1 = pas encore cherché)
var _lieu_fuseau := Vector2(INF, INF)               # lieu où le fuseau a été cherché
var _ancre_reelle := 0.0                            # instant réel (s depuis 1970) du dernier réglage
var _ancre_jeu := 0.0                               # instant du jeu à ce même moment


func _ready() -> void:
	revenir_au_reel()                               # au lancement : l'heure réelle


## Instant du jeu en secondes depuis le 1er janvier 1970, en temps universel (UTC).
## Le temps du jeu suit toujours le temps réel : quand on quitte le jeu, le monde continue de vivre.
func maintenant() -> float:
	return _ancre_jeu + (Time.get_unix_time_from_system() - _ancre_reelle) * vitesse


## Change la vitesse du temps sans faire sauter l'heure.
func regler_vitesse(v: float) -> void:
	_ancre_jeu = maintenant()                       # on repart de l'instant actuel du jeu…
	_ancre_reelle = Time.get_unix_time_from_system() # …et de l'instant réel actuel
	vitesse = v


## Avance (ou recule, si négatif) l'heure du jeu d'un certain nombre de secondes.
func avancer(secondes: float) -> void:
	_ancre_jeu += secondes


## Retour à l'heure réelle, à vitesse normale.
func revenir_au_reel() -> void:
	_ancre_reelle = Time.get_unix_time_from_system()
	_ancre_jeu = _ancre_reelle
	vitesse = 1.0


## Vrai si l'heure du jeu est l'heure réelle (rien d'avancé ni d'accéléré).
func est_reel() -> bool:
	return vitesse == 1.0 and absf(maintenant() - Time.get_unix_time_from_system()) < 1.0


## Écart de l'heure locale du lieu du personnage avec le temps universel, en secondes
## (vrai fuseau horaire, heure d'été comprise, au moment du jeu).
func ecart_local() -> int:
	if lieu.distance_to(_lieu_fuseau) > 0.02:       # le personnage a bougé de plus de ~2 km : on recherche
		_fuseau = FUSEAUX.numero(lieu.x, lieu.y)
		_lieu_fuseau = lieu
	return FUSEAUX.ecart_fuseau(_fuseau, lieu.y, maintenant())


## Nom du fuseau du lieu (« Europe/Paris ») et écart avec UTC (« UTC+1 »).
func fuseau_texte() -> String:
	var e := ecart_local()                          # met aussi le fuseau à jour si besoin
	var texte := "UTC%s%d" % ["+" if e >= 0 else "-", absi(e) / 3600]
	if absi(e) % 3600 != 0:
		texte += ":%02d" % (absi(e) % 3600 / 60)     # fuseaux à la demi-heure (Inde…)
	return "%s (%s)" % [FUSEAUX.nom(lieu.x, lieu.y), texte]


## Heure universelle, « 13 h 05 UTC ».
func heure_utc_texte() -> String:
	var d := Time.get_datetime_dict_from_unix_time(int(maintenant()))
	return "%d h %02d UTC" % [d["hour"], d["minute"]]


## Heure locale du lieu, « 14 h 05 ».
func heure_locale_texte() -> String:
	var d := Time.get_datetime_dict_from_unix_time(int(maintenant()) + ecart_local())
	return "%d h %02d" % [d["hour"], d["minute"]]


## Date locale du lieu, « 05/12/2026 ».
func date_locale_texte() -> String:
	var d := Time.get_datetime_dict_from_unix_time(int(maintenant()) + ecart_local())
	return "%02d/%02d/%d" % [d["day"], d["month"], d["year"]]
