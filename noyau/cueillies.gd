# Places cueillies (1.41.0, jalon « survivre une nuit ») : chaque ronce, cep ou arbre fruitier est
# à une place fixe de la grille du monde (latitude, longitude) ; quand on y cueille, la place est
# notée avec l'instant (UTC) de la cueillette. Ses fruits ne s'affichent plus jusqu'à ce qu'ils
# repoussent (REPOUSSE), même quand le jeu est fermé. Gardé dans la sauvegarde ([monde] cueillies).
# Logique pure, partagée par l'herbe, la forêt, la cueillette et la sauvegarde (variable de classe).
extends RefCounted

const FRUITS := preload("res://noyau/fruits.gd")          # calendrier des fruits

## Durée (s) avant que les fruits d'une place cueillie repoussent, par espèce (nature rapide, façon Wurm).
const REPOUSSE := {"ronce": 2.0 * 86400.0, "vigne": 4.0 * 86400.0, "pommier": 6.0 * 86400.0,
	"poirier": 6.0 * 86400.0, "merisier": 4.0 * 86400.0, "chataignier": 6.0 * 86400.0,
	"bois_mort": 1.0 * 86400.0}                           # (1.43.0) des branches retombent au pied de l'arbre mort

## Places cueillies : clé (texte) → [instant de la cueillette (s), espèce, latitude, longitude].
static var places := {}


## Logique pure : vrai si les fruits de l'espèce sont mûrs (bons à cueillir) à ce jour de l'année du lieu.
static func murs(espece: String, jour: float) -> bool:
	var s := FRUITS.etat(espece, jour)                    # fleurs, fruits, maturité
	return s.y > 0.2 and s.z > 0.8                        # fruits présents (comme l'affichage) et mûrs


## Logique pure : clé d'une place (« sorte » : h pour la strate basse, a pour un arbre ; g : génération).
static func cle(sorte: String, i: int, j: int, g: int = 0) -> String:
	return "%s:%d:%d:%d" % [sorte, i, j, g]


## Vrai si la place a été cueillie et que ses fruits n'ont pas encore repoussé à cet instant.
static func cueillie(c: String, instant: float) -> bool:
	if not places.has(c):
		return false                                      # jamais cueillie (ou repoussée et oubliée)
	var p: Array = places[c]
	var quand: float = p[0]
	var espece: String = p[1]
	return instant - quand < float(REPOUSSE.get(espece, 86400.0)) and instant >= quand   # (temps de test reculé : repoussée)


## Note une cueillette.
static func noter(c: String, espece: String, instant: float, lat: float, lon: float) -> void:
	places[c] = [instant, espece, lat, lon]


## Oublie les places dont les fruits ont repoussé ; rend leurs [latitude, longitude] (blocs à replanter).
static func nettoyer(instant: float) -> Array[Vector2]:
	var repoussees: Array[Vector2] = []
	for c: String in places.keys():
		if not cueillie(c, instant):
			var p: Array = places[c]
			repoussees.append(Vector2(float(p[2]), float(p[3])))
			places.erase(c)
	return repoussees
