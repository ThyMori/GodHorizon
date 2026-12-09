# Styles des bâtiments par région du monde (1.52.0) : logique pure, sans nœud ni couleur (les couleurs de chaque
# style sont dans interface/charte.gd, STYLES_BATI). Le style se choisit d'après le pays (la France par son fuseau
# horaire), la grande région du monde et le climat réel (noyau/climat.gd). Il dit la forme des toits : part des
# bâtiments à toit en pente, pente, part des toits à quatre pans (croupe), taille au-delà de laquelle le toit est
# plat. Greybox : pas de matériaux, seulement des couleurs de murs et de toits et des formes de toits.
extends RefCounted

## Contour grossier de la France métropolitaine (longitude, latitude), pour ses trois styles ; Corse à part.
const FRANCE := [Vector2(-4.8, 48.4), Vector2(-1.8, 49.7), Vector2(1.6, 50.95), Vector2(2.55, 51.1), Vector2(4.15, 50.0),
	Vector2(4.85, 50.15), Vector2(5.8, 49.55), Vector2(8.2, 48.97), Vector2(7.55, 47.6), Vector2(6.95, 47.5),
	Vector2(6.05, 46.4), Vector2(5.95, 46.13), Vector2(6.8, 46.0), Vector2(7.0, 45.2), Vector2(6.6, 44.4),
	Vector2(7.5, 43.8), Vector2(6.0, 43.0), Vector2(4.5, 43.35), Vector2(3.2, 43.0), Vector2(3.15, 42.43),
	Vector2(1.7, 42.5), Vector2(-0.7, 42.8), Vector2(-1.78, 43.35), Vector2(-1.25, 44.6), Vector2(-1.2, 46.0),
	Vector2(-2.3, 47.1), Vector2(-4.4, 47.8)]

## Réglages de chaque style : nom affiché, pente (hauteur / demi-largeur), part des bâtiments à toit en pente,
## part de ces toits à quatre pans, surface au sol (m²) et hauteur (m) au-delà desquelles le toit est plat.
const STYLES := {
	"bretagne": {"nom": "breton (granit et chaux, ardoise)", "pente": 0.95, "part": 0.95, "croupe": 0.05, "aire": 450.0, "haut": 16.0},
	"nord_france": {"nom": "nord de la France (crépi, tuiles plates, ardoise)", "pente": 0.9, "part": 0.9, "croupe": 0.15, "aire": 450.0, "haut": 16.0},
	"sud_france": {"nom": "Sud-Ouest et Midi (enduit ocre, tuiles canal)", "pente": 0.5, "part": 0.85, "croupe": 0.35, "aire": 450.0, "haut": 13.0},
	"europe_nord": {"nom": "Europe du Nord et de l'Ouest (brique, enduit, tuiles rouges)", "pente": 0.95, "part": 0.9, "croupe": 0.15, "aire": 450.0, "haut": 18.0},
	"mediterranee": {"nom": "méditerranéen (enduit blanc ou ocre, tuiles canal, terrasses)", "pente": 0.45, "part": 0.55, "croupe": 0.4, "aire": 350.0, "haut": 10.0},
	"froid": {"nom": "pays froids (bois peint, tôle sombre)", "pente": 0.85, "part": 0.95, "croupe": 0.1, "aire": 350.0, "haut": 12.0},
	"amerique_nord": {"nom": "nord-américain (bardage clair, bardeaux)", "pente": 0.55, "part": 0.85, "croupe": 0.35, "aire": 450.0, "haut": 10.0},
	"latine": {"nom": "latino-américain (enduit pastel, tuiles ou toit-terrasse)", "pente": 0.4, "part": 0.45, "croupe": 0.3, "aire": 300.0, "haut": 8.0},
	"tropical": {"nom": "tropical (pastels, tôle)", "pente": 0.35, "part": 0.7, "croupe": 0.5, "aire": 300.0, "haut": 8.0},
	"aride": {"nom": "désert (terre crue, toit-terrasse)", "pente": 0.3, "part": 0.05, "croupe": 0.0, "aire": 200.0, "haut": 8.0},
	"steppe": {"nom": "steppe (terre, enduit, tôle)", "pente": 0.35, "part": 0.45, "croupe": 0.2, "aire": 250.0, "haut": 8.0},
	"asie_est": {"nom": "Asie de l'Est (enduit clair, tuiles grises)", "pente": 0.6, "part": 0.6, "croupe": 0.6, "aire": 350.0, "haut": 10.0},
	"oceanie": {"nom": "Australie et Pacifique (brique, tôle)", "pente": 0.45, "part": 0.85, "croupe": 0.6, "aire": 400.0, "haut": 9.0},
}

enum { PLAT, PIGNONS, CROUPE }                            # formes de toit
const PENTE_MAX_HAUTEUR := 4.5                            # le faîte ne monte jamais plus que ça au-dessus des murs (m)
const REMPLISSAGE_MIN := 0.75                             # en dessous (bâtiment en L, en U…), toit plat : il déborderait


## Nom du style d'un lieu. « b » : biome du lieu (climat.gd, au moins « code »).
static func style(lat: float, lon: float, b: Dictionary) -> String:
	var code: String = b.get("code", "Cfb")              # code de Köppen (« Cfb », « BWh »…)
	var groupe := code.substr(0, 1)                       # grande famille (A tropical, B sec, C tempéré, D continental, E polaire)
	if en_france(lat, lon):
		if lon < -1.3 and lat > 47.0:
			return "bretagne"                             # Bretagne : ardoise et granit
		if lat < 45.8 or (lat < 46.6 and lon > 2.5):
			return "sud_france"                           # Sud : tuiles canal (Bordeaux, Toulouse, Provence)
		return "nord_france"                              # Bassin parisien, Centre, Nord, Est
	if groupe == "A":
		return "tropical"                                 # tropiques humides
	if groupe == "B":
		var chaud := code.length() > 2 and code.substr(2, 1) == "h"   # désert ou steppe chauds
		if not chaud and lon < -50.0 and lat > 28.0:
			return "amerique_nord"                        # Grandes Plaines, Rocheuses, Californie du Sud
		if lon > 95.0 and lon < 150.0 and lat > 18.0 and lat < 41.0:
			return "asie_est"                             # Chine du Nord (Pékin)
		return "aride" if chaud else "steppe"             # déserts chauds, steppes froides
	if groupe == "E":
		return "froid"                                    # toundra, montagne haute
	var mediterraneen := code.substr(0, 2) == "Cs"        # été sec
	if lon > -25.0 and lon < 45.0 and lat > 34.0:         # Europe
		if mediterraneen:
			return "mediterranee"
		if groupe == "D" or lat > 58.0:
			return "froid"                                # Scandinavie, Finlande, Russie d'Europe
		return "europe_nord"
	if lon < -50.0 and lat > 28.0:                        # Amérique du Nord (sans le Mexique)
		return "mediterranee" if mediterraneen else "amerique_nord"   # (Californie : style espagnol)
	if lon < -30.0:                                       # Amérique centrale et du Sud (hors tropiques humides)
		return "latine"
	if lon > 95.0 and lon < 150.0 and lat > 18.0 and lat < 55.0:
		return "asie_est"                                 # Chine, Corée, Japon
	if lon > 110.0 and lat < -10.0:
		return "oceanie"                                  # Australie, Nouvelle-Zélande
	if groupe == "D":
		return "froid"                                    # Sibérie, Asie centrale froide
	if mediterraneen:
		return "mediterranee"                             # Maghreb, Proche-Orient, Afrique du Sud
	return "latine"                                       # reste du monde tempéré chaud : enduit, tuiles ou terrasse


## Vrai si le lieu est en France métropolitaine (contour grossier, Corse comprise).
static func en_france(lat: float, lon: float) -> bool:
	if lon > 8.5 and lon < 9.6 and lat > 41.3 and lat < 43.1:
		return true                                       # Corse
	if lat < 42.3 or lat > 51.2 or lon < -5.2 or lon > 8.3:
		return false                                      # (vite écarté)
	return Geometry2D.is_point_in_polygon(Vector2(lon, lat), PackedVector2Array(FRANCE))


## Réglages d'un style (repli : Europe du Nord).
static func reglages(nom: String) -> Dictionary:
	return STYLES.get(nom, STYLES["europe_nord"])


## Forme du toit d'un bâtiment. « maison_ou_petit » : type qui peut avoir un toit en pente (pas un hangar ni une
## grande surface), « aire » et « haut » : surface au sol et hauteur des murs, « remplissage » : part de son
## rectangle englobant qu'il occupe, « tirage » et « tirage2 » : nombres fixes de 0 à 1 propres au bâtiment.
static func forme_toit(st: Dictionary, maison_ou_petit: bool, aire: float, haut: float, remplissage: float, tirage: float, tirage2: float) -> int:
	if not maison_ou_petit or remplissage < REMPLISSAGE_MIN:
		return PLAT                                       # hangars, commerces, formes compliquées
	if aire > float(st["aire"]) or haut > float(st["haut"]):
		return PLAT                                       # grands immeubles : toit-terrasse
	if tirage >= float(st["part"]):
		return PLAT                                       # part de toits plats propre à la région
	return CROUPE if tirage2 < float(st["croupe"]) else PIGNONS


## Hauteur du toit en pente au-dessus des murs en un point (du, dv) du repère du rectangle (du le long du faîte,
## dv en travers), pour un rectangle de demi-longueur l et demi-largeur w, de pente s.
static func hauteur_toit(du: float, dv: float, l: float, w: float, s: float, croupe: bool) -> float:
	var h := w - absf(dv)                                 # deux pans : on descend en s'écartant du faîte
	if croupe:
		h = minf(h, l - absf(du))                         # quatre pans : on descend aussi vers les bouts
	return maxf(0.0, h * s)


## Pente réelle : celle du style, réduite pour que le faîte ne dépasse pas PENTE_MAX_HAUTEUR.
static func pente(st: Dictionary, demi_largeur: float, facteur: float = 1.0) -> float:
	return minf(float(st["pente"]) * facteur, PENTE_MAX_HAUTEUR / maxf(demi_largeur, 0.5))


## Texte de la commande « style ».
static func texte(nom: String) -> String:
	var st := reglages(nom)
	return "Style des bâtiments ici : %s. Toits en pente : %d %% (pente %d°, %d %% à quatre pans), plats au-delà de %d m² ou %d m de haut." % [
		st["nom"], roundi(float(st["part"]) * 100.0), roundi(rad_to_deg(atan(float(st["pente"])))),
		roundi(float(st["croupe"]) * 100.0), roundi(float(st["aire"])), roundi(float(st["haut"]))]
