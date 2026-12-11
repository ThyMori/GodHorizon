# Neige au sol (1.50.0, logique pure, sans affichage). Deux sources mêlées :
# - le climat (noyau/climat.gd) : neiges éternelles au-dessus de `limite_neige`, et l'hiver la neige descend
#   d'autant plus bas que l'hiver est avancé (`descente_neige`, à partir de `seuil_hiver`) : en décembre à
#   Canéjan, neige au-dessus de ≈ 1 000 m ; en Russie ou en Laponie, tout l'hiver jusqu'en plaine ;
# - la météo réelle des dernières heures (noyau/meteo.gd, série d'Open-Meteo : chutes de neige en cm,
#   température) : la neige tombée s'entasse et fond quand il fait plus de 0 °C (fonte par degré-heure).
# Le résultat sert aux shaders : une altitude (au-dessus : blanc) et une part « partout » (neige récente).
extends RefCounted

const FONTE := 0.12                                       # cm de neige fondue par heure et par degré au-dessus de 0 °C
const PLEIN := 4.0                                        # cm à partir desquels le sol est tout blanc
const FONDU := 150.0                                      # m de transition de part et d'autre de la limite


## Logique pure : force de l'hiver au jour j de l'hémisphère nord (1 mi-janvier, 0 mi-juillet).
static func hiver(j: float) -> float:
	return 0.5 + 0.5 * cos(TAU * (j - 15.0) / 365.0)


## Logique pure : altitude (m) au-dessus de laquelle le sol est enneigé d'après le climat, au jour j (du
## lieu) dans un biome. Très haut (99 999) : pas de neige.
static func ligne_climat(j: float, b: Dictionary) -> float:
	var limite := float(b.get("limite_neige", 99999.0))   # neiges éternelles
	var descente := float(b.get("descente_neige", 0.0))   # de combien elle descend au cœur de l'hiver
	var seuil := float(b.get("seuil_hiver", 0.6))         # force de l'hiver où elle commence à descendre
	var part := smoothstep(seuil, minf(seuil + 0.2, 1.0), hiver(j))   # 0 : pas encore, 1 : au plus bas
	return limite - descente * part


## Logique pure : épaisseur de neige (cm) à l'instant t d'après une série heure par heure (instants en s,
## chutes de neige en cm par heure, températures en °C) : on entasse les chutes et on fait fondre quand il
## fait plus de 0 °C, du début de la série jusqu'à t. NAN ignorés.
static func epaisseur(temps: PackedFloat64Array, chutes: PackedFloat32Array, temperatures: PackedFloat32Array, t: float) -> float:
	var cm := 0.0
	for k: int in range(1, mini(temps.size(), mini(chutes.size(), temperatures.size()))):
		if temps[k - 1] >= t:
			break                                         # on s'arrête à l'instant du jeu
		var pas := temps[k] - temps[k - 1]                # durée du pas (1 h en général), en s
		var part := clampf((t - temps[k - 1]) / maxf(pas, 1.0), 0.0, 1.0)   # (1.88.0) heure en cours : seulement la part écoulée (pas de saut)
		var chute := chutes[k] if not is_nan(chutes[k]) else 0.0
		var temperature := temperatures[k] if not is_nan(temperatures[k]) else 0.0
		cm += chute * part                                # la neige tombée s'entasse peu à peu
		cm = maxf(0.0, cm - maxf(temperature, 0.0) * FONTE * pas / 3600.0 * part)   # et fond au-dessus de 0 °C
	return cm


## Logique pure : part de sol blanc (0-1) pour une épaisseur de neige récente (cm) ; courbe douce (1.88.0).
static func part_recente(cm: float) -> float:
	return smoothstep(0.0, 1.0, clampf(cm / PLEIN, 0.0, 1.0))


## Logique pure (1.88.0) : neige d'essai (météo « neige » de la console) : s'entasse (CHUTE_TEST cm/h de jeu) ou
## fond (FONTE_TEST cm/h) pendant `heures` heures de jeu ; plus lente que la réalité pour rester lisible.
const CHUTE_TEST := 0.8
const FONTE_TEST := 0.5
static func neige_d_essai(cm: float, chute: bool, heures: float) -> float:
	return maxf(0.0, cm + (CHUTE_TEST if chute else -FONTE_TEST) * heures)


## Logique pure : neige à une altitude h (m) : 0-1, d'après la ligne du climat et la neige récente.
static func couverture(h: float, ligne: float, recente: float) -> float:
	return maxf(smoothstep(ligne - FONDU, ligne + FONDU, h), recente)
