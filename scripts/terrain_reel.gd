# Altitude du monde. Source principale : les tuiles d'altitude réelles (tuiles.gd, environ 12 m
# par point près du joueur), avec seulement de petites bosses inventées sous cette finesse.
# Secours (hors ligne, tuile introuvable) : la vraie Terre en grandes lignes (relief.gd, 18 km par case)
# et un détail inventé par-dessus, selon les règles de ThyHorizon (src/core/terrain.ts).
# Repère : mètres depuis l'origine (Lannion au départ), +x = est, +z = sud. Logique pure, sans nœud.
extends RefCounted

const ASTRO := preload("res://scripts/astro.gd")   # latitude et longitude de Lannion
const METRES_PAR_DEGRE := 111320.0                  # longueur d'un degré de latitude
const PORTEE_RIVAGE := 60.0                         # sous 60 m d'altitude ou de fond, la pente est redressée

## Latitude et longitude (degrés) du point x = 0, z = 0 du monde. Lannion au départ ;
## changée par la téléportation (monde.gd), ce qui évite de s'éloigner à des centaines de km du 0.
static var origine := Vector2(ASTRO.LATITUDE, ASTRO.LONGITUDE)

var relief                                          # le relief réel de secours (relief.gd)
var tuiles                                          # les tuiles d'altitude réelles (tuiles.gd), ou null
var _collines: FastNoiseLite                        # grandes collines (5 km)
var _moyennes: FastNoiseLite                        # collines moyennes (900 m)
var _bosses: FastNoiseLite                          # bosses (150 m)
var _fines: FastNoiseLite                           # petites irrégularités (25 m)
var _cretes: FastNoiseLite                          # crêtes des montagnes
var _cote: FastNoiseLite                            # forme des côtes (2,5 km)
var _cote_fine: FastNoiseLite                       # détail des côtes (400 m)
var _fond: FastNoiseLite                            # dunes sous l'eau (60 m)


func _init(relief_reel, graine: int, tuiles_reelles = null) -> void:
	relief = relief_reel
	tuiles = tuiles_reelles
	_collines = _bruit(graine + 23, 5000.0, 3)
	_moyennes = _bruit(graine + 29, 900.0, 3)
	_bosses = _bruit(graine + 37, 150.0, 2)
	_fines = _bruit(graine + 51, 25.0, 2)
	_cretes = _bruit(graine + 59, 1800.0, 3)
	_cote = _bruit(graine + 11, 2500.0, 3)
	_cote_fine = _bruit(graine + 13, 400.0, 2)
	_fond = _bruit(graine + 41, 60.0, 2)


# Générateur de bruit doux : graine, taille des formes (mètres), nombre de couches de détail.
func _bruit(graine: int, taille: float, couches: int) -> FastNoiseLite:
	var b := FastNoiseLite.new()
	b.seed = graine
	b.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	b.frequency = 1.0 / taille
	b.fractal_type = FastNoiseLite.FRACTAL_FBM
	b.fractal_octaves = couches
	return b


## Latitude (x) et longitude (y), en degrés, d'un point du monde.
static func lat_lon(x: float, z: float) -> Vector2:
	var lat := origine.x - z / METRES_PAR_DEGRE                          # vers le sud, la latitude baisse
	var cos_lat := maxf(0.002, cos(deg_to_rad(clampf(lat, -89.9, 89.9))))      # un degré de longitude rétrécit vers les pôles
	return Vector2(lat, origine.y + x / (METRES_PAR_DEGRE * cos_lat))


## Position dans le monde (x, z en mètres) d'une latitude / longitude : l'inverse de lat_lon.
static func xz(lat: float, lon: float) -> Vector2:
	var cos_lat := maxf(0.002, cos(deg_to_rad(clampf(lat, -89.9, 89.9))))      # même rétrécissement que lat_lon
	return Vector2((lon - origine.y) * METRES_PAR_DEGRE * cos_lat, (origine.x - lat) * METRES_PAR_DEGRE)


# Près de la mer, la grille floue donne des pentes trop douces : on les redresse (plages et falaises).
static func _redresser(h: float) -> float:
	var a := absf(h)
	return h if a >= PORTEE_RIVAGE else signf(h) * PORTEE_RIVAGE * sqrt(a / PORTEE_RIVAGE)


## Altitude du sol (mètres) en un point du monde, avec les tuiles réelles du zoom donné si elles sont là.
func hauteur(x: float, z: float, zoom: int) -> float:
	if tuiles != null:
		var ll := lat_lon(x, z)
		var h: float = tuiles.altitude(zoom, ll.x, ll.y)
		if not is_nan(h):
			if h < 1.0:
				# Au ras de l'eau, les données mettent souvent la mer à 0 m pile : on la creuse un peu
				# pour que le sol ne se confonde pas avec la surface de l'eau.
				return h - 2.5 * (1.0 - clampf(h, 0.0, 1.0))
			return h + 1.5 * _fines.get_noise_2d(x, z) * smoothstep(1.0, 4.0, h)  # bosses de 1,5 m à terre
	return hauteur_inventee(x, z)


## Altitude de secours (mètres) : relief réel à 18 km et détail inventé. Le niveau de la mer est 0.
func hauteur_inventee(x: float, z: float) -> float:
	if relief == null or relief.largeur == 0:              # relief de secours absent : plaine
		return 5.0
	var ll := lat_lon(x, z)
	var reel: float = relief.altitude(ll.x, ll.y)                  # altitude réelle lissée
	var forme := _redresser(reel)                                  # redressée près de la mer
	# Côtes : de petites ondulations déplacent le rivage (caps et baies), seulement près de l'eau.
	var pres_rivage := 1.0 - smoothstep(30.0, 120.0, absf(forme))
	var ondulation := 0.0
	if pres_rivage > 0.0:
		ondulation = (12.0 * _cote.get_noise_2d(x, z) + 4.0 * _cote_fine.get_noise_2d(x, z)) * pres_rivage
	if forme < 0.0:                                                # en mer : dunes sous l'eau
		return forme + ondulation + 1.2 * _fond.get_noise_2d(x, z) * smoothstep(0.0, 40.0, -forme)
	# Terre : l'amplitude du détail suit la rugosité réelle (plat en Beauce, tourmenté dans les Alpes).
	var rug: float = relief.rugosite(ll.x, ll.y)
	var amp := clampf(8.0 + 0.3 * rug, 8.0, 420.0)
	var terre := smoothstep(0.0, 40.0, forme)                      # pas de relief inventé sur la plage
	var detail := amp * (0.5 * _collines.get_noise_2d(x, z) + 0.22 * _moyennes.get_noise_2d(x, z)
		+ 0.07 * _bosses.get_noise_2d(x, z)) + minf(amp * 0.02, 2.0) * _fines.get_noise_2d(x, z)
	var montagnes := smoothstep(600.0, 1800.0, reel)               # crêtes là où le relief réel est haut
	if montagnes > 0.0:
		detail += montagnes * rug * 0.25 * (1.0 - absf(_cretes.get_noise_2d(x, z)) - 0.5)
	return forme + ondulation + detail * terre
