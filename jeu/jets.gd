# Jets de dés invisibles (1.88.0) : le jeu lance un d100 sous le niveau d'une compétence (noyau/jets.gd, BRP simplifié).
# Les dés sont cachés par défaut : seule l'issue se lit dans le message. Option « Montrer les jets » (fenêtre K ou commande
# `jets`) : le dé, la chance et l'issue s'affichent aussi. Garde le nombre de jets et de réussites par compétence
# (feuille de personnage, interface/fenetre_personnage.gd). Sauvegarde : [reglages] jets_visibles, [metiers] jets.
extends Node

const JETS := preload("res://noyau/jets.gd")              # règles pures

## Montrer le dé, la chance et l'issue dans les messages.
var montrer := false
## Compétence → [jets lancés, réussites].
var stats := {}
## Derniers jets (les 8 plus récents, texte complet), pour la feuille de personnage.
var derniers: Array[String] = []

var _monde: Node                                          # le nœud Monde
var _hasard := RandomNumberGenerator.new()                # le dé


func _ready() -> void:
	_monde = get_parent()
	_hasard.randomize()
	_monde.get_node("Interface/Console").ajouter("jets",
		"jets : montrer ou cacher les jets de dés ; jets oui|non", _cmd_jets)


## Lance un d100 pour une action de compétence « comp » (identifiant), chance de base « base » % au niveau 0, malus en
## points. `libelle` : nom affiché. La compétence progresse (réussite ou échec : on apprend en essayant, un peu moins
## en cas d'échec). Rend {de, chance, issue, texte, reussi}.
func tirer(comp: String, libelle: String, base: float, malus: float = 0.0, difficulte: float = 20.0) -> Dictionary:
	var competences := _monde.get_node_or_null("Competences")
	var niveau := float(competences.call("niveau", comp)) if competences != null else 0.0
	var c := JETS.chance(niveau, base, malus)
	var de := _hasard.randi_range(1, 100)
	var i := JETS.issue(de, c)
	var ok := JETS.reussi(i)
	var s: Array = stats.get(comp, [0, 0])
	stats[comp] = [int(s[0]) + 1, int(s[1]) + (1 if ok else 0)]
	var phrase := JETS.texte(libelle, de, c, i)
	derniers.push_front(phrase)
	if derniers.size() > 8:
		derniers.resize(8)
	if competences != null:                               # on apprend : plein gain si réussi, moitié sinon
		var m := str(competences.call("exercer", comp, difficulte if ok else difficulte * 0.5))
		if m != "":
			_monde.avertir(m, 3.0)
	return {"de": de, "chance": c, "issue": i, "texte": phrase, "reussi": ok}


## Ajoute les dés au message si l'option « Montrer les jets » est active.
func avec_des(message: String, jet: Dictionary) -> String:
	return message + ("\n" + str(jet["texte"]) if montrer else "")


## Bascule l'option (utilisée par la feuille de personnage).
func regler_montrer(v: bool) -> void:
	montrer = v


## Jets à sauvegarder.
func pour_sauvegarde() -> Dictionary:
	return stats.duplicate(true)


## Jets relus de la sauvegarde.
func reprendre(d: Dictionary) -> void:
	stats = {}
	for k: String in d:
		var a: Variant = d[k]
		if a is Array and (a as Array).size() == 2:
			stats[k] = [int((a as Array)[0]), int((a as Array)[1])]


# Commande « jets ».
func _cmd_jets(m: PackedStringArray) -> String:
	if m.size() == 1:
		montrer = m[0] == "oui"
	return "Jets de dés visibles : " + ("oui" if montrer else "non") + "\n" + "\n".join(derniers)
