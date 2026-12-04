# Toutes les communes de France (environ 35 000) pour la carte : nom, position et population.
# Lues une fois dans donnees/communes.txt (préparé par outils/preparer_communes.py), dans un fil
# à part pour ne pas figer le jeu, puis rangées par cases d'un demi-degré pour les retrouver vite.
extends RefCounted

const FICHIER := "res://donnees/communes.txt"   # « nom;latitude;longitude;population », plus peuplées d'abord
const CASE := 0.5                               # côté d'une case de rangement, en degrés

var pret := false        # vrai quand le fichier est lu
var _cases := {}         # Vector2i → Array de [nom, latitude, longitude, population], plus peuplées d'abord


## Lance la lecture du fichier dans un fil à part (appelé une fois).
func charger() -> void:
	WorkerThreadPool.add_task(_lire)


# (Fil à part) Lit le fichier et range chaque commune dans sa case.
func _lire() -> void:
	var cases := {}
	var f := FileAccess.open(FICHIER, FileAccess.READ)
	if f == null:
		return                                      # fichier absent : la carte reste sans communes
	while not f.eof_reached():
		var morceaux := f.get_line().split(";")
		if morceaux.size() < 4:
			continue                                # ligne vide ou abîmée
		var lat := morceaux[1].to_float()
		var lon := morceaux[2].to_float()
		var k := Vector2i(floori(lat / CASE), floori(lon / CASE))
		if not cases.has(k):
			cases[k] = []
		cases[k].append([morceaux[0], lat, lon, morceaux[3].to_int()])   # l'ordre du fichier est gardé
	_cases = cases
	pret = true


## Communes d'au moins « population_min » habitants dans le rectangle donné (degrés), plus peuplées d'abord.
func dans(lat_min: float, lat_max: float, lon_min: float, lon_max: float, population_min: int) -> Array:
	var trouvees := []
	if not pret:
		return trouvees
	for i in range(floori(lat_min / CASE), floori(lat_max / CASE) + 1):
		for j in range(floori(lon_min / CASE), floori(lon_max / CASE) + 1):
			for c in _cases.get(Vector2i(i, j), []):
				if c[3] < population_min:
					break                           # la suite de la case est moins peuplée
				if c[1] >= lat_min and c[1] <= lat_max and c[2] >= lon_min and c[2] <= lon_max:
					trouvees.append(c)
	trouvees.sort_custom(func(a, b): return a[3] > b[3])
	return trouvees
