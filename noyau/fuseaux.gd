# Vrais fuseaux horaires du monde, sans Internet : lit donnees/fuseaux.bin (fabriqué par
# outils/preparer_fuseaux.py) et donne l'écart entre l'heure locale d'un lieu et le temps
# universel (UTC), heure d'été comprise, à n'importe quel instant de 2024 à 2050.
# Logique pure, sans nœud : tout se calcule à partir de la latitude, la longitude et l'instant UTC.
extends RefCounted

const CHEMIN := "res://donnees/fuseaux.bin"         # fichier des fuseaux

static var _octets := PackedByteArray()             # contenu du fichier, lu une seule fois
static var _largeur := 0                            # nombre de cases d'ouest en est
static var _hauteur := 0                            # nombre de cases du nord au sud
static var _pas := 0.05                             # taille d'une case, en degrés
static var _noms := PackedStringArray()             # nom de chaque fuseau (« Europe/Paris »)
static var _departs := PackedInt32Array()           # écart de départ de chaque fuseau (s)
static var _changements: Array[PackedInt64Array] = []   # par fuseau : instant, écart, instant, écart…
static var _table := 0                              # position de la table des rangées
static var _rangees := 0                            # position de la 1re rangée
static var _lu := false                             # vrai une fois le fichier lu (ou raté)


# Lit l'en-tête et les règles des fuseaux (la carte reste en octets, lue à la demande).
static func _lire() -> void:
	_lu = true
	if not FileAccess.file_exists(CHEMIN):
		push_warning("fuseaux.bin absent : heure estimée par la longitude")
		return
	_octets = FileAccess.get_file_as_bytes(CHEMIN)
	if _octets.size() < 14 or _octets.slice(0, 4).get_string_from_ascii() != "FUS1":
		_octets = PackedByteArray()                  # fichier inattendu : on fera sans
		return
	_largeur = _octets.decode_u16(4)
	_hauteur = _octets.decode_u16(6)
	_pas = _octets.decode_float(8)
	var n := _octets.decode_u16(12)                  # nombre de fuseaux
	var o := 14                                      # position de lecture
	for i in n:
		var k := _octets[o]                          # longueur du nom
		_noms.append(_octets.slice(o + 1, o + 1 + k).get_string_from_utf8())
		o += 1 + k
		_departs.append(_octets.decode_s32(o))
		var m := _octets.decode_u16(o + 4)           # nombre de changements d'heure
		o += 6
		var liste := PackedInt64Array()
		for j in m:
			liste.append(_octets.decode_s64(o))      # instant du changement (s depuis 1970, UTC)
			liste.append(_octets.decode_s32(o + 8))  # nouvel écart à partir de cet instant
			o += 12
		_changements.append(liste)
	_table = o
	_rangees = o + 4 * _hauteur


## Numéro du fuseau d'un lieu (-1 si le fichier manque).
static func numero(lat: float, lon: float) -> int:
	if not _lu:
		_lire()
	if _octets.is_empty():
		return -1
	var r := clampi(int((90.0 - lat) / _pas), 0, _hauteur - 1)              # rangée (du nord au sud)
	var c := clampi(int((fposmod(lon + 180.0, 360.0)) / _pas), 0, _largeur - 1)  # colonne (d'ouest en est)
	var p := _rangees + _octets.decode_u32(_table + 4 * r)                    # début de la rangée
	var plages := _octets.decode_u16(p)
	var fin := 0                                                              # fin de la plage en cours
	for j in plages:
		fin += _octets.decode_u16(p + 4 + 4 * j)                              # longueur de la plage
		if c < fin:
			return _octets.decode_u16(p + 2 + 4 * j)                          # fuseau de la plage
	return _octets.decode_u16(p + 2 + 4 * (plages - 1))


## Nom du fuseau d'un lieu (« Europe/Paris »), ou « estimé » sans fichier.
static func nom(lat: float, lon: float) -> String:
	var i := numero(lat, lon)
	return _noms[i] if i >= 0 else "estimé"


## Écart (en secondes) entre l'heure locale d'un lieu et l'heure UTC, à un instant UTC donné.
static func ecart(lat: float, lon: float, instant: float) -> int:
	return ecart_fuseau(numero(lat, lon), lon, instant)


## Même chose quand on connaît déjà le numéro du fuseau (lon ne sert que de secours si i = -1).
static func ecart_fuseau(i: int, lon: float, instant: float) -> int:
	if i < 0:
		return roundi(lon / 15.0) * 3600                                     # secours : 15° par heure
	var e := _departs[i]
	var liste := _changements[i]
	for j in range(0, liste.size(), 2):                                       # dernier changement déjà passé
		if liste[j] > instant:
			break
		e = int(liste[j + 1])
	return e
