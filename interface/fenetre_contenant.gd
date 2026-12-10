# Fenêtre d'un contenant (1.74.0, « à la Fallout 3 ») : E sur un buffet, une caisse, un coffre, une armoire… ouvre
# la liste de ce qu'il contient (icône, nom, nombre) ; « Prendre » prend un objet, « Tout prendre » vide le
# meuble, E ou Échap referme. Le contenu vient de jeu/fouilles.gd (`contenu_ouvert`, `prendre`, `tout_prendre`) ;
# un meuble vidé se referme tout seul. Le monde continue de vivre pendant qu'elle est ouverte.
extends Control

const CHARTE := preload("res://interface/charte.gd")    # couleurs et polices
const SAC := preload("res://jeu/sac.gd")                # noms des objets
const ICONES := preload("res://interface/icones.gd")    # dessin des objets

## Envoyé quand la fenêtre s'ouvre ou se ferme (le joueur ne bouge plus pendant qu'elle est ouverte).
signal ouvert_change(ouvert: bool)

var _monde: Node                                          # le nœud Monde
var _fouilles: Node                                       # le système des meubles (jeu/fouilles.gd)
var _titre: Label                                         # nom du meuble
var _liste: VBoxContainer                                 # une ligne par objet
var _message: Label                                       # dernier message
var _tout: Button                                         # « Tout prendre »


func _ready() -> void:
	_monde = get_parent().get_parent()                   # Interface → Monde
	visible = false
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var cadre := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = CHARTE.FOND
	style.border_color = CHARTE.BORD
	style.set_border_width_all(1)
	style.set_content_margin_all(20.0)
	cadre.add_theme_stylebox_override("panel", style)
	cadre.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	cadre.grow_horizontal = Control.GROW_DIRECTION_BOTH
	cadre.grow_vertical = Control.GROW_DIRECTION_BOTH
	add_child(cadre)
	var colonne := VBoxContainer.new()
	colonne.add_theme_constant_override("separation", 8)
	colonne.custom_minimum_size = Vector2(420.0, 0.0)
	cadre.add_child(colonne)
	_titre = _texte("", 22, CHARTE.AMBRE)
	_titre.add_theme_font_override("font", CHARTE.titre())
	_titre.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	colonne.add_child(_titre)
	_liste = VBoxContainer.new()
	_liste.add_theme_constant_override("separation", 6)
	colonne.add_child(_liste)
	_tout = _bouton("Tout prendre", _prendre_tout)
	colonne.add_child(_tout)
	_message = _texte("", 15, CHARTE.DOUX)
	_message.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	colonne.add_child(_message)
	var aide := _texte("E ou Échap : refermer", 13, CHARTE.DOUX)
	aide.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	colonne.add_child(aide)


func _texte(t: String, taille: int, couleur: Color) -> Label:
	var l := Label.new()
	l.text = t
	l.add_theme_font_override("font", CHARTE.texte())
	l.add_theme_font_size_override("font_size", taille)
	l.add_theme_color_override("font_color", couleur)
	return l


func _bouton(t: String, quoi: Callable) -> Button:
	var b := Button.new()
	b.text = t
	b.custom_minimum_size = Vector2(120.0, 40.0)
	b.add_theme_font_override("font", CHARTE.texte_moyen())
	b.add_theme_font_size_override("font_size", 16)
	b.pressed.connect(quoi)
	return b


## Ouvre le meuble en cours de jeu/fouilles.gd.
func ouvrir(fouilles: Node) -> void:
	_fouilles = fouilles
	_message.text = ""
	_remplir()
	if _liste.get_child_count() == 0:
		return                                            # rien dedans : ne s'ouvre pas
	visible = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	ouvert_change.emit(true)


## Referme la fenêtre.
func fermer() -> void:
	if not visible:
		return
	visible = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	ouvert_change.emit(false)


# Une ligne par objet du meuble.
func _remplir() -> void:
	for n: Node in _liste.get_children():
		n.queue_free()
	_titre.text = str(_fouilles.call("nom_ouvert"))
	var contenu: Dictionary = _fouilles.call("contenu_ouvert")
	for objet: String in contenu:
		var ligne := HBoxContainer.new()
		ligne.add_theme_constant_override("separation", 10)
		var icone := Control.new()
		icone.set_script(ICONES)
		icone.custom_minimum_size = Vector2(44.0, 44.0)
		icone.set("objet", objet)
		ligne.add_child(icone)
		var l := _texte("%s × %d" % [str(SAC.OBJETS[objet]["nom"]), int(contenu[objet])], 17, CHARTE.TEXTE)
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		ligne.add_child(l)
		ligne.add_child(_bouton("Prendre", _prendre.bind(objet)))
		_liste.add_child(ligne)
	_tout.visible = contenu.size() > 1


func _prendre(objet: String) -> void:
	_message.text = str(_fouilles.call("prendre", objet))
	_apres()


func _prendre_tout() -> void:
	_message.text = str(_fouilles.call("tout_prendre"))
	_apres()


# Remet la liste à jour ; un meuble vidé se referme.
func _apres() -> void:
	_remplir()
	if _liste.get_child_count() == 0:
		var m := _message.text
		fermer()
		_monde.avertir(m, 3.5)


func _unhandled_input(event: InputEvent) -> void:
	if visible and event is InputEventKey and event.pressed and not event.echo and (event.physical_keycode == KEY_ESCAPE or event.is_action("activer")):
		fermer()
		get_viewport().set_input_as_handled()
