# Jets de dés (1.88.0, système « BRP simplifié » choisi par Thierry) : logique pure, sans accès au jeu.
# On lance un d100 et on réussit s'il est sous la chance d'agir. La chance vient du niveau de la compétence
# (0 à 100, noyau/artisanat.gd) : à un niveau 0 on a déjà la chance « de base » de l'action, à 100 on plafonne à 95 %.
# Règles : 1 à 5 réussit toujours, 96 à 100 rate toujours ; réussite critique = dé ≤ un cinquième de la chance
# (au moins 1) ; maladresse = dé ≥ 96 quand la chance est sous 50, sinon 100 seulement.
extends RefCounted

## Les quatre issues d'un jet.
const CRITIQUE := "critique"
const REUSSITE := "reussite"
const ECHEC := "echec"
const MALADRESSE := "maladresse"

## Libellés français.
const LIBELLES := {CRITIQUE: "réussite critique", REUSSITE: "réussite", ECHEC: "échec", MALADRESSE: "maladresse"}


## Chance d'agir (1 à 95, en %) : « base » au niveau 0, 95 % (plafond) au niveau 100, « malus » en points (action difficile).
static func chance(niveau: float, base: float, malus: float = 0.0) -> int:
	var c := base + (100.0 - base) * clampf(niveau, 0.0, 100.0) / 100.0 - malus
	return clampi(roundi(c), 1, 95)


## Issue d'un dé (1 à 100) face à une chance (%).
static func issue(de: int, chance_pct: int) -> String:
	if de <= 5 or de <= chance_pct:                        # 1-5 passe toujours (96-100 ne passe jamais, la chance est ≤ 95)
		return CRITIQUE if de <= maxi(1, int(chance_pct / 5.0)) else REUSSITE
	if de >= 96 and (chance_pct < 50 or de == 100):
		return MALADRESSE
	return ECHEC


## Vrai si l'issue est une réussite (simple ou critique).
static func reussi(i: String) -> bool:
	return i == CRITIQUE or i == REUSSITE


## Phrase des dés : « d100 = 34 pour 52 % : réussite ».
static func texte(nom: String, de: int, chance_pct: int, i: String) -> String:
	return "%s : d100 = %d (il fallait %d ou moins) → %s" % [nom, de, chance_pct, str(LIBELLES[i])]
