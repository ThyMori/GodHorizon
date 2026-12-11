# Écran « Affichage » du menu Échap (1.87.0) : préréglages et un menu déroulant par détail graphique.
# Chaque changement est appliqué et gardé aussitôt par jeu/rendu.gd (user://affichage.cfg).
extends Control

const CHARTE := preload("res://interface/charte.gd")         # couleurs et polices de l'interface
const AFFICHAGE := preload("res://noyau/affichage.gd")       # liste des réglages

## Envoyé quand on revient au menu.
signal ferme

var _rendu: Node                                             # jeu/rendu.gd
var _listes := {}                                            # nom du réglage → menu déroulant


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS                  # le menu met le jeu en pause
	visible = false
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var cadre := PanelContainer.new()                        # panneau au centre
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
	colonne.add_theme_constant_override("separation", 12)
	cadre.add_child(colonne)
	var titre := _texte("AFFICHAGE", 26, CHARTE.AMBRE)
	titre.add_theme_font_override("font", CHARTE.titre())
	titre.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	colonne.add_child(titre)
	var rangee := HBoxContainer.new()                        # préréglages
	rangee.add_theme_constant_override("separation", 8)
	rangee.alignment = BoxContainer.ALIGNMENT_CENTER
	colonne.add_child(rangee)
	for nom: String in AFFICHAGE.PREREGLAGES:
		var b := Button.new()
		b.text = nom
		b.custom_minimum_size = Vector2(130.0, 36.0)
		b.pressed.connect(_prereglage.bind(nom))
		rangee.add_child(b)
	var defile := ScrollContainer.new()                      # la liste est longue : elle défile
	defile.custom_minimum_size = Vector2(640.0, 440.0)
	defile.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	colonne.add_child(defile)
	var grille := GridContainer.new()                        # libellé | choix
	grille.columns = 2
	grille.add_theme_constant_override("h_separation", 18)
	grille.add_theme_constant_override("v_separation", 8)
	defile.add_child(grille)
	for r: Array in AFFICHAGE.REGLAGES:
		var nom := str(r[0])
		var l := _texte(str(r[1]), 16, CHARTE.TEXTE)
		l.custom_minimum_size = Vector2(300.0, 0.0)
		l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		grille.add_child(l)
		var o := OptionButton.new()
		o.custom_minimum_size = Vector2(240.0, 32.0)
		for c: String in r[2]:
			o.add_item(c)
		o.item_selected.connect(_choisi.bind(nom))
		grille.add_child(o)
		_listes[nom] = o
	colonne.add_child(_texte("Par défaut : réglé pour l'Intel Iris Xe. Avec une vraie carte graphique, essaie « Élevé » ou « Ultra ». Les distances replantent la forêt, l'herbe et les bâtiments.", 13, CHARTE.DOUX))
	var retour := Button.new()
	retour.text = "Retour"
	retour.custom_minimum_size = Vector2(280.0, 44.0)
	retour.add_theme_font_override("font", CHARTE.texte_moyen())
	retour.add_theme_font_size_override("font_size", 18)
	retour.pressed.connect(fermer)
	colonne.add_child(retour)


## Montre l'écran avec les réglages actuels (rendu : le nœud jeu/rendu.gd).
func ouvrir(rendu: Node) -> void:
	_rendu = rendu
	_actualiser()
	visible = true


## Cache l'écran et rend la main au menu.
func fermer() -> void:
	if not visible:
		return
	visible = false
	ferme.emit()


# Remet chaque menu déroulant sur le choix en cours.
func _actualiser() -> void:
	for nom: String in _listes:
		(_listes[nom] as OptionButton).select(int(AFFICHAGE.choix.get(nom, 0)))


# Un menu a changé : réglage appliqué tout de suite.
func _choisi(indice: int, nom: String) -> void:
	if _rendu != null:
		_rendu.call("regler", nom, indice)


# Un préréglage est choisi : tout est appliqué, les menus suivent.
func _prereglage(nom: String) -> void:
	if _rendu != null:
		_rendu.call("prereglage", nom)
	_actualiser()


func _texte(t: String, taille: int, couleur: Color) -> Label:
	var l := Label.new()
	l.text = t
	l.add_theme_font_override("font", CHARTE.texte())
	l.add_theme_font_size_override("font_size", taille)
	l.add_theme_color_override("font_color", couleur)
	return l
