# Plaques de numéro (1.48.0) : à côté de la porte de chaque bâtiment qui a un numéro dans OpenStreetMap
# (couche « housenumber », lue par noyau/adresses.gd), une petite plaque bleue à chiffres blancs, comme en
# France. Seulement sur les bâtiments à porte (monde/batiments.gd), à moins de PROFIL « plaques » du joueur.
# Revu deux fois par seconde ; tout est refait quand les bâtiments changent ou après une téléportation.
extends Node3D

const GEO := preload("res://noyau/geo.gd")                # latitude / longitude ↔ mètres
const PROFIL := preload("res://noyau/profil.gd")          # distance des plaques
const CHARTE := preload("res://interface/charte.gd")      # couleurs de la plaque, police
const PLAN := preload("res://monde/plan_interieur.gd")    # normales des murs (côté dehors)
const ADRESSES := preload("res://noyau/adresses.gd")      # numéros dans un contour (logique pure)

const HAUTEUR := 1.8                                      # hauteur de la plaque au-dessus du plancher (m)
const A_COTE := 0.35                                      # écart entre le bord de la porte et la plaque (m)

## Faux : plaques cachées (commande « plaques non »).
var active := true

var _batiments: Node3D                                    # bâtiments (portes)
var _adresses: Node                                       # numéros (tuiles OSM)
var _joueur: Node3D                                       # le personnage
var _plaques := {}                                        # clé du bâtiment → plaque (Node3D), ou null (pas de numéro)
var _version := -1                                        # version des bâtiments lors du dernier passage
var _origine := Vector2.INF                               # origine du monde lors du dernier passage
var _attente := 0.0                                       # secondes avant le prochain passage
var _materiau := StandardMaterial3D.new()                 # fond de la plaque


func _ready() -> void:
	_batiments = get_parent().get_node("Batiments")
	_adresses = get_parent().get_node("Adresses")
	_joueur = get_parent().get_node("Joueur")
	_materiau.albedo_color = CHARTE.PLAQUE_FOND           # bleu des plaques de rue
	get_parent().get_node("Interface/Console").ajouter("plaques",
		"plaques : numéros posés près des portes ; plaques non / oui : les cacher / les montrer", _cmd_plaques)


func _process(delta: float) -> void:
	_attente -= delta
	if _attente > 0.0:
		return
	_attente = 0.5                                        # deux fois par seconde suffit
	if int(_batiments.version) != _version or GEO.origine != _origine:
		_tout_retirer()                                   # bâtiments refaits ou téléportation : numéros des clés changés
		_version = int(_batiments.version)
		_origine = GEO.origine
	if not active or _joueur.get("gele"):
		return
	var portee := PROFIL.valeur("plaques")
	var ici := Vector2(_joueur.global_position.x, _joueur.global_position.z)
	var proches: Array = _batiments.avec_porte_pres(ici, portee)   # [clé, description] des bâtiments à porte
	var vus := {}
	var numeros: Array = []                               # numéros autour, en mètres du monde (calculés une fois)
	var lus := false
	for b: Array in proches:
		var cle := str(b[0])
		vus[cle] = true
		if _plaques.has(cle):
			continue                                      # déjà traité
		if not lus:
			numeros = _numeros_autour(ici, portee + 60.0)
			lus = true
		var d: Dictionary = b[1]
		var textes := ADRESSES.numeros_dans(numeros, d["points"] as PackedVector2Array)
		_plaques[cle] = null if textes.is_empty() else _poser(d, " - ".join(textes))
		if textes.is_empty() and numeros.is_empty():
			_plaques.erase(cle)                           # tuiles pas encore lues : on réessaiera
	for cle: String in _plaques.keys():                   # bâtiments trop loin : plaque retirée
		if not vus.has(cle):
			if _plaques[cle] != null:
				(_plaques[cle] as Node3D).queue_free()
			_plaques.erase(cle)


# Numéros à moins de « r » mètres, en mètres du monde : [[texte, Vector2 (x, z)]…].
func _numeros_autour(ici: Vector2, r: float) -> Array:
	var ll := GEO.lat_lon(ici.x, ici.y)
	var d: Dictionary = _adresses.autour(ll, r)
	var liste: Array = []
	for n: Array in d["numeros"]:
		var p: Vector2 = n[1]
		var xz := GEO.xz(p.x, p.y)                        # position dans le monde actuel
		if xz.distance_to(ici) <= r:
			liste.append([str(n[0]), xz])
	return liste


# Une plaque bleue sur le mur de la porte, à droite de la porte vue de dehors.
func _poser(d: Dictionary, texte: String) -> Node3D:
	var points: PackedVector2Array = d["points"]
	var porte: int = d["porte"]
	var bords: PackedVector2Array = d["bords"]
	var n: Vector2 = PLAN.normales_dehors(points)[porte]  # vers dehors
	var sens := (bords[1] - bords[0]).normalized()        # le long du mur
	var cote := bords[1] if sens.dot(Vector2(-n.y, n.x)) < 0.0 else bords[0]   # bord à droite en regardant la porte
	var p := cote + (cote - (bords[0] + bords[1]) * 0.5).normalized() * A_COTE + n * 0.03   # sur le mur, un peu devant
	var plaque := Node3D.new()
	plaque.position = Vector3(p.x, float(d["plancher"]) + HAUTEUR, p.y)
	plaque.rotation.y = atan2(n.x, n.y)                   # sa face (+z) regarde dehors
	var largeur := 0.16 + 0.12 * texte.length()           # plus large pour un long numéro
	var fond := MeshInstance3D.new()
	var boite := BoxMesh.new()
	boite.size = Vector3(largeur, 0.26, 0.02)             # plaque de 26 cm de haut (plus grande qu'en vrai : lisible)
	boite.material = _materiau
	fond.mesh = boite
	fond.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	plaque.add_child(fond)
	var chiffres := Label3D.new()
	chiffres.text = texte
	chiffres.font = CHARTE.texte_moyen()
	chiffres.font_size = 64
	chiffres.pixel_size = 0.0032                          # chiffres d'environ 15 cm
	chiffres.modulate = CHARTE.PLAQUE_TEXTE               # chiffres blancs
	chiffres.outline_size = 0
	chiffres.position.z = 0.012                           # juste devant la plaque
	chiffres.double_sided = false
	plaque.add_child(chiffres)
	add_child(plaque)
	return plaque


# Retire toutes les plaques.
func _tout_retirer() -> void:
	for cle: String in _plaques.keys():
		if _plaques[cle] != null:
			(_plaques[cle] as Node3D).queue_free()
	_plaques.clear()


# « plaques », « plaques non », « plaques oui ».
func _cmd_plaques(mots: PackedStringArray) -> String:
	if not mots.is_empty() and (mots[0] == "non" or mots[0] == "oui"):
		active = mots[0] == "oui"
		_tout_retirer()
		return "Plaques " + ("montrées." if active else "cachées.")
	var posees := 0
	for cle: String in _plaques.keys():
		posees += 1 if _plaques[cle] != null else 0
	return "Plaques de numéro : %d posées (bâtiments à porte à moins de %d m) ; %d bâtiments sans numéro OSM." % [
		posees, roundi(PROFIL.valeur("plaques")), _plaques.size() - posees]
