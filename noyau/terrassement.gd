# Terrassement (1.76.0) : le relief peut être creusé, remblayé, nivelé à la pelle (jeu/terrassement.gd).
# Les changements sont rangés par cases de 2 m (CELLULE) sur une grille FIXE en latitude / longitude (la
# téléportation ne les déplace pas) : chaque case garde l'écart de hauteur voulu (m, négatif = creusé) par
# rapport au relief réel. `altitude.hauteur` ajoute `delta(lat, lon)` (interpolé entre les centres de cases :
# pas de marche) : le sol, la forêt, les bâtiments, la collision lisent tous la même hauteur. Logique pure :
# les registres sont des variables `static`, il n'y a aucun nœud ici. Accrochés plus tard à cette base : cabane
# sur terrain nivelé (`plat`), tranchées d'accès des tunnels, pièces sous le sol (jalon « ponts et souterrains »).
extends RefCounted

const GEO := preload("res://noyau/geo.gd")                # mètres par degré

const CELLULE := 2.0                                      # côté d'une case (m)
const BANDE := 0.25                                       # bande de latitude (degrés) qui fixe la largeur d'une case en longitude
const BLOC := 8.0                                         # (cases) bloc de repérage rapide : « rien par ici » en une lecture
const PROFONDEUR_MAX := 3.0                               # on ne creuse pas plus de 3 m sous le relief réel
const HAUTEUR_MAX := 2.5                                  # on ne remblaie pas plus de 2,5 m au-dessus
const M3_PAR_TERRE := 2.5                                 # une « terre » du sac = 2,5 m³

## Écart de hauteur de chaque case (Vector2i → m). Vide : rien n'a été touché (hauteur() ne coûte rien de plus).
static var cellules := {}
## Blocs de 8 × 8 cases où quelque chose a été fait (avec le tour des cases : lecture interpolée).
static var _blocs := {}
## Augmente à chaque changement (le jeu relit le sol).
static var version := 0


## (1.86.0) Trappes : cases où le sol est percé (collision et maillage retirés) devant et sur l'entrée d'un tunnel.
## Rangées à part (pas sauvegardées : les tunnels les refont), repérées par blocs de 16 × 16 cases.
static var trappes := {}
static var _blocs_trappes := {}


## Perce le sol dans cette case. Rend vrai si elle ne l'était pas.
static func poser_trappe(c: Vector2i) -> bool:
	if trappes.has(c):
		return false
	trappes[c] = true
	_blocs_trappes[Vector2i(floori(float(c.x) / 16.0), floori(float(c.y) / 16.0))] = true
	return true


## Vrai si le point (latitude, longitude) est dans une case percée.
static func trappe(lat: float, lon: float) -> bool:
	return not trappes.is_empty() and trappes.has(cellule_de(lat, lon))


## Vrai s'il y a une trappe quelque part dans ce rectangle (degrés) : évite de tout tester sur un morceau sans tunnel.
static func trappes_dans(lat_a: float, lat_b: float, lon_a: float, lon_b: float) -> bool:
	if trappes.is_empty():
		return false
	var c0 := cellule_de(minf(lat_a, lat_b), minf(lon_a, lon_b))
	var c1 := cellule_de(maxf(lat_a, lat_b), maxf(lon_a, lon_b))
	for bx in range(floori(float(c0.x) / 16.0), floori(float(c1.x) / 16.0) + 1):
		for by in range(floori(float(minf(c0.y, c1.y)) / 16.0), floori(float(maxf(c0.y, c1.y)) / 16.0) + 1):
			if _blocs_trappes.has(Vector2i(bx, by)):
				return true
	return false


static func _dlat() -> float:
	return CELLULE / GEO.METRES_PAR_DEGRE


# Largeur d'une case en longitude (degrés) pour une latitude (cos pris au milieu de la bande : cases alignées dans la bande).
static func _dlon(lat: float) -> float:
	var milieu := (floorf(lat / BANDE) + 0.5) * BANDE
	return CELLULE / (GEO.METRES_PAR_DEGRE * maxf(0.002, cos(deg_to_rad(clampf(milieu, -89.0, 89.0)))))


## La case qui contient ce point (latitude, longitude).
static func cellule_de(lat: float, lon: float) -> Vector2i:
	return Vector2i(floori(lat / _dlat()), floori(lon / _dlon(lat)))


## Centre d'une case : (latitude, longitude).
static func centre(c: Vector2i) -> Vector2:
	var lat := (float(c.x) + 0.5) * _dlat()
	return Vector2(lat, (float(c.y) + 0.5) * _dlon(lat))


# Marque les blocs touchés par une case (la lecture interpolée regarde la case et sa voisine).
static func _marquer(c: Vector2i) -> void:
	for dx: int in [-1, 0]:
		for dy: int in [-1, 0]:
			_blocs[Vector2i(floori(float(c.x + dx) / BLOC), floori(float(c.y + dy) / BLOC))] = true


## Écart de hauteur (m) en un point (latitude, longitude) : interpolation entre les centres des 4 cases voisines.
static func delta(lat: float, lon: float) -> float:
	if cellules.is_empty():
		return 0.0
	var u := lat / _dlat() - 0.5                          # position en cases, 0 = centre de la case 0
	var v := lon / _dlon(lat) - 0.5
	var iu := floori(u)
	var iv := floori(v)
	if not _blocs.has(Vector2i(floori(float(iu) / BLOC), floori(float(iv) / BLOC))):
		return 0.0
	var fu := u - float(iu)
	var fv := v - float(iv)
	var a: float = cellules.get(Vector2i(iu, iv), 0.0)
	var b: float = cellules.get(Vector2i(iu, iv + 1), 0.0)
	var c: float = cellules.get(Vector2i(iu + 1, iv), 0.0)
	var d: float = cellules.get(Vector2i(iu + 1, iv + 1), 0.0)
	return lerpf(lerpf(a, b, fv), lerpf(c, d, fv), fu)


## Écart rangé pour une case (0 si rien).
static func valeur(c: Vector2i) -> float:
	return float(cellules.get(c, 0.0))


## Ajoute dd (m) à une case, dans les limites (jamais plus de PROFONDEUR_MAX creusé ni HAUTEUR_MAX remblayé).
## Rend le changement réellement fait.
static func ajouter(c: Vector2i, dd: float) -> float:
	var avant := valeur(c)
	var apres := clampf(avant + dd, minf(-PROFONDEUR_MAX, avant), maxf(HAUTEUR_MAX, avant))   # (une tranchée de tunnel plus profonde reste telle quelle)
	if absf(apres) < 0.005:
		cellules.erase(c)
	else:
		cellules[c] = apres
		_marquer(c)
	version += 1
	return apres - avant


## (1.86.0) Creuse une case jusqu'à « cible » m sous le relief réel (sans limite de profondeur : tranchées des tunnels).
## Jamais moins profond que ce qui y est déjà. Rend vrai si la case a changé.
static func creuser_jusqu_a(c: Vector2i, cible: float) -> bool:
	if cible >= valeur(c) - 0.01:
		return false
	cellules[c] = cible
	_marquer(c)
	version += 1
	return true


## Les cases dont le centre est à moins de « rayon » m du point : [[case, distance (m)]…].
static func autour(lat: float, lon: float, rayon: float) -> Array:
	var liste: Array = []
	var m_lat := GEO.METRES_PAR_DEGRE
	var m_lon := GEO.METRES_PAR_DEGRE * cos(deg_to_rad(lat))
	var c0 := cellule_de(lat, lon)
	var n := ceili(rayon / CELLULE) + 1
	for i in range(c0.x - n, c0.x + n + 1):
		for j in range(c0.y - n * 2, c0.y + n * 2 + 1):   # (en longitude, les cases sont un peu plus larges ou étroites : marge)
			var cc := centre(Vector2i(i, j))
			var d := Vector2((cc.y - lon) * m_lon, (cc.x - lat) * m_lat).length()
			if d <= rayon:
				liste.append([Vector2i(i, j), d])
	return liste


## Poids d'une case selon sa distance au centre du coup de pelle : 1 au centre, 0 au bord.
static func poids(distance: float, rayon: float) -> float:
	var t := clampf(distance / maxf(rayon, 0.01), 0.0, 1.0)
	return 1.0 - t * t


## Le coup de pelle : cases [[case, distance, hauteur actuelle du sol (m)]…] → changements [[case, dd]…].
## mode « creuser » : -pas m ; « remblayer » : +pas m ; « niveler » : tire vers `cible` (m) de pas m au plus.
## Le poids (fort au centre) arrondit le trou ou la butte. Les limites de profondeur et de hauteur sont respectées.
static func plan(mode: String, cases: Array, rayon: float, pas: float, cible: float) -> Array:
	var sortie: Array = []
	for e: Array in cases:
		var c: Vector2i = e[0]
		var w := poids(float(e[1]), rayon)
		var dd := 0.0
		match mode:
			"creuser":
				dd = -pas * w
			"remblayer":
				dd = pas * w
			"niveler":
				dd = clampf(cible - float(e[2]), -pas, pas) * minf(1.0, w * 2.0)
		var cur := valeur(c)
		dd = clampf(cur + dd, -PROFONDEUR_MAX, HAUTEUR_MAX) - cur      # limites
		if absf(dd) >= 0.01:
			sortie.append([c, dd])
	return sortie


## Volumes d'un plan (m³) : x = terre enlevée, y = terre ajoutée.
static func volumes(p: Array) -> Vector2:
	var v := Vector2.ZERO
	for e: Array in p:
		var m3 := absf(float(e[1])) * CELLULE * CELLULE
		if float(e[1]) < 0.0:
			v.x += m3
		else:
			v.y += m3
	return v


## Nombre de « terre » du sac pour un volume (au moins 1 s'il y a quelque chose).
static func terres(m3: float) -> int:
	return 0 if m3 < 0.05 else maxi(1, roundi(m3 / M3_PAR_TERRE))


## Applique un plan ; rend le nombre de cases changées.
static func appliquer(p: Array) -> int:
	for e: Array in p:
		ajouter(e[0] as Vector2i, float(e[1]))
	return p.size()


## Vrai si le sol à moins de « rayon » m du point (x, z du monde) ne varie pas de plus de « tolerance » m
## (hauteurs relevées par l'appelant : liste de hauteurs). Accroche pour les cabanes : un terrain nivelé.
static func plat(hauteurs: PackedFloat32Array, tolerance: float) -> bool:
	if hauteurs.is_empty():
		return false
	var bas := hauteurs[0]
	var haut := hauteurs[0]
	for h: float in hauteurs:
		bas = minf(bas, h)
		haut = maxf(haut, h)
	return haut - bas <= tolerance


## Tout remettre comme au début (commande « terrasser oublier »).
static func oublier() -> void:
	cellules.clear()
	_blocs.clear()
	version += 1


## Pour la sauvegarde : [x, y, écart en mm] à la suite.
static func pour_sauvegarde() -> PackedInt32Array:
	var t := PackedInt32Array()
	for c: Vector2i in cellules:
		t.append(c.x)
		t.append(c.y)
		t.append(roundi(float(cellules[c]) * 1000.0))
	return t


## Relit la sauvegarde (même forme).
static func reprendre(t: PackedInt32Array) -> void:
	cellules.clear()
	_blocs.clear()
	for i in range(0, t.size() - 2, 3):
		var c := Vector2i(t[i], t[i + 1])
		var v := clampf(float(t[i + 2]) / 1000.0, -PROFONDEUR_MAX, HAUTEUR_MAX)
		if absf(v) >= 0.005:
			cellules[c] = v
			_marquer(c)
	version += 1
