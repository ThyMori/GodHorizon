# Fabrique les bâtiments d'un morceau de terrain à partir de leurs contours OpenStreetMap :
# des murs posés sur le sol réel, et un toit en pente posé sur le rectangle qui enveloppe la maison
# (à deux pentes, ou à quatre pentes « en croupe » quand le contour n'est pas un vrai rectangle),
# ou plat pour les grands bâtiments. Couleurs selon la région : ardoise et granit en Bretagne,
# tuiles brunes et crépi clair dans le Bassin parisien, tuiles canal orangées dans le Sud.
# Hors de France, le style suit le climat (climat.gd) : tropical, désert, Amérique du Nord, pays froids.
# Fenêtres, volets et portes sont dessinés par le shader (batiment.gdshader), étage par étage.
# Tout le morceau tient dans un seul maillage (une seule demande de dessin à la carte graphique).
extends RefCounted

const FAITAGE_MAX := 6.0             # hauteur maximale d'un toit en pente (m)
const DEBORD := 0.5                  # le toit dépasse des murs de 50 cm
const SHADER := preload("res://shaders/batiment.gdshader")
const OCC := preload("res://scripts/occupation.gd")    # genres : bâtiment, muret, clôture
const CLIMAT := preload("res://scripts/climat.gd")     # style des maisons selon le climat, hors de France
const MONUMENTS := preload("res://scripts/monuments.gd")   # églises, phares, enseignes…

# Couleurs des murs selon la région, et des toits.
const MURS_BRETAGNE := [Color(0.86, 0.85, 0.80), Color(0.60, 0.58, 0.55), Color(0.70, 0.67, 0.62)]   # chaux, granit
const MURS_NORD := [Color(0.88, 0.85, 0.78), Color(0.84, 0.78, 0.68), Color(0.80, 0.76, 0.70), Color(0.90, 0.88, 0.84)]  # crépi clair, beige, pierre
const MURS_SUD := [Color(0.90, 0.82, 0.66), Color(0.86, 0.72, 0.56), Color(0.92, 0.88, 0.80)]          # ocre, rosé, blanc
const ARDOISE := Color(0.20, 0.21, 0.24)
const TUILES_PLATES := Color(0.48, 0.25, 0.18)       # tuiles plates brunes (Île-de-France, Centre)
const TUILES_CANAL := Color(0.72, 0.40, 0.25)        # tuiles rondes orangées (Sud)
const MURS_TROPIQUES := [Color(0.92, 0.90, 0.82), Color(0.88, 0.80, 0.60), Color(0.76, 0.86, 0.80), Color(0.92, 0.82, 0.76)]   # pastels
const MURS_DESERT := [Color(0.80, 0.68, 0.50), Color(0.86, 0.76, 0.60), Color(0.74, 0.60, 0.44), Color(0.90, 0.86, 0.78)]     # terre crue, ocre
const MURS_AMERIQUE := [Color(0.90, 0.90, 0.86), Color(0.80, 0.82, 0.80), Color(0.70, 0.75, 0.80), Color(0.86, 0.80, 0.66)]   # bardage clair
const MURS_FROID := [Color(0.56, 0.17, 0.13), Color(0.86, 0.74, 0.42), Color(0.88, 0.88, 0.84), Color(0.55, 0.58, 0.55)]      # bois rouge de Falun, jaune, blanc
const TOLE := Color(0.46, 0.48, 0.52)                # tôle ondulée grise (tropiques)
const BARDEAUX := Color(0.27, 0.27, 0.29)            # bardeaux bitumés gris (Amérique du Nord)
const TOIT_FROID := Color(0.20, 0.20, 0.23)          # tôle ou bardeaux sombres (pays froids)
# Par style (voir climat.gd) : murs, toit, part de volets roulants, part de volets battants, pente du toit.
const MURS_STYLE := [MURS_BRETAGNE, MURS_NORD, MURS_SUD, MURS_TROPIQUES, MURS_DESERT, MURS_AMERIQUE, MURS_FROID]
const TOIT_STYLE := [ARDOISE, TUILES_PLATES, TUILES_CANAL, TOLE, TUILES_CANAL, BARDEAUX, TOIT_FROID]
const ROULANTS_STYLE := [0.35, 0.65, 0.4, 0.1, 0.1, 0.0, 0.0]
const VOLETS_STYLE := [1.0, 1.0, 1.0, 0.3, 0.4, 0.15, 0.1]
const PENTE_STYLE := [0.84, 0.84, 0.55, 0.45, 0.4, 0.6, 0.84]
const TOIT_PLAT := Color(0.33, 0.33, 0.34)
const SANS_FENETRE := Vector2(-1.0, -1.0)            # coordonnées de toit : le shader ne dessine pas de fenêtres

var _sommets := PackedVector3Array()
var _normales := PackedVector3Array()
var _couleurs := PackedColorArray()
var _uv := PackedVector2Array()       # sur les murs : (distance le long du mur, hauteur au-dessus du sol), en mètres
var _uv2 := PackedVector2Array()      # sur les murs : (hauteur du mur, longueur du mur)
var _age := PackedByteArray()         # par sommet (CUSTOM0 du shader) : médiéval, post-apo, usure, 0 (0 à 255)
var _vieux := PackedByteArray([0, 0, 100, 0])   # valeurs du bâtiment en cours
var _reperes := []                    # repères de quartier du morceau : [position (x, z), genre 0 vieux centre / 1 zone commerciale]
var _matieres := {}                   # une matière par région (part de volets roulants différente)
var _photos: Texture2DArray = null    # photos de détail : crépi, tuiles canal, tuiles plates, ardoise
var _neige := 0.0                     # neige tombée sur les toits (0 à 1)
var _nuit := 0.0                      # 0 le jour, 1 la nuit (fenêtres allumées)
var _part_allumees := 0.0             # part des fenêtres allumées selon l'heure (eclairage.gd)
## Enseignes des bâtiments remarquables du dernier morceau construit : [position, direction vers la rue, texte].
var panneaux := []
var _region := 0                      # style : 0 Bretagne, 1 nord et Europe, 2 Sud, 3 tropiques, 4 désert, 5 Amérique du Nord, 6 pays froids


## Construit le maillage des bâtiments [[contour (x, z), hauteur, numéro OSM], …].
## hauteur_sol(x, z) donne l'altitude du terrain ; latitude et longitude choisissent le style régional. null si rien.
## « pilote » (le terrain) : si donné, on lui rend la main entre deux bâtiments (await pilote.souffler()).
## « reperes » : vieux centres et zones commerciales autour (occupation.reperes_dans), pour le vieillissement.
func construire(liste: Array, hauteur_sol: Callable, latitude: float, longitude: float, pilote = null, reperes := []) -> ArrayMesh:
	_age = PackedByteArray()
	_reperes = reperes
	_sommets = PackedVector3Array()
	_normales = PackedVector3Array()
	_couleurs = PackedColorArray()
	_uv = PackedVector2Array()
	_uv2 = PackedVector2Array()
	panneaux = []
	var style: int = CLIMAT.biome(latitude, longitude)["style"]
	if style != CLIMAT.STYLE_FRANCE:
		_region = style                                    # hors de France : style du climat
	elif longitude < -1.3 and latitude > 47.0:
		_region = 0                                        # Bretagne : ardoise et granit
	elif latitude < 45.8 or (latitude < 46.6 and longitude > 2.5):
		_region = 2                                        # Sud : tuiles canal
	else:
		_region = 1                                        # Bassin parisien, Centre, Nord : tuiles plates
	for b in liste:
		_vieux = PackedByteArray([0, 0, 100, 0])           # murets, clôtures : un peu usés
		var genre: int = b[3] if b.size() > 3 else OCC.BATI
		if genre == OCC.MURET:
			_muret(b[0], b[1], b[2], hauteur_sol)
		elif genre == OCC.CLOTURE:
			_cloture(b[0], b[1], b[2], hauteur_sol)
		else:
			_batiment(b[0], b[1], b[2], hauteur_sol, b[4] if b.size() > 4 else OCC.MONU_AUCUN, b[5] if b.size() > 5 else "")
		if pilote != null:
			await pilote.souffler()                        # l'image est pleine : on reprend à la suivante
	if _sommets.is_empty():
		return null
	var tableaux := []
	tableaux.resize(Mesh.ARRAY_MAX)
	tableaux[Mesh.ARRAY_VERTEX] = _sommets
	tableaux[Mesh.ARRAY_NORMAL] = _normales
	tableaux[Mesh.ARRAY_COLOR] = _couleurs
	tableaux[Mesh.ARRAY_TEX_UV] = _uv
	tableaux[Mesh.ARRAY_TEX_UV2] = _uv2
	tableaux[Mesh.ARRAY_CUSTOM0] = _age                    # vieillissement, lu par le shader (CUSTOM0)
	var maillage := ArrayMesh.new()
	maillage.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, tableaux, [], {},
		Mesh.ARRAY_CUSTOM_RGBA8_UNORM << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)
	maillage.surface_set_material(0, _materiau())
	return maillage


## Neige sur les toits (0 à 1), pour toutes les matières (et celles créées ensuite).
func regler_neige(part: float) -> void:
	_neige = part
	for m in _matieres.values():
		m.set_shader_parameter("neige_tombee", part)


## Fenêtres allumées la nuit : nuit (0 à 1) et part des fenêtres allumées, pour toutes les matières.
func regler_fenetres(nuit: float, part: float) -> void:
	_nuit = nuit
	_part_allumees = part
	for m in _matieres.values():
		m.set_shader_parameter("nuit", nuit)
		m.set_shader_parameter("fenetres_allumees", part)


## Reçoit les photos de détail et les donne aux matières déjà créées.
func regler_textures(tableau: Texture2DArray) -> void:
	_photos = tableau
	for m in _matieres.values():
		_poser_photos(m)


# Donne les photos (si elles sont prêtes) à une matière.
func _poser_photos(m: ShaderMaterial) -> void:
	if _photos != null:
		m.set_shader_parameter("textures_bati", _photos)
		m.set_shader_parameter("textures_pretes", true)


# Matière commune : couleur des sommets, fenêtres et volets dessinés par le shader.
func _materiau() -> ShaderMaterial:
	if not _matieres.has(_region):
		var m := ShaderMaterial.new()
		m.shader = SHADER
		# Volets roulants : la majorité en Île-de-France et dans le Nord, moins en Bretagne et dans le Sud.
		m.set_shader_parameter("part_roulants", ROULANTS_STYLE[_region])
		m.set_shader_parameter("part_volets", VOLETS_STYLE[_region])   # maisons qui ont des volets battants
		m.set_shader_parameter("tuiles_canal", _region == 2 or _region == 4)   # Sud et désert : tuiles rondes
		m.set_shader_parameter("neige_tombee", _neige)
		m.set_shader_parameter("nuit", _nuit)                        # fenêtres déjà allumées s'il fait nuit
		m.set_shader_parameter("fenetres_allumees", _part_allumees)
		_matieres[_region] = m
		_poser_photos(m)
	return _matieres[_region]


# Un bâtiment : contour (x, z), hauteur totale (m), numéro OSM (pour des couleurs stables).
func _batiment(contour: PackedVector2Array, hauteur: float, numero: int, hauteur_sol: Callable, monument := 0, nom := "") -> void:
	var pts := contour.duplicate()
	if pts.size() > 1 and pts[0] == pts[pts.size() - 1]:
		pts.remove_at(pts.size() - 1)                     # le dernier point répète le premier
	var n := pts.size()
	if n < 3:
		return
	var aire := 0.0                                        # aire signée (le signe donne le sens du contour)
	for i in n:
		var a := pts[i]
		var b := pts[(i + 1) % n]
		aire += a.x * b.y - b.x * a.y
	if absf(aire) < 8.0:
		return                                             # moins de 4 m² : on ignore
	if aire < 0.0:
		pts.reverse()                                      # tous les contours dans le même sens
	aire = absf(aire) * 0.5                                # aire réelle (m²)
	var bas := INF                                         # sol le plus bas et le plus haut sous le bâtiment
	var haut := -INF
	for p in pts:
		var h: float = hauteur_sol.call(p.x, p.y)
		bas = minf(bas, h)
		haut = maxf(haut, h)
	if bas < 0.3:
		return                                             # les pieds dans la mer : contour douteux
	var hasard := RandomNumberGenerator.new()
	hasard.seed = numero                                   # mêmes couleurs à chaque passage
	var murs: Array = MURS_STYLE[_region]
	var mur: Color = murs[hasard.randi() % murs.size()]
	mur = mur * hasard.randf_range(0.93, 1.04)             # nuance propre à chaque maison
	mur.a = hasard.randf()                                 # tirage rangé dans l'alpha : couleur des volets, fenêtres
	var toit: Color = TOIT_STYLE[_region]
	var tirage_toit := hasard.randf()
	if _region == 1 and tirage_toit < 0.2:
		toit = ARDOISE                                     # quelques toits d'ardoise aussi dans le Nord
	elif _region == 3 and tirage_toit < 0.4:
		toit = TUILES_CANAL                                # tropiques : tôle ou tuiles
	elif _region == 6 and tirage_toit < 0.3:
		toit = TUILES_PLATES                               # pays froids : quelques toits de tuiles rouges
	toit = toit * hasard.randf_range(0.85, 1.12)
	toit.a = 1.0
	var base := bas - 0.5                                  # enfoncé un peu dans le sol (pentes)
	_vieillir(pts, hasard, monument)
	# Toit en pente posé sur le rectangle qui enveloppe le mieux la maison (si elle n'est pas trop large).
	var boite := _rectangle_englobant(pts)                 # [4 coins, longueur, largeur]
	var largeur: float = boite[2]
	var remplissage := aire / maxf(boite[1] * largeur, 0.01)   # 1 = vrai rectangle
	if monument != OCC.MONU_AUCUN:
		var fait: bool = MONUMENTS.construire(self, monument, nom, pts, boite, base, haut, hauteur, aire, numero)
		if fait:
			return                                         # forme propre au monument (église, phare…)
		if monument == OCC.MONU_COMMERCE and aire > 600.0:
			hauteur = maxf(hauteur, 7.0)                   # grande surface : toit plat, bandeau plus bas
	var en_pente := largeur <= 16.0 and hauteur <= 15.0 and remplissage > 0.7 and not (monument == OCC.MONU_COMMERCE and aire > 600.0)
	if _region == 4 and tirage_toit < 0.8:
		en_pente = false                                   # désert : surtout des toits-terrasses
	var faitage := minf(0.5 * (largeur + 2.0 * DEBORD) * PENTE_STYLE[_region], FAITAGE_MAX) if en_pente else 0.0
	var corniche := haut + maxf(2.6, hauteur - faitage)    # haut des murs
	# Murs : un rectangle par côté, normale vers l'extérieur ; coordonnées pour les fenêtres.
	for i in n:
		var p := pts[i]
		var q := pts[(i + 1) % n]
		var longueur := (q - p).length()
		var d := (q - p) / maxf(longueur, 0.001)
		var dehors := Vector3(d.y, 0.0, -d.x)              # perpendiculaire vers l'extérieur
		var p0 := Vector3(p.x, base, p.y)
		var q0 := Vector3(q.x, base, q.y)
		var p1 := Vector3(p.x, corniche, p.y)
		var q1 := Vector3(q.x, corniche, q.y)
		var pied := mur * 0.85                             # bas des murs plus sombre (salissures, ombre)
		pied.a = mur.a
		# Sol au pied de ce mur (moyenne de ses deux bouts) : portes et fenêtres comptées depuis là,
		# pour qu'une porte ne flotte pas au-dessus d'un terrain en pente.
		var sol_mur := minf((float(hauteur_sol.call(p.x, p.y)) + float(hauteur_sol.call(q.x, q.y))) * 0.5, haut)
		var dims := Vector2(corniche - sol_mur, longueur)  # hauteur et longueur du mur, pour le shader
		var u_p0 := Vector2(0.0, base - sol_mur)
		var u_q0 := Vector2(longueur, base - sol_mur)
		var u_p1 := Vector2(0.0, corniche - sol_mur)
		var u_q1 := Vector2(longueur, corniche - sol_mur)
		_triangle(q1, p1, p0, dehors, mur, mur, pied, u_q1, u_p1, u_p0, dims)
		_triangle(q1, p0, q0, dehors, mur, pied, pied, u_q1, u_p0, u_q0, dims)
	if en_pente:
		var coins: PackedVector2Array = boite[0]
		var croupe := remplissage < 0.92 or hasard.randf() < 0.3   # contour irrégulier : toit à quatre pentes
		var cheminee := hasard.randf_range(0.15, 0.85) if hasard.randf() < 0.6 else -1.0   # 6 maisons sur 10
		_toit_en_pente(coins, corniche, faitage, toit, mur, croupe, cheminee)
	else:
		_toit_plat(pts, corniche)


# Vieillissement du bâtiment (choix de Thierry : 50 % réel, 25 % post-apocalyptique, 25 % médiéval,
# un peu des trois partout et une dominante par quartier) : près d'une église, d'une mairie ou d'un
# château, plus de maisons médiévales (colombages, petits carreaux) ; près des grandes surfaces et des
# grands bâtiments, plus de maisons abandonnées (vitres cassées, planches, suie, toits percés).
# Toutes sont usées (coulures, mousse). Valeurs rangées dans _vieux, dessinées par batiment.gdshader.
func _vieillir(pts: PackedVector2Array, hasard: RandomNumberGenerator, monument: int) -> void:
	var centre := Vector2.ZERO
	for p in pts:
		centre += p
	centre /= pts.size()
	var vieux_centre := 0.0                                # 1 au pied de l'église, 0 à plus de 260 m
	var zone_commerciale := 0.0                            # 1 contre une grande surface, 0 à plus de 200 m
	for r in _reperes:
		var d: float = centre.distance_to(r[0])
		if r[1] == 0:
			vieux_centre = maxf(vieux_centre, 1.0 - smoothstep(60.0, 260.0, d))
		else:
			zone_commerciale = maxf(zone_commerciale, 1.0 - smoothstep(40.0, 200.0, d))
	var p_medieval := 0.15 + 0.55 * vieux_centre           # loin de tout : 15 % médiéval, 15 % post-apo
	var p_apo := 0.15 + 0.55 * zone_commerciale
	var tirage := hasard.randf()
	var medieval := tirage < p_medieval and monument == OCC.MONU_AUCUN
	var apo := not medieval and tirage < p_medieval + p_apo
	var usure := hasard.randf_range(0.35, 0.8) + (0.2 if apo else 0.0)
	_vieux = PackedByteArray([255 if medieval else 0, int(hasard.randf_range(0.55, 1.0) * 255.0) if apo else 0,
		int(clampf(usure, 0.0, 1.0) * 255.0), 0])


# Plus petit rectangle qui contient le contour, aligné sur l'un de ses côtés.
# Renvoie [4 coins (long côté entre 0 et 1), longueur, largeur].
func _rectangle_englobant(pts: PackedVector2Array) -> Array:
	var meilleur := []
	var meilleure_aire := INF
	for i in pts.size():
		var axe := (pts[(i + 1) % pts.size()] - pts[i]).normalized()   # direction d'un côté
		if axe == Vector2.ZERO:
			continue
		var travers := Vector2(-axe.y, axe.x)
		var a0 := INF
		var a1 := -INF
		var t0 := INF
		var t1 := -INF
		for p in pts:
			a0 = minf(a0, p.dot(axe))                      # étendue le long du côté
			a1 = maxf(a1, p.dot(axe))
			t0 = minf(t0, p.dot(travers))                  # étendue en travers
			t1 = maxf(t1, p.dot(travers))
		var surface := (a1 - a0) * (t1 - t0)
		if surface < meilleure_aire:
			meilleure_aire = surface
			var c0 := axe * a0 + travers * t0
			var c1 := axe * a1 + travers * t0
			var c2 := axe * a1 + travers * t1
			var c3 := axe * a0 + travers * t1
			if a1 - a0 >= t1 - t0:
				meilleur = [PackedVector2Array([c0, c1, c2, c3]), a1 - a0, t1 - t0]
			else:
				meilleur = [PackedVector2Array([c1, c2, c3, c0]), t1 - t0, a1 - a0]
	return meilleur


# Toit en pente sur un rectangle (long côté entre les coins 0 et 1), un peu plus grand que les murs.
# Deux pentes : pignons triangulaires sur les petits côtés. En croupe : quatre pentes, faîtage raccourci.
# cheminee : position de la cheminée le long du faîtage (0 à 1), ou -1 sans cheminée.
func _toit_en_pente(r: PackedVector2Array, corniche: float, faitage: float, toit: Color, mur: Color, croupe: bool, cheminee: float) -> void:
	var centre := (r[0] + r[2]) * 0.5
	var le_long_toit := (r[1] - r[0]).normalized()         # direction du faîtage
	var en_travers := (r[3] - r[0]).normalized()           # direction de la pente
	var p := PackedVector2Array([                          # débord du toit : 50 cm de chaque côté
		r[0] - le_long_toit * DEBORD - en_travers * DEBORD,
		r[1] + le_long_toit * DEBORD - en_travers * DEBORD,
		r[2] + le_long_toit * DEBORD + en_travers * DEBORD,
		r[3] - le_long_toit * DEBORD + en_travers * DEBORD])
	var y := corniche - 0.15                               # le toit s'appuie juste sous le haut des murs
	var c := []
	for v in p:
		c.append(Vector3(v.x, y, v.y))
	var m1 := (p[1] + p[2]) * 0.5                          # milieux des petits côtés
	var m0 := (p[3] + p[0]) * 0.5
	if croupe:                                             # faîtage raccourci d'une demi-largeur à chaque bout
		var demi := (p[2] - p[1]).length() * 0.5
		if (m1 - m0).length() > 2.0 * demi:
			m1 -= le_long_toit * demi
			m0 += le_long_toit * demi
		else:
			m1 = (m0 + m1) * 0.5                           # presque carré : toit en pyramide
			m0 = m1
	var r1 := Vector3(m1.x, y + faitage, m1.y)             # bouts du faîtage
	var r0 := Vector3(m0.x, y + faitage, m0.y)
	var clair := toit * 1.08                               # un pan un peu plus clair que l'autre
	clair.a = 1.0
	var o := SANS_FENETRE
	_triangle(c[0], c[1], r1, Vector3.UP, toit, toit, toit, o, o, o, Vector2.ZERO)
	_triangle(c[0], r1, r0, Vector3.UP, toit, toit, toit, o, o, o, Vector2.ZERO)
	_triangle(c[2], c[3], r0, Vector3.UP, clair, clair, clair, o, o, o, Vector2.ZERO)
	_triangle(c[2], r0, r1, Vector3.UP, clair, clair, clair, o, o, o, Vector2.ZERO)
	# Sous-face du débord (« caisson ») : lames claires à l'horizontale, du bord du toit jusqu'au mur.
	var bandeau := Color(0.88, 0.87, 0.84) if _region != 0 else Color(0.80, 0.80, 0.78)
	var lames := bandeau if mur.a > 0.3 else Color(0.46, 0.33, 0.22)   # 3 maisons sur 10 : lambris en bois
	lames.a = 1.0
	if _region == 2 and fmod(mur.a * 7.0, 1.0) < 0.5:
		bandeau = Color(0.36, 0.22, 0.15)                  # Sud-Ouest, Pays basque : rives en bois lasuré brun-rouge
		lames = bandeau
	var bas := y - 0.18                                    # dessous des planches de rive
	# Plafond sous tout le toit, d'un bord à l'autre : le caisson des débords, et rien d'ouvert
	# au-dessus des murs, même quand la maison n'est pas un vrai rectangle (L, décrochés).
	var sens := le_long_toit                               # lames dans le sens de la gouttière
	var e := []
	for v in p:
		e.append(Vector3(v.x, bas, v.y))
	_triangle(e[0], e[1], e[2], Vector3.DOWN, lames, lames, lames, o, o, o, sens)
	_triangle(e[0], e[2], e[3], Vector3.DOWN, lames, lames, lames, o, o, o, sens)
	# Planches de rive le long des gouttières (bandeau de 18 cm sous le bord du toit).
	var cotes := [[0, 1], [1, 2], [2, 3], [3, 0]] if croupe else [[0, 1], [2, 3]]
	for paire in cotes:
		var i: int = paire[0]
		var j: int = paire[1]
		var dehors := Vector3((p[i] + p[j]).x * 0.5 - centre.x, 0.0, (p[i] + p[j]).y * 0.5 - centre.y)
		_quad(c[i], c[j], c[j] + Vector3(0.0, -0.18, 0.0), c[i] + Vector3(0.0, -0.18, 0.0), dehors.normalized(), bandeau)
	# Cheminée sur le faîtage, en briques ou enduite comme les murs.
	if cheminee >= 0.0:
		var pied := r0.lerp(r1, cheminee)
		var le_long := Vector2(r1.x - r0.x, r1.z - r0.z).normalized()
		if le_long == Vector2.ZERO:
			le_long = Vector2(1.0, 0.0)                      # toit en pyramide : faîtage réduit à un point
		var p2 := Vector2(pied.x, pied.z)
		var brique := Color(0.52, 0.30, 0.22) if int(cheminee * 100.0) % 2 == 0 else mur
		_pave(p2 - le_long * 0.3, p2 + le_long * 0.3, pied.y - 1.2, pied.y - 1.2, 2.1, 0.55, brique, true)
	var vers1 := Vector3(le_long_toit.x, 0.0, le_long_toit.y)   # vers l'extérieur du petit côté 1-2
	var vers0 := -vers1                                         # vers l'extérieur du petit côté 3-0
	if croupe:                                             # croupes : petites pentes de toit aux bouts
		_triangle(c[1], c[2], r1, Vector3.UP + vers1, toit, toit, toit, o, o, o, Vector2.ZERO)
		_triangle(c[3], c[0], r0, Vector3.UP + vers0, toit, toit, toit, o, o, o, Vector2.ZERO)
		return
	# Pignons : le mur monte jusque sous le toit, à l'aplomb du mur (le toit dépasse de 50 cm).
	var demi_largeur := (p[2] - p[1]).length() * 0.5
	var pente := faitage / maxf(demi_largeur, 0.1)         # pente réelle du toit (le faîtage peut être plafonné)
	var y_mur := y + DEBORD * pente                        # hauteur du toit à l'aplomb des murs longs
	_pignon(r[1], r[2], m1 - le_long_toit * DEBORD, corniche, y_mur, y + faitage, vers1, mur)
	_pignon(r[3], r[0], m0 + le_long_toit * DEBORD, corniche, y_mur, y + faitage, vers0, mur)
	# Dessous du débord des pignons : bande inclinée sous le toit, du bord jusqu'au mur.
	var m1_bord := Vector3(m1.x, y + faitage - 0.12, m1.y)
	var m0_bord := Vector3(m0.x, y + faitage - 0.12, m0.y)
	_sous_rive(c[1], m1_bord, -le_long_toit, lames, bandeau)
	_sous_rive(c[2], m1_bord, -le_long_toit, lames, bandeau)
	_sous_rive(c[0], m0_bord, le_long_toit, lames, bandeau)
	_sous_rive(c[3], m0_bord, le_long_toit, lames, bandeau)


# Mur de pignon à l'aplomb des murs : pentagone de a à b (au sol, en x, z), du haut des murs (corniche)
# jusqu'au toit (y_mur aux coins, y_faite au milieu, en « sommet »), face vers « vers ».
func _pignon(a: Vector2, b: Vector2, sommet: Vector2, corniche: float, y_mur: float, y_faite: float, vers: Vector3, mur: Color) -> void:
	var o := SANS_FENETRE
	var a0 := Vector3(a.x, corniche, a.y)                  # posé sur le haut des murs
	var b0 := Vector3(b.x, corniche, b.y)
	var a1 := Vector3(a.x, y_mur, a.y)
	var b1 := Vector3(b.x, y_mur, b.y)
	var s := Vector3(sommet.x, y_faite, sommet.y)
	_triangle(a0, b0, b1, vers, mur, mur, mur, o, o, o, Vector2.ZERO)
	_triangle(a0, b1, a1, vers, mur, mur, mur, o, o, o, Vector2.ZERO)
	_triangle(a1, b1, s, vers, mur, mur, mur, o, o, o, Vector2.ZERO)


# Rive d'un pignon, du coin bas du toit « bas » au bout du faîtage « haut » (déjà 12 cm sous le toit) :
# planche de rive verticale au bord, et sous-face inclinée de 50 cm vers le mur (« vers_mur »).
func _sous_rive(bas: Vector3, haut: Vector3, vers_mur: Vector2, lames: Color, bandeau: Color) -> void:
	var o := SANS_FENETRE
	var b := bas + Vector3(0.0, -0.12, 0.0)                # dessous du toit au coin
	var dedans := Vector3(vers_mur.x, 0.0, vers_mur.y) * DEBORD
	var sens := Vector2(haut.x - b.x, haut.z - b.z).normalized()   # direction des lames (le long de la rive)
	_triangle(b, haut, haut + dedans, Vector3.DOWN, lames, lames, lames, o, o, o, sens)
	_triangle(b, haut + dedans, b + dedans, Vector3.DOWN, lames, lames, lames, o, o, o, sens)
	var bas_haut := haut + Vector3(0.0, 0.12, 0.0)         # haut de la planche (au ras des tuiles)
	_quad(bas, bas_haut, bas_haut + Vector3(0.0, -0.3, 0.0), bas + Vector3(0.0, -0.18, 0.0), -Vector3(vers_mur.x, 0.0, vers_mur.y), bandeau)


# Toit plat (immeubles, hangars, formes compliquées) : le contour découpé en triangles.
func _toit_plat(pts: PackedVector2Array, corniche: float) -> void:
	var indices := Geometry2D.triangulate_polygon(pts)
	for i in range(0, indices.size(), 3):
		var a := pts[indices[i]]
		var b := pts[indices[i + 1]]
		var c := pts[indices[i + 2]]
		_triangle(Vector3(a.x, corniche, a.y), Vector3(b.x, corniche, b.y), Vector3(c.x, corniche, c.y),
			Vector3.UP, TOIT_PLAT, TOIT_PLAT, TOIT_PLAT, SANS_FENETRE, SANS_FENETRE, SANS_FENETRE, Vector2.ZERO)


# Ajoute un triangle tourné pour que sa face visible regarde vers « vers » (Godot dessine la face
# dont les sommets tournent dans le sens des aiguilles d'une montre vus de devant).
# ua, ub, uc : coordonnées de mur des sommets (fenêtres) ; dims : hauteur et longueur du mur.
func _triangle(a: Vector3, b: Vector3, c: Vector3, vers: Vector3, ca: Color, cb: Color, cc: Color,
		ua: Vector2, ub: Vector2, uc: Vector2, dims: Vector2) -> void:
	var normale := -(b - a).cross(c - a)                   # normale de la face visible
	if normale.dot(vers) < 0.0:                            # à l'envers : on échange deux sommets
		var t := b
		b = c
		c = t
		var tc := cb
		cb = cc
		cc = tc
		var tu := ub
		ub = uc
		uc = tu
		normale = -normale
	normale = normale.normalized()
	_sommets.append_array(PackedVector3Array([a, b, c]))
	_normales.append_array(PackedVector3Array([normale, normale, normale]))
	_couleurs.append_array(PackedColorArray([ca, cb, cc]))
	_uv.append_array(PackedVector2Array([ua, ub, uc]))
	_uv2.append_array(PackedVector2Array([dims, dims, dims]))
	for i in 3:
		_age.append_array(_vieux)                          # même vieillissement pour tout le bâtiment


# ---------- Murets et clôtures (OpenStreetMap barrier=wall, retaining_wall, fence) ----------

# Quadrilatère a-b-c-d (dans l'ordre du tour), face visible vers « vers », couleur unie, sans fenêtres.
func _quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, vers: Vector3, couleur: Color) -> void:
	_triangle(a, b, c, vers, couleur, couleur, couleur, SANS_FENETRE, SANS_FENETRE, SANS_FENETRE, Vector2.ZERO)
	_triangle(a, c, d, vers, couleur, couleur, couleur, SANS_FENETRE, SANS_FENETRE, SANS_FENETRE, Vector2.ZERO)


# Pavé allongé de « a » à « b » (au sol, en x, z), de bas en haut, d'épaisseur e. Sans dessous.
# bas_a, bas_b : altitude du bas à chaque bout ; h : hauteur au-dessus du bas.
func _pave(a: Vector2, b: Vector2, bas_a: float, bas_b: float, h: float, e: float, couleur: Color, bouts: bool) -> void:
	var dir := (b - a).normalized()
	var cote := Vector2(-dir.y, dir.x) * e * 0.5             # demi-épaisseur, à gauche de la ligne
	var gauche := Vector3(cote.x, 0.0, cote.y).normalized()
	var a1 := Vector3(a.x + cote.x, bas_a, a.y + cote.y)       # coins du bas, côté gauche puis droit
	var b1 := Vector3(b.x + cote.x, bas_b, b.y + cote.y)
	var a2 := Vector3(a.x - cote.x, bas_a, a.y - cote.y)
	var b2 := Vector3(b.x - cote.x, bas_b, b.y - cote.y)
	var haut := Vector3(0.0, h, 0.0)
	_quad(a1, b1, b1 + haut, a1 + haut, gauche, couleur)       # face gauche
	_quad(a2, b2, b2 + haut, a2 + haut, -gauche, couleur)      # face droite
	_quad(a1 + haut, b1 + haut, b2 + haut, a2 + haut, Vector3.UP, couleur.lightened(0.08))   # dessus, un peu plus clair
	if bouts:                                                  # extrémités (poteaux, fin de mur)
		var avant := Vector3(dir.x, 0.0, dir.y)
		_quad(b1, b2, b2 + haut, b1 + haut, avant, couleur)
		_quad(a1, a2, a2 + haut, a1 + haut, -avant, couleur)


# Muret : pierre ou crépi selon la région, posé sur le sol (enterré de 30 cm pour suivre les pentes).
func _muret(ligne: PackedVector2Array, hauteur: float, numero: int, hauteur_sol: Callable) -> void:
	var teintes := [Color(0.55, 0.53, 0.50), Color(0.62, 0.58, 0.52)] if _region == 0 else [Color(0.78, 0.74, 0.66), Color(0.70, 0.66, 0.60), Color(0.82, 0.80, 0.76)]
	var couleur: Color = teintes[absi(numero) % teintes.size()]
	for i in range(1, ligne.size()):
		var a := ligne[i - 1]
		var b := ligne[i]
		if a.distance_to(b) < 0.05:
			continue
		var sa: float = hauteur_sol.call(a.x, a.y)
		var sb: float = hauteur_sol.call(b.x, b.y)
		_pave(a, b, sa - 0.3, sb - 0.3, hauteur + 0.3, 0.22, couleur, i == 1 or i == ligne.size() - 1)


# Clôture : poteaux tous les 2,5 m et deux lisses horizontales (bois gris ou grillage vert).
func _cloture(ligne: PackedVector2Array, hauteur: float, numero: int, hauteur_sol: Callable) -> void:
	var couleur := Color(0.42, 0.37, 0.31) if absi(numero) % 2 == 0 else Color(0.22, 0.30, 0.22)
	var reste := 0.0                                           # distance jusqu'au prochain poteau
	for i in range(1, ligne.size()):
		var a := ligne[i - 1]
		var b := ligne[i]
		var longueur := a.distance_to(b)
		if longueur < 0.05:
			continue
		var dir := (b - a) / longueur
		var sa: float = hauteur_sol.call(a.x, a.y)
		var sb: float = hauteur_sol.call(b.x, b.y)
		for lisse in [0.35, hauteur - 0.12]:                  # lisse du bas et lisse du haut
			_pave(a, b, sa + lisse, sb + lisse, 0.08, 0.04, couleur, false)
		var d := reste
		while d < longueur:                                    # poteaux le long du segment
			var p := a + dir * d
			var sol: float = hauteur_sol.call(p.x, p.y)
			_pave(p - dir * 0.045, p + dir * 0.045, sol - 0.2, sol - 0.2, hauteur + 0.25, 0.09, couleur.darkened(0.15), true)
			d += 2.5
		reste = d - longueur
