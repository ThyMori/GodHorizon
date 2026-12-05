# Voyant de connexion, en bas à gauche : un rond de couleur (choix de Thierry, 1.7.0).
# Vert = en ligne, tout est chargé (relief, trait de côte, météo, mer) ; orange = en ligne, quelque chose
# charge encore ou va être redemandé ; rouge = hors ligne (pas de réseau, ou commande « hors_ligne »).
# Le détail de chaque source est donné par la commande « reseau ».
extends Control

const CHARTE := preload("res://interface/charte.gd")   # couleurs d'état

enum { EN_LIGNE, CHARGEMENT, HORS_LIGNE }

var monde: Node                                        # le nœud Monde (lit tuiles, côtes, météo, mer)
var etat := CHARGEMENT                                 # état affiché
var _attente := 0.0                                    # minuterie : on regarde deux fois par seconde


func _ready() -> void:
	custom_minimum_size = Vector2(12, 12)
	size = custom_minimum_size
	mouse_filter = Control.MOUSE_FILTER_IGNORE


## État d'après les sources (logique pure) : hors ligne, chargement en cours, ou tout est là.
static func evaluer(hors_ligne: bool, tuiles_attendues: int, cotes_a_charger: int, meteo_source: String, meteo_erreur: String, mer_source: String) -> int:
	if hors_ligne:
		return HORS_LIGNE                              # coupé exprès (commande hors_ligne)
	if meteo_erreur.begins_with("pas de réseau") and meteo_source != "réelle":
		return HORS_LIGNE                              # la météo n'arrive pas à joindre Internet
	if tuiles_attendues > 0 or cotes_a_charger > 0:
		return CHARGEMENT                              # relief ou trait de côte en route
	if not (meteo_source in ["réelle", "test"]) or not (mer_source in ["réelle", "test"]):
		return CHARGEMENT                              # météo ou mer pas encore reçues (ou redemandées)
	return EN_LIGNE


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
	lignes.append("Mer : %s%s" % [mer.source, "" if str(mer.erreur) == "" else " ; dernier échec : " + str(mer.erreur)])
	lignes.append("Voyant : vert = tout est chargé, orange = chargement en cours, rouge = hors ligne.")
	return "\n".join(lignes)


func _process(delta: float) -> void:
	_attente -= delta
	if monde == null or _attente > 0.0:
		return
	_attente = 0.5
	var tuiles: Node = monde.get_node("Tuiles")
	var meteo: Node = monde.get_node("Meteo")
	var nouveau := evaluer(bool(tuiles.hors_ligne), int(tuiles.en_attente()), int(monde.get_node("Cotes").en_chargement()),
		str(meteo.source), str(meteo.erreur), str(monde.get_node("EtatMer").source))
	if nouveau != etat:
		etat = nouveau
		queue_redraw()


func _draw() -> void:
	var couleurs: Array[Color] = [CHARTE.ETAT_EN_LIGNE, CHARTE.ETAT_CHARGEMENT, CHARTE.ETAT_HORS_LIGNE]
	draw_circle(size / 2.0, 6.0, Color(0, 0, 0, 0.6))  # liseré sombre : lisible sur un ciel clair
	draw_circle(size / 2.0, 4.5, couleurs[etat])
