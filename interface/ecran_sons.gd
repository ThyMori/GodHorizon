# Écran « Sons » du menu Échap (1.75.0) : un curseur par catégorie de volume (général, ambiances, pas, actions, musique).
# Chaque changement est appliqué aussitôt (on entend les ambiances pendant qu'on règle) et gardé par jeu/sons.gd.
extends Control

const CHARTE := preload("res://interface/charte.gd")    # couleurs et polices de l'interface
const MIX := preload("res://noyau/sons_mix.gd")          # catégories et libellés

## Envoyé quand on revient au menu.
signal ferme

var _sons: Node                                          # jeu/sons.gd (volumes)
var _curseurs := {}                                      # catégorie → curseur
var _valeurs := {}                                       # catégorie → texte du pourcentage


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS              # le menu met le jeu en pause
	visible = false
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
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
	colonne.add_theme_constant_override("separation", 12)
	cadre.add_child(colonne)
	var titre := _texte("SONS", 26, CHARTE.AMBRE)
	titre.add_theme_font_override("font", CHARTE.titre())
	titre.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	colonne.add_child(titre)
	var grille := GridContainer.new()                    # libellé | curseur | pourcentage
	grille.columns = 3
	grille.add_theme_constant_override("h_separation", 14)
	grille.add_theme_constant_override("v_separation", 10)
	colonne.add_child(grille)
	for c: String in MIX.CATEGORIES:
		grille.add_child(_texte(str(MIX.LIBELLES[c]), 16, CHARTE.TEXTE))
		var s := HSlider.new()
		s.min_value = 0.0
		s.max_value = 100.0
		s.step = 5.0
		s.custom_minimum_size = Vector2(260.0, 24.0)
		s.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		s.value_changed.connect(_change.bind(c))
		grille.add_child(s)
		_curseurs[c] = s
		var v := _texte("", 16, CHARTE.DOUX)
		v.custom_minimum_size = Vector2(52.0, 0.0)
		grille.add_child(v)
		_valeurs[c] = v
	colonne.add_child(_texte("La musique est lointaine et rare : elle suit l'heure, la météo, le froid, le danger et le feu.", 13, CHARTE.DOUX))
	var retour := Button.new()
	retour.text = "Retour"
	retour.custom_minimum_size = Vector2(280.0, 44.0)
	retour.add_theme_font_override("font", CHARTE.texte_moyen())
	retour.add_theme_font_size_override("font_size", 18)
	retour.pressed.connect(fermer)
	colonne.add_child(retour)


## Montre l'écran avec les volumes actuels (sons : le nœud jeu/sons.gd).
func ouvrir(sons: Node) -> void:
	_sons = sons
	for c: String in MIX.CATEGORIES:
		var pct := roundi(float(sons.volumes[c]) * 100.0)
		(_curseurs[c] as HSlider).set_value_no_signal(pct)
		(_valeurs[c] as Label).text = "%d %%" % pct
	visible = true


## Cache l'écran et rend la main au menu.
func fermer() -> void:
	if not visible:
		return
	visible = false
	ferme.emit()


# Un curseur a bougé : le volume est réglé tout de suite.
func _change(valeur: float, categorie: String) -> void:
	(_valeurs[categorie] as Label).text = "%d %%" % roundi(valeur)
	if _sons != null:
		_sons.call("regler", categorie, valeur / 100.0)


func _texte(t: String, taille: int, couleur: Color) -> Label:
	var l := Label.new()
	l.text = t
	l.add_theme_font_override("font", CHARTE.texte())
	l.add_theme_font_size_override("font_size", taille)
	l.add_theme_color_override("font_color", couleur)
	return l
