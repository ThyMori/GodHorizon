# Climat du lieu d'après la carte mondiale de Köppen-Geiger (Rubel et al. 2016, environ 3 km,
# donnees/climat.bin préparé par outils/preparer_climat.py), et ce qu'il change dans le paysage :
# feuillus qui perdent leurs feuilles ou non, part de sapins et de palmiers, densité des arbres,
# couleur de l'herbe, limite des arbres et des neiges éternelles, neige d'hiver, style des maisons.
# Calcul pur (aucun nœud, aucun réseau) : une latitude et une longitude donnent un « biome ».
extends RefCounted

const FICHIER := "res://donnees/climat.bin"   # carte des zones codée en plages, ligne par ligne
# Codes de Köppen-Geiger, dans l'ordre des numéros de la carte (0 inutilisé, 32 = océan).
const CODES := ["?", "Af", "Am", "As", "Aw", "BSh", "BSk", "BWh", "BWk", "Cfa", "Cfb", "Cfc",
	"Csa", "Csb", "Csc", "Cwa", "Cwb", "Cwc", "Dfa", "Dfb", "Dfc", "Dfd", "Dsa", "Dsb", "Dsc", "Dsd",
	"Dwa", "Dwb", "Dwc", "Dwd", "EF", "ET", "océan"]
const OCEAN := 32

# Styles de maisons (batiments.gd) : 0 Bretagne, 1 nord de la France et Europe, 2 Méditerranée,
# 3 tropical, 4 désert et steppe, 5 Amérique du Nord, 6 pays froids (Scandinavie, Russie, Canada…).
# -1 = en France : style choisi par batiments.gd selon la région.
const STYLE_FRANCE := -1

static var _memoire := {}   # biomes déjà calculés, par case de 0,02° (environ 2 km) : la carte n'est lue qu'une fois par case


## Numéro de zone (1 à 32) au point (latitude, longitude), lu dans la carte. 0 si la carte manque.
static func zone(latitude: float, longitude: float) -> int:
	var f := FileAccess.open(FICHIER, FileAccess.READ)
	if f == null:
		return 0                                               # pas de carte : climat inconnu
	var largeur := f.get_16()                                  # 12 960 points de large
	var hauteur := f.get_16()                                  # 6 480 points de haut
	var x := clampi(int((longitude + 180.0) / 360.0 * largeur), 0, largeur - 1)
	var y := clampi(int((90.0 - latitude) / 180.0 * hauteur), 0, hauteur - 1)
	f.seek(4 + 4 * y)
	f.seek(f.get_32())                                         # début de la ligne y
	var debut := 0                                             # premier point de la plage en cours
	while debut < largeur:
		var n := f.get_16()                                    # longueur de la plage
		var valeur := f.get_8()                                # zone de la plage
		if x < debut + n:
			return valeur
		debut += n
	return 0


## Zone de la terre la plus proche (sur la côte, la carte à 3 km dit souvent « océan »).
static func zone_terre(latitude: float, longitude: float) -> int:
	var ici := zone(latitude, longitude)
	if ici != OCEAN:
		return ici
	var pas := 180.0 / 6480.0                                  # taille d'un point de la carte (degrés)
	for rayon in range(1, 12):                                 # jusqu'à environ 35 km
		for i in 8:                                            # 8 directions autour
			var angle := TAU * i / 8.0
			var z := zone(latitude + sin(angle) * rayon * pas, longitude + cos(angle) * rayon * pas / maxf(cos(deg_to_rad(latitude)), 0.1))
			if z != OCEAN and z != 0:
				return z
	return ici                                                 # vraie pleine mer


## Interpolation dans une table [[latitude, valeur], …] rangée par latitude croissante.
static func _table(table: Array, latitude: float) -> float:
	var l := absf(latitude)
	for i in range(1, table.size()):
		if l <= table[i][0]:
			var t: float = (l - table[i - 1][0]) / (table[i][0] - table[i - 1][0])
			return lerpf(table[i - 1][1], table[i][1], t)
	return table[table.size() - 1][1]


## Altitude (m) au-delà de laquelle les arbres ne poussent plus (moyenne mondiale selon la latitude).
static func limite_arbres(latitude: float) -> float:
	return _table([[0.0, 3800.0], [25.0, 4000.0], [35.0, 3300.0], [45.0, 2100.0], [55.0, 1200.0], [65.0, 500.0], [72.0, 0.0]], latitude)


## Altitude (m) des neiges éternelles selon la latitude.
static func limite_neige(latitude: float) -> float:
	return _table([[0.0, 4900.0], [25.0, 5500.0], [35.0, 4600.0], [45.0, 3000.0], [55.0, 1900.0], [65.0, 1000.0], [75.0, 200.0]], latitude)


## Biome du lieu : dictionnaire de réglages pour les arbres, l'herbe, la neige et les maisons.
static func biome(latitude: float, longitude: float) -> Dictionary:
	var case := Vector2i(roundi(latitude * 50.0), roundi(longitude * 50.0))   # case de 0,02°
	if _memoire.has(case):
		return _memoire[case]                                  # déjà calculé
	var b := biome_de_zone(zone_terre(latitude, longitude), latitude, longitude)
	if _memoire.size() > 400:
		_memoire.clear()                                       # on oublie les cases lointaines (mémoire bornée)
	_memoire[case] = b
	return b


## Réglages d'une zone de Köppen (numéro de la carte) à une latitude et une longitude.
static func biome_de_zone(numero: int, latitude: float, longitude: float) -> Dictionary:
	var code: String = CODES[clampi(numero, 0, OCEAN)]
	# Valeurs de départ : climat tempéré océanique (la Bretagne, réglages d'avant les biomes).
	var b := {
		"code": code,                                          # code de Köppen (Cfb, Aw…)
		"nom": "tempéré océanique",                            # nom affiché
		"caduc": true,                                         # les feuillus perdent leurs feuilles l'hiver
		"ete_sec": false,                                      # l'herbe jaunit l'été plutôt que l'hiver
		"resineux": 0.0,                                       # part de sapins en plaine (hors forêts de résineux)
		"palmiers": 0.0,                                       # part de palmiers parmi les arbres
		"densite": 1.0,                                        # multiplie le nombre d'arbres
		"herbe": Color(0.23, 0.37, 0.12),                      # herbe verte
		"herbe_seche": Color(0.44, 0.45, 0.21),                # herbe sèche, par plaques
		"feuilles": Color(1.0, 1.0, 1.0),                      # teinte des feuillages (multiplie leur couleur)
		"limite_arbres": limite_arbres(latitude),              # altitude maximale des arbres (m)
		"limite_neige": limite_neige(latitude),                # neiges éternelles (m)
		"descente_neige": 2000.0,                              # la neige descend de tant de mètres au cœur de l'hiver
		"seuil_hiver": 0.6,                                    # à partir de quand la neige descend (0 à 1, 1 = mi-janvier)
		"style": STYLE_FRANCE,                                 # style des maisons
	}
	var groupe := code.substr(0, 1)                            # A tropical, B sec, C tempéré, D continental, E polaire
	var en_france := latitude > 41.3 and latitude < 51.2 and longitude > -5.2 and longitude < 9.6
	var ameriques := longitude < -30.0
	match groupe:
		"A":
			b["nom"] = "tropical humide" if code == "Af" or code == "Am" else "tropical à saison sèche"
			b["caduc"] = false                                 # forêts toujours vertes
			b["palmiers"] = 0.3 if code == "Af" else 0.4
			b["densite"] = 1.3
			b["herbe"] = Color(0.17, 0.33, 0.07)
			b["herbe_seche"] = Color(0.40, 0.40, 0.16) if code == "Aw" or code == "As" else Color(0.28, 0.36, 0.12)
			b["feuilles"] = Color(0.85, 1.05, 0.8)             # vert plus profond
			b["descente_neige"] = 0.0
			b["style"] = 3
		"B":
			var desert := code.begins_with("BW")
			var chaud := code.ends_with("h")
			b["nom"] = ("désert " if desert else "steppe ") + ("chaud" if chaud else "froid")
			b["caduc"] = not chaud                             # steppe froide : peupliers, trembles
			b["ete_sec"] = true
			b["densite"] = 0.06 if desert else 0.3
			b["palmiers"] = (0.5 if desert else 0.15) if chaud else 0.0   # oasis
			b["resineux"] = 0.0 if chaud else 0.35             # genévriers, pins
			b["herbe"] = Color(0.48, 0.42, 0.28) if desert else Color(0.38, 0.38, 0.20)
			b["herbe_seche"] = Color(0.60, 0.52, 0.36) if desert else Color(0.54, 0.48, 0.30)
			b["feuilles"] = Color(0.95, 0.95, 0.8)             # feuillage poussiéreux
			b["descente_neige"] = 0.0 if chaud else 2500.0
			b["style"] = 4
		"C":
			var deuxieme := code.substr(1, 1)                  # f humide, s été sec, w hiver sec
			if deuxieme == "s":
				b["nom"] = "méditerranéen"
				b["caduc"] = false                             # chênes verts, oliviers
				b["ete_sec"] = true
				b["resineux"] = 0.35                           # pins
				b["palmiers"] = 0.06 if code == "Csa" else 0.0
				b["herbe"] = Color(0.30, 0.36, 0.14)
				b["herbe_seche"] = Color(0.55, 0.48, 0.26)
				b["feuilles"] = Color(0.95, 0.95, 0.85)        # vert-gris
				b["descente_neige"] = 1500.0
			elif deuxieme == "w":
				b["nom"] = "subtropical de mousson"
				b["caduc"] = false
				b["resineux"] = 0.25
				b["palmiers"] = 0.05
				b["herbe"] = Color(0.21, 0.36, 0.11)
			else:
				b["nom"] = "tempéré humide" if code == "Cfa" else ("tempéré océanique" if code == "Cfb" else "océanique froid")
				b["resineux"] = 0.15 if code == "Cfa" else (0.5 if code == "Cfc" else 0.0)
				b["palmiers"] = 0.03 if code == "Cfa" else 0.0
			if not en_france:
				if ameriques:
					b["style"] = 5 if latitude > 15.0 else 2   # Amérique du Nord ; Amérique du Sud : style espagnol
				elif latitude > 55.0 or code == "Cfc":
					b["style"] = 6
				elif deuxieme == "s":
					b["style"] = 2
				else:
					b["style"] = 1
		"D":
			var troisieme := code.substr(2, 1)                 # a été chaud, b tiède, c et d frais
			b["nom"] = "continental" if troisieme == "a" or troisieme == "b" else "subarctique"
			b["resineux"] = 0.25 if troisieme == "a" else (0.5 if troisieme == "b" else 0.85)   # taïga
			b["herbe"] = Color(0.24, 0.36, 0.13)
			b["herbe_seche"] = Color(0.45, 0.44, 0.24)
			b["descente_neige"] = 20000.0                      # neige partout en hiver
			b["seuil_hiver"] = 0.75 if troisieme == "a" else (0.55 if troisieme == "b" else 0.35)
			b["style"] = 5 if ameriques and troisieme != "c" and troisieme != "d" else 6
		"E":
			b["nom"] = "glaciaire" if code == "EF" else "toundra"
			b["resineux"] = 0.6
			b["densite"] = 0.03                                # arbres rabougris très rares
			b["herbe"] = Color(0.33, 0.34, 0.20)
			b["herbe_seche"] = Color(0.45, 0.40, 0.28)
			b["descente_neige"] = 20000.0
			b["seuil_hiver"] = 0.25
			if code == "EF":
				b["limite_neige"] = -100.0                     # neige partout, toute l'année
			b["style"] = 6
	if not en_france and b["style"] == STYLE_FRANCE:
		b["style"] = 1                                         # hors de France : style européen par défaut
	return b
