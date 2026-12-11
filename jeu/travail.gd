# Travail chronométré (1.69.0, « à la Wurm ») : une action longue (fabriquer, jeu/fabrication.gd) ne se fait pas
# d'un clic : le personnage s'accroupit et travaille (animation « Fixing_Kneeling », vue de derrière pendant
# l'ouvrage), une barre de progression se remplit en `duree` secondes (temps réel), puis le résultat arrive.
# Un pas, un saut, Ctrl ou Échap interrompt : rien n'est perdu (les matériaux ne sont pris qu'à la fin).
# Nager, voler, dormir ou un écran d'attente interrompent aussi. Une fenêtre ouverte met le travail en pause.
extends Node

const CHARTE := preload("res://interface/charte.gd")      # couleurs de la barre

## Touches qui interrompent le travail (un appui).
const INTERRUPTIONS: Array[String] = ["avancer", "reculer", "gauche", "droite", "sauter", "discretion"]

## Vrai pendant un travail.
var en_cours := false

var _monde: Node                                          # le nœud Monde
var _joueur: CharacterBody3D                              # le personnage
var _titre := ""                                          # ce qu'on fait (« Fabrication : Torche »)
var _duree := 0.0                                         # durée totale (s)
var _ecoule := 0.0                                        # temps travaillé (s)
var _fin: Callable                                        # appelée à la fin : rend le message du résultat
var _etait_troisieme := false                             # la vue était à la 3e personne avant le travail
var _cadre: PanelContainer                                # le cadre de la barre
var _libelle: Label                                       # texte au-dessus de la barre
var _barre: ProgressBar                                   # barre de progression


func _ready() -> void:
	_monde = get_parent()
	_joueur = _monde.get_node("Joueur")
	_cadre = PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = CHARTE.FOND
	style.border_color = CHARTE.BORD
	style.set_border_width_all(1)
	style.set_content_margin_all(10.0)
	_cadre.add_theme_stylebox_override("panel", style)
	_cadre.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_cadre.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_cadre.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_cadre.position.y -= 140.0
	_cadre.custom_minimum_size = Vector2(380.0, 0.0)
	_cadre.visible = false
	_cadre.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var colonne := VBoxContainer.new()
	colonne.add_theme_constant_override("separation", 6)
	_cadre.add_child(colonne)
	_libelle = Label.new()
	_libelle.add_theme_font_override("font", CHARTE.texte())
	_libelle.add_theme_font_size_override("font_size", 16)
	_libelle.add_theme_color_override("font_color", CHARTE.TEXTE)
	_libelle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	colonne.add_child(_libelle)
	_barre = ProgressBar.new()
	_barre.show_percentage = false
	_barre.custom_minimum_size = Vector2(0.0, 12.0)
	var fond := StyleBoxFlat.new()
	fond.bg_color = CHARTE.ICONE_CASE
	var plein := StyleBoxFlat.new()
	plein.bg_color = CHARTE.AMBRE
	_barre.add_theme_stylebox_override("background", fond)
	_barre.add_theme_stylebox_override("fill", plein)
	colonne.add_child(_barre)
	var aide := Label.new()
	aide.text = "bouge ou Échap : interrompre"
	aide.add_theme_font_override("font", CHARTE.texte())
	aide.add_theme_font_size_override("font_size", 12)
	aide.add_theme_color_override("font_color", CHARTE.DOUX)
	aide.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	colonne.add_child(aide)
	_monde.get_node("Interface").add_child.call_deferred(_cadre)
	_monde.get_node("Interface/Console").ajouter("travail",
		"travail : en cours ou non ; travail stop : l'interrompt", _cmd_travail)


## Logique pure : part du travail faite (0 à 1).
static func part(ecoule: float, duree: float) -> float:
	return 1.0 if duree <= 0.0 else clampf(ecoule / duree, 0.0, 1.0)


## Commence un travail de `duree` secondes ; `fin` (Callable sans argument) rend le message du résultat ;
## `geste` : animation du personnage (vide : accroupi ; 1.88.0 « Sword_Attack » pour couper à la hache).
## Rend le message de départ, ou le refus.
func commencer(titre: String, duree: float, fin: Callable, geste := "") -> String:
	if en_cours:
		return "Tu es déjà à l'ouvrage."
	if _joueur.nage or _joueur.vol or _joueur.endormi or _joueur.gele:
		return "Pas ici : il faut être sur la terre ferme, debout et éveillé."
	en_cours = true
	_titre = titre
	_duree = duree
	_ecoule = 0.0
	_fin = fin
	_joueur.occupe = true
	_joueur.geste = geste
	var corps := _monde.get_node_or_null("Joueur/Personnage")
	_etait_troisieme = corps != null and bool(corps.get("troisieme"))
	if corps != null and not _etait_troisieme:
		corps.call("basculer")                            # on se voit travailler (vue de derrière)
	_libelle.text = titre
	_barre.value = 0.0
	_cadre.visible = true
	var sons := _monde.get_node_or_null("Sons")             # (1.75.0) bruit : outils du travail
	if sons != null:
		sons.call("travail_debut", titre)
	return "Tu te mets au travail (%d s)." % roundi(duree)


## Interrompt le travail en cours (sans rien perdre) ; rend le message.
func interrompre() -> String:
	if not en_cours:
		return "Aucun travail en cours."
	_arreter()
	return "Tu t'interromps."


func _process(delta: float) -> void:
	if not en_cours:
		return
	if _joueur.nage or _joueur.vol or _joueur.endormi or _joueur.gele:
		_monde.avertir(interrompre(), 2.5)
		return
	if _joueur.commandes_actives:
		for action: String in INTERRUPTIONS:
			if Input.is_action_just_pressed(action):
				_monde.avertir(interrompre(), 2.5)
				return
		if Input.is_action_just_pressed("ui_cancel"):
			_monde.avertir(interrompre(), 2.5)
			return
		_ecoule += delta                                  # (une fenêtre ouverte met le travail en pause)
	_barre.value = part(_ecoule, _duree) * 100.0
	if _ecoule >= _duree:
		var f := _fin
		_arreter()
		_monde.avertir(str(f.call()), 3.5)


# Remet le personnage debout et cache la barre.
func _arreter() -> void:
	en_cours = false
	_joueur.occupe = false
	_joueur.geste = ""
	_cadre.visible = false
	var sons := _monde.get_node_or_null("Sons")             # (1.75.0) bruit : fin des outils
	if sons != null:
		sons.call("travail_fin")
	var corps := _monde.get_node_or_null("Joueur/Personnage")
	if corps != null and not _etait_troisieme and bool(corps.get("troisieme")):
		corps.call("basculer")                            # retour à la vue d'avant


# Commande « travail ».
func _cmd_travail(m: PackedStringArray) -> String:
	if m.size() == 1 and m[0] == "stop":
		return interrompre()
	if not en_cours:
		return "Aucun travail en cours."
	return "%s : %d %%" % [_titre, roundi(part(_ecoule, _duree) * 100.0)]
