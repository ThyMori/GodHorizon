# Cultures des champs par région du monde (1.51.0, logique pure, sans affichage). Le monde est vidé de
# ses habitants (lore) : personne ne récolte, mais les cultures se ressèment d'elles-mêmes et suivent
# leur vrai calendrier : le blé lève à l'automne, monte au printemps, dore en juillet, sèche sur pied puis
# se couche ; le maïs monte de mai à juillet, sèche en septembre ; le colza fleurit jaune en avril ; le
# tournesol en juillet ; le riz des tropiques fait trois cycles par an…
# Quelle culture où : d'après la région (longitude, latitude) et le climat (noyau/climat.gd), avec des
# parts vraisemblables (pas de carte réelle des cultures : trop lourde pour le jeu). Chaque parcelle de
# ≈ 110 m tire sa culture (monde/herbe.gd).
extends RefCounted

## Cultures : forme (« tiges » : céréales en touffes serrées ; « mais » : hautes tiges à feuilles ;
## « buisson » : colza, soja, coton), hauteur adulte (m), écart des rangs (m, 0 : semé à la volée),
## calendrier (jours de l'hémisphère nord) : pousse [début, fin] (de 0 à la hauteur adulte), fleurs
## [début, fin], mûr [début, fin] (de vert à la couleur mûre), sec [début, fin] (sèche, se couche à 40 %),
## hiver_vert : jeunes pousses vertes basses après la chute (céréales d'hiver, colza) ; periode : cycles
## plus courts qu'un an (riz des tropiques).
const CULTURES := {
	"ble": {"forme": "tiges", "hauteur": 0.9, "rangs": 0.0, "pousse": [60, 140], "fleurs": [999, 999], "mur": [165, 190], "sec": [250, 300], "hiver_vert": true},
	"mais": {"forme": "mais", "hauteur": 2.4, "rangs": 0.75, "pousse": [120, 200], "fleurs": [195, 215], "mur": [235, 265], "sec": [300, 350], "hiver_vert": false},
	"colza": {"forme": "buisson", "hauteur": 1.4, "rangs": 0.0, "pousse": [60, 110], "fleurs": [95, 130], "mur": [165, 185], "sec": [230, 280], "hiver_vert": true},
	"tournesol": {"forme": "mais", "hauteur": 1.8, "rangs": 0.6, "pousse": [120, 190], "fleurs": [185, 215], "mur": [235, 260], "sec": [300, 340], "hiver_vert": false},
	"riz": {"forme": "tiges", "hauteur": 1.0, "rangs": 0.0, "pousse": [130, 200], "fleurs": [999, 999], "mur": [240, 265], "sec": [290, 330], "hiver_vert": false},
	"riz_tropical": {"forme": "tiges", "hauteur": 1.0, "rangs": 0.0, "pousse": [0, 60], "fleurs": [999, 999], "mur": [80, 95], "sec": [105, 120], "hiver_vert": false, "periode": 122.0},
	"canne": {"forme": "mais", "hauteur": 3.2, "rangs": 1.4, "pousse": [-400, -399], "fleurs": [999, 999], "mur": [999, 999], "sec": [999, 999], "hiver_vert": false},
	"sorgho": {"forme": "mais", "hauteur": 2.0, "rangs": 0.75, "pousse": [150, 210], "fleurs": [205, 225], "mur": [260, 290], "sec": [320, 360], "hiver_vert": false},
	"coton": {"forme": "buisson", "hauteur": 1.2, "rangs": 0.9, "pousse": [120, 190], "fleurs": [250, 300], "mur": [999, 999], "sec": [320, 360], "hiver_vert": false},
	"soja": {"forme": "buisson", "hauteur": 0.8, "rangs": 0.6, "pousse": [130, 190], "fleurs": [999, 999], "mur": [250, 275], "sec": [290, 330], "hiver_vert": false},
}
const NOMS := {"ble": "blé", "mais": "maïs", "colza": "colza", "tournesol": "tournesol", "riz": "riz", "riz_tropical": "riz", "canne": "canne à sucre", "sorgho": "sorgho", "coton": "coton", "soja": "soja"}
const FRICHE := 0.2                                       # part des parcelles retournées aux herbes folles


# Monte de 0 à 1 entre a et b (jours).
static func _rampe(a: float, b: float, j: float) -> float:
	return clampf((j - a) / maxf(b - a, 0.001), 0.0, 1.0)


## Logique pure : état d'une culture au jour j (du lieu) → Vector4(hauteur 0-1, mûr 0-1, sec 0-1,
## fleurs 0-1). decalage : jours d'avance de la parcelle (cycles des tropiques décalés d'un champ à l'autre).
static func etat(nom: String, j: float, decalage := 0.0) -> Vector4:
	var c: Dictionary = CULTURES[nom]
	if c.has("periode"):
		j = fposmod(j + decalage, float(c["periode"]))    # cycles courts (riz des tropiques)
	var po: Array = c["pousse"]
	var fl: Array = c["fleurs"]
	var mu: Array = c["mur"]
	var se: Array = c["sec"]
	var sec := _rampe(float(se[0]), float(se[1]), j)
	var hauteur := _rampe(float(po[0]), float(po[1]), j) * (1.0 - 0.6 * sec)   # monte, puis se couche en séchant
	var mur := _rampe(float(mu[0]), float(mu[1]), j)
	var fleurs := _rampe(float(fl[0]), float(fl[0]) + 7.0, j) * (1.0 - _rampe(float(fl[1]), float(fl[1]) + 7.0, j))
	if j < float(po[0]):                                  # avant la pousse de l'année
		if bool(c["hiver_vert"]):
			return Vector4(0.18, 0.0, 0.0, 0.0)           # pousses d'automne vertes et basses tout l'hiver
		return Vector4(0.4, 1.0, 1.0, 0.0)                # chaumes de l'an passé, couchés
	if sec >= 1.0 and bool(c["hiver_vert"]):
		return Vector4(0.18, 0.0, 0.0, 0.0)               # la graine tombée a relevé : jeunes pousses
	return Vector4(hauteur, mur, sec, fleurs)


# Ajoute une part à un tableau de parts [nom, poids].
static func _parts_region(lat: float, lon: float, b: Dictionary) -> Array:
	var code := String(b.get("code", "Cfb"))
	var g := code.substr(0, 1)                            # A tropical, B sec, C tempéré, D continental, E polaire
	var l := absf(lat)
	if g == "E":
		return []                                         # pas de champs cultivés en toundra (herbes folles)
	if g == "B" and code.ends_with("h"):
		return [["sorgho", 0.5], ["coton", 0.3], ["ble", 0.2]]   # steppes et oasis chaudes
	if lon > 60.0 and lon < 150.0 and lat > -12.0:        # Asie du Sud et de l'Est
		if g == "A":
			return [["riz_tropical", 0.65], ["canne", 0.15], ["mais", 0.2]]
		if g == "C":
			return [["riz", 0.55], ["mais", 0.2], ["soja", 0.15], ["colza", 0.1]]
		return [["ble", 0.5], ["mais", 0.3], ["soja", 0.2]]   # Chine du Nord, Asie centrale
	if lon > 110.0 and lat < -10.0:                       # Australie
		return [["ble", 0.6], ["canne", 0.2], ["coton", 0.2]] if g == "A" else [["ble", 0.7], ["colza", 0.15], ["coton", 0.15]]
	if lon < -30.0:                                       # Amériques
		if lat > 15.0:
			if g == "D" and l > 45.0 or code == "BSk":
				return [["ble", 0.6], ["colza", 0.2], ["soja", 0.2]]   # grandes plaines du Nord, Canada
			return [["mais", 0.45], ["soja", 0.35], ["ble", 0.15], ["coton", 0.05]]   # Corn Belt, Sud
		if g == "A":
			return [["soja", 0.35], ["canne", 0.3], ["mais", 0.3], ["riz_tropical", 0.05]]
		return [["soja", 0.4], ["mais", 0.3], ["ble", 0.3]]   # pampa, Sud du Brésil
	if lat < 35.0 and lon > -20.0 and lon < 60.0:         # Afrique, Moyen-Orient
		if g == "A":
			return [["mais", 0.4], ["sorgho", 0.3], ["canne", 0.15], ["coton", 0.15]]
		return [["ble", 0.5], ["sorgho", 0.3], ["coton", 0.2]]
	# Europe et Russie
	if code.substr(1, 1) == "s":
		return [["ble", 0.6], ["tournesol", 0.25], ["colza", 0.15]]   # Méditerranée
	if g == "D":
		if lat < 52.0:
			return [["ble", 0.5], ["tournesol", 0.3], ["mais", 0.1], ["colza", 0.1]]   # Ukraine, Russie du Sud
		return [["ble", 0.6], ["colza", 0.25], ["mais", 0.15]]
	if lat < 46.5:
		return [["mais", 0.4], ["ble", 0.3], ["tournesol", 0.15], ["colza", 0.15]]   # Sud-Ouest de la France
	return [["ble", 0.5], ["colza", 0.2], ["mais", 0.2], ["tournesol", 0.1]]   # Europe de l'Ouest


## Logique pure : culture d'une parcelle (tirage 0-1 fixe pour la parcelle) ; "" = en friche.
static func choix(lat: float, lon: float, b: Dictionary, tirage: float) -> String:
	if tirage < FRICHE:
		return ""                                         # parcelle retournée aux herbes folles
	var parts := _parts_region(lat, lon, b)
	var t := (tirage - FRICHE) / (1.0 - FRICHE)           # le reste du tirage choisit la culture
	for p: Array in parts:
		t -= float(p[1])
		if t < 0.0:
			return String(p[0])
	return "" if parts.is_empty() else String((parts[parts.size() - 1] as Array)[0])


## Logique pure : cultures possibles ici (commande « cultures »), avec leurs parts.
static func texte_region(lat: float, lon: float, b: Dictionary) -> String:
	var parts := _parts_region(lat, lon, b)
	if parts.is_empty():
		return "pas de cultures sous ce climat (champs en herbes folles)"
	var mots := PackedStringArray()
	for p: Array in parts:
		mots.append("%s %d %%" % [NOMS[String(p[0])], int(float(p[1]) * (1.0 - FRICHE) * 100.0)])
	return ", ".join(mots) + ", friche %d %%" % int(FRICHE * 100.0)


## Logique pure : texte de l'état d'une culture au jour j.
static func texte_etat(nom: String, j: float) -> String:
	var e := etat(nom, j)
	if e.w > 0.3:
		return "%s en fleurs" % NOMS[nom]
	if e.z > 0.5:
		return "%s sec, couché" % NOMS[nom]
	if e.y > 0.6:
		return "%s mûr" % NOMS[nom]
	if e.x < 0.25:
		return "%s : jeunes pousses ou chaumes" % NOMS[nom]
	return "%s vert, %d %% de sa hauteur" % [NOMS[nom], int(e.x * 100.0)]
