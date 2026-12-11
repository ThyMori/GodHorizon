# Pierres (1.89.0) : debout sur un sol de nature (roche, prairie, forêt, rive…), l'écran propose « E : ramasser une pierre
# (n ici) » quand la tuile de 8 m en porte au moins une (noyau/pierres.gd : de 0 à 8 selon l'habitat, toujours le même
# nombre pour la même tuile). Chaque pierre ramassée est prise sur la tuile ; elles reviennent 10 jours réels plus tard.
# Pas en ville, dans l'eau, en vol, couché, sous un toit. Priorité de E : tout le reste d'abord, avant la fouille des
# herbes (jeu/herboristerie.gd). Sauvegarde : [monde] pierres. Commande `pierres`.
extends Node

const PIERRES := preload("res://noyau/pierres.gd")        # nombre par tuile (logique pure)
const HERBES := preload("res://noyau/herbes_medicinales.gd")   # habitat d'après le sol réel
const GEO := preload("res://noyau/geo.gd")                # mètres ↔ latitude / longitude

## Vitesse (m/s) en dessous de laquelle on est « immobile ».
const VITESSE_MAX := 1.5
## Les autres systèmes dont l'indice « E : … » passe avant les pierres.
const PRIORITAIRES: Array[String] = ["SacsPerdus", "Miroirs", "Fouilles", "Cueillette", "Feux", "Boire", "Barricades", "Camps", "Sommeil", "Poses"]
## Tuiles où l'on a ramassé : « i:j » → [pierres prises, instant du premier ramassage (s, temps du jeu)].
var prises := {}
## Texte de l'indice à l'écran (vide : rien à ramasser ici).
var indice := ""

var _monde: Node                                          # le nœud Monde
var _joueur: CharacterBody3D                              # le personnage
var _recherche := 0.0                                     # secondes avant la prochaine recherche
var _ici := 0                                             # pierres encore là sur la tuile d'ici


func _ready() -> void:
	_monde = get_parent()
	_joueur = _monde.get_node("Joueur")
	_monde.get_node("Interface/Console").ajouter("pierres",
		"pierres : combien il y en a sur la tuile d'ici ; pierres oublier : toutes reviennent", _cmd)


func _process(delta: float) -> void:
	_recherche -= delta
	if _recherche > 0.0:
		return
	_recherche = 0.3
	indice = ""
	_ici = 0
	if _joueur.gele or _joueur.vol or _joueur.nage or not _joueur.commandes_actives or _joueur.endormi or _joueur.occupe:
		return
	if not _joueur.is_on_floor() or Vector2(_joueur.velocity.x, _joueur.velocity.z).length() > VITESSE_MAX:
		return
	for nom: String in PRIORITAIRES:
		var n := _monde.get_node_or_null(nom)
		if n != null and str(n.get("indice")) != "":
			return
	if bool(_monde.get_node("Precipitations").get("abrite")):
		return                                            # sous un toit : pas de pierres dans la nature
	_ici = restantes_ici()
	if _ici > 0:
		indice = "E : ramasser une pierre (%d ici)" % _ici


## Pierres encore là sur la tuile du personnage (0 : aucune, ou pas un sol de nature).
func restantes_ici() -> int:
	var p := _joueur.global_position
	var ll := GEO.lat_lon(p.x, p.z)
	var classe := int(_monde.get_node("SolReel").classe(ll.x, ll.y))
	var eau := str(_monde.get_node("Boire").chercher(p)) == "douce"
	var habitat := HERBES.habitat(classe, eau)
	var t := PIERRES.tuile(ll.x, ll.y)
	var posees := PIERRES.nombre(habitat, t.x, t.y)
	if posees <= 0:
		return 0
	var d: Array = prises.get(_cle(t), [0, 0.0])
	return PIERRES.restantes(posees, int(d[0]), (_maintenant() - float(d[1])) / 86400.0)


func _unhandled_input(event: InputEvent) -> void:
	if not event.is_action_pressed("activer") or event.is_echo() or _ici <= 0 or indice == "" or not _joueur.commandes_actives:
		return
	get_viewport().set_input_as_handled()
	_monde.avertir(ramasser(), 2.0)


## Ramasse une pierre de la tuile d'ici ; rend le message.
func ramasser() -> String:
	if restantes_ici() <= 0:
		return "Il n'y a pas de pierre ici."
	var sac := _monde.get_node("Sac")
	if int(sac.ajouter("pierre", 1)) < 1:
		return "Ton sac est plein."
	var p := _joueur.global_position
	var ll := GEO.lat_lon(p.x, p.z)
	var t := PIERRES.tuile(ll.x, ll.y)
	var cle := _cle(t)
	var d: Array = prises.get(cle, [0, 0.0])
	var instant := _maintenant()
	if int(d[0]) == 0 or (instant - float(d[1])) / 86400.0 >= PIERRES.RETOUR_JOURS:
		d = [0, instant]                                  # premier ramassage, ou les pierres étaient revenues
	d[0] = int(d[0]) + 1
	prises[cle] = d
	_oublier_vieilles(instant)
	var sons := _monde.get_node_or_null("Sons")
	if sons != null:
		sons.call("jouer", "fouille")
	var reste := restantes_ici()
	return "Tu ramasses une pierre." + (" Il y en a encore %d ici." % reste if reste > 0 else " Il n'y en a plus ici.")


# Oublie les tuiles dont les pierres sont revenues.
func _oublier_vieilles(instant: float) -> void:
	for c: String in prises.keys():
		if (instant - float((prises[c] as Array)[1])) / 86400.0 >= PIERRES.RETOUR_JOURS:
			prises.erase(c)


func _cle(t: Vector2i) -> String:
	return "%d:%d" % [t.x, t.y]


func _maintenant() -> float:
	return float(_monde.get_node("Temps").maintenant())


## À sauvegarder.
func pour_sauvegarde() -> Dictionary:
	return prises.duplicate(true)


## Relu à la sauvegarde.
func reprendre(d: Dictionary) -> void:
	prises = {}
	for c: String in d:
		if d[c] is Array and (d[c] as Array).size() == 2:
			prises[c] = [int((d[c] as Array)[0]), float((d[c] as Array)[1])]


# Commande « pierres ».
func _cmd(m: PackedStringArray) -> String:
	if m.size() == 1 and m[0] == "oublier":
		prises = {}
		return "Toutes les pierres sont revenues."
	return "Pierres ici : %d (tuiles de %d m). %d tuile(s) déjà ramassée(s)." % [restantes_ici(), int(PIERRES.TUILE), prises.size()]
