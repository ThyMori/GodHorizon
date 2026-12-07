# Âge des arbres (1.25.0, logique pure, sans affichage) : stades repris de Wurm (rejets, jeune, mature,
# vieux, très vieux, suranné, flétri), calculés seulement d'après l'instant du jeu (temps.maintenant(),
# en UTC) et un décalage propre à chaque place d'arbre. Rien à sauvegarder : le même instant donne
# toujours la même forêt, et elle continue de vieillir pendant qu'on ne joue pas (même hors ligne).
# - Chaque place vit des « générations » successives : un arbre pousse, vieillit, meurt debout (flétri),
#   puis des rejets repartent de la souche et la génération suivante commence.
# - Le temps des arbres va plus vite que le vrai : « vitesse » (forêt : 52,2 par défaut = un an d'arbre
#   par semaine réelle, façon Wurm ; fruitiers et baies : 12 = un an par mois, pour plus tard).
extends RefCounted

const AN := 365.25 * 86400.0                              # secondes dans une année
const VITESSE_FORET := 365.25 / 7.0                      # forêt : un an d'arbre par semaine réelle (choix de Thierry, « façon Wurm »)
const VITESSE_FRUITIERS := 12.0                           # fruitiers et buissons à baies : 1 mois réel = 1 an

enum { REJETS, JEUNE, MATURE, VIEUX, TRES_VIEUX, SURANNE, FLETRI }   # les stades, dans l'ordre de la vie
const NOMS := ["rejets", "jeune", "mature", "vieux", "très vieux", "suranné", "flétri"]
## Début de chaque stade, en part de la vie (0 = rejets sur la souche, 1 = fin du flétri).
const DEBUTS := [0.0, 0.04, 0.15, 0.45, 0.7, 0.85, 0.93]


## Logique pure : années d'arbre écoulées depuis 1970 à cet instant (s, UTC), à cette vitesse.
static func annees(instant: float, vitesse: float) -> float:
	return instant * vitesse / AN


## Logique pure : où en est une place d'arbre. vie = durée d'une génération (années), decalage (0-1) =
## propre à la place (les arbres ne naissent pas tous ensemble). Rend [génération, stade, part du stade
## écoulée (0-1), part de la vie écoulée (0-1)].
static func etat(ans: float, vie: float, decalage: float) -> Array:
	var cycle := ans / vie + decalage                     # nombre de vies écoulées
	var generation := floori(cycle)                       # numéro de la génération en cours
	var t := cycle - generation                           # part de la vie écoulée
	var stade := stade_de(t)
	var debut: float = DEBUTS[stade]
	var fin: float = DEBUTS[stade + 1] if stade + 1 < DEBUTS.size() else 1.0
	return [generation, stade, (t - debut) / (fin - debut), t]


## Logique pure : le stade d'une part de vie t (0-1).
static func stade_de(t: float) -> int:
	var s := 0
	for k: int in DEBUTS.size():
		if t >= float(DEBUTS[k]):
			s = k
	return s


## Logique pure : années d'arbre avant le prochain changement de stade.
static func avant_changement(ans: float, vie: float, decalage: float) -> float:
	var cycle := ans / vie + decalage
	var t := cycle - floorf(cycle)
	var stade := stade_de(t)
	var fin: float = DEBUTS[stade + 1] if stade + 1 < DEBUTS.size() else 1.0
	return (fin - t) * vie


## Logique pure : taille de l'arbre (part de sa taille adulte, 0-1) selon le stade et la part écoulée.
static func taille(stade: int, part: float) -> float:
	match stade:
		REJETS:
			return 1.0                                    # (la souche garde la taille du mort ; pousses à part)
		JEUNE:
			return lerpf(0.06, 0.4, part)                 # semis puis jeune arbre
		MATURE:
			return lerpf(0.4, 0.92, sqrt(part))           # pousse vite puis ralentit
		VIEUX:
			return lerpf(0.92, 1.0, part)
		_:
			return 1.0                                    # très vieux, suranné, flétri : taille finale
