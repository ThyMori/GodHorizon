# Occupation du sol réelle, d'après OpenStreetMap : forêts, champs, prairies, villes, routes,
# chemins, haies, rivières et lacs.
# 1. Le monde est découpé en « cases » d'environ 3 km. Pour chaque case, on demande une fois
#    les données au service Overpass (gratuit, sans compte), puis on les garde sur le disque
#    (user://occupation) : une zone déjà visitée remarche hors ligne.
# 2. Autour du joueur, on dessine une « carte d'occupation » de 4 km × 4 km (un point tous les 2 m),
#    où chaque point porte un numéro de sol (forêt, champ…). Le dessin est fait par la carte
#    graphique dans une vue cachée (SubViewport), ce qui est très rapide.
# 3. Cette carte est envoyée aux shaders du sol et de l'herbe, et sert à planter les arbres.
# Jamais de plantage réseau : une case introuvable reste « inconnue » et l'ancien sol inventé la remplace.
extends Node

const RIVAGE := preload("res://scripts/cote.gd")   # forme des côtes (plages, rochers)
const TERRAIN_REEL := preload("res://scripts/terrain_reel.gd")   # passage latitude / longitude ↔ mètres
const ADRESSE := "https://overpass-api.de/api/interpreter"       # service public de lecture d'OpenStreetMap
const DOSSIER := "user://occupation/"                              # cache sur le disque
const VERSION_CACHE := "v6"                                        # change si le format des fichiers change
const GRILLE_RELIEF := 32                                          # mailles par côté pour la mer tirée du relief
const CASE_LAT := 0.03                     # hauteur d'une case en degrés (environ 3,3 km)
const CASE_LON := 0.045                    # largeur d'une case en degrés (environ 3,3 km en Bretagne)
const PAS := 2.0                           # mètres entre deux points de la carte d'occupation
const COTE := 2048                         # points par côté (2048 × 2 m = 4 km)
const SAUT := 1024.0                       # la carte est recentrée par sauts de 1 km

# Numéros des sols (les mêmes que dans shaders/occupation.gdshaderinc).
const PRAIRIE := 0
const FORET := 1
const FORET_RESINEUX := 2
const BROUSSAILLES := 3
const CHAMP := 4
const VILLE := 5
const PARC := 6
const ZONE_HUMIDE := 7
const SABLE := 8
const ROCHE := 9
const EAU := 10
const HAIE := 11
const CHEMIN := 12
const ROUTE := 13
const MER := 14                            # mer, du bon côté du trait de côte
const BATI := 15                           # emprise d'un bâtiment (la hauteur est rangée à la place de la largeur)
# Bâtiments remarquables (pour se repérer), rangés en 6e place des formes BATI, nom en 7e (cache v6).
const MONU_AUCUN := 0
const MONU_EGLISE := 1                     # église, chapelle, cathédrale : nef et clocher
const MONU_MOSQUEE := 2                    # mosquée : coupole et minaret
const MONU_ECOLE := 3                      # école, collège, lycée, université : enseigne
const MONU_MAIRIE := 4                     # mairie : enseigne et drapeau
const MONU_MUSEE := 5                      # musée : enseigne
const MONU_COMMERCE := 6                   # grande surface, centre commercial : bandeau de couleur et enseigne
const MONU_CHATEAU := 7                    # château, fort : créneaux et tours rondes
const MONU_PHARE := 8                      # phare : tour ronde blanche et lanterne
const MONU_GARE := 9                       # gare : enseigne
const MONU_HOPITAL := 10                   # hôpital : enseigne
const MONU_CHATEAU_EAU := 11               # château d'eau : pied et cuve
const TROTTOIR := 16                       # trottoir le long des rues de quartier (dessiné sous la rue)
const MURET := 17                          # mur bas (jardin, soutènement) : en 3D seulement, pas sur la carte
const CLOTURE := 18                        # clôture : en 3D seulement, pas sur la carte
const LARGEUR_RUE := 5.5                   # largeur des rues de quartier (avec trottoirs de chaque côté)
const LARGEUR_TROTTOIR := 1.8              # largeur d'un trottoir
const INCONNU := 255

# Ordre de dessin : un numéro plus grand passe par-dessus (une route traverse une forêt).
# Chaque genre a son propre niveau : à niveau égal, Godot ne garde pas l'ordre d'ajout (avant 0.42.3, le fond
# de prairie des cases passait souvent par-dessus la mer, qui disparaissait selon la position de la carte).
const NIVEAU_FOND := -3                    # fond de prairie de chaque case (là où OpenStreetMap ne dit rien)
const NIVEAU_ILE := -1                     # île entière dans une case de mer
const PRIORITES := {MER: -2, VILLE: 1, CHAMP: 2, PRAIRIE: 3, PARC: 3, BROUSSAILLES: 4, FORET: 5, FORET_RESINEUX: 5,
	ZONE_HUMIDE: 6, ROCHE: 6, SABLE: 6, EAU: 7, HAIE: 8, TROTTOIR: 9, CHEMIN: 10, BATI: 11, ROUTE: 12}

## Carte d'occupation actuelle, ou null. Rouge = numéro du sol ; pour les rivières tracées en ligne,
## vert et bleu = sens du courant (128 = immobile), d'après le sens de tracé dans OpenStreetMap (vers l'aval).
var image: Image = null
var _origine := Vector2.ZERO                # coin nord-ouest de la carte (x, z en mètres)
var _centre := Vector2(INF, INF)            # centre voulu de la carte
var _incluses := {}                         # cases déjà présentes dans la carte dessinée
var _a_redessiner := false                  # une case est arrivée ou le joueur s'est éloigné
var _revoir_relief := 0.0                   # secondes avant de redessiner (tuile de relief attendue)
var _dessin_en_cours := false
var _version := 0                           # augmente à chaque téléportation (dessins périmés ignorés)

var _cases := {}                            # Vector2i → Array de formes, ou false si introuvable
var _batis := {}                            # Vector2i → bâtiments de la case (extraits une fois des formes)
var _rues := {}                             # Vector2i → routes de la case : [points (lat, lon), largeur, numéro, boîte (lat, lon)]
var _reperes := {}                          # Vector2i → [latitude, longitude, 0 = vieux centre / 1 = zone commerciale]
var _en_preparation := {}                   # cases en cours de lecture ou d'analyse (dans un fil à part)
var _a_telecharger: Array[Vector2i] = []    # cases en attente de téléchargement
var _echecs := {}                           # Vector2i → nombre d'échecs
var _requete := HTTPRequest.new()           # une seule demande à la fois (service partagé)
var _en_cours := Vector2i.ZERO              # case en cours de téléchargement
var _occupe := false
var _pause := 0.0                           # secondes d'attente avant la prochaine demande
var _vue := SubViewport.new()               # vue cachée où l'on dessine la carte d'occupation
## Forme des côtes : plages en pente douce, côtes rocheuses (cote.gd), utilisée par terrain.hauteur.
var rivage = RIVAGE.new()
var _calcul_rivage := []                    # résultat du calcul fait à part, avant publication

@onready var _terrain = get_parent().get_node("Terrain")
@onready var _tuiles = get_parent().get_node("Tuiles")        # relief réel (pour les cases sans trait de côte)
@onready var _herbe: GeometryInstance3D = get_parent().get_node("Herbe")


func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(DOSSIER)             # crée le dossier de cache si besoin
	_requete.timeout = 180.0                                   # Overpass peut être lent (villes : beaucoup de bâtiments)
	_requete.use_threads = true                                # ne fige pas le jeu pendant la réception
	add_child(_requete)
	_requete.request_completed.connect(_recue)
	_vue.size = Vector2i(COTE, COTE)
	_vue.disable_3d = true                                     # seulement du dessin à plat
	_vue.transparent_bg = false
	_vue.render_target_update_mode = SubViewport.UPDATE_DISABLED   # ne dessine que sur demande
	add_child(_vue)


## Numéro de case (ligne, colonne) qui contient une latitude / longitude.
static func cle_case(lat: float, lon: float) -> Vector2i:
	return Vector2i(floori(lat / CASE_LAT), floori(lon / CASE_LON))


## À appeler à chaque image avec la position du joueur.
func suivre(p: Vector3, delta: float) -> void:
	var c := Vector2(snappedf(p.x, SAUT), snappedf(p.z, SAUT))
	if c != _centre:                                           # le joueur s'est éloigné : on recentre
		_centre = c
		_a_redessiner = true
	var demi := Vector2.ONE * COTE * PAS * 0.5
	var ici := cle_case(TERRAIN_REEL.lat_lon(p.x, p.z).x, TERRAIN_REEL.lat_lon(p.x, p.z).y)
	var voulues := _cases_couvrant(c - demi, c + demi)
	voulues.sort_custom(func(a, b): return (a - ici).length_squared() < (b - ici).length_squared())   # la plus proche d'abord
	for k in voulues:
		_demander(k)
	_telecharger(delta)
	if _revoir_relief > 0.0:                                   # une tuile de relief était attendue
		_revoir_relief -= delta
		if _revoir_relief <= 0.0:
			_a_redessiner = true                               # on redessine avec la tuile arrivée
	if _a_redessiner and not _dessin_en_cours:
		_a_redessiner = false
		_dessiner()


## Oublie la carte (après une téléportation) : les coordonnées du monde ont changé.
func vider() -> void:
	_version += 1
	image = null
	rivage.vider(matieres_vagues())                            # nouvelle origine : distances à refaire
	_incluses.clear()
	_centre = Vector2(INF, INF)
	for m in _materiaux():
		m.set_shader_parameter("occupation_prete", false)


## Numéro du sol en un point du monde (x, z), ou INCONNU.
func classe(x: float, z: float) -> int:
	if image == null:
		return INCONNU
	var px := floori((x - _origine.x) / PAS)
	var py := floori((z - _origine.y) / PAS)
	if px < 0 or py < 0 or px >= COTE or py >= COTE:
		return INCONNU
	return roundi(image.get_pixel(px, py).r * 255.0)


## Sens du courant (x, z, longueur 1) au point du monde donné, ou (0, 0) hors d'une rivière tracée.
func flux(x: float, z: float) -> Vector2:
	if image == null:
		return Vector2.ZERO
	var px := floori((x - _origine.x) / PAS)
	var py := floori((z - _origine.y) / PAS)
	if px < 0 or py < 0 or px >= COTE or py >= COTE:
		return Vector2.ZERO
	var c := image.get_pixel(px, py)
	if roundi(c.r * 255.0) != EAU:
		return Vector2.ZERO
	var f := Vector2(c.g * 255.0 - 128.0, c.b * 255.0 - 128.0) / 127.0
	return f.normalized() if f.length() > 0.3 else Vector2.ZERO


## Vrai quand l'occupation de ce rectangle (mètres) est connue et dessinée, ou introuvable
## (dans ce cas classe() renvoie INCONNU et les arbres suivent l'ancienne règle).
func zone_prete(x0: float, z0: float, x1: float, z1: float) -> bool:
	var toutes_echouees := true
	for k in _cases_couvrant(Vector2(x0, z0), Vector2(x1, z1)):
		if not _cases.has(k):
			return false                                       # encore en attente
		if _cases[k] is Array:
			toutes_echouees = false
			if not _incluses.has(k):
				return false                                   # arrivée mais pas encore dessinée
	if toutes_echouees:
		return true
	return image != null and x0 >= _origine.x and z0 >= _origine.y \
		and x1 <= _origine.x + COTE * PAS and z1 <= _origine.y + COTE * PAS


## Résumé pour l'écran : « sol réel », « sol en chargement » ou « sol inventé ».
func etat_texte(x: float, z: float) -> String:
	var ll := TERRAIN_REEL.lat_lon(x, z)
	var k := cle_case(ll.x, ll.y)
	if not _cases.has(k):
		return "sol réel en chargement"
	if not (_cases[k] is Array):
		return "sol inventé (OpenStreetMap injoignable)"
	return "sol réel" if classe(x, z) != INCONNU else "sol réel en chargement"


# Les matières qui lisent la carte d'occupation : sol proche, sol lointain, herbe, et les deux mers
# (qui s'effacent au-dessus des rivières et des lacs).
func _materiaux() -> Array:
	var liste := [_terrain.materiau, _terrain.materiau_lointain, _herbe.material_override]
	for nom in ["Ocean", "OceanLointain"]:                     # les deux mers, si elles existent
		var mer := get_parent().get_node_or_null(nom) as MeshInstance3D
		if mer != null and mer.mesh != null and mer.mesh.surface_get_material(0) != null:
			liste.append(mer.mesh.surface_get_material(0))     # matière de la mer (dans son maillage)
	return liste


## Matières qui calculent les vagues (vagues.gdshaderinc) : la mer proche, la mer lointaine et les embruns.
func matieres_vagues() -> Array:
	var liste := []
	for nom in ["Ocean", "OceanLointain"]:
		var mer := get_parent().get_node_or_null(nom) as MeshInstance3D
		if mer != null and mer.mesh != null and mer.mesh.surface_get_material(0) is ShaderMaterial:
			liste.append(mer.mesh.surface_get_material(0))
	var embruns := get_parent().get_node_or_null("Embruns") as GPUParticles3D
	if embruns != null and embruns.process_material is ShaderMaterial:
		liste.append(embruns.process_material)
	return liste


# Case sans aucune mer d'après OpenStreetMap (pas de trait de côte, mais quelques formes : banc, rocher,
# chemin…) : OpenStreetMap ne dit pas où est la mer. On la déduit du relief réel (tuiles zoom 13) sur une
# grille de 32 × 32 (environ 100 m) : là où le relief est au niveau de la mer ou dessous, c'est la mer.
# Seulement si la case a beaucoup de « 0 pile » (la mer dans les tuiles) ou de vraies profondeurs (moins
# de -8 m), pour ne pas noyer les polders. Renvoie les bandes de mer (polygones en lat/lon) à dessiner.
# Si une tuile n'est pas encore là, on redessinera la carte dans 2 s (avant 0.42.2 : la mer apparaissait
# et disparaissait selon les tuiles chargées).
func _mer_relief(k: Vector2i, formes: Array) -> Array:
	for f: Array in formes:
		if f[0] == MER:
			return []                                          # la côte est connue dans cette case
	var n := GRILLE_RELIEF
	var dlat := CASE_LAT / n                                   # hauteur d'une maille (degrés)
	var dlon := CASE_LON / n                                   # largeur d'une maille (degrés)
	var basses := PackedByteArray()                            # 1 = maille au niveau de la mer ou dessous
	basses.resize(n * n)
	var signes := 0                                            # mailles qui montrent la mer (0 pile ou profond)
	for j in n:
		for i in n:
			var lat := k.x * CASE_LAT + (j + 0.5) * dlat       # centre de la maille
			var lon := k.y * CASE_LON + (i + 0.5) * dlon
			var etat: int = _tuiles.etat_point(13, lat, lon)   # demande la tuile si elle manque (0 en route, 1 prête, 2 échouée)
			var h := NAN
			if etat == 1:                                      # PRETE dans tuiles.gd
				h = _tuiles.altitude(13, lat, lon)
			elif etat == 2:                                    # ECHOUEE : pas de tuile fine
				h = _tuiles.altitude(10, lat, lon)            # la tuile au large à la place
			if is_nan(h):
				_revoir_relief = 2.0                           # tuile en route : on redessinera
				return []
			if h <= 0.2:
				basses[j * n + i] = 1
			if absf(h) <= 0.05 or h <= -8.0:
				signes += 1
	if signes * 4 < n * n:
		return []                                              # pas assez de signes de mer : on laisse la terre
	var bandes := []
	for j in n:                                                # une bande par suite de mailles basses sur une ligne
		var i := 0
		while i < n:
			if basses[j * n + i] == 0:
				i += 1
				continue
			var debut := i
			while i < n and basses[j * n + i] == 1:
				i += 1
			var sud := k.x * CASE_LAT + j * dlat
			var ouest := k.y * CASE_LON + debut * dlon
			var est := k.y * CASE_LON + i * dlon
			# Un peu plus haute que la maille : pas de fente entre deux lignes.
			bandes.append(PackedVector2Array([Vector2(sud + dlat * 1.02, ouest), Vector2(sud + dlat * 1.02, est), Vector2(sud, est), Vector2(sud, ouest)]))
	return bandes


# Cases qui touchent le rectangle (coin nord-ouest a, coin sud-est b), en mètres.
func _cases_couvrant(a: Vector2, b: Vector2) -> Array:
	var no := TERRAIN_REEL.lat_lon(a.x, a.y)                    # nord-ouest : latitude haute, longitude basse
	var se := TERRAIN_REEL.lat_lon(b.x, b.y)                    # sud-est : latitude basse, longitude haute
	var k0 := cle_case(se.x, no.y)
	var k1 := cle_case(no.x, se.y)
	var liste := []
	for i in range(k0.x, k1.x + 1):
		for j in range(k0.y, k1.y + 1):
			liste.append(Vector2i(i, j))
	return liste


# Charge une case depuis le disque (dans un fil à part), sinon la met en file de téléchargement.
func _demander(k: Vector2i) -> void:
	if _cases.has(k) or _en_preparation.has(k) or _a_telecharger.has(k) or (_occupe and _en_cours == k):
		return                                                 # déjà connue ou en route
	var fichier := DOSSIER + "%s_%d_%d.bin" % [VERSION_CACHE, k.x, k.y]
	if FileAccess.file_exists(fichier):
		_en_preparation[k] = true
		WorkerThreadPool.add_task(_lire_fichier.bind(k, fichier))   # lecture sans figer le jeu
	else:
		_a_telecharger.append(k)


# (Fil à part) Lit une case gardée sur le disque.
func _lire_fichier(k: Vector2i, fichier: String) -> void:
	var f := FileAccess.open(fichier, FileAccess.READ)
	var formes = f.get_var() if f != null else null
	call_deferred("_case_lue", k, formes, fichier)


# (Fil principal) Une case lue sur le disque est prête, ou le fichier était abîmé.
func _case_lue(k: Vector2i, formes, fichier: String) -> void:
	_en_preparation.erase(k)
	if formes is Array:
		_cases[k] = formes
		_a_redessiner = true
	else:
		DirAccess.remove_absolute(fichier)                     # fichier abîmé : on retélécharge
		_a_telecharger.append(k)


# Envoie la demande suivante à Overpass, une à la fois, avec une pause entre deux.
func _telecharger(delta: float) -> void:
	_pause = maxf(0.0, _pause - delta)
	if _occupe or _pause > 0.0 or _a_telecharger.is_empty():
		return
	var k: Vector2i = _a_telecharger.pop_front()
	_occupe = true
	_en_cours = k
	var entetes := PackedStringArray(["Content-Type: application/x-www-form-urlencoded", "User-Agent: GodHorizon (jeu personnel, Godot)"])
	if _requete.request(ADRESSE, entetes, HTTPClient.METHOD_POST, "data=" + _requete_osm(k).uri_encode()) != OK:
		_echec(k)


# Texte de la demande Overpass pour une case : tout ce qui couvre le sol, les routes, les haies et l'eau.
func _requete_osm(k: Vector2i) -> String:
	var b := "(%.5f,%.5f,%.5f,%.5f)" % [k.x * CASE_LAT, k.y * CASE_LON, (k.x + 1) * CASE_LAT, (k.y + 1) * CASE_LON]  # sud, ouest, nord, est
	var naturel := "[natural~\"^(wood|scrub|heath|grassland|water|wetland|beach|sand|bare_rock|scree)$\"]"
	return "[out:json][timeout:180];(" \
		+ "way[landuse]" + b + ";relation[landuse]" + b + ";" \
		+ "way" + naturel + b + ";relation" + naturel + b + ";" \
		+ "way[leisure~\"^(park|garden|golf_course|pitch|playground)$\"]" + b + ";" \
		+ "way[waterway~\"^(river|stream|canal|riverbank)$\"]" + b + ";" \
		+ "way[highway]" + b + ";way[barrier~\"^(hedge|wall|fence|retaining_wall)$\"]" + b + ";" \
		+ "way[natural=coastline]" + b + ";way[building]" + b + ";" \
		+ ");out geom;"


# Réponse d'Overpass : l'analyse se fait dans un fil à part (gros fichiers en ville).
func _recue(resultat: int, code: int, _entetes: PackedStringArray, corps: PackedByteArray) -> void:
	_occupe = false
	var k := _en_cours
	if resultat == HTTPRequest.RESULT_SUCCESS and code == 200:
		_en_preparation[k] = true
		WorkerThreadPool.add_task(_analyser.bind(k, corps))
		_pause = 1.0                                           # politesse envers le service
	else:
		_echec(k)


# (Fil à part) Transforme la réponse en formes, et la garde sur le disque si elle est bonne.
func _analyser(k: Vector2i, corps: PackedByteArray) -> void:
	var formes = _lire_osm(corps.get_string_from_utf8(), k)
	if formes is Array:
		var f := FileAccess.open(DOSSIER + "%s_%d_%d.bin" % [VERSION_CACHE, k.x, k.y], FileAccess.WRITE)
		if f != null:
			f.store_var(formes)                                # gardée pour la prochaine fois
	call_deferred("_case_analysee", k, formes)


# (Fil principal) Résultat de l'analyse.
func _case_analysee(k: Vector2i, formes) -> void:
	_en_preparation.erase(k)
	if formes is Array:
		_cases[k] = formes
		_a_redessiner = true
	else:
		_echec(k)


# Échec : on réessaie plus tard (le service est souvent chargé), puis on abandonne après 3 essais.
func _echec(k: Vector2i) -> void:
	_occupe = false
	var n: int = _echecs.get(k, 0) + 1
	_echecs[k] = n
	if n >= 3:
		_cases[k] = false                                      # introuvable : sol inventé ici
		_a_redessiner = true
	else:
		_a_telecharger.append(k)
	_pause = 10.0 * n                                          # 10 s, puis 20 s d'attente


# Lit le texte JSON d'Overpass. Renvoie un tableau de formes [sol, ligne ?, largeur (m), points, numéro OSM],
# ou null si la réponse est illisible. Les points sont des Vector2(latitude, longitude).
# La mer de la case (d'après le trait de côte) vient en premier, pour être dessinée sous tout le reste.
func _lire_osm(texte: String, k: Vector2i):
	var json = JSON.parse_string(texte)
	if typeof(json) != TYPE_DICTIONARY or not json.has("elements"):
		return null
	if str(json.get("remark", "")).contains("error"):          # Overpass a manqué de temps ou de mémoire :
		return null                                            # réponse incomplète, on réessaiera (pas gardée)
	var formes := []
	var cotes := []                                            # morceaux du trait de côte
	for el in json["elements"]:
		var etiquettes: Dictionary = el.get("tags", {})
		if el.get("type") == "way" and str(etiquettes.get("natural", "")) == "coastline":
			var trace := _points(el.get("geometry", []))
			if trace.size() >= 2:
				cotes.append(trace)                            # trait de côte : traité à part
			continue
		var regle := _classer(el.get("tags", {}))              # [sol, ligne ?, largeur] ou vide
		if regle.is_empty():
			continue
		var id: int = int(el.get("id", 0))
		if el.get("type") == "way":
			var pts := _points(el.get("geometry", []))
			if regle[0] == CHEMIN and _longueur(pts) < 80.0:
				continue                                   # bout de chemin isolé : ignoré
			if pts.size() >= (2 if regle[1] else 3):
				if regle[0] == BATI:                       # bâtiment : genre remarquable et nom en plus
					formes.append([regle[0], regle[1], regle[2], pts, id, _monument(etiquettes), str(etiquettes.get("name", ""))])
				else:
					formes.append([regle[0], regle[1], regle[2], pts, id])
		elif el.get("type") == "relation" and not regle[1]:    # surface en plusieurs morceaux
			var dehors := []                                   # contours extérieurs
			var dedans := []                                   # trous (clairières, îles)
			for m in el.get("members", []):
				if m.get("type") != "way":
					continue
				var pts := _points(m.get("geometry", []))
				if pts.size() >= 2:
					(dedans if m.get("role") == "inner" else dehors).append(pts)
			for anneau in _anneaux(dehors):
				formes.append([regle[0], false, 0.0, anneau, id])
			for anneau in _anneaux(dedans):                    # un trou devient de la prairie, dessinée juste après
				formes.append([PRAIRIE, false, 0.0, anneau, id])
	var tout := _mer(k, cotes, formes.is_empty())              # la mer d'abord (dessinée dessous)
	tout.append_array(formes)
	return tout


# ---------- Mer d'une case, d'après le trait de côte d'OpenStreetMap ----------
# Dans OpenStreetMap, le trait de côte est tracé terre à gauche, mer à droite. On le coupe au bord
# de la case, puis on referme chaque morceau en suivant le bord de la case dans le sens des aiguilles
# d'une montre : on obtient les surfaces de mer. Les îles entières dans la case redeviennent de la terre.
# Sans trait de côte : une case vide (aucune route, aucun champ…) est en pleine mer, sinon c'est la terre.
# Si le trait de côte est incohérent, toute la case est « mer » sous les autres sols (comme avant 0.14.0).
# Calculs en Vector2(longitude, latitude) = (x vers l'est, y vers le nord). Renvoie des formes.
func _mer(k: Vector2i, cotes: Array, case_vide: bool) -> Array:
	var r := Rect2(k.y * CASE_LON, k.x * CASE_LAT, CASE_LON, CASE_LAT)   # la case (ouest, sud, largeur, hauteur)
	var toute := [[MER, false, 0.0, _vers_lat_lon(PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)])), 0]]
	var morceaux := []                                         # morceaux de côte qui traversent la case
	var iles := []                                             # îles entières dans la case
	for chaine in _chaines(cotes):
		var xy := PackedVector2Array()
		for p in chaine:
			xy.append(Vector2(p.y, p.x))                       # (latitude, longitude) → (x, y)
		if xy[0] == xy[xy.size() - 1]:                         # tracé fermé (une île)
			var dehors := -1                                   # un point hors de la case ?
			for i in xy.size():
				if not r.has_point(xy[i]):
					dehors = i
					break
			if dehors == -1:
				iles.append(chaine)                            # île entière dans la case
				continue
			var tour := xy.slice(dehors, xy.size() - 1)        # on fait partir le tour d'un point dehors
			tour.append_array(xy.slice(0, dehors + 1))
			xy = tour
		var coupes = _couper(xy, r)
		if coupes == null:
			return toute                                       # tracé incohérent : toute la case en mer
		morceaux.append_array(coupes)
	var formes := []
	if morceaux.is_empty():
		if iles.is_empty() and not case_vide:
			return []                                          # case à terre, sans mer
		formes = toute.duplicate()                             # pleine mer (avec peut-être des îles)
	else:
		var surfaces = _refermer(morceaux, r)
		if surfaces == null:
			return toute
		for surface in surfaces:
			formes.append([MER, false, 0.0, _vers_lat_lon(surface), 0])
	for ile in iles:
		formes.append([PRAIRIE, false, -1.0, ile, 0])          # largeur -1 : dessinée au niveau du fond
	return formes


# Recolle les morceaux du trait de côte bout à bout, dans leur sens de tracé.
func _chaines(cotes: Array) -> Array:
	var restants := cotes.duplicate()
	var chaines := []
	while not restants.is_empty():
		var c: PackedVector2Array = restants.pop_back()
		var progres := true
		while progres and c[0] != c[c.size() - 1]:            # pas encore fermée
			progres = false
			for i in restants.size():
				var m: PackedVector2Array = restants[i]
				if m[0] == c[c.size() - 1]:                    # continue après la fin
					c.append_array(m.slice(1))
				elif m[m.size() - 1] == c[0]:                  # vient avant le début
					var debut := m.duplicate()
					debut.append_array(c.slice(1))
					c = debut
				else:
					continue
				restants.remove_at(i)
				progres = true
				break
		chaines.append(c)
	return chaines


# Coupe un tracé (qui commence hors de la case) au bord de la case. Renvoie les morceaux à l'intérieur,
# chacun entrant et sortant par le bord, ou null si le tracé commence ou finit dans la case.
func _couper(xy: PackedVector2Array, r: Rect2):
	if r.has_point(xy[0]):
		return null                                            # commence dans la case : incohérent
	var morceaux := []
	var courant := PackedVector2Array()
	var dedans := false
	for i in range(1, xy.size()):
		var a := xy[i - 1]
		var b := xy[i]
		var t := _traverse(a, b, r)                            # (entrée, sortie) le long du segment
		if dedans:
			if r.has_point(b):
				courant.append(b)                              # reste dans la case
			else:
				courant.append(a.lerp(b, t.y))                 # sort par le bord
				morceaux.append(courant)
				courant = PackedVector2Array()
				dedans = false
		elif t.x >= 0.0:                                       # le segment touche la case
			courant = PackedVector2Array([a.lerp(b, t.x)])     # entre par le bord
			if r.has_point(b):
				courant.append(b)
				dedans = true
			else:
				courant.append(a.lerp(b, t.y))                 # la traverse d'un coup
				morceaux.append(courant)
				courant = PackedVector2Array()
	if dedans:
		return null                                            # finit dans la case : incohérent
	return morceaux


# Partie d'un segment a → b dans la case (méthode de Liang-Barsky) : (début, fin) entre 0 et 1, ou (-1, -1).
func _traverse(a: Vector2, b: Vector2, r: Rect2) -> Vector2:
	var t0 := 0.0
	var t1 := 1.0
	var d := b - a
	var p := [-d.x, d.x, -d.y, d.y]                            # sens par rapport aux 4 bords
	var q := [a.x - r.position.x, r.end.x - a.x, a.y - r.position.y, r.end.y - a.y]   # distances aux 4 bords
	for i in 4:
		if p[i] == 0.0:
			if q[i] < 0.0:
				return Vector2(-1.0, -1.0)                     # parallèle au bord et dehors
		else:
			var t: float = q[i] / p[i]
			if p[i] < 0.0:
				t0 = maxf(t0, t)                               # entre plus tard
			else:
				t1 = minf(t1, t)                               # sort plus tôt
	if t0 > t1:
		return Vector2(-1.0, -1.0)                             # ne touche pas la case
	return Vector2(t0, t1)


# Position d'un point du bord de la case, mesurée en tournant dans le sens des aiguilles d'une montre
# depuis le coin nord-ouest : bord nord vers l'est, bord est vers le sud, bord sud vers l'ouest, bord ouest vers le nord.
func _position_bord(p: Vector2, r: Rect2) -> float:
	var w := r.size.x
	var h := r.size.y
	var ecarts := [absf(p.y - r.end.y), absf(p.x - r.end.x), absf(p.y - r.position.y), absf(p.x - r.position.x)]
	var bord := ecarts.find(ecarts.min())                      # bord le plus proche
	match bord:
		0: return p.x - r.position.x                           # nord
		1: return w + (r.end.y - p.y)                          # est
		2: return w + h + (r.end.x - p.x)                      # sud
	return 2.0 * w + h + (p.y - r.position.y)                  # ouest


# Referme les morceaux de côte en surfaces de mer : après la sortie d'un morceau, on suit le bord dans le
# sens des aiguilles d'une montre (la mer reste à droite) jusqu'à l'entrée du morceau suivant.
func _refermer(morceaux: Array, r: Rect2):
	var perimetre := 2.0 * (r.size.x + r.size.y)
	var coins := [[0.0, Vector2(r.position.x, r.end.y)], [r.size.x, r.end],       # nord-ouest, nord-est
		[r.size.x + r.size.y, Vector2(r.end.x, r.position.y)], [2.0 * r.size.x + r.size.y, r.position]]   # sud-est, sud-ouest
	var restants := morceaux.duplicate()
	var surfaces := []
	while not restants.is_empty():
		var premier: PackedVector2Array = restants.pop_back()
		var courant := premier
		var surface := PackedVector2Array()
		for garde in 1000:                                     # sécurité contre une boucle sans fin
			surface.append_array(courant)
			var sortie := _position_bord(courant[courant.size() - 1], r)
			var suivant := -1                                  # -1 = on revient au premier morceau
			var ecart := fposmod(_position_bord(premier[0], r) - sortie, perimetre)
			for i in restants.size():
				var e := fposmod(_position_bord(restants[i][0], r) - sortie, perimetre)
				if e < ecart:
					ecart = e
					suivant = i
			var passes := []                                   # coins rencontrés en chemin, dans l'ordre
			for c in coins:
				var e := fposmod(c[0] - sortie, perimetre)
				if e > 0.0 and e < ecart:
					passes.append([e, c[1]])
			passes.sort_custom(func(a, b): return a[0] < b[0])
			for c in passes:
				surface.append(c[1])
			if suivant == -1:
				break                                          # surface refermée
			courant = restants[suivant]
			restants.remove_at(suivant)
			if garde == 999:
				return null
		if surface.size() >= 3:
			surfaces.append(surface)
	return surfaces


# Points (x = longitude, y = latitude) → Vector2(latitude, longitude), comme les autres formes.
func _vers_lat_lon(xy: PackedVector2Array) -> PackedVector2Array:
	var ll := PackedVector2Array()
	for p in xy:
		ll.append(Vector2(p.y, p.x))
	return ll


# Longueur approximative d'une ligne (mètres).
func _longueur(pts: PackedVector2Array) -> float:
	var total := 0.0
	for i in range(1, pts.size()):
		var d := pts[i] - pts[i - 1]
		total += Vector2(d.x * 111320.0, d.y * 111320.0 * cos(deg_to_rad(pts[i].x))).length()
	return total


# Liste de points OSM [{lat, lon}, …] → PackedVector2Array(latitude, longitude).
func _points(geometrie) -> PackedVector2Array:
	var pts := PackedVector2Array()
	if not (geometrie is Array):
		return pts
	for g in geometrie:
		if g is Dictionary and g.has("lat") and g.has("lon"):
			pts.append(Vector2(float(g["lat"]), float(g["lon"])))
	return pts


# Recolle les morceaux de contour d'une relation (souvent coupés en plusieurs chemins) en anneaux fermés.
func _anneaux(morceaux: Array) -> Array:
	var restants := morceaux.duplicate()
	var anneaux := []
	while not restants.is_empty():
		var anneau: PackedVector2Array = restants.pop_back()
		var progres := true
		while anneau[0] != anneau[anneau.size() - 1] and progres:   # pas encore fermé
			progres = false
			for i in restants.size():
				var m: PackedVector2Array = restants[i]
				var inverse := m.duplicate()
				inverse.reverse()
				if m[0] == anneau[anneau.size() - 1]:          # se colle à la fin, dans le bon sens
					anneau.append_array(m.slice(1))
				elif inverse[0] == anneau[anneau.size() - 1]:  # se colle à la fin, à l'envers
					anneau.append_array(inverse.slice(1))
				elif m[m.size() - 1] == anneau[0]:             # se colle au début
					var debut := m.duplicate()
					debut.append_array(anneau.slice(1))
					anneau = debut
				elif inverse[inverse.size() - 1] == anneau[0]: # se colle au début, à l'envers
					inverse.append_array(anneau.slice(1))
					anneau = inverse
				else:
					continue
				restants.remove_at(i)
				progres = true
				break
		if anneau.size() >= 3:
			anneaux.append(anneau)
	return anneaux


# Règle de classement d'un objet OSM selon ses étiquettes : [sol, ligne ?, largeur en mètres], ou [] à ignorer.
func _classer(tags: Dictionary) -> Array:
	if tags.has("building"):
		var genre := str(tags["building"])
		if genre in ["no", "roof", "carport", "ruins", "construction", "collapsed"]:
			return []                                          # pas de murs (auvent, ruine, chantier)
		return [BATI, false, _hauteur_batiment(tags, genre)]
	if tags.has("highway"):
		if str(tags.get("tunnel", "no")) != "no" or str(tags.get("area", "no")) == "yes":
			return []                                          # sous terre, ou place piétonne
		match str(tags["highway"]):
			"motorway", "trunk", "primary", "motorway_link", "trunk_link", "primary_link":
				return [ROUTE, true, 10.0]
			"secondary", "tertiary", "secondary_link", "tertiary_link":
				return [ROUTE, true, 7.0]
			"residential", "living_street":
				return [ROUTE, true, LARGEUR_RUE]                  # rue de quartier : trottoirs de chaque côté
			"unclassified", "road":
				return [ROUTE, true, 5.0]                          # petite route de campagne, sans trottoir
			"track":
				return [CHEMIN, true, 3.0]
			"path", "bridleway":
				return [CHEMIN, true, 1.5]
		return []                                          # allées privées, trottoirs, escaliers… : ignorés (bouts sans issue)
	if tags.has("waterway"):
		if str(tags.get("tunnel", "no")) != "no":
			return []                                          # buse ou canal souterrain
		var w := str(tags["waterway"])
		if w == "riverbank":
			return [EAU, false, 0.0]                           # ancienne façon de dessiner une rivière large
		var largeur: float = {"river": 15.0, "canal": 10.0, "stream": 3.0}.get(w, 0.0)
		var indiquee := str(tags.get("width", "")).to_float()  # largeur réelle si elle est notée
		if indiquee > 0.0:
			largeur = indiquee
		return [EAU, true, largeur] if largeur > 0.0 else []
	var barriere := str(tags.get("barrier", ""))
	if barriere == "hedge":
		return [HAIE, true, 3.0]
	if barriere in ["wall", "retaining_wall", "fence"]:
		var h := str(tags.get("height", "")).to_float()        # hauteur notée dans OpenStreetMap, sinon habituelle
		if h <= 0.0:
			h = 1.0 if barriere == "retaining_wall" else 1.2
		return [CLOTURE if barriere == "fence" else MURET, true, clampf(h, 0.4, 3.0)]
	var resineux := str(tags.get("leaf_type", "")) == "needleleaved"   # forêt de conifères ?
	match str(tags.get("natural", "")):
		"wood":
			return [FORET_RESINEUX if resineux else FORET, false, 0.0]
		"scrub", "heath":
			return [BROUSSAILLES, false, 0.0]
		"grassland":
			return [PRAIRIE, false, 0.0]
		"water":
			return [EAU, false, 0.0]
		"wetland":
			return [ZONE_HUMIDE, false, 0.0]
		"beach", "sand":
			return [SABLE, false, 0.0]
		"bare_rock", "scree":
			return [ROCHE, false, 0.0]
	match str(tags.get("landuse", "")):
		"forest":
			return [FORET_RESINEUX if resineux else FORET, false, 0.0]
		"farmland", "vineyard", "allotments", "plant_nursery":
			return [CHAMP, false, 0.0]
		"meadow", "village_green":
			return [PRAIRIE, false, 0.0]
		"grass", "cemetery", "recreation_ground", "orchard":
			return [PARC, false, 0.0]
		"residential", "commercial", "industrial", "retail", "railway", "construction", "garages", "brownfield", "military", "farmyard", "education", "religious":
			return [VILLE, false, 0.0]
		"quarry", "landfill":
			return [ROCHE, false, 0.0]
		"reservoir", "basin":
			return [EAU, false, 0.0]
	if str(tags.get("leisure", "")) in ["park", "garden", "golf_course", "pitch", "playground"]:
		return [PARC, false, 0.0]
	return []


# Genre remarquable d'un bâtiment d'après ses étiquettes OpenStreetMap (MONU_*), pour se repérer.
func _monument(tags: Dictionary) -> int:
	var b := str(tags.get("building", ""))
	var lieu := str(tags.get("amenity", ""))
	var religion := str(tags.get("religion", ""))
	if str(tags.get("man_made", "")) == "lighthouse" or b == "lighthouse":
		return MONU_PHARE
	if str(tags.get("man_made", "")) == "water_tower" or b == "water_tower":
		return MONU_CHATEAU_EAU
	if b == "mosque" or (lieu == "place_of_worship" and religion == "muslim"):
		return MONU_MOSQUEE
	if b in ["church", "cathedral", "chapel", "basilica"] or (lieu == "place_of_worship" and religion in ["christian", ""]):
		return MONU_EGLISE
	if str(tags.get("historic", "")) in ["castle", "fort", "citywalls"] or b in ["castle", "fortress"] or tags.has("castle_type"):
		return MONU_CHATEAU
	if lieu == "townhall" or b == "townhall":
		return MONU_MAIRIE
	if str(tags.get("tourism", "")) == "museum":
		return MONU_MUSEE
	if b == "train_station" or str(tags.get("railway", "")) == "station":
		return MONU_GARE
	if lieu == "hospital" or b == "hospital":
		return MONU_HOPITAL
	if lieu in ["school", "college", "university", "kindergarten"] or b in ["school", "college", "university", "kindergarten"]:
		return MONU_ECOLE
	if str(tags.get("shop", "")) in ["mall", "supermarket", "department_store", "doityourself", "hardware", "furniture", "garden_centre"] or b in ["supermarket", "retail", "commercial"]:
		return MONU_COMMERCE                                   # trié encore par la taille au moment de construire
	return MONU_AUCUN


# Hauteur totale d'un bâtiment (m) : notée dans OpenStreetMap, sinon d'après les étages, sinon selon son genre.
func _hauteur_batiment(tags: Dictionary, genre: String) -> float:
	var h := str(tags.get("height", "")).to_float()        # « 12 » ou « 12 m »
	if h > 0.0:
		return clampf(h, 2.5, 300.0)
	var niveaux := str(tags.get("building:levels", "")).to_float()
	if niveaux > 0.0:
		return niveaux * 3.0 + 2.0                         # 3 m par étage, plus le toit
	match genre:
		"garage", "garages", "shed", "hut", "kiosk", "greenhouse", "cabin", "toilets":
			return 3.0                                     # petites constructions
		"apartments", "hotel", "hospital", "dormitory":
			return 13.0                                    # immeuble de 4 étages
		"church", "cathedral", "chapel":
			return 14.0
		"industrial", "warehouse", "retail", "commercial", "supermarket", "office", "school", "farm_auxiliary", "barn":
			return 8.0
	return 7.0                                             # maison avec étage sous les combles


## Repères de quartier autour du rectangle (mètres) : [position (x, z), genre], genre 0 = vieux centre
## (église, mairie, château, musée), 1 = zone commerciale ou industrielle (grande surface, bâtiment > 1 200 m²).
## Sert à vieillir les maisons selon le quartier (batiments.gd).
func reperes_dans(x0: float, z0: float, x1: float, z1: float) -> Array:
	var liste := []
	for k in _cases_couvrant(Vector2(x0, z0), Vector2(x1, z1)):
		if not (_cases.get(k) is Array):
			continue
		if not _reperes.has(k):                                # première fois : on cherche les repères de la case
			var r := []
			for f in _cases[k]:
				if f[0] != BATI or f.size() < 6:
					continue
				var pts: PackedVector2Array = f[3]
				var genre := -1
				if f[5] in [MONU_EGLISE, MONU_MAIRIE, MONU_CHATEAU, MONU_MUSEE]:
					genre = 0
				elif f[5] == MONU_COMMERCE or _aire_m2(pts) > 1200.0:
					genre = 1
				if genre >= 0:
					r.append([pts[0].x, pts[0].y, genre])
			_reperes[k] = r
		for r in _reperes[k]:
			liste.append([TERRAIN_REEL.xz(r[0], r[1]), r[2]])
	return liste


## Routes et rues (pas les chemins) qui passent dans le rectangle (mètres), élargi de 20 m :
## [[tracé (x, z), largeur (m), numéro OSM], …], chaque route une seule fois, tracé complet.
## Sert aux lampadaires et au mobilier urbain (lampadaires.gd, mobilier.gd).
func rues_dans(x0: float, z0: float, x1: float, z1: float) -> Array:
	var liste := []
	var vus := {}                                              # une route peut être dans deux cases
	var no := TERRAIN_REEL.lat_lon(x0 - 20.0, z0 - 20.0)       # coin nord-ouest (latitude haute, longitude basse)
	var se := TERRAIN_REEL.lat_lon(x1 + 20.0, z1 + 20.0)       # coin sud-est
	var cadre := Rect2(se.x, no.y, no.x - se.x, se.y - no.y)   # rectangle en (latitude, longitude)
	for k in _cases_couvrant(Vector2(x0, z0), Vector2(x1, z1)):
		if not (_cases.get(k) is Array):
			continue
		if not _rues.has(k):                                   # première fois : on trie les routes de la case
			var r := []
			for f in _cases[k]:
				if f[0] != ROUTE or not f[1]:
					continue
				var pts: PackedVector2Array = f[3]
				var boite := Rect2(pts[0], Vector2.ZERO)
				for p in pts:
					boite = boite.expand(p)                    # boîte englobante du tracé
				r.append([pts, f[2], f[4], boite])
			_rues[k] = r
		for r in _rues[k]:
			if vus.has(r[2]) or not (r[3] as Rect2).grow(0.00001).intersects(cadre):
				continue                                       # déjà vue, ou loin du rectangle
			vus[r[2]] = true
			var trace := PackedVector2Array()
			for ll in r[0]:
				trace.append(TERRAIN_REEL.xz(ll.x, ll.y))      # latitude, longitude → mètres
			liste.append([trace, r[1], r[2]])
	return liste


# Aire approchée (m²) d'un contour en (latitude, longitude).
static func _aire_m2(pts: PackedVector2Array) -> float:
	var a := 0.0
	var kx := 111320.0 * cos(deg_to_rad(pts[0].x))            # mètres par degré de longitude ici
	for i in pts.size():
		var p := pts[i]
		var q := pts[(i + 1) % pts.size()]
		a += (p.y * kx) * (q.x * 111320.0) - (q.y * kx) * (p.x * 111320.0)
	return absf(a) * 0.5


## Bâtiments dont le premier point est dans le rectangle (mètres) : [[contour (x, z), hauteur, numéro], …].
func batiments_dans(x0: float, z0: float, x1: float, z1: float) -> Array:
	var liste := []
	var vus := {}                                              # un bâtiment peut être dans deux cases
	for k in _cases_couvrant(Vector2(x0, z0), Vector2(x1, z1)):
		if not (_cases.get(k) is Array):
			continue
		if not _batis.has(k):                                  # première fois : on trie les formes
			var b := []
			for f in _cases[k]:
				if f[0] == BATI or f[0] == MURET or f[0] == CLOTURE:
					b.append(f)                                # bâtiments, murets, clôtures
			_batis[k] = b
		for f in _batis[k]:
			if vus.has(f[4]):
				continue
			var pts: PackedVector2Array = f[3]
			var debut: Vector2 = TERRAIN_REEL.xz(pts[0].x, pts[0].y)
			if debut.x < x0 or debut.x >= x1 or debut.y < z0 or debut.y >= z1:
				continue                                       # appartient à un autre morceau
			vus[f[4]] = true
			var contour := PackedVector2Array()
			for ll in pts:
				contour.append(TERRAIN_REEL.xz(ll.x, ll.y))    # latitude, longitude → mètres
			# contour, hauteur, numéro OSM, genre, bâtiment remarquable, nom
			liste.append([contour, f[2], f[4], f[0], f[5] if f.size() > 5 else MONU_AUCUN, f[6] if f.size() > 6 else ""])
	return liste


# Dessine la carte d'occupation autour du centre voulu, avec toutes les cases déjà connues.
func _dessiner() -> void:
	_dessin_en_cours = true
	var version := _version
	for enfant in _vue.get_children():
		enfant.free()                                          # efface l'ancien dessin
	var origine := _centre - Vector2.ONE * COTE * PAS * 0.5
	var fond := ColorRect.new()                                # partout : « inconnu » au départ
	fond.color = Color8(INCONNU, 0, 0)
	fond.size = Vector2(COTE, COTE)
	fond.z_index = -10
	_vue.add_child(fond)
	var rivieres := Rivieres.new()                             # rivières en ligne, avec le sens du courant
	rivieres.z_index = 13                                      # au-dessus des routes
	_vue.add_child(rivieres)
	var incluses := {}
	var vus := {}                                              # objets déjà dessinés (présents dans deux cases)
	for k in _cases_couvrant(origine, origine + Vector2.ONE * COTE * PAS):
		if not _cases.has(k):
			continue
		incluses[k] = true
		if not (_cases[k] is Array):
			continue                                           # case introuvable : reste « inconnu »
		# Fond de la case : prairie là où OpenStreetMap ne dit rien.
		var coins := PackedVector2Array([Vector2(k.x + 1, k.y), Vector2(k.x + 1, k.y + 1), Vector2(k.x, k.y + 1), Vector2(k.x, k.y)])
		for i in 4:
			coins[i] = Vector2(coins[i].x * CASE_LAT, coins[i].y * CASE_LON)
		_polygone(_en_points(coins, origine), PRAIRIE, NIVEAU_FOND)   # sous la mer, toujours
		# Case sans trait de côte mais avec quelques formes (banc de sable, récif, chemin…) : la mer vient
		# du relief réel, maille par maille (avant 0.42.1 : prairie, fond de baie à sec, sans eau).
		for bande: PackedVector2Array in _mer_relief(k, _cases[k]):
			_polygone(_en_points(bande, origine), MER, PRIORITES[MER])
		for f in _cases[k]:
			var pts: PackedVector2Array = f[3]
			var marque := "%d_%d_%s" % [f[4], f[0], str(pts[0])]
			if vus.has(marque):
				continue
			vus[marque] = true
			var ecran := _en_points(pts, origine)
			var sol: int = f[0]
			if f[1] and sol == EAU:                            # rivière : le sens de tracé donne le courant
				rivieres.ajouter(ecran, maxf(1.5, f[2] / PAS))
			elif sol == MURET or sol == CLOTURE:
				continue                                       # murets et clôtures : en 3D seulement (batiments.gd)
			elif f[1]:                                         # ligne : route, chemin, haie
				_ligne(ecran, sol, maxf(1.2, f[2] / PAS), PRIORITES[sol])
				if sol == ROUTE and f[2] == LARGEUR_RUE:       # rue de quartier : trottoirs dessous, qui dépassent
					_ligne(ecran, TROTTOIR, (f[2] + 2.0 * LARGEUR_TROTTOIR) / PAS, PRIORITES[TROTTOIR])
			else:                                              # surface
				if ecran[0] == ecran[ecran.size() - 1]:
					ecran.remove_at(ecran.size() - 1)         # le dernier point répète le premier
				if sol == MER and Geometry2D.triangulate_polygon(ecran).is_empty():
					ecran = _en_points(coins, origine)        # mer trop compliquée à dessiner : toute la case
				_polygone(ecran, sol, NIVEAU_ILE if f[2] < 0.0 else PRIORITES[sol])   # largeur -1 : île, juste au-dessus de la mer
				if (sol == CHAMP or sol == PRAIRIE) and f[2] >= 0.0:   # bocage : une haie autour des champs et des prés (pas des îles)
					var tour := ecran.duplicate()
					tour.append(ecran[0])
					_ligne(tour, HAIE, 1.5, PRIORITES[HAIE])   # haie de 3 m
	_vue.render_target_update_mode = SubViewport.UPDATE_ONCE  # la carte graphique dessine une fois
	await RenderingServer.frame_post_draw                      # attend la fin du dessin
	if version != _version:                                    # téléportation pendant le dessin : périmé
		_dessin_en_cours = false
		return
	var img := _vue.get_texture().get_image()                  # récupère le dessin
	img.convert(Image.FORMAT_RGB8)                             # sol + sens du courant (pour le terrain)
	# Forme des côtes (distance au trait de côte, genre de rivage) : calculée à part, puis publiée en même
	# temps que la carte, pour que le terrain ne voie jamais l'une sans l'autre.
	var tache := WorkerThreadPool.add_task(func(): _calcul_rivage = RIVAGE.preparer(img, origine, COTE, PAS))
	while not WorkerThreadPool.is_task_completed(tache):
		await get_tree().process_frame                         # le jeu continue pendant le calcul
	WorkerThreadPool.wait_for_task_completion(tache)
	if version != _version:                                    # téléportation pendant le calcul : périmé
		_dessin_en_cours = false
		return
	rivage.publier(_calcul_rivage, matieres_vagues())
	image = img
	_origine = origine
	_incluses = incluses
	var pour_shaders := img.duplicate()
	pour_shaders.convert(Image.FORMAT_R8)                      # les shaders n'ont besoin que du sol
	var tex := ImageTexture.create_from_image(pour_shaders)
	for m in _materiaux():
		m.set_shader_parameter("carte_occupation", tex)
		m.set_shader_parameter("origine_occupation", origine)
		m.set_shader_parameter("pas_occupation", PAS)
		m.set_shader_parameter("cote_occupation", COTE)
		m.set_shader_parameter("occupation_prete", true)
	_dessin_en_cours = false


# Latitudes / longitudes → points de la carte d'occupation (pixels).
func _en_points(ll: PackedVector2Array, origine: Vector2) -> PackedVector2Array:
	var pts := PackedVector2Array()
	pts.resize(ll.size())
	for i in ll.size():
		pts[i] = (TERRAIN_REEL.xz(ll[i].x, ll[i].y) - origine) / PAS
	return pts


# Surface pleine d'un sol, dessinée au niveau de priorité donné.
func _polygone(pts: PackedVector2Array, sol: int, niveau: int) -> void:
	if pts.size() < 3:
		return
	var p := Polygon2D.new()
	p.polygon = pts
	p.color = Color8(sol, 0, 0)                                # le numéro du sol est rangé dans le rouge
	p.z_index = niveau
	_vue.add_child(p)


# Ligne d'un sol (route, rivière…), largeur en points de carte.
func _ligne(pts: PackedVector2Array, sol: int, largeur: float, niveau: int) -> void:
	var l := Line2D.new()
	l.points = pts
	l.width = largeur
	l.default_color = Color8(sol, 0, 0)
	l.antialiased = false                                      # bords nets : un numéro exact par point
	l.joint_mode = Line2D.LINE_JOINT_ROUND
	l.z_index = niveau
	_vue.add_child(l)


# Rivières tracées en ligne : chaque segment est dessiné avec le sens du courant dans le vert et le bleu.
class Rivieres extends Node2D:
	const EAU := 10                                            # même numéro que dans occupation.gd
	var _segments := []                                        # [début, fin, largeur, couleur]

	## Ajoute une rivière (points dans le sens du courant, vers l'aval) et sa largeur en points de carte.
	func ajouter(pts: PackedVector2Array, largeur: float) -> void:
		for i in range(1, pts.size()):
			var sens := (pts[i] - pts[i - 1]).normalized()   # vers l'aval
			var couleur := Color8(EAU, clampi(roundi(128.0 + sens.x * 127.0), 0, 255), clampi(roundi(128.0 + sens.y * 127.0), 0, 255))
			_segments.append([pts[i - 1], pts[i], largeur, couleur])
		queue_redraw()

	func _draw() -> void:
		for s in _segments:
			draw_line(s[0], s[1], s[3], s[2], false)          # trait net, sans lissage
			if s[2] > 2.0:
				draw_circle(s[1], s[2] * 0.5, s[3])           # joint arrondi (pas de trou dans les virages)
