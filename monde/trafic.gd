# Trafic aérien et maritime du monde (1.95.0, demande de Thierry : voir des avions dans le ciel, croiser des bateaux sur l'eau).
# Les routes habituelles (donnees/trafic_*.txt, noyau/trafic.gd) fixent qui est où à chaque instant : rien n'est téléchargé.
# - Avions : un fil cherche toutes les 30 s les vols des routes qui passent près du joueur (la distance de vue + 20 km) et ne garde que
#   ceux qui s'en approchent ; image par image, on place les 48 les plus proches dans un MultiMesh (un seul appel de dessin),
#   grossis au loin pour rester visibles (au moins ≈ 4 mrad). La nuit, feux à éclats (deuxième MultiMesh). Un ciel couvert cache les
#   avions de haute altitude.
# - Bateaux : tous les 0,5 s, ceux des routes maritimes à moins de 25 km (au plus 40) ; posés sur la surface de la mer (marée, vagues),
#   cachés si le trait de côte dit « terre » (les routes de la CIA frôlent parfois les côtes).
# Pas de son, pas de traînées pour l'instant (voir README « Plus tard »). Commande `trafic`.
extends Node3D

const TRAFIC := preload("res://noyau/trafic.gd")            # données et déplacements (logique pure)
const GEO := preload("res://noyau/geo.gd")                  # mètres ↔ latitude / longitude
const SOLEIL := preload("res://noyau/soleil.gd")            # hauteur du soleil (feux de nuit)
const CHARTE := preload("res://interface/charte.gd")        # couleurs
const FORMES := preload("res://monde/formes_bateaux.gd")    # cargo, pétrolier, ferry, voilier, chalutier
const CHRONO := preload("res://monde/chrono.gd")            # mesure des étapes lentes (commande `saccades`)

const MAX_AVIONS := 48                                      # avions dessinés au plus
const MAX_BATEAUX := 40                                     # bateaux dessinés au plus
const PORTEE_BATEAUX := 25000.0                             # distance (m) jusqu'où l'on cherche des bateaux
const PERIODE_BATEAUX := 0.5                                # secondes entre deux recherches de bateaux
const PERIODE_AVIONS := 30.0                                # secondes entre deux recherches de vols par le fil
const FENETRE_AVIONS := 60.0                                # secondes d'avance prises à chaque recherche de vols
const MARGE_AVIONS := 20000.0                               # m ajoutés à la distance de vue pour garder un vol
const LOT_AVIONS := 40                                      # vols mesurés par image dans la sélection des plus proches

## Faux : le trafic est caché (commande `trafic non`).
var actif := true
## Compte rendu pour la commande `trafic` : avions et bateaux dessinés.
var avions_vus := 0
var bateaux_vus := 0
## Vols gardés par la dernière recherche et plus proche avion (m).
var vols_gardes := 0
var plus_proche := INF

var _monde: Node
var _joueur: CharacterBody3D
var _donnees := TRAFIC.new()
var _fil_lecture: Thread                                    # lecture des fichiers (une fois)
var _fil_vols: Thread                                       # recherche des vols
var _attente_vols := 0.0                                    # secondes avant la prochaine recherche
var _lieu_vols := Vector2(1000.0, 1000.0)                   # (lat, lon) de la dernière recherche
var _vols: Array[Dictionary] = []                           # vols gardés
var _choix: Array[Dictionary] = []                          # les plus proches, dessinés
var _mesure: Array[Dictionary] = []                         # sélection en cours (par lots)
var _mesure_i := 0                                          # prochain vol à mesurer
var _bateaux: Array[Vector2i] = []                          # (tronçon, numéro) à moins de PORTEE_BATEAUX
var _attente_bateaux := 0.0
var _mm_avions: MultiMesh
var _mm_bateaux: Array[MultiMesh] = []                      # un MultiMesh par type de bateau (FORMES.NOMS)
var _mm_feux: MultiMesh                                     # feux des avions et des bateaux
var _noeud_feux: MultiMeshInstance3D
var _matiere_feux: StandardMaterial3D
var _temps: Node
var _mer: Node
var _cotes: Node
var _sol: Node
var _meteo: Node


func _ready() -> void:
	_monde = get_parent()
	_joueur = _monde.get_node("Joueur")
	_temps = _monde.get_node("Temps")
	_mer = _monde.get_node("Mer")
	_cotes = _monde.get_node("Cotes")
	_sol = _monde.get_node("Sol")
	_meteo = _monde.get_node("Meteo")
	_mm_avions = _fabriquer(_maillage_avion(), true, "Avions", false)
	var matiere_bateau := ShaderMaterial.new()                # une seule matière pour tous les bateaux (teinte par instance)
	matiere_bateau.shader = load("res://monde/bateau.gdshader")
	for type in FORMES.NOMS.size():
		_mm_bateaux.append(_fabriquer_bateaux(type, matiere_bateau))
	_mm_feux = _fabriquer(_maillage_feu(), true, "Feux", true)
	_fil_lecture = Thread.new()
	_fil_lecture.start(_donnees.charger)                    # lecture des fichiers hors du fil principal
	_monde.get_node("Interface/Console").ajouter("trafic",
		"trafic : avions et bateaux autour de toi ; trafic non / oui : le cacher ou le montrer", _cmd)


func _exit_tree() -> void:
	if _fil_lecture != null and _fil_lecture.is_started():
		_fil_lecture.wait_to_finish()
	if _fil_vols != null and _fil_vols.is_started():
		_fil_vols.wait_to_finish()


func _process(delta: float) -> void:
	if _fil_lecture != null:
		if _fil_lecture.is_alive():
			return
		_fil_lecture.wait_to_finish()
		_fil_lecture = null
	if not _donnees.pret:
		return
	var vide := not actif
	_noeud_feux.visible = actif
	for mm: MultiMesh in [_mm_avions, _mm_feux] + _mm_bateaux:
		mm.visible_instance_count = 0 if vide else mm.visible_instance_count
	if vide:
		avions_vus = 0
		bateaux_vus = 0
		return
	var t: float = _temps.maintenant()
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var centre := cam.global_position
	var ll := GEO.lat_lon(centre.x, centre.z)
	_chercher_vols(delta, ll, cam.far)
	_choisir_avions(centre, t, cam.far)
	_chercher_bateaux(delta, ll, t)
	var nuit := _nuit(ll, t)
	var feux := 0
	feux = _dessiner_avions(centre, t, nuit, feux)
	feux = _dessiner_bateaux(centre, t, nuit, feux)
	_mm_feux.visible_instance_count = feux if nuit > 0.02 else 0
	_matiere_feux.albedo_color.a = nuit


# ─── Avions ───────────────────────────────────────────────────────────────────────────

## Lance (ou relève) la recherche des vols : au plus toutes les 30 s, ou dès qu'on s'est éloigné de 15 km.
func _chercher_vols(delta: float, ll: Vector2, far: float) -> void:
	if _fil_vols != null:
		if _fil_vols.is_alive():
			return
		var res: Array = _fil_vols.wait_to_finish()
		_fil_vols = null
		_vols.clear()
		for v in res:
			_vols.append(v)
		vols_gardes = _vols.size()
		_mesure.clear()
		_mesure_i = 0
	_attente_vols -= delta
	var loin := TRAFIC.distance_ll(_lieu_vols, ll) > 15000.0
	if _attente_vols > 0.0 and not loin:
		return
	_attente_vols = PERIODE_AVIONS
	_lieu_vols = ll
	_fil_vols = Thread.new()
	_fil_vols.start(_vols_proches.bind(ll, far + MARGE_AVIONS, float(_temps.maintenant())))


## Dans le fil : vols des routes proches, gardés s'ils passent à moins de `rayon` du lieu pendant la fenêtre.
func _vols_proches(ll: Vector2, rayon: float, t0: float) -> Array[Dictionary]:
	var debut := Time.get_ticks_usec()
	var gardes: Array[Dictionary] = []
	var p := TRAFIC.vecteur(ll.x, ll.y)
	for v in _donnees.vols_autour(ll.x, ll.y, rayon, t0, t0 + FENETRE_AVIONS):
		for k in 3:                                         # début, milieu et fin de la fenêtre
			var e := TRAFIC.etat_vol(v, t0 + FENETRE_AVIONS * 0.5 * k)
			if e.is_empty():
				continue
			if TRAFIC.angle(p, TRAFIC.vecteur(e["lat"], e["lon"])) * TRAFIC.R_TERRE < rayon:
				gardes.append(v)
				break
	call_deferred("_noter_temps", debut)
	return gardes


func _noter_temps(debut: int) -> void:
	CHRONO.etape("Trafic vols", debut)


## Mesure les vols gardés par lots, puis garde les MAX_AVIONS plus proches de la caméra (distance à l'instant de la mesure).
func _choisir_avions(centre: Vector3, t: float, far: float) -> void:
	for _i in LOT_AVIONS:
		if _mesure_i >= _vols.size():
			break
		var v := _vols[_mesure_i]
		_mesure_i += 1
		var e := TRAFIC.etat_vol(v, t)
		if e.is_empty():
			continue
		var p := _position(e)
		var d := p.distance_to(centre)
		if d < far:
			_mesure.append({"v": v, "d": d})
	if _mesure_i >= _vols.size() and not _vols.is_empty():
		_mesure.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a["d"]) < float(b["d"]))
		_choix.clear()
		for m in _mesure:
			if _choix.size() >= MAX_AVIONS:
				break
			_choix.append(m["v"])
		_mesure.clear()
		_mesure_i = 0


## Position du monde d'un état de vol ; le relief compte à basse altitude (décollage, atterrissage).
func _position(e: Dictionary) -> Vector3:
	var xz := GEO.xz(e["lat"], e["lon"])
	var h: float = e["h"]
	if h < 1500.0:
		var sol := float(_sol.altitude.hauteur(xz.x, xz.y))
		h += maxf(0.0, sol) * (1.0 - h / 1500.0)
	return Vector3(xz.x, h, xz.y)


func _dessiner_avions(centre: Vector3, t: float, nuit: float, feux: int) -> int:
	var couvert := float(_meteo.nuages)
	var passe := clampf((0.95 - couvert) / 0.5, 0.0, 1.0)  # part des avions de haute altitude vus sous les nuages
	var n := 0
	plus_proche = INF
	for v in _choix:
		var e := TRAFIC.etat_vol(v, t)
		if e.is_empty():
			continue
		if float(e["h"]) > 3000.0 and TRAFIC.alea(int(float(v["dep"])), 7, 7) >= passe:
			continue                                        # caché par les nuages
		var p := _position(e)
		var d := p.distance_to(centre)
		plus_proche = minf(plus_proche, d)
		var echelle := maxf(1.0, d / 10000.0)
		var base := Basis(Vector3.UP, -float(e["cap"])).scaled(Vector3.ONE * echelle)
		_mm_avions.set_instance_transform(n, Transform3D(base, p))
		if nuit > 0.02 and feux < _mm_feux.instance_count:
			var eclat := fposmod(t * 0.9 + TRAFIC.alea(int(float(v["dep"])), 1, 1) * 3.0, 1.2) < 0.12     # éclat bref toutes les 1,2 s
			var couleur := CHARTE.AVION_FEU_BLANC if eclat else CHARTE.AVION_FEU_ROUGE
			_mm_feux.set_instance_transform(feux, Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * maxf(1.0, d * 0.0015)), p + Vector3(0, 2.0 * echelle, 0)))
			_mm_feux.set_instance_color(feux, couleur if eclat or fposmod(t, 1.2) < 0.6 else couleur * 0.35)
			feux += 1
		n += 1
	avions_vus = n
	_mm_avions.visible_instance_count = n
	return feux


# ─── Bateaux ──────────────────────────────────────────────────────────────────────────

func _chercher_bateaux(delta: float, ll: Vector2, t: float) -> void:
	_attente_bateaux -= delta
	if _attente_bateaux > 0.0:
		return
	_attente_bateaux = PERIODE_BATEAUX
	var debut := Time.get_ticks_usec()
	_bateaux = _donnees.bateaux_autour(ll.x, ll.y, PORTEE_BATEAUX, t)
	_noter_temps_bateaux(debut)


func _noter_temps_bateaux(debut: int) -> void:
	CHRONO.etape("Trafic bateaux", debut)


func _dessiner_bateaux(centre: Vector3, t: float, nuit: float, feux: int) -> int:
	var n := 0
	var par_type := PackedInt32Array()                      # bateaux déjà placés dans chaque MultiMesh
	par_type.resize(_mm_bateaux.size())
	var vus: Array[Dictionary] = []
	for b in _bateaux:                                      # position de chaque candidat, les plus proches d'abord
		var e := _donnees.etat_bateau(b.x, b.y, t)
		if int(_cotes.est_mer(e["lat"], e["lon"])) != 1:
			continue                                        # terre, ou carte pas encore là : on ne pose pas de bateau
		var xz := GEO.xz(e["lat"], e["lon"])
		e["x"] = xz.x
		e["z"] = xz.y
		e["d"] = Vector2(xz.x - centre.x, xz.y - centre.z).length()
		vus.append(e)
	vus.sort_custom(func(a: Dictionary, c: Dictionary) -> bool: return float(a["d"]) < float(c["d"]))
	for e in vus:
		if n >= MAX_BATEAUX:
			break
		var x: float = e["x"]
		var z: float = e["z"]
		var y := float(_mer.surface_libre(x, z))
		if is_inf(y):
			continue
		var type: int = e["type"]
		var d := Vector3(x, y, z).distance_to(centre)
		var echelle := float(e["taille"]) * maxf(1.0, d / (float(FORMES.LONGUEUR[type]) * 250.0))   # les petits bateaux grossissent un peu au loin
		var p := Vector3(x, y + 0.3 * sin(t * 0.5 + x * 0.01), z)
		var mm := _mm_bateaux[type]
		var k := par_type[type]
		par_type[type] = k + 1
		mm.set_instance_transform(k, Transform3D(Basis(Vector3.UP, -float(e["cap"])).scaled(Vector3.ONE * echelle), p))
		var teinte: Color = CHARTE.BATEAU_TEINTES[int(e["teinte"])]
		mm.set_instance_custom_data(k, teinte)              # teinte fixée par le bateau (jamais par sa position)
		if nuit > 0.02 and feux < _mm_feux.instance_count:
			_mm_feux.set_instance_transform(feux, Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * maxf(1.0, d * 0.0012)), p + Vector3(0, float(FORMES.HAUTEUR_FEU[type]) * echelle, 0)))
			_mm_feux.set_instance_color(feux, CHARTE.BATEAU_FEU)
			feux += 1
		n += 1
	for type in _mm_bateaux.size():
		_mm_bateaux[type].visible_instance_count = par_type[type]
	bateaux_vus = n
	return feux


# ─── Aspect ───────────────────────────────────────────────────────────────────────────

## Fabrique un MultiMesh (et son nœud) pour un maillage ; `feux` : matière sans éclairage, à transparence réglable.
func _fabriquer(maillage: Mesh, couleurs: bool, nom: String, feux: bool) -> MultiMesh:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = couleurs
	mm.mesh = maillage
	mm.instance_count = MAX_AVIONS + MAX_BATEAUX
	mm.visible_instance_count = 0
	mm.custom_aabb = AABB(Vector3(-300000, -30000, -300000), Vector3(600000, 60000, 600000))   # jamais écarté à tort
	var noeud := MultiMeshInstance3D.new()
	noeud.name = nom
	noeud.multimesh = mm
	noeud.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	if feux:
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.albedo_color = Color(1, 1, 1, 0)
		_matiere_feux = mat
		_noeud_feux = noeud
	else:
		mat.roughness = 0.8
	noeud.material_override = mat
	add_child(noeud)
	return mm


## MultiMesh d'un type de bateau (formes : monde/formes_bateaux.gd), teinte par instance dans les données personnalisées.
func _fabriquer_bateaux(type: int, matiere: ShaderMaterial) -> MultiMesh:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = FORMES.maillage(type)
	mm.instance_count = MAX_BATEAUX
	mm.visible_instance_count = 0
	mm.custom_aabb = AABB(Vector3(-300000, -30000, -300000), Vector3(600000, 60000, 600000))
	var noeud := MultiMeshInstance3D.new()
	noeud.name = "Bateaux_" + str(FORMES.NOMS[type])
	noeud.multimesh = mm
	noeud.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	noeud.material_override = matiere
	add_child(noeud)
	return mm


## Avion : fuselage (blanc), ailes et dérive (gris), nez vers -Z, 40 m de long.
func _maillage_avion() -> Mesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_boite(st, Vector3(0, 0, 0), Vector3(3.8, 3.8, 40.0), CHARTE.AVION_CORPS)
	_boite(st, Vector3(0, -0.6, 2.0), Vector3(36.0, 0.5, 6.0), CHARTE.AVION_AILES)
	_boite(st, Vector3(0, 0.0, 17.0), Vector3(12.0, 0.4, 3.5), CHARTE.AVION_AILES)
	_boite(st, Vector3(0, 3.5, 17.0), Vector3(0.4, 6.0, 5.0), CHARTE.AVION_AILES)
	st.generate_normals()
	return st.commit()


func _maillage_feu() -> Mesh:
	var m := BoxMesh.new()
	m.size = Vector3(1.0, 1.0, 1.0)
	return m


## Ajoute une boîte (centre, dimensions, couleur) au maillage en construction.
static func _boite(st: SurfaceTool, centre: Vector3, taille: Vector3, couleur: Color) -> void:
	var b := BoxMesh.new()
	b.size = taille
	var tab := b.get_mesh_arrays()
	var sommets: PackedVector3Array = tab[Mesh.ARRAY_VERTEX]
	var indices: PackedInt32Array = tab[Mesh.ARRAY_INDEX]
	st.set_color(couleur)
	for i in indices:
		st.add_vertex(sommets[i] + centre)


## 0 le jour, 1 la nuit (le soleil à plus de 8° sous l'horizon).
func _nuit(ll: Vector2, t: float) -> float:
	var h := SOLEIL.hauteur(SOLEIL.direction(t, ll.x, ll.y))
	return clampf(-h / 8.0, 0.0, 1.0)


func _cmd(m: PackedStringArray) -> String:
	if m.size() > 1 and m[1] == "non":
		actif = false
		return "Trafic caché."
	if m.size() > 1 and m[1] == "oui":
		actif = true
		return "Trafic montré."
	if not _donnees.pret:
		return "Les routes se chargent… (donnees/trafic_*.txt)"
	var p := "inconnu" if is_inf(plus_proche) else "%.1f km" % (plus_proche / 1000.0)
	return "Trafic %s : %d aéroports, %d routes, %d tronçons maritimes. Vols suivis ici : %d ; avions dessinés : %d (le plus proche à %s) ; bateaux autour : %d, dessinés : %d (cargos %d, pétroliers %d, ferries %d, voiliers %d, chalutiers %d)." % [
		"actif" if actif else "caché", _donnees.aeroports_v.size(), _donnees.routes_a.size(), _donnees.mer.size(), vols_gardes, avions_vus, p, _bateaux.size(), bateaux_vus,
		_mm_bateaux[0].visible_instance_count, _mm_bateaux[1].visible_instance_count, _mm_bateaux[2].visible_instance_count, _mm_bateaux[3].visible_instance_count, _mm_bateaux[4].visible_instance_count]
