# Terrain du monde réel, chargé par morceaux de 256 m autour du joueur.
# Plus fin près du joueur (4 m entre deux points), plus grossier au loin (8 m puis 16 m),
# et une grande nappe de 24 km à 250 m entre deux points pour l'horizon.
# Chaque morceau attend que ses tuiles d'altitude réelles soient arrivées (ou aient échoué).
# Le travail est réparti sur plusieurs images (6 ms par image au plus) pour ne pas figer le jeu.
# Rivières et lacs (d'après OpenStreetMap, occupation.gd) : le lit est creusé de 2 m, les berges
# de 0,8 m, et une surface d'eau plate est posée dedans. Un morceau construit avant l'arrivée
# de ces données est reconstruit quand elles arrivent.
extends Node3D

const RELIEF := preload("res://scripts/relief.gd")
const TERRAIN_REEL := preload("res://scripts/terrain_reel.gd")
const TAILLE := 256.0           # côté d'un morceau, en mètres
const RAYON := 8                # morceaux chargés jusqu'à 8 morceaux du joueur (environ 2 km)
const RAYON_ARBRES := 3         # arbres plantés jusqu'à 3 morceaux (environ 900 m)
const ZOOM_PROCHE := 13         # tuiles d'environ 12 m par point
const ZOOM_LOIN := 10           # tuiles d'environ 100 m par point (horizon)
const POINTS_LOIN := 97         # points par côté de la nappe lointaine
const PAS_LOIN := 250.0         # mètres entre deux points de la nappe lointaine
const RAYON_TROU := 2000.0      # la nappe lointaine ne se dessine pas sous les morceaux proches
const OCC := preload("res://scripts/occupation.gd")   # numéros des sols (EAU)
const EAU_DOUCE := preload("res://shaders/eau_douce.gdshader")
const BATIMENTS := preload("res://scripts/batiments.gd")   # murs et toits d'après OpenStreetMap
const LAMPADAIRES := preload("res://scripts/lampadaires.gd")   # lampadaires le long des rues
const MOBILIER := preload("res://scripts/mobilier.gd")   # voitures garées, bancs, poteaux, panneaux…
const TROUPEAUX := preload("res://scripts/troupeaux.gd")   # vaches, moutons, chevaux dans les prés
const PROFONDEUR_LIT := 2.0     # le lit d'une rivière ou d'un lac est creusé de 2 m
const PROFONDEUR_BERGE := 0.8   # les berges (à moins de quelques mètres de l'eau) de 0,8 m
const ATTENTE_SOL := 25000      # un morceau proche attend son sol réel et la marée 25 s au plus (ms)
const LIMITE_ESTUAIRE := 3.0    # une rivière plus basse que 3 m monte avec la marée (estuaire)

## Matière du sol des morceaux proches (shaders/terrain.gdshader).
@export var materiau: Material
## Même matière avec un trou au centre, pour la nappe lointaine.
@export var materiau_lointain: Material
## Graine des petites bosses inventées.
@export var graine: int = 2026

var terrain                     # calcul des altitudes (terrain_reel.gd)
var arbres_visibles := true     # faux pendant un essai de vitesse sans arbres
var batiments_visibles := true  # faux pendant un essai de vitesse sans maisons
var pret := false               # vrai quand les 9 morceaux autour du joueur sont construits
var _au_chargement := true      # écran d'attente (départ, téléportation) : on construit vite, 30 ms par image
var niveau_mer := 0.0           # niveau de la mer avec la marée (m), réglé par regler_maree
var _morceaux := {}             # Vector2i → {"noeud", "res", "hauteurs"}
var _voulu := {}                # Vector2i → points par côté voulus
var _file: Array[Vector2i] = [] # morceaux à (re)construire, du plus proche au plus lointain
var _arbres := {}               # Vector2i → nœud des arbres de ce morceau
var _file_arbres: Array[Vector2i] = []
var _centre := Vector2i(1 << 30, 0)   # morceau où se trouve le joueur
var _carte_a_jour := false      # la carte des hauteurs de l'herbe correspond-elle au centre actuel ?
var _lointain := MeshInstance3D.new()
var _centre_lointain := Vector2(INF, INF)
var _matiere_eau := ShaderMaterial.new()   # surface des rivières et lacs
var _compteur := 0              # images écoulées (pour vérifier l'eau de temps en temps)
var _batisseur = BATIMENTS.new()   # fabrique les bâtiments d'un morceau
var _poseur_lampes = LAMPADAIRES.new()   # fabrique les lampadaires d'un morceau
var _poseur_mobilier = MOBILIER.new()    # fabrique le mobilier urbain d'un morceau
var _eleveur = TROUPEAUX.new()           # fabrique les troupeaux d'un morceau
var mobilier_visible := true    # faux pendant un essai de vitesse sans mobilier (touche 0)
const TRANCHE := 5000           # temps de construction (µs) au plus par image, terrain et arbres ensemble
var _debut_tranche := 0         # début du temps de construction de l'image en cours (µs)
var _en_cours := false          # un morceau est en construction (étalée sur plusieurs images)
var _k_en_cours := Vector2i(1 << 30, 0)   # ce morceau-là
var _plantation := false        # des arbres sont en train d'être plantés (étalé aussi)
var _generation := 0            # augmente à chaque téléportation : ce qui était commencé est jeté
var _debut_attente := 0         # moment (ms) où l'on a commencé à attendre le sol réel (départ, téléportation)

@onready var _tuiles = get_parent().get_node("Tuiles")
@onready var _vegetation = get_parent().get_node("Arbres")
@onready var _herbe = get_parent().get_node("Herbe")
@onready var _occupation = get_parent().get_node("Occupation")   # sol réel (forêts, champs…)
@onready var _eclairage = get_parent().get_node("Eclairage")     # lumières de la nuit (lampadaires)
@onready var _faune = get_parent().get_node("Faune")             # oiseaux, et troupeaux pour le son
@onready var _meteo = get_parent().get_node("Meteo")             # marée haute du lieu (forme des côtes)


func _ready() -> void:
	var relief = RELIEF.new()
	if not relief.charger("res://donnees/relief.bin"):     # relief de secours
		push_warning("Relief de secours illisible : donnees/relief.bin")
	terrain = TERRAIN_REEL.new(relief, graine, _tuiles)
	_lointain.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_lointain)
	_matiere_eau.shader = EAU_DOUCE
	_matiere_eau.set_shader_parameter("rides", (materiau as ShaderMaterial).get_shader_parameter("relief_fin"))  # même bruit que le sol


## Altitude du sol (mètres) en un point, avec les tuiles fines.
## Près de la mer, la forme des côtes (plages en pente douce, rochers, occupation.rivage) corrige le relief.
func hauteur(x: float, z: float) -> float:
	return _occupation.rivage.profil(x, z, terrain.hauteur(x, z, ZOOM_PROCHE))


## Niveau de l'eau (mètres) en un point : la mer (avec la marée), ou une rivière ou un lac plus haut.
## Sur la terre ferme (d'après OpenStreetMap), la marée haute ne monte pas : on n'y nage pas.
func niveau_eau(x: float, z: float) -> float:
	var cl: int = _occupation.classe(x, z)
	if cl == OCC.EAU:
		var douce := niveau_eau_douce(x, z)
		return maxf(douce, niveau_mer) if douce < LIMITE_ESTUAIRE else douce   # estuaire : la marée remonte
	if cl == OCC.MER or cl == OCC.INCONNU or cl == OCC.SABLE or cl == OCC.ROCHE or cl == OCC.ZONE_HUMIDE:
		return niveau_mer                              # la mer, à la hauteur de la marée
	return minf(niveau_mer, 0.0)                       # terre ferme : jamais plus haut que le niveau moyen


## Marée réelle (meteo.gd, par ambiance.gd) : niveau de la mer et plus haut niveau des 6 dernières heures
## (le sable reste mouillé jusque-là). La mer elle-même est posée à la bonne hauteur par monde.gd.
func regler_maree(niveau: float, laisse: float) -> void:
	niveau_mer = niveau
	for m: Material in [materiau, materiau_lointain]:
		if m != null:
			(m as ShaderMaterial).set_shader_parameter("niveau_mouille", laisse)
	_matiere_eau.set_shader_parameter("niveau_mer", niveau)       # les estuaires montent avec la marée


## Niveau d'une rivière ou d'un lac en un point : le plus bas du relief au point et à 6 m autour,
## 30 cm dessous, jamais sous 5 cm (la mer, plate à 0 au-dessus de l'eau douce, reste cachée dessous).
## Ne dépend que de la position : les morceaux fins et grossiers trouvent le même niveau au même endroit.
func niveau_eau_douce(x: float, z: float) -> float:
	var mini := hauteur(x, z)
	for e in [Vector2(6, 0), Vector2(-6, 0), Vector2(0, 6), Vector2(0, -6)]:
		mini = minf(mini, hauteur(x + e.x, z + e.y))   # le plus bas des quatre voisins
	return maxf(mini - 0.3, 0.05)


## Oublie tout le terrain (après une téléportation) : il sera reconstruit autour de la nouvelle origine.
func vider() -> void:
	for k in _morceaux:
		_morceaux[k]["noeud"].queue_free()             # retire chaque morceau de sol
	_morceaux.clear()
	_eclairage.vider()                                 # plus de lampadaires à éclairer
	_faune.vider()                                     # ni de troupeaux ni d'oiseaux de l'ancien lieu
	for k in _arbres:
		_arbres[k].queue_free()                        # retire les arbres
	_arbres.clear()
	_file.clear()                                      # plus rien à construire
	_file_arbres.clear()
	_voulu.clear()
	_centre = Vector2i(1 << 30, 0)                     # force une nouvelle planification
	_centre_lointain = Vector2(INF, INF)               # force une nouvelle nappe lointaine
	_lointain.mesh = null                              # l'ancien horizon disparaît
	_carte_a_jour = false                              # l'herbe attendra sa nouvelle carte
	_generation += 1                                   # les constructions en cours seront jetées
	_debut_attente = Time.get_ticks_msec()             # les morceaux proches attendent le sol du nouveau lieu
	pret = false
	_au_chargement = true                                  # écran d'attente : construction rapide


## Fenêtres allumées : nuit (0 le jour, 1 la nuit) et part des fenêtres allumées, transmises au bâtisseur.
func regler_fenetres_bati(nuit: float, part: float) -> void:
	_batisseur.regler_fenetres(nuit, part)


## Neige tombée sur les toits (0 à 1), transmise au bâtisseur.
func regler_neige_bati(part: float) -> void:
	_batisseur.regler_neige(part)


## Photos de détail des murs et des toits (null : pas de photos, détail calculé).
func regler_textures_bati(tableau: Texture2DArray) -> void:
	_batisseur.regler_textures(tableau)


## Montre ou cache tous les arbres (essais de vitesse, touche 6).
func montrer_arbres(oui: bool) -> void:
	arbres_visibles = oui
	for k in _arbres:
		_arbres[k].visible = oui


# Enseigne d'un bâtiment remarquable : texte clair posé contre le mur, lisible jusqu'à 150 m.
func _enseigne(lieu: Vector3, dehors: Vector3, texte: String) -> Label3D:
	var t := Label3D.new()
	t.text = texte
	t.font_size = 48                                       # lettres d'environ 55 cm
	t.pixel_size = 0.012
	t.outline_size = 10                                    # contour sombre : lisible sur un mur clair
	t.modulate = Color(0.93, 0.90, 0.80)
	t.outline_modulate = Color(0.12, 0.11, 0.10)
	t.double_sided = false                                 # pas de texte à l'envers vu de l'intérieur
	t.visibility_range_end = 150.0                         # inutile de le dessiner de plus loin
	# Le texte regarde vers +z : on tourne l'étiquette pour que +z pointe vers la rue.
	t.transform = Transform3D(Basis.looking_at(-dehors, Vector3.UP), lieu)
	return t


## Montre ou cache toutes les maisons (essai de vitesse, touche 8).
func montrer_batiments(oui: bool) -> void:
	batiments_visibles = oui
	for k in _morceaux:
		var maisons: Node = _morceaux[k]["noeud"].get_node_or_null("Maisons")
		if maisons != null:
			maisons.visible = oui


## Montre ou cache le mobilier urbain, les lampadaires et les troupeaux (essai de vitesse, touche 0).
func montrer_mobilier(oui: bool) -> void:
	mobilier_visible = oui
	for k in _morceaux:
		for nom in ["Mobilier", "Lampadaires", "Animaux"]:
			var objets: Node = _morceaux[k]["noeud"].get_node_or_null(nom)
			if objets != null:
				objets.visible = oui


## Résumé pour les mesures (F3) : morceaux construits, en attente, arbres.
func etat_texte() -> String:
	return "Terrain : %d morceaux, %d en attente · arbres sur %d morceaux" % [_morceaux.size(), _file.size(), _arbres.size()]


## Vrai si l'altitude en ce point vient des tuiles réelles (et non du relief de secours).
func est_reel(x: float, z: float) -> bool:
	var ll := lat_lon(x, z)                                # position en degrés
	return not is_nan(_tuiles.altitude(ZOOM_PROCHE, ll.x, ll.y))   # NAN = tuile absente


## Latitude et longitude (degrés) d'un point du monde.
func lat_lon(x: float, z: float) -> Vector2:
	return TERRAIN_REEL.lat_lon(x, z)


## À appeler à chaque image avec la position du joueur.
func suivre(p: Vector3) -> void:
	var c := Vector2i(floori(p.x / TAILLE), floori(p.z / TAILLE))
	if c != _centre:                                      # le joueur a changé de morceau
		_centre = c
		_replanifier()
	_debut_tranche = Time.get_ticks_usec()               # la construction a TRANCHE µs dans cette image
	if not _en_cours:
		_construire_un()                                  # commence un morceau (il continue seul aux images suivantes)
	var i := 0
	while not _plantation and i < _file_arbres.size():
		var k: Vector2i = _file_arbres[i]
		# On attend le sol et l'occupation réelle (forêts, haies…) de ce morceau.
		if not _morceaux.has(k) or not _occupation.zone_prete(k.x * TAILLE, k.y * TAILLE, (k.x + 1) * TAILLE, (k.y + 1) * TAILLE):
			i += 1                                        # pas encore prêt : on passe au suivant
			continue
		_file_arbres.remove_at(i)
		if _dist(k) <= RAYON_ARBRES and not _arbres.has(k):
			_planter(k)                                   # plantation étalée sur quelques images
	_compteur += 1
	if _compteur % 30 == 0:                               # environ deux fois par seconde
		_reprendre_eau()
		_suivre_haute_mer()
	if not _carte_a_jour:
		_essayer_carte()
	_suivre_lointain(p)
	pret = _centre_construit()
	if pret:
		_au_chargement = false                            # ensuite, plus jamais 30 ms d'un bloc (0.45.1)


# Plante les arbres du morceau k (coroutine : étalée sur plusieurs images).
func _planter(k: Vector2i) -> void:
	_plantation = true
	var gen := _generation
	var noeud: Node3D = await _vegetation.planter_morceau(k, TAILLE, hauteur, _occupation.classe, self)
	_plantation = false
	if gen != _generation or _dist(k) > RAYON_ARBRES or _arbres.has(k):
		noeud.free()                                       # plus utile (téléportation, joueur parti)
		return
	noeud.visible = arbres_visibles                        # suit l'essai de vitesse en cours
	add_child(noeud)
	_arbres[k] = noeud


# Distance (en morceaux) entre un morceau et celui du joueur.
func _dist(k: Vector2i) -> int:
	return maxi(absi(k.x - _centre.x), absi(k.y - _centre.y))


# Le joueur a changé de morceau : liste ce qu'il faut construire, affiner, ou retirer.
func _replanifier() -> void:
	_voulu.clear()
	for dz in range(-RAYON, RAYON + 1):
		for dx in range(-RAYON, RAYON + 1):
			var k := _centre + Vector2i(dx, dz)
			var d := maxi(absi(dx), absi(dz))
			_voulu[k] = 65 if d <= 1 else (33 if d <= 3 else 17)   # finesse selon la distance
	for k in _morceaux.keys():                             # trop loin : on retire
		if not _voulu.has(k):
			_morceaux[k]["noeud"].queue_free()
			_morceaux.erase(k)
			_eclairage.retirer(k)                          # ses lampadaires ne s'éclairent plus
			_faune.retirer_troupeaux(k)
	_file.clear()
	for k in _voulu:
		if not _morceaux.has(k) or _morceaux[k]["res"] != _voulu[k]:
			_file.append(k)
	_file.sort_custom(func(a, b): return _dist(a) < _dist(b))
	for k in _arbres.keys():                               # arbres trop loin : on retire
		if _dist(k) > RAYON_ARBRES + 1:
			_arbres[k].queue_free()
			_arbres.erase(k)
	_file_arbres.clear()
	for k in _voulu:
		if _dist(k) <= RAYON_ARBRES and not _arbres.has(k):
			_file_arbres.append(k)
	_file_arbres.sort_custom(func(a, b): return _dist(a) < _dist(b))
	_carte_a_jour = false


# Les tuiles qui couvrent ce rectangle (élargi de quelques points) sont-elles arrivées ?
func _zone_prete(x0: float, z0: float, x1: float, z1: float, zoom: int) -> bool:
	var tout := true
	for coin in [Vector2(x0, z0), Vector2(x1, z0), Vector2(x0, z1), Vector2(x1, z1)]:
		var ll := TERRAIN_REEL.lat_lon(coin.x, coin.y)
		if _tuiles.etat_point(zoom, ll.x, ll.y) == 0:   # 0 = demandée, pas encore arrivée (ABSENTE dans tuiles.gd)
			tout = false
	return tout


# Construit le premier morceau de la file dont les tuiles sont prêtes. Renvoie false s'il n'y en a aucun.
func _construire_un() -> bool:
	_suivre_haute_mer()                                    # marée haute à jour avant de construire
	for i in mini(_file.size(), 24):                       # on regarde les 24 plus proches
		var k: Vector2i = _file[i]
		var marge := 40.0
		if not _sol_attendu(k):
			continue                                       # sol réel ou marée encore attendus : on ne construit pas deux fois
		if _zone_prete(k.x * TAILLE - marge, k.y * TAILLE - marge, (k.x + 1) * TAILLE + marge, (k.y + 1) * TAILLE + marge, ZOOM_PROCHE):
			_file.remove_at(i)
			_construire(k, _voulu[k])                      # coroutine : continue seule aux images suivantes
			return true
	return false


# Un morceau proche (à 2 morceaux au plus) attend que le sol réel (OpenStreetMap, forme des côtes) et la
# marée du lieu soient connus, pour être construit une seule fois avec eux : sinon il changeait de forme
# sous les yeux quelques secondes plus tard. Au bout de ATTENTE_SOL, on construit quand même (hors ligne).
func _sol_attendu(k: Vector2i) -> bool:
	if _dist(k) > 2 or Time.get_ticks_msec() - _debut_attente > ATTENTE_SOL:
		return true
	if not _occupation.zone_prete(k.x * TAILLE - 16.0, k.y * TAILLE - 16.0, (k.x + 1) * TAILLE + 16.0, (k.y + 1) * TAILLE + 16.0):
		return false
	return _meteo.maree_reelle or _meteo.mer_essayee


# Marée haute du lieu (plus haut niveau de la série d'Open-Meteo) : le trait de côte est posé à cette
# hauteur. Quand elle change nettement (première réponse, téléportation), les morceaux sont refaits.
func _suivre_haute_mer() -> void:
	var haute: float = _meteo.haute_mer()
	if is_nan(haute):
		return
	haute = clampf(haute, 0.3, 8.0)
	if absf(haute - _occupation.rivage.haute_mer) < 0.3:
		return
	_occupation.rivage.haute_mer = haute
	for k in _morceaux:
		if not _file.has(k) and _voulu.has(k):
			_file.append(k)                                # sera refait avec les nouvelles côtes
	_file.sort_custom(func(a, b): return _dist(a) < _dist(b))


# Latitude et longitude du milieu d'un morceau (style des maisons selon le climat de l'endroit).
func _lieu_morceau(k: Vector2i) -> Vector2:
	return TERRAIN_REEL.lat_lon((k.x + 0.5) * TAILLE, (k.y + 0.5) * TAILLE)


## Laisse passer une image quand la construction a déjà pris sa part de temps (TRANCHE) dans
## celle-ci : un morceau se construit sur plusieurs images au lieu d'en bloquer une seule
## (chute d'images par seconde quand on arrive dans un nouveau morceau). À appeler avec « await ».
func souffler() -> void:
	# Au chargement (départ, téléportation : écran d'attente) : 30 ms par image, pour arriver vite ; ensuite
	# TRANCHE, même quand le joueur entre dans un nouveau morceau (avant 0.45.1 : 30 ms + étapes d'un bloc,
	# soit 4 à 10 images de 55 à 120 ms mesurées chez Thierry à chaque changement de morceau).
	if Time.get_ticks_usec() - _debut_tranche > (30000 if _au_chargement else TRANCHE):
		await get_tree().process_frame                 # reprise à l'image suivante
		_debut_tranche = Time.get_ticks_usec()


# Rend la main jusqu'à l'image suivante si l'image en cours a déjà servi un peu (plus de 1 ms) :
# une étape lourde (maillage, collision) commence ainsi sur une image presque vide.
func _image_neuve() -> void:
	if not _au_chargement and Time.get_ticks_usec() - _debut_tranche > 1000:
		await get_tree().process_frame
		_debut_tranche = Time.get_ticks_usec()


# Vrai si la construction de k (n points) ne sert plus : téléportation, ou morceau plus voulu à
# cette finesse. Libère alors la place pour la construction suivante.
func _perime(k: Vector2i, n: int, gen: int) -> bool:
	if gen == _generation and _voulu.has(k) and _voulu[k] == n:
		return false
	_en_cours = false
	return true


# Fabrique le maillage d'un morceau : n × n points, plus une « jupe » qui descend de 20 m sur
# les bords pour cacher les fentes entre morceaux de finesses différentes.
# Coroutine : le calcul est étalé sur plusieurs images (voir souffler).
func _construire(k: Vector2i, n: int) -> void:
	_en_cours = true                                       # une seule construction à la fois
	_k_en_cours = k
	var gen := _generation                                 # pour savoir si une téléportation a eu lieu entre-temps
	var m := n + 2                                         # points par côté avec la jupe
	var pas := TAILLE / (n - 1)                            # mètres entre deux points
	var x0 := k.x * TAILLE
	var z0 := k.y * TAILLE
	var h := PackedFloat32Array()                          # altitudes, une rangée de plus de chaque côté
	h.resize(m * m)
	for j in m:
		for i in m:
			h[j * m + i] = hauteur(x0 + (i - 1) * pas, z0 + (j - 1) * pas)   # relief réel, côtes reprofilées
		await souffler()                                   # une rangée, puis la main si l'image est pleine
		if _perime(k, n, gen):
			return
	# Rivières et lacs : on creuse le lit et les berges si l'occupation du sol est connue ici.
	var eau_connue: bool = _occupation.zone_prete(x0 - 16.0, z0 - 16.0, x0 + TAILLE + 16.0, z0 + TAILLE + 16.0)
	var lumieres := []                                     # lampes des lampadaires du morceau (eclairage.gd)
	var troupeaux := []                                    # troupeaux du morceau (faune.gd, pour le son)
	var brut := h.duplicate()                              # altitudes avant creusement
	var etat_eau := PackedByteArray()                      # 0 = sec, 1 = berge, 2 = eau
	var flux := PackedVector2Array()                       # sens du courant d'après OpenStreetMap
	if eau_connue:
		var lu: Array = await _lire_sols(x0, z0, pas, m)
		if _perime(k, n, gen):
			return
		etat_eau = lu[0]
		var chaussee: PackedByteArray = lu[1]
		flux = lu[2]
		for j in range(1, m - 1):
			for i in range(1, m - 1):
				var idx := j * m + i
				if chaussee[idx] == 1:                     # route ou chemin : chaussée aplanie (moyenne des voisins)
					var somme := 0.0
					for dj in [-1, 0, 1]:
						for di in [-1, 0, 1]:
							somme += brut[idx + dj * m + di]
					h[idx] = somme / 9.0 - 0.05
			await souffler()
		if _perime(k, n, gen):
			return
		for idx in m * m:
			if etat_eau[idx] == 2:
				h[idx] -= PROFONDEUR_LIT
			elif etat_eau[idx] == 1:
				h[idx] -= PROFONDEUR_BERGE
	var sommets := PackedVector3Array()
	sommets.resize(m * m)
	var normales := PackedVector3Array()
	normales.resize(m * m)
	for j in m:
		for i in m:
			var u := clampi(i - 1, 0, n - 1)               # point du morceau (la jupe reprend le bord)
			var v := clampi(j - 1, 0, n - 1)
			var bord := i == 0 or j == 0 or i == m - 1 or j == m - 1
			var hh := h[(v + 1) * m + u + 1]
			sommets[j * m + i] = Vector3(x0 + u * pas, hh - (20.0 if bord else 0.0), z0 + v * pas)
			var dx := h[(v + 1) * m + u + 2] - h[(v + 1) * m + u]      # pente est-ouest
			var dz := h[(v + 2) * m + u + 1] - h[v * m + u + 1]        # pente nord-sud
			normales[j * m + i] = Vector3(-dx, 2.0 * pas, -dz).normalized()
		if j % 8 == 7:
			await souffler()                               # toutes les 8 rangées : la main si l'image est pleine
	# 0.45.1 (mesuré chez Thierry : 4 à 10 images de 55 à 120 ms en changeant de morceau) : chaque étape
	# lourde (maillage, collision, eau) commence sur une image neuve, au lieu de tout faire d'un bloc.
	await _image_neuve()
	if _perime(k, n, gen):
		return
	var maillage := _maillage(sommets, normales, m, materiau)
	var noeud := MeshInstance3D.new()
	noeud.mesh = maillage
	# Seuls les morceaux proches projettent des ombres : les ombres coûtent cher (mesuré : +12 i/s sans elles)
	# et le soleil n'en dessine de toute façon que jusqu'à 150 m.
	noeud.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if n == 65 else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if n == 65:                                            # morceaux proches : le sol est solide
		await _image_neuve()
		var corps := StaticBody3D.new()
		var forme := CollisionShape3D.new()
		forme.shape = maillage.create_trimesh_shape()
		corps.add_child(forme)
		noeud.add_child(corps)
	if eau_connue:
		await _image_neuve()
		var eau := _surface_eau(x0, z0, pas, n, m, brut, h, etat_eau, flux)
		if eau != null:
			var surface := MeshInstance3D.new()
			surface.mesh = eau
			surface.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF   # l'eau ne fait pas d'ombre
			noeud.add_child(surface)
	if eau_connue and n >= 33:                             # bâtiments jusqu'à environ 900 m
		var liste: Array = _occupation.batiments_dans(x0, z0, x0 + TAILLE, z0 + TAILLE)
		var bati: ArrayMesh = null
		var panneaux := []
		if not liste.is_empty():
			# Repères de quartier jusqu'à 300 m autour (vieux centres, zones commerciales) : vieillissement des maisons.
			var reperes: Array = _occupation.reperes_dans(x0 - 300.0, z0 - 300.0, x0 + TAILLE + 300.0, z0 + TAILLE + 300.0)
			bati = await _batisseur.construire(liste, hauteur, _lieu_morceau(k).x, _lieu_morceau(k).y, self, reperes)
			panneaux = _batisseur.panneaux.duplicate()     # enseignes des monuments (mairie, école…)
		if _perime(k, n, gen):
			noeud.free()                                   # pas encore dans la scène : libéré tout de suite
			return
		if bati != null:
			var maisons := MeshInstance3D.new()
			maisons.name = "Maisons"                       # retrouvé par montrer_batiments
			maisons.visible = batiments_visibles           # suit l'essai de vitesse en cours
			maisons.mesh = bati
			maisons.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if n == 65 else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			if n == 65:                                    # près du joueur : on ne traverse pas les murs
				await _image_neuve()
				var corps_bati := StaticBody3D.new()
				var forme_bati := CollisionShape3D.new()
				forme_bati.shape = bati.create_trimesh_shape()
				corps_bati.add_child(forme_bati)
				maisons.add_child(corps_bati)
			for p in panneaux:
				maisons.add_child(_enseigne(p[0], p[1], p[2]))
			noeud.add_child(maisons)
		# Lampadaires le long des rues en ville (lanternes dans les vieux centres, abandonnés près des zones commerciales).
		var rues: Array = _occupation.rues_dans(x0, z0, x0 + TAILLE, z0 + TAILLE)
		if not rues.is_empty():
			var autour: Array = _occupation.reperes_dans(x0 - 300.0, z0 - 300.0, x0 + TAILLE + 300.0, z0 + TAILLE + 300.0)
			var poteaux: ArrayMesh = await _poseur_lampes.construire(rues, autour, x0, z0, TAILLE, hauteur, _occupation.classe,
				_eclairage.matiere_metal, _eclairage.matiere_lampe, self)
			lumieres = _poseur_lampes.lumieres.duplicate()
			if _perime(k, n, gen):
				noeud.free()
				return
			if poteaux != null:
				var lampes := MeshInstance3D.new()
				lampes.name = "Lampadaires"
				lampes.visible = mobilier_visible
				lampes.mesh = poteaux
				lampes.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if n == 65 else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				noeud.add_child(lampes)
			# Mobilier urbain : voitures garées, poubelles, bancs, charrettes, poteaux électriques, panneaux.
			var objets: ArrayMesh = await _poseur_mobilier.construire(rues, autour, x0, z0, TAILLE, hauteur, _occupation.classe, self)
			if _perime(k, n, gen):
				noeud.free()
				return
			if objets != null:
				var mobilier := MeshInstance3D.new()
				mobilier.name = "Mobilier"                 # retrouvé par montrer_mobilier
				mobilier.visible = mobilier_visible
				mobilier.mesh = objets
				mobilier.visibility_range_end = 450.0      # petits objets : inutile de les dessiner de plus loin
				mobilier.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if n == 65 else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				if n == 65:                                # près du joueur : on bute contre les voitures et les bancs
					await _image_neuve()
					var corps_objets := StaticBody3D.new()
					var forme_objets := CollisionShape3D.new()
					forme_objets.shape = objets.create_trimesh_shape()
					corps_objets.add_child(forme_objets)
					mobilier.add_child(corps_objets)
				noeud.add_child(mobilier)
		# Troupeaux dans les prés (vaches, moutons, chevaux).
		await _image_neuve()
		var betes: ArrayMesh = _eleveur.construire(k, x0, z0, TAILLE, hauteur, _occupation.classe)
		troupeaux = _eleveur.troupeaux.duplicate()
		if betes != null:
			var animaux := MeshInstance3D.new()
			animaux.name = "Animaux"
			animaux.visible = mobilier_visible             # suit l'essai de vitesse en cours (touche 0)
			animaux.mesh = betes
			animaux.visibility_range_end = 450.0
			animaux.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if n == 65 else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			if n == 65:                                    # on ne passe pas à travers une vache
				await _image_neuve()
				var corps_betes := StaticBody3D.new()
				var forme_betes := CollisionShape3D.new()
				forme_betes.shape = betes.create_trimesh_shape()
				corps_betes.add_child(forme_betes)
				animaux.add_child(corps_betes)
			noeud.add_child(animaux)
	if _perime(k, n, gen):
		noeud.free()
		return
	_en_cours = false                                      # place à la construction suivante
	add_child(noeud)
	_eclairage.ajouter(k, lumieres)                        # lampes de ce morceau (remplace l'ancienne version)
	_faune.ajouter_troupeaux(k, troupeaux)                 # pour les entendre de près
	if _morceaux.has(k):                                   # remplace l'ancienne version
		_morceaux[k]["noeud"].queue_free()
	var interieur := PackedFloat32Array()                  # altitudes sans la jupe (pour l'herbe)
	if n == 65:
		interieur.resize(n * n)
		for v in n:
			for u in n:
				interieur[v * n + u] = h[(v + 1) * m + u + 1]
		_carte_a_jour = false
	_morceaux[k] = {"noeud": noeud, "res": n, "hauteurs": interieur, "eau": eau_connue}


# Lit le sol réel à chaque point de la grille (jupe comprise). Renvoie :
# [0] eau : 2 = dans l'eau, 1 = berge (eau à quelques mètres), 0 = sec ;
# [1] chaussée : 1 = route ou chemin ;
# [2] sens du courant (x, z) d'après le sens de tracé des rivières dans OpenStreetMap, ou (0, 0).
func _lire_sols(x0: float, z0: float, pas: float, m: int) -> Array:
	var etat := PackedByteArray()
	etat.resize(m * m)
	var chaussee := PackedByteArray()
	chaussee.resize(m * m)
	var flux := PackedVector2Array()
	flux.resize(m * m)
	var terre := PackedByteArray()                         # 1 = terre ferme d'après OpenStreetMap (ni mer, ni eau, ni inconnu)
	terre.resize(m * m)
	var d := maxf(pas * 0.5, 3.0)                          # distance où l'on cherche l'eau autour du point
	for j in m:
		for i in m:
			var idx := j * m + i
			var x := x0 + (i - 1) * pas
			var z := z0 + (j - 1) * pas
			var cl: int = _occupation.classe(x, z)
			if cl == OCC.ROUTE or cl == OCC.CHEMIN:
				chaussee[idx] = 1
			if cl != OCC.MER and cl != OCC.EAU and cl != OCC.INCONNU:
				terre[idx] = 1
			if cl == OCC.EAU:
				etat[idx] = 2
			elif _occupation.classe(x + d, z) == OCC.EAU or _occupation.classe(x - d, z) == OCC.EAU \
					or _occupation.classe(x, z + d) == OCC.EAU or _occupation.classe(x, z - d) == OCC.EAU:
				etat[idx] = 1
			if etat[idx] != 0:                             # près de l'eau : sens du courant, cherché autour
				var f: Vector2 = _occupation.flux(x, z)
				for e in [Vector2(d, 0), Vector2(-d, 0), Vector2(0, d), Vector2(0, -d), Vector2(2 * d, 0), Vector2(-2 * d, 0), Vector2(0, 2 * d), Vector2(0, -2 * d)]:
					f += _occupation.flux(x + e.x, z + e.y)
				flux[idx] = f.normalized() if f.length() > 0.2 else Vector2.ZERO
		await souffler()                                   # une rangée, puis la main si l'image est pleine
	return [etat, chaussee, flux, terre]


# Surface d'eau d'un morceau. Chaque point dans l'eau prend le niveau de niveau_eau_douce (le plus bas
# du relief à 6 m autour, 30 cm dessous) : il ne dépend que de la position, donc deux morceaux voisins,
# fins ou grossiers, trouvent le même niveau au même endroit (plus de marche sur leurs bords).
# Les cases qui touchent l'eau sont toutes couvertes. Leurs coins secs restent toujours 30 cm SOUS le sol
# déjà creusé : le sol recouvre l'eau et dessine seul le rivage, et l'eau ne flotte jamais au-dessus du sol.
# L'eau ne descend jamais sous 5 cm : la mer, plate à 0 au-dessus des rivières, reste cachée dessous.
# null s'il n'y a pas d'eau.
func _surface_eau(x0: float, z0: float, pas: float, n: int, m: int, _brut: PackedFloat32Array,
		sol: PackedFloat32Array, etat: PackedByteArray, flux: PackedVector2Array) -> ArrayMesh:
	if not etat.has(2):
		return null                                        # aucun point dans l'eau : rien à faire
	var niveaux := PackedFloat32Array()
	niveaux.resize(m * m)
	niveaux.fill(INF)                                      # INF = pas de niveau
	for j in m:                                            # 1. points dans l'eau (jupe comprise)
		for i in m:
			var idx := j * m + i
			if etat[idx] != 2:
				continue
			niveaux[idx] = niveau_eau_douce(x0 + (i - 1) * pas, z0 + (j - 1) * pas)   # même calcul partout
	# Sens du courant étendu à toute la largeur de l'eau : OpenStreetMap ne le donne que le long
	# du tracé central de la rivière. Chaque passe gagne un point de grille vers les rives (8 au plus).
	var courant := flux.duplicate()
	for passe in 8:
		var suivant := courant.duplicate()                 # on lit l'état d'avant la passe
		var change := false                                # vrai si un point a reçu un sens
		for j in range(1, m - 1):
			for i in range(1, m - 1):
				var idx := j * m + i
				if etat[idx] != 2 or courant[idx] != Vector2.ZERO:
					continue                               # point sec, ou sens déjà connu
				var s := courant[idx - 1] + courant[idx + 1] + courant[idx - m] + courant[idx + m]
				if s.length() > 0.01:                      # un voisin connaît le sens : on le reprend
					suivant[idx] = s.normalized()
					change = true
		courant = suivant
		if not change:
			break                                          # plus rien à étendre
	var niveaux_tous := niveaux.duplicate()                # 2. points secs ou berges qui touchent l'eau
	var sens := courant.duplicate()
	for j in range(1, m - 1):
		for i in range(1, m - 1):
			var idx := j * m + i
			if etat[idx] == 2:
				continue
			for dj in [-1, 0, 1]:
				for di in [-1, 0, 1]:
					var voisin: int = idx + dj * m + di
					if niveaux[voisin] < niveaux_tous[idx]:
						niveaux_tous[idx] = niveaux[voisin]    # niveau de l'eau voisine la plus basse
						sens[idx] = courant[voisin]
			if niveaux_tous[idx] != INF:                   # coin sec : toujours 30 cm sous le sol creusé
				niveaux_tous[idx] = maxf(minf(niveaux_tous[idx], sol[idx] - 0.3), 0.05)
	var sommets := PackedVector3Array()
	var couleurs := PackedColorArray()                     # sens du courant, rangé dans la couleur des sommets
	for v in n - 1:                                        # 3. cases qui touchent l'eau
		for u in n - 1:
			var a := (v + 1) * m + u + 1
			var b := a + 1
			var c := a + m
			var d := c + 1
			if etat[a] != 2 and etat[b] != 2 and etat[c] != 2 and etat[d] != 2:
				continue                                   # pas d'eau dans cette case
			if niveaux_tous[a] == INF or niveaux_tous[b] == INF or niveaux_tous[c] == INF or niveaux_tous[d] == INF:
				continue
			var coins := [a, b, c, b, d, c]                # même sens de rotation que le sol
			var places := [Vector2(u, v), Vector2(u + 1, v), Vector2(u, v + 1), Vector2(u + 1, v), Vector2(u + 1, v + 1), Vector2(u, v + 1)]
			for t in 6:
				var idx: int = coins[t]
				sommets.append(Vector3(x0 + places[t].x * pas, niveaux_tous[idx], z0 + places[t].y * pas))
				var f: Vector2 = sens[idx]
				couleurs.append(Color(f.x * 0.5 + 0.5, f.y * 0.5 + 0.5, 1.0 if f != Vector2.ZERO else 0.0))
	if sommets.is_empty():
		return null
	var normales := PackedVector3Array()
	normales.resize(sommets.size())
	normales.fill(Vector3.UP)                              # eau plate : éclairée par-dessus
	var tableaux := []
	tableaux.resize(Mesh.ARRAY_MAX)
	tableaux[Mesh.ARRAY_VERTEX] = sommets
	tableaux[Mesh.ARRAY_NORMAL] = normales
	tableaux[Mesh.ARRAY_COLOR] = couleurs
	var maillage := ArrayMesh.new()
	maillage.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, tableaux)
	maillage.surface_set_material(0, _matiere_eau)
	return maillage


# Morceaux construits avant l'arrivée des rivières et lacs : on les reconstruit quand elles sont là.
func _reprendre_eau() -> void:
	for k in _morceaux:
		if _morceaux[k]["eau"] or _file.has(k) or not _voulu.has(k) or _dist(k) > 4 or (_en_cours and k == _k_en_cours):
			continue                                       # déjà fait, en attente, ou trop loin (hors de la carte du sol)
		if _occupation.zone_prete(k.x * TAILLE - 16.0, k.y * TAILLE - 16.0, (k.x + 1) * TAILLE + 16.0, (k.y + 1) * TAILLE + 16.0):
			_file.append(k)                                # sera reconstruit avec l'eau


# Assemble un maillage de grille m × m (deux triangles par case).
func _maillage(sommets: PackedVector3Array, normales: PackedVector3Array, m: int, matiere: Material) -> ArrayMesh:
	var indices := PackedInt32Array()
	indices.resize((m - 1) * (m - 1) * 6)
	var w := 0
	for j in m - 1:
		for i in m - 1:
			var a := j * m + i
			var c := a + m
			indices[w] = a
			indices[w + 1] = a + 1
			indices[w + 2] = c
			indices[w + 3] = a + 1
			indices[w + 4] = c + 1
			indices[w + 5] = c
			w += 6
	var tableaux := []
	tableaux.resize(Mesh.ARRAY_MAX)
	tableaux[Mesh.ARRAY_VERTEX] = sommets
	tableaux[Mesh.ARRAY_NORMAL] = normales
	tableaux[Mesh.ARRAY_INDEX] = indices
	var maillage := ArrayMesh.new()
	maillage.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, tableaux)
	maillage.surface_set_material(0, matiere)
	return maillage


# Les 9 morceaux autour du joueur sont-ils construits en finesse maximale ?
func _centre_construit() -> bool:
	for dz in range(-1, 2):
		for dx in range(-1, 2):
			var k := _centre + Vector2i(dx, dz)
			if not _morceaux.has(k) or _morceaux[k]["res"] != 65:
				return false
	return true


# Carte des hauteurs pour l'herbe : les 9 morceaux du centre assemblés en une image (4 m par point).
func _essayer_carte() -> void:
	if not _centre_construit():
		return
	var cote := 3 * 64 + 1
	var valeurs := PackedFloat32Array()
	valeurs.resize(cote * cote)
	for dz in 3:
		for dx in 3:
			var hs: PackedFloat32Array = _morceaux[_centre + Vector2i(dx - 1, dz - 1)]["hauteurs"]
			for v in 65:
				for u in 65:
					valeurs[(dz * 64 + v) * cote + dx * 64 + u] = hs[v * 65 + u]
	var image := Image.create_from_data(cote, cote, false, Image.FORMAT_RF, valeurs.to_byte_array())
	var origine := Vector2((_centre.x - 1) * TAILLE, (_centre.y - 1) * TAILLE)
	var carte := ImageTexture.create_from_image(image)
	_herbe.regler_carte(carte, origine, TAILLE / 64.0, cote)
	# La mer proche lit la même carte : profondeur d'eau, vagues qui déferlent et meurent sur la plage.
	# Les embruns aussi (mêmes vagues, vagues.gdshaderinc).
	for mer: ShaderMaterial in _occupation.matieres_vagues():
		mer.set_shader_parameter("carte_hauteur", carte)
		mer.set_shader_parameter("origine_carte", origine)
		mer.set_shader_parameter("pas_carte", TAILLE / 64.0)
		mer.set_shader_parameter("cote_carte", cote)
		mer.set_shader_parameter("carte_prete", true)
	_carte_a_jour = true


# Nappe lointaine (horizon) : reconstruite quand le joueur s'est éloigné de 2 km.
func _suivre_lointain(p: Vector3) -> void:
	var c := Vector2(snappedf(p.x, 2000.0), snappedf(p.z, 2000.0))
	if c == _centre_lointain:
		return
	var demi := (POINTS_LOIN - 1) * PAS_LOIN * 0.5 + 300.0
	if not _zone_prete(c.x - demi, c.y - demi, c.x + demi, c.y + demi, ZOOM_LOIN):
		return                                             # tuiles lointaines pas encore arrivées
	_centre_lointain = c
	var n := POINTS_LOIN
	var h := PackedFloat32Array()
	h.resize(n * n)
	var x0 := c.x - (n - 1) * PAS_LOIN * 0.5
	var z0 := c.y - (n - 1) * PAS_LOIN * 0.5
	for j in n:
		for i in n:
			h[j * n + i] = terrain.hauteur(x0 + i * PAS_LOIN, z0 + j * PAS_LOIN, ZOOM_LOIN)
	var sommets := PackedVector3Array()
	sommets.resize(n * n)
	var normales := PackedVector3Array()
	normales.resize(n * n)
	for j in n:
		for i in n:
			sommets[j * n + i] = Vector3(x0 + i * PAS_LOIN, h[j * n + i], z0 + j * PAS_LOIN)
			var dx := h[j * n + mini(i + 1, n - 1)] - h[j * n + maxi(i - 1, 0)]
			var dz := h[mini(j + 1, n - 1) * n + i] - h[maxi(j - 1, 0) * n + i]
			normales[j * n + i] = Vector3(-dx, 2.0 * PAS_LOIN, -dz).normalized()
	_lointain.mesh = _maillage(sommets, normales, n, materiau_lointain)
