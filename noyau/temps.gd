# Horloge du jeu : l'heure réelle par défaut, qu'on peut avancer ou accélérer pour tester
# (commandes de console « temps », « vitesse », « reel »). Tout le jeu lit l'heure ici.
extends Node

const GEO := preload("res://noyau/geo.gd")          # longitude du lieu, pour estimer le fuseau

## Vitesse du temps : 1 = temps réel, 60 = une minute de jeu par seconde.
var vitesse := 1.0

var _ancre_reelle := 0.0                            # instant réel (s depuis 1970) du dernier réglage
var _ancre_jeu := 0.0                               # instant du jeu à ce même moment


func _ready() -> void:
	revenir_au_reel()                               # au lancement : l'heure réelle


## Instant du jeu en secondes depuis le 1er janvier 1970 (temps universel).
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


## Écart de l'heure locale du lieu avec le temps universel, en secondes.
## En attendant la météo (jalon 2, qui donne le vrai fuseau), estimé par la longitude : 15° par heure.
func ecart_local() -> int:
	return roundi(GEO.origine.y / 15.0) * 3600


## Heure locale du lieu, « 14 h 05 » (≈ : fuseau estimé).
func heure_locale_texte() -> String:
	var d := Time.get_datetime_dict_from_unix_time(int(maintenant()) + ecart_local())
	return "≈ %d h %02d" % [d["hour"], d["minute"]]


## Date locale du lieu, « 05/12/2026 ».
func date_locale_texte() -> String:
	var d := Time.get_datetime_dict_from_unix_time(int(maintenant()) + ecart_local())
	return "%02d/%02d/%d" % [d["day"], d["month"], d["year"]]
