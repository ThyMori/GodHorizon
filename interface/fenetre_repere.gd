# Petite fenêtre des repères personnels (1.43.0, touche B) : une seule ligne à remplir, puis Entrée.
# Loin de tout repère, elle en pose un nouveau un pas devant le personnage ; à moins de 15 m d'un repère,
# elle le modifie (nouveau nom, ou bouton « Effacer »). Échap (ou Entrée sur un champ vide) ferme sans rien changer.
# Le monde continue de vivre pendant qu'elle est ouverte ; le joueur ne bouge plus.
extends Control

const CHARTE := preload("res://interface/charte.gd")    # couleurs et polices de l'interface
const REPERES := preload("res://jeu/reperes.gd")        # dates et distances lisibles

## Envoyé quand la fenêtre s'ouvre ou se ferme (le joueur ne bouge plus pendant qu'elle est ouverte).
signal ouvert_change(ouvert: bool)

var _monde: Node                                          # le nœud Monde
var _titre: Label                                         # « NOUVEAU REPÈRE » ou « REPÈRE »
var _detail: Label                                        # date de pose du repère modifié
var _saisie: LineEdit                                     # le nom
var _effacer: Button                                      # efface le repère modifié
var _rang := -1                                           # repère modifié (-1 : nouveau repère)


func _ready() -> void:
	_monde = get_parent().get_parent()                   # Interface → Monde
	visible = false
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)   # couvre l'écran (les clics à côté ne passent pas au jeu)
	var cadre := PanelContainer.new()                    # panneau au centre
	var style := StyleBoxFlat.new()
	style.bg_color = CHARTE.FOND
	style.border_color = CHARTE.BORD
	style.set_border_width_all(1)
	style.set_content_margin_all(24.0)
	cadre.add_theme_stylebox_override("panel", style)
	cadre.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	cadre.grow_horizontal = Control.GROW_DIRECTION_BOTH  # grandit autour du centre
	cadre.grow_vertical = Control.GROW_DIRECTION_BOTH
	add_child(cadre)
	var colonne := VBoxContainer.new()
	colonne.add_theme_constant_override("separation", 10)
	colonne.custom_minimum_size = Vector2(440.0, 0.0)    # largeur fixe : la fenêtre ne saute pas
	cadre.add_child(colonne)
	_titre = _texte("", 26, CHARTE.REPERE)
	_titre.add_theme_font_override("font", CHARTE.titre())
	_titre.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	colonne.add_child(_titre)
	_detail = _texte("", 14, CHARTE.DOUX)
	_detail.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	colonne.add_child(_detail)
	_saisie = LineEdit.new()
	_saisie.placeholder_text = "Mon hôtel, le théâtre, la salle…"   # exemples de Thierry
	_saisie.add_theme_font_override("font", CHARTE.texte())
	_saisie.add_theme_font_size_override("font_size", 20)
	_saisie.max_length = 60                              # un nom, pas un roman
	colonne.add_child(_saisie)
	_effacer = Button.new()
	_effacer.text = "Effacer ce repère"
	_effacer.add_theme_font_override("font", CHARTE.texte())
	_effacer.pressed.connect(_effacer_repere)
	colonne.add_child(_effacer)
	var aide := _texte("Entrée : valider · Échap : fermer · liste : console « reperes »", 13, CHARTE.DOUX)
	aide.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	colonne.add_child(aide)


# Texte à la police de la charte.
func _texte(t: String, taille: int, couleur: Color) -> Label:
	var l := Label.new()
	l.text = t
	l.add_theme_font_override("font", CHARTE.texte())
	l.add_theme_font_size_override("font_size", taille)
	l.add_theme_color_override("font_color", couleur)
	return l


## Ouvre la fenêtre : modifier le repère tout proche s'il y en a un, sinon en poser un nouveau.
func ouvrir() -> void:
	var reperes: Node = _monde.get_node("Reperes")
	_rang = int(reperes.proche_du_joueur())
	if _rang >= 0:                                       # un repère à moins de 15 m : on le modifie
		var r: Dictionary = reperes.liste[_rang]
		_titre.text = "REPÈRE"
		_detail.text = "Posé le " + REPERES.texte_date(int(r.get("pose", 0))) + " · nouveau nom puis Entrée"
		_saisie.text = str(r["nom"])
		_effacer.visible = true
	else:                                                # sinon : nouveau repère
		_titre.text = "NOUVEAU REPÈRE"
		_detail.text = "Il sera posé juste devant toi."
		_saisie.text = ""
		_effacer.visible = false
	visible = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE          # souris libre (bouton « Effacer »)
	_saisie.grab_focus()                                 # on peut taper tout de suite
	_saisie.select_all()                                 # (un nom existant se remplace en tapant)
	ouvert_change.emit(true)


## Ferme la fenêtre et rend la main au joueur.
func fermer() -> void:
	visible = false
	_saisie.release_focus()
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED         # la souris sert de nouveau à regarder
	ouvert_change.emit(false)


# Entrée : pose ou renomme ; un nom vide ne pose rien.
func _valider() -> void:
	var nom := _saisie.text.strip_edges()
	var reperes: Node = _monde.get_node("Reperes")
	if nom == "":
		fermer()                                         # rien d'écrit : rien ne change
		return
	if _rang >= 0:
		reperes.renommer(_rang, nom)
		_monde.avertir("Repère renommé : " + nom)
	else:
		reperes.poser(nom)
		_monde.avertir("Repère posé : " + nom)
	fermer()


# Bouton « Effacer ce repère ».
func _effacer_repere() -> void:
	var reperes: Node = _monde.get_node("Reperes")
	if _rang >= 0:
		var nom := str(reperes.liste[_rang]["nom"])
		reperes.effacer(_rang)
		_monde.avertir("Repère effacé : " + nom)
	fermer()


# Avant le champ de saisie (qui garderait Entrée et Échap pour lui) : Entrée valide, Échap ferme.
func _input(event: InputEvent) -> void:
	if not visible or not (event is InputEventKey and event.pressed and not event.echo):
		return
	var touche := event as InputEventKey
	if touche.physical_keycode == KEY_ESCAPE:
		fermer()                                          # le menu ne s'ouvre pas
		get_viewport().set_input_as_handled()
	elif touche.physical_keycode == KEY_ENTER or touche.physical_keycode == KEY_KP_ENTER:
		_valider()
		get_viewport().set_input_as_handled()


# B (hors de toute fenêtre) : ouvre.
func _unhandled_input(event: InputEvent) -> void:
	if visible or not (event is InputEventKey and event.pressed and not event.echo):
		return
	var joueur: Node = _monde.get_node("Joueur")
	if event.is_action("repere") and bool(joueur.commandes_actives) and not bool(joueur.gele):
		ouvrir()
		get_viewport().set_input_as_handled()
