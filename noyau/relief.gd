# Relief réel de la Terre en basse résolution (grille de 10 minutes d'arc, environ 18 km par case).
# Lit donnees/relief.bin (fabriqué par outils/convertir_relief.py à partir des données de ThyHorizon)
# et répond à « quelle altitude réelle à cette latitude / longitude ? ». Logique pure, sans nœud.
extends RefCounted

var largeur := 0        # nombre de colonnes (360° de longitude)
var hauteur := 0        # nombre de lignes (180° de latitude, du nord au sud)
var metres_par_unite := 1
var _donnees := PackedByteArray()   # altitudes (int16) puis rugosités (uint16)
var _debut_rugosite := 0            # position (en octets) des rugosités dans _donnees
var _case_deg := 1.0                # taille d'une case en degrés


## Charge le fichier ; renvoie false (sans planter) s'il est absent ou illisible.
func charger(chemin: String) -> bool:
	var f := FileAccess.open(chemin, FileAccess.READ)
	if f == null:
		return false
	var tout := f.get_buffer(f.get_length())                   # tout le fichier en mémoire
	if tout.size() < 16 or tout.slice(0, 4).get_string_from_ascii() != "GHRL":
		return false
	largeur = tout.decode_u16(4)
	hauteur = tout.decode_u16(6)
	metres_par_unite = tout.decode_u16(8)
	var n := largeur * hauteur                                  # nombre de cases
	_donnees = tout.slice(16).decompress(n * 4, FileAccess.COMPRESSION_DEFLATE)  # décompression (zlib)
	if _donnees.size() != n * 4:
		return false
	_debut_rugosite = n * 2
	_case_deg = 360.0 / largeur
	return true


# Altitude (en unités) d'une case ; la longitude se referme sur elle-même, la latitude est bornée.
func _case(j: int, i: int) -> float:
	j = clampi(j, 0, hauteur - 1)
	i = posmod(i, largeur)
	return _donnees.decode_s16((j * largeur + i) * 2)


# Interpolation cubique de Catmull-Rom entre p1 et p2 (t de 0 à 1) : courbe douce sans cassure.
static func _cubique(p0: float, p1: float, p2: float, p3: float, t: float) -> float:
	return p1 + 0.5 * t * (p2 - p0 + t * (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3 + t * (3.0 * (p1 - p2) + p3 - p0)))


## Altitude réelle lissée (mètres, négative en mer) à une latitude / longitude (degrés).
func altitude(lat: float, lon: float) -> float:
	var ligne := clampf((90.0 - lat) / _case_deg, 0.0, hauteur - 1)   # 0 au pôle nord
	var colonne := fposmod(lon / _case_deg, largeur)                   # 0 à la longitude 0°
	var j := int(floor(ligne))
	var i := int(floor(colonne))
	var ty := ligne - j
	var tx := colonne - i
	var l0 := _cubique(_case(j - 1, i - 1), _case(j - 1, i), _case(j - 1, i + 1), _case(j - 1, i + 2), tx)
	var l1 := _cubique(_case(j, i - 1), _case(j, i), _case(j, i + 1), _case(j, i + 2), tx)
	var l2 := _cubique(_case(j + 1, i - 1), _case(j + 1, i), _case(j + 1, i + 1), _case(j + 1, i + 2), tx)
	var l3 := _cubique(_case(j + 2, i - 1), _case(j + 2, i), _case(j + 2, i + 1), _case(j + 2, i + 2), tx)
	return _cubique(l0, l1, l2, l3, ty) * metres_par_unite


# Rugosité (mètres) d'une case.
func _rug(j: int, i: int) -> float:
	j = clampi(j, 0, hauteur - 1)
	i = posmod(i, largeur)
	return _donnees.decode_u16(_debut_rugosite + (j * largeur + i) * 2)


## Rugosité réelle (mètres) : écart d'altitude autour d'ici. Plat ≈ 0, montagne ≈ 1 000 et plus.
func rugosite(lat: float, lon: float) -> float:
	var ligne := clampf((90.0 - lat) / _case_deg, 0.0, hauteur - 1)
	var colonne := fposmod(lon / _case_deg, largeur)
	var j := int(floor(ligne))
	var i := int(floor(colonne))
	var ty := ligne - j
	var tx := colonne - i
	var haut := lerpf(_rug(j, i), _rug(j, i + 1), tx)          # interpolation entre 4 cases
	var bas := lerpf(_rug(j + 1, i), _rug(j + 1, i + 1), tx)
	return lerpf(haut, bas, ty)
