# Couleur et transparence de la mer selon le lieu (fonctions pures, sans réseau ni scène).
# Pas de données satellite sans compte (turbidité, chlorophylle) : on part de la température de l'eau
# (Open-Meteo Marine) et de grandes régions connues pour leur eau :
# - Atlantique tempéré (Bretagne) : bleu-vert, on voit le fond jusqu'à 8 m environ ;
# - Méditerranée : bleu profond, très claire (18 m) ;
# - mers chaudes (eau à plus de 24 °C) : turquoise sur le sable, limpide (25 m) ;
# - Manche de l'est, mer du Nord, Baltique, mer Noire : verte et trouble (3 à 4 m) ;
# - mers froides (eau sous 6 °C) : bleu sombre, assez claire (12 m).
# Par grosse mer, le sable remué trouble l'eau près des côtes.
extends RefCounted

# [couleur profonde, couleur claire (peu profonde), transparence (m)] de chaque genre d'eau.
const ATLANTIQUE := [Color(0.02, 0.10, 0.16), Color(0.06, 0.34, 0.36), 8.0]
const MEDITERRANEE := [Color(0.01, 0.07, 0.22), Color(0.06, 0.40, 0.52), 18.0]
const TROPIQUES := [Color(0.00, 0.12, 0.30), Color(0.06, 0.62, 0.62), 25.0]
const TROUBLE := [Color(0.04, 0.10, 0.09), Color(0.14, 0.24, 0.17), 3.5]
const FROIDE := [Color(0.01, 0.06, 0.10), Color(0.05, 0.22, 0.26), 12.0]
const SABLE_REMUE := Color(0.22, 0.24, 0.16)   # eau chargée de sable par la tempête


## Couleur de l'eau au lieu (latitude, longitude en degrés), température de l'eau (°C, NAN si inconnue),
## hauteur des vagues (m). Renvoie [couleur profonde, couleur claire, transparence en mètres].
static func couleurs(lat: float, lon: float, temperature: float, vagues: float) -> Array:
	var r: Array = ATLANTIQUE.duplicate()
	if _dans(lat, lon, 30.0, 46.0, -5.6, 36.5):                       # Méditerranée
		r = _melange(r, MEDITERRANEE, 1.0)
	var chaud := 0.0                                                   # part d'eau tropicale
	var froid := smoothstep(55.0, 68.0, absf(lat))
	if not is_nan(temperature):
		chaud = smoothstep(22.0, 27.0, temperature)
		froid = 1.0 - smoothstep(3.0, 9.0, temperature)
	elif absf(lat) < 25.0:
		chaud = 1.0                                                      # zone tropicale
	r = _melange(r, TROPIQUES, chaud)
	if _dans(lat, lon, 51.0, 60.0, -1.0, 9.0) or _dans(lat, lon, 49.3, 51.2, -1.5, 2.5) \
			or _dans(lat, lon, 53.5, 66.0, 9.5, 30.0) or _dans(lat, lon, 40.5, 47.0, 27.5, 42.0):
		r = _melange(r, TROUBLE, 1.0)                                    # mer du Nord, Manche est, Baltique, mer Noire
	r = _melange(r, FROIDE, froid * 0.8)
	# Grosse mer : sable remué, eau plus claire et plus trouble.
	var remue := smoothstep(2.0, 6.0, vagues)
	var claire: Color = r[1]
	r[1] = claire.lerp(SABLE_REMUE, remue * 0.5)
	r[2] = float(r[2]) / (1.0 + remue * 1.5)
	return r


# Vrai si le lieu est dans le rectangle de latitudes et longitudes donné.
static func _dans(lat: float, lon: float, lat0: float, lat1: float, lon0: float, lon1: float) -> bool:
	return lat >= lat0 and lat <= lat1 and lon >= lon0 and lon <= lon1


# Mélange deux genres d'eau (part de b de 0 à 1).
static func _melange(a: Array, b: Array, part: float) -> Array:
	var p0: Color = a[0]
	var p1: Color = a[1]
	return [p0.lerp(b[0], part), p1.lerp(b[1], part), lerpf(a[2], b[2], part)]
