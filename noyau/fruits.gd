# Fleurs, fruits et baies au vrai calendrier (1.26.0, logique pure, sans affichage) : pour chaque espèce,
# les jours de l'année (hémisphère nord) où elle fleurit, où ses fruits apparaissent (verts) puis
# mûrissent, et quand ils tombent. Hémisphère sud : six mois de décalage. Rien en hiver.
# Le jour vient de l'instant du jeu (temps.maintenant(), en UTC) : la saison réelle, même hors ligne.
extends RefCounted

const AN_JOURS := 365.2425                                # longueur moyenne d'une année (jours)
const FONDU := 7.0                                        # jours pour que les fleurs s'ouvrent ou tombent
## Espèces : fleurs [début, fin], « verts » = jour où les fruits verts se voient, mûrs [début, fin]
## (jours de l'année dans l'hémisphère nord, 1er janvier = 0). Vers le climat de Canéjan / de la France.
const ESPECES := {
	"pommier": {"fleurs": [105, 135], "verts": 165, "murs": [245, 300]},     # pommier sauvage : avril-mai, pommes septembre-octobre
	"poirier": {"fleurs": [92, 115], "verts": 155, "murs": [230, 275]},      # poirier sauvage : avril, poires fin août-septembre
	"merisier": {"fleurs": [95, 120], "verts": 130, "murs": [165, 195]},     # merisier : avril, cerises mi-juin à mi-juillet
	"chataignier": {"fleurs": [165, 195], "verts": 200, "murs": [265, 300]}, # châtaignier : chatons en juin-juillet, châtaignes en octobre
	"ronce": {"fleurs": [155, 200], "verts": 185, "murs": [215, 260]},       # ronce : fleurs juin-juillet, mûres août-septembre
	"vigne": {"fleurs": [150, 165], "verts": 175, "murs": [240, 280]},      # vigne : fleurs discrètes en juin, raisin mûr en septembre (vendanges)
	"genet": {"fleurs": [105, 160], "verts": 999, "murs": [999, 999]},      # genêt à balais : fleurs jaunes d'avril à début juin (gousses non montrées)
	"ajonc": {"fleurs": [40, 135], "verts": 999, "murs": [999, 999]},       # ajonc : fleurs jaunes de février à mi-mai
	"bruyere": {"fleurs": [205, 265], "verts": 999, "murs": [999, 999]},    # bruyère : fleurs mauves de fin juillet à septembre
}
## Feuillage des plantes caduques de la strate basse (1.27.1) : débourrement [début, feuilles pleines],
## jaunissement [début, fin], chute [début, fin] (jours de l'hémisphère nord). Vigne : avril à novembre.
const FEUILLAGES := {
	"vigne": {"debourre": [95, 135], "jaunit": [280, 305], "chute": [300, 330]},
	"roseau": {"debourre": [100, 160], "jaunit": [265, 310], "chute": [366, 367]},   # (1.28.0) pousses vertes d'avril à juin ; tiges sèches qui restent debout tout l'hiver
}
const FRUITIERS := ["pommier", "poirier", "merisier", "chataignier"]   # arbres fruitiers de la forêt
const VERGERS := ["pommier", "pommier", "pommier", "poirier", "merisier"]   # vergers : surtout des pommiers


## Logique pure : jour de l'année (0 = 1er janvier, en UTC) à cet instant (s depuis 1970).
static func jour(instant: float) -> float:
	return fposmod(instant / 86400.0, AN_JOURS)           # 1970 commence un 1er janvier


## Logique pure : jour « de l'hémisphère nord » qui vaut pour ce lieu (sud : six mois plus loin).
static func jour_du_lieu(instant: float, lat: float) -> float:
	var j := jour(instant)
	if lat < 0.0:
		j = fposmod(j + AN_JOURS * 0.5, AN_JOURS)
	return j


# Monte de 0 à 1 entre a et b (jours).
static func _rampe(a: float, b: float, j: float) -> float:
	return clampf((j - a) / (b - a), 0.0, 1.0)


## Logique pure : état d'une espèce au jour j (du lieu) → Vector3(fleurs 0-1, fruits 0-1, maturité 0-1).
## fruits = 0 avant les fruits verts et une fois tombés ; maturité 0 = vert, 1 = mûr.
static func etat(espece: String, j: float) -> Vector3:
	var e: Dictionary = ESPECES[espece]
	var f: Array = e["fleurs"]
	var m: Array = e["murs"]
	var f0 := float(f[0])
	var f1 := float(f[1])
	var verts := float(e["verts"])
	var m0 := float(m[0])
	var m1 := float(m[1])
	var fleurs := _rampe(f0 - FONDU, f0, j) * (1.0 - _rampe(f1, f1 + FONDU, j))
	var fruits := _rampe(verts - 10.0, verts, j) * (1.0 - _rampe(m1, m1 + 12.0, j))
	var mur := _rampe(m0 - 15.0, m0, j)
	return Vector3(fleurs, fruits, mur)


## Logique pure : feuillage d'une espèce caduque au jour j (du lieu) → Vector2(part des feuilles 0-1,
## automne 0-1 : 0 vert, 1 jaune-roux). Rien en hiver.
static func feuillage(espece: String, j: float) -> Vector2:
	var e: Dictionary = FEUILLAGES[espece]
	var d: Array = e["debourre"]
	var ja: Array = e["jaunit"]
	var ch: Array = e["chute"]
	var part := _rampe(float(d[0]), float(d[1]), j) * (1.0 - _rampe(float(ch[0]), float(ch[1]), j))
	return Vector2(part, _rampe(float(ja[0]), float(ja[1]), j))


## Logique pure : texte court de l'état d'une espèce (commande fruits).
static func texte(espece: String, j: float) -> String:
	var s := etat(espece, j)
	if s.x > 0.2:
		return "%s en fleurs" % espece
	if s.y > 0.2:
		return "%s : fruits %s" % [espece, "mûrs" if s.z > 0.8 else ("qui mûrissent" if s.z > 0.1 else "verts")]
	return "%s : rien" % espece
