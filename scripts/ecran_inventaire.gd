# Écran de l'inventaire (Tab), style A « Brume » (charte.gd). Le jeu continue derrière : on peut
# marcher, mais la souris sert à ranger. Trois panneaux : équipement, sac (grille), détail de l'objet ;
# la ceinture (1 à 5) en dessous. Inventaire fermé : seule la ceinture reste, en bas au centre.
# Gestes : glisser-déposer (R tourne l'objet tenu), Maj + clic = ranger vite, double clic = utiliser,
# clic droit = menu (utiliser, partager, jeter). Les données sont dans inventaire.gd.
extends Control

const CHARTE := preload("res://scripts/charte.gd")       # couleurs et polices
const OBJETS := preload("res://scripts/objets.gd")       # catalogue des objets
const RANGEMENT := preload("res://scripts/rangement.gd") # grille ou emplacement

## Données de l'inventaire (inventaire.gd), données par interface.gd.
var inventaire
## Vrai quand l'inventaire est ouvert.
var ouvert := false

var _c := 54.0                  # taille d'une case de la grille, en pixels (suit la taille de l'écran)
var _zones: Array = []          # [rangement, rectangle à l'écran, taille de case] de chaque rangement
var _panneaux: Array[Rect2] = []   # fonds des trois panneaux
var _titres: Array = []         # [texte, position] des titres de panneaux
var _detail := Rect2()          # panneau du détail
var _boutons: Array = []        # [rectangle, action] des boutons du détail
var _selection := {}            # pile choisie (clic) : {"r": rangement, "p": pile}
var _survol := {}               # pile sous la souris
var _tenue := {}                # pile qu'on glisse : r, p, x, y, tourne (d'origine), dx, dy (case saisie)
var _appui := Vector2(-1, -1)   # où le bouton gauche a été enfoncé (glisser seulement après 5 px)
var _appui_pile := {}           # pile sous l'appui
var _souris := Vector2.ZERO     # position de la souris
var _message := ""              # dernière annonce (« Tu manges : pomme. »)
var _message_temps := 0.0       # secondes restantes d'affichage de l'annonce
var _menu := PopupMenu.new()    # menu du clic droit
var _menu_pile := {}            # pile visée par le menu


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)   # tout l'écran
	mouse_filter = Control.MOUSE_FILTER_IGNORE            # fermé : la souris passe au travers
	inventaire.change.connect(queue_redraw)
	inventaire.annonce.connect(_annoncer)
	_preparer_menu()


# Menu du clic droit, aux couleurs de la charte.
func _preparer_menu() -> void:
	var fond := StyleBoxFlat.new()
	fond.bg_color = CHARTE.FOND
	fond.border_color = CHARTE.BORD
	fond.set_border_width_all(1)
	fond.set_content_margin_all(6)
	var survol := StyleBoxFlat.new()
	survol.bg_color = CHARTE.OBJET
	survol.border_color = CHARTE.AMBRE
	survol.set_border_width_all(1)
	_menu.add_theme_stylebox_override("panel", fond)
	_menu.add_theme_stylebox_override("hover", survol)
	_menu.add_theme_font_override("font", CHARTE.texte_moyen())
	_menu.add_theme_font_size_override("font_size", 17)
	_menu.add_theme_color_override("font_color", CHARTE.TEXTE)
	_menu.add_theme_color_override("font_hover_color", CHARTE.AMBRE)
	_menu.add_theme_constant_override("v_separation", 14)   # lignes hautes : faciles à viser
	_menu.id_pressed.connect(_choix_menu)
	add_child(_menu)


## Ouvre ou ferme l'inventaire.
func basculer() -> void:
	ouvert = not ouvert
	_annuler_glisser()
	_selection = {}
	mouse_filter = Control.MOUSE_FILTER_STOP if ouvert else Control.MOUSE_FILTER_IGNORE   # ouvert : les clics restent ici
	var carte_ouverte: bool = get_parent().carte_ouverte()
	if ouvert:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE       # souris libre pour ranger (le corps ne tourne plus)
	elif not carte_ouverte:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED      # la souris sert de nouveau à regarder
	queue_redraw()


func _annoncer(texte: String) -> void:
	_message = texte
	_message_temps = 3.0
	queue_redraw()


func _input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed and not event.echo):
		return
	var touche: InputEventKey = event
	if touche.physical_keycode == KEY_TAB:                # Tab : ouvrir ou fermer (avant la navigation de Godot)
		basculer()
		get_viewport().set_input_as_handled()
	elif ouvert and touche.physical_keycode == KEY_ESCAPE:   # Échap : on lâche l'objet tenu, sinon on ferme
		if not _tenue.is_empty():
			_annuler_glisser()
		else:
			basculer()
		get_viewport().set_input_as_handled()
	elif ouvert and touche.physical_keycode == KEY_R and not _tenue.is_empty():   # R : tourner l'objet tenu
		_tenue["tourne_tenu"] = not _tenue["tourne_tenu"]
		var dx: int = _tenue["dx"]
		_tenue["dx"] = _tenue["dy"]                       # la case saisie suit la rotation
		_tenue["dy"] = dx
		queue_redraw()
		get_viewport().set_input_as_handled()
	elif ouvert and touche.physical_keycode == KEY_M:     # la carte remplace l'inventaire
		basculer()


func _process(delta: float) -> void:
	if _message_temps > 0.0:
		_message_temps -= delta
		if _message_temps <= 0.0:
			queue_redraw()                                # l'annonce s'efface
	if ouvert and get_parent().carte_ouverte():
		basculer()                                        # carte ouverte par ailleurs : on ferme


func _notification(quoi: int) -> void:
	if quoi == NOTIFICATION_RESIZED:
		queue_redraw()


# ---------------------------------------------------------------- mise en page

# Calcule la place de chaque panneau et de chaque rangement selon la taille de l'écran.
func _placer() -> void:
	_c = roundf(clampf(minf(size.y * 0.06, size.x / 24.0), 36.0, 96.0))   # 54 px pour un écran de 900 px de haut
	var c := _c
	var marge := 0.35 * c                                 # bord intérieur des panneaux
	var entete := 0.8 * c                                 # place du titre
	var l_equipement := 5.0 * c
	var l_sac: float = inventaire.sac.largeur * c + 2.0 * marge
	var l_detail := 5.6 * c
	var ecart := 0.35 * c
	var h_sac: float = entete + inventaire.sac.hauteur * c + 0.7 * c + marge
	var h_ceinture := 1.5 * c
	var largeur := l_equipement + l_sac + l_detail + 2.0 * ecart
	var hauteur := h_sac + ecart + h_ceinture
	var o := ((size - Vector2(largeur, hauteur)) * 0.5).floor()   # au centre de l'écran
	_zones = []
	_panneaux = []
	_titres = []
	if not ouvert:                                        # fermé : la ceinture seule, en bas au centre
		var cc := roundf(c * 0.85)
		var lc := 5.0 * 1.3 * cc + 4.0 * 0.15 * cc
		var bas := Vector2((size.x - lc) * 0.5, size.y - 1.3 * cc - 76.0)   # au-dessus des lignes du bas
		_placer_ceinture(bas, cc)
		return
	# Équipement
	var p_eq := Rect2(o, Vector2(l_equipement, h_sac))
	_panneaux.append(p_eq)
	_titres.append(["Équipement", p_eq.position + Vector2(marge, marge)])
	var y := p_eq.position.y + entete
	for e: Array in inventaire.EQUIPEMENT:
		_zones.append([inventaire.equipement[e[0]], Rect2(p_eq.position.x + marge, y, l_equipement - 2.0 * marge, 0.95 * c), c])
		y += 1.12 * c
	# Sac
	var p_sac := Rect2(o + Vector2(l_equipement + ecart, 0.0), Vector2(l_sac, h_sac))
	_panneaux.append(p_sac)
	_titres.append(["Sac à dos", p_sac.position + Vector2(marge, marge)])
	_zones.append([inventaire.sac, Rect2(p_sac.position + Vector2(marge, entete), Vector2(inventaire.sac.largeur, inventaire.sac.hauteur) * c), c])
	# Détail
	_detail = Rect2(o + Vector2(l_equipement + l_sac + 2.0 * ecart, 0.0), Vector2(l_detail, h_sac))
	_panneaux.append(_detail)
	# Ceinture, sous le sac
	_placer_ceinture(Vector2(p_sac.position.x + marge, o.y + h_sac + ecart), c)


# Les 5 cases de la ceinture, à partir du coin haut gauche « o ».
func _placer_ceinture(o: Vector2, c: float) -> void:
	for i in 5:
		_zones.append([inventaire.ceinture[i], Rect2(o + Vector2(i * 1.45 * c, 0.0), Vector2(1.3 * c, 1.3 * c)), c])


# Rangement et case sous un point de l'écran : [rangement, case] ou [] s'il n'y a rien.
func _zone_en(point: Vector2) -> Array:
	for z: Array in _zones:
		var rect: Rect2 = z[1]
		if rect.has_point(point):
			var c: float = z[2]
			var case_ := Vector2i(((point - rect.position) / c).floor())
			if z[0].emplacement:
				case_ = Vector2i.ZERO
			return [z[0], case_]
	return []


# Pile sous un point : {"r", "p"} ou {}.
func _pile_en(point: Vector2) -> Dictionary:
	var z := _zone_en(point)
	if z.is_empty():
		return {}
	var case_: Vector2i = z[1]
	var p: Dictionary = z[0].pile_en(case_.x, case_.y)
	if p.is_empty():
		return {}
	return {"r": z[0], "p": p}


# ---------------------------------------------------------------- souris

func _gui_input(event: InputEvent) -> void:
	if not ouvert:
		return
	if event is InputEventMouseMotion:
		var mouvement: InputEventMouseMotion = event
		_souris = mouvement.position
		if _tenue.is_empty() and _appui.x >= 0.0 and _souris.distance_to(_appui) > 5.0 and not _appui_pile.is_empty():
			_prendre(_appui_pile, _appui)                 # le bouton reste enfoncé et la souris bouge : on glisse
		var s := _pile_en(_souris)
		if not _meme(s, _survol):
			_survol = s
		queue_redraw()
	elif event is InputEventMouseButton:
		var b: InputEventMouseButton = event
		_souris = b.position
		if b.button_index == MOUSE_BUTTON_LEFT and b.pressed:
			if _cliquer_bouton(b.position):
				return
			var s := _pile_en(b.position)
			if b.shift_pressed and not s.is_empty():       # Maj + clic : ranger vite
				inventaire.ranger_vite(s["r"], s["p"])
				_selection = {}
				return
			if b.double_click and not s.is_empty():       # double clic : utiliser, sinon ranger vite
				_selection = s
				_action_principale(s)
				_appui = Vector2(-1, -1)
				return
			_appui = b.position
			_appui_pile = s
			_selection = s                                # un clic choisit (le détail s'affiche à droite)
			queue_redraw()
		elif b.button_index == MOUSE_BUTTON_LEFT and not b.pressed:
			if not _tenue.is_empty():
				_deposer(b.position)
			_appui = Vector2(-1, -1)
			_appui_pile = {}
		elif b.button_index == MOUSE_BUTTON_RIGHT and b.pressed and _tenue.is_empty():
			var s := _pile_en(b.position)
			if not s.is_empty():
				_selection = s
				_ouvrir_menu(s, b.global_position)
		elif b.button_index == MOUSE_BUTTON_RIGHT and b.pressed:
			_annuler_glisser()                            # clic droit en glissant : on repose l'objet


# Deux références de pile identiques ?
func _meme(a: Dictionary, b: Dictionary) -> bool:
	if a.is_empty() or b.is_empty():
		return a.is_empty() and b.is_empty()
	return is_same(a["p"], b["p"])


# On saisit la pile : elle sort de son rangement et suit la souris.
func _prendre(s: Dictionary, point: Vector2) -> void:
	var r = s["r"]
	var p: Dictionary = s["p"]
	if r.fixe:
		_annoncer("Le sac porté ne s'enlève pas (il n'y en a qu'un pour l'instant).")
		_appui_pile = {}
		return
	var z := _zone_en(point)
	var case_: Vector2i = z[1]
	var px: int = p["x"]
	var py: int = p["y"]
	var tourne: bool = p["tourne"]
	_tenue = {"r": r, "p": p, "x": px, "y": py, "tourne": tourne, "tourne_tenu": tourne,
		"dx": case_.x - px if not r.emplacement else 0, "dy": case_.y - py if not r.emplacement else 0}
	r.retirer(p)
	_selection = {}


# On lâche la pile tenue au-dessus d'un rangement.
func _deposer(point: Vector2) -> void:
	var p: Dictionary = _tenue["p"]
	var tourne: bool = _tenue["tourne_tenu"]
	var z := _zone_en(point)
	if z.is_empty():
		_annuler_glisser()                                # lâchée dans le vide : elle revient
		return
	var r = z[0]
	var case_: Vector2i = z[1]
	var x := case_.x - int(_tenue["dx"])
	var y := case_.y - int(_tenue["dy"])
	var dessous: Dictionary = r.pile_en(case_.x, case_.y)
	var id: String = p["id"]
	if not dessous.is_empty() and str(dessous["id"]) == id and OBJETS.pile_max(id) > 1:
		var tmp = RANGEMENT.new("", 1, 1, true)           # versée sur une pile du même objet
		tmp.piles.append(dessous)
		tmp.completer_piles(p)
		if int(p["qte"]) > 0:
			_annuler_glisser()                            # le surplus revient à sa place
		else:
			_tenue = {}
	elif r.poser(p, x, y, tourne):
		_tenue = {}
	elif r.emplacement and not dessous.is_empty() and not r.fixe and _echanger(r, dessous, p):
		_tenue = {}
	else:
		_annuler_glisser()                                # pas la place : elle revient
		if not r.accepte(id):
			_annoncer(OBJETS.nom(id) + " ne va pas ici.")
	_selection = {"r": r, "p": p} if r.piles.has(p) else {}
	inventaire.a_change()


# Échange : la pile tenue prend l'emplacement, l'ancien occupant part à la place d'origine.
func _echanger(r, dessous: Dictionary, p: Dictionary) -> bool:
	var r0 = _tenue["r"]
	r.retirer(dessous)
	if not r.poser(p, 0, 0, false):
		r.piles.append(dessous)
		return false
	if r0.poser(dessous, int(_tenue["x"]), int(_tenue["y"]), bool(_tenue["tourne"])) or r0.ranger(dessous) == 0:
		return true
	r.retirer(p)                                          # l'ancien ne tient pas : on remet tout
	r.piles.append(dessous)
	return false


# Remet la pile tenue à sa place d'origine.
func _annuler_glisser() -> void:
	if _tenue.is_empty():
		return
	var r0 = _tenue["r"]
	var p: Dictionary = _tenue["p"]
	if not r0.poser(p, int(_tenue["x"]), int(_tenue["y"]), bool(_tenue["tourne"])):
		r0.ranger(p)                                      # (ne devrait pas arriver : sa place est restée libre)
	_tenue = {}
	queue_redraw()


# Double clic ou bouton principal : utiliser ce qui s'utilise, sinon ranger vite (s'équiper, ceinture).
func _action_principale(s: Dictionary) -> void:
	var f := OBJETS.fiche(s["p"]["id"])
	var usage: String = f["usage"]
	if usage != "":
		inventaire.utiliser(s["r"], s["p"])
	else:
		inventaire.ranger_vite(s["r"], s["p"])
	_garder_selection()


# La pile choisie a pu disparaître (mangée, jetée) : plus de sélection.
func _garder_selection() -> void:
	if not _selection.is_empty() and not _selection["r"].piles.has(_selection["p"]):
		_selection = {}
	queue_redraw()


# Libellé de « ranger vite » selon l'endroit où est la pile.
func _texte_ranger(s: Dictionary) -> String:
	var r = s["r"]
	if r != inventaire.sac:
		return "Ranger dans le sac"
	var f := OBJETS.fiche(s["p"]["id"])
	var genre: String = f["genre"]
	if inventaire.equipement.has(genre):
		return "Équiper"                                  # vêtement, sac
	if bool(f["ceinture"]):
		return "Mettre à la ceinture"
	if genre == "outil":
		return "Prendre en main"
	return ""                                             # rien de plus rapide pour cet objet


func _ouvrir_menu(s: Dictionary, ou: Vector2) -> void:
	_menu_pile = s
	_menu.clear()
	var f := OBJETS.fiche(s["p"]["id"])
	var usage: String = f["usage"]
	if usage != "":
		_menu.add_item({"manger": "Manger", "boire": "Boire", "soigner": "Se soigner"}.get(usage, "Utiliser"), 0)
	if usage == "boire":
		_menu.add_item("Remplir", 4)
	if not s["r"].fixe and _texte_ranger(s) != "":
		_menu.add_item(_texte_ranger(s), 1)
	if int(s["p"]["qte"]) > 1:
		_menu.add_item("Partager le tas", 2)
	if not s["r"].fixe:
		_menu.add_item("Jeter", 3)
	_menu.reset_size()
	_menu.position = Vector2i(ou)                         # sous la souris
	_menu.popup()


func _choix_menu(id: int) -> void:
	var s := _menu_pile
	if s.is_empty() or not s["r"].piles.has(s["p"]):
		return
	match id:
		0: inventaire.utiliser(s["r"], s["p"])
		1: inventaire.ranger_vite(s["r"], s["p"])
		2: inventaire.partager(s["r"], s["p"])
		3: inventaire.jeter(s["r"], s["p"])
		4: inventaire.remplir(s["p"])
	_garder_selection()


# Clic sur un bouton du panneau de détail. Renvoie vrai si c'en était un.
func _cliquer_bouton(point: Vector2) -> bool:
	for b: Array in _boutons:
		var rect: Rect2 = b[0]
		if rect.has_point(point) and not _selection.is_empty():
			var action: String = b[1]
			if action == "principal":
				_action_principale(_selection)
			elif action == "jeter":
				inventaire.jeter(_selection["r"], _selection["p"])
				_garder_selection()
			return true
	return false


# ---------------------------------------------------------------- dessin

func _draw() -> void:
	_placer()
	_boutons = []
	if ouvert:
		draw_rect(Rect2(Vector2.ZERO, size), CHARTE.VOILE)   # le jeu un peu assombri derrière
		for p in _panneaux:
			_panneau(p)
		var t := roundi(_c * 0.36)
		for ti: Array in _titres:
			draw_string(CHARTE.titre(), ti[1] + Vector2(0, t), str(ti[0]).to_upper(), HORIZONTAL_ALIGNMENT_LEFT, -1, t, CHARTE.AMBRE)
		_poids()
		_aide()
	for z: Array in _zones:
		_dessiner_zone(z)
	if ouvert:
		_dessiner_detail()
		_dessiner_tenue()
	if _message_temps > 0.0:
		_dessiner_message()


# Fond et contour d'un panneau.
func _panneau(r: Rect2) -> void:
	draw_rect(r, CHARTE.FOND)
	draw_rect(r, CHARTE.BORD, false, 1.0)


# Poids porté, en haut à droite du sac (en rouille au-delà de la charge sans gêne).
func _poids() -> void:
	var p: float = inventaire.poids()
	var texte := "POIDS " + CHARTE.nombre(p) + " / " + CHARTE.nombre(inventaire.CHARGE_MAX) + " kg"
	var sac: Rect2 = _panneaux[1]
	var t := roundi(_c * 0.26)
	var couleur := CHARTE.ROUILLE if p > inventaire.CHARGE_MAX else CHARTE.DOUX
	draw_string(CHARTE.chiffres(), sac.position + Vector2(0, _c * 0.35 + _c * 0.34), texte, HORIZONTAL_ALIGNMENT_RIGHT, sac.size.x - _c * 0.35, t, couleur)


# Rappel des gestes sous la grille.
func _aide() -> void:
	var sac: Rect2 = _panneaux[1]
	var t := roundi(_c * 0.24)
	var texte := "Glisser pour ranger · R tourne · Maj + clic : ranger vite · double clic : utiliser · clic droit : menu"
	draw_multiline_string(CHARTE.texte(), Vector2(sac.position.x + _c * 0.35, sac.end.y - _c * 0.62), texte, HORIZONTAL_ALIGNMENT_LEFT, sac.size.x - _c * 0.7, t, 2, CHARTE.DOUX)


# Un rangement : grille de cases avec ses objets, ou emplacement avec son nom.
func _dessiner_zone(z: Array) -> void:
	var r = z[0]
	var rect: Rect2 = z[1]
	var c: float = z[2]
	var tenue_ici := not _tenue.is_empty()
	if r.emplacement:
		draw_rect(rect, CHARTE.CASE)
		draw_rect(rect, CHARTE.LIGNE, false, 1.0)
		var t := roundi(c * 0.22)
		draw_string(CHARTE.chiffres(), rect.position + Vector2(c * 0.1, c * 0.1 + t), r.nom.to_upper(), HORIZONTAL_ALIGNMENT_LEFT, -1, t, CHARTE.AMBRE if r.ceinture else CHARTE.DOUX)
		if tenue_ici:
			_teinte_emplacement(r, rect)
		for p in r.piles:
			if r.ceinture:
				_dessiner_objet(p, Rect2(rect.position + Vector2(0, c * 0.32), rect.size - Vector2(0, c * 0.32)).grow(-2.0), c, r)
			else:
				_dessiner_objet(p, Rect2(rect.position + Vector2(rect.size.x * 0.34, 0), Vector2(rect.size.x * 0.66, rect.size.y)).grow(-3.0), c, r)
		return
	draw_rect(rect.grow(1.0), CHARTE.LIGNE)               # traits entre les cases
	for y in r.hauteur:
		for x in r.largeur:
			draw_rect(Rect2(rect.position + Vector2(x, y) * c + Vector2(1, 1), Vector2(c - 2.0, c - 2.0)), CHARTE.CASE)
	if tenue_ici:
		_teinte_grille(r, rect, c)
	for p in r.piles:
		var t := RANGEMENT.taille_pile(p)
		var px: int = p["x"]
		var py: int = p["y"]
		_dessiner_objet(p, Rect2(rect.position + Vector2(px, py) * c, Vector2(t) * c).grow(-2.0), c, r)


# Sous l'objet tenu : vert si la place est libre, rouge si elle est prise (grille).
func _teinte_grille(r, rect: Rect2, c: float) -> void:
	var z := _zone_en(_souris)
	if z.is_empty() or z[0] != r:
		return
	var p: Dictionary = _tenue["p"]
	var tourne: bool = _tenue["tourne_tenu"]
	var case_: Vector2i = z[1]
	var x := case_.x - int(_tenue["dx"])
	var y := case_.y - int(_tenue["dy"])
	var t := OBJETS.taille(str(p["id"]), tourne)
	var dessous: Dictionary = r.pile_en(case_.x, case_.y)
	var empile := not dessous.is_empty() and str(dessous["id"]) == str(p["id"]) and OBJETS.pile_max(str(p["id"])) > 1
	var libre: bool = empile or r.peut_poser(p, x, y, tourne)
	var zone := Rect2(rect.position + Vector2(x, y) * c, Vector2(t) * c).intersection(rect)
	draw_rect(zone, CHARTE.PERMIS if libre else CHARTE.INTERDIT)


# Emplacement sous l'objet tenu : vert s'il l'accepte.
func _teinte_emplacement(r, rect: Rect2) -> void:
	var z := _zone_en(_souris)
	if z.is_empty() or z[0] != r:
		return
	var id: String = _tenue["p"]["id"]
	draw_rect(rect, CHARTE.PERMIS if r.accepte(id) else CHARTE.INTERDIT)


# Un objet : cadre, nom, quantité, contenu, usure. Choisi ou survolé : contour ambre.
func _dessiner_objet(p: Dictionary, rect: Rect2, c: float, r) -> void:
	var choisi := not _selection.is_empty() and is_same(_selection["p"], p)
	var survole := not _survol.is_empty() and is_same(_survol["p"], p)
	draw_rect(rect, CHARTE.OBJET)
	draw_rect(rect, CHARTE.AMBRE if choisi else (CHARTE.DOUX if survole else CHARTE.OBJET_BORD), false, 2.0 if choisi else 1.0)
	var id: String = p["id"]
	var marge := c * 0.09
	var largeur := rect.size.x - 2.0 * marge
	var t := _taille_nom(OBJETS.nom(id), largeur, c)      # plus petit si un mot ne tient pas dans la case
	var lignes := maxi(1, int((rect.size.y - c * 0.3) / (t * 1.15)))   # lignes de nom qui tiennent
	draw_multiline_string(CHARTE.texte_moyen(), rect.position + Vector2(marge, marge + t * 0.95), OBJETS.nom(id), HORIZONTAL_ALIGNMENT_LEFT, largeur, t, lignes, CHARTE.TEXTE)
	var bas := ""
	var qte: int = p["qte"]
	if qte > 1:
		bas = "×%d" % qte
	var f := OBJETS.fiche(id)
	if f.has("contenance"):
		bas = CHARTE.nombre(float(p["contenu"]), 2) + " L"
	var tc := roundi(c * 0.2)
	if bas != "":
		draw_string(CHARTE.chiffres(), Vector2(rect.position.x, rect.end.y - marge), bas, HORIZONTAL_ALIGNMENT_RIGHT, rect.size.x - marge, tc, CHARTE.DOUX)
	var etat: float = p["etat"]
	if etat < 0.999:                                      # usure : petite barre en bas à gauche
		var b := Rect2(rect.position.x + marge, rect.end.y - marge - 3.0, rect.size.x * 0.35, 3.0)
		draw_rect(b, CHARTE.CASE)
		draw_rect(Rect2(b.position, Vector2(b.size.x * etat, 3.0)), CHARTE.ROUILLE if etat < 0.35 else CHARTE.DOUX)


# Taille du nom d'un objet : normale, réduite jusqu'aux 2/3 si son plus long mot déborde de la case.
func _taille_nom(nom: String, largeur: float, c: float) -> int:
	var police := CHARTE.texte_moyen()
	var t := roundi(c * 0.235)
	var mini_t := roundi(c * 0.16)
	for mot in nom.split(" "):
		while t > mini_t and police.get_string_size(mot, HORIZONTAL_ALIGNMENT_LEFT, -1, t).x > largeur:
			t -= 1                                        # un point de moins jusqu'à ce que le mot tienne
	return t


# L'objet tenu suit la souris.
func _dessiner_tenue() -> void:
	if _tenue.is_empty():
		return
	var p: Dictionary = _tenue["p"]
	var t := OBJETS.taille(str(p["id"]), bool(_tenue["tourne_tenu"]))
	var coin := _souris - (Vector2(float(_tenue["dx"]), float(_tenue["dy"])) + Vector2(0.5, 0.5)) * _c
	var copie := p.duplicate()
	copie["tourne"] = _tenue["tourne_tenu"]
	_dessiner_objet(copie, Rect2(coin, Vector2(t) * _c).grow(-2.0), _c, null)


# Panneau de droite : l'objet choisi (sinon celui sous la souris).
func _dessiner_detail() -> void:
	var s := _selection if not _selection.is_empty() else _survol
	var r := _detail
	var c := _c
	var m := c * 0.35
	var x := r.position.x + m
	var l := r.size.x - 2.0 * m
	if s.is_empty():
		draw_string(CHARTE.titre(), r.position + Vector2(m, m + c * 0.36), "DÉTAIL", HORIZONTAL_ALIGNMENT_LEFT, -1, roundi(c * 0.36), CHARTE.AMBRE)
		draw_multiline_string(CHARTE.texte(), Vector2(x, r.position.y + c * 1.4), "Clique sur un objet pour le voir ici. Tab ou Échap pour fermer.", HORIZONTAL_ALIGNMENT_LEFT, l, roundi(c * 0.28), -1, CHARTE.DOUX)
		return
	var p: Dictionary = s["p"]
	var id: String = p["id"]
	var f := OBJETS.fiche(id)
	var ttitre := roundi(c * 0.36)
	draw_multiline_string(CHARTE.titre(), r.position + Vector2(m, m + ttitre), OBJETS.nom(id).to_upper(), HORIZONTAL_ALIGNMENT_LEFT, l, ttitre, 2, CHARTE.AMBRE)
	var y := r.position.y + c * 1.45
	var tt := roundi(c * 0.29)
	var description: String = f["description"]
	draw_multiline_string(CHARTE.texte(), Vector2(x, y), description, HORIZONTAL_ALIGNMENT_LEFT, l, tt, 6, CHARTE.TEXTE)
	var lignes := ceili(CHARTE.texte().get_multiline_string_size(description, HORIZONTAL_ALIGNMENT_LEFT, l, tt).y / maxf(1.0, CHARTE.texte().get_height(tt)))
	y += mini(lignes, 6) * CHARTE.texte().get_height(tt) + c * 0.3
	var tc := roundi(c * 0.23)
	var infos: Array = [["Poids", CHARTE.nombre(RANGEMENT.poids_pile(p), 2) + " kg"]]
	var qte: int = p["qte"]
	if OBJETS.pile_max(id) > 1:
		infos.append(["Quantité", "%d / %d" % [qte, OBJETS.pile_max(id)]])
	if f.has("contenance"):
		infos.append(["Contenu", CHARTE.nombre(float(p["contenu"]), 2) + " / " + CHARTE.nombre(float(f["contenance"])) + " L"])
	var etat: float = p["etat"]
	infos.append(["État", "Neuf" if etat > 0.95 else ("Bon" if etat > 0.6 else ("Usé" if etat > 0.3 else "Abîmé"))])
	var taille := OBJETS.taille(id, false)
	infos.append(["Place", "%d × %d cases" % [taille.x, taille.y]])
	for info: Array in infos:
		draw_string(CHARTE.chiffres(), Vector2(x, y), str(info[0]).to_upper(), HORIZONTAL_ALIGNMENT_LEFT, -1, tc, CHARTE.DOUX)
		draw_string(CHARTE.chiffres(), Vector2(x + l * 0.42, y), str(info[1]), HORIZONTAL_ALIGNMENT_LEFT, -1, tc, CHARTE.TEXTE)
		y += tc * 1.7
	if _selection.is_empty():
		return                                            # simple survol : pas de boutons
	var usage: String = f["usage"]
	var principal := {"manger": "Manger", "boire": "Boire", "soigner": "Se soigner"}.get(usage, "") as String
	if principal == "" and not s["r"].fixe:
		principal = _texte_ranger(s)
	var h := maxf(44.0, c * 0.8)                          # au moins 44 px : facile à viser
	var bas := r.end.y - m - h
	if principal != "":
		var b1 := Rect2(x, bas, l * 0.58, h)
		draw_rect(b1, CHARTE.AMBRE)
		draw_string(CHARTE.titre(), b1.position + Vector2(0, h * 0.5 + c * 0.11), principal.to_upper(), HORIZONTAL_ALIGNMENT_CENTER, b1.size.x, roundi(c * 0.3), CHARTE.FOND)
		_boutons.append([b1, "principal"])
	if not s["r"].fixe:
		var b2 := Rect2(x + l * 0.62, bas, l * 0.38, h)
		draw_rect(b2, CHARTE.BORD, false, 1.0)
		draw_string(CHARTE.titre(), b2.position + Vector2(0, h * 0.5 + c * 0.11), "JETER", HORIZONTAL_ALIGNMENT_CENTER, b2.size.x, roundi(c * 0.3), CHARTE.TEXTE)
		_boutons.append([b2, "jeter"])


# Annonce courte en bas au centre (« Tu bois. Reste 0,35 L. »), qui s'efface.
func _dessiner_message() -> void:
	var t := roundi(_c * 0.3)
	var police := CHARTE.texte_moyen()
	var l := police.get_string_size(_message, HORIZONTAL_ALIGNMENT_LEFT, -1, t).x + _c * 0.6
	var y := size.y - 76.0 - 1.3 * roundf(_c * 0.85) - _c * 0.9
	if ouvert:
		y = _panneaux[1].position.y - _c * 0.9 if _panneaux[1].position.y > _c else size.y - _c
	var r := Rect2((size.x - l) * 0.5, y, l, _c * 0.62)
	var a := clampf(_message_temps / 0.5, 0.0, 1.0)       # fondu sur la dernière demi-seconde
	draw_rect(r, Color(CHARTE.FOND, CHARTE.FOND.a * a))
	draw_rect(r, Color(CHARTE.BORD, a), false, 1.0)
	draw_string(police, r.position + Vector2(0, r.size.y * 0.5 + t * 0.36), _message, HORIZONTAL_ALIGNMENT_CENTER, r.size.x, t, Color(CHARTE.TEXTE, a))
