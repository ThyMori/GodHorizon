# Série heure par heure renvoyée par Open-Meteo (météo ou mer) : instants UTC et valeurs de
# chaque mesure, lue à n'importe quel instant (en interpolant entre deux heures).
# Logique pure, sans nœud ni réseau.
extends RefCounted

var lieu := Vector2.ZERO                # lieu demandé (latitude, longitude)
var temps := PackedFloat64Array()       # instants (s depuis 1970, UTC), un par heure
var _valeurs := {}                      # nom de la mesure → PackedFloat32Array (NAN = manquante)


## Lit le texte d'Open-Meteo ; renvoie faux s'il est illisible ou incomplet.
func lire(texte: String, ou: Vector2, mesures: PackedStringArray) -> bool:
	var json: Variant = JSON.parse_string(texte)
	if typeof(json) != TYPE_DICTIONARY:
		return false
	var d: Dictionary = json
	if typeof(d.get("hourly")) != TYPE_DICTIONARY:
		return false
	var h: Dictionary = d["hourly"]
	lieu = ou
	temps = PackedFloat64Array()
	for t: Variant in h.get("time", []):
		temps.append(float(t))
	if temps.size() < 2:
		return false
	for nom: String in mesures:
		var valeurs := PackedFloat32Array()
		for v: Variant in h.get(nom, []):
			valeurs.append(NAN if v == null else float(v))   # valeur manquante (ex. la terre pour la mer)
		if valeurs.size() != temps.size():
			valeurs.resize(temps.size())                    # mesure absente : tout manquant
			valeurs.fill(NAN)
		_valeurs[nom] = valeurs
	return true


## Vrai si l'instant t est dans la série.
func couvre(t: float) -> bool:
	return t >= temps[0] and t <= temps[temps.size() - 1]


## Valeur d'une mesure à l'instant t, entre les deux heures qui l'encadrent ; NAN si inconnue.
func valeur(nom: String, t: float) -> float:
	if not couvre(t) or not _valeurs.has(nom):
		return NAN
	var v: PackedFloat32Array = _valeurs[nom]
	var i := clampi(temps.bsearch(t) - 1, 0, temps.size() - 2)   # heure juste avant t
	var a := v[i]
	var b := v[i + 1]
	if is_nan(a) or is_nan(b):
		return b if is_nan(a) else a
	return lerpf(a, b, (t - temps[i]) / (temps[i + 1] - temps[i]))


## Valeur de l'heure la plus proche (pour les codes et les directions, qu'on ne mélange pas).
func proche(nom: String, t: float) -> float:
	if not couvre(t) or not _valeurs.has(nom):
		return NAN
	var v: PackedFloat32Array = _valeurs[nom]
	return v[clampi(temps.bsearch(t + 1800.0) - 1, 0, temps.size() - 1)]
