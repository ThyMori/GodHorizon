# Arbres abattus (1.73.0, logique pure + registre) : chaque arbre est à une place fixe de la grille de la forêt
# (numéros i, j, comme noyau/cueillies.gd). Quand on en abat un, la place est notée avec l'instant (UTC) :
# il reste d'abord une souche (SOUCHE_S), puis un jeune arbre repousse en CROISSANCE_S (nature rapide, façon
# Wurm), puis la place reprend la vie normale de la forêt (âge calculé, noyau/age_arbres.gd). Même jeu fermé :
# tout se calcule d'après l'instant. Gardé dans la sauvegarde ([monde] abattus).
extends RefCounted

## Durée (s, temps réel) pendant laquelle il ne reste que la souche.
const SOUCHE_S := 3.0 * 86400.0
## Durée (s) de la repousse, de 6 % à toute la taille de l'arbre.
const CROISSANCE_S := 21.0 * 86400.0

## Places abattues : clé (« i:j ») → [instant (s), latitude, longitude].
static var places := {}


## Logique pure : clé d'une place.
static func cle(i: int, j: int) -> String:
	return "%d:%d" % [i, j]


## Secondes écoulées depuis l'abattage de cette place ; -1 si elle n'est pas (ou plus) abattue.
static func ecoule(c: String, instant: float) -> float:
	if not places.has(c):
		return -1.0
	var t := instant - float((places[c] as Array)[0])
	if t < 0.0 or t >= SOUCHE_S + CROISSANCE_S:
		return -1.0                                       # (temps de test reculé, ou repoussé en entier)
	return t


## Logique pure : part de la taille normale à t secondes après l'abattage (0 : souche ; ensuite 0,06 à 1).
static func facteur(t: float) -> float:
	if t < SOUCHE_S:
		return 0.0
	return lerpf(0.06, 1.0, clampf((t - SOUCHE_S) / CROISSANCE_S, 0.0, 1.0))


## Logique pure : secondes avant que l'aspect de la place change nettement (souche → pousse, puis par étapes).
static func avant_changement(t: float) -> float:
	if t < SOUCHE_S:
		return SOUCHE_S - t + 1.0
	return 6.0 * 3600.0                                   # la pousse grandit : bloc replanté toutes les 6 h


## Note un abattage.
static func noter(c: String, instant: float, lat: float, lon: float) -> void:
	places[c] = [instant, lat, lon]


## Oublie les places repoussées en entier ; rend leurs [latitude, longitude] (blocs à replanter).
static func nettoyer(instant: float) -> Array[Vector2]:
	var finies: Array[Vector2] = []
	for c: String in places.keys():
		if ecoule(c, instant) < 0.0:
			var p: Array = places[c]
			finies.append(Vector2(float(p[1]), float(p[2])))
			places.erase(c)
	return finies
