# Herbe en formes simples (1.23.0, greybox) : des touffes là où la carte du sol réel (OpenStreetMap) dit
# « prairie » ou « champ ». 1.24.0 : sous-bois des forêts (herbes hautes, fougères, ronces), plus dense
# à l'ombre des arbres, plus rare sous les conifères ; flore choisie par `flore(lat, lon)` (« tempérée »
# pour l'instant : les biomes la changeront selon le climat). Même méthode que la forêt (monde/foret.gd) :
# - Toujours la même touffe au même endroit : grille FIXE en latitude / longitude (une place tous les
#   PAS mètres, décalée au hasard) ; le hasard ne dépend que du numéro de la place (FORET.alea).
# - Prairies et champs laissés à eux-mêmes (monde vidé de ses humains) : herbe haute, inégale, plaques
#   plus rases et plus hautes (bruit lent), champs passés en herbes folles couleur paille.
# - Léger : blocs de 32 m, un MultiMesh par bloc ; seulement près du joueur (PROFIL « herbe », 60 m à
#   pied) ; pas d'ombres ; touffes rétrécies avant la limite (herbe.gdshader). Hauteur du sol lue sur une
#   grille de 4 m par bloc (le pas du relief fin), puis interpolée : 81 altitudes par bloc au lieu d'une
#   par touffe. Plantation étalée : BUDGET_MS par image.
extends Node3D

const GEO := preload("res://noyau/geo.gd")                # mètres ↔ latitude / longitude
const PROFIL := preload("res://noyau/profil.gd")          # distance de l'herbe (selon le déplacement)
const SOL_REEL := preload("res://noyau/sol_reel.gd")      # numéros des classes du sol (PRAIRIE, CHAMP)
const CHARTE := preload("res://interface/charte.gd")      # couleurs de l'herbe
const FORET := preload("res://monde/foret.gd")            # hasard fixe (alea) et bruit lent (bruit)
const SHADER := preload("res://monde/herbe.gdshader")     # couleur, vent, fondu au loin
const FRUITS := preload("res://noyau/fruits.gd")          # calendrier des fleurs et des baies (1.26.0)

const BLOC := 32.0                                        # côté d'un bloc d'herbe (m)
const PAS := 0.75                                         # écart moyen entre deux places (m)
const GRILLE := 4.0                                       # pas de la grille des hauteurs (m), comme le relief fin
const BUDGET_MS := 2                                      # temps de plantation par image (ms)
const BUDGET_CHARGEMENT_MS := 20                          # pendant l'écran d'attente (joueur gelé)
const ATTENTE_MAX := 15.0                                 # secondes d'attente du relief réel avant de planter quand même
const DENSITES := {SOL_REEL.PRAIRIE: 0.9, SOL_REEL.CHAMP: 0.75, SOL_REEL.FORET: 0.6}   # part des places occupées
enum { TOUFFE, FOUGERE, RONCE, BAIES }                    # formes de plantes (un MultiMesh chacune par bloc) ; BAIES : fleurs ou mûres des ronces
const NB_FORMES := 4
## Sous-bois par flore : parts [touffe, fougère, ronce] à l'ombre et en clairière, couleurs (charte).
## Une seule flore pour l'instant ; les biomes (climat réel) en ajouteront (boréale, méditerranéenne…).
const FLORES := {
	"temperee": {"ombre": [0.15, 0.62, 0.23], "clairiere": [0.65, 0.1, 0.25]},
}

## Le nœud du relief (sol.gd) : altitude.
var sol: Node3D
## Le sol réel (sol_reel.gd) : où sont prairies et champs.
var sol_reel: Node
## Le joueur (on plante autour de lui).
var cible: Node3D
## Faux : herbe cachée (commande « herbe non »).
var active := true
## Distance voulue par la commande « herbe distance » (m) ; -1 = celle du profil.
var distance_voulue := -1.0
## L'horloge du jeu (temps.gd) : saison des fleurs et des mûres. Sans elle : l'heure du PC.
var temps: Node

var _blocs := {}                                          # Vector2i → {noeud, touffes, complet}
var _chantier := {}                                       # bloc en cours ; vide = aucun
var _attente := {}                                        # Vector2i → instant (s) de la 1re demande
var _maillages: Array[ArrayMesh] = []                    # une plante par forme (hauteur 1)
var _materiau: ShaderMaterial                             # matière commune
var _a_refaire := false                                   # vrai : tout replanter (relief changé)
var duree_bloc := 0.0                                     # temps de calcul du dernier bloc (ms)
var _saison := Color(0.0, 0.0, 0.0, -1.0)                 # couleur des ronces (fleurs / mûres) au moment de la plantation
var _revue := 0.0                                         # instant (s, horloge du PC) de la dernière revue de la saison


func _ready() -> void:
	_materiau = ShaderMaterial.new()
	_materiau.shader = SHADER
	_maillages = [_touffe(), _fougere(), _ronce(), FORET.points_sur(Vector3.ZERO, Vector3(0.5, 0.9, 0.5), 20, 0.035, true)]


## Instant du jeu (s depuis 1970, UTC).
func maintenant() -> float:
	return float(temps.call("maintenant")) if temps != null else Time.get_unix_time_from_system()


# Couleur des ronces (fleurs ou mûres) au lieu du joueur, maintenant (alpha 0 : rien).
func _couleur_ronces() -> Color:
	var ll := GEO.lat_lon(cible.position.x, cible.position.z)
	return FORET.couleur_saison("ronce", FRUITS.jour_du_lieu(maintenant(), ll.x))


## Distance (m) jusqu'où pousse l'herbe.
func distance() -> float:
	return distance_voulue if distance_voulue >= 0.0 else PROFIL.valeur("herbe")


## Force du vent (m/s) : les brins ploient plus ou moins.
func regler_vent(vitesse: float) -> void:
	_materiau.set_shader_parameter("vent", clampf(vitesse / 12.0, 0.15, 1.0))


## Efface tout (téléportation).
func vider() -> void:
	_chantier = {}
	for cle: Vector2i in _blocs:
		(_blocs[cle]["noeud"] as Node).queue_free()
	_blocs.clear()
	_attente.clear()


## Replante peu à peu (côtes, lacs ou rivières arrivés : le relief a changé).
func refaire_tout() -> void:
	_a_refaire = true


func _process(_delta: float) -> void:
	if cible == null or sol == null or sol_reel == null:
		return
	visible = active
	var d := distance()
	_materiau.set_shader_parameter("fin", d)
	var p := Vector2(cible.position.x, cible.position.z)
	var centre := Vector2i(floori(p.x / BLOC), floori(p.y / BLOC))
	var r := int(ceil(d / BLOC))
	for cle: Vector2i in _blocs.keys():                   # blocs trop loin (un bloc de marge)
		if _distance_bloc(cle, p) > d + BLOC:
			(_blocs[cle]["noeud"] as Node).queue_free()
			_blocs.erase(cle)
	var horloge := Time.get_ticks_msec() / 1000.0
	if horloge - _revue > 1.0:                            # une fois par seconde : la saison a-t-elle changé ?
		_revue = horloge
		var c := _couleur_ronces()
		var ecart := Vector4(c.r - _saison.r, c.g - _saison.g, c.b - _saison.b, c.a - _saison.a).length()   # changement de couleur
		if _saison.a >= 0.0 and ecart > 0.03:
			_a_refaire = true                             # fleurs ouvertes, mûres qui changent de couleur… : tout replanter
		if _saison.a < 0.0 or _a_refaire:
			_saison = c
	if _a_refaire:
		_a_refaire = false
		for cle: Vector2i in _blocs:
			_blocs[cle]["complet"] = false
		_chantier = {}
	if not active:
		return
	if not _chantier.is_empty() and _distance_bloc(_chantier["cle"], p) > d:
		_chantier = {}                                    # le joueur s'est éloigné
	var budget := BUDGET_CHARGEMENT_MS if bool(cible.get("gele")) else BUDGET_MS
	var fin_us := Time.get_ticks_usec() + budget * 1000
	while Time.get_ticks_usec() < fin_us:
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
						continue
					if not _pret(cle):
						continue
					meilleur = cle
					meilleure_d = dc
			if meilleur == Vector2i.MAX:
				break                                     # rien à planter
			_commencer(meilleur)
		_avancer(fin_us)


# Distance (m) du joueur au plus proche point d'un bloc.
func _distance_bloc(cle: Vector2i, p: Vector2) -> float:
	var x0 := cle.x * BLOC
	var z0 := cle.y * BLOC
	var dx := maxf(0.0, maxf(x0 - p.x, p.x - (x0 + BLOC)))
	var dz := maxf(0.0, maxf(z0 - p.y, p.y - (z0 + BLOC)))
	return sqrt(dx * dx + dz * dz)


# Vrai quand on peut planter ce bloc : carte du sol réel et relief réel là (ou attendus assez longtemps).
func _pret(cle: Vector2i) -> bool:
	var t := Time.get_ticks_msec() / 1000.0
	var t0: float = _attente.get_or_add(cle, t)
	var x := (cle.x + 0.5) * BLOC
	var z := (cle.y + 0.5) * BLOC
	var ll := GEO.lat_lon(x, z)
	if sol_reel.classe(ll.x, ll.y) < 0 and sol_reel.en_chargement() > 0:
		return false
	return int(sol.altitude.etat(x, z)) != 0 or t - t0 >= ATTENTE_MAX


# Prépare un bloc : grille des hauteurs (4 m), puis rangées de la grille fixe qui le traversent.
func _commencer(cle: Vector2i) -> void:
	var x0 := cle.x * BLOC
	var z0 := cle.y * BLOC
	var n := int(BLOC / GRILLE) + 1                        # points par côté de la grille des hauteurs
	var h := PackedFloat32Array()
	h.resize(n * n)
	for j in n:
		for i in n:
			h[j * n + i] = float(sol.altitude.hauteur(x0 + i * GRILLE, z0 + j * GRILLE))
	var nord := GEO.lat_lon(x0, z0 - PAS)
	var sud := GEO.lat_lon(x0, z0 + BLOC + PAS)
	var dlat := PAS / GEO.METRES_PAR_DEGRE
	_chantier = {
		"cle": cle, "x0": x0, "z0": z0, "h": h, "n": n,
		"i": floori(sud.x / dlat), "i_fin": ceili(nord.x / dlat),
		"j": 0, "j_fin": 0, "rangee": false,
		"donnees": [PackedFloat32Array(), PackedFloat32Array(), PackedFloat32Array(), PackedFloat32Array()], "complet": true, "duree": 0,
		"ronces": _couleur_ronces().srgb_to_linear() if _couleur_ronces().a > 0.0 else Color(0, 0, 0, 0),   # fleurs ou mûres des ronces (linéaire)
		"sol_attendu": int(sol_reel.en_chargement()) > 0,
	}


# Plante jusqu'à fin_us (µs), puis pose le bloc.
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
	var tampons: Array = c["donnees"]
	var d_touffe: PackedFloat32Array = tampons[TOUFFE]    # (copies : remises à la fin)
	var d_fougere: PackedFloat32Array = tampons[FOUGERE]
	var d_ronce: PackedFloat32Array = tampons[RONCE]
	var nombre := 0
	while i <= i_fin:
		var lat_rangee := (i + 0.5) * dlat
		var dlon := PAS / (GEO.METRES_PAR_DEGRE * maxf(0.01, cos(deg_to_rad(lat_rangee))))
		if not rangee:
			j = floori(GEO.lat_lon(x0 - PAS, z0).y / dlon)
			j_fin = ceili(GEO.lat_lon(x0 + BLOC + PAS, z0).y / dlon)
			rangee = true
		while j <= j_fin:
			_planter(i, j, dlat, dlon, d_touffe, d_fougere, d_ronce)
			j += 1
			nombre += 1
			if nombre % 32 == 0 and Time.get_ticks_usec() > fin_us:
				break
		if j > j_fin:
			i += 1
			rangee = false
		if Time.get_ticks_usec() > fin_us:
			break
	c["i"] = i
	c["j"] = j
	c["j_fin"] = j_fin
	c["rangee"] = rangee
	c["donnees"] = [d_touffe, d_fougere, d_ronce, tampons[BAIES]]   # (les baies sont ajoutées directement dans le tableau)
	c["duree"] = int(c["duree"]) + Time.get_ticks_usec() - t0
	if i > i_fin:
		_poser()


## Flore d'un lieu (sous-bois) : « temperee » partout pour l'instant (Canéjan) ; le climat réel la choisira.
static func flore(_lat: float, _lon: float) -> String:
	return "temperee"


# Une place de la grille fixe : une plante ou rien (ajoutée aux données de sa forme : 12 de position + 4 de couleur).
func _planter(i: int, j: int, dlat: float, dlon: float, d_touffe: PackedFloat32Array, d_fougere: PackedFloat32Array, d_ronce: PackedFloat32Array) -> void:
	var c := _chantier
	var x0: float = c["x0"]
	var z0: float = c["z0"]
	var lat := (i + 0.5 + 0.9 * (FORET.alea(i, j, 21) - 0.5)) * dlat
	var lon := (j + 0.5 + 0.9 * (FORET.alea(i, j, 22) - 0.5)) * dlon
	var p := GEO.xz(lat, lon)
	if p.x < x0 or p.x >= x0 + BLOC or p.y < z0 or p.y >= z0 + BLOC:
		return                                            # appartient à un bloc voisin
	var tirage := FORET.alea(i, j, 23)
	if tirage >= 0.9:
		return                                            # au-dessus de la plus forte densité : jamais d'herbe
	var classe: int = sol_reel.classe(lat, lon)
	if classe < 0:
		if bool(c["sol_attendu"]):
			c["complet"] = false
		return
	if not DENSITES.has(classe):
		return                                            # ni prairie, ni champ, ni forêt
	var u := lat * GEO.METRES_PAR_DEGRE                   # mètres sur une grille fixe (bruits)
	var v := lon * GEO.METRES_PAR_DEGRE * cos(deg_to_rad(lat))
	var plaque := FORET.bruit(u / 9.0, v / 9.0, 24)       # plaques plus denses et plus hautes, ou rases
	if classe == SOL_REEL.FORET:
		_sous_bois(i, j, lat, lon, u, v, p, tirage, plaque, d_touffe, d_fougere, d_ronce)
		return
	if tirage >= float(DENSITES[classe]) * smoothstep(0.05, 0.4, plaque):
		return
	var h := _hauteur(p.x - x0, p.y - z0)
	if h < 0.3:
		return                                            # pas dans l'eau de mer
	var champ := classe == SOL_REEL.CHAMP
	var taille := lerpf(0.3, 0.9, plaque) * lerpf(0.7, 1.3, FORET.alea(i, j, 25)) * (1.3 if champ else 1.0)
	var large := taille * lerpf(1.0, 1.6, FORET.alea(i, j, 26))
	var base := Basis(Vector3.UP, FORET.alea(i, j, 27) * TAU) * Basis.from_scale(Vector3(large, taille, large))
	var o := Vector3(p.x - x0 - BLOC * 0.5, h - 0.03, p.y - z0 - BLOC * 0.5)   # depuis le milieu du bloc
	var couleur: Color = CHARTE.HERBE_CHAMP if champ else CHARTE.HERBE_PRAIRIE
	couleur = couleur.lerp(CHARTE.HERBE_SECHE, 0.5 * FORET.bruit(u / 23.0, v / 23.0, 28)).srgb_to_linear()   # touffes jaunies par endroits
	var nuance := lerpf(0.85, 1.1, FORET.alea(i, j, 29))
	d_touffe.append_array(PackedFloat32Array([
		base.x.x, base.y.x, base.z.x, o.x,
		base.x.y, base.y.y, base.z.y, o.y,
		base.x.z, base.y.z, base.z.z, o.z,
		couleur.r * nuance, couleur.g * nuance, couleur.b * nuance, FORET.alea(i, j, 30)]))


# Sous-bois : l'ombre = densité des arbres au même endroit (mêmes bruits que foret.gd : clairières à 45 m,
# conifères à 160 m). Ombre : fougères surtout ; clairière : herbes hautes et ronces ; conifères : moins
# de plantes (aiguilles au sol, peu de lumière).
func _sous_bois(i: int, j: int, lat: float, lon: float, u: float, v: float, p: Vector2, tirage: float, plaque: float,
		d_touffe: PackedFloat32Array, d_fougere: PackedFloat32Array, d_ronce: PackedFloat32Array) -> void:
	var c := _chantier
	var ombre := smoothstep(0.28, 0.5, FORET.bruit(u / 45.0, v / 45.0, 3))   # 1 sous les arbres, 0 en clairière
	var conif := smoothstep(0.3, 0.7, FORET.bruit(u / 160.0, v / 160.0, 7))  # part des conifères ici
	var chance := float(DENSITES[SOL_REEL.FORET]) * (1.0 - 0.65 * conif * ombre) * smoothstep(0.1, 0.5, plaque)
	if tirage >= chance:
		return
	var h := _hauteur(p.x - float(c["x0"]), p.y - float(c["z0"]))
	if h < 0.3:
		return
	var parts: Dictionary = FLORES[flore(lat, lon)]
	var a_l_ombre: Array = parts["ombre"]
	var en_clairiere: Array = parts["clairiere"]
	var t := FORET.alea(i, j, 31)                         # quelle plante
	var p_touffe := lerpf(float(en_clairiere[0]), float(a_l_ombre[0]), ombre)
	var p_fougere := lerpf(float(en_clairiere[1]), float(a_l_ombre[1]), ombre)
	var forme := TOUFFE if t < p_touffe else (FOUGERE if t < p_touffe + p_fougere else RONCE)
	var taille := 1.0
	var large := 1.0
	var couleur: Color
	match forme:
		TOUFFE:
			taille = lerpf(0.6, 1.1, FORET.alea(i, j, 25))
			large = taille * lerpf(1.0, 1.4, FORET.alea(i, j, 26))
			couleur = CHARTE.SOUS_BOIS_HERBE
		FOUGERE:
			taille = lerpf(0.5, 1.2, plaque) * lerpf(0.8, 1.2, FORET.alea(i, j, 25))
			large = taille * lerpf(1.1, 1.5, FORET.alea(i, j, 26))
			couleur = CHARTE.SOUS_BOIS_FOUGERE.lerp(CHARTE.HERBE_SECHE, 0.3 * FORET.bruit(u / 17.0, v / 17.0, 32))
		_:
			taille = lerpf(0.5, 1.0, FORET.alea(i, j, 25))
			large = lerpf(1.2, 2.4, FORET.alea(i, j, 26))
			couleur = CHARTE.SOUS_BOIS_RONCE
	var base := Basis(Vector3.UP, FORET.alea(i, j, 27) * TAU) * Basis.from_scale(Vector3(large, taille, large))
	var o := Vector3(p.x - float(c["x0"]) - BLOC * 0.5, h - 0.05, p.y - float(c["z0"]) - BLOC * 0.5)
	couleur = couleur.srgb_to_linear() * lerpf(0.8, 1.1, FORET.alea(i, j, 29))
	var d := PackedFloat32Array([
		base.x.x, base.y.x, base.z.x, o.x,
		base.x.y, base.y.y, base.z.y, o.y,
		base.x.z, base.y.z, base.z.z, o.z,
		couleur.r, couleur.g, couleur.b, FORET.alea(i, j, 30)])
	match forme:
		TOUFFE: d_touffe.append_array(d)
		FOUGERE: d_fougere.append_array(d)
		_:
			d_ronce.append_array(d)
			var baies: Color = c["ronces"]
			if baies.a > 0.0:                             # en fleurs ou avec des mûres : points sur le buisson
				var t2: PackedFloat32Array = (c["donnees"] as Array)[BAIES]
				t2.append_array(PackedFloat32Array([
					base.x.x, base.y.x, base.z.x, o.x,
					base.x.y, base.y.y, base.z.y, o.y,
					base.x.z, base.y.z, base.z.z, o.z,
					baies.r, baies.g, baies.b, FORET.alea(i, j, 30)]))   # même rythme au vent que sa ronce
				(c["donnees"] as Array)[BAIES] = t2


# Hauteur du sol en un point du bloc (m, depuis son coin) : interpolée sur la grille de 4 m,
# par triangles comme le relief fin (le pied de la touffe reste sur le sol dessiné).
func _hauteur(x: float, z: float) -> float:
	var c := _chantier
	var n: int = c["n"]
	var h: PackedFloat32Array = c["h"]
	var gx := clampf(x / GRILLE, 0.0, n - 1.001)
	var gz := clampf(z / GRILLE, 0.0, n - 1.001)
	var ix := int(gx)
	var iz := int(gz)
	var fx := gx - ix
	var fz := gz - iz
	var a := h[iz * n + ix]
	var b := h[iz * n + ix + 1]
	var d := h[(iz + 1) * n + ix]
	var e := h[(iz + 1) * n + ix + 1]
	return lerpf(lerpf(a, b, fx), lerpf(d, e, fx), fz)


# Bloc fini : un MultiMesh par forme au milieu du bloc, sans ombres.
func _poser() -> void:
	var c := _chantier
	var cle: Vector2i = c["cle"]
	var tampons: Array = c["donnees"]
	var noeud := Node3D.new()
	noeud.position = Vector3(float(c["x0"]) + BLOC * 0.5, 0.0, float(c["z0"]) + BLOC * 0.5)
	var total := 0
	for forme: int in NB_FORMES:
		var donnees: PackedFloat32Array = tampons[forme]
		var nombre := donnees.size() / 16
		if nombre == 0:
			continue
		total += nombre
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_custom_data = true                         # couleur et rythme de chaque plante
		mm.mesh = _maillages[forme]
		mm.instance_count = nombre
		mm.buffer = donnees
		var mi := MultiMeshInstance3D.new()
		mi.multimesh = mm
		mi.material_override = _materiau
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF   # l'herbe ne fait pas d'ombre (coûteux)
		noeud.add_child(mi)
	if _blocs.has(cle):
		(_blocs[cle]["noeud"] as Node).queue_free()
	add_child(noeud)
	_blocs[cle] = {"noeud": noeud, "touffes": total, "complet": bool(c["complet"])}
	duree_bloc = int(c["duree"]) / 1000.0
	_chantier = {}


## Texte de la commande « herbe ».
func detail() -> String:
	var touffes := 0
	for cle: Vector2i in _blocs:
		touffes += int(_blocs[cle]["touffes"])
	return "Herbe et sous-bois %s : %d blocs de %d m, %d plantes, jusqu'à %.0f m, dernier bloc en %.0f ms de calcul%s." % [
		"affichée" if active else "cachée", _blocs.size(), int(BLOC), touffes, distance(), duree_bloc,
		" (plantation en cours)" if not _chantier.is_empty() else ""]


# Une touffe : 6 brins fins en éventail (un triangle chacun), de hauteurs inégales, penchés vers
# l'extérieur ; clarté 0,5 au pied, 1 à la pointe.
func _touffe() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in 6:
		var a := TAU * k / 6.0 + 0.4 * (k % 2)            # direction du brin
		var dehors := Vector3(cos(a), 0.0, sin(a))        # vers où il penche
		var travers := Vector3(-sin(a), 0.0, cos(a)) * 0.07   # demi-largeur au pied
		var haut := 0.65 + 0.35 * float((k * 7) % 5) / 4.0   # brins de hauteurs inégales
		var pied := dehors * 0.06                         # pieds serrés au centre
		var pointe := dehors * (0.25 + 0.1 * (k % 3)) + Vector3(0.0, haut, 0.0)
		for q: Array in [[pied - travers, 0.5], [pied + travers, 0.5], [pointe, 1.0]]:
			st.set_normal(Vector3.UP)                     # lumière comme le sol (pas de brins noirs à contre-jour)
			var clarte: float = q[1]
			st.set_color(Color(clarte, clarte, clarte))
			st.add_vertex(q[0] as Vector3)
	return st.commit()


# Fougère : 7 frondes en arc (2 triangles chacune) qui montent puis retombent vers l'extérieur.
func _fougere() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in 7:
		var a := TAU * k / 7.0 + 0.3 * (k % 2)            # direction de la fronde
		var dehors := Vector3(cos(a), 0.0, sin(a))
		var travers := Vector3(-sin(a), 0.0, cos(a)) * 0.11   # demi-largeur au milieu
		var long := 0.8 + 0.25 * float((k * 3) % 4) / 3.0  # frondes inégales
		var pied := dehors * 0.04 + Vector3(0.0, 0.02, 0.0)
		var milieu := dehors * 0.35 * long + Vector3(0.0, 0.85 * long, 0.0)
		var pointe := dehors * 0.8 * long + Vector3(0.0, 0.45 * long, 0.0)
		for q: Array in [[pied, 0.45], [milieu - travers, 0.85], [milieu + travers, 0.85],
				[milieu - travers, 0.85], [pointe, 1.0], [milieu + travers, 0.85]]:
			st.set_normal(Vector3.UP)
			var clarte: float = q[1]
			st.set_color(Color(clarte, clarte, clarte))
			st.add_vertex(q[0] as Vector3)
	return st.commit()


# Ronce : un buisson bas et bosselé (demi-boule de 6 quartiers, sommets décalés au hasard fixe).
func _ronce() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var cotes := 6                                        # (6 × 2 × 2 = 24 triangles : léger)
	var anneaux := 2
	var points: Array[PackedVector3Array] = []            # points de chaque anneau (du haut vers le pied)
	for a in anneaux + 1:
		var anneau := PackedVector3Array()
		var phi := PI * 0.5 * a / anneaux                 # 0 au sommet, 90° au pied
		for k in cotes:
			var q := TAU * k / cotes
			var bosse := 0.8 + 0.4 * FORET.alea(a, k, 40)  # bosses du buisson
			anneau.append(Vector3(sin(phi) * cos(q) * 0.5 * bosse, cos(phi) * 0.9 * bosse, sin(phi) * sin(q) * 0.5 * bosse))
		points.append(anneau)
	for a in anneaux:
		for k in cotes:
			var k2 := (k + 1) % cotes
			var p00: Vector3 = points[a][k]
			var p01: Vector3 = points[a][k2]
			var p10: Vector3 = points[a + 1][k]
			var p11: Vector3 = points[a + 1][k2]
			var c0 := 1.0 - 0.45 * a / anneaux             # plus sombre vers le pied
			var c1 := 1.0 - 0.45 * (a + 1) / anneaux
			for q: Array in [[p00, c0], [p10, c1], [p01, c0], [p01, c0], [p10, c1], [p11, c1]]:
				st.set_normal((q[0] as Vector3).normalized() if (q[0] as Vector3).length() > 0.01 else Vector3.UP)
				var clarte: float = q[1]
				st.set_color(Color(clarte, clarte, clarte))
				st.add_vertex(q[0] as Vector3)
	return st.commit()
