# Saisons de la végétation (1.46.0, logique pure, sans affichage) : à partir du jour de l'année « du lieu »
# (noyau/fruits.gd, `jour_du_lieu` : l'hémisphère sud a six mois de décalage), dit où en sont les feuillus
# (bourgeons, vert, jaune-roux, chute, nus), l'herbe (tendre, sèche, terne), les fougères et la couleur du
# sol vu de loin. Calendrier d'un climat tempéré océanique (Canéjan) : les biomes (étape suivante) le
# changeront selon le climat réel du lieu.
extends RefCounted

## Feuillus (jours de l'hémisphère nord, 1er janvier = 0) : bourgeons [début, feuilles pleines],
## jaunissement [début, fin], chute [début, fin]. Chaque arbre a son avance ou son retard (ECART_ARBRES).
const DEBOURRE := Vector2(95.0, 125.0)                     # début avril → début mai
const JAUNIT := Vector2(268.0, 303.0)                      # fin septembre → fin octobre
const CHUTE := Vector2(293.0, 335.0)                       # fin octobre → début décembre
const ECART_ARBRES := 20.0                                 # jours d'écart entre l'arbre le plus précoce et le plus tardif
const RAMURE := 0.38                                       # part de la couronne encore dessinée quand l'arbre est nu (les branches)


# Monte de 0 à 1 entre a et b (jours).
static func _rampe(a: float, b: float, j: float) -> float:
	return clampf((j - a) / (b - a), 0.0, 1.0)


## Logique pure : feuillus au jour j (du lieu) → Vector3(part des feuilles 0-1, automne 0-1 : 0 vert,
## 1 jaune-roux, jeunes feuilles 0-1 : vert tendre du printemps). Le même calcul est refait par arbre dans
## monde/arbre.gdshader (avec l'écart propre à chaque arbre) ; celui-ci sert aux textes et au sol de loin.
static func feuillus(j: float) -> Vector3:
	var feuilles := _rampe(DEBOURRE.x, DEBOURRE.y, j) * (1.0 - _rampe(CHUTE.x, CHUTE.y, j))
	var automne := _rampe(JAUNIT.x, JAUNIT.y, j)
	var tendre := _rampe(DEBOURRE.x, DEBOURRE.y, j) * (1.0 - _rampe(DEBOURRE.y + 10.0, DEBOURRE.y + 45.0, j))
	return Vector3(feuilles, automne, tendre)


## Logique pure : herbe au jour j → Vector3(tendre 0-1 : pousse du printemps, vert vif ; sèche 0-1 :
## jaunie par l'été ; terne 0-1 : herbe d'hiver, sombre et grise). Les pluies d'automne la font reverdir.
static func herbe(j: float) -> Vector3:
	var tendre := _rampe(70.0, 105.0, j) * (1.0 - _rampe(140.0, 175.0, j))   # mi-mars → mi-juin
	var seche := _rampe(175.0, 215.0, j) * (1.0 - _rampe(255.0, 290.0, j))   # fin juin → mi-octobre, au plus en août
	var terne := maxf(1.0 - _rampe(55.0, 95.0, j), _rampe(310.0, 350.0, j))  # novembre → mars
	return Vector3(tendre, seche, terne)


## Logique pure : fougères (aigle) au jour j → part de vert 0-1 (crosses en avril-mai, rousses dès
## octobre, sèches et brunes tout l'hiver : elles restent debout).
static func fougeres(j: float) -> float:
	return _rampe(105.0, 150.0, j) * (1.0 - _rampe(258.0, 298.0, j))


## Logique pure : couleur du sol vu de loin (forêts, prairies : là où il n'y a plus d'arbres ni d'herbe
## dessinés) → Vector3(automne 0-1 : roux, hiver 0-1 : brun gris des bois nus, sèche 0-1 : paille d'été).
static func sol(j: float) -> Vector3:
	var f := feuillus(j)
	var automne := f.y * f.x                               # roux tant que les feuilles sont là
	var hiver := 1.0 - f.x                                 # bois nus (feuilles tombées ou pas encore sorties)
	return Vector3(automne, hiver, herbe(j).y)


## Logique pure : nom de la saison de la végétation au jour j (commande « saison »).
static func nom(j: float) -> String:
	var f := feuillus(j)
	if f.x < 0.05:
		return "hiver : feuillus nus, herbe terne"
	if f.x < 0.95 and j < 200.0:
		return "printemps : bourgeons, jeunes feuilles"
	if f.z > 0.3:
		return "printemps : feuilles tendres, herbe qui pousse"
	if f.y > 0.05 and f.x < 0.95:
		return "automne : les feuilles tombent"
	if f.y > 0.05:
		return "automne : les feuilles jaunissent"
	if herbe(j).y > 0.3:
		return "été : herbe qui sèche"
	return "été : tout est vert"
