# Écran « Touches » du menu Échap : une ligne par commande, un clic sur la touche puis un appui sur
# la nouvelle touche pour la changer. Une touche déjà prise est échangée avec l'autre commande ;
# ², Échap et F3 restent réservées. Tout est gardé aussitôt dans user://touches.cfg.
extends Control

const CHARTE := preload("res://interface/charte.gd")    # couleurs et polices de l'interface
const TOUCHES := preload("res://joueur/touches.gd")    # commandes et touches choisies

## Envoyé quand on revient au menu.
signal ferme

var _grille: GridContainer                               # libellé | touche, une ligne par commande
var _message: Label                                      # dernier message (échange, refus…)
var _boutons := {}                                       # nom de commande → bouton de sa touche
var _attendue := ""                                      # commande qui attend sa nouvelle touche ("" = aucune)


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS              # le menu met le jeu en pause
	visible = false
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)   # couvre tout l'écran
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
	cadre.add_child(colonne)
	var titre := _texte("TOUCHES", 26, CHARTE.AMBRE)     # titre
	titre.add_theme_font_override("font", CHARTE.titre())
	titre.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	colonne.add_child(titre)
	colonne.add_child(_texte("Clique sur une touche puis appuie sur la nouvelle (Échap annule).\nRéservées : ² console, Échap menu, F3 mesures.", 14, CHARTE.DOUX))
	var defile := ScrollContainer.new()                  # la liste défile si l'écran est petit
	defile.custom_minimum_size = Vector2(640.0, 430.0)
	defile.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	colonne.add_child(defile)
	_grille = GridContainer.new()
	_grille.columns = 2
	_grille.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_grille.add_theme_constant_override("v_separation", 4)
	defile.add_child(_grille)
	for a: Array in TOUCHES.ACTIONS:                     # une ligne par commande
		var nom: String = a[0]
		var pret: bool = a[3]
		var l := _texte(String(a[1]), 16, CHARTE.TEXTE if pret else CHARTE.DOUX)   # « plus tard » en gris
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_grille.add_child(l)
		var b := Button.new()
		b.custom_minimum_size = Vector2(190.0, 34.0)     # zone assez grande pour cliquer
		b.add_theme_font_override("font", CHARTE.texte_moyen())
		b.add_theme_font_size_override("font_size", 16)
		b.pressed.connect(_choisir.bind(nom))            # clic : on attend la nouvelle touche
		_grille.add_child(b)
		_boutons[nom] = b
	_message = _texte("", 14, CHARTE.AMBRE)
	_message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_message.custom_minimum_size = Vector2(640.0, 40.0)
	colonne.add_child(_message)
	var bas := HBoxContainer.new()                       # boutons du bas
	bas.alignment = BoxContainer.ALIGNMENT_CENTER
	bas.add_theme_constant_override("separation", 16)
	colonne.add_child(bas)
	bas.add_child(_bouton("Touches de Skyrim", _par_defaut))
	bas.add_child(_bouton("Retour", fermer))


# Étiquette de texte à la charte.
func _texte(texte: String, taille: int, couleur: Color) -> Label:
	var l := Label.new()
	l.text = texte
	l.add_theme_font_override("font", CHARTE.texte())
	l.add_theme_font_size_override("font_size", taille)
	l.add_theme_color_override("font_color", couleur)
	return l


# Bouton du bas de l'écran.
func _bouton(texte: String, action: Callable) -> Button:
	var b := Button.new()
	b.text = texte
	b.custom_minimum_size = Vector2(220.0, 44.0)         # grande zone à cliquer
	b.add_theme_font_override("font", CHARTE.texte_moyen())
	b.add_theme_font_size_override("font_size", 17)
	b.pressed.connect(action)
	return b


## Ouvre l'écran (depuis le menu).
func ouvrir() -> void:
	visible = true
	_attendue = ""
	_message.text = ""
	_rafraichir()
	(_boutons[String(TOUCHES.ACTIONS[0][0])] as Button).grab_focus()   # première ligne choisie au clavier


## Ferme l'écran et revient au menu.
func fermer() -> void:
	visible = false
	_attendue = ""
	ferme.emit()


# Écrit sur chaque bouton le nom de sa touche.
func _rafraichir() -> void:
	for nom: String in _boutons:
		var b: Button = _boutons[nom]
		b.text = "…appuie sur une touche" if nom == _attendue else TOUCHES.nom_touche(int(TOUCHES.choix.get(nom, 0)))


# Clic sur une touche : on attend la nouvelle.
func _choisir(nom: String) -> void:
	_attendue = nom
	_message.text = "Nouvelle touche pour « %s » ?" % TOUCHES.libelle(nom)
	_rafraichir()


# Remet les touches de Skyrim.
func _par_defaut() -> void:
	TOUCHES.remettre_par_defaut()
	TOUCHES.appliquer()                                  # effet immédiat
	TOUCHES.enregistrer()                                # gardé
	_attendue = ""
	_message.text = "Touches de Skyrim remises."
	_rafraichir()


func _input(event: InputEvent) -> void:
	var touche := event as InputEventKey                 # null si ce n'est pas une touche
	if not visible or touche == null or not touche.pressed or touche.echo:
		return
	get_viewport().set_input_as_handled()                # ni le menu, ni la console, ni les boutons ne la reçoivent
	var code := int(touche.physical_keycode)
	if code == 0:
		code = int(touche.keycode)                       # touche sans position connue : on prend son code
	if _attendue == "":
		if code == KEY_ESCAPE:
			fermer()                                     # Échap : retour au menu
		elif code in [KEY_ENTER, KEY_KP_ENTER, KEY_SPACE, KEY_UP, KEY_DOWN, KEY_TAB]:
			_naviguer(touche)                            # navigation au clavier dans la liste
		return
	if code == KEY_ESCAPE:
		_message.text = "Annulé."                        # Échap : on garde l'ancienne touche
	else:
		var m := TOUCHES.affecter(_attendue, code)       # échange si besoin, pose et enregistre
		_message.text = m if m != "" else "« %s » : %s." % [TOUCHES.libelle(_attendue), TOUCHES.nom_touche(code)]
	_attendue = ""
	_rafraichir()


# Laisse Godot déplacer le choix au clavier (flèches, Tab) et valider (Entrée, Espace).
func _naviguer(touche: InputEventKey) -> void:
	var f := get_viewport().gui_get_focus_owner()
	if f == null:
		return
	match touche.physical_keycode:
		KEY_UP:
			var p := f.find_prev_valid_focus()
			if p != null:
				p.grab_focus()
		KEY_DOWN, KEY_TAB:
			var n := f.find_next_valid_focus()
			if n != null:
				n.grab_focus()
		_:
			if f is Button:
				(f as Button).pressed.emit()             # Entrée ou Espace : comme un clic
