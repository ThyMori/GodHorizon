# Altitude du sol en tout point du monde. Logique pure, sans nœud (reprise de l'ancien terrain_reel.gd).
# Source principale : les tuiles d'altitude réelles (tuiles.gd, environ 12 m par point en France),
# avec seulement de petites bosses inventées sous cette finesse.
# Secours (hors ligne, tuile introuvable) : la vraie Terre en grandes lignes (relief.gd, 18 km par case)
# et un détail inventé par-dessus. Le niveau de la mer est y = 0.
extends RefCounted

const GEO := preload("res://noyau/geo.gd")         # passage mètres ↔ latitude / longitude
const LACS := preload("res://noyau/lacs.gd")       # profondeur des lacs
const PORTEE_RIVAGE := 60.0                         # sous 60 m d'altitude ou de fond, la pente est redressée
const ZOOM_FOND := 10                               # tuiles qui ont le fond de la mer (bathymétrie)
const ZOOM := 13                                    # finesse des tuiles demandées (zoom 13 ≈ 12 m à nos latitudes)

var relief                                          # le relief réel de secours (relief.gd)
var tuiles                                          # les tuiles d'altitude réelles (nœud tuiles.gd), ou null
var cotes                                           # carte terre / mer d'après le trait de côte (nœud cotes.gd), ou null
var lacs                                            # lacs réels (nœud lacs.gd), ou null
var _collines: FastNoiseLite                        # grandes collines (5 km)
var _moyennes: FastNoiseLite                        # collines moyennes (900 m)
var _bosses: FastNoiseLite                          # bosses (150 m)
var _fines: FastNoiseLite                           # petites irrégularités (25 m)
var _cretes: FastNoiseLite                          # crêtes des montagnes
var _cote: FastNoiseLite                            # forme des côtes (2,5 km)
var _cote_fine: FastNoiseLite                       # détail des côtes (400 m)
var _fond: FastNoiseLite                            # dunes sous l'eau (60 m)


func _init(relief_reel, graine: int, tuiles_reelles = null) -> void:
	relief = relief_reel                            # garde le relief de secours
	tuiles = tuiles_reelles                         # garde le nœud des tuiles
	_collines = _bruit(graine + 23, 5000.0, 3)      # un bruit par taille de forme
	_moyennes = _bruit(graine + 29, 900.0, 3)
	_bosses = _bruit(graine + 37, 150.0, 2)
	_fines = _bruit(graine + 51, 25.0, 2)
	_cretes = _bruit(graine + 59, 1800.0, 3)
	_cote = _bruit(graine + 11, 2500.0, 3)
	_cote_fine = _bruit(graine + 13, 400.0, 2)
	_fond = _bruit(graine + 41, 60.0, 2)


# Générateur de bruit doux : graine, taille des formes (mètres), nombre de couches de détail.
func _bruit(graine: int, taille: float, couches: int) -> FastNoiseLite:
	var b := FastNoiseLite.new()                    # nouveau générateur
	b.seed = graine                                 # même graine = même relief à chaque partie
	b.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	b.frequency = 1.0 / taille                      # une forme tous les « taille » mètres
	b.fractal_type = FastNoiseLite.FRACTAL_FBM      # couches de détail de plus en plus fines
	b.fractal_octaves = couches
	return b


# Près de la mer, la grille floue donne des pentes trop douces : on les redresse (plages et falaises).
static func _redresser(h: float) -> float:
	var a := absf(h)                                # distance au niveau de la mer
	return h if a >= PORTEE_RIVAGE else signf(h) * PORTEE_RIVAGE * sqrt(a / PORTEE_RIVAGE)


## État des tuiles réelles en un point : 0 = en attente, 1 = prête, 2 = absente (relief de secours).
## Le zoom est celui des tuiles (13 près du joueur, moins pour l'horizon lointain).
func etat(x: float, z: float, zoom: int = ZOOM) -> int:
	if tuiles == null:                              # pas de nœud des tuiles : secours direct
		return 2
	var ll := GEO.lat_lon(x, z)                     # position en degrés
	var e: int = tuiles.etat_point(zoom, ll.x, ll.y) # demande la tuile si elle manque
	if zoom == ZOOM and e == 1 and tuiles.etat_point(ZOOM_FOND, ll.x, ll.y) == 0:
		return 0                                    # on attend aussi la tuile du fond de la mer
	if zoom == ZOOM and e == 1 and cotes != null and cotes.etat_point(ll.x, ll.y) == 0:
		return 0                                    # et la carte terre / mer de ce lieu
	if zoom == ZOOM and e == 1 and lacs != null and lacs.etat_point(ll.x, ll.y) == 0:
		return 0                                    # et la carte des lacs
	return e                                        # mêmes numéros dans tuiles.gd : ABSENTE, PRETE, ECHOUEE


## Altitude du sol (mètres) en un point du monde. Dans un lac : le fond, creusé sous le niveau de l'eau.
func hauteur(x: float, z: float) -> float:
	var h := hauteur_sans_lac(x, z)
	if lacs != null:
		var n: float = lacs.niveau_en(x, z)
		if not is_nan(n):
			return minf(h, n - LACS.PROFONDEUR)     # fond du lac (le relief des données y est plat, au niveau de l'eau)
	return h


## Altitude du sol sans les lacs (horizon lointain : il ne dessine pas l'eau des lacs).
func hauteur_sans_lac(x: float, z: float) -> float:
	if tuiles != null:
		var ll := GEO.lat_lon(x, z)                 # position en degrés
		var h: float = tuiles.altitude(ZOOM, ll.x, ll.y)
		if not is_nan(h):                           # tuile disponible
			if h < 1.0 and cotes != null and cotes.est_mer(ll.x, ll.y) == 0:
				return h                                # à terre (même sous le niveau de la mer : polder) : relief tel quel
			if h < 1.0:
				# Au ras de l'eau, les données mettent souvent la mer à 0 m pile : on la creuse un peu
				# pour que le sol ne se confonde pas avec la surface de l'eau.
				var creuse := h - 2.5 * (1.0 - clampf(h, 0.0, 1.0))
				if h <= 0.0:
					# Les tuiles fines n'ont pas le fond de la mer (0 m pile) ; celles du zoom 10 l'ont.
					var fond: float = tuiles.altitude(ZOOM_FOND, ll.x, ll.y)
					if not is_nan(fond):
						return minf(creuse, fond)       # le vrai fond, jamais moins creux qu'au bord
				return creuse
			return h + 1.5 * _fines.get_noise_2d(x, z) * smoothstep(1.0, 4.0, h)  # bosses de 1,5 m à terre
	return hauteur_inventee(x, z)                   # sinon : relief de secours


## Altitude au loin (horizon) : tuiles d'un zoom plus grossier, sans bosses inventées ; NAN si la tuile
## n'est pas encore là (l'appelant la demande avec etat() et prend hauteur_inventee en attendant).
func hauteur_loin(x: float, z: float, zoom: int) -> float:
	if tuiles == null:
		return hauteur_inventee(x, z)               # pas de tuiles du tout : secours
	var ll := GEO.lat_lon(x, z)
	var h: float = tuiles.altitude(zoom, ll.x, ll.y)
	if is_nan(h):
		return NAN                                  # pas encore là
	return h - 2.5 * (1.0 - clampf(h, 0.0, 1.0)) if h < 1.0 else h   # mer creusée comme près du joueur


## Altitude de secours (mètres) : relief réel à 18 km et détail inventé.
func hauteur_inventee(x: float, z: float) -> float:
	if relief == null or relief.largeur == 0:              # relief de secours absent : plaine
		return 5.0
	var ll := GEO.lat_lon(x, z)
	var reel: float = relief.altitude(ll.x, ll.y)                  # altitude réelle lissée
	var forme := _redresser(reel)                                  # redressée près de la mer
	# Côtes : de petites ondulations déplacent le rivage (caps et baies), seulement près de l'eau.
	var pres_rivage := 1.0 - smoothstep(30.0, 120.0, absf(forme))
	var ondulation := 0.0
	if pres_rivage > 0.0:
		ondulation = (12.0 * _cote.get_noise_2d(x, z) + 4.0 * _cote_fine.get_noise_2d(x, z)) * pres_rivage
	if forme < 0.0:                                                # en mer : dunes sous l'eau
		return forme + ondulation + 1.2 * _fond.get_noise_2d(x, z) * smoothstep(0.0, 40.0, -forme)
	# Terre : l'amplitude du détail suit la rugosité réelle (plat dans les Landes, tourmenté dans les Alpes).
	var rug: float = relief.rugosite(ll.x, ll.y)
	var amp := clampf(8.0 + 0.3 * rug, 8.0, 420.0)
	var terre := smoothstep(0.0, 40.0, forme)                      # pas de relief inventé sur la plage
	var detail := amp * (0.5 * _collines.get_noise_2d(x, z) + 0.22 * _moyennes.get_noise_2d(x, z)
		+ 0.07 * _bosses.get_noise_2d(x, z)) + minf(amp * 0.02, 2.0) * _fines.get_noise_2d(x, z)
	var montagnes := smoothstep(600.0, 1800.0, reel)               # crêtes là où le relief réel est haut
	if montagnes > 0.0:
		detail += montagnes * rug * 0.25 * (1.0 - absf(_cretes.get_noise_2d(x, z)) - 0.5)
	return forme + ondulation + detail * terre
