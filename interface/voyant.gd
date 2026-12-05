# Voyant de connexion, en bas à gauche : un rond de couleur (choix de Thierry, 1.7.0), coupé en deux
# en diagonale (1.7.2). Moitié haut-gauche = réseau : vert = en ligne, tout est chargé (relief, trait
# de côte, météo, mer) ; orange = en ligne, quelque chose charge encore ou va être redemandé ;
# rouge = hors ligne (pas de réseau, ou commande « hors_ligne »). Moitié bas-droite = origine des
# données : même couleur que l'autre moitié si tout est réel, bleu si la météo et/ou la mer sont simulées.
# Le détail de chaque source est donné par la commande « reseau ».
extends Control

const CHARTE := preload("res://interface/charte.gd")   # couleurs d'état

enum { EN_LIGNE, CHARGEMENT, HORS_LIGNE }

var monde: Node                                        # le nœud Monde (lit tuiles, côtes, météo, mer)
var etat := CHARGEMENT                                 # état du réseau affiché
var simule := false                                    # vrai : météo et/ou mer simulées (moitié bleue)
var _attente := 0.0                                    # minuterie : on regarde deux fois par seconde


func _ready() -> void:
	custom_minimum_size = Vector2(16, 16)
	size = custom_minimum_size
	mouse_filter = Control.MOUSE_FILTER_IGNORE


## État d'après les sources (logique pure) : hors ligne, chargement en cours, ou tout est là.
static func evaluer(hors_ligne: bool, tuiles_attendues: int, cotes_a_charger: int, meteo_source: String, meteo_erreur: String, mer_source: String, mer_sans_donnees: bool = false) -> int:
	if hors_ligne:
		return HORS_LIGNE                              # coupé exprès (commande hors_ligne)
	if meteo_erreur.begins_with("pas de réseau") and meteo_source != "réelle":
		return HORS_LIGNE                              # la météo n'arrive pas à joindre Internet
	if tuiles_attendues > 0 or cotes_a_charger > 0:
		return CHARGEMENT                              # relief ou trait de côte en route
	if not (meteo_source in ["réelle", "test"]):
		return CHARGEMENT                              # météo pas encore reçue (ou redemandée)
	if not (mer_source in ["réelle", "test"]) and not mer_sans_donnees:
		return CHARGEMENT                              # mer pas encore reçue (pas d'attente si Open-Meteo n'a pas de mer ici)
	return EN_LIGNE


## Vrai si la météo ou la mer affichées sont simulées (logique pure).
static func est_simule(meteo_source: String, mer_source: String) -> bool:
	return meteo_source == "simulée" or mer_source == "simulée"


## Texte de la commande « reseau » : l'état de chaque source.
static func detail(m: Node) -> String:
	var tuiles: Node = m.get_node("Tuiles")
	var cotes: Node = m.get_node("Cotes")
	var meteo: Node = m.get_node("Meteo")
	var mer: Node = m.get_node("EtatMer")
	var lignes := PackedStringArray()
	lignes.append("Relief : %s" % ("tout est là" if int(tuiles.en_attente()) == 0 else "%d tuile(s) en chargement" % int(tuiles.en_attente())))
	var c: int = cotes.en_chargement()
	lignes.append("Trait de côte : %s%s" % ["tout est là" if c == 0 else "%d case(s) pas encore chargée(s)" % c, "" if str(cotes.erreur) == "" else " ; dernier échec : " + str(cotes.erreur)])
	lignes.append("Météo : %s%s" % [meteo.source, "" if str(meteo.erreur) == "" else " ; dernier échec : " + str(meteo.erreur)])
	var pas_de_mer: String = " (demande en cours)" if bool(mer.get("_en_cours")) else ""
	pas_de_mer += " (Open-Meteo n'a pas de vagues à cet endroit : normal loin de la mer)" if bool(mer.sans_donnees) else ""
	lignes.append("Mer : %s%s%s" % [mer.source, pas_de_mer, "" if str(mer.erreur) == "" else " ; dernier échec : " + str(mer.erreur)])
	lignes.append("Voyant, moitié haut-gauche : vert = en ligne et tout est chargé, orange = chargement en cours, rouge = hors ligne.")
	lignes.append("Voyant, moitié bas-droite : bleue si la météo et/ou la mer sont simulées, sinon de la même couleur.")
	return "\n".join(lignes)


func _process(delta: float) -> void:
	_attente -= delta
	if monde == null or _attente > 0.0:
		return
	_attente = 0.5
	var tuiles: Node = monde.get_node("Tuiles")
	var meteo: Node = monde.get_node("Meteo")
	var nouveau := evaluer(bool(tuiles.hors_ligne), int(tuiles.en_attente()), int(monde.get_node("Cotes").en_chargement()),
		str(meteo.source), str(meteo.erreur), str(monde.get_node("EtatMer").source), bool(monde.get_node("EtatMer").sans_donnees))
	var sim := est_simule(str(meteo.source), str(monde.get_node("EtatMer").source))
	if nouveau != etat or sim != simule:
		etat = nouveau
		simule = sim
		queue_redraw()


func _draw() -> void:
	var couleurs: Array[Color] = [CHARTE.ETAT_EN_LIGNE, CHARTE.ETAT_CHARGEMENT, CHARTE.ETAT_HORS_LIGNE]
	var c := size / 2.0                                # centre du rond
	draw_circle(c, 7.0, Color(0, 0, 0, 0.6))           # liseré sombre : lisible sur un ciel clair
	draw_circle(c, 5.5, couleurs[etat])                # rond entier : état du réseau
	if simule:                                         # moitié bas-droite en bleu (coupe à 45°)
		var demi := PackedVector2Array()
		for i in 13:                                   # demi-cercle de -45° à 135° (bas-droite à l'écran)
			demi.append(c + Vector2.from_angle(deg_to_rad(-45.0 + 15.0 * i)) * 5.5)
		draw_colored_polygon(demi, CHARTE.ETAT_SIMULE)
