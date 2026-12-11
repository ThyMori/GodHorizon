# Pierres à ramasser (1.89.0, demande de Thierry : « les pierres ne peuvent se ramasser que dans la nature, selon la tuile
# où l'on se trouve on peut en trouver entre 0 et plus »). Logique pure, sans accès au jeu : le nombre de pierres posées
# sur une tuile de 8 m dépend de l'habitat du sol (noyau/herbes_medicinales.gd : roche, prairie, forêt, rive…) et de la
# place elle-même (tirage fixe : la même tuile a toujours le même nombre de pierres). Rien en ville, sur les routes pavées,
# dans l'eau ni dans la glace.
extends RefCounted

## Côté d'une tuile (m).
const TUILE := 8.0
## Jours réels avant que les pierres ramassées d'une tuile soient revenues (un éboulis, une crue, un labour).
const RETOUR_JOURS := 10.0

## Chances de 0, 1, 2… pierres par habitat (somme 1). Le tirage de la tuile choisit dans cette échelle.
const ECHELLES := {
	"roche": [0.05, 0.10, 0.15, 0.20, 0.20, 0.15, 0.10, 0.05],
	"rive": [0.25, 0.25, 0.20, 0.15, 0.10, 0.05],
	"lande": [0.45, 0.25, 0.15, 0.10, 0.05],
	"prairie": [0.65, 0.22, 0.09, 0.04],
	"champ": [0.55, 0.25, 0.12, 0.08],
	"foret": [0.60, 0.25, 0.10, 0.05],
	"verger": [0.70, 0.20, 0.10],
	"humide": [0.80, 0.15, 0.05],
	"chemin": [0.60, 0.30, 0.10],
}


## Logique pure : tirage fixe (0 à 1) d'une tuile (indices entiers). Même tuile, même tirage.
static func tirage(i: int, j: int) -> float:
	var h: int = (i * 73856093) ^ (j * 19349663) ^ 0x5bd1e995
	h = (h ^ (h >> 13)) * 1274126177
	h = h ^ (h >> 16)
	return float(h & 0xffff) / 65536.0


## Logique pure : nombre de pierres posées sur la tuile (i, j) pour cet habitat (0 : aucune, ou rien à ramasser ici).
static func nombre(habitat: String, i: int, j: int) -> int:
	if not ECHELLES.has(habitat):
		return 0                                          # ville, glace, eau… : pas de pierres à ramasser
	var echelle: Array = ECHELLES[habitat]
	var u := tirage(i, j)
	var cumul := 0.0
	for k: int in echelle.size():
		cumul += float(echelle[k])
		if u < cumul:
			return k
	return echelle.size() - 1


## Logique pure : tuile (i, j) d'une position géographique.
static func tuile(lat: float, lon: float) -> Vector2i:
	var pas := TUILE / 111320.0                           # degrés de latitude pour une tuile
	return Vector2i(floori(lat / pas), floori(lon * cos(deg_to_rad(lat)) / pas))


## Logique pure : pierres encore là sur la tuile (posées moins les ramassées, depuis le retour s'il a eu lieu).
static func restantes(posees: int, prises: int, depuis_jours: float) -> int:
	if depuis_jours >= RETOUR_JOURS:
		return posees
	return maxi(0, posees - prises)
