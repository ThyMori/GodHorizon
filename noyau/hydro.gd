# Rivières et lacs du monde sur la carte (commande de console « carte »), d'après Natural Earth 1:10 m (domaine public) :
# grands fleuves du monde, rivières d'Europe, lacs. Fichier donnees/hydro.bin, préparé par
# outils/preparer_hydro.py. Les tracés sont convertis une fois en coordonnées de carte (fil à part),
# puis dessinés directement avec une transformation (aucun calcul point par point à chaque image).
extends RefCounted

const FICHIER := "res://donnees/hydro.bin"
const EAU := Color(0.36, 0.62, 0.95)              # bleu des rivières et des lacs
const RIVIERE := 0                                 # genres de tracés
const LAC := 1
const CONTOUR := 2                                 # lac dont la forme ne se remplit pas : contour seul

var pret := false                                  # vrai quand les tracés sont chargés
var _traces := []                                  # [genre, zoom minimal, points (coordonnées de carte), rectangle]


## Lit le fichier et prépare les tracés (à lancer une fois, dans un fil à part).
func charger() -> void:
	var f := FileAccess.open(FICHIER, FileAccess.READ)
	if f == null:
		return                                     # pas de fichier : la carte reste sans rivières
	var liste := []
	var nombre := f.get_32()                       # nombre de tracés
	for i in nombre:
		var genre := f.get_8()                     # rivière ou lac
		var zoom := f.get_8()                      # zoom à partir duquel on l'affiche
		var n := f.get_32()                        # nombre de points
		var brut := f.get_buffer(n * 8).to_float32_array()   # longitude, latitude, longitude…
		var pts := PackedVector2Array()
		pts.resize(n)
		for k in n:
			pts[k] = _carte(brut[2 * k + 1], brut[2 * k])     # en coordonnées de carte (0 à 1)
		var cadre := Rect2(pts[0], Vector2.ZERO)
		for p in pts:
			cadre = cadre.expand(p)                # rectangle qui contient le tracé
		if genre == LAC and Geometry2D.triangulate_polygon(pts).is_empty():
			genre = CONTOUR                        # forme impossible à remplir : on trace son bord
		liste.append([genre, zoom, pts, cadre])
	_traces = liste
	pret = true


## Dessine les tracés visibles sur « toile ». La toile doit déjà avoir la transformation
## coordonnées de carte → écran ; « echelle » = pixels par unité de carte ; « vue » = partie visible.
func dessiner(toile: CanvasItem, vue: Rect2, zoom: float, echelle: float) -> void:
	if not pret:
		return
	var largeur := clampf((zoom - 4.0) * 0.5, 1.0, 3.0) / echelle   # trait de 1 à 3 pixels selon le zoom
	for t in _traces:
		if zoom < t[1] or not vue.intersects(t[3]):
			continue                               # trop petit à ce zoom, ou hors de l'écran
		match t[0]:
			LAC:
				toile.draw_colored_polygon(t[2], EAU)
			CONTOUR:
				toile.draw_polyline(t[2], EAU, largeur)
			_:
				toile.draw_polyline(t[2], EAU, largeur)


# Même projection que la carte (Mercator, 0 à 1 sur le monde).
static func _carte(lat: float, lon: float) -> Vector2:
	var r := deg_to_rad(clampf(lat, -85.0, 85.0))
	return Vector2((lon + 180.0) / 360.0, (1.0 - log(tan(r) + 1.0 / cos(r)) / PI) * 0.5)
