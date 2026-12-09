# Objectifs du jalon « survivre une nuit » (1.47.0) : une courte liste de ce qu'il faut savoir faire,
# cochée au fil du jeu par les systèmes eux-mêmes (sac, boire, cueillette, feux, sommeil appellent marquer).
# Affichée en haut à gauche (interface/objectifs.gd), J la montre ou la cache. Gardée dans la sauvegarde
# ([jeu] objectifs). Quand tout est coché : un message, puis la liste se replie.
extends Node

## Les objectifs, dans l'ordre : [identifiant, texte affiché].
const LISTE := [
	["manger", "Manger quelque chose (fruits mûrs : E, puis I)"],
	["boire", "Boire à un lac ou une rivière, ou à la gourde"],
	["bois", "Ramasser du bois mort (au pied d'un arbre mort)"],
	["feu", "Allumer un feu (sac : 3 branches)"],
	["cuire", "Cuire quelque chose au feu"],
	["dormir", "Dormir à l'abri (E sous un toit)"],
]
## Titre de la liste.
const TITRE := "Survivre une nuit"

## Objectifs atteints : identifiant → vrai.
var faits := {}
## Vrai : la liste est affichée (J la bascule).
var visible := true

var _monde: Node                                          # le nœud Monde


func _ready() -> void:
	_monde = get_parent()
	_monde.get_node("Interface/Console").ajouter("objectifs",
		"objectifs : où tu en es ; objectifs zero : tout recommencer ; objectifs tout : tout cocher (essai)", _cmd_objectifs)


## Logique pure : nombre d'objectifs atteints.
static func nombre_faits(f: Dictionary) -> int:
	var n := 0
	for o: Array in LISTE:
		if bool(f.get(str(o[0]), false)):
			n += 1
	return n


## Coche un objectif (appelé par les systèmes du jeu) ; un message quand tout est fait.
func marquer(id: String) -> void:
	if bool(faits.get(id, false)):
		return                                            # déjà coché
	faits[id] = true
	if nombre_faits(faits) == LISTE.size():
		_monde.avertir("Tu sais survivre une nuit. (J : revoir la liste)", 6.0)
		visible = false                                   # liste repliée : tout est fait


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("journal") and not event.is_echo() and bool(_monde.get_node("Joueur").commandes_actives):
		visible = not visible
		get_viewport().set_input_as_handled()


## État à sauvegarder : la liste des identifiants atteints.
func pour_sauvegarde() -> Array:
	var a: Array = []
	for id: String in faits:
		a.append(id)
	return a


## État relu à la sauvegarde.
func reprendre(a: Array, montrer: bool) -> void:
	faits = {}
	for id: Variant in a:
		faits[str(id)] = true
	visible = montrer


# Commande « objectifs ».
func _cmd_objectifs(m: PackedStringArray) -> String:
	if m.size() == 1 and m[0] == "zero":
		faits = {}
		visible = true
	elif m.size() == 1 and m[0] == "tout":
		for o: Array in LISTE:
			marquer(str(o[0]))
	var lignes: Array[String] = []
	for o: Array in LISTE:
		lignes.append(("✓ " if bool(faits.get(str(o[0]), false)) else "○ ") + str(o[1]))
	return "%s (%d / %d) : %s" % [TITRE, nombre_faits(faits), LISTE.size(), " ; ".join(lignes)]
