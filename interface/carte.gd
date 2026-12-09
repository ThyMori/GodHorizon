# Carte (commande de console « carte ») : relief réel en couleurs, zone de nuit à l'heure du jeu, grandes villes du
# monde et toutes les communes de France (plus ou moins selon le zoom), lieux remarquables, position du joueur et position réelle approximative de l'ordinateur.
# Molette = zoom, glisser = déplacer, clic = se téléporter à cet endroit (ou à la ville cliquée).
# La carte utilise les mêmes tuiles d'altitude que le terrain (tuiles.gd), à des zooms plus larges.
extends Control

const VILLES := preload("res://noyau/villes.gd")               # lieux remarquables (pas des communes)
const COMMUNES := preload("res://noyau/communes.gd")           # toutes les communes de France
const GEOLOCALISATION := preload("res://noyau/geolocalisation.gd")    # position réelle approximative
const GEO := preload("res://noyau/geo.gd")                     # passage mètres ↔ latitude / longitude
const SHADER_CARTE := preload("res://interface/carte.gdshader") # couleurs du relief
const SHADER_NUIT := preload("res://interface/carte_nuit.gdshader")   # zone de nuit
const SOLEIL := preload("res://noyau/soleil.gd")                # point où le soleil est au zénith
const HYDRO := preload("res://noyau/hydro.gd")                 # rivières et lacs (Natural Earth)
const CHARTE := preload("res://interface/charte.gd")           # polices de l'interface
const ZOOM_MIN := 1.5             # vue la plus large (le monde entier)
const ZOOM_MAX := 13.0            # vue la plus proche (environ 15 m par point)
const AIDE := "Carte · molette : zoom · glisser : déplacer · clic : choisir où aller (2e clic ou Entrée : y aller) · P : ma position réelle · Échap : fermer"
const MAX_NOMS := 250             # noms affichés au plus (lisibilité et vitesse)

var _centre := Vector2(0.5, 0.5)  # centre de la vue, en coordonnées de carte (0 à 1 sur tout le monde)
var _zoom := 8.0                  # niveau de zoom (chaque +1 grossit deux fois)
var _fond := Control.new()        # couche des tuiles en relief
var _nuit := Control.new()        # couche de la zone de nuit (au-dessus du relief, sous les noms)
var _calque := Control.new()      # couche des noms, du joueur et des textes
var _appuye := false              # bouton gauche enfoncé ?
var _deplacement := 0.0           # pixels parcourus depuis l'appui (pour distinguer clic et glissement)
var _souris := Vector2.ZERO       # position de la souris sur l'écran
var _message := ""                # message d'erreur (ex. « c'est la mer »)
var _communes := COMMUNES.new()   # communes, lues au premier affichage
var _geo := GEOLOCALISATION.new() # position réelle d'après la connexion Internet
var _hydro := HYDRO.new()         # rivières et lacs, chargés à la première ouverture
var _hydro_lance := false         # chargement des rivières déjà demandé ?
var _choix := []                  # téléportation en attente de confirmation : [latitude, longitude, nom], vide sinon
var _etiquettes := []             # noms dessinés à l'image précédente : [nom, latitude, longitude, position à l'écran]

## Envoyé à l'ouverture (vrai) et à la fermeture (faux) : le joueur ne bouge plus pendant la carte.
signal ouvert_change(ouvert: bool)

@onready var _monde = get_parent().get_parent()    # interface → monde
@onready var _tuiles = _monde.get_node("Tuiles")    # tuiles d'altitude


func _ready() -> void:
	visible = false                                 # fermée au départ
	set_anchors_preset(PRESET_FULL_RECT)            # tout l'écran
	mouse_filter = MOUSE_FILTER_STOP                # la carte reçoit les clics (pas le joueur)
	for couche: Control in [_fond, _nuit, _calque]:
		couche.set_anchors_preset(PRESET_FULL_RECT)
		couche.mouse_filter = MOUSE_FILTER_IGNORE   # les clics vont à la carte elle-même
		add_child(couche)
	var m := ShaderMaterial.new()
	m.shader = SHADER_CARTE                         # le relief est colorié par la carte graphique
	_fond.material = m
	_fond.draw.connect(_dessiner_fond)              # le fond se dessine avec _dessiner_fond
	var mn := ShaderMaterial.new()
	mn.shader = SHADER_NUIT                         # la nuit est calculée point par point par la carte graphique
	_nuit.material = mn
	_nuit.draw.connect(func() -> void: _nuit.draw_rect(Rect2(Vector2.ZERO, _nuit.size), Color.WHITE))   # un rectangle plein écran
	_calque.draw.connect(_dessiner_calque)          # le calque avec _dessiner_calque
	add_child(_geo)


## Coordonnées de carte (0 à 1, projection de Mercator) d'une latitude / longitude.
static func vers_carte(lat: float, lon: float) -> Vector2:
	var r := deg_to_rad(clampf(lat, -85.0, 85.0))
	return Vector2((lon + 180.0) / 360.0, (1.0 - log(tan(r) + 1.0 / cos(r)) / PI) * 0.5)


## Latitude (x) et longitude (y) d'un point de la carte.
static func depuis_carte(p: Vector2) -> Vector2:
	return Vector2(rad_to_deg(atan(sinh(PI * (1.0 - 2.0 * p.y)))), wrapf(p.x * 360.0 - 180.0, -180.0, 180.0))   # longitude ramenée entre -180 et 180 (le monde fait le tour)


# Largeur du monde entier à l'écran, en pixels, au zoom actuel.
func _largeur_monde() -> float:
	return 256.0 * pow(2.0, _zoom)


# Point de la carte → position à l'écran.
func _ecran(p: Vector2) -> Vector2:
	return (p - _centre) * _largeur_monde() + size * 0.5


# Position à l'écran → point de la carte.
func _point(e: Vector2) -> Vector2:
	return _centre + (e - size * 0.5) / _largeur_monde()


# Zoom des tuiles à afficher (chaque tuile fait alors entre 256 et 512 pixels à l'écran).
func _zoom_tuiles() -> int:
	return clampi(floori(_zoom), 0, 14)


# Latitude / longitude du joueur.
func _position_joueur() -> Vector2:
	var p: Vector3 = _monde.get_node("Joueur").global_position
	return GEO.lat_lon(p.x, p.z)


## Ouvre la carte, centrée sur le joueur.
func ouvrir() -> void:
	var ll := _position_joueur()
	_centre = vers_carte(ll.x, ll.y)                # centrée sur le joueur
	_zoom = 8.0                                     # environ la Bretagne
	_message = ""
	_choix = []                                     # aucune téléportation en attente
	if not _hydro_lance:
		_hydro_lance = true
		WorkerThreadPool.add_task(_hydro.charger)  # rivières et lacs lus à part (≈ 1 s)
	if not _communes.pret:
		_communes.charger()                         # première ouverture : lecture des communes
	_geo.demander()                                 # position réelle (une fois par partie)
	visible = true
	_process(0.0)                                   # met tout de suite la carte à la taille de la fenêtre
	_centre = vers_carte(ll.x, ll.y)                # (recentrée une fois la taille connue)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE     # souris libre pour cliquer
	ouvert_change.emit(true)                        # le joueur ne bouge plus (le monde continue de vivre)


## Ferme la carte et rend la main au joueur.
func fermer() -> void:
	visible = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED    # la souris sert de nouveau à regarder
	ouvert_change.emit(false)


func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed and not event.echo):
		return
	if visible and event.physical_keycode == KEY_P and not is_nan(_geo.position.x):   # P : centre sur la vraie position
		_centre = vers_carte(_geo.position.x, _geo.position.y)
		_zoom = maxf(_zoom, 10.0)
		get_viewport().set_input_as_handled()
	elif visible and event.physical_keycode == KEY_ESCAPE:   # Échap : annule le choix, sinon ferme la carte
		if not _choix.is_empty():
			_choix = []
			_message = ""
		else:
			fermer()
		get_viewport().set_input_as_handled()       # le joueur ne reçoit pas cet Échap
	elif visible and (event.physical_keycode == KEY_ENTER or event.physical_keycode == KEY_KP_ENTER) and not _choix.is_empty():
		_partir()                                   # Entrée confirme la téléportation
		get_viewport().set_input_as_handled()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP and event.pressed:
			_zoomer(0.25, event.position)           # molette vers l'avant : on se rapproche
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN and event.pressed:
			_zoomer(-0.25, event.position)          # molette vers soi : on s'éloigne
		elif event.button_index == MOUSE_BUTTON_LEFT:
			if event.pressed:
				_appuye = true
				_deplacement = 0.0
			else:
				_appuye = false
				if _deplacement < 6.0:              # presque pas bougé : c'est un clic
					_cliquer(event.position)
	elif event is InputEventMouseMotion:
		_souris = event.position
		if _appuye:                                 # glisser déplace la carte
			_centre -= event.relative / _largeur_monde()
			_centre.x = fposmod(_centre.x, 1.0)     # le monde fait le tour
			_centre.y = clampf(_centre.y, 0.0, 1.0)
			_deplacement += event.relative.length()
	accept_event()                                  # l'événement s'arrête à la carte


# Change le zoom en gardant fixe le point sous la souris.
func _zoomer(pas: float, e: Vector2) -> void:
	var avant := _point(e)                          # point sous la souris avant
	_zoom = clampf(_zoom + pas, ZOOM_MIN, ZOOM_MAX)
	_centre += avant - _point(e)                    # on recale pour qu'il reste sous la souris


# Population minimale des villes affichées à ce zoom (les plus petites apparaissent en se rapprochant).
func _population_min() -> int:
	return COMMUNES.seuil(_zoom)                    # proportionnel : ÷ 2,5 à chaque cran de zoom


# Clic : téléportation vers la ville cliquée, sinon vers le point cliqué (s'il est à terre).
func _cliquer(e: Vector2) -> void:
	var cible := _point(e)
	var nom := ""
	for v in _etiquettes:                           # un nom sous la souris ?
		if v[3].distance_to(e) < 14.0:
			cible = vers_carte(v[1], v[2])
			nom = v[0]
			break
	var ll := depuis_carte(cible)                   # latitude / longitude visées
	var h: float = _tuiles.altitude(_zoom_tuiles(), ll.x, ll.y)   # altitude d'après la carte (NAN si inconnue)
	if nom == "":
		if not is_nan(h) and h <= 0.0:              # pas de téléportation en pleine mer
			_message = "C'est la mer : choisis un point à terre."
			return
		nom = _texte_lat_lon(ll)                    # pas de nom : on affiche les coordonnées
	# Deuxième clic sur le même point : confirmation. Sinon, on propose ce point et on attend.
	if not _choix.is_empty() and _ecran(vers_carte(_choix[0], _choix[1])).distance_to(_ecran(cible)) < 14.0:
		_partir()
		return
	_choix = [ll.x, ll.y, nom]
	_message = "Aller à " + nom + " ? Clique encore dessus ou appuie sur Entrée · Échap : annuler"


# Téléportation vers le point choisi (après confirmation).
func _partir() -> void:
	var c := _choix
	_choix = []
	if not _monde._hors_ligne() or _tuiles.gardee(13, c[0], c[1]):
		fermer()                                    # on part : la carte se ferme
	var refus: String = _monde.teleporter(c[0], c[1])
	if refus != "":
		_message = refus                            # hors ligne, zone jamais visitée : on reste sur la carte


# « 48,7312° N 3,4598° O »
func _texte_lat_lon(ll: Vector2) -> String:
	var t := "%.4f° %s %.4f° %s" % [absf(ll.x), "N" if ll.x >= 0.0 else "S", absf(ll.y), "E" if ll.y >= 0.0 else "O"]
	return t.replace(".", ",")


func _process(_delta: float) -> void:
	if visible:
		var ecran := get_viewport().get_visible_rect().size   # taille de la fenêtre
		position = Vector2.ZERO                     # la carte couvre toute la fenêtre
		size = ecran
		for couche: Control in [_fond, _nuit, _calque]:
			couche.position = Vector2.ZERO
			couche.size = ecran
		var mn := _nuit.material as ShaderMaterial    # zone de nuit à l'heure du jeu (temps de test compris)
		mn.set_shader_parameter("centre", _centre)
		mn.set_shader_parameter("largeur_monde", _largeur_monde())
		mn.set_shader_parameter("taille", ecran)
		mn.set_shader_parameter("sous_soleil", _sous_le_soleil())
		queue_redraw()                              # fond uni
		_fond.queue_redraw()                        # tuiles (elles arrivent peu à peu)
		_nuit.queue_redraw()                        # zone de nuit
		_calque.queue_redraw()                      # noms et joueur


# Point où le soleil est au zénith (latitude, longitude), à l'heure du jeu.
func _sous_le_soleil() -> Vector2:
	return SOLEIL.sous_le_soleil(float(_monde.get_node("Temps").maintenant()))


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.12, 0.14, 0.17))   # fond gris foncé en attendant les tuiles


# Dessine les tuiles visibles ; une tuile pas encore arrivée est remplacée par une tuile plus large déjà là.
func _dessiner_fond() -> void:
	var zt := _zoom_tuiles()
	var n := 1 << zt                                # tuiles par côté du monde à ce zoom
	var taille := 256.0 * pow(2.0, _zoom - zt)      # taille d'une tuile à l'écran
	var coin := _point(Vector2.ZERO) * n            # tuile (avec fraction) en haut à gauche
	var fin := _point(size) * n                     # tuile en bas à droite
	var lat := depuis_carte(_centre).x
	(_fond.material as ShaderMaterial).set_shader_parameter("metres_par_point",
		40075016.0 * cos(deg_to_rad(lat)) / (256.0 * n))   # mètres réels entre deux points de tuile
	var chargees := 0                               # tuiles lues sur le disque pendant cette image
	for ty in range(floori(coin.y), floori(fin.y) + 1):
		if ty < 0 or ty >= n:                       # au-delà des pôles
			continue
		for tx in range(floori(coin.x), floori(fin.x) + 1):
			var vx := posmod(tx, n)                 # le monde fait le tour en longitude
			var rect := Rect2(_ecran(Vector2(tx, ty) / float(n)), Vector2(taille, taille))
			if not _tuiles.connue(zt, vx, ty) and chargees < 3:   # au plus 3 par image, pour ne pas figer
				_tuiles.etat(zt, vx, ty)            # lue sur le disque, sinon téléchargée
				chargees += 1
			var tex: Texture2D = _tuiles.texture(zt, vx, ty)
			if tex != null:
				_fond.draw_texture_rect(tex, rect, false)
				continue
			for monte in range(1, 5):               # en attendant : un morceau d'une tuile plus large
				if zt - monte < 0:
					break
				var large: Texture2D = _tuiles.texture(zt - monte, vx >> monte, ty >> monte)
				if large != null:
					var cote := 256.0 / float(1 << monte)          # part de la grande tuile qui nous couvre
					var masque := (1 << monte) - 1
					var source := Rect2((vx & masque) * cote, (ty & masque) * cote, cote, cote)
					_fond.draw_texture_rect_region(large, rect, source)
					break


# Dessine un point et un nom s'il reste de la place ; le retient pour les clics.
func _placer_nom(nom: String, lat: float, lon: float, taille: int, couleur: Color, occupes: Array[Rect2], police: Font, rayon: float = 3.0, copie: int = 0) -> void:
	var e := _ecran(vers_carte(lat, lon) + Vector2(copie, 0.0))   # copie = tour du monde de plus (vue large)
	var cadre := Rect2(e + Vector2(-rayon - 2.0, -taille * 0.55), Vector2(police.get_string_size(nom, HORIZONTAL_ALIGNMENT_LEFT, -1, taille).x + rayon + 10.0, taille * 1.2))   # place du point et du nom
	for r in occupes:
		if r.intersects(cadre):
			return                                  # la place est prise : nom caché à ce zoom
	occupes.append(cadre)
	var survol := e.distance_to(_souris) < 14.0     # la souris est dessus
	var teinte := Color(1.0, 0.85, 0.4) if survol else couleur
	_calque.draw_circle(e, rayon + 1.5, Color(0, 0, 0, 0.8))   # contour sombre
	_calque.draw_circle(e, rayon, teinte)          # point : plus gros pour une grande ville
	_ecrire(nom, e + Vector2(rayon + 4.0, taille * 0.35), taille, teinte)
	_etiquettes.append([nom, lat, lon, e])


# Écrit un texte lisible sur tous les fonds (contour sombre).
func _ecrire(texte: String, pos: Vector2, taille: int, couleur: Color) -> void:
	var police := CHARTE.texte()
	_calque.draw_string_outline(police, pos, texte, HORIZONTAL_ALIGNMENT_LEFT, -1, taille, 5, Color(0, 0, 0, 0.75))
	_calque.draw_string(police, pos, texte, HORIZONTAL_ALIGNMENT_LEFT, -1, taille, couleur)


# Communes, lieux, joueur, position réelle, aide et coordonnées sous la souris.
func _dessiner_calque() -> void:
	_etiquettes = []
	# Rivières et lacs, sous les noms : dessinés en coordonnées de carte grâce à une transformation.
	var echelle := _largeur_monde()                 # pixels par unité de carte
	_calque.draw_set_transform(size * 0.5 - _centre * echelle, 0.0, Vector2(echelle, echelle))
	_hydro.dessiner(_calque, Rect2(_point(Vector2.ZERO), size / echelle), _zoom, echelle)
	_calque.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)   # retour aux pixels pour le reste
	var occupes: Array[Rect2] = []                  # places déjà prises par un nom (pas de chevauchement)
	var police := CHARTE.texte()
	# Position réelle (bleu), en premier pour qu'aucun nom ne la cache ; halo = incertitude (1.19.0).
	if not is_nan(_geo.position.x):
		var g := _ecran(vers_carte(_geo.position.x, _geo.position.y))
		var halo := 9.0                                 # position d'après la connexion : petit halo fixe
		if is_finite(_geo.precision):                   # Windows : rayon d'incertitude à l'échelle de la carte
			var metres_par_pixel := 40075016.0 * cos(deg_to_rad(_geo.position.x)) / _largeur_monde()
			halo = clampf(_geo.precision / metres_par_pixel, 7.0, 400.0)
		_calque.draw_circle(g, halo, Color(0.25, 0.55, 1.0, 0.25))
		_calque.draw_circle(g, 5.0, Color(0.25, 0.55, 1.0))
		var texte: String = _geo.libelle()
		_ecrire(texte, g + Vector2(10, -8), 14, Color(0.6, 0.8, 1.0))
		occupes.append(Rect2(g + Vector2(-10, -22), Vector2(police.get_string_size(texte, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x + 24, 28)))
		_etiquettes.append(["Chez toi" + (" (≈ " + _geo.ville + ")" if _geo.source != "windows" and _geo.ville != "" else ""), _geo.position.x, _geo.position.y, g])
	elif _geo.etat_windows == "en cours":
		_ecrire("Ta position : Windows cherche…", Vector2(16, size.y - 104), 13, Color(0.6, 0.8, 1.0))
	# Repères personnels (ambre, 1.43.0) : avant les villes, pour qu'aucun nom ne les cache ; clic = y aller.
	var reperes := _monde.get_node_or_null("Reperes")
	if reperes != null:
		for r: Dictionary in reperes.liste:
			_placer_nom(str(r["nom"]), float(r["lat"]), float(r["lon"]), 16, CHARTE.REPERE, occupes, police, 5.0)
	# Lieux remarquables (bleu clair), visibles dès que l'on voit une région.
	if _zoom >= 6.0:
		for v in VILLES.LISTE:
			_placer_nom(v[0], v[1], v[2], 14, Color(0.7, 0.9, 1.0), occupes, police)
	# Communes, des plus peuplées aux moins peuplées, sans que les noms se chevauchent.
	var p0 := _point(Vector2(-60, -20))             # un peu au-delà des bords de l'écran (coordonnées de carte)
	var p1 := _point(size + Vector2(60, 20))
	var lat_max := depuis_carte(p0).x
	var lat_min := depuis_carte(p1).x
	var plages: Array[Vector2] = []                 # longitudes vues (deux plages si l'écran passe la ligne de changement de date)
	if p1.x - p0.x >= 1.0:
		plages.append(Vector2(-180.0, 180.0))       # le monde entier (et plus) est à l'écran
	else:
		var a := wrapf(p0.x * 360.0 - 180.0, -180.0, 180.0)
		var b := a + (p1.x - p0.x) * 360.0
		if b <= 180.0:
			plages.append(Vector2(a, b))
		else:
			plages.append(Vector2(a, 180.0))
			plages.append(Vector2(-180.0, b - 360.0))
	var liste := []
	for pl: Vector2 in plages:
		liste.append_array(_communes.dans(lat_min, lat_max, pl.x, pl.y, _population_min(), _zoom < 7.0))
	liste.sort_custom(func(a: Array, b: Array) -> bool: return a[3] > b[3])   # plus peuplées d'abord : elles gagnent la place
	for c: Array in liste:
		if _etiquettes.size() >= MAX_NOMS:
			break
		var pop: int = c[3]
		var couleur := Color(1.0, 0.93, 0.75) if c[4] else Color.WHITE        # capitales d'un pays : teinte dorée
		var x := vers_carte(c[1], c[2]).x
		for k: int in range(floori(p0.x - x), ceili(p1.x - x) + 1):   # chaque copie du monde visible (vue large)
			if x + k >= p0.x and x + k <= p1.x:
				_placer_nom(c[0], c[1], c[2], COMMUNES.taille_texte(pop), couleur, occupes, police, COMMUNES.rayon_point(pop), k)   # taille selon la population
	# Soleil au zénith : un petit soleil jaune (la nuit est de l'autre côté de la Terre).
	var ss := _sous_le_soleil()
	var soleil := _ecran(vers_carte(ss.x, ss.y))
	for i in 8:                                     # 8 rayons
		var r := Vector2.from_angle(i * TAU / 8.0)
		_calque.draw_line(soleil + r * 9.0, soleil + r * 14.0, Color(1.0, 0.85, 0.3), 2.0)
	_calque.draw_circle(soleil, 7.0, Color(1.0, 0.85, 0.3))
	# Le joueur : une flèche rouge qui montre où il regarde.
	var ll := _position_joueur()
	var j := _ecran(vers_carte(ll.x, ll.y))
	var camera := get_viewport().get_camera_3d()
	var devant := Vector2(0, -1)                    # vers le haut de la carte (nord) par défaut
	if camera != null:
		var d := -camera.global_transform.basis.z   # direction du regard (+x = est, +z = sud)
		devant = Vector2(d.x, d.z).normalized() if Vector2(d.x, d.z).length() > 0.01 else devant
	var cote := Vector2(-devant.y, devant.x)        # perpendiculaire, pour la largeur de la flèche
	var fleche := PackedVector2Array([j + devant * 12.0, j - devant * 7.0 + cote * 7.0, j - devant * 3.0, j - devant * 7.0 - cote * 7.0])
	_calque.draw_colored_polygon(fleche, Color(0.9, 0.2, 0.15))
	_calque.draw_polyline(fleche + PackedVector2Array([fleche[0]]), Color.BLACK, 1.5)
	# Point choisi, en attente de confirmation : une cible jaune.
	if not _choix.is_empty():
		var c := _ecran(vers_carte(_choix[0], _choix[1]))
		_calque.draw_arc(c, 11.0, 0.0, TAU, 24, Color(1.0, 0.85, 0.2), 3.0)
		_calque.draw_circle(c, 3.5, Color(1.0, 0.85, 0.2))
	# Textes : aide en haut, coordonnées sous la souris, message éventuel.
	_ecrire(AIDE, Vector2(16, 30), 18, Color.WHITE)
	var sous_souris := depuis_carte(_point(_souris))
	var texte := _texte_lat_lon(sous_souris)
	var h: float = _tuiles.altitude(_zoom_tuiles(), sous_souris.x, sous_souris.y)
	if not is_nan(h):
		texte += " · %d m" % roundi(h) if h > 0.0 else " · mer"
	_ecrire(texte, Vector2(16, 56), 15, Color(0.9, 0.9, 0.9))
	_ecrire("Relief : Terrain Tiles (AWS) · Rivières : Natural Earth · Communes : IGN, INSEE (Licence ouverte) · Villes du monde : Natural Earth · Position : Windows, sinon ipwho.is", Vector2(16, size.y - 80), 13, Color(0.85, 0.85, 0.85))   # attributions obligatoires
	if _message != "":
		_ecrire(_message, Vector2(16, 82), 17, Color(1.0, 0.6, 0.3))
