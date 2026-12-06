# Passage entre latitude / longitude et mètres du monde. Logique pure, sans nœud.
# Repère : x = est, z = sud (le nord est vers -z), y = altitude ; un mètre = une unité.
# Le point x = 0, z = 0 du monde est « l'origine » : la base au départ, puis le lieu
# de chaque téléportation (on ne s'éloigne jamais à des centaines de km du 0, où les
# nombres à virgule perdent leur précision).
extends RefCounted

const METRES_PAR_DEGRE := 111320.0                 # longueur d'un degré de latitude
const BASE := Vector2(44.7636, -0.6389)            # la base du joueur : Canéjan (Gironde), latitude, longitude

## Lieux connus pour la commande de console « tp » (nom sans accent → latitude, longitude).
const LIEUX := {
	"base": BASE,                                  # Canéjan
	"canejan": BASE,
	"lannion": Vector2(48.7326, -3.4566),
	"ploumanach": Vector2(48.8305, -3.4895),
	"arcachon": Vector2(44.6586, -1.1689),
	"bordeaux": Vector2(44.8378, -0.5792),
	"chamonix": Vector2(45.9237, 6.8694),
}

## Latitude (x) et longitude (y), en degrés, du point x = 0, z = 0 du monde.
static var origine := BASE


## Latitude (x) et longitude (y), en degrés, d'un point du monde.
static func lat_lon(x: float, z: float) -> Vector2:
	var lat := origine.x - z / METRES_PAR_DEGRE                                 # vers le sud, la latitude baisse
	var cos_lat := maxf(0.002, cos(deg_to_rad(clampf(lat, -89.9, 89.9))))      # un degré de longitude rétrécit vers les pôles
	return Vector2(lat, origine.y + x / (METRES_PAR_DEGRE * cos_lat))


## Position dans le monde (x, z en mètres) d'une latitude / longitude : l'inverse de lat_lon.
static func xz(lat: float, lon: float) -> Vector2:
	var cos_lat := maxf(0.002, cos(deg_to_rad(clampf(lat, -89.9, 89.9))))      # même rétrécissement que lat_lon
	return Vector2((lon - origine.y) * METRES_PAR_DEGRE * cos_lat, (origine.x - lat) * METRES_PAR_DEGRE)


## Texte lisible d'une position : « 44,7636 N ; 0,6389 O ».
static func texte(ll: Vector2) -> String:
	var lat := ("%.4f %s" % [absf(ll.x), "N" if ll.x >= 0.0 else "S"]).replace(".", ",")   # virgule à la française
	var lon := ("%.4f %s" % [absf(ll.y), "E" if ll.y >= 0.0 else "O"]).replace(".", ",")
	return lat + " ; " + lon


## Direction d'un déplacement (x = est, y = sud) en mots : « le nord », « le sud-ouest »… ; « nulle part » s'il est nul.
static func cap_texte(v: Vector2) -> String:
	if v.length_squared() < 1e-6:
		return "nulle part"
	var noms := ["le nord", "le nord-est", "l'est", "le sud-est", "le sud", "le sud-ouest", "l'ouest", "le nord-ouest"]
	var angle := fposmod(rad_to_deg(atan2(v.x, -v.y)), 360.0)   # 0 = nord, 90 = est
	return str(noms[roundi(angle / 45.0) % 8])
