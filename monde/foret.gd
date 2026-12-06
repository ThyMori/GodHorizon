# Forêt en formes simples (1.22.0, greybox) : des arbres là où la carte du sol réel (OpenStreetMap) dit
# « forêt ». Choix de Thierry : cônes (conifères), boules (feuillus) et troncs morts, à remplacer plus
# tard ; une classe du sol à la fois (la forêt d'abord ; champs et prairies viendront ensuite).
# - Toujours le même arbre au même endroit : les arbres sont tirés sur une grille fixe en latitude /
#   longitude (un point tous les PAS mètres, décalé au hasard), le hasard ne dépend que du numéro du
#   point. Ni la téléportation ni l'ordre de construction ne changent la forêt.
# - Forêt laissée à elle-même : clairières (bruit lent), bosquets de conifères ou de feuillus, jeunes
#   pousses et arbres morts mêlés, aucun alignement.
# - Léger : par bloc de 128 m, un MultiMesh par forme (la carte graphique dessine tous les arbres d'une
#   forme en un seul appel). Près (PROFIL « arbres_detail ») : formes à 8 côtés avec ombres ; plus loin :
#   formes à 3-4 côtés sans ombre ; rien au-delà de PROFIL « arbres ». Construction étalée sur les images
#   (BUDGET_MS par image), comme le relief.
# - Pas encore de collision : on traverse les arbres.
extends Node3D

const GEO := preload("res://noyau/geo.gd")                # mètres ↔ latitude / longitude
const PROFIL := preload("res://noyau/profil.gd")          # distances des arbres (selon le déplacement)
const SOL_REEL := preload("res://noyau/sol_reel.gd")      # numéros des classes du sol (FORET…)
const CHARTE := preload("res://interface/charte.gd")      # couleurs des arbres
const SHADER := preload("res://monde/arbre.gdshader")     # couleur des sommets × nuance de l'arbre

const BLOC := 128.0                                       # côté d'un bloc d'arbres (m)
const PAS := 6.0                                          # écart moyen entre deux places possibles (m)
const DENSITE := 0.6                                      # part des places occupées dans une forêt dense
const BUDGET_MS := 2                                      # temps de plantation par image (ms)
const BUDGET_CHARGEMENT_MS := 20                          # pendant l'écran d'attente (joueur gelé)
const ATTENTE_MAX := 15.0                                 # secondes d'attente du relief réel avant de planter quand même
enum { CONIFERE, FEUILLU, MORT }                          # les trois formes
const NOMS_FORMES := ["conifères", "feuillus", "arbres morts"]

## Le nœud du relief (sol.gd) : altitude des pieds des arbres.
var sol: Node3D
## Le sol réel (sol_reel.gd) : où est la forêt.
var sol_reel: Node
## Le joueur (on plante autour de lui).
var cible: Node3D
## Faux : forêt cachée (commande « foret non »).
var active := true
## Distance voulue par la commande « foret distance » (m) ; -1 = celle du profil.
var distance_voulue := -1.0

var _blocs := {}                                          # Vector2i → {noeud, arbres, complet}
var _chantier := {}                                       # bloc en cours de plantation ; vide = aucun
var _attente := {}                                        # Vector2i → instant (s) où le bloc a été voulu pour la 1re fois
var _maillages: Array = []                                # [forme][0 près, 1 loin] → ArrayMesh
var _materiau: ShaderMaterial                             # matière commune
var _a_refaire := false                                   # vrai : tous les blocs sont replantés (relief changé)
var duree_bloc := 0.0                                     # temps de plantation du dernier bloc (ms, commande foret)


func _ready() -> void:
	_materiau = ShaderMaterial.new()
	_materiau.shader = SHADER
	_maillages = [
		[_conifere(8), _conifere(4)],
		[_feuillu(8), _feuillu(4)],
		[_mort(5, true), _mort(3, false)],
	]


## Distance (m) jusqu'où l'on plante.
func distance() -> float:
	return distance_voulue if distance_voulue >= 0.0 else PROFIL.valeur("arbres")


## Efface tout (téléportation : l'origine change).
func vider() -> void:
	_chantier = {}
	for cle: Vector2i in _blocs:
		(_blocs[cle]["noeud"] as Node).queue_free()
	_blocs.clear()
	_attente.clear()


## Replante peu à peu tous les blocs (côtes, lacs ou rivières arrivés : le relief a changé).
func refaire_tout() -> void:
	_a_refaire = true


func _process(_delta: float) -> void:
	if cible == null or sol == null or sol_reel == null:
		return
	visible = active
	var d := distance()
	var p := Vector2(cible.position.x, cible.position.z)
	var centre := Vector2i(floori(p.x / BLOC), floori(p.y / BLOC))
	var r := int(ceil(d / BLOC))                          # blocs de chaque côté
	# 1. Blocs trop loin (avec un bloc de marge : pas d'aller-retour) : retirés.
	for cle: Vector2i in _blocs.keys():
		if _distance_bloc(cle, p) > d + BLOC:
			(_blocs[cle]["noeud"] as Node).queue_free()
			_blocs.erase(cle)
	if _a_refaire:
		_a_refaire = false
		for cle: Vector2i in _blocs:
			_blocs[cle]["complet"] = false               # replanté quand son tour revient
		_chantier = {}
	if not active:
		return
	# 2. Le bloc en cours est-il encore voulu ?
	if not _chantier.is_empty() and _distance_bloc(_chantier["cle"], p) > d:
		_chantier = {}
	var budget := BUDGET_CHARGEMENT_MS if bool(cible.get("gele")) else BUDGET_MS
	var fin_us := Time.get_ticks_usec() + budget * 1000   # fin du temps permis (µs)
	# 3. Prochain bloc : le plus proche des blocs absents ou incomplets.
	if _chantier.is_empty():
		var meilleur := Vector2i.MAX
		var meilleure_d := INF
		for dz in range(-r, r + 1):
			for dx in range(-r, r + 1):
				var cle := centre + Vector2i(dx, dz)
				var dc := _distance_bloc(cle, p)
				if dc > d or dc >= meilleure_d:
					continue
				if _blocs.has(cle) and bool(_blocs[cle]["complet"]):
					continue                              # déjà planté avec le vrai relief
				if not _pret(cle):
					continue                              # relief ou carte du sol pas encore là
				meilleur = cle
				meilleure_d = dc
		if meilleur != Vector2i.MAX:
			_commencer(meilleur)
	# 4. Plantation dans le temps permis.
	if not _chantier.is_empty():
		_avancer(fin_us)


# Distance (m) du joueur au plus proche point d'un bloc.
func _distance_bloc(cle: Vector2i, p: Vector2) -> float:
	var x0 := cle.x * BLOC
	var z0 := cle.y * BLOC
	var dx := maxf(0.0, maxf(x0 - p.x, p.x - (x0 + BLOC)))
	var dz := maxf(0.0, maxf(z0 - p.y, p.y - (z0 + BLOC)))
	return sqrt(dx * dx + dz * dz)


# Vrai quand on peut planter ce bloc : carte du sol réel là (ou jamais) et relief réel là (ou attendu assez).
func _pret(cle: Vector2i) -> bool:
	var t := Time.get_ticks_msec() / 1000.0
	var t0: float = _attente.get_or_add(cle, t)
	for coin: Vector2 in [Vector2(0.5, 0.5), Vector2(0.05, 0.05), Vector2(0.95, 0.95), Vector2(0.05, 0.95), Vector2(0.95, 0.05)]:
		var x := (cle.x + coin.x) * BLOC
		var z := (cle.y + coin.y) * BLOC
		var ll := GEO.lat_lon(x, z)
		if sol_reel.classe(ll.x, ll.y) < 0 and sol_reel.en_chargement() > 0:
			return false                                  # la carte du sol arrive encore
		if int(sol.altitude.etat(x, z)) == 0 and t - t0 < ATTENTE_MAX:
			return false                                  # le relief réel arrive encore
	return true


# Prépare la plantation d'un bloc : rangées de la grille fixe qui le traversent.
func _commencer(cle: Vector2i) -> void:
	var x0 := cle.x * BLOC
	var z0 := cle.y * BLOC
	var nord := GEO.lat_lon(x0, z0 - PAS)                  # un peu au-delà du bloc (les points sont décalés)
	var sud := GEO.lat_lon(x0, z0 + BLOC + PAS)
	var dlat := PAS / GEO.METRES_PAR_DEGRE                  # écart entre deux rangées (degrés)
	_chantier = {
		"cle": cle, "x0": x0, "z0": z0,
		"i": floori(sud.x / dlat), "i_fin": ceili(nord.x / dlat),   # rangées du sud au nord
		"j": 0, "j_fin": 0, "rangee": false,                # points de la rangée en cours (rangee faux : à calculer)
		"tampons": [PackedFloat32Array(), PackedFloat32Array(), PackedFloat32Array()],   # données par forme
		"complet": true, "debut": Time.get_ticks_usec(), "duree": 0,
		"sol_attendu": int(sol_reel.en_chargement()) > 0,   # vrai : des cartes du sol arrivent encore
	}


# Plante jusqu'à fin_us (µs), puis pose le bloc quand toutes ses rangées sont faites.
func _avancer(fin_us: int) -> void:
	var c := _chantier
	var t0 := Time.get_ticks_usec()
	var x0: float = c["x0"]
	var z0: float = c["z0"]
	var dlat := PAS / GEO.METRES_PAR_DEGRE
	var i: int = c["i"]
	var i_fin: int = c["i_fin"]
	var j: int = c["j"]
	var j_fin: int = c["j_fin"]
	var rangee: bool = c["rangee"]
	var tampons: Array = c["tampons"]
	var t_conif: PackedFloat32Array = tampons[CONIFERE]    # (copies : remises dans le chantier à la fin)
	var t_feuil: PackedFloat32Array = tampons[FEUILLU]
	var t_mort: PackedFloat32Array = tampons[MORT]
	var n := 0
	while i <= i_fin:
		var lat_rangee := (i + 0.5) * dlat                  # latitude de la rangée i
		var dlon := PAS / (GEO.METRES_PAR_DEGRE * maxf(0.01, cos(deg_to_rad(lat_rangee))))   # écart en longitude sur cette rangée
		if not rangee:                                    # nouvelle rangée : ses points qui touchent le bloc
			var ouest := GEO.lat_lon(x0 - PAS, z0).y
			var est := GEO.lat_lon(x0 + BLOC + PAS, z0).y
			j = floori(ouest / dlon)
			j_fin = ceili(est / dlon)
			rangee = true
		while j <= j_fin:
			var t := _planter(i, j, dlat, dlon, x0, z0)    # [forme, 16 nombres] ou []
			if not t.is_empty():
				var donnees: PackedFloat32Array = t[1]
				match int(t[0]):
					CONIFERE: t_conif.append_array(donnees)
					FEUILLU: t_feuil.append_array(donnees)
					_: t_mort.append_array(donnees)
			j += 1
			n += 1
			if n % 16 == 0 and Time.get_ticks_usec() > fin_us:
				break
		if j > j_fin:                                     # rangée finie : la suivante sera calculée
			i += 1
			rangee = false
		if Time.get_ticks_usec() > fin_us:
			break
	c["i"] = i
	c["j"] = j
	c["j_fin"] = j_fin
	c["rangee"] = rangee
	c["tampons"] = [t_conif, t_feuil, t_mort]
	c["duree"] = int(c["duree"]) + Time.get_ticks_usec() - t0
	if i > i_fin:
		_poser()


# Un point de la grille fixe : un arbre ou rien. Rend [forme, données de l'instance] ou [].
func _planter(i: int, j: int, dlat: float, dlon: float, x0: float, z0: float) -> Array:
	var lat := (i + 0.5 + 0.9 * (alea(i, j, 1) - 0.5)) * dlat   # place décalée au hasard dans sa case
	var lon := (j + 0.5 + 0.9 * (alea(i, j, 2) - 0.5)) * dlon
	var p := GEO.xz(lat, lon)
	if p.x < x0 or p.x >= x0 + BLOC or p.y < z0 or p.y >= z0 + BLOC:
		return []                                         # appartient à un bloc voisin
	var u := lat * GEO.METRES_PAR_DEGRE                   # position en mètres sur une grille fixe (bruits)
	var v := lon * GEO.METRES_PAR_DEGRE * cos(deg_to_rad(lat))
	var chance := DENSITE * smoothstep(0.28, 0.5, bruit(u / 45.0, v / 45.0, 3))   # clairières
	if alea(i, j, 4) >= chance:
		return []                                         # place vide (tirage d'abord : évite de lire la carte)
	var classe: int = sol_reel.classe(lat, lon)
	if classe < 0:
		if bool(_chantier["sol_attendu"]):
			_chantier["complet"] = false                  # carte du sol pas encore là : on réessaiera (sinon : jamais là)
		return []
	if classe != SOL_REEL.FORET:
		return []
	var h: float = sol.altitude.hauteur(p.x, p.y)
	if h < 0.3:
		return []                                         # pas dans la mer
	var forme := FEUILLU
	var age := alea(i, j, 5)
	var hauteur := 0.0
	var largeur := 1.0
	if age < 0.06:
		forme = MORT
		hauteur = lerpf(6.0, 16.0, alea(i, j, 6))
	else:
		var part_conif := smoothstep(0.3, 0.7, bruit(u / 160.0, v / 160.0, 7))   # bosquets de conifères ou de feuillus
		forme = CONIFERE if alea(i, j, 8) < part_conif else FEUILLU
		if age < 0.24:
			hauteur = lerpf(1.5, 6.0, alea(i, j, 6))      # jeune pousse
		elif forme == CONIFERE:
			hauteur = lerpf(12.0, 26.0, alea(i, j, 6))
		else:
			hauteur = lerpf(9.0, 20.0, alea(i, j, 6))
		largeur = lerpf(0.8, 1.25, alea(i, j, 9))
	var w := hauteur * largeur
	var angle := alea(i, j, 10) * TAU
	var penche := (0.22 if forme == MORT else 0.06) * (alea(i, j, 11) - 0.5)   # légère inclinaison (morts : plus)
	var base := Basis(Vector3.UP, angle) * Basis(Vector3.RIGHT, penche) * Basis.from_scale(Vector3(w, hauteur, w))
	var o := Vector3(p.x - x0 - BLOC * 0.5, h - 0.3, p.y - z0 - BLOC * 0.5)   # depuis le milieu du bloc ; un peu enfoncé (pente)
	var nuance := 0.82 + 0.3 * alea(i, j, 12)             # arbre plus clair ou plus sombre
	var chaud := 0.06 * (alea(i, j, 13) - 0.5)            # un peu plus jaune ou plus bleu
	var d := PackedFloat32Array([
		base.x.x, base.y.x, base.z.x, o.x,
		base.x.y, base.y.y, base.z.y, o.y,
		base.x.z, base.y.z, base.z.z, o.z,
		nuance * (1.0 + chaud), nuance, nuance * (1.0 - chaud), 1.0])
	return [forme, d]


# Bloc fini : un nœud au milieu du bloc, deux MultiMesh par forme (près avec ombres, loin sans).
func _poser() -> void:
	var c := _chantier
	var cle: Vector2i = c["cle"]
	var noeud := Node3D.new()
	noeud.position = Vector3(float(c["x0"]) + BLOC * 0.5, 0.0, float(c["z0"]) + BLOC * 0.5)
	var detail := PROFIL.valeur("arbres_detail")
	var tampons: Array = c["tampons"]
	var total := 0
	for forme: int in 3:
		var donnees: PackedFloat32Array = tampons[forme]
		var nombre := donnees.size() / 16
		if nombre == 0:
			continue
		total += nombre
		for loin: int in 2:
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.use_custom_data = true                     # nuance de chaque arbre
			mm.mesh = _maillages[forme][loin]
			mm.instance_count = nombre
			mm.buffer = donnees                           # 12 nombres de position + 4 de nuance par arbre
			var mi := MultiMeshInstance3D.new()
			mi.multimesh = mm
			mi.material_override = _materiau
			if loin == 0:
				mi.visibility_range_end = detail          # formes détaillées près du joueur
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
			else:
				mi.visibility_range_begin = detail        # formes simples au-delà
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			noeud.add_child(mi)
	if _blocs.has(cle):
		(_blocs[cle]["noeud"] as Node).queue_free()       # remplace l'ancienne version
	add_child(noeud)
	_blocs[cle] = {"noeud": noeud, "arbres": total, "complet": bool(c["complet"])}
	duree_bloc = int(c["duree"]) / 1000.0
	_chantier = {}


## Texte de la commande « foret ».
func detail() -> String:
	var arbres := 0
	for cle: Vector2i in _blocs:
		arbres += int(_blocs[cle]["arbres"])
	return "Forêt %s : %d blocs de %d m plantés, %d arbres, jusqu'à %.0f m (détail jusqu'à %.0f m), dernier bloc planté en %.0f ms de calcul%s." % [
		"affichée" if active else "cachée", _blocs.size(), int(BLOC), arbres, distance(), PROFIL.valeur("arbres_detail"),
		duree_bloc, " (plantation en cours)" if not _chantier.is_empty() else ""]


## Logique pure : nombre au hasard entre 0 et 1, toujours le même pour (i, j, s).
static func alea(i: int, j: int, s: int) -> float:
	var h := (i * 374761393 + j * 668265263 + s * 1442695041) & 0x7FFFFFFF
	h = ((h ^ (h >> 13)) * 1274126177) & 0x7FFFFFFF
	h = (h ^ (h >> 16)) & 0xFFFFFF
	return h / 16777216.0


## Logique pure : bruit lent entre 0 et 1 (valeurs au hasard aux nœuds entiers, lissées entre eux).
static func bruit(u: float, v: float, s: int) -> float:
	var iu := floori(u)
	var iv := floori(v)
	var fu := u - iu
	var fv := v - iv
	fu = fu * fu * (3.0 - 2.0 * fu)                       # fondu sans cassure
	fv = fv * fv * (3.0 - 2.0 * fv)
	var a := lerpf(alea(iu, iv, s), alea(iu + 1, iv, s), fu)
	var b := lerpf(alea(iu, iv + 1, s), alea(iu + 1, iv + 1, s), fu)
	return lerpf(a, b, fv)


# --- Formes (hauteur 1, pied en 0 ; agrandies par arbre) ---

# Conifère : tronc et deux cônes empilés (loin : un seul cône).
func _conifere(cotes: int) -> ArrayMesh:
	var st := _outil()
	var tronc := CHARTE.ARBRE_TRONC.srgb_to_linear()
	var vert := CHARTE.ARBRE_CONIFERE.srgb_to_linear()
	_tronc_de_cone(st, Transform3D.IDENTITY, 0.016, 0.012, 0.0, 0.3, maxi(3, cotes - 2), tronc)
	if cotes >= 8:
		_tronc_de_cone(st, Transform3D.IDENTITY, 0.2, 0.0, 0.12, 0.66, cotes, vert, true)
		_tronc_de_cone(st, Transform3D.IDENTITY, 0.15, 0.0, 0.45, 1.0, cotes, vert, true)
	else:
		_tronc_de_cone(st, Transform3D.IDENTITY, 0.2, 0.0, 0.12, 1.0, cotes, vert, true)
	return _finir(st)


# Feuillu : tronc et boule un peu aplatie.
func _feuillu(cotes: int) -> ArrayMesh:
	var st := _outil()
	_tronc_de_cone(st, Transform3D.IDENTITY, 0.022, 0.016, 0.0, 0.55, maxi(3, cotes - 2), CHARTE.ARBRE_TRONC.srgb_to_linear())
	_boule(st, Vector3(0.0, 0.68, 0.0), Vector3(0.28, 0.31, 0.28), cotes, maxi(3, cotes / 2 + 1), CHARTE.ARBRE_FEUILLU.srgb_to_linear())
	return _finir(st)


# Arbre mort : tronc nu et, de près, deux branches cassées.
func _mort(cotes: int, branches: bool) -> ArrayMesh:
	var st := _outil()
	var bois := CHARTE.ARBRE_MORT.srgb_to_linear()
	_tronc_de_cone(st, Transform3D.IDENTITY, 0.03, 0.01, 0.0, 1.0, cotes, bois)
	if branches:
		for b: Array in [[0.55, 0.9, 0.0], [0.72, -0.8, 2.2]]:   # [hauteur, inclinaison, direction]
			var t := Transform3D(Basis(Vector3.UP, float(b[2])) * Basis(Vector3.FORWARD, float(b[1])), Vector3(0.0, float(b[0]), 0.0))
			_tronc_de_cone(st, t, 0.012, 0.005, 0.0, 0.22, 4, bois)
	return _finir(st)


func _outil() -> SurfaceTool:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	return st


func _finir(st: SurfaceTool) -> ArrayMesh:
	st.generate_normals()                                 # faces plates (style greybox)
	return st.commit()


# Un triangle (ordre des sommets : face visible de l'extérieur pour Godot).
func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, couleur: Color) -> void:
	for p: Vector3 in [a, c, b]:
		st.set_color(couleur)
		st.add_vertex(p)


# Tronc de cône vertical (rayons r0 en bas, r1 en haut ; r1 = 0 : cône), avec fond si demandé.
func _tronc_de_cone(st: SurfaceTool, t: Transform3D, r0: float, r1: float, y0: float, y1: float, cotes: int, couleur: Color, fond := false) -> void:
	for k in cotes:
		var a0 := TAU * k / cotes
		var a1 := TAU * (k + 1) / cotes
		var b0 := t * Vector3(cos(a0) * r0, y0, sin(a0) * r0)
		var b1 := t * Vector3(cos(a1) * r0, y0, sin(a1) * r0)
		var h0 := t * Vector3(cos(a0) * r1, y1, sin(a0) * r1)
		var h1 := t * Vector3(cos(a1) * r1, y1, sin(a1) * r1)
		_tri(st, b0, h0, b1, couleur)
		if r1 > 0.0:
			_tri(st, b1, h0, h1, couleur)
		if fond:
			_tri(st, t * Vector3(0.0, y0, 0.0), b0, b1, couleur)


# Boule (sphère étirée par « rayons ») en « cotes » quartiers et « anneaux » tranches.
func _boule(st: SurfaceTool, centre: Vector3, rayons: Vector3, cotes: int, anneaux: int, couleur: Color) -> void:
	for a in anneaux:
		var p0 := PI * a / anneaux                        # angle depuis le haut
		var p1 := PI * (a + 1) / anneaux
		for k in cotes:
			var q0 := TAU * k / cotes
			var q1 := TAU * (k + 1) / cotes
			var s00 := centre + Vector3(sin(p0) * cos(q0), cos(p0), sin(p0) * sin(q0)) * rayons
			var s01 := centre + Vector3(sin(p0) * cos(q1), cos(p0), sin(p0) * sin(q1)) * rayons
			var s10 := centre + Vector3(sin(p1) * cos(q0), cos(p1), sin(p1) * sin(q0)) * rayons
			var s11 := centre + Vector3(sin(p1) * cos(q1), cos(p1), sin(p1) * sin(q1)) * rayons
			if a > 0:
				_tri(st, s00, s01, s10, couleur)
			if a < anneaux - 1:
				_tri(st, s01, s11, s10, couleur)
