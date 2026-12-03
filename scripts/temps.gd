# Horloge du jeu : l'heure réelle, plus un décalage de test (touche H).
extends Node

## Décalage de test, en heures (0 = heure réelle).
var decalage_heures: int = 0


## Instant du jeu en secondes depuis le 1er janvier 1970 (UTC), décalage de test compris.
func maintenant() -> float:
	return Time.get_unix_time_from_system() + decalage_heures * 3600.0


## Heure locale de l'ordinateur sous la forme « 23 h 59 ».
func heure_locale_texte() -> String:
	var fuseau: int = Time.get_time_zone_from_system()["bias"]          # écart avec UTC, en minutes
	var d := Time.get_datetime_dict_from_unix_time(int(maintenant()) + fuseau * 60)
	return "%d h %02d" % [d["hour"], d["minute"]]


func _unhandled_input(event: InputEvent) -> void:
	# H avance d'une heure, Maj + H recule d'une heure (outil de test).
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_H:
		decalage_heures += -1 if event.shift_pressed else 1
