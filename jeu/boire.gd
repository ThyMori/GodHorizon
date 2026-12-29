# Boire (1.42.0, jalon « survivre une nuit ») : au bord d'un lac ou d'une rivière (eau douce), ou dedans,
# l'écran propose « E : boire » ; chaque appui calme la soif et remplit la gourde du sac (jeu/sac.gd).
# L'eau de mer ne se boit pas : l'écran le dit. La gourde se boit ensuite depuis la fenêtre du sac (I).
# Les fruits passent avant : si un fruit mûr est à portée, E cueille (jeu/cueillette.gd) ; puis le feu (jeu/feux.gd).
extends Node

## Distances (m) autour du joueur où l'on cherche de l'eau (au bord, on se penche).
const RAYONS: Array[float] = [0.0, 0.8, 1.6, 2.4]
## Écart de hauteur (m) maximal entre les pieds et la surface de l'eau (berge haute : trop loin).
const HAUTEUR_MAX := 1.5
## Soif calmée par un appui sur E à la source (plusieurs gorgées).
const SOIF_PAR_APPUI := 0.25

## Texte de l'indice à l'écran (vide : pas d'eau ici).
var indice := ""
## Ce qu'il y a à portée : "douce", "mer" ou "" (rien).
var eau := ""

var _monde: Node                                          # le nœud Monde
var _joueur: CharacterBody3D                              # le personnage
var _cueillette: Node                                     # cueillette (prioritaire sur E)
var _recherche := 0.0                                     # secondes avant la prochaine recherche


func _ready() -> void:
	_monde = get_parent()
	_joueur = _monde.get_node("Joueur")
	_cueillette = _monde.get_node("Cueillette")


## Logique pure : sorte d'eau en un point d'après les niveaux lus (NAN : pas de lac / de rivière ;
## -INF : pas de mer), la hauteur du sol et celle des pieds. "douce", "mer" ou "".
static func sorte(lac: float, riviere: float, mer: float, sol: float, pieds: float) -> String:
	for n: float in [lac, riviere]:
		if not is_nan(n) and n > sol and absf(n - pieds) <= HAUTEUR_MAX:
			return "douce"                                # lac ou rivière à portée de main
	if mer > sol and absf(mer - pieds) <= HAUTEUR_MAX:
		return "mer"
	return ""


func _process(delta: float) -> void:
	_recherche -= delta
	if _recherche > 0.0:
		return
	_recherche = 0.25                                     # quatre fois par seconde suffit
	eau = ""
	indice = ""
	if _joueur.gele or _joueur.vol or not _joueur.commandes_actives:
		return                                            # pas pendant le chargement, en vol, fenêtre ouverte
	var voilier: Node = _monde.get_node_or_null("Voilier")
	if voilier != null and voilier.a_bord:
		return                                            # (1.99.1) à bord : le pont est à hauteur de l'eau (cabine sous la flottaison), pas d'indice
	eau = chercher(_joueur.global_position)
	if eau == "douce":
		var sac := _monde.get_node("Sac")
		indice = "E : boire" + (" et remplir la gourde" if int(sac.gourde) < sac.GOURDE_MAX else "")
	elif eau == "mer":
		indice = "Eau de mer : elle ne se boit pas"


## Eau la plus utile autour d'un point : "douce" si un lac ou une rivière est à portée, sinon "mer", sinon "".
func chercher(p: Vector3) -> String:
	var lacs := _monde.get_node("Lacs")
	var rivieres := _monde.get_node("Rivieres")
	var mer := _monde.get_node("Mer")
	var altitude = _monde.get_node("Sol").altitude
	if mer.dans_coque(p.x, p.z):
		return ""                                         # (1.99.1) à bord, dans la coque : la mer est de l'autre côté de la paroi
	var trouve := ""
	for r: float in RAYONS:
		var pas := 1 if r == 0.0 else 8                   # au centre un point, autour huit directions
		for k: int in pas:
			var a := TAU * k / pas
			var x := p.x + r * cos(a)
			var z := p.z + r * sin(a)
			var s := sorte(float(lacs.niveau_en(x, z)), float(rivieres.niveau_en(x, z)), float(mer.surface(x, z)), float(altitude.hauteur(x, z)), p.y)
			if s == "douce":
				return s                                  # l'eau douce l'emporte
			if s == "mer":
				trouve = s
	return trouve


func _unhandled_input(event: InputEvent) -> void:
	if not event.is_action_pressed("activer") or event.is_echo() or not _joueur.commandes_actives:
		return
	if str(_cueillette.get("indice")) != "":
		return                                            # un fruit à portée : E cueille
	if str(_monde.get_node("Feux").get("indice")).begins_with("E :"):
		return                                            # (1.43.0) près d'un feu : E l'entretient
	if eau == "douce":
		boire_ici()
		get_viewport().set_input_as_handled()
	elif eau == "mer":
		_monde.avertir("L'eau de mer ne se boit pas : cherche un lac ou une rivière.", 3.0)
		get_viewport().set_input_as_handled()


## Boit à la source et remplit la gourde.
func boire_ici() -> void:
	var survie := _monde.get_node("Survie")
	var sac := _monde.get_node("Sac")
	var avait_soif: bool = float(survie.valeurs["soif"]) > 0.02
	var sons := _monde.get_node_or_null("Sons")             # (1.75.0) bruit : on boit à la source
	if sons != null:
		sons.call("jouer", "boire")
	survie.soulager("soif", SOIF_PAR_APPUI)
	var soins := _monde.get_node_or_null("Soins")            # (1.88.0) eau non traitée : risque de mal de ventre
	if soins != null:
		soins.call("eau_suspecte")
	var remplie: bool = int(sac.gourde) < int(sac.GOURDE_MAX)
	if remplie:
		sac.gourde_propre = false                         # (1.88.0) de l'eau fraîche se mêle à celle de la gourde
	sac.gourde = sac.GOURDE_MAX                           # la gourde est pleine
	_monde.get_node("Objectifs").marquer("boire")                      # (1.47.0) objectif atteint
	if avait_soif:
		_monde.avertir("Tu bois." + (" Gourde remplie." if remplie else ""), 2.5)
	elif remplie:
		_monde.avertir("Tu remplis ta gourde.", 2.5)
	else:
		_monde.avertir("Tu n'as plus soif et ta gourde est pleine.", 2.5)
