# Console de test, ouverte et fermée par la touche ² (en haut à gauche du clavier, sous Échap).
# On y tape des commandes : « aide » les liste. Chaque partie du jeu ajoute les siennes avec
# ajouter(nom, aide, fonction) ; la fonction reçoit les mots tapés après le nom et renvoie
# le texte de réponse. Flèches haut / bas : commandes précédentes. Le jeu continue derrière.
extends Control

const CHARTE := preload("res://interface/charte.gd")   # couleurs et polices de l'interface

## Envoyé à l'ouverture (vrai) et à la fermeture (faux) : le joueur arrête ou reprend ses commandes.
signal ouverte_change(ouverte: bool)

var _commandes := {}                                     # nom → {aide, fonction}
var _historique: Array[String] = []                      # commandes déjà tapées
var _rang := 0                                           # position dans l'historique (flèches)
var _journal: RichTextLabel                              # réponses affichées
var _saisie: LineEdit                                    # ligne où l'on tape
var _souris_avant := Input.MOUSE_MODE_CAPTURED           # état de la souris avant l'ouverture


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS              # marche aussi jeu en pause
	visible = false
	set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)   # bandeau en haut de l'écran…
	offset_bottom = 340.0                                # …de 340 points de haut
	var fond := Panel.new()                              # fond sombre
	var style := StyleBoxFlat.new()
	style.bg_color = CHARTE.FOND
	style.border_color = CHARTE.BORD
	style.border_width_bottom = 1
	fond.add_theme_stylebox_override("panel", style)
	fond.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(fond)
	_journal = RichTextLabel.new()                       # texte des réponses
	_journal.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_journal.offset_left = 12.0
	_journal.offset_top = 8.0
	_journal.offset_right = -12.0
	_journal.offset_bottom = -44.0
	_journal.scroll_following = true                     # toujours la dernière ligne en vue
	_journal.add_theme_font_override("normal_font", CHARTE.chiffres())
	_journal.add_theme_font_size_override("normal_font_size", 15)
	_journal.add_theme_color_override("default_color", CHARTE.TEXTE)
	add_child(_journal)
	_saisie = LineEdit.new()                             # ligne de saisie, en bas du bandeau
	_saisie.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	_saisie.offset_left = 12.0
	_saisie.offset_right = -12.0
	_saisie.offset_top = -38.0
	_saisie.offset_bottom = -8.0
	_saisie.placeholder_text = "commande (aide = liste)"
	_saisie.add_theme_font_override("font", CHARTE.chiffres())
	_saisie.add_theme_font_size_override("font_size", 16)
	_saisie.text_submitted.connect(_valider)             # Entrée : exécute
	add_child(_saisie)
	ajouter("aide", "liste des commandes", _aide)
	ajouter("effacer", "vide la console", func(_m: PackedStringArray) -> String:
		_journal.clear()
		return "")
	ecrire("GodHorizon : console de test. Tape « aide ».")


## Ajoute une commande : nom (sans accent), aide (une ligne), fonction(mots) -> texte de réponse.
func ajouter(nom: String, aide: String, fonction: Callable) -> void:
	_commandes[nom] = {"aide": aide, "fonction": fonction}


## Ajoute une ligne au journal.
func ecrire(texte: String) -> void:
	if texte != "":
		_journal.add_text(texte + "\n")


## Vrai si la console est ouverte.
func ouverte() -> bool:
	return visible


## Ouvre ou ferme la console.
func basculer() -> void:
	visible = not visible
	if visible:
		_souris_avant = Input.mouse_mode                 # on retiendra l'état de la souris
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		_saisie.grab_focus()                             # on peut taper tout de suite
	else:
		_saisie.release_focus()
		Input.mouse_mode = _souris_avant
	ouverte_change.emit(visible)


func _input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed):
		return
	var touche := event as InputEventKey
	if touche.physical_keycode == KEY_QUOTELEFT and not touche.echo:   # ² sur AZERTY
		basculer()
		get_viewport().set_input_as_handled()            # le ² n'est pas écrit dans la ligne
	elif visible and touche.physical_keycode == KEY_ESCAPE:
		basculer()                                       # Échap ferme d'abord la console
		get_viewport().set_input_as_handled()
	elif visible and touche.physical_keycode == KEY_UP:
		_parcourir(-1)                                   # commande précédente
		get_viewport().set_input_as_handled()
	elif visible and touche.physical_keycode == KEY_DOWN:
		_parcourir(1)                                    # commande suivante
		get_viewport().set_input_as_handled()


# Remonte ou descend dans les commandes déjà tapées.
func _parcourir(sens: int) -> void:
	if _historique.is_empty():
		return
	_rang = clampi(_rang + sens, 0, _historique.size())
	_saisie.text = _historique[_rang] if _rang < _historique.size() else ""
	_saisie.caret_column = _saisie.text.length()         # curseur en fin de ligne


# Entrée : découpe la ligne en mots, cherche la commande, écrit sa réponse.
func _valider(ligne: String) -> void:
	_saisie.clear()
	ligne = ligne.strip_edges()
	if ligne == "":
		return
	_historique.append(ligne)
	_rang = _historique.size()
	ecrire("> " + ligne)
	var mots := ligne.split(" ", false)                  # mots séparés par des espaces
	var nom := mots[0].to_lower()
	if not _commandes.has(nom):
		ecrire("Commande inconnue : « %s ». Tape « aide »." % nom)
		return
	var fonction: Callable = _commandes[nom]["fonction"]
	var reponse: String = fonction.call(mots.slice(1))   # les mots après le nom
	ecrire(reponse)


# Commande « aide » : la liste, par ordre alphabétique.
func _aide(_mots: PackedStringArray) -> String:
	var noms: Array = _commandes.keys()
	noms.sort()
	var lignes := PackedStringArray()
	for nom: String in noms:
		lignes.append("  %-12s %s" % [nom, _commandes[nom]["aide"]])
	return "Commandes :\n" + "\n".join(lignes)
