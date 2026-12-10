# Herbe en formes simples (1.23.0, greybox) : des touffes là où la carte du sol réel (OpenStreetMap) dit
# « prairie » ou « champ ». 1.24.0 : sous-bois des forêts (herbes hautes, fougères, ronces), plus dense
# à l'ombre des arbres, plus rare sous les conifères ; flore choisie par `flore(lat, lon)` (« tempérée »
# selon le climat réel depuis 1.49.0, noyau/climat.gd). Même méthode que la forêt (monde/foret.gd) :
# - Toujours la même touffe au même endroit : grille FIXE en latitude / longitude (une place tous les
#   PAS mètres, décalée au hasard) ; le hasard ne dépend que du numéro de la place (FORET.alea).
# - Prairies et champs laissés à eux-mêmes (monde vidé de ses humains) : herbe haute, inégale, plaques
#   plus rases et plus hautes (bruit lent), champs passés en herbes folles couleur paille.
# - Léger : blocs de 32 m, un MultiMesh par bloc ; seulement près du joueur (PROFIL « herbe », 60 m à
#   pied) ; pas d'ombres ; touffes rétrécies avant la limite (herbe.gdshader). Hauteur du sol lue sur une
#   grille de 4 m par bloc (le pas du relief fin), puis interpolée : 81 altitudes par bloc au lieu d'une
#   par touffe. Plantation étalée : BUDGET_MS par image.
# - 1.46.0 : saisons (noyau/saisons.gd) : touffes vert vif au printemps, jaunies l'été, ternes l'hiver ;
#   fougères rousses d'octobre à avril. Couleur réglée dans le shader (regler_saison) : rien à replanter.
extends Node3D

const GEO := preload("res://noyau/geo.gd")                # mètres ↔ latitude / longitude
const PROFIL := preload("res://noyau/profil.gd")          # distance de l'herbe (selon le déplacement)
const SOL_REEL := preload("res://noyau/sol_reel.gd")      # numéros des classes du sol (PRAIRIE, CHAMP)
const CHARTE := preload("res://interface/charte.gd")      # couleurs de l'herbe
const FORET := preload("res://monde/foret.gd")            # hasard fixe (alea) et bruit lent (bruit)
const SHADER := preload("res://monde/herbe.gdshader")     # couleur, vent, fondu au loin
const BATIMENTS := preload("res://monde/batiments.gd")   # (1.67.0) range la texture de feuillage (tableau_textures)
const FRUITS := preload("res://noyau/fruits.gd")          # calendrier des fleurs et des baies (1.26.0)
const CUEILLIES := preload("res://noyau/cueillies.gd")    # (1.41.0) places déjà cueillies (fruits pas encore repoussés)
const SAISONS := preload("res://noyau/saisons.gd")        # (1.46.0) herbe et fougères au fil de l'année
const CLIMAT := preload("res://noyau/climat.gd")          # (1.49.0) biome : flore du sous-bois, densité de l'herbe
const CULTURES := preload("res://noyau/cultures.gd")      # (1.51.0) cultures des champs par région et par saison
const PARCELLE := 110.0                                   # (1.51.0) côté (m) d'une parcelle : une culture chacune
## (1.41.0) Espèces de la strate basse dont on cueille les fruits mûrs.
const CUEILLABLES := ["ronce", "vigne"]

const BLOC := 32.0                                        # côté d'un bloc d'herbe (m)
const PAS := 0.75                                         # écart moyen entre deux places (m)
const GRILLE := 4.0                                       # pas de la grille des hauteurs (m), comme le relief fin
const BUDGET_MS := 2                                      # temps de plantation par image (ms)
const BUDGET_CHARGEMENT_MS := 20                          # pendant l'écran d'attente (joueur gelé)
const ATTENTE_MAX := 15.0                                 # secondes d'attente du relief réel avant de planter quand même
const DENSITES := {SOL_REEL.PRAIRIE: 0.9, SOL_REEL.CHAMP: 0.75, SOL_REEL.FORET: 0.6, SOL_REEL.VERGER: 0.8, SOL_REEL.VIGNE: 0.35, SOL_REEL.LANDE: 0.5,
	SOL_REEL.HUMIDE: 0.85, SOL_REEL.ROSELIERE: 0.9, SOL_REEL.MARECAGE: 0.6, SOL_REEL.SABLE: 0.12, SOL_REEL.ROCHE: 0.45,
	SOL_REEL.VILLE: 0.7, SOL_REEL.EQUIPEMENT: 0.85, SOL_REEL.ACTIVITE: 0.2, SOL_REEL.ROUTE: 0.04, SOL_REEL.CHEMIN: 0.35, SOL_REEL.RAIL: 0.25}   # (1.31.0) friches, fissures   # part des places occupées
enum { TOUFFE, FOUGERE, RONCE, BAIES, CEP, RAISIN, PAMPRES, ROSEAU, JONC, CAILLOU, BOIS }   # formes de plantes (un MultiMesh chacune par bloc) ; BAIES : fleurs ou mûres des buissons ; RAISIN : grappes ou fleurs des ceps ; PAMPRES : haie de feuilles de la vigne (1.27.1) ; ROSEAU, JONC : zones humides (1.28.0) ; CAILLOU : éboulis (1.29.0), algues et coquillages de la laisse de mer ; BOIS : bois flotté (1.29.1)
const NB_FORMES := 11
const BORD_HERBE := 2.0                                   # (1.31.0) largeur (m) des accotements de routes et des haies basses
const LAISSE := 0.05                                       # (1.29.1) part des places de la laisse de mer occupées (algues, coquillages, bois flotté)
const LAISSE_BAS := 0.6                                    # la laisse de mer : entre ces deux altitudes (m), en haut de plage
const LAISSE_HAUT := 2.4
const DUNE_MIN := 3.0                                     # (1.29.0) oyats seulement au-dessus de 3 m : la plage que la mer recouvre reste nue
## Zones humides (1.28.0) : parts [roseau, jonc] (le reste : laîches = touffes) par classe du sol.
const HUMIDES := {SOL_REEL.HUMIDE: [0.1, 0.45], SOL_REEL.ROSELIERE: [0.85, 0.1], SOL_REEL.MARECAGE: [0.15, 0.5]}
## Espèces de la strate basse dont les fleurs ou les fruits suivent le calendrier (noyau/fruits.gd).
const ESPECES_SAISON := ["ronce", "vigne", "genet", "ajonc", "bruyere"]
## Landes (1.27.0) : [espèce, part, hauteur min, max, largeur min, max] des buissons ; le reste : touffes.
const LANDES := [["bruyere", 0.5, 0.25, 0.5, 0.7, 1.2], ["genet", 0.12, 0.8, 1.6, 1.0, 1.6], ["ajonc", 0.1, 0.6, 1.2, 1.0, 1.7]]
const RANG_VIGNE := 3                                     # un rang de vigne toutes les 3 rangées de la grille (≈ 2,25 m)
const ECART_CEPS := 2                                     # un cep tous les 2 points du rang (≈ 1,5 m)
## Sous-bois par flore : parts [touffe, fougère, ronce] à l'ombre et en clairière, couleurs (charte).
## (1.49.0) Une flore par grand climat (noyau/climat.gd, `flore`).
const FLORES := {
	"temperee": {"ombre": [0.15, 0.62, 0.23], "clairiere": [0.65, 0.1, 0.25]},
	"boreale": {"ombre": [0.55, 0.35, 0.1], "clairiere": [0.85, 0.1, 0.05]},          # (1.49.0) taïga : herbes, myrtilles (touffes), peu de ronces
	"mediterraneenne": {"ombre": [0.35, 0.05, 0.6], "clairiere": [0.55, 0.0, 0.45]},  # maquis : buissons (ronces, cistes), pas de fougères
	"tropicale": {"ombre": [0.1, 0.75, 0.15], "clairiere": [0.45, 0.35, 0.2]},         # fougères et larges feuilles partout
	"aride": {"ombre": [0.8, 0.0, 0.2], "clairiere": [0.85, 0.0, 0.15]},               # touffes sèches et quelques buissons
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

var _blocs := {}                                          # Vector2i → {noeud, touffes, complet, cueillables}
var _chantier := {}                                       # bloc en cours ; vide = aucun
var _attente := {}                                        # Vector2i → instant (s) de la 1re demande
var _maillages: Array[ArrayMesh] = []                    # une plante par forme (hauteur 1)
var _materiau: ShaderMaterial                             # matière commune
var _materiau_herbe: ShaderMaterial                       # (1.46.0) touffes d'herbe : couleur de la saison
var _materiau_fougere: ShaderMaterial                     # (1.46.0) fougères : rousses d'octobre à avril
var _a_refaire := false                                   # vrai : tout replanter (relief changé)
var duree_bloc := 0.0                                     # temps de calcul du dernier bloc (ms)
var _saison := {}                                         # couleur des fleurs / fruits de chaque espèce au moment de la plantation (vide : pas encore vue)
var _revue := 0.0                                         # instant (s, horloge du PC) de la dernière revue de la saison


func _ready() -> void:
	_materiau = ShaderMaterial.new()
	_materiau.shader = SHADER
	_materiau_herbe = ShaderMaterial.new()                # même shader, autre couleur de saison
	_materiau_herbe.shader = SHADER
	_materiau_fougere = ShaderMaterial.new()
	_materiau_fougere.shader = SHADER
	var feuillage := BATIMENTS.tableau_textures(["feuillage"])   # (1.67.0) une seule texture pour les trois matières
	for m: ShaderMaterial in [_materiau, _materiau_herbe, _materiau_fougere]:
		m.set_shader_parameter("detail_plante", feuillage)
	_maillages = [_touffe(), _fougere(), _ronce(), FORET.points_sur(Vector3.ZERO, Vector3(0.5, 0.9, 0.5), 20, 0.035, true),
		_cep(), FORET.points_sur(Vector3(0.0, 0.6, 0.0), Vector3(0.75, 0.12, 0.2), 10, 0.05, false), _pampres(), _roseau(), _jonc(),
		FORET.rocher(5, 3, 7, Color.WHITE), _bois()]      # caillou, bois flotté : couleur de l'instance


## Instant du jeu (s depuis 1970, UTC).
func maintenant() -> float:
	return float(temps.call("maintenant")) if temps != null else Time.get_unix_time_from_system()


# Couleur des fleurs ou des fruits de chaque espèce de ESPECES_SAISON au lieu du joueur, maintenant
# (couleurs de la charte, alpha 0 : rien en ce moment).
func _couleurs_saison() -> Dictionary:
	var ll := GEO.lat_lon(cible.position.x, cible.position.z)
	var j := FRUITS.jour_du_lieu(maintenant(), ll.x)
	var d := {}
	for espece: String in ESPECES_SAISON:
		d[espece] = FORET.couleur_saison(espece, j)
	var f := FRUITS.feuillage("vigne", j)                 # feuilles de la vigne : part (alpha) et couleur d'automne
	var feuilles := CHARTE.CEP_FEUILLES.lerp(CHARTE.CEP_AUTOMNE, f.y)
	feuilles.a = f.x if f.x > 0.05 else 0.0               # presque rien : ceps nus
	d["vigne_feuilles"] = feuilles
	var r := FRUITS.feuillage("roseau", j)                # roseaux : pousses vertes au printemps, paille à l'automne et l'hiver
	d["roseau"] = CHARTE.ROSEAU_SEC.lerp(CHARTE.ROSEAU_VERT, r.x).lerp(CHARTE.ROSEAU_SEC, r.y)
	for nom: String in CULTURES.CULTURES:                 # (1.51.0) état des cultures : replanté quand il change
		var e := CULTURES.etat(nom, j)
		d["culture:" + nom] = Color(e.y, e.z, e.w, maxf(e.x, 0.01))   # (sert seulement à voir si ça a changé)
	return d


## Distance (m) jusqu'où pousse l'herbe.
func distance() -> float:
	return distance_voulue if distance_voulue >= 0.0 else PROFIL.valeur("herbe")


## Force du vent (m/s) : les brins ploient plus ou moins.
func regler_vent(vitesse: float) -> void:
	for m: ShaderMaterial in [_materiau, _materiau_herbe, _materiau_fougere]:
		m.set_shader_parameter("vent", clampf(vitesse / 12.0, 0.15, 1.0))


## (1.46.0) Couleur de l'herbe au jour j (charte) : rgb = couleur vers laquelle elle tire (vert vif au
## printemps, paille l'été, vert éteint l'hiver), alpha = de combien (0 à 0,7). Sert aussi au sol de loin.
static func couleur_herbe(j: float, biome: Dictionary = {}) -> Color:
	var h := SAISONS.herbe(j, biome)                             # [tendre, sèche, terne]
	var poids: Array[float] = [h.x * 0.45, h.y * 0.6, h.z * 0.7]   # part de chaque couleur de saison
	var couleurs: Array[Color] = [CHARTE.HERBE_TENDRE, CHARTE.HERBE_SECHE, CHARTE.HERBE_HIVER]
	var total := 0.0
	var vers := Color(0.0, 0.0, 0.0)
	for k: int in 3:
		vers += couleurs[k] * poids[k]                    # moyenne pondérée des couleurs de saison
		total += poids[k]
	if total > 0.001:
		vers = vers / total
	vers.a = minf(total, 0.85 if float(biome.get("aride", 0.0)) > 0.3 else 0.7)                             # part de la couleur de saison
	return vers


## (1.46.0) Saison de l'herbe et des fougères au jour j de l'année du lieu (monde/saisons.gd, une fois par
## seconde) : couleur vers laquelle elles tirent (charte) et de combien. Rien à replanter.
## (1.50.0) Herbe sous la neige : altitude de la neige du climat (m) et neige récente (0-1).
func regler_neige(ligne: float, recente: float) -> void:
	for m: ShaderMaterial in [_materiau, _materiau_herbe, _materiau_fougere]:
		m.set_shader_parameter("neige_ligne", ligne)
		m.set_shader_parameter("neige_recente", recente)
		m.set_shader_parameter("neige_couleur", CHARTE.NEIGE)


func regler_saison(j: float, biome: Dictionary = {}) -> void:
	var c := couleur_herbe(j, biome)                             # couleur de la saison (rgb) et sa part (alpha)
	_materiau_herbe.set_shader_parameter("saison_vers", Color(c.r, c.g, c.b))
	_materiau_herbe.set_shader_parameter("saison_part", c.a)
	_materiau_fougere.set_shader_parameter("saison_vers", CHARTE.FOUGERE_ROUSSE)
	_materiau_fougere.set_shader_parameter("saison_part", (1.0 - SAISONS.fougeres(j, biome)) * 0.85)   # rousses quand elles ne sont pas vertes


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
	for m: ShaderMaterial in [_materiau, _materiau_herbe, _materiau_fougere]:
		m.set_shader_parameter("fin", d)                  # (les trois matières)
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
		var nouvelle := _couleurs_saison()
		var change := false
		for espece: String in nouvelle:
			if _saison.is_empty():
				break
			var a: Color = _saison[espece]
			var b: Color = nouvelle[espece]
			if Vector4(a.r - b.r, a.g - b.g, a.b - b.b, a.a - b.a).length() > 0.03:
				change = true                             # fleurs ouvertes, fruits qui changent de couleur…
		if change:
			_a_refaire = true                             # tout replanter
		if _saison.is_empty() or change:
			_saison = nouvelle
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
		"donnees": [PackedFloat32Array(), PackedFloat32Array(), PackedFloat32Array(), PackedFloat32Array(), PackedFloat32Array(), PackedFloat32Array(), PackedFloat32Array(), PackedFloat32Array(), PackedFloat32Array(), PackedFloat32Array(), PackedFloat32Array()], "complet": true, "duree": 0,
		"saison": _saison_lineaire(),                       # fleurs ou fruits de chaque espèce (couleurs linéaires, alpha 0 : rien)
		"murs": _murs(),                                    # (1.41.0) espèces aux fruits mûrs en ce moment
		"cueillables": [],                                  # (1.41.0) fruits mûrs du bloc : [clé, espèce, position, rayon]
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
	c["donnees"] = [d_touffe, d_fougere, d_ronce, tampons[BAIES], tampons[CEP], tampons[RAISIN], tampons[PAMPRES], tampons[ROSEAU], tampons[JONC], tampons[CAILLOU], tampons[BOIS]]   # (ces huit-là sont ajoutées directement dans le tableau)
	c["duree"] = int(c["duree"]) + Time.get_ticks_usec() - t0
	if i > i_fin:
		_poser()


## Flore d'un lieu (sous-bois) : « temperee » partout pour l'instant (Canéjan) ; le climat réel la choisira.
static func flore(lat: float, lon: float) -> String:
	return String(CLIMAT.biome(lat, lon)["flore"])       # (1.49.0) d'après le climat réel (noyau/climat.gd)


# Une place de la grille fixe : une plante ou rien (ajoutée aux données de sa forme : 12 de position + 4 de couleur).
func _planter(i: int, j: int, dlat: float, dlon: float, d_touffe: PackedFloat32Array, d_fougere: PackedFloat32Array, d_ronce: PackedFloat32Array) -> void:
	var c := _chantier
	var x0: float = c["x0"]
	var z0: float = c["z0"]
	if _cep_ici(i, j, dlat, dlon):
		return                                            # place d'un cep de vigne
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
	if not c.has("herbe_climat"):
		c["herbe_climat"] = float(CLIMAT.biome(lat, lon)["herbe"])   # (1.49.0) densité de l'herbe du climat (bloc)
	var herbe_climat: float = c["herbe_climat"]
	if herbe_climat < 1.0 and FORET.alea(i, j, 34) >= herbe_climat:
		return                                            # désert, steppe, toundra : touffes clairsemées
	var u := lat * GEO.METRES_PAR_DEGRE                   # mètres sur une grille fixe (bruits)
	var v := lon * GEO.METRES_PAR_DEGRE * cos(deg_to_rad(lat))
	var plaque := FORET.bruit(u / 9.0, v / 9.0, 24)       # plaques plus denses et plus hautes, ou rases
	if classe == SOL_REEL.FORET:
		_sous_bois(i, j, lat, lon, u, v, p, tirage, plaque, d_touffe, d_fougere, d_ronce)
		return
	if classe == SOL_REEL.LANDE:
		_lande(i, j, p, tirage, plaque, d_touffe, d_ronce)
		return
	if HUMIDES.has(classe):
		_humide(i, j, classe, u, v, p, tirage, plaque, d_touffe)
		return
	if classe == SOL_REEL.SABLE or classe == SOL_REEL.ROCHE:
		_mineral(i, j, classe, u, v, p, tirage, plaque, d_touffe)
		return
	if classe == SOL_REEL.ROUTE or classe == SOL_REEL.CHEMIN or classe == SOL_REEL.RAIL or classe == SOL_REEL.ACTIVITE:
		_fissures(i, j, classe, u, v, p, tirage, plaque, d_touffe, d_ronce)
		return
	if classe != SOL_REEL.VIGNE:                          # (1.31.0) bords de routes et de parcelles
		var b := FORET.bord(sol_reel, lat, lon, classe, BORD_HERBE)
		if b == 1:
			_accotement(i, j, u, v, p, tirage, d_touffe, d_ronce)
			return
		if b == 2 and (classe == SOL_REEL.CHAMP or classe == SOL_REEL.PRAIRIE):
			_haie(i, j, p, tirage, d_touffe, d_ronce)
			return
	if classe == SOL_REEL.CHAMP and _culture(i, j, lat, lon, u, v, p, tirage, d_ronce):
		return                                            # (1.51.0) parcelle cultivée (ou terre nue entre deux cycles)
	if classe == SOL_REEL.VILLE and FORET.alea(i, j, 33) < 0.07 * smoothstep(0.4, 0.8, FORET.bruit(u / 12.0, v / 12.0, 49)):
		_buisson(i, j, p, d_ronce)                        # (1.31.0) jardins abandonnés : ronces et buissons
		return
	if tirage >= float(DENSITES[classe]) * smoothstep(0.05, 0.4, plaque):
		return
	var h := _hauteur(p.x - x0, p.y - z0)
	if h < 0.3:
		return                                            # pas dans l'eau de mer
	var friche := classe == SOL_REEL.VILLE or classe == SOL_REEL.EQUIPEMENT   # (1.31.0) pelouses et jardins laissés à eux-mêmes : herbes hautes
	var champ := classe == SOL_REEL.CHAMP
	if classe == SOL_REEL.VIGNE and posmod(i, RANG_VIGNE) == 0:
		return                                            # pas d'herbe dans le rang de vigne lui-même
	var taille := lerpf(0.3, 0.9, plaque) * lerpf(0.7, 1.3, FORET.alea(i, j, 25)) * (1.3 if champ else 1.0) * (1.4 if friche else 1.0)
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
			_saisonnier(BAIES, "ronce", base, o, FORET.alea(i, j, 30), i, j)   # fleurs ou mûres, même rythme au vent que sa ronce


# (1.51.0) Une place d'un champ : si sa parcelle (PARCELLE m de côté, toujours la même) porte une culture,
# une plante de cette culture à sa hauteur et à sa couleur du moment (rangs pour le maïs, le tournesol, le
# coton…), et ses fleurs ; vrai. Parcelle en friche : faux (herbes folles comme avant).
func _culture(i: int, j: int, lat: float, lon: float, u: float, v: float, p: Vector2, tirage: float, d_ronce: PackedFloat32Array) -> bool:
	var c := _chantier
	if not c.has("parcelles"):
		c["parcelles"] = {}                               # parcelles déjà tirées dans ce bloc
	var parcelles: Dictionary = c["parcelles"]
	var cellule := Vector2i(floori(u / PARCELLE), floori(v / PARCELLE))
	if not parcelles.has(cellule):
		var nom := CULTURES.choix(lat, lon, CLIMAT.biome(lat, lon), FORET.alea(cellule.x, cellule.y, 61))
		if nom == "":
			parcelles[cellule] = []                       # en friche
		else:
			var jour := FRUITS.jour_du_lieu(maintenant(), lat)
			var e := CULTURES.etat(nom, jour, FORET.alea(cellule.x, cellule.y, 62) * 122.0)   # (cycles des tropiques décalés par parcelle)
			parcelles[cellule] = [nom, e, FORET.alea(cellule.x, cellule.y, 63) * PI]   # culture, état, direction des rangs
	var pc: Array = parcelles[cellule]
	if pc.is_empty():
		return false                                      # friche : herbes folles
	var nom: String = pc[0]
	var e: Vector4 = pc[1]
	var angle: float = pc[2]
	var fiche: Dictionary = CULTURES.CULTURES[nom]
	var hauteur := float(fiche["hauteur"]) * e.x * lerpf(0.85, 1.1, FORET.alea(i, j, 64))
	if hauteur < 0.05 or tirage >= 0.85:
		return true                                       # terre nue (semis à venir) ou trou dans la parcelle
	var rangs := float(fiche["rangs"])
	var pos := p
	if rangs > 0.0:                                       # rangs : la plante est ramenée sur la ligne la plus proche
		var travers := Vector2(-sin(angle), cos(angle))   # perpendiculaire aux rangs (est, sud)
		var d := Vector2(v, -u).dot(travers)              # position à travers les rangs (repère fixe, en mètres)
		pos += travers * (roundf(d / rangs) * rangs - d)
	var x0: float = c["x0"]
	var z0: float = c["z0"]
	if pos.x < x0 or pos.x >= x0 + BLOC or pos.y < z0 or pos.y >= z0 + BLOC:
		return true                                       # ramenée dans un bloc voisin : rien
	var h := _hauteur(pos.x - x0, pos.y - z0)
	if h < 0.3:
		return true                                       # pas dans l'eau
	var couleurs: Array = CHARTE.CULTURES_COULEURS[nom]
	var vert: Color = couleurs[0]
	var mur: Color = couleurs[1]
	var col := vert.lerp(mur, e.y).lerp(CHARTE.CULTURE_SECHE, e.z).srgb_to_linear() * lerpf(0.88, 1.08, FORET.alea(i, j, 65))
	var forme := String(fiche["forme"])
	var large := 0.55 if forme == "tiges" else (0.45 if forme == "mais" else 0.7)
	var base := Basis(Vector3.UP, FORET.alea(i, j, 27) * TAU) * Basis.from_scale(Vector3(large * maxf(hauteur, 0.4), hauteur, large * maxf(hauteur, 0.4)))
	var o := Vector3(pos.x - x0 - BLOC * 0.5, h - 0.03, pos.y - z0 - BLOC * 0.5)
	var phase := FORET.alea(i, j, 30)                     # rythme au vent
	match forme:
		"tiges": _ajouter(JONC, base, o, col, phase)      # blé, riz : touffes de tiges serrées
		"mais": _ajouter(ROSEAU, base, o, col, phase)     # maïs, tournesol, sorgho, canne : hautes tiges à feuilles
		_: d_ronce.append_array(_instance(base, o, col, phase))   # colza, soja, coton : buissons
	if e.w > 0.2:                                         # fleurs (ou capsules du coton) au sommet
		var fl: Color = couleurs[2]
		_ajouter(BAIES, base, o + Vector3(0.0, hauteur * 0.1, 0.0), fl.srgb_to_linear(), phase)
	return true


# Couleurs de saison du chantier, en linéaire (alpha 0 : rien à montrer).
func _saison_lineaire() -> Dictionary:
	var d := {}
	var brutes := _couleurs_saison()
	for espece: String in brutes:
		var c: Color = brutes[espece]
		var a := c.a                                      # (srgb_to_linear garde l'alpha : part des feuilles)
		d[espece] = c.srgb_to_linear() if a > 0.0 else Color(0, 0, 0, 0)
	return d


# Données d'une instance : 12 nombres de position, couleur, rythme au vent.
static func _instance(base: Basis, o: Vector3, couleur: Color, phase: float) -> PackedFloat32Array:
	return PackedFloat32Array([
		base.x.x, base.y.x, base.z.x, o.x,
		base.x.y, base.y.y, base.z.y, o.y,
		base.x.z, base.y.z, base.z.z, o.z,
		couleur.r, couleur.g, couleur.b, phase])


# Sable et roche (1.29.0). Sable : oyats en touffes éparses sur les dunes (au-dessus de DUNE_MIN), plage
# nue en dessous. Roche : éboulis (cailloux de 10 à 50 cm, en coulées) et quelques touffes sèches dans
# les fentes ; les gros blocs sont des rochers de foret.gd.
func _mineral(i: int, j: int, classe: int, u: float, v: float, p: Vector2, tirage: float, plaque: float, d_touffe: PackedFloat32Array) -> void:
	var c := _chantier
	var h := _hauteur(p.x - float(c["x0"]), p.y - float(c["z0"]))
	if h < 0.3:
		return                                            # pas dans la mer
	var o := Vector3(p.x - float(c["x0"]) - BLOC * 0.5, h - 0.04, p.y - float(c["z0"]) - BLOC * 0.5)
	var tourne := Basis(Vector3.UP, FORET.alea(i, j, 27) * TAU)
	var nuance := lerpf(0.85, 1.1, FORET.alea(i, j, 29))
	var phase := FORET.alea(i, j, 30)
	if classe == SOL_REEL.SABLE:
		if h < DUNE_MIN:
			_laisse(i, j, u, v, h, o, tourne, phase)      # plage : nue, sauf la laisse de mer en haut
			return
		if tirage >= float(DENSITES[classe]) * smoothstep(0.4, 0.75, plaque):
			return                                        # sable nu entre les bouquets d'oyats
		var haut := lerpf(0.5, 1.0, FORET.alea(i, j, 25))
		var large := haut * lerpf(0.7, 1.0, FORET.alea(i, j, 26))   # touffe dressée, peu étalée
		var co := CHARTE.OYAT.lerp(CHARTE.HERBE_SECHE, 0.35 * FORET.bruit(u / 13.0, v / 13.0, 44)).srgb_to_linear() * nuance
		d_touffe.append_array(_instance(tourne * Basis.from_scale(Vector3(large, haut, large)), o, co, phase))
		return
	var coulee := smoothstep(0.3, 0.7, FORET.bruit(u / 20.0, v / 20.0, 45))   # éboulis en coulées
	if tirage < float(DENSITES[classe]) * coulee:         # caillou
		var s := lerpf(0.1, 0.5, pow(FORET.alea(i, j, 25), 2.0))
		var base := tourne * Basis.from_scale(Vector3(s * lerpf(0.8, 1.3, FORET.alea(i, j, 26)), s * 0.7, s))
		var cc := CHARTE.ROCHER.srgb_to_linear() * nuance
		_ajouter(CAILLOU, base, o, cc, phase)
	elif tirage > 0.82 and plaque > 0.5:                  # touffe sèche dans une fente
		var haut := lerpf(0.3, 0.6, FORET.alea(i, j, 25))
		var co := CHARTE.HERBE_SECHE.lerp(CHARTE.HERBE_PRAIRIE, 0.4).srgb_to_linear() * nuance
		d_touffe.append_array(_instance(tourne * Basis.from_scale(Vector3(haut, haut, haut)), o, co, phase))


# (1.31.0) Herbes dans les fissures : routes et zones d'activité abandonnées (plaques où le goudron a cédé),
# chemins (herbe drue), voies ferrées (herbes sèches du ballast). Quelques ronces dans les zones d'activité.
func _fissures(i: int, j: int, classe: int, u: float, v: float, p: Vector2, tirage: float, plaque: float,
		d_touffe: PackedFloat32Array, d_ronce: PackedFloat32Array) -> void:
	var c := _chantier
	var fendu := smoothstep(0.35, 0.8, FORET.bruit(u / 15.0, v / 15.0, 48))   # goudron fendu par endroits
	var chance := float(DENSITES[classe]) * (0.3 + 1.7 * fendu) if classe != SOL_REEL.CHEMIN else float(DENSITES[classe]) * smoothstep(0.05, 0.4, plaque)
	if tirage >= chance:
		return
	var h := _hauteur(p.x - float(c["x0"]), p.y - float(c["z0"]))
	if h < 0.3:
		return
	var o := Vector3(p.x - float(c["x0"]) - BLOC * 0.5, h - 0.02, p.y - float(c["z0"]) - BLOC * 0.5)
	var phase := FORET.alea(i, j, 30)
	if classe == SOL_REEL.ACTIVITE and FORET.alea(i, j, 31) < 0.08 * fendu:
		_buisson(i, j, p, d_ronce)                        # ronces sur les parkings et les cours d'usine
		return
	var taille := lerpf(0.2, 0.6, FORET.alea(i, j, 25)) * (1.3 if classe == SOL_REEL.CHEMIN else 1.0)
	var base := Basis(Vector3.UP, FORET.alea(i, j, 27) * TAU) * Basis.from_scale(Vector3(taille * 1.2, taille, taille * 1.2))
	var teinte: Color = CHARTE.HERBE_SECHE if classe == SOL_REEL.RAIL else (CHARTE.HERBE_PRAIRIE if classe == SOL_REEL.CHEMIN else CHARTE.HERBE_FISSURE)
	d_touffe.append_array(_instance(base, o, teinte.srgb_to_linear() * lerpf(0.85, 1.1, FORET.alea(i, j, 29)), phase))


# (1.31.0) Accotement : bande d'herbes hautes le long des routes, jamais fauchée, avec des ronces.
func _accotement(i: int, j: int, u: float, v: float, p: Vector2, tirage: float, d_touffe: PackedFloat32Array, d_ronce: PackedFloat32Array) -> void:
	var c := _chantier
	if tirage >= 0.85:
		return
	if FORET.alea(i, j, 33) < 0.04:
		_buisson(i, j, p, d_ronce)                        # ronce du talus
		return
	var h := _hauteur(p.x - float(c["x0"]), p.y - float(c["z0"]))
	if h < 0.3:
		return
	var o := Vector3(p.x - float(c["x0"]) - BLOC * 0.5, h - 0.03, p.y - float(c["z0"]) - BLOC * 0.5)
	var taille := lerpf(0.6, 1.3, FORET.alea(i, j, 25))
	var base := Basis(Vector3.UP, FORET.alea(i, j, 27) * TAU) * Basis.from_scale(Vector3(taille * 1.2, taille, taille * 1.2))
	var teinte := CHARTE.HERBE_PRAIRIE.lerp(CHARTE.HERBE_SECHE, 0.6 * FORET.bruit(u / 23.0, v / 23.0, 28))
	d_touffe.append_array(_instance(base, o, teinte.srgb_to_linear() * lerpf(0.85, 1.1, FORET.alea(i, j, 29)), FORET.alea(i, j, 30)))


# (1.31.0) Haie basse du bocage, entre deux parcelles : buissons serrés (1 à 2,5 m), ronces, herbes hautes.
func _haie(i: int, j: int, p: Vector2, tirage: float, d_touffe: PackedFloat32Array, d_ronce: PackedFloat32Array) -> void:
	var c := _chantier
	var h := _hauteur(p.x - float(c["x0"]), p.y - float(c["z0"]))
	if h < 0.3:
		return
	var o := Vector3(p.x - float(c["x0"]) - BLOC * 0.5, h - 0.05, p.y - float(c["z0"]) - BLOC * 0.5)
	var t := FORET.alea(i, j, 33)
	var phase := FORET.alea(i, j, 30)
	if t < 0.2:                                           # buisson de la haie (aubépine, noisetier, prunellier…)
		var haut := lerpf(1.0, 2.5, FORET.alea(i, j, 25))
		var large := lerpf(1.4, 2.6, FORET.alea(i, j, 26))
		var base := Basis(Vector3.UP, FORET.alea(i, j, 27) * TAU) * Basis.from_scale(Vector3(large, haut, large))
		d_ronce.append_array(_instance(base, o, CHARTE.HAIE.srgb_to_linear() * lerpf(0.8, 1.15, FORET.alea(i, j, 29)), phase))
	elif t < 0.27:
		_buisson(i, j, p, d_ronce)                        # ronces au pied de la haie
	elif tirage < 0.8:
		var taille := lerpf(0.6, 1.2, FORET.alea(i, j, 25))   # herbes hautes au pied
		var base2 := Basis(Vector3.UP, FORET.alea(i, j, 27) * TAU) * Basis.from_scale(Vector3(taille * 1.2, taille, taille * 1.2))
		d_touffe.append_array(_instance(base2, o, CHARTE.HERBE_PRAIRIE.srgb_to_linear() * lerpf(0.85, 1.1, FORET.alea(i, j, 29)), phase))


# (1.31.0) Une ronce (avec fleurs ou mûres de saison) ou, une fois sur trois, un buisson de friche.
func _buisson(i: int, j: int, p: Vector2, d_ronce: PackedFloat32Array) -> void:
	var c := _chantier
	var h := _hauteur(p.x - float(c["x0"]), p.y - float(c["z0"]))
	if h < 0.3:
		return
	var o := Vector3(p.x - float(c["x0"]) - BLOC * 0.5, h - 0.05, p.y - float(c["z0"]) - BLOC * 0.5)
	var phase := FORET.alea(i, j, 30)
	var ronce := FORET.alea(i, j, 34) < 0.67
	var haut := lerpf(0.5, 1.0, FORET.alea(i, j, 25)) if ronce else lerpf(0.8, 1.8, FORET.alea(i, j, 25))
	var large := lerpf(1.2, 2.4, FORET.alea(i, j, 26))
	var base := Basis(Vector3.UP, FORET.alea(i, j, 27) * TAU) * Basis.from_scale(Vector3(large, haut, large))
	var teinte: Color = CHARTE.SOUS_BOIS_RONCE if ronce else CHARTE.BUISSON
	d_ronce.append_array(_instance(base, o, teinte.srgb_to_linear() * lerpf(0.8, 1.1, FORET.alea(i, j, 29)), phase))
	if ronce:
		_saisonnier(BAIES, "ronce", base, o, phase, i, j)   # fleurs ou mûres


# Laisse de mer (1.29.1, demande de Thierry : discrète) : en haut de plage (LAISSE_BAS à LAISSE_HAUT m),
# par tronçons (bruit de 25 m) : algues sèches (galettes sombres), coquillages (points blancs), bois flotté.
func _laisse(i: int, j: int, u: float, v: float, h: float, o: Vector3, tourne: Basis, phase: float) -> void:
	var bande := smoothstep(LAISSE_BAS, LAISSE_BAS + 0.4, h) * (1.0 - smoothstep(LAISSE_HAUT - 0.6, LAISSE_HAUT, h))
	bande *= smoothstep(0.3, 0.6, FORET.bruit(u / 25.0, v / 25.0, 46))   # tronçons de laisse, plage propre entre eux
	if FORET.alea(i, j, 47) >= LAISSE * bande:
		return
	var t := FORET.alea(i, j, 31)                         # quoi
	var bas := o + Vector3(0.0, 0.03, 0.0)                # (posé sur le sable)
	if t < 0.6:                                           # paquet d'algues : galette sombre, très plate
		var s := lerpf(0.3, 0.8, FORET.alea(i, j, 25))
		_ajouter(CAILLOU, tourne * Basis.from_scale(Vector3(s, 0.035, s * lerpf(0.5, 0.9, FORET.alea(i, j, 26)))), bas, CHARTE.ALGUES.srgb_to_linear(), phase)
	elif t < 0.9:                                         # coquillage : petit point clair
		var s := lerpf(0.04, 0.08, FORET.alea(i, j, 25))
		_ajouter(CAILLOU, tourne * Basis.from_scale(Vector3(s, s * 0.5, s)), bas, CHARTE.COQUILLAGE.srgb_to_linear(), phase)
	else:                                                 # bois flotté : branche grise, 0,6 à 2,5 m
		var l := lerpf(0.6, 2.5, pow(FORET.alea(i, j, 25), 2.0))
		var e := lerpf(0.6, 1.4, FORET.alea(i, j, 26))    # plus ou moins épais
		_ajouter(BOIS, tourne * Basis.from_scale(Vector3(l, e, e)), bas, CHARTE.BOIS_FLOTTE.srgb_to_linear(), phase)


# Bois flotté (1.29.1) : branche couchée le long de x (longueur 1, épaisseur 8 cm) avec un moignon.
func _bois() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_pave(st, Vector3(-0.5, 0.0, -0.04), Vector3(0.5, 0.07, 0.04), Color.WHITE)   # la branche
	_pave(st, Vector3(0.15, 0.0, 0.03), Vector3(0.22, 0.05, 0.2), Color(0.9, 0.9, 0.9))   # moignon d'une branche cassée
	return st.commit()


# Zone humide (1.28.0) : roseaux (en massifs : bruit de 14 m), joncs et laîches ; roselière surtout des
# roseaux, prairie humide surtout joncs et laîches, marécage sous les saules et les aulnes (foret.gd).
func _humide(i: int, j: int, classe: int, u: float, v: float, p: Vector2, tirage: float, plaque: float, d_touffe: PackedFloat32Array) -> void:
	var c := _chantier
	if tirage >= float(DENSITES[classe]) * smoothstep(0.0, 0.35, plaque):
		return                                            # trous : eau libre, vase
	var h := _hauteur(p.x - float(c["x0"]), p.y - float(c["z0"]))
	if h < 0.3:
		return                                            # pas dans la mer
	var parts: Array = HUMIDES[classe]
	var massif := smoothstep(0.35, 0.65, FORET.bruit(u / 14.0, v / 14.0, 41))   # les roseaux poussent en massifs serrés
	var p_roseau := clampf(float(parts[0]) * lerpf(0.3, 1.8, massif), 0.0, 0.95)
	var t := FORET.alea(i, j, 31)                         # quelle plante
	var phase := FORET.alea(i, j, 30)
	var nuance := lerpf(0.85, 1.1, FORET.alea(i, j, 29))
	var o := Vector3(p.x - float(c["x0"]) - BLOC * 0.5, h - 0.05, p.y - float(c["z0"]) - BLOC * 0.5)
	var tourne := Basis(Vector3.UP, FORET.alea(i, j, 27) * TAU)
	if t < p_roseau:                                      # roseau : touffe de tiges de 1,5 à 2,8 m, couleur de la saison
		var haut := lerpf(1.5, 2.8, FORET.alea(i, j, 25)) * lerpf(0.8, 1.1, plaque)
		var large := lerpf(0.8, 1.3, FORET.alea(i, j, 26))
		var saison: Dictionary = c["saison"]
		var r: Color = saison["roseau"]
		_ajouter(ROSEAU, tourne * Basis.from_scale(Vector3(large, haut, large)), o, Color(r.r * nuance, r.g * nuance, r.b * nuance), phase)
	elif t < p_roseau + float(parts[1]) * (1.0 - p_roseau):   # jonc : touffe dense et droite, vert sombre toute l'année
		var haut := lerpf(0.5, 1.0, FORET.alea(i, j, 25))
		var large := haut * lerpf(0.8, 1.2, FORET.alea(i, j, 26))
		var cj := CHARTE.JONC.srgb_to_linear() * nuance
		_ajouter(JONC, tourne * Basis.from_scale(Vector3(large, haut, large)), o, cj, phase)
	else:                                                 # laîche (carex) : touffe d'herbe glauque, jaunie par plaques
		var haut := lerpf(0.5, 0.9, FORET.alea(i, j, 25))
		var large := haut * lerpf(1.2, 1.7, FORET.alea(i, j, 26))
		var cl := CHARTE.LAICHE.lerp(CHARTE.HERBE_SECHE, 0.25 * FORET.bruit(u / 19.0, v / 19.0, 42)).srgb_to_linear() * nuance
		var base := tourne * Basis.from_scale(Vector3(large, haut, large))
		d_touffe.append_array(_instance(base, o, cl, phase))


# Ajoute une instance au tableau du chantier pour les formes BAIES, CEP, RAISIN, PAMPRES, ROSEAU, JONC, CAILLOU (les autres passent par
# les tableaux de _avancer, remis dans le chantier à la fin).
func _ajouter(forme: int, base: Basis, o: Vector3, couleur: Color, phase: float) -> void:
	var tampons: Array = _chantier["donnees"]
	var t: PackedFloat32Array = tampons[forme]           # (copie : remise en place après l'ajout)
	t.append_array(_instance(base, o, couleur, phase))
	tampons[forme] = t


# Fleurs ou fruits d'une espèce sur sa plante (même place, même taille), s'il y en a en ce moment.
# (1.41.0) i, j : place de la plante sur la grille ; pas de fruits si on vient de les cueillir ; mûrs : notés
# parmi les fruits à cueillir du bloc.
func _saisonnier(forme: int, espece: String, base: Basis, o: Vector3, phase: float, i := 0, j := 0) -> void:
	var saison: Dictionary = _chantier["saison"]
	var c: Color = saison[espece]
	if c.a <= 0.0:
		return                                            # rien en ce moment
	if CUEILLABLES.has(espece):
		var cle := CUEILLIES.cle("h", i, j)               # place de cette plante
		var murs: Dictionary = _chantier["murs"]
		if bool(murs.get(espece, false)):
			if CUEILLIES.cueillie(cle, maintenant()):
				return                                    # déjà cueillie : fruits pas encore repoussés
			var centre := Vector3(float(_chantier["x0"]) + BLOC * 0.5, 0.0, float(_chantier["z0"]) + BLOC * 0.5)
			(_chantier["cueillables"] as Array).append([cle, espece, centre + o, maxf(0.4, base.x.length() * 0.5)])   # rayon du buisson
	_ajouter(forme, base, o, c, phase)


# (1.41.0) Espèces de CUEILLABLES dont les fruits sont mûrs au lieu du joueur, maintenant.
func _murs() -> Dictionary:
	var ll := GEO.lat_lon(cible.position.x, cible.position.z)
	var jour := FRUITS.jour_du_lieu(maintenant(), ll.x)
	var d := {}
	for espece: String in CUEILLABLES:
		d[espece] = CUEILLIES.murs(espece, jour)
	return d


## (1.41.0) Fruits mûrs à cueillir à moins de « portee » m du point p (bord du buisson) :
## liste de [clé, espèce, position, rayon], sans ceux qu'on vient de cueillir.
func cueillables_pres(p: Vector3, portee: float) -> Array:
	var liste := []
	var instant := maintenant()
	var centre := Vector2i(floori(p.x / BLOC), floori(p.z / BLOC))
	for dz in range(-1, 2):
		for dx in range(-1, 2):
			var cle := centre + Vector2i(dx, dz)
			if not _blocs.has(cle):
				continue
			for f: Array in _blocs[cle]["cueillables"]:
				var q: Vector3 = f[2]
				var rayon: float = f[3]
				if Vector2(q.x - p.x, q.z - p.z).length() - rayon > portee or absf(q.y - p.y) > 2.5:
					continue                              # trop loin
				if CUEILLIES.cueillie(str(f[0]), instant):
					continue                              # déjà cueilli
				liste.append(f)
	return liste


## (1.41.0) Replante le bloc qui contient ce point (fruits cueillis ou repoussés).
func replanter_pres(p: Vector3) -> void:
	var cle := Vector2i(floori(p.x / BLOC), floori(p.z / BLOC))
	if _blocs.has(cle):
		_blocs[cle]["complet"] = false                    # replanté quand son tour revient (quelques images)


# Vigne (1.27.0) : rangs de ceps est-ouest sur la grille fixe (sans décalage : rangs droits), de l'herbe
# rare entre les rangs (_planter s'en charge). Vrai si la place est un cep (planté ou disparu).
func _cep_ici(i: int, j: int, dlat: float, dlon: float) -> bool:
	if posmod(i, RANG_VIGNE) != 0 or posmod(j, ECART_CEPS) != 0:
		return false                                      # pas sur un rang
	var c := _chantier
	var x0: float = c["x0"]
	var z0: float = c["z0"]
	var lat := (i + 0.5) * dlat                           # place exacte (rangs alignés)
	var lon := (j + 0.5) * dlon
	var p := GEO.xz(lat, lon)
	if p.x < x0 or p.x >= x0 + BLOC or p.y < z0 or p.y >= z0 + BLOC:
		return false                                      # place d'un bloc voisin (testée là-bas)
	if int(sol_reel.classe(lat, lon)) != SOL_REEL.VIGNE:
		return false
	if FORET.alea(i, j, 33) >= 0.88:
		return true                                       # cep mort, disparu (vigne abandonnée)
	var h := _hauteur(p.x - x0, p.y - z0)
	var taille := lerpf(0.9, 1.1, FORET.alea(i, j, 34))   # (peu d'écart : la haie du rang reste d'un seul tenant)
	var base := Basis.from_scale(Vector3(lerpf(0.95, 1.1, FORET.alea(i, j, 35)), taille, 1.0))   # rangs : pas de rotation (largeur ≥ 0,95 : le fil reste continu)
	var o := Vector3(p.x - x0 - BLOC * 0.5, h - 0.03, p.y - z0 - BLOC * 0.5)
	var nuance := lerpf(0.85, 1.1, FORET.alea(i, j, 29))
	var phase := FORET.alea(i, j, 30)
	_ajouter(CEP, base, o, Color(nuance, nuance, nuance), phase)   # bois toute l'année (couleurs dans le maillage : bois, fil)
	var saison: Dictionary = _chantier["saison"]
	var feuilles: Color = saison["vigne_feuilles"]
	if feuilles.a > 0.0:                                  # feuilles de la saison (nu en hiver)
		var k := feuilles.a                               # part des feuilles : les pampres poussent depuis le cordon
		var base_f := Basis.from_scale(Vector3(1.0, lerpf(0.3, 1.0, k), lerpf(0.5, 1.0, k)))   # (longueur et hauteur communes : le rang reste continu)
		var o_f := o + Vector3(0.0, 0.55 * taille, 0.0)   # pied des pampres = hauteur du cordon
		var teinte := lerpf(0.96, 1.04, FORET.alea(i, j, 36))   # nuance faible : pas de damier le long du rang
		_ajouter(PAMPRES, base_f, o_f, Color(feuilles.r * teinte, feuilles.g * teinte, feuilles.b * teinte), phase)
		_saisonnier(RAISIN, "vigne", base, o, phase, i, j)   # grappes (ou fleurs) de la saison, sous les feuilles
	return true


# Lande (1.27.0) : bruyère rase, genêts et ajoncs hauts, en buissons (forme de la ronce), fleuris à leur
# saison ; touffes d'herbe entre eux.
func _lande(i: int, j: int, p: Vector2, tirage: float, plaque: float, d_touffe: PackedFloat32Array, d_ronce: PackedFloat32Array) -> void:
	var c := _chantier
	if tirage >= float(DENSITES[SOL_REEL.LANDE]) * smoothstep(0.05, 0.45, plaque):
		return
	var h := _hauteur(p.x - float(c["x0"]), p.y - float(c["z0"]))
	if h < 0.3:
		return
	var o := Vector3(p.x - float(c["x0"]) - BLOC * 0.5, h - 0.05, p.y - float(c["z0"]) - BLOC * 0.5)
	var t := FORET.alea(i, j, 31)
	var nuance := lerpf(0.8, 1.1, FORET.alea(i, j, 29))
	var phase := FORET.alea(i, j, 30)
	var cumul := 0.0
	for l: Array in LANDES:
		cumul += float(l[1])
		if t < cumul:
			var espece: String = l[0]
			var haut := lerpf(float(l[2]), float(l[3]), FORET.alea(i, j, 25))
			var large := lerpf(float(l[4]), float(l[5]), FORET.alea(i, j, 26))
			var base := Basis(Vector3.UP, FORET.alea(i, j, 27) * TAU) * Basis.from_scale(Vector3(large, haut, large))
			var teinte: Color = CHARTE.LANDE_BRUYERE if espece == "bruyere" else (CHARTE.LANDE_GENET if espece == "genet" else CHARTE.LANDE_AJONC)
			d_ronce.append_array(_instance(base, o, teinte.srgb_to_linear() * nuance, phase))   # buisson (tableau reçu : partagé)
			_saisonnier(BAIES, espece, base, o, phase)    # fleurs de la saison
			return
	var taille := lerpf(0.3, 0.7, plaque) * lerpf(0.7, 1.2, FORET.alea(i, j, 25))   # herbes de lande, rases
	var base2 := Basis(Vector3.UP, FORET.alea(i, j, 27) * TAU) * Basis.from_scale(Vector3(taille * 1.3, taille, taille * 1.3))
	d_touffe.append_array(_instance(base2, o, CHARTE.HERBE_SECHE.lerp(CHARTE.HERBE_PRAIRIE, 0.4).srgb_to_linear() * nuance, phase))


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
		mi.material_override = _materiau_herbe if forme == TOUFFE else (_materiau_fougere if forme == FOUGERE else _materiau)   # (1.46.0) herbe et fougères suivent la saison
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF   # l'herbe ne fait pas d'ombre (coûteux)
		noeud.add_child(mi)
	if _blocs.has(cle):
		(_blocs[cle]["noeud"] as Node).queue_free()
	add_child(noeud)
	_blocs[cle] = {"noeud": noeud, "touffes": total, "complet": bool(c["complet"]), "cueillables": c["cueillables"]}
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


# Cep de vigne (1.27.1) : bois seul, vu toute l'année : tronc court un peu tordu (0,55 m), cordon taillé
# le long du rang (est-ouest) et fil de palissage à 0,95 m ; couleurs dans le maillage, nuance de l'instance.
func _cep() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var bois := CHARTE.CEP_BOIS.srgb_to_linear()
	var fil := CHARTE.CEP_FIL.srgb_to_linear()
	for k in 4:                                           # tronc : 4 faces, un peu penché
		var a0 := TAU * k / 4.0
		var a1 := TAU * (k + 1) / 4.0
		var b0 := Vector3(cos(a0) * 0.05, 0.0, sin(a0) * 0.05)
		var b1 := Vector3(cos(a1) * 0.05, 0.0, sin(a1) * 0.05)
		var h0 := Vector3(cos(a0) * 0.04 + 0.04, 0.58, sin(a0) * 0.04)
		var h1 := Vector3(cos(a1) * 0.04 + 0.04, 0.58, sin(a1) * 0.04)
		for q: Vector3 in [b0, b1, h0, b1, h1, h0]:
			st.set_normal((q - Vector3(0.0, q.y, 0.0)).normalized())
			st.set_color(bois)
			st.add_vertex(q)
	_pave(st, Vector3(-0.5, 0.54, -0.025), Vector3(0.55, 0.59, 0.025), bois)   # cordon : bras taillé le long du rang
	for x: float in [-0.4, -0.1, 0.2, 0.45]:              # coursons : bouts de sarments taillés, dressés sur le cordon
		_pave(st, Vector3(x - 0.015, 0.59, -0.015), Vector3(x + 0.015, 0.72, 0.015), bois)
	_pave(st, Vector3(-0.78, 0.94, -0.012), Vector3(0.78, 0.965, 0.012), fil)   # fil de palissage (bout à bout d'un cep à l'autre)
	return st.commit()


# Pampres (1.27.1) : haie de feuilles le long du rang, de 0,15 m sous le cordon à 1 m au-dessus, plus longue
# que l'écart des ceps (1,5 m) pour que le rang soit continu ; coupe à 6 côtés, plus large au milieu.
# Couleur blanche : la couleur de la saison (vert, puis jaune-roux en automne) vient de l'instance.
func _pampres() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var demi := 0.85                                      # demi-longueur le long du rang (m)
	var coupe: Array[Vector2] = [Vector2(-0.1, -0.15), Vector2(0.1, -0.15), Vector2(0.2, 0.45),
		Vector2(0.1, 1.0), Vector2(-0.1, 1.0), Vector2(-0.2, 0.45)]   # (z, y) de la coupe, tour complet : haie étroite et haute (palissée)
	var milieu := Vector3(0.0, 0.45, 0.0)                 # pour orienter les faces vers l'extérieur
	for k in coupe.size():
		var a := coupe[k]
		var b := coupe[(k + 1) % coupe.size()]
		var p0 := Vector3(-demi, a.y, a.x)                # face longue entre deux arêtes de la coupe
		var p1 := Vector3(demi, a.y, a.x)
		var p2 := Vector3(demi, b.y, b.x)
		var p3 := Vector3(-demi, b.y, b.x)
		var n := Vector3(0.0, (a.y + b.y) * 0.5 - milieu.y, (a.x + b.x) * 0.5).normalized()
		_quad(st, p0, p1, p2, p3, n, Color.WHITE)
	for cote: float in [-demi, demi]:                     # bouts de la haie (fermés : rang vu de face)
		var n := Vector3(signf(cote), 0.0, 0.0)
		for k in range(1, coupe.size() - 1):              # éventail depuis le 1er point de la coupe
			var a := Vector3(cote, coupe[0].y, coupe[0].x)
			var b := Vector3(cote, coupe[k].y, coupe[k].x)
			var c := Vector3(cote, coupe[k + 1].y, coupe[k + 1].x)
			_tri(st, a, b, c, n, Color.WHITE)
	return st.commit()


# Un triangle, émis dans le sens où Godot voit sa face avant du côté de la normale n.
static func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, n: Vector3, couleur: Color) -> void:
	var ordre: Array[Vector3] = [a, b, c]
	if (b - a).cross(c - a).dot(n) > 0.0:
		ordre = [a, c, b]                                 # (Godot : face avant = sens horaire vu de devant)
	for q: Vector3 in ordre:
		st.set_normal(n)
		st.set_color(couleur)
		st.add_vertex(q)


# Un quadrilatère p0 p1 p2 p3 (dans l'ordre du tour) tourné vers n.
static func _quad(st: SurfaceTool, p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3, n: Vector3, couleur: Color) -> void:
	_tri(st, p0, p1, p2, n, couleur)
	_tri(st, p0, p2, p3, n, couleur)


# Un pavé droit de a (coin bas) à b (coin haut), six faces.
static func _pave(st: SurfaceTool, a: Vector3, b: Vector3, couleur: Color) -> void:
	for axe in 3:
		for cote: float in [0.0, 1.0]:
			var n := Vector3.ZERO
			n[axe] = 1.0 if cote > 0.5 else -1.0          # normale de la face
			var u := (axe + 1) % 3                        # les deux autres axes
			var v := (axe + 2) % 3
			var coins: Array[Vector3] = []
			for q: Vector2 in [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]:
				var p := Vector3.ZERO
				p[axe] = b[axe] if cote > 0.5 else a[axe]
				p[u] = lerpf(a[u], b[u], q.x)
				p[v] = lerpf(a[v], b[v], q.y)
				coins.append(p)
			_quad(st, coins[0], coins[1], coins[2], coins[3], n, couleur)


# Roseau (1.28.0) : 7 tiges presque droites (hauteur 1), chacune avec une feuille en ruban au milieu et
# un plumeau (panicule) brun au sommet ; couleur de la saison dans l'instance, clarté dans les sommets.
func _roseau() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in 7:
		var a := TAU * k / 7.0 + 0.4 * FORET.alea(k, 0, 43)   # direction de la tige
		var dehors := Vector3(cos(a), 0.0, sin(a))
		var travers := Vector3(-sin(a), 0.0, cos(a))
		var haut := 0.8 + 0.2 * FORET.alea(k, 1, 43)       # tiges inégales
		var pied := dehors * 0.06
		var tete := dehors * 0.16 + Vector3(0.0, haut, 0.0)
		var e := 0.012                                    # demi-largeur de la tige
		_ruban(st, pied - travers * e, pied + travers * e, tete + travers * e * 0.5, tete - travers * e * 0.5, 0.55, 0.95)
		var milieu := pied.lerp(tete, 0.45)               # feuille en ruban qui part de la tige et retombe
		var bout := milieu + dehors * 0.28 + Vector3(0.0, 0.08, 0.0)
		_ruban(st, milieu, milieu + Vector3(0.0, 0.03, 0.0), bout, bout, 0.7, 1.0)
		var p0 := tete - Vector3(0.0, 0.14, 0.0)          # plumeau : losange brun, plus large au milieu
		var pm := tete - Vector3(0.0, 0.07, 0.0)
		var p1 := tete + dehors * 0.03 + Vector3(0.0, 0.02, 0.0)
		for q: Array in [[p0, 0.45], [pm + travers * 0.04, 0.4], [p1, 0.5], [p0, 0.45], [p1, 0.5], [pm - travers * 0.04, 0.4]]:
			st.set_normal(Vector3.UP)
			var clarte: float = q[1]
			st.set_color(Color(clarte, clarte * 0.85, clarte * 0.75))   # (brun : plus sombre que la tige, tirant sur le roux)
			st.add_vertex(q[0] as Vector3)
	return st.commit()


# Jonc (1.28.0) : touffe dense de 14 tiges fines et droites, un peu évasée (hauteur 1).
func _jonc() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in 14:
		var a := TAU * k / 14.0 * 3.0 + 0.3 * FORET.alea(k, 2, 43)   # (3 tours : tiges mêlées)
		var dehors := Vector3(cos(a), 0.0, sin(a))
		var travers := Vector3(-sin(a), 0.0, cos(a))
		var ecart := 0.04 + 0.08 * FORET.alea(k, 3, 43)    # pied plus ou moins loin du centre
		var haut := 0.7 + 0.3 * FORET.alea(k, 4, 43)
		var pied := dehors * ecart
		var tete := dehors * (ecart + 0.12 * haut) + Vector3(0.0, haut, 0.0)
		_ruban(st, pied - travers * 0.022, pied + travers * 0.022, tete, tete, 0.5, 1.0)   # (assez large pour se voir à 20 m)
	return st.commit()


# Un ruban (deux triangles) a b c d, clarté du pied (a, b) à la tête (c, d), normale vers le haut.
static func _ruban(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, clarte_pied: float, clarte_tete: float) -> void:
	for q: Array in [[a, clarte_pied], [b, clarte_pied], [c, clarte_tete], [a, clarte_pied], [c, clarte_tete], [d, clarte_tete]]:
		st.set_normal(Vector3.UP)
		var clarte: float = q[1]
		st.set_color(Color(clarte, clarte, clarte))
		st.add_vertex(q[0] as Vector3)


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


## (1.67.0) Règle la texture de feuillage des plantes : force 0 à 1 (0 = sans), distance de disparition (m).
func regler_textures(force: float, distance_m: float) -> void:
	for m: ShaderMaterial in [_materiau, _materiau_herbe, _materiau_fougere]:
		m.set_shader_parameter("detail_force", force)
		m.set_shader_parameter("detail_fin", distance_m)
