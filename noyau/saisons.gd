# Saisons de la végétation (1.46.0, logique pure, sans affichage) : à partir du jour de l'année « du lieu »
# (noyau/fruits.gd, `jour_du_lieu` : l'hémisphère sud a six mois de décalage), dit où en sont les feuillus
# (bourgeons, vert, jaune-roux, chute, nus), l'herbe (tendre, sèche, terne), les fougères et la couleur du
# sol vu de loin. Calendrier d'un climat tempéré océanique (Canéjan) : les biomes (étape suivante) le
# changeront selon le climat réel du lieu.
# 1.49.0 : chaque fonction prend le biome du lieu (noyau/climat.gd) : printemps et automne décalés, feuillus
# toujours verts, saison sèche (été méditerranéen, hiver tropical), aridité, hiver sans herbe terne.
extends RefCounted

## Feuillus (jours de l'hémisphère nord, 1er janvier = 0) : bourgeons [début, feuilles pleines],
## jaunissement [début, fin], chute [début, fin]. Chaque arbre a son avance ou son retard (ECART_ARBRES).
const DEBOURRE := Vector2(95.0, 125.0)                     # début avril → début mai
const JAUNIT := Vector2(268.0, 303.0)                      # fin septembre → fin octobre
const CHUTE := Vector2(293.0, 335.0)                       # fin octobre → début décembre
const ECART_ARBRES := 20.0                                 # jours d'écart entre l'arbre le plus précoce et le plus tardif
const AN := 365.0                                         # jours d'une année (calendrier)
const RAMURE := 0.38                                       # part de la couronne encore dessinée quand l'arbre est nu (les branches)


# Monte de 0 à 1 entre a et b (jours).
static func _rampe(a: float, b: float, j: float) -> float:
	return clampf((j - a) / (b - a), 0.0, 1.0)


# Fenêtre de l'année : monte entre a et b, reste à 1, redescend entre c et d (jours ; peut passer le
# 31 décembre, ex. saison sèche tropicale de novembre à avril : [320, 360, 60, 120]).
static func _fenetre(f: Array, j: float) -> float:
	var a := float(f[0])
	var b := float(f[1])
	var c := float(f[2])
	var d := float(f[3])
	if b < a: b += AN                                     # chaque borne après la précédente (année suivante)
	if c < b: c += AN
	if d < c: d += AN
	var meilleur := 0.0
	for decale: float in [-AN, 0.0, AN]:                  # le jour, l'an d'avant ou d'après
		var x := j + decale
		meilleur = maxf(meilleur, _rampe(a, b, x) * (1.0 - _rampe(c, d, x)))
	return meilleur


## (1.49.0) Logique pure : calendrier des feuillus d'un biome (noyau/climat.gd) → [bourgeons, jaunissement,
## chute] (Vector2 de jours). Feuillus toujours verts : bornes hors de l'année (jamais nus).
static func calendrier(b: Dictionary) -> Array[Vector2]:
	if not bool(b.get("caduc", true)):
		return [Vector2(-400.0, -399.0), Vector2(900.0, 901.0), Vector2(900.0, 901.0)]
	var pr := float(b.get("printemps", 0.0))              # retard (+) ou avance (−) du printemps
	var au := float(b.get("automne", 0.0))                # retard (+) ou avance (−) de l'automne
	return [DEBOURRE + Vector2(pr, pr), JAUNIT + Vector2(au, au), CHUTE + Vector2(au, au)]


## Logique pure : feuillus au jour j (du lieu) dans un biome (vide : Canéjan) → Vector3(part des feuilles
## 0-1, automne 0-1 : 0 vert, 1 jaune-roux, jeunes feuilles 0-1 : vert tendre du printemps). Le même calcul
## est refait par arbre dans monde/arbre.gdshader (avec l'écart propre à chaque arbre) ; celui-ci sert aux
## textes et au sol de loin.
static func feuillus(j: float, b: Dictionary = {}) -> Vector3:
	var c := calendrier(b)
	var feuilles := _rampe(c[0].x, c[0].y, j) * (1.0 - _rampe(c[2].x, c[2].y, j))
	var automne := _rampe(c[1].x, c[1].y, j)
	var tendre := _rampe(c[0].x, c[0].y, j) * (1.0 - _rampe(c[0].y + 10.0, c[0].y + 45.0, j))
	return Vector3(feuilles, automne, tendre)


## Logique pure : herbe au jour j dans un biome → Vector3(tendre 0-1 : pousse du printemps, vert vif ;
## sèche 0-1 : jaunie par la saison sèche ou l'aridité ; terne 0-1 : herbe d'hiver, sombre et grise).
static func herbe(j: float, b: Dictionary = {}) -> Vector3:
	var pr := float(b.get("printemps", 0.0))
	var au := float(b.get("automne", 0.0))
	var tendre := _rampe(70.0 + pr, 105.0 + pr, j) * (1.0 - _rampe(140.0 + pr, 175.0 + pr, j))   # mi-mars → mi-juin à Canéjan
	if float(b.get("hiver", 1.0)) < 0.05:
		tendre = 0.0                                      # pas de printemps sous les tropiques
	tendre *= 1.0 - float(b.get("aride", 0.0))            # désert : à peine un verdissement
	var f: Array = b.get("secheresse", [175.0, 215.0, 255.0, 290.0])   # saison sèche (Canéjan : juillet-août)
	var seche := _fenetre(f, j) * float(b.get("force_seche", 1.0))
	seche = clampf(maxf(seche, float(b.get("aride", 0.0))), 0.0, 1.6)   # désert, steppe : sèche toute l'année
	var terne := maxf(1.0 - _rampe(55.0 + pr, 95.0 + pr, j), _rampe(310.0 + au, 350.0 + au, j)) * float(b.get("hiver", 1.0))   # novembre → mars à Canéjan
	return Vector3(tendre, seche, clampf(terne, 0.0, 1.4))


## Logique pure : fougères (aigle) au jour j → part de vert 0-1 (crosses en avril-mai, rousses dès
## octobre, sèches et brunes tout l'hiver : elles restent debout). Sans hiver : toujours vertes.
static func fougeres(j: float, b: Dictionary = {}) -> float:
	if float(b.get("hiver", 1.0)) < 0.5:
		return 1.0                                        # climat sans vrai hiver : fougères vertes
	var pr := float(b.get("printemps", 0.0))
	var au := float(b.get("automne", 0.0))
	return _rampe(105.0 + pr, 150.0 + pr, j) * (1.0 - _rampe(258.0 + au, 298.0 + au, j))


## Logique pure : couleur du sol vu de loin (forêts, prairies : là où il n'y a plus d'arbres ni d'herbe
## dessinés) → Vector3(automne 0-1 : roux, hiver 0-1 : brun gris des bois nus, sèche 0-1 : paille).
static func sol(j: float, b: Dictionary = {}) -> Vector3:
	var f := feuillus(j, b)
	var automne := f.y * f.x                               # roux tant que les feuilles sont là
	var hiver := (1.0 - f.x) * (1.0 - float(b.get("resineux", 0.5)) * 0.6)   # bois nus (moins là où les conifères dominent)
	return Vector3(automne, hiver, herbe(j, b).y)


## Logique pure : nom de la saison de la végétation au jour j (commande « saison »).
static func nom(j: float, b: Dictionary = {}) -> String:
	var f := feuillus(j, b)
	if not bool(b.get("caduc", true)):
		return "saison sèche : herbe jaunie" if herbe(j, b).y > 0.3 else "feuillus toujours verts, herbe verte"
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
	if herbe(j, b).y > 0.3:
		return "saison sèche : herbe jaunie"
	return "été : tout est vert"
