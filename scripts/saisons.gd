# Saisons de la végétation : feuilles, couleurs d'automne, herbe d'hiver, selon la date et la latitude.
# Calcul pur (aucun nœud, aucun réseau) : une date et une latitude donnent l'état des plantes.
# Dates moyennes pour la France à 47° de latitude ; plus au nord tout est décalé
# (printemps plus tard, automne plus tôt) d'environ 1,5 jour par degré.
extends RefCounted


## Jour de l'année (0 au 1er janvier, ~365 au 31 décembre) d'un instant unix.
## Dans l'hémisphère sud, les saisons sont inversées : on décale d'une demi-année.
static func jour(unix: float, latitude: float) -> float:
	var d := Time.get_datetime_dict_from_unix_time(int(unix))              # date du jour (UTC)
	var debut := Time.get_unix_time_from_datetime_dict({"year": d["year"], "month": 1, "day": 1,
		"hour": 0, "minute": 0, "second": 0})                               # 1er janvier de la même année
	var j := (unix - debut) / 86400.0                                       # jours écoulés depuis le 1er janvier
	if latitude < 0.0:
		j = fposmod(j + 182.6, 365.25)                                      # hémisphère sud : six mois d'écart
	return j


## État de la végétation : dictionnaire de valeurs entre 0 et 1.
## « feuilles » : 0 = arbres nus, 1 = feuillage complet.
## « automne » : part des feuilles jaunies ou rousses.
## « printemps » : feuilles jeunes, d'un vert clair.
## « herbe_terne » : herbe d'hiver, moins verte.
static func etat(unix: float, latitude: float) -> Dictionary:
	var j := jour(unix, latitude)
	var d := (absf(latitude) - 47.0) * 1.5          # retard du printemps (et avance de l'automne) en jours
	var feuilles := smoothstep(95.0 + d, 135.0 + d, j) * (1.0 - smoothstep(290.0 - d, 330.0 - d, j))
	var automne := smoothstep(255.0 - d, 300.0 - d, j)                      # de mi-septembre à fin octobre
	var printemps := smoothstep(95.0 + d, 120.0 + d, j) * (1.0 - smoothstep(140.0 + d, 175.0 + d, j))
	var terne := maxf(1.0 - smoothstep(55.0 + d, 110.0 + d, j), smoothstep(305.0 - d, 350.0 - d, j))
	return {"feuilles": feuilles, "automne": automne, "printemps": printemps, "herbe_terne": terne}
