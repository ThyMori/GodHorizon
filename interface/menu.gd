# Menu du jeu, ouvert et fermé par Échap : met le jeu en pause et montre la souris.
# Pour l'instant : Reprendre et Quitter. Les prochaines étapes y ajouteront Carte, Réglages, Sauvegarder.
extends Control

const CHARTE := preload("res://interface/charte.gd")   # couleurs et polices de l'interface

## Envoyé à l'ouverture (vrai) et à la fermeture (faux).
signal ouvert_change(ouvert: bool)

var _boutons: VBoxContainer                              # colonne de boutons


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS              # doit marcher pendant la pause
	visible = false
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)  # couvre tout l'écran
	var voile := ColorRect.new()                         # assombrit le jeu derrière
	voile.color = CHARTE.VOILE
	voile.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(voile)
	var cadre := PanelContainer.new()                    # panneau au centre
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
	ajouter_bouton("Quitter le jeu", func() -> void: get_tree().quit())


## Ajoute un bouton au menu (les étapes suivantes en ajouteront d'autres).
func ajouter_bouton(texte: String, action: Callable) -> void:
	var b := Button.new()
	b.text = texte
	b.custom_minimum_size = Vector2(280.0, 44.0)         # grande zone à cliquer
	b.add_theme_font_override("font", CHARTE.texte_moyen())
	b.add_theme_font_size_override("font_size", 18)
	b.pressed.connect(action)
	_boutons.add_child(b)


## Ouvre ou ferme le menu.
func basculer() -> void:
	visible = not visible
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
