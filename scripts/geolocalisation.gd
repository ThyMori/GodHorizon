# Position réelle approximative de l'ordinateur, d'après sa connexion Internet (adresse IP),
# demandée une fois au service gratuit ipwho.is (sans compte). Sur un ordinateur de bureau,
# Godot n'a pas accès au GPS : la précision est celle de la ville du fournisseur d'accès,
# souvent à quelques kilomètres, parfois à plusieurs dizaines.
extends Node

const ADRESSE := "https://ipwho.is/?fields=success,latitude,longitude,city"   # seulement ce qui sert

var position := Vector2(NAN, NAN)   # latitude, longitude ; NAN tant qu'elle est inconnue
var ville := ""                     # ville indiquée par le service
var _requete := HTTPRequest.new()
var _demandee := false


func _ready() -> void:
	_requete.timeout = 10.0
	add_child(_requete)
	_requete.request_completed.connect(_recue)


## Demande la position (une seule fois par partie).
func demander() -> void:
	if _demandee:
		return
	_demandee = true
	_requete.request(ADRESSE)


func _recue(resultat: int, code: int, _entetes: PackedStringArray, corps: PackedByteArray) -> void:
	if resultat != HTTPRequest.RESULT_SUCCESS or code != 200:
		return                                          # pas de réseau : pas de position, sans plantage
	var json = JSON.parse_string(corps.get_string_from_utf8())
	if typeof(json) != TYPE_DICTIONARY or not json.get("success", false):
		return
	var lat = json.get("latitude")
	var lon = json.get("longitude")
	if typeof(lat) in [TYPE_FLOAT, TYPE_INT] and typeof(lon) in [TYPE_FLOAT, TYPE_INT]:
		position = Vector2(float(lat), float(lon))
		ville = str(json.get("city", ""))
