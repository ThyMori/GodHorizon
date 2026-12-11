# Feuille de personnage (1.88.0, touche K) : une ligne par compétence (niveau 0 à 100 avec barre, jets lancés et
# réussites), l'option « Montrer les jets de dés » et les derniers jets. Lit jeu/competences.gd et jeu/jets.gd.
# Le monde continue de vivre pendant qu'elle est ouverte ; le joueur ne bouge plus. K ou Échap la ferme.
extends Control

const CHARTE := preload("res://interface/charte.gd")    # couleurs et polices de l'interface
const ARTISANAT := preload("res://noyau/artisanat.gd")  # liste des compétences

## Envoyé quand la fenêtre s'ouvre ou se ferme (le joueur ne bouge plus pendant qu'elle est ouverte).
signal ouvert_change(ouvert: bool)

var _monde: Node                                          # le nœud Monde
var _lignes := VBoxContainer.new()                        # les compétences, refaites à l'ouverture
var _derniers := Label.new()                              # derniers jets
var _case: CheckButton                                    # « Montrer les jets de dés »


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
	cadre.grow_horizontal = Control.GROW_DIRECTION_BOTH
	cadre.grow_vertical = Control.GROW_DIRECTION_BOTH
	add_child(cadre)
	var colonne := VBoxContainer.new()
	colonne.add_theme_constant_override("separation", 10)
	colonne.custom_minimum_size = Vector2(560.0, 0.0)
	cadre.add_child(colonne)
	var titre := _texte("FEUILLE DE PERSONNAGE", 26, CHARTE.AMBRE)
	titre.add_theme_font_override("font", CHARTE.titre())
	titre.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	colonne.add_child(titre)
	colonne.add_child(_texte("Les compétences montent en les pratiquant. Chaque action risquée est un jet de d100 sous ton niveau.", 13, CHARTE.DOUX))
	_lignes.add_theme_constant_override("separation", 8)
	colonne.add_child(_lignes)
	_case = CheckButton.new()
	_case.text = "Montrer les jets de dés"
	_case.add_theme_font_override("font", CHARTE.texte())
	_case.toggled.connect(_basculer_des)
	colonne.add_child(_case)
	_derniers.add_theme_font_override("font", CHARTE.texte())
	_derniers.add_theme_font_size_override("font_size", 13)
	_derniers.add_theme_color_override("font_color", CHARTE.DOUX)
	colonne.add_child(_derniers)
	colonne.add_child(_texte("K ou Échap : fermer", 13, CHARTE.DOUX))


# Texte à la police de la charte.
func _texte(t: String, taille: int, couleur: Color) -> Label:
	var l := Label.new()
	l.text = t
	l.add_theme_font_override("font", CHARTE.texte())
	l.add_theme_font_size_override("font_size", taille)
	l.add_theme_color_override("font_color", couleur)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return l


## Ouvre la feuille avec les niveaux du moment.
func ouvrir() -> void:
	ARTISANAT.charger()
	var competences := _monde.get_node("Competences")
	var jets := _monde.get_node("Jets")
	for e in _lignes.get_children():                     # lignes refaites à chaque ouverture
		e.queue_free()
	var toutes: Dictionary = ARTISANAT.competences.duplicate()
	for nom: String in toutes:
		var niveau := float(competences.call("niveau", nom))
		var s: Array = (jets.get("stats") as Dictionary).get(nom, [0, 0])
		var ligne := HBoxContainer.new()
		ligne.add_theme_constant_override("separation", 12)
		var libelle := _texte(str((toutes[nom] as Dictionary)["nom"]), 16, CHARTE.TEXTE)
		libelle.custom_minimum_size = Vector2(150.0, 0.0)
		ligne.add_child(libelle)
		var barre := ProgressBar.new()
		barre.min_value = 0.0
		barre.max_value = 100.0
		barre.value = niveau
		barre.show_percentage = false
		barre.custom_minimum_size = Vector2(190.0, 18.0)
		barre.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		ligne.add_child(barre)
		var valeur := _texte("%.1f" % niveau, 16, CHARTE.AMBRE)
		valeur.custom_minimum_size = Vector2(52.0, 0.0)
		ligne.add_child(valeur)
		var jeu := "%d jets, %d réussis" % [int(s[0]), int(s[1])] if int(s[0]) > 0 else "—"
		ligne.add_child(_texte(jeu, 13, CHARTE.DOUX))
		ligne.tooltip_text = str((toutes[nom] as Dictionary)["desc"])   # description au survol
		_lignes.add_child(ligne)
	_case.set_pressed_no_signal(bool(jets.get("montrer")))
	var d: Array[String] = jets.get("derniers")
	_derniers.text = "Derniers jets :\n" + "\n".join(d) if not d.is_empty() else ""
	visible = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE          # souris libre (case à cocher)
	ouvert_change.emit(true)


## Ferme la fenêtre et rend la main au joueur.
func fermer() -> void:
	visible = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED         # la souris sert de nouveau à regarder
	ouvert_change.emit(false)


# La case « Montrer les jets » a changé.
func _basculer_des(v: bool) -> void:
	_monde.get_node("Jets").call("regler_montrer", v)


# K ouvre ou ferme ; Échap ferme sans ouvrir le menu.
func _input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed and not event.echo):
		return
	if visible and (event as InputEventKey).physical_keycode == KEY_ESCAPE:
		fermer()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("personnage"):
		if visible:
			fermer()
		elif bool(_monde.get_node("Joueur").commandes_actives):
			ouvrir()
		else:
			return
		get_viewport().set_input_as_handled()
