# Écran du miroir (1.73.0) : on se voit de près à gauche (le glisser de la souris tourne la tête), et à droite on
# choisit coiffure, couleur des cheveux, barbe, yeux, teint et carrure avec ‹ et ›, comme devant le miroir de
# Fallout 3 ou de Skyrim. Les choix se voient tout de suite dans l'aperçu ; « Valider » (ou Entrée) les garde et
# les envoie au personnage du monde, « Annuler » (ou Échap) les laisse de côté. Le monde continue de vivre
# derrière ; le joueur ne bouge plus. Ouvert par jeu/miroirs.gd (miroir mural, miroir de poche, console).
extends Control

const CHARTE := preload("res://interface/charte.gd")           # couleurs et polices de l'interface
const APERCU := preload("res://interface/apercu_personnage.gd")   # personnage en 3D (gros plan du visage)
const VISAGE := preload("res://noyau/visage.gd")               # choix du visage

## Envoyé quand la fenêtre s'ouvre ou se ferme (le joueur ne bouge plus pendant qu'elle est ouverte).
signal ouvert_change(ouvert: bool)

var _monde: Node                                          # le nœud Monde
var _corps: Node                                          # le personnage (joueur/corps.gd)
var _apercu: SubViewportContainer                         # le visage en 3D
var _origine: Label                                       # phrase du haut (quel miroir)
var _valeurs := {}                                        # clé du réglage → étiquette de la valeur choisie
var _brouillon := {}                                      # visage en cours de choix


func _ready() -> void:
	_monde = get_parent().get_parent()                   # Interface → Monde
	visible = false
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)   # couvre l'écran (les clics à côté ne passent pas au jeu)
	var cadre := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = CHARTE.FOND
	style.border_color = CHARTE.BORD
	style.set_border_width_all(1)
	style.set_content_margin_all(22.0)
	cadre.add_theme_stylebox_override("panel", style)
	cadre.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	cadre.grow_horizontal = Control.GROW_DIRECTION_BOTH
	cadre.grow_vertical = Control.GROW_DIRECTION_BOTH
	add_child(cadre)
	var ligne := HBoxContainer.new()
	ligne.add_theme_constant_override("separation", 22)
	cadre.add_child(ligne)
	_apercu = APERCU.new()                                # à gauche : le visage
	_apercu.custom_minimum_size = Vector2(360.0, 470.0)
	ligne.add_child(_apercu)
	var colonne := VBoxContainer.new()                    # à droite : les choix
	colonne.add_theme_constant_override("separation", 10)
	colonne.custom_minimum_size = Vector2(400.0, 0.0)
	ligne.add_child(colonne)
	var titre := _texte("MIROIR", 26, CHARTE.REPERE)
	titre.add_theme_font_override("font", CHARTE.titre())
	titre.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	colonne.add_child(titre)
	_origine = _texte("", 14, CHARTE.DOUX)
	_origine.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_origine.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	colonne.add_child(_origine)
	for c: Array in VISAGE.CHAMPS:                        # une ligne par réglage : nom, ‹, choix, ›
		var cle: String = c[0]
		var rang := HBoxContainer.new()
		rang.add_theme_constant_override("separation", 6)
		var nom := _texte(str(c[1]), 16, CHARTE.TEXTE)
		nom.custom_minimum_size = Vector2(170.0, 0.0)
		rang.add_child(nom)
		rang.add_child(_fleche("‹", cle, -1))
		var valeur := _texte("", 16, CHARTE.TEXTE)
		valeur.custom_minimum_size = Vector2(110.0, 0.0)
		valeur.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		rang.add_child(valeur)
		rang.add_child(_fleche("›", cle, 1))
		_valeurs[cle] = valeur
		colonne.add_child(rang)
	var hasard := Button.new()
	hasard.text = "Au hasard"
	hasard.add_theme_font_override("font", CHARTE.texte())
	hasard.pressed.connect(_au_hasard)
	colonne.add_child(hasard)
	var boutons := HBoxContainer.new()
	boutons.add_theme_constant_override("separation", 10)
	boutons.add_child(_bouton("Valider", valider))
	boutons.add_child(_bouton("Annuler", fermer))
	colonne.add_child(boutons)
	var aide := _texte("Entrée : valider · Échap : annuler · glisser sur le visage : le tourner", 13, CHARTE.DOUX)
	aide.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	aide.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	colonne.add_child(aide)


# Texte à la police de la charte.
func _texte(t: String, taille: int, couleur: Color) -> Label:
	var l := Label.new()
	l.text = t
	l.add_theme_font_override("font", CHARTE.texte())
	l.add_theme_font_size_override("font_size", taille)
	l.add_theme_color_override("font_color", couleur)
	return l


# Petit bouton ‹ ou › d'un réglage.
func _fleche(signe: String, cle: String, sens: int) -> Button:
	var b := Button.new()
	b.text = signe
	b.custom_minimum_size = Vector2(40.0, 36.0)
	b.add_theme_font_size_override("font_size", 20)
	b.pressed.connect(_tourner.bind(cle, sens))
	return b


# Grand bouton du bas.
func _bouton(t: String, quoi: Callable) -> Button:
	var b := Button.new()
	b.text = t
	b.custom_minimum_size = Vector2(120.0, 40.0)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.add_theme_font_override("font", CHARTE.texte_moyen())
	b.add_theme_font_size_override("font_size", 16)
	b.pressed.connect(quoi)
	return b


## Ouvre l'écran avec le visage actuel du personnage (« origine » : phrase montrée en haut).
func ouvrir(origine: String) -> void:
	_corps = _monde.get_node("Joueur/Personnage")
	_brouillon = VISAGE.nettoyer(_corps.get("visage"))
	_origine.text = origine
	_apercu.call("gros_plan", true)
	_rafraichir()
	visible = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	ouvert_change.emit(true)


## Ferme sans rien garder.
func fermer() -> void:
	if not visible:
		return
	visible = false
	_apercu.call("arreter")
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	ouvert_change.emit(false)


## Garde le visage choisi : le personnage du monde le prend, la sauvegarde le retient.
func valider() -> void:
	var change := not VISAGE.identiques(_brouillon, _corps.get("visage"))
	_corps.call("regler_visage", _brouillon)
	if change:
		_monde.avertir("Tu as changé de visage : " + VISAGE.texte(_brouillon).split(", ")[0].to_lower() + "…", 3.0)
		var sauvegarde := _monde.get_node_or_null("Sauvegarde")
		if sauvegarde != null:
			sauvegarde.call("enregistrer")                # (le visage est retenu tout de suite)
	fermer()


# Choix suivant ou précédent d'un réglage.
func _tourner(cle: String, sens: int) -> void:
	_brouillon = VISAGE.tourner(_brouillon, cle, sens)
	_rafraichir()


# Visage tiré au sort.
func _au_hasard() -> void:
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	_brouillon = VISAGE.hasard(rng)
	_rafraichir()


# Remet les étiquettes et l'aperçu à jour.
func _rafraichir() -> void:
	for c: Array in VISAGE.CHAMPS:
		var cle: String = c[0]
		(_valeurs[cle] as Label).text = VISAGE.nom(cle, int(_brouillon[cle]))
	_apercu.call("afficher", _corps.get("habits"), {}, _brouillon)   # sans bonnet ni gants : on voit ses cheveux


# Entrée valide, Échap annule (avant le menu du jeu).
func _input(event: InputEvent) -> void:
	if not visible or not (event is InputEventKey and event.pressed and not event.echo):
		return
	var touche := event as InputEventKey
	if touche.physical_keycode == KEY_ESCAPE:
		fermer()
		get_viewport().set_input_as_handled()
	elif touche.physical_keycode == KEY_ENTER or touche.physical_keycode == KEY_KP_ENTER:
		valider()
		get_viewport().set_input_as_handled()
