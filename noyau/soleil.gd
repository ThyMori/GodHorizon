# Position réelle du soleil dans le ciel, pour un instant UTC et un lieu (latitude, longitude).
# Formules simplifiées de la NOAA (précision d'environ 0,01°) : date, saison, heure, équation du
# temps et heure d'été n'interviennent qu'à travers l'instant UTC, qui suffit à tout.
# Logique pure, sans nœud. Repère du monde : +x = est, +y = haut, +z = sud (nord vers -z).
extends RefCounted


## Direction vers le soleil (vecteur de longueur 1) vue depuis un lieu, à un instant UTC (s depuis 1970).
static func direction(instant: float, lat: float, lon: float) -> Vector3:
	var a := _astres(instant)
	var dec := a.x                                               # déclinaison
	var ad := a.y                                                # ascension droite
	var gmst := a.z                                              # temps sidéral de Greenwich
	var h := gmst + deg_to_rad(lon) - ad                         # angle horaire : 0 quand le soleil passe plein sud
	var phi := deg_to_rad(lat)
	var est := -cos(dec) * sin(h)                                # composante vers l'est
	var nord := cos(phi) * sin(dec) - sin(phi) * cos(dec) * cos(h)   # composante vers le nord
	var haut := sin(phi) * sin(dec) + cos(phi) * cos(dec) * cos(h)   # composante vers le haut
	return Vector3(est, haut, -nord).normalized()                # nord = -z


## Point de la Terre où le soleil est au zénith (latitude, longitude en degrés) à un instant UTC :
## sert à la carte pour dessiner la zone de nuit.
static func sous_le_soleil(instant: float) -> Vector2:
	var a := _astres(instant)
	return Vector2(rad_to_deg(a.x), wrapf(rad_to_deg(a.y - a.z), -180.0, 180.0))   # angle horaire nul à cette longitude


# Déclinaison, ascension droite et temps sidéral de Greenwich (radians) à un instant UTC.
static func _astres(instant: float) -> Vector3:
	var n := instant / 86400.0 + 2440587.5 - 2451545.0          # jours depuis le 1er janvier 2000 à midi (J2000)
	var t := n / 36525.0                                         # siècles depuis J2000
	var l0 := fposmod(280.46646 + t * (36000.76983 + t * 0.0003032), 360.0)   # longitude moyenne du soleil (°)
	var m := deg_to_rad(357.52911 + t * (35999.05029 - 0.0001537 * t))       # anomalie moyenne (orbite elliptique)
	var c := sin(m) * (1.914602 - t * (0.004817 + 0.000014 * t)) \
		+ sin(2.0 * m) * (0.019993 - 0.000101 * t) + sin(3.0 * m) * 0.000289  # équation du centre (°)
	var omega := deg_to_rad(125.04 - 1934.136 * t)               # nœud de la Lune (petite correction)
	var lambda := deg_to_rad(l0 + c - 0.00569 - 0.00478 * sin(omega))        # longitude apparente du soleil
	var eps := deg_to_rad(23.0 + (26.0 + (21.448 - t * (46.815 + t * (0.00059 - t * 0.001813))) / 60.0) / 60.0
		+ 0.00256 * cos(omega))                                  # inclinaison de l'axe de la Terre (saisons)
	var dec := asin(sin(eps) * sin(lambda))                      # déclinaison : hauteur du soleil au-dessus de l'équateur
	var ad := atan2(cos(eps) * sin(lambda), cos(lambda))         # ascension droite
	var gmst := deg_to_rad(fposmod(280.46061837 + 360.98564736629 * n, 360.0))   # rotation de la Terre (temps sidéral)
	return Vector3(dec, ad, gmst)


## Hauteur du soleil au-dessus de l'horizon (degrés, négative la nuit).
static func hauteur(d: Vector3) -> float:
	return rad_to_deg(asin(clampf(d.y, -1.0, 1.0)))


## Azimut du soleil (degrés, 0 = nord, 90 = est, 180 = sud, 270 = ouest).
static func azimut(d: Vector3) -> float:
	return fposmod(rad_to_deg(atan2(d.x, -d.z)), 360.0)


# Repères de couleurs selon la hauteur du soleil (degrés), du plus bas au plus haut (repris de l'ancien jeu) :
# [hauteur, zénith, horizon, couleur du soleil, intensité du soleil (0 à 1)].
const REPERES := [
	[-90.0, Color(0.012, 0.018, 0.045), Color(0.035, 0.045, 0.09), Color(1, 0.55, 0.3), 0.0],
	[-12.0, Color(0.02, 0.03, 0.09), Color(0.06, 0.07, 0.16), Color(1, 0.5, 0.25), 0.0],
	[-5.0, Color(0.09, 0.12, 0.3), Color(0.45, 0.32, 0.4), Color(1, 0.45, 0.2), 0.0],
	[0.0, Color(0.2, 0.28, 0.52), Color(0.95, 0.55, 0.36), Color(1, 0.5, 0.2), 0.26],
	[4.0, Color(0.27, 0.4, 0.68), Color(0.98, 0.7, 0.45), Color(1, 0.62, 0.32), 0.69],
	[12.0, Color(0.28, 0.46, 0.8), Color(0.8, 0.8, 0.82), Color(1, 0.82, 0.62), 0.86],
	[35.0, Color(0.23, 0.46, 0.86), Color(0.7, 0.82, 0.95), Color(1, 0.95, 0.88), 0.94],
	[90.0, Color(0.2, 0.44, 0.88), Color(0.68, 0.8, 0.95), Color(1, 0.96, 0.9), 1.0],
]


## Couleurs du ciel par beau temps pour une hauteur de soleil (degrés) :
## « zenith », « horizon », « soleil » (couleurs) et « intensite » (0 à 1).
static func couleurs(h: float) -> Dictionary:
	var bas: Array = REPERES[0]                                  # repère juste en dessous
	var haut: Array = REPERES[REPERES.size() - 1]                # repère juste au-dessus
	for i in REPERES.size() - 1:
		var a: Array = REPERES[i]
		var b: Array = REPERES[i + 1]
		if h >= float(a[0]) and h <= float(b[0]):
			bas = a
			haut = b
			break
	var t := clampf((h - float(bas[0])) / maxf(float(haut[0]) - float(bas[0]), 0.001), 0.0, 1.0)   # place entre les deux
	return {
		"zenith": (bas[1] as Color).lerp(haut[1] as Color, t),
		"horizon": (bas[2] as Color).lerp(haut[2] as Color, t),
		"soleil": (bas[3] as Color).lerp(haut[3] as Color, t),
		"intensite": lerpf(float(bas[4]), float(haut[4]), t),
	}
