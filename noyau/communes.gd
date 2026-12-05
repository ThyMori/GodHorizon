# Noms de la carte : toutes les communes de France (environ 35 000) et les grandes villes du monde
# (environ 2 000, Natural Earth). Lues une fois dans donnees/communes.txt (outils/preparer_communes.py)
# et donnees/villes_monde.txt (outils/preparer_villes_monde.py), dans un fil à part pour ne pas
# figer le jeu, puis rangées par cases d'un demi-degré pour les retrouver vite.
# Chaque nom : [nom, latitude, longitude, population, capitale (bool), vue large seulement (bool)].
extends RefCounted

const FICHIER := "res://donnees/communes.txt"   # « nom;latitude;longitude;population », plus peuplées d'abord
const MONDE := "res://donnees/villes_monde.txt"  # « nom;lat;lon;population;capitale;france »
const CASE := 0.5                               # côté d'une case de rangement, en degrés

var pret := false        # vrai quand le fichier est lu
var _cases := {}         # Vector2i → Array de noms (voir en tête), plus peuplés d'abord
var _grandes := []       # noms d'au moins GRANDE habitants, plus peuplés d'abord (vue du monde entier)
const GRANDE := 500000   # en vue large, on parcourt cette courte liste plutôt que des milliers de cases


## Lance la lecture du fichier dans un fil à part (appelé une fois).
func charger() -> void:
	WorkerThreadPool.add_task(_lire)


# (Fil à part) Lit les deux fichiers et range chaque nom dans sa case.
func _lire() -> void:
	var cases := {}
	_lire_fichier(FICHIER, cases)                   # communes de France
	_lire_fichier(MONDE, cases)                     # grandes villes du monde
	for k: Vector2i in cases:                       # les deux listes mêlées : plus peuplés d'abord dans chaque case
		var liste: Array = cases[k]
		liste.sort_custom(func(a: Array, b: Array) -> bool: return a[3] > b[3])
	var grandes := []
	for k: Vector2i in cases:
		for c: Array in cases[k]:
			if c[3] >= GRANDE:
				grandes.append(c)                   # assez grande pour la vue du monde
	grandes.sort_custom(func(a: Array, b: Array) -> bool: return a[3] > b[3])
	_grandes = grandes
	_cases = cases
	pret = true


# (Fil à part) Ajoute aux cases les noms d'un fichier (absent : rien).
func _lire_fichier(chemin: String, cases: Dictionary) -> void:
	var f := FileAccess.open(chemin, FileAccess.READ)
	if f == null:
		return                                      # fichier absent : la carte reste sans ces noms
	while not f.eof_reached():
		var morceaux := f.get_line().split(";")
		if morceaux.size() < 4:
			continue                                # ligne vide ou abîmée
		var lat := morceaux[1].to_float()
		var lon := morceaux[2].to_float()
		var capitale := morceaux.size() > 4 and morceaux[4] == "1"       # capitale d'un pays
		var large := morceaux.size() > 5 and morceaux[5] == "1"          # ville de France : vue large seulement
		var k := Vector2i(floori(lat / CASE), floori(lon / CASE))
		if not cases.has(k):
			cases[k] = []
		cases[k].append([morceaux[0], lat, lon, morceaux[3].to_int(), capitale, large])


## Noms d'au moins « population_min » habitants dans le rectangle donné (degrés), plus peuplés d'abord.
## « vue_large » faux : les grandes villes de France de Natural Earth sont laissées aux communes.
func dans(lat_min: float, lat_max: float, lon_min: float, lon_max: float, population_min: int, vue_large: bool = false) -> Array:
	var trouvees := []
	if not pret:
		return trouvees
	if population_min >= GRANDE and (lat_max - lat_min) * (lon_max - lon_min) > 400.0:
		for c: Array in _grandes:                   # vue large : la courte liste suffit (déjà triée)
			if c[3] < population_min:
				break
			if c[5] and not vue_large:
				continue
			if c[1] >= lat_min and c[1] <= lat_max and c[2] >= lon_min and c[2] <= lon_max:
				trouvees.append(c)
		return trouvees
	for i in range(floori(lat_min / CASE), floori(lat_max / CASE) + 1):
		for j in range(floori(lon_min / CASE), floori(lon_max / CASE) + 1):
			for c in _cases.get(Vector2i(i, j), []):
				if c[3] < population_min:
					break                           # la suite de la case est moins peuplée
				if c[5] and not vue_large:
					continue                        # de près, la commune du même nom suffit
				if c[1] >= lat_min and c[1] <= lat_max and c[2] >= lon_min and c[2] <= lon_max:
					trouvees.append(c)
	trouvees.sort_custom(func(a, b): return a[3] > b[3])
	return trouvees
