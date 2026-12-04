# Astronomie et couleurs du ciel : logique pure (aucun nœud, aucun réseau), facile à vérifier.
# Mêmes formules et mêmes couleurs que ThyHorizon (src/core/geo.ts et src/core/sun.ts).
# Repère du monde : +x = est, +y = haut, +z = sud (donc le nord est vers -z).
extends RefCounted

## Lieu de référence du jeu : Lannion (Côtes-d'Armor).
const LATITUDE := 48.73
const LONGITUDE := -3.46


## Heure solaire locale (0 à 24, midi = soleil plein sud) et jour de l'année (1 à 365) pour un instant UTC.
static func heure_et_jour(unix: float, longitude: float) -> Dictionary:
	var date := Time.get_datetime_dict_from_unix_time(int(unix))           # date UTC (année, mois, jour…)
	var debut_annee := Time.get_unix_time_from_datetime_dict({"year": date["year"], "month": 1, "day": 1})
	var jour := int(floor((unix - debut_annee) / 86400.0)) + 1             # jour de l'année, 1 = 1er janvier
	var heure_utc := fmod(unix, 86400.0) / 3600.0                          # heure UTC avec décimales
	var solaire := heure_utc + longitude / 15.0                            # 15° de longitude = 1 heure
	solaire += equation_du_temps(jour) / 60.0                              # avance ou retard du soleil selon la saison
	jour += int(floor(solaire / 24.0))                                     # peut basculer sur la veille ou le lendemain
	jour = ((jour - 1) % 365 + 365) % 365 + 1                              # ramené entre 1 et 365
	return {"heures": fposmod(solaire, 24.0), "jour": jour}


## Équation du temps (minutes) : le soleil avance ou retarde jusqu'à 16 minutes sur l'horloge selon la saison.
static func equation_du_temps(jour: int) -> float:
	var b := TAU * (jour - 81) / 364.0
	return 9.87 * sin(2.0 * b) - 7.53 * cos(b) - 1.5 * sin(b)


## Déclinaison du soleil (degrés) : sa hauteur par rapport à l'équateur céleste selon la saison.
static func declinaison(jour: int) -> float:
	return -23.44 * cos(deg_to_rad(360.0 / 365.0 * (jour + 10)))


## Direction vers le soleil (vecteur de longueur 1) pour une latitude, un jour et une heure solaire.
static func direction_soleil(latitude: float, jour: int, heures: float) -> Vector3:
	var phi := deg_to_rad(latitude)                     # latitude en radians
	var delta := deg_to_rad(declinaison(jour))          # déclinaison en radians
	var angle := deg_to_rad((heures - 12.0) * 15.0)     # angle horaire : 0 à midi, 15° par heure
	var haut := sin(phi) * sin(delta) + cos(phi) * cos(delta) * cos(angle)   # composante verticale
	var sud := sin(phi) * cos(delta) * cos(angle) - cos(phi) * sin(delta)    # composante vers le sud
	var ouest := cos(delta) * sin(angle)                                     # composante vers l'ouest
	return Vector3(-ouest, haut, sud).normalized()


# Repères de couleurs selon la hauteur du soleil (degrés), du plus bas au plus haut :
# [hauteur, zénith, horizon, couleur du soleil, intensité du soleil (0 à 3,5)].
const REPERES := [
	[-90.0, Color(0.01, 0.015, 0.04), Color(0.03, 0.04, 0.09), Color(1, 0.55, 0.3), 0.0],
	[-12.0, Color(0.02, 0.03, 0.09), Color(0.06, 0.07, 0.16), Color(1, 0.5, 0.25), 0.0],
	[-5.0, Color(0.09, 0.12, 0.3), Color(0.45, 0.32, 0.4), Color(1, 0.45, 0.2), 0.0],
	[0.0, Color(0.2, 0.28, 0.52), Color(0.95, 0.55, 0.36), Color(1, 0.5, 0.2), 0.9],
	[4.0, Color(0.27, 0.4, 0.68), Color(0.98, 0.7, 0.45), Color(1, 0.62, 0.32), 2.4],
	[12.0, Color(0.28, 0.46, 0.8), Color(0.8, 0.8, 0.82), Color(1, 0.82, 0.62), 3.0],
	[35.0, Color(0.23, 0.46, 0.86), Color(0.7, 0.82, 0.95), Color(1, 0.95, 0.88), 3.3],
	[90.0, Color(0.2, 0.44, 0.88), Color(0.68, 0.8, 0.95), Color(1, 0.96, 0.9), 3.5],
]


## Couleurs du ciel par beau temps pour une hauteur de soleil (degrés), mélangées entre les deux repères voisins.
static func couleurs_ciel(hauteur: float) -> Dictionary:
	var bas: Array = REPERES[0]                      # repère juste en dessous
	var haut: Array = REPERES[REPERES.size() - 1]    # repère juste au-dessus
	for i in REPERES.size() - 1:
		if hauteur >= REPERES[i][0] and hauteur <= REPERES[i + 1][0]:
			bas = REPERES[i]
			haut = REPERES[i + 1]
			break
	var t := 0.0                                     # position entre les deux repères (0 à 1)
	if haut[0] != bas[0]:
		t = clampf((hauteur - bas[0]) / (haut[0] - bas[0]), 0.0, 1.0)
	return {
		"zenith": (bas[1] as Color).lerp(haut[1], t),
		"horizon": (bas[2] as Color).lerp(haut[2], t),
		"soleil": (bas[3] as Color).lerp(haut[3], t),
		"intensite": lerpf(bas[4], haut[4], t),
	}


## Direction d'où vient le vent ou la houle (degrés, 0 = nord, 90 = est) → direction où il va, dans le plan (x, z).
static func vers_ou_ca_va(provenance_deg: float) -> Vector2:
	var a := deg_to_rad(provenance_deg)
	return Vector2(-sin(a), cos(a))                  # opposé de la provenance (nord = -z)


## Nom français d'une direction (degrés) : « nord », « nord-est »…
static func nom_direction(deg: float) -> String:
	var noms := ["nord", "nord-est", "est", "sud-est", "sud", "sud-ouest", "ouest", "nord-ouest"]
	return noms[int(round(fposmod(deg, 360.0) / 45.0)) % 8]


# ---------- Ciel étoilé et Lune (0.22.0) ----------
# Repère équatorial : les étoiles sont fixes par rapport à lui (ascension droite, déclinaison).
# Il tourne autour de l'axe des pôles célestes en un jour sidéral (23 h 56 min).

## Jour julien (nombre de jours depuis le 1er janvier -4712) d'un instant unix.
static func jour_julien(unix: float) -> float:
	return unix / 86400.0 + 2440587.5


## Temps sidéral local (radians) : quelle ascension droite passe plein sud en ce moment, ici.
static func temps_sideral(unix: float, longitude: float) -> float:
	var d := jour_julien(unix) - 2451545.0                                 # jours depuis le 1er janvier 2000 à midi
	var degres := 280.46061837 + 360.98564736629 * d + longitude           # formule de l'IAU (précision ~1 s)
	return deg_to_rad(fposmod(degres, 360.0))


## Axes du ciel dans le repère du monde pour une latitude (degrés) :
## « p » vers le pôle céleste nord (près de l'étoile polaire), « m » vers l'équateur céleste plein sud,
## « w » vers l'ouest. Une étoile d'angle horaire H et de déclinaison δ est dans la direction
## cos δ cos H · m + cos δ sin H · w + sin δ · p.
static func axes_ciel(latitude: float) -> Dictionary:
	var phi := deg_to_rad(latitude)
	var nord := Vector3(0.0, 0.0, -1.0)                                    # le nord est vers -z
	var haut := Vector3.UP
	return {"p": nord * cos(phi) + haut * sin(phi),                        # pôle : au nord, à la hauteur de la latitude
		"m": -nord * sin(phi) + haut * cos(phi),                            # équateur plein sud
		"w": Vector3(-1.0, 0.0, 0.0)}                                       # ouest (l'est est vers +x)


## Direction dans le monde d'un astre (ascension droite et déclinaison en radians).
static func direction_astre(ad: float, dec: float, latitude: float, tsl: float) -> Vector3:
	var a := axes_ciel(latitude)
	var h := tsl - ad                                                      # angle horaire : 0 quand l'astre passe plein sud
	return (a["m"] * cos(dec) * cos(h) + a["w"] * cos(dec) * sin(h) + a["p"] * sin(dec)).normalized()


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
