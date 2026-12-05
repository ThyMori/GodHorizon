# Ciel étoilé et Lune, en vrai : où sont les étoiles et la Lune pour un instant UTC et un lieu,
# et quelle part de la Lune est éclairée (sa phase). Logique pure, sans nœud (reprise de l'ancien jeu).
# Repère équatorial : les étoiles y sont fixes (ascension droite, déclinaison) ; il tourne autour
# de l'axe des pôles célestes en un jour sidéral (23 h 56 min).
# Repère du monde : +x = est, +y = haut, +z = sud (nord vers -z).
extends RefCounted


## Jour julien (nombre de jours depuis le 1er janvier -4712) d'un instant unix.
static func jour_julien(unix: float) -> float:
	return unix / 86400.0 + 2440587.5


## Temps sidéral local (radians) : quelle ascension droite passe plein sud en ce moment, ici.
static func temps_sideral(unix: float, longitude: float) -> float:
	var d := jour_julien(unix) - 2451545.0                                 # jours depuis le 1er janvier 2000 à midi
	var degres := 280.46061837 + 360.98564736629 * d + longitude           # formule de l'UAI (précision ~1 s)
	return deg_to_rad(fposmod(degres, 360.0))


## Axe vers le pôle céleste nord (près de l'étoile polaire), dans le repère du monde.
static func axe_pole(latitude: float) -> Vector3:
	var phi := deg_to_rad(latitude)
	return Vector3(0.0, sin(phi), -cos(phi))                               # au nord, à la hauteur de la latitude


## Axe vers l'équateur céleste plein sud.
static func axe_sud(latitude: float) -> Vector3:
	var phi := deg_to_rad(latitude)
	return Vector3(0.0, cos(phi), sin(phi))


## Axe vers l'ouest (l'est est vers +x).
static func axe_ouest() -> Vector3:
	return Vector3(-1.0, 0.0, 0.0)


## Direction dans le monde d'un astre (ascension droite et déclinaison en radians).
## Angle horaire H = temps sidéral − ascension droite : direction = cos δ cos H · sud + cos δ sin H · ouest + sin δ · pôle.
static func direction_astre(ad: float, dec: float, latitude: float, tsl: float) -> Vector3:
	var h := tsl - ad                                                      # 0 quand l'astre passe plein sud
	return (axe_sud(latitude) * cos(dec) * cos(h) + axe_ouest() * cos(dec) * sin(h) + axe_pole(latitude) * sin(dec)).normalized()


## Position de la Lune vue du centre de la Terre : ascension droite et déclinaison (radians).
## Formules simplifiées de Meeus (principaux termes) : précision d'environ 0,2°.
static func position_lune(unix: float) -> Vector2:
	var d := jour_julien(unix) - 2451545.0
	var l := 218.316 + 13.176396 * d                                       # longitude moyenne
	var m := deg_to_rad(134.963 + 13.064993 * d)                           # anomalie moyenne de la Lune
	var ms := deg_to_rad(357.529 + 0.98560028 * d)                         # anomalie moyenne du Soleil
	var e := deg_to_rad(297.850 + 12.190749 * d)                           # élongation moyenne (écart avec le Soleil)
	var f := deg_to_rad(93.272 + 13.229350 * d)                            # argument de latitude
	var lon := l + 6.289 * sin(m) + 1.274 * sin(2.0 * e - m) + 0.658 * sin(2.0 * e) \
		- 0.186 * sin(ms) - 0.059 * sin(2.0 * m - 2.0 * e) - 0.057 * sin(m - 2.0 * e + ms) \
		+ 0.053 * sin(m + 2.0 * e) + 0.046 * sin(2.0 * e - ms) + 0.041 * sin(m - ms) \
		- 0.035 * sin(e) - 0.031 * sin(m + ms)                             # longitude écliptique (degrés)
	var lat := 5.128 * sin(f) + 0.281 * sin(m + f) + 0.278 * sin(m - f) + 0.173 * sin(2.0 * e - f)   # latitude écliptique
	var lam := deg_to_rad(lon)
	var bet := deg_to_rad(lat)
	var eps := deg_to_rad(23.439 - 0.0000004 * d)                          # inclinaison de l'axe de la Terre
	var ad := atan2(sin(lam) * cos(eps) - tan(bet) * sin(eps), cos(lam))   # écliptique → équateur
	var dec := asin(sin(bet) * cos(eps) + cos(bet) * sin(eps) * sin(lam))
	return Vector2(fposmod(ad, TAU), dec)


## Direction de la Lune dans le monde, vue d'ici (la parallaxe l'abaisse jusqu'à 1° près de l'horizon).
static func direction_lune(unix: float, latitude: float, longitude: float) -> Vector3:
	var p := position_lune(unix)
	var v := direction_astre(p.x, p.y, latitude, temps_sideral(unix, longitude))
	var hauteur := asin(clampf(v.y, -1.0, 1.0))
	var horizontal := Vector2(v.x, v.z).normalized()
	hauteur -= deg_to_rad(0.95) * cos(hauteur)                             # parallaxe : la Lune est proche de nous
	return Vector3(horizontal.x * cos(hauteur), sin(hauteur), horizontal.y * cos(hauteur))


## Part éclairée du disque de la Lune (0 = nouvelle lune, 1 = pleine lune), d'après l'écart avec le Soleil.
static func part_eclairee(vers_lune: Vector3, vers_soleil: Vector3) -> float:
	return (1.0 - vers_lune.dot(vers_soleil)) * 0.5


## Vrai entre la nouvelle lune et la pleine lune (la Lune grossit de soir en soir).
static func croissante(vers_lune: Vector3, vers_soleil: Vector3, latitude: float) -> bool:
	return vers_soleil.cross(vers_lune).dot(axe_pole(latitude)) > 0.0      # Lune à l'est du Soleil


## Nom de la phase : « nouvelle lune », « premier croissant »… « pleine lune »… « dernier croissant ».
static func nom_phase(part: float, grossit: bool) -> String:
	if part < 0.03:
		return "nouvelle lune"
	if part > 0.97:
		return "pleine lune"
	if absf(part - 0.5) < 0.08:
		return "premier quartier" if grossit else "dernier quartier"
	if part < 0.5:
		return "premier croissant" if grossit else "dernier croissant"
	return "gibbeuse croissante" if grossit else "gibbeuse décroissante"
