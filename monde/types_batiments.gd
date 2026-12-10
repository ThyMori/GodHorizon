# Types de bâtiments (1.37.0) : logique pure, sans nœud. Les tuiles OSM (OpenMapTiles) ne disent pas ce qu'est un
# bâtiment : la couche « building » n'a que sa forme et sa hauteur. On devine le type d'après trois indices :
# un point d'intérêt posé dans son contour (hôpital, hôtel, école, lieu de culte, château, commerce…), la zone
# dessous (habitat, industrie, commerce) et sa taille. Chaque type suit un gabarit d'intérieur (plan_interieur.gd) :
# maison (pièces découpées selon la forme), couloir (chambres, bureaux ou logements en enfilade de part et
# d'autre), halle (un grand volume, avec une bande de bureaux ou de réserves).
extends RefCounted

enum { MAISON, IMMEUBLE, BUREAUX, HOTEL, HOPITAL, ECOLE, CHATEAU, HANGAR, COMMERCE, EGLISE, MAIRIE }   # types (1.58.0 : mairie)
enum { G_MAISON, G_COULOIR, G_HALLE }                    # gabarits

## Nom de chaque type (commande « batiments »), dans l'ordre de l'énumération.
const NOMS := ["maison", "immeuble", "bureaux", "hôtel", "hôpital", "école", "château", "hangar", "commerce", "lieu de culte", "mairie"]

## Gabarit de chaque type, dans l'ordre de l'énumération.
const GABARITS := [G_MAISON, G_COULOIR, G_COULOIR, G_COULOIR, G_COULOIR, G_COULOIR, G_COULOIR, G_HALLE, G_HALLE, G_HALLE, G_COULOIR]

## Largeur des pièces le long du couloir (m), dans l'ordre de l'énumération (0 = sans objet).
const MODULES := [0.0, 6.0, 4.5, 3.6, 4.0, 7.0, 6.0, 4.0, 6.0, 0.0, 5.0]

## Classes et sous-classes de points d'intérêt OpenMapTiles (couche « poi ») → type. La sous-classe est la valeur
## OSM d'origine (amenity, tourism, historic…), la classe un regroupement d'OpenMapTiles.
const POI := {
	"hospital": HOPITAL, "clinic": HOPITAL, "nursing_home": HOPITAL, "doctors": HOPITAL,
	"lodging": HOTEL, "hotel": HOTEL, "hostel": HOTEL, "motel": HOTEL, "guest_house": HOTEL,
	"school": ECOLE, "college": ECOLE, "university": ECOLE, "kindergarten": ECOLE,
	"place_of_worship": EGLISE,
	"castle": CHATEAU, "fort": CHATEAU, "palace": CHATEAU, "manor": CHATEAU,
	"town_hall": MAIRIE, "office": BUREAUX, "post": BUREAUX, "police": BUREAUX, "courthouse": BUREAUX, "library": BUREAUX,
	"shop": COMMERCE, "grocery": COMMERCE, "supermarket": COMMERCE, "mall": COMMERCE, "department_store": COMMERCE,
	"clothing_store": COMMERCE, "furniture": COMMERCE, "hardware": COMMERCE, "doityourself": COMMERCE, "car": COMMERCE,
}

## Zones « landuse » d'OpenMapTiles qui sont l'enceinte d'un établissement → type de ses grands bâtiments.
const ENCEINTES := {"hospital": HOPITAL, "school": ECOLE, "university": ECOLE, "college": ECOLE, "kindergarten": ECOLE, "library": BUREAUX}
const ENCEINTE_AIRE := 200.0                              # plus petit : remise, loge, préau (m²)
const COMMERCE_AIRE_MIN := 300.0                          # un commerce plus petit est une boutique en bas d'immeuble : ignoré (m²)
const HANGAR_AIRE := 1500.0                               # au-delà, un bâtiment bas est un hangar même sans indice (m²)
const HANGAR_HAUT_MAX := 14.0                             # ... s'il fait moins de ça (m)
const IMMEUBLE_AIRE := 250.0                              # au-delà, un bâtiment à étages est un immeuble (m²)
const NIVEAU := 2.7                                       # hauteur d'un étage pour compter les niveaux (m, comme plan_interieur.gd)


## Type d'un bâtiment. aire (m²), haut (m) ; poi = [classe, sous-classe] du point d'intérêt posé dedans ([] sans) ;
## usage = classe « landuse » sous le bâtiment ("" sans).
static func deviner(aire: float, haut: float, poi: Array, usage: String) -> int:
	var niveaux := clampi(floori(haut / NIVEAU), 1, 6)   # niveaux approximatifs (sans le plancher)
	# 1) Point d'intérêt : la sous-classe d'abord (plus précise), puis la classe.
	for cle: String in [str(poi[1]) if poi.size() > 1 else "", str(poi[0]) if poi.size() > 0 else ""]:
		if cle != "" and POI.has(cle):
			var t: int = POI[cle]
			if t == COMMERCE and (aire < COMMERCE_AIRE_MIN or niveaux > 2):
				continue                                  # boutique au pied d'un immeuble : le bâtiment reste un immeuble
			return t
	# 2) Zone dessous : un grand bâtiment dans l'enceinte d'un hôpital, d'une école… en est un.
	if aire >= ENCEINTE_AIRE and ENCEINTES.has(usage):
		return ENCEINTES[usage]
	if usage in ["industrial", "garages", "railway", "quarry"]:
		if aire >= 200.0 and niveaux <= 2:
			return HANGAR
		if niveaux >= 2:
			return BUREAUX
	if usage == "retail" and aire >= COMMERCE_AIRE_MIN and niveaux <= 2:
		return COMMERCE
	if usage == "commercial" and (niveaux >= 2 or aire >= IMMEUBLE_AIRE):
		return BUREAUX
	# 3) Taille.
	if aire >= HANGAR_AIRE and haut <= HANGAR_HAUT_MAX:
		return HANGAR
	if niveaux >= 3 or (aire >= IMMEUBLE_AIRE and niveaux >= 2):
		return IMMEUBLE
	if aire >= 400.0 and niveaux == 1:
		return HANGAR                                     # grand et bas : remise, atelier, grange
	return MAISON


## Gabarit d'un type (G_MAISON, G_COULOIR, G_HALLE).
static func gabarit(type: int) -> int:
	return GABARITS[clampi(type, 0, GABARITS.size() - 1)]


## (1.58.0) Époque d'un bâtiment (« reel », « postapo », « medieval ») d'après sa graine et son type : 50 % réel,
## 25 % post-apo, 25 % médiéval ; vieilles pierres (château, église) surtout médiévales, grandes surfaces et zones
## d'activité surtout post-apo. (Venue de jeu/fouilles.gd, qui l'utilise pour les meubles : même tirage.)
static func epoque(graine: int, type: int) -> String:
	var t := _hasard(graine, 911)                         # même tirage qu'avant (PLAN.hasard, même formule)
	var medieval := 0.25                                  # 50 % réel, 25 % post-apo, 25 % médiéval
	var postapo := 0.25
	if type == CHATEAU or type == EGLISE:
		medieval = 0.7                                    # vieilles pierres : dominante médiévale
		postapo = 0.1
	elif type == COMMERCE or type == HANGAR:
		medieval = 0.1                                    # grandes surfaces, zones d'activité : dominante post-apo
		postapo = 0.6
	if t < medieval:
		return "medieval"
	if t < medieval + postapo:
		return "postapo"
	return "reel"


## Nom d'un type.
static func nom(type: int) -> String:
	return NOMS[clampi(type, 0, NOMS.size() - 1)]


# --- Hauteur inventée (1.38.1) --------------------------------------------------------------------------------
# OpenMapTiles donne render_height = hauteur OSM, sinon étages × 3,66, sinon 5 m. Autour de Canéjan, à peine 1 %
# des bâtiments OSM ont une hauteur ou des étages : presque tout tombait à 5 m, donc un seul niveau. Quand la
# hauteur manque, on l'invente : maisons à étage selon leur emprise (plus souvent si elles sont petites ou
# collées à une voisine), hauteur typique pour les établissements. Toujours la même pour un même bâtiment.

const HAUTEUR_REPLI := 5                                  # valeur d'OpenMapTiles quand rien n'est renseigné (m)
## Part des maisons à étage selon l'emprise : [emprise au plus (m²), part].
const PARTS_ETAGE := [[60.0, 0.65], [100.0, 0.5], [150.0, 0.4], [250.0, 0.3], [400.0, 0.25]]
const PART_COLLEE := 0.2                                  # en plus pour une maison collée à une voisine (maisons de ville)
## Hauteur inventée par type d'établissement : [min, max] (m).
const HAUTEURS_TYPES := {BUREAUX: [9.5, 10.5], HOTEL: [9.5, 12.5], HOPITAL: [12.0, 13.0], ECOLE: [6.5, 7.5],
	CHATEAU: [10.0, 12.0], HANGAR: [6.0, 9.0], COMMERCE: [5.0, 7.0], EGLISE: [10.0, 15.0], MAIRIE: [8.5, 10.5]}


## Vrai si la hauteur des étiquettes n'est que le repli d'OpenMapTiles (ni hauteur, ni étages).
static func hauteur_absente(tags: Dictionary) -> bool:
	if tags.has("height") or tags.has("building:levels"):
		return false                                      # (données OSM brutes : renseignées)
	if not tags.has("render_height"):
		return true
	return str(tags["render_height"]).to_float() == HAUTEUR_REPLI


## Hauteur inventée (m) d'un bâtiment sans hauteur, d'après le type deviné avec 5 m, l'emprise (m²), une graine
## et s'il touche un voisin.
static func hauteur_inventee(type: int, aire: float, graine: int, collee: bool) -> float:
	var h1 := _hasard(graine, 1)
	var h2 := _hasard(graine, 2)
	if HAUTEURS_TYPES.has(type):
		var b: Array = HAUTEURS_TYPES[type]
		return lerpf(float(b[0]), float(b[1]), h1)
	if type != MAISON or aire > 400.0:
		return float(HAUTEUR_REPLI)                       # grand bâtiment inconnu : on garde le repli
	var part := 0.0
	for e: Array in PARTS_ETAGE:
		if aire <= float(e[0]):
			part = e[1]
			break
	if collee:
		part += PART_COLLEE
	if h1 < part:
		return lerpf(6.0, 7.2, h2)                        # maison à étage : deux niveaux
	return lerpf(3.6, 4.6, h2)                            # plain-pied


# Hasard fixe de 0 à 1 (même formule que PLAN.hasard, ce fichier ne dépend pas de lui).
static func _hasard(graine: int, k: int) -> float:
	var x := sin(float(graine) * 12.9898 + float(k) * 78.233) * 43758.5453
	return x - floorf(x)
