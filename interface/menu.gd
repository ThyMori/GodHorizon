# Menu du jeu, ouvert et fermé par Échap : met le jeu en pause et montre la souris.
# Pour l'instant : Reprendre, Touches (écran d'affectation) et Quitter.
extends Control

const CHARTE := preload("res://interface/charte.gd")   # couleurs et polices de l'interface
const ECRAN_TOUCHES := preload("res://interface/ecran_touches.gd")   # écran « Touches »
const ECRAN_SONS := preload("res://interface/ecran_sons.gd")         # (1.75.0) écran « Sons » (volumes par catégorie)
const ECRAN_AFFICHAGE := preload("res://interface/ecran_affichage.gd")   # (1.87.0) écran « Affichage » (détails graphiques)

## Envoyé à l'ouverture (vrai) et à la fermeture (faux).
signal ouvert_change(ouvert: bool)

var _boutons: VBoxContainer                              # colonne de boutons
var _cadre: PanelContainer                               # panneau des boutons (caché pendant l'écran « Touches »)
var _touches: ECRAN_TOUCHES                              # écran « Touches »
var _sons: Control = ECRAN_SONS.new()                    # (1.75.0) écran « Sons »
var _affichage: Control = ECRAN_AFFICHAGE.new()          # (1.87.0) écran « Affichage »


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS              # doit marcher pendant la pause
	visible = false
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)  # couvre tout l'écran
	var voile := ColorRect.new()                         # assombrit le jeu derrière
	voile.color = CHARTE.VOILE
	voile.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(voile)
	var cadre := PanelContainer.new()                    # panneau au centre
	_cadre = cadre
	var style := StyleBoxFlat.new()
	style.bg_color = CHARTE.FOND
	style.border_color = CHARTE.BORD
	style.set_border_width_all(1)
	style.set_content_margin_all(28.0)
	cadre.add_theme_stylebox_override("panel", style)
	cadre.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	cadre.grow_horizontal = Control.GROW_DIRECTION_BOTH  # grandit autour du centre
	cadre.grow_vertical = Control.GROW_DIRECTION_BOTH
	add_child(cadre)
	_boutons = VBoxContainer.new()
	_boutons.add_theme_constant_override("separation", 10)
	cadre.add_child(_boutons)
	var titre := Label.new()                             # titre du menu
	titre.text = "GODHORIZON"
	titre.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	titre.add_theme_font_override("font", CHARTE.titre())
	titre.add_theme_font_size_override("font_size", 30)
	titre.add_theme_color_override("font_color", CHARTE.AMBRE)
	_boutons.add_child(titre)
	ajouter_bouton("Reprendre", basculer)
	ajouter_bouton("Touches", _ouvrir_touches)
	_touches = ECRAN_TOUCHES.new()                       # écran d'affectation des touches, caché
	add_child(_touches)
	_touches.ferme.connect(_fermer_touches)
	ajouter_bouton("Sons", _ouvrir_sons)
	add_child(_sons)                                     # (1.75.0) écran « Sons », caché
	_sons.ferme.connect(_fermer_sons)
	ajouter_bouton("Affichage", _ouvrir_affichage)       # (1.87.0) détails graphiques
	add_child(_affichage)                                # écran « Affichage », caché
	_affichage.ferme.connect(_fermer_affichage)
	ajouter_bouton("Plein écran (F11)", func() -> void:
		var rendu := get_node_or_null("../../Rendu")
		if rendu != null:
			rendu.call("basculer_plein_ecran"))
	ajouter_bouton("Quitter le jeu", func() -> void: get_tree().quit())
	var version := Label.new()                           # (1.87.0) numéro de version, pour les rapports
	version.text = "Version " + str(ProjectSettings.get_setting("application/config/version", "?"))
	version.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	version.add_theme_font_override("font", CHARTE.texte())
	version.add_theme_font_size_override("font_size", 14)
	version.add_theme_color_override("font_color", CHARTE.DOUX)
	_boutons.add_child(version)


## Ajoute un bouton au menu (les étapes suivantes en ajouteront d'autres).
func ajouter_bouton(texte: String, action: Callable) -> void:
	var b := Button.new()
	b.text = texte
	b.custom_minimum_size = Vector2(280.0, 44.0)         # grande zone à cliquer
	b.add_theme_font_override("font", CHARTE.texte_moyen())
	b.add_theme_font_size_override("font_size", 18)
	b.pressed.connect(action)
	_boutons.add_child(b)


# Montre l'écran « Touches » à la place des boutons.
func _ouvrir_touches() -> void:
	_cadre.visible = false
	_touches.ouvrir()


# Retour de l'écran « Touches » : les boutons reviennent.
func _fermer_touches() -> void:
	_cadre.visible = true
	(_boutons.get_child(2) as Button).grab_focus()       # « Touches » reste choisi


# (1.75.0) Montre l'écran « Sons » à la place des boutons.
func _ouvrir_sons() -> void:
	var sons := get_node_or_null("../../Sons")
	if sons == null:
		return
	_cadre.visible = false
	_sons.call("ouvrir", sons)


# Retour de l'écran « Sons » : les boutons reviennent.
func _fermer_sons() -> void:
	_cadre.visible = true
	(_boutons.get_child(3) as Button).grab_focus()       # « Sons » reste choisi


# (1.87.0) Montre l'écran « Affichage » à la place des boutons.
func _ouvrir_affichage() -> void:
	var rendu := get_node_or_null("../../Rendu")
	if rendu == null:
		return
	_cadre.visible = false
	_affichage.call("ouvrir", rendu)


# Retour de l'écran « Affichage » : les boutons reviennent.
func _fermer_affichage() -> void:
	_cadre.visible = true
	(_boutons.get_child(4) as Button).grab_focus()       # « Affichage » reste choisi


## Ouvre ou ferme le menu.
func basculer() -> void:
	visible = not visible
	if not visible and _touches.visible:
		_touches.fermer()                                # fermer le menu ferme aussi l'écran « Touches »
	if not visible and _sons.visible:
		_sons.visible = false                            # (1.75.0) et l'écran « Sons »
		_cadre.visible = true
	if not visible and _affichage.visible:
		_affichage.visible = false                       # (1.87.0) et l'écran « Affichage »
		_cadre.visible = true
	get_tree().paused = visible                          # pause pendant le menu
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if visible else Input.MOUSE_MODE_CAPTURED
	if visible:
		(_boutons.get_child(1) as Button).grab_focus()   # « Reprendre » choisi au clavier
	ouvert_change.emit(visible)


func _unhandled_input(event: InputEvent) -> void:
	# Échap (la console, si elle est ouverte, l'a déjà pris pour se fermer).
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_ESCAPE:
		basculer()
		get_viewport().set_input_as_handled()
