# Altitude du sol en tout point du monde. Logique pure, sans nœud (reprise de l'ancien terrain_reel.gd).
# Source principale : les tuiles d'altitude réelles (tuiles.gd, environ 12 m par point en France),
# sans bosses inventées (le relief de secours seul en ajoute, quand la tuile manque).
# Secours (hors ligne, tuile introuvable) : la vraie Terre en grandes lignes (relief.gd, 18 km par case)
# et un détail inventé par-dessus. Le niveau de la mer est y = 0.
extends RefCounted

const GEO := preload("res://noyau/geo.gd")         # passage mètres ↔ latitude / longitude
const LACS := preload("res://noyau/lacs.gd")       # profondeur des lacs
const RIVIERES := preload("res://noyau/rivieres.gd") # profondeur des rivières
const TERRASSEMENT := preload("res://noyau/terrassement.gd")   # (1.76.0) creusé, remblayé, nivelé à la pelle
const MARGE_EAU := 25.0                             # berges retouchées jusqu'à 25 m de l'eau (lacs et rivières)
const PENTE_BERGE := 0.4                            # une berge monte de 40 cm par mètre au plus
const PORTEE_RIVAGE := 60.0                         # sous 60 m d'altitude ou de fond, la pente est redressée
const ZOOM_FOND := 10                               # tuiles qui ont le fond de la mer (bathymétrie)
const SEUIL_MER := 0.25                           # part de mer d'où le fond commence à descendre (carte des côtes)
const FOND_MER_MIN := -1.5                          # en mer, le sol est au moins à 1,5 m sous le niveau moyen
const ZOOM := 13                                    # finesse des tuiles demandées (zoom 13 ≈ 12 m à nos latitudes)

var relief                                          # le relief réel de secours (relief.gd)
var tuiles                                          # les tuiles d'altitude réelles (nœud tuiles.gd), ou null
var cotes                                           # carte terre / mer d'après le trait de côte (nœud cotes.gd), ou null
var lacs                                            # lacs réels (nœud lacs.gd), ou null
var rivieres                                        # rivières réelles (nœud rivieres.gd), ou null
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
	if zoom == ZOOM and e == 1 and rivieres != null and rivieres.etat_point(ll.x, ll.y) == 0:
		return 0                                    # et celle des rivières
	return e                                        # mêmes numéros dans tuiles.gd : ABSENTE, PRETE, ECHOUEE


## Altitude du sol (mètres) en un point du monde. Près d'un lac ou d'une rivière : le lit creusé sous l'eau
## et des berges qui suivent le vrai contour de l'eau (sol_eau). En mer (trait de côte), ni lit ni berge :
## un tracé de rivière qui traverse un estuaire ne doit pas y relever le fond en bandes de terre.
func hauteur(x: float, z: float) -> float:
	var h := hauteur_naturelle(x, z)
	if not TERRASSEMENT.cellules.is_empty():            # (1.76.0) le terrain travaillé à la pelle (rien à payer sinon)
		var ll := GEO.lat_lon(x, z)
		h += TERRASSEMENT.delta(ll.x, ll.y)
	return h


## Altitude du sol sans le terrassement du joueur (relief réel, lacs et rivières creusés).
func hauteur_naturelle(x: float, z: float) -> float:
	var h := hauteur_sans_eau(x, z)
	if cotes != null:
		var ll := GEO.lat_lon(x, z)
		if cotes.part_mer(ll.x, ll.y) >= 0.5:
			return h                                    # en mer : le fond de la mer seul
	if lacs != null:
		h = sol_eau(h, lacs.eau_en(x, z), LACS.PROFONDEUR_MAX, LACS.PROFONDEUR_PAR_METRE)
	if rivieres != null:
		# Près de la mer, le lit descend sous la marée basse (la rivière y suit la marée).
		var abaisse := RIVIERES.MAREE_BASSE * float(rivieres.part_mer_en(x, z))
		h = sol_eau(h, rivieres.eau_en(x, z), RIVIERES.PROFONDEUR_MAX, RIVIERES.PROFONDEUR_PAR_METRE, abaisse)
	return h


## Logique pure : sol h (relief) près d'une eau douce e = (niveau, dedans), « dedans » = mètres jusqu'au bord
## de l'eau (négatif sur la terre). Dans l'eau : le lit descend depuis le bord (prof_par_metre, jusqu'à
## prof_max, et encore « abaisse » plus bas près de la mer). Sur la berge : jamais plus bas que l'eau (+ 15 cm : l'eau ne déborde pas du vrai contour),
## jamais plus haut que la pente de berge (40 cm par mètre), puis retour en douceur au relief vers 25 m.
## Le bord de l'eau est ainsi là où l'eau croise ce sol : il suit le contour, pas la grille.
static func sol_eau(h: float, e: Vector2, prof_max: float, prof_par_metre: float, abaisse: float = 0.0) -> float:
	if is_nan(e.x):
		return h                                    # loin de l'eau
	if e.y >= 0.0:
		var plus_bas := abaisse * smoothstep(0.0, 4.0 * abaisse, e.y)   # près de la mer : plus bas, en pente douce depuis le bord
		return minf(h, e.x - plus_bas - minf(prof_max, prof_par_metre * e.y))   # dans l'eau : le lit
	var d := -e.y                                   # distance au bord de l'eau (m)
	if d >= MARGE_EAU:
		return h
	var berge := clampf(h, e.x + minf(0.15, PENTE_BERGE * d), e.x + PENTE_BERGE * d)
	return lerpf(berge, h, smoothstep(0.6 * MARGE_EAU, MARGE_EAU, d))   # fondu vers le vrai relief


## Altitude du sol sans les lacs ni les rivières (horizon lointain : il ne dessine pas l'eau douce).
func hauteur_sans_eau(x: float, z: float) -> float:
	if tuiles != null:
		var ll := GEO.lat_lon(x, z)                 # position en degrés
		var h: float = tuiles.altitude(ZOOM, ll.x, ll.y)
		if not is_nan(h):                           # tuile disponible
			var s := -1.0 if cotes == null else float(cotes.part_mer(ll.x, ll.y))   # part de mer (-1 : inconnue)
			if h < 1.0 and s >= 0.0 and s < 0.5:
				return h                                # à terre (même sous le niveau de la mer : polder) : relief tel quel
			var sol: float
			if h < 1.0:
				# Au ras de l'eau, les données mettent souvent la mer à 0 m pile : on la creuse un peu
				# pour que le sol ne se confonde pas avec la surface de l'eau.
				sol = h - 2.5 * (1.0 - clampf(h, 0.0, 1.0))
				if h <= 0.0:
					# Les tuiles fines n'ont pas le fond de la mer (0 m pile) ; celles du zoom 10 l'ont.
					var fond: float = tuiles.altitude(ZOOM_FOND, ll.x, ll.y)
					if not is_nan(fond):
						sol = minf(sol, fond)           # le vrai fond, jamais moins creux qu'au bord
			else:
				sol = h                                 # à terre : le relief réel tel quel (plus de bosses inventées : 1.33.2)
			if s > SEUIL_MER and sol > FOND_MER_MIN:
				# Mer d'après le trait de côte mais terre d'après le relief (bras de mer étroit, chenal, bassin
				# de port, que le relief à 12 m ne voit pas) : le sol descend sous l'eau, en douceur vers le bord.
				sol = lerpf(sol, FOND_MER_MIN, smoothstep(SEUIL_MER, 0.6, s))
			return sol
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
