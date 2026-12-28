# Trafic aérien et maritime (1.95.0, demande de Thierry : voir des avions dans le ciel et croiser des bateaux, partout dans le monde).
# Pas de temps réel : les ROUTES HABITUELLES sont dans donnees/ (outils/preparer_trafic.py : OpenFlights pour les lignes aériennes,
# « Global Shipping Lanes » pour les routes maritimes) et le trafic en est déduit, de façon déterministe à partir de l'heure :
# le même avion est au même endroit pour tout le monde au même instant, sans rien sauvegarder ni télécharger.
# - Avions : chaque paire d'aéroports a `freq` vols par jour et par sens ; l'heure de départ de chaque vol vient d'un hachage
#   (jour, route, sens, numéro), entre 5 h et 23 h heure locale du départ ; durée = 30 min de sol et de montée + distance / 230 m/s.
# - Bateaux : chaque tronçon de route maritime porte un bateau tous les 90 km (majeure), 180 km (moyenne), 350 km (mineure) ou à l'espacement donné dans le fichier (couloirs et ferries faits à la main) ;
#   chacun a sa vitesse (5,5 à 12,5 m/s) et son sens, et tourne en boucle sur son tronçon.
# Logique pure : aucune dépendance au jeu (le nœud monde/trafic.gd l'affiche).
extends RefCounted

const R_TERRE := 6371000.0                       # rayon de la Terre (m)
const METRES_DEGRE := 111320.0                   # mètres par degré de latitude
const VITESSE_AVION := 230.0                     # m/s en moyenne sur le trajet (≈ 830 km/h)
const SOL_ET_MONTEE := 1800.0                    # secondes ajoutées à la durée d'un vol (roulage, montée, approche)
const DUREE_MAX := 21.0 * 3600.0                 # aucun vol ne dure plus (les plus longs : 17 h)
const DOSSIER := "res://donnees/"                # fichiers fabriqués par outils/preparer_trafic.py

## Aéroports : positions (unité) et (lat, lon).
var aeroports_v := PackedVector3Array()
var aeroports_ll := PackedVector2Array()
## Routes : indices des deux aéroports, vols par jour et par sens, angle (rad) entre les deux, normale du plan.
var routes_a := PackedInt32Array()
var routes_b := PackedInt32Array()
var routes_freq := PackedByteArray()
var routes_angle := PackedFloat32Array()
var routes_normale := PackedVector3Array()
## Tronçons maritimes : {classe, lat_lon: PackedVector2Array, cum: PackedFloat64Array (m), longueur, nombre, boite: Rect2}.
var mer: Array[Dictionary] = []
## Vrai quand tout est lu.
var pret := false


## Lit les trois fichiers de donnees/. Peut être appelé dans un fil. Faux si un fichier manque.
func charger() -> bool:
	pret = false
	var fa := FileAccess.open(DOSSIER + "trafic_aeroports.txt", FileAccess.READ)
	var fr := FileAccess.open(DOSSIER + "trafic_routes.txt", FileAccess.READ)
	var fm := FileAccess.open(DOSSIER + "trafic_mer.txt", FileAccess.READ)
	if fa == null or fr == null or fm == null:
		return false
	for l: String in fa.get_as_text().split("\n", false):           # « indice;lat;lon;nombre de routes »
		var c := l.split(";")
		aeroports_ll.append(Vector2(float(c[1]), float(c[2])))
		aeroports_v.append(vecteur(float(c[1]), float(c[2])))
	for l: String in fr.get_as_text().split("\n", false):           # « a;b;vols par jour et par sens »
		var c := l.split(";")
		var a := int(c[0])
		var b := int(c[1])
		routes_a.append(a)
		routes_b.append(b)
		routes_freq.append(int(c[2]))
		var ang := angle(aeroports_v[a], aeroports_v[b])
		routes_angle.append(ang)
		routes_normale.append(aeroports_v[a].cross(aeroports_v[b]).normalized())
	for l: String in fm.get_as_text().split("\n", false):           # « classe;espace en m;lat,lon lat,lon … »
		var parts := l.split(";")
		var pts := PackedVector2Array()
		for p: String in parts[2].split(" ", false):
			var ll := p.split(",")
			pts.append(Vector2(float(ll[0]), float(ll[1])))
		var cum := PackedFloat64Array([0.0])
		for i in range(1, pts.size()):
			cum.append(cum[i - 1] + distance_ll(pts[i - 1], pts[i]))
		var classe := int(parts[0])
		var boite := Rect2(pts[0], Vector2.ZERO)
		for p: Vector2 in pts:
			boite = boite.expand(p)
		var longueur: float = cum[cum.size() - 1]
		mer.append({"classe": classe, "lat_lon": pts, "cum": cum, "longueur": longueur,
			"nombre": maxi(1, int(longueur / float(parts[1]))), "boite": boite})
	pret = true
	return true


# ─── Géométrie sur la sphère ──────────────────────────────────────────────────────────

## Vecteur unité (centre de la Terre → point) d'une latitude / longitude en degrés.
static func vecteur(lat: float, lon: float) -> Vector3:
	var p := deg_to_rad(lat)
	var l := deg_to_rad(lon)
	return Vector3(cos(p) * cos(l), cos(p) * sin(l), sin(p))


## Latitude / longitude (degrés) d'un vecteur unité.
static func lat_lon(v: Vector3) -> Vector2:
	return Vector2(rad_to_deg(asin(clampf(v.z, -1.0, 1.0))), rad_to_deg(atan2(v.y, v.x)))


## Angle (rad) entre deux vecteurs unité.
static func angle(a: Vector3, b: Vector3) -> float:
	return atan2(a.cross(b).length(), a.dot(b))


## Distance (m) entre deux points (lat, lon) en degrés, sur le grand cercle.
static func distance_ll(a: Vector2, b: Vector2) -> float:
	return angle(vecteur(a.x, a.y), vecteur(b.x, b.y)) * R_TERRE


## Point à la fraction f (0 à 1) du grand cercle de a vers b ; `ang` = angle entre a et b.
static func interpoler(a: Vector3, b: Vector3, ang: float, f: float) -> Vector3:
	if ang < 1e-6:
		return a
	var s := sin(ang)
	return (a * sin((1.0 - f) * ang) + b * sin(f * ang)) / s


## Distance (m) d'un point p à l'arc a-b (grand cercle, de longueur `ang`, plan de normale n).
static func distance_arc(p: Vector3, a: Vector3, b: Vector3, ang: float, n: Vector3) -> float:
	var h := p - n * p.dot(n)                             # p projeté sur le plan du grand cercle
	if h.length_squared() > 1e-12:
		h = h.normalized()
		if angle(a, h) <= ang and angle(h, b) <= ang:     # la projection tombe dans l'arc
			return angle(p, h) * R_TERRE
	return minf(angle(p, a), angle(p, b)) * R_TERRE       # sinon, l'extrémité la plus proche


# ─── Hasard stable ────────────────────────────────────────────────────────────────────

## Nombre de 0 à 1 qui ne dépend que des trois entiers donnés (même résultat partout, toujours).
static func alea(a: int, b: int, c: int) -> float:
	var h: int = (a * 73856093) ^ (b * 19349663) ^ (c * 83492791)
	h = (h ^ (h >> 15)) * 2246822519 & 0xFFFFFFFF
	h = (h ^ (h >> 13)) * 3266489917 & 0xFFFFFFFF
	h = h ^ (h >> 16)
	return float(h & 0xFFFFFF) / 16777216.0


# ─── Avions ───────────────────────────────────────────────────────────────────────────

## Durée (s) d'un vol sur une route de `ang` radians.
static func duree_vol(ang: float) -> float:
	return SOL_ET_MONTEE + ang * R_TERRE / VITESSE_AVION


## Altitude de croisière (m) d'un vol de `dist` mètres ; `u` (0 à 1) choisit le niveau de vol.
static func croisiere(dist: float, u: float) -> float:
	var h := minf(11800.0, 2500.0 + dist * 0.0085)         # court : bas ; long : haut
	return maxf(1500.0, roundf((h - u * 1500.0) / 300.0) * 300.0)


## Vols de la route r (aller et retour) qui sont en l'air entre les instants t0 et t1 (secondes UTC) ; chaque vol :
## {a, b (vecteurs), ang, dep, duree, h (croisière), sens}. Ajoutés à `sortie`.
func vols_route(r: int, t0: float, t1: float, sortie: Array[Dictionary]) -> void:
	var ang := routes_angle[r]
	var duree := duree_vol(ang)
	var j_min := floori((t0 - DUREE_MAX - 12.0 * 3600.0) / 86400.0)    # jours dont un vol peut encore voler à t0
	var j_max := floori((t1 + 8.0 * 3600.0) / 86400.0)
	for sens in 2:
		var ia := routes_a[r] if sens == 0 else routes_b[r]
		var ib := routes_b[r] if sens == 0 else routes_a[r]
		var decalage := aeroports_ll[ia].y / 15.0 * 3600.0          # heure locale = UTC + longitude / 15
		for j in range(j_min, j_max + 1):
			for k in routes_freq[r]:
				var u := alea(r * 2 + sens, j, k)
				var dep := j * 86400.0 + (5.0 + 18.0 * u) * 3600.0 - decalage
				if dep > t1 or dep + duree < t0:
					continue
				sortie.append({"a": aeroports_v[ia], "b": aeroports_v[ib], "ang": ang, "dep": dep, "duree": duree,
					"h": croisiere(ang * R_TERRE, alea(r, j * 2 + sens, k + 99)), "sens": sens})


## Routes passant à moins de `rayon` mètres du point p (vecteur unité).
func routes_proches(p: Vector3, rayon: float) -> PackedInt32Array:
	var res := PackedInt32Array()
	for r in routes_a.size():
		if distance_arc(p, aeroports_v[routes_a[r]], aeroports_v[routes_b[r]], routes_angle[r], routes_normale[r]) < rayon:
			res.append(r)
	return res


## Tous les vols en l'air (entre t0 et t1) sur les routes passant à moins de `rayon` m du point (lat, lon).
func vols_autour(lat: float, lon: float, rayon: float, t0: float, t1: float) -> Array[Dictionary]:
	var sortie: Array[Dictionary] = []
	for r in routes_proches(vecteur(lat, lon), rayon):
		vols_route(r, t0, t1, sortie)
	return sortie


## État d'un vol à l'instant t : {lat, lon, h (altitude m), cap (rad, 0 = nord, sens horaire)} ; vide s'il n'est pas en l'air.
static func etat_vol(v: Dictionary, t: float) -> Dictionary:
	var f := (t - float(v["dep"])) / float(v["duree"])
	if f < 0.0 or f > 1.0:
		return {}
	var a: Vector3 = v["a"]
	var b: Vector3 = v["b"]
	var ang: float = v["ang"]
	var p := lerpf(f, f * f * (3.0 - 2.0 * f), 0.6)               # lent au sol, plus vite au milieu
	var pos := interpoler(a, b, ang, p)
	var devant := interpoler(a, b, ang, minf(1.0, p + 0.002))
	if devant.distance_squared_to(pos) < 1e-14:
		devant = interpoler(a, b, ang, maxf(0.0, p - 0.002))
		devant = pos + (pos - devant)
	var dist: float = ang * R_TERRE
	var h: float = v["h"]
	var montee := clampf(p * dist / (h * 14.0), 0.0, 1.0)         # 14 m de long par mètre de hauteur à la montée
	var descente := clampf((1.0 - p) * dist / (h * 18.0), 0.0, 1.0)
	var alt := h * minf(montee * montee * (3.0 - 2.0 * montee), descente * descente * (3.0 - 2.0 * descente))
	var ll := lat_lon(pos)
	# Cap : direction du déplacement dans le plan nord / est du point.
	var est := Vector3(-pos.y, pos.x, 0.0).normalized()
	var nord := pos.cross(est) * -1.0
	var d := devant - pos
	return {"lat": ll.x, "lon": ll.y, "h": alt, "cap": atan2(d.dot(est), d.dot(nord))}


# ─── Bateaux ──────────────────────────────────────────────────────────────────────────

## Vitesse (m/s) du bateau j du tronçon i.
static func vitesse_bateau(i: int, j: int) -> float:
	return 5.5 + 7.0 * alea(i, j, 1)


## Distance (m) parcourue depuis le début du tronçon i par le bateau j à l'instant t.
func abscisse(i: int, j: int, t: float) -> float:
	var longueur: float = mer[i]["longueur"]
	var sens := 1.0 if alea(i, j, 2) < 0.5 else -1.0
	return fposmod(alea(i, j, 3) * longueur + sens * vitesse_bateau(i, j) * t, longueur)


## Bateaux (tronçon, numéro) à moins de `rayon` m environ du point (lat, lon) à l'instant t.
func bateaux_autour(lat: float, lon: float, rayon: float, t: float) -> Array[Vector2i]:
	var res: Array[Vector2i] = []
	var echelle := Vector2(cos(deg_to_rad(lat)) * METRES_DEGRE, METRES_DEGRE)         # degrés → mètres (x : lon, y : lat)
	for i in troncons_proches(lat, lon, rayon / METRES_DEGRE * 1.5 + 0.2):
		var pts: PackedVector2Array = mer[i]["lat_lon"]
		var cum: PackedFloat64Array = mer[i]["cum"]
		var meilleur := INF                                     # distance du point au tronçon
		var s_etoile := 0.0                                     # abscisse du point du tronçon le plus proche
		for k in range(1, pts.size()):
			var a := _local(pts[k - 1], lat, lon, echelle)
			var b := _local(pts[k], lat, lon, echelle)
			var ab := b - a
			var q := clampf(-a.dot(ab) / maxf(ab.length_squared(), 1e-9), 0.0, 1.0)  # projection du joueur (l'origine) sur le segment
			var d := (a + ab * q).length()
			if d < meilleur:
				meilleur = d
				s_etoile = cum[k - 1] + (cum[k] - cum[k - 1]) * q
		if meilleur > rayon:
			continue
		var longueur: float = mer[i]["longueur"]
		for j in nombre_bateaux(i):
			var ecart := absf(abscisse(i, j, t) - s_etoile)
			if minf(ecart, longueur - ecart) <= rayon * 1.2 + 2000.0:
				res.append(Vector2i(i, j))
	return res


## Point (lat, lon) du tronçon en mètres autour du joueur (lat0, lon0) ; la longitude est ramenée à ±180°.
static func _local(p: Vector2, lat0: float, lon0: float, echelle: Vector2) -> Vector2:
	var dl := fposmod(p.y - lon0 + 180.0, 360.0) - 180.0
	return Vector2(dl * echelle.x, (p.x - lat0) * echelle.y)


## Type de bateau (0 cargo, 1 pétrolier, 2 ferry, 3 voilier, 4 chalutier ; mêmes numéros que monde/formes_bateaux.gd) du bateau j du
## tronçon i de cette classe : routes du monde → cargos et pétroliers, rail de la Manche → plus de pétroliers, lignes de ferry →
## ferries, pêche et plaisance (classe 5) → voiliers et chalutiers. Toujours le même pour le même bateau.
static func type_bateau(classe: int, i: int, j: int) -> int:
	var u := alea(i, j, 7)
	match classe:
		4:
			return 2
		5:
			return 3 if u < 0.5 else 4
		3:
			return 1 if u < 0.4 else 0
		_:
			return 1 if u < 0.35 else 0


## Position du bateau j du tronçon i à l'instant t : {lat, lon, cap (rad), taille (0,7 à 1,1), classe, type, teinte (indice dans
## CHARTE.BATEAU_TEINTES)}. Tout ce qui n'est pas la position ne dépend que de (i, j) : la couleur d'un bateau ne change jamais.
func etat_bateau(i: int, j: int, t: float) -> Dictionary:
	var m := mer[i]
	var longueur: float = m["longueur"]
	var sens := 1.0 if alea(i, j, 2) < 0.5 else -1.0
	var s := abscisse(i, j, t)                                  # abscisse sur le tronçon
	var cum: PackedFloat64Array = m["cum"]
	var pts: PackedVector2Array = m["lat_lon"]
	var lo := 0
	var hi := cum.size() - 1
	while hi - lo > 1:                                          # recherche du segment par dichotomie
		var mil := (lo + hi) / 2
		if cum[mil] <= s:
			lo = mil
		else:
			hi = mil
	var seg: float = cum[hi] - cum[lo]
	var q := (s - cum[lo]) / seg if seg > 0.0 else 0.0
	var pos := pts[lo].lerp(pts[hi], q)
	var dir := (pts[hi] - pts[lo]) * sens                       # (Δlat, Δlon) dans le sens de la marche
	var cap := atan2(dir.y * cos(deg_to_rad(pos.x)), dir.x)     # 0 = nord, sens horaire
	var classe := int(m["classe"])
	return {"lat": pos.x, "lon": pos.y, "cap": cap, "taille": 0.7 + 0.4 * alea(i, j, 4), "classe": classe,
		"type": type_bateau(classe, i, j), "teinte": int(alea(i, j, 6) * 6.0) % 6}


## Tronçons dont la boîte (agrandie de `marge` degrés) contient le point.
func troncons_proches(lat: float, lon: float, marge: float) -> PackedInt32Array:
	var res := PackedInt32Array()
	for i in mer.size():
		if (mer[i]["boite"] as Rect2).grow(marge).has_point(Vector2(lat, lon)):
			res.append(i)
	return res


## Nombre de bateaux du tronçon i.
func nombre_bateaux(i: int) -> int:
	return int(mer[i]["nombre"])
