# Horloge du jeu : l'heure réelle, plus un décalage de test (touche H).
extends Node

const TERRAIN_REEL := preload("res://scripts/terrain_reel.gd")  # lieu du monde (longitude : fuseau estimé)

## Décalage de test, en heures (0 = heure réelle).
var decalage_heures: int = 0


## Instant du jeu en secondes depuis le 1er janvier 1970 (UTC), décalage de test compris.
func maintenant() -> float:
	return Time.get_unix_time_from_system() + decalage_heures * 3600.0


## Écart de l'heure locale du lieu avec le temps universel, en secondes : fuseau donné par
## Open-Meteo (heure d'été comprise), sinon estimé par la longitude (15° par heure).
func ecart_local() -> int:
	var meteo = get_parent().get_node_or_null("Meteo")
	if meteo != null and meteo.fuseau_connu:
		return meteo.fuseau_secondes
	return roundi(TERRAIN_REEL.origine.y / 15.0) * 3600       # estimation en attendant la réponse


## Heure locale du lieu où se trouve le monde, sous la forme « 23 h 59 (UTC+1) ».
func heure_locale_texte() -> String:
	var ecart := ecart_local()
	var d := Time.get_datetime_dict_from_unix_time(int(maintenant()) + ecart)
	var heures := ecart / 3600.0
	var nom := "UTC" if ecart == 0 else ("UTC%+d" % int(heures) if ecart % 3600 == 0 else ("UTC%+.1f" % heures).replace(".", ","))
	var estime := "" if get_parent().get_node_or_null("Meteo") != null and get_parent().get_node("Meteo").fuseau_connu else "≈ "
	return "%s%d h %02d (%s)" % [estime, d["hour"], d["minute"], nom]


## Temps universel (TU), sous la forme « 22 h 59 TU ».
func heure_tu_texte() -> String:
	var d := Time.get_datetime_dict_from_unix_time(int(maintenant()))
	return "%d h %02d TU" % [d["hour"], d["minute"]]


func _unhandled_input(event: InputEvent) -> void:
	# H avance d'une heure, Maj + H recule d'une heure (outil de test).
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_H:
		decalage_heures += -1 if event.shift_pressed else 1
