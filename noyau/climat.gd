# Climat réel du lieu et biome (1.49.0, logique pure, sans affichage) : carte mondiale des climats de
# Köppen-Geiger (Rubel et al. 2016, ≈ 3 km, `donnees/climat.bin` préparé par outils/preparer_climat.py),
# et ce qu'elle change dans la végétation : part de conifères et de palmiers, densité des arbres, limite des
# arbres en altitude, feuillus caducs ou toujours verts, calendrier des saisons (printemps plus tardif au
# nord, saison sèche l'été en Méditerranée ou l'hiver sous les tropiques), herbe plus ou moins sèche,
# flore du sous-bois. Repris de l'ancien jeu (scripts/climat.gd, 0.25.0, branche archive-0.45) et adapté.
# Le fichier est lu une fois en mémoire (1,5 Mo) ; les biomes sont gardés par case de 0,02° (≈ 2 km).
extends RefCounted

const FICHIER := "res://donnees/climat.bin"               # carte des zones codée en plages, ligne par ligne
## Codes de Köppen-Geiger, dans l'ordre des numéros de la carte (0 inutilisé, 32 = océan).
const CODES := ["?", "Af", "Am", "As", "Aw", "BSh", "BSk", "BWh", "BWk", "Cfa", "Cfb", "Cfc",
	"Csa", "Csb", "Csc", "Cwa", "Cwb", "Cwc", "Dfa", "Dfb", "Dfc", "Dfd", "Dsa", "Dsb", "Dsc", "Dsd",
	"Dwa", "Dwb", "Dwc", "Dwd", "EF", "ET", "océan"]
const OCEAN := 32                                         # numéro de la mer sur la carte
const CASE := 50.0                                        # cases de mémoire : 1/50 de degré (≈ 2 km)

static var _octets := PackedByteArray()                   # tout le fichier (lu une fois)
static var _largeur := 0                                  # points de la carte en largeur (12 960)
static var _hauteur := 0                                  # et en hauteur (6 480)
static var _memoire := {}                                 # Vector2i (case) → biome déjà calculé


# Lit le fichier une fois (faux s'il manque).
static func _charger() -> bool:
	if _largeur > 0:
		return true                                       # déjà lu
	var f := FileAccess.open(FICHIER, FileAccess.READ)
	if f == null:
		return false                                      # pas de carte : climat par défaut
	_octets = f.get_buffer(f.get_length())                # tout le fichier en mémoire
	_largeur = _octets.decode_u16(0)                      # en-tête : largeur, hauteur
	_hauteur = _octets.decode_u16(2)
	return true


## Logique pure : numéro de zone (1 à 32) au point (latitude, longitude). 0 si la carte manque.
static func zone(lat: float, lon: float) -> int:
	if not _charger():
		return 0
	var x := clampi(int((fposmod(lon + 180.0, 360.0)) / 360.0 * _largeur), 0, _largeur - 1)   # colonne
	var y := clampi(int((90.0 - lat) / 180.0 * _hauteur), 0, _hauteur - 1)                       # ligne
	var adresse := _octets.decode_u32(4 + 4 * y)          # début de la ligne y
	var debut := 0                                        # premier point de la plage en cours
	while debut < _largeur and adresse + 3 <= _octets.size():
		var n := _octets.decode_u16(adresse)              # longueur de la plage
		if x < debut + n:
			return _octets[adresse + 2]                   # zone de la plage
		debut += n
		adresse += 3                                      # plage suivante (2 + 1 octets)
	return 0


## Logique pure : zone de la terre la plus proche (sur la côte, la carte à 3 km dit souvent « océan »).
static func zone_terre(lat: float, lon: float) -> int:
	var ici := zone(lat, lon)
	if ici != OCEAN:
		return ici
	var pas := 180.0 / maxf(1.0, float(_hauteur))         # taille d'un point de la carte (degrés)
	for rayon: int in range(1, 12):                       # jusqu'à ≈ 35 km
		for k: int in 8:                                  # 8 directions
			var a := TAU * k / 8.0
			var z := zone(lat + sin(a) * rayon * pas, lon + cos(a) * rayon * pas / maxf(cos(deg_to_rad(lat)), 0.1))
			if z != OCEAN and z != 0:
				return z
	return ici                                            # vraie pleine mer


# Interpolation dans une table [[latitude, valeur], …] rangée par latitude croissante (valeur absolue).
static func _table(table: Array, lat: float) -> float:
	var l := absf(lat)
	for k: int in range(1, table.size()):
		var a: Array = table[k - 1]
		var b: Array = table[k]
		if l <= float(b[0]):
			return lerpf(float(a[1]), float(b[1]), (l - float(a[0])) / (float(b[0]) - float(a[0])))
	var fin: Array = table[table.size() - 1]
	return float(fin[1])


## Logique pure : altitude (m) au-delà de laquelle les arbres ne poussent plus (moyenne selon la latitude).
static func limite_arbres(lat: float) -> float:
	return _table([[0.0, 3800.0], [25.0, 4000.0], [35.0, 3300.0], [45.0, 2100.0], [55.0, 1200.0], [65.0, 500.0], [72.0, 0.0]], lat)


## (1.50.0) Logique pure : altitude (m) des neiges éternelles selon la latitude.
static func limite_neige(lat: float) -> float:
	return _table([[0.0, 4900.0], [25.0, 5500.0], [35.0, 4600.0], [45.0, 3000.0], [55.0, 1900.0], [65.0, 1000.0], [75.0, 200.0]], lat)


## Biome du lieu (gardé par case de 0,02°).
static func biome(lat: float, lon: float) -> Dictionary:
	var c := Vector2i(roundi(lat * CASE), roundi(lon * CASE))
	if _memoire.has(c):
		return _memoire[c]                                # déjà calculé
	var b := biome_de_zone(zone_terre(lat, lon), lat)
	if _memoire.size() > 2000:
		_memoire.clear()                                  # mémoire bornée (on oublie les cases lointaines)
	_memoire[c] = b
	return b


## Logique pure : réglages d'une zone de Köppen (numéro de la carte) à une latitude. Valeurs de départ :
## climat tempéré océanique (Canéjan, réglages d'avant les biomes).
## - resineux : part moyenne de conifères (0,5 : bosquets moitié-moitié, comme avant) ;
## - palmiers : part des feuillus qui sont des palmiers ; densite : multiplie le nombre d'arbres ;
## - teinte : multiplie la couleur des feuillages ; caduc : les feuillus perdent leurs feuilles ;
## - printemps / automne : jours d'avance (−) ou de retard (+) sur le calendrier de Canéjan (noyau/saisons.gd) ;
## - secheresse : [début, plein, fin du plein, fin] (jours de l'hémisphère nord) et force de la saison
##   sèche de l'herbe ; aride : herbe sèche toute l'année (0-1) ; herbe : multiplie le nombre de touffes ;
## - hiver : force de l'herbe terne en hiver ; flore : sous-bois (monde/herbe.gd).
static func biome_de_zone(numero: int, lat: float) -> Dictionary:
	var code: String = CODES[clampi(numero, 0, OCEAN)]
	var b := {"code": code, "nom": "tempéré océanique", "resineux": 0.5, "palmiers": 0.0, "densite": 1.0,
		"teinte": Vector3.ONE, "caduc": true, "printemps": 0.0, "automne": 0.0,
		"secheresse": [175.0, 215.0, 255.0, 290.0], "force_seche": 1.0, "aride": 0.0, "herbe": 1.0,
		"hiver": 1.0, "flore": "temperee", "limite_arbres": limite_arbres(lat),
		"limite_neige": limite_neige(lat), "descente_neige": 2000.0, "seuil_hiver": 0.6}   # (1.50.0) neige au sol (noyau/neige_sol.gd)
	var groupe := code.substr(0, 1)                       # A tropical, B sec, C tempéré, D continental, E polaire
	match groupe:
		"A":
			b["nom"] = "tropical humide" if code == "Af" or code == "Am" else "tropical à saison sèche"
			b["resineux"] = 0.03                          # presque pas de conifères
			b["palmiers"] = 0.3 if code == "Af" or code == "Am" else 0.25
			b["densite"] = 1.3                            # forêts serrées
			b["teinte"] = Vector3(0.85, 1.05, 0.8)        # vert plus profond
			b["caduc"] = false                            # toujours vert
			b["hiver"] = 0.0                              # pas d'hiver
			b["flore"] = "tropicale"
			b["descente_neige"] = 0.0                     # neige seulement sur les très hauts sommets
			if code == "Af":
				b["force_seche"] = 0.0                    # pluie toute l'année
			else:
				b["secheresse"] = [320.0, 360.0, 60.0, 120.0]   # saison sèche de novembre à avril (nord)
				b["force_seche"] = 0.9
		"B":
			var desert := code.begins_with("BW")
			var chaud := code.ends_with("h")
			b["nom"] = ("désert " if desert else "steppe ") + ("chaud" if chaud else "froid")
			b["resineux"] = 0.0 if chaud else 0.35        # genévriers, pins
			b["palmiers"] = (0.5 if desert else 0.15) if chaud else 0.0   # oasis
			b["densite"] = 0.06 if desert else 0.3
			b["teinte"] = Vector3(0.95, 0.95, 0.8)        # feuillage poussiéreux
			b["caduc"] = not chaud                        # steppe froide : peupliers, trembles
			b["aride"] = 0.8 if desert else 0.45          # herbe sèche toute l'année
			b["herbe"] = 0.25 if desert else 0.6          # touffes clairsemées
			b["secheresse"] = [130.0, 170.0, 260.0, 300.0]
			b["hiver"] = 0.3 if chaud else 1.0
			b["flore"] = "aride"
			b["descente_neige"] = 0.0 if chaud else 2500.0   # steppe froide : neige l'hiver
			if not chaud:
				b["printemps"] = 15.0                     # printemps plus tardif
				b["automne"] = -15.0
		"C":
			var deuxieme := code.substr(1, 1)             # f humide, s été sec, w hiver sec
			if deuxieme == "s":
				b["nom"] = "méditerranéen"
				b["resineux"] = 0.45                      # pins
				b["palmiers"] = 0.05 if code == "Csa" else 0.0
				b["teinte"] = Vector3(0.95, 0.95, 0.85)   # vert-gris des chênes verts et des oliviers
				b["caduc"] = false                        # chênes verts, oliviers
				b["secheresse"] = [150.0, 185.0, 255.0, 290.0]   # herbe jaune de juin à octobre
				b["force_seche"] = 1.6
				b["hiver"] = 0.3                          # hiver doux : l'herbe reverdit
				b["flore"] = "mediterraneenne"
				b["descente_neige"] = 1500.0              # hiver doux : neige seulement en montagne
			elif deuxieme == "w":
				b["nom"] = "subtropical de mousson"
				b["resineux"] = 0.25
				b["palmiers"] = 0.05
				b["caduc"] = false
				b["secheresse"] = [320.0, 360.0, 60.0, 110.0]   # hiver sec
				b["force_seche"] = 0.7
				b["hiver"] = 0.4
				b["flore"] = "tropicale" if lat < 28.0 and lat > -28.0 else "temperee"
			else:
				b["nom"] = "tempéré humide" if code == "Cfa" else ("tempéré océanique" if code == "Cfb" else "océanique froid")
				if code == "Cfa":
					b["resineux"] = 0.35
					b["palmiers"] = 0.03
					b["printemps"] = -10.0                # printemps plus précoce
					b["automne"] = 10.0
				elif code == "Cfc":
					b["resineux"] = 0.7
					b["printemps"] = 20.0
					b["automne"] = -15.0
					b["flore"] = "boreale"
		"D":
			var troisieme := code.substr(2, 1)            # a été chaud, b tiède, c et d frais
			b["nom"] = "continental" if troisieme == "a" or troisieme == "b" else "subarctique (taïga)"
			b["resineux"] = 0.3 if troisieme == "a" else (0.55 if troisieme == "b" else 0.88)
			b["printemps"] = 15.0 if troisieme == "a" else (22.0 if troisieme == "b" else 35.0)   # bourgeons en mai
			b["automne"] = -15.0 if troisieme == "a" else (-22.0 if troisieme == "b" else -32.0)  # feuilles tombées en octobre
			b["force_seche"] = 0.4 if code.substr(1, 1) != "s" else 1.0
			b["hiver"] = 1.3                              # herbe morte sous la neige
			b["flore"] = "boreale" if troisieme == "c" or troisieme == "d" else "temperee"
			b["descente_neige"] = 20000.0                 # neige jusqu'en plaine l'hiver
			b["seuil_hiver"] = 0.7 if troisieme == "a" else (0.6 if troisieme == "b" else 0.35)   # plus tôt et plus longtemps au nord
		"E":
			b["nom"] = "glaciaire" if code == "EF" else "toundra"
			b["resineux"] = 0.7
			b["densite"] = 0.04                           # arbres rabougris très rares
			b["printemps"] = 45.0
			b["automne"] = -40.0
			b["force_seche"] = 0.0
			b["aride"] = 0.3                              # lichens, herbe rase et pâle
			b["herbe"] = 0.6
			b["hiver"] = 1.4
			b["flore"] = "boreale"
			b["descente_neige"] = 20000.0
			b["seuil_hiver"] = 0.25                       # neige huit mois par an
			if absf(lat) < 60.0:
				b["descente_neige"] = 1800.0              # toundra d'altitude (Alpes, Pyrénées) : la neige descend sans couvrir la plaine
				b["seuil_hiver"] = 0.45
			if code == "EF":
				b["densite"] = 0.0
				b["herbe"] = 0.0
				b["limite_neige"] = -100.0                # glace partout, toute l'année
	return b


## Logique pure : texte du biome (commande « climat »).
static func texte(b: Dictionary) -> String:
	var t := "Climat %s (Köppen %s) : %s" % [b["nom"], b["code"], "feuillus toujours verts" if not bool(b["caduc"]) else "feuillus caducs"]
	t += ", %d %% de conifères, %d %% de palmiers, densité des arbres ×%.2f" % [int(float(b["resineux"]) * 100.0), int(float(b["palmiers"]) * 100.0), float(b["densite"])]
	t += ", arbres jusqu'à %d m, neiges éternelles dès %d m" % [int(float(b["limite_arbres"])), int(float(b["limite_neige"]))]
	var pr := float(b["printemps"])
	if absf(pr) > 1.0:
		t += ", printemps %s de %d jours" % ["en retard" if pr > 0.0 else "en avance", int(absf(pr))]
	t += ", sous-bois « %s »." % b["flore"]
	return t
