# Sommeil (1.45.0, jalon « survivre une nuit », choix de Thierry : « dormir en quittant le jeu »).
# (1.66.0) On ne dort que sur un couchage (jeu/couchages.gd : paillasse, sac de couchage posé) : E dessus
# couche le personnage ; la nuit compte pour le camp d'ici (jeu/camps.gd). Plus besoin d'un toit.
# Avant 1.66.0 : sous un toit (bâtiment : monde/precipitations.gd voit un toit au-dessus), E couche le personnage :
# il dort, la fatigue s'en va en temps réel (8 h pour une nuit complète), la faim et la soif montent
# doucement. On peut alors quitter le jeu : le sommeil continue pendant l'absence, et au retour le jeu dit
# combien de temps on a dormi. L'heure du jeu reste l'heure réelle (pas de saut jusqu'au matin).
# Bouger (déplacement, saut, E) réveille. Endormi ailleurs qu'à l'abri : impossible.
extends Node

const SURVIE := preload("res://jeu/survie.gd")            # rythmes (logique pure)

## Vrai pendant le sommeil.
var couche := false
## Texte de l'indice à l'écran (vide : rien à proposer).
var indice := ""

var _monde: Node                                          # le nœud Monde
var _joueur: CharacterBody3D                              # le personnage
var _couche_depuis := 0.0                                 # instant du jeu (s) où il s'est couché
## (1.47.0) Sommeil minimal (s de jeu) pour cocher l'objectif « dormir » sans quitter le jeu.
const SOMMEIL_OBJECTIF := 3600.0


func _ready() -> void:
	_monde = get_parent()
	_joueur = _monde.get_node("Joueur")
	_monde.get_node("Interface/Console").ajouter("dormir",
		"dormir : te coucher où que tu sois (essai) ; dormir absence <heures> : simule une absence endormi", _cmd_dormir)


func _process(_delta: float) -> void:
	indice = ""
	if couche:
		indice = "Tu dors. Quitte le jeu pour dormir vraiment, ou bouge pour te lever."
		return
	if _joueur.gele or _joueur.vol or _joueur.nage or not _joueur.commandes_actives:
		return
	var couchages := _monde.get_node_or_null("Couchages")
	if couchages == null or not _joueur.is_on_floor():
		return
	var c: Dictionary = couchages.call("proche", _joueur.global_position)
	if c.is_empty():
		return
	indice = "E : dormir sur la paillasse" if str(c["type"]) == "paillasse" else "E : dormir dans ton sac de couchage   (Maj + E : le replier)"


func _unhandled_input(event: InputEvent) -> void:
	if couche:
		for action: String in ["avancer", "reculer", "gauche", "droite", "sauter", "activer"]:
			if event.is_action_pressed(action) and not event.is_echo():
				lever()
				get_viewport().set_input_as_handled()
				return
		return
	if not event.is_action_pressed("activer") or event.is_echo() or not _joueur.commandes_actives:
		return
	if (event as InputEventKey).shift_pressed:
		return                                            # Maj + E : replier le sac de couchage (jeu/couchages.gd)
	if not indice.begins_with("E :"):
		return
	for nom: String in ["Cueillette", "Feux", "Boire", "Camps", "Barricades", "Miroirs", "Refuges"]:   # ordre de E : ce qui est plus près de la main d'abord
		if str(_monde.get_node(nom).get("indice")).begins_with("E :"):
			return
	coucher()
	get_viewport().set_input_as_handled()


## Couche le personnage.
func coucher() -> void:
	couche = true
	_joueur.endormi = true
	_couche_depuis = float(_monde.get_node("Temps").maintenant())
	var camps := _monde.get_node_or_null("Camps")         # (1.64.0) la nuit compte pour le camp d'ici (ou en fonde un)
	if camps != null:
		camps.call("nuit", _joueur.global_position)
	_monde.avertir("Tu te couches. Bonne nuit.", 3.0)


## Réveille le personnage.
func lever() -> void:
	couche = false
	_joueur.endormi = false
	if float(_monde.get_node("Temps").maintenant()) - _couche_depuis >= SOMMEIL_OBJECTIF:
		_monde.get_node("Objectifs").marquer("dormir")                 # (1.47.0) au moins une heure de sommeil
	var survie := _monde.get_node("Survie")
	_monde.avertir("Tu te lèves (fatigue %d %%)." % roundi(float(survie.valeurs["fatigue"]) * 100.0), 3.0)


## Logique pure : texte d'une durée de sommeil (« 7 h 20 », « 25 min »).
static func duree_texte(heures: float) -> String:
	var m := roundi(heures * 60.0)
	return "%d h %02d" % [m / 60, m % 60] if m >= 60 else "%d min" % m


## Au lancement (persistance/sauvegarde.gd) : s'il dormait en quittant, le sommeil a duré toute
## l'absence (temps réel entre la dernière sauvegarde et maintenant) ; le personnage se réveille.
func reprendre_absence(dormait: bool, secondes: float) -> void:
	if not dormait or secondes <= 0.0:
		return
	var heures := secondes / 3600.0
	_monde.get_node("Objectifs").marquer("dormir")                     # (1.47.0) objectif atteint
	var survie := _monde.get_node("Survie")
	survie.reprendre(SURVIE.monter(survie.valeurs, heures, "sommeil"))   # fatigue partie, faim et soif un peu montées
	_monde.avertir("Tu as dormi %s. Fatigue %d %%, faim %d %%, soif %d %%." % [duree_texte(heures),
		roundi(float(survie.valeurs["fatigue"]) * 100.0), roundi(float(survie.valeurs["faim"]) * 100.0),
		roundi(float(survie.valeurs["soif"]) * 100.0)], 8.0)


# Commande « dormir ».
func _cmd_dormir(m: PackedStringArray) -> String:
	if m.size() == 2 and m[0] == "absence":
		reprendre_absence(true, m[1].replace(",", ".").to_float() * 3600.0)
		return str(_monde.get("avertissement"))
	if couche:
		lever()
		return "Réveillé."
	coucher()
	return "Endormi (bouge pour te lever)."
