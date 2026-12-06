# Voyant de connexion, en bas à gauche : un rond de couleur (choix de Thierry, 1.7.0), coupé en deux
# en diagonale (1.7.2). Moitié haut-gauche = réseau : vert = en ligne, tout est chargé (relief, trait
# de côte, météo, mer) ; orange = en ligne, quelque chose charge encore ou va être redemandé ;
# rouge = hors ligne (pas de réseau, ou commande « hors_ligne »). Moitié bas-droite = origine des
# données (1.8.1) : même couleur que l'autre moitié si tout est réel ; bleu = mer simulée ; blanc = météo
# simulée ; les deux simulées : quart droit blanc, quart bas bleu (rond en trois couleurs).
# Hors ligne : rond tout rouge, sans bleu ni blanc (tout est forcément simulé ou gardé, 1.8.3).
# Le détail de chaque source est donné par la commande « reseau ».
extends Control

const CHARTE := preload("res://interface/charte.gd")   # couleurs d'état

enum { EN_LIGNE, CHARGEMENT, HORS_LIGNE }

var monde: Node                                        # le nœud Monde (lit tuiles, côtes, météo, mer)
var etat := CHARGEMENT                                 # état du réseau affiché
var meteo_simulee := false                             # vrai : météo simulée (part blanche)
var mer_simulee := false                               # vrai : mer simulée (part bleue)
## Avancement du chargement en cours, de 0 à 100 (affiché à côté de « chargement… »).
var pourcentage := 100
var _pic_tuiles := 0                                   # plus grand nombre de tuiles attendues depuis le début du chargement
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
	if not (mer_source in ["réelle", "test", "aucune ici"]) and not mer_sans_donnees:
		return CHARGEMENT                              # mer pas encore reçue (« aucune ici » = vraie réponse : pas de mer)
	return EN_LIGNE


## Vrai si une source (météo ou mer) est simulée, c'est-à-dire inventée faute de vraie réponse (logique pure).
## « aucune ici » (Open-Meteo Marine répond qu'il n'y a pas de mer) est une vraie réponse : pas simulée.
static func est_simule(source: String) -> bool:
	return source == "simulée"


## Avancement du chargement, de 0 à 100 (logique pure) : moyenne de quatre parts égales, relief
## (tuiles arrivées sur le plus grand nombre attendu), trait de côte (cases prêtes), météo, mer.
static func calculer_pourcentage(tuiles_attendues: int, pic_tuiles: int, cotes_a_charger: int, cotes_total: int, meteo_prete: bool, mer_prete: bool) -> int:
	var relief := 1.0 if pic_tuiles <= 0 else 1.0 - float(tuiles_attendues) / float(pic_tuiles)   # part des tuiles arrivées
	var cotes := 1.0 if cotes_total <= 0 else 1.0 - float(cotes_a_charger) / float(cotes_total)  # part des cases prêtes
	var total := relief + cotes + (1.0 if meteo_prete else 0.0) + (1.0 if mer_prete else 0.0)
	return clampi(floori(total / 4.0 * 100.0), 0, 99 if total < 4.0 else 100)    # 100 seulement quand tout est là


## Texte de la commande « reseau » : l'état de chaque source.
static func detail(m: Node) -> String:
	var tuiles: Node = m.get_node("Tuiles")
	var cotes: Node = m.get_node("Cotes")
	var meteo: Node = m.get_node("Meteo")
	var mer: Node = m.get_node("EtatMer")
	var lignes := PackedStringArray()
	lignes.append("Relief : %s" % ("tout est là" if int(tuiles.en_attente()) == 0 else "%d tuile(s) en chargement" % int(tuiles.en_attente())))
	lignes.append(str(m.get_node("TuilesOsm").detail()))   # tuiles vectorielles OSM : source de la côte, des lacs et des rivières
	var c: int = cotes.en_chargement()
	lignes.append("Trait de côte : %s%s" % [("tout est là" if c == 0 else "%d case(s) pas encore chargée(s)" % c) + ("" if int(cotes.provisoires()) == 0 else " (%d déduite(s) du relief en attendant Overpass)" % int(cotes.provisoires())), "" if str(cotes.erreur) == "" else " ; dernier échec : " + str(cotes.erreur)])
	lignes.append(str(m.get_node("Lacs").detail()))   # lacs : cases, nombre, dernier échec
	lignes.append(str(m.get_node("Rivieres").detail()))   # rivières : pareil
	lignes.append(str(m.get_node("SolReel").detail()))    # sol réel : pareil
	lignes.append("Météo : %s%s" % [meteo.source, "" if str(meteo.erreur) == "" else " ; dernier échec : " + str(meteo.erreur)])
	var pas_de_mer: String = " (demande en cours)" if bool(mer.get("_en_cours")) else ""
	var texte_mer: String = "aucune ici (réponse réelle d'Open-Meteo Marine : pas de mer à cet endroit)" if bool(mer.sans_donnees) else str(mer.source)
	lignes.append("Mer : %s%s%s" % [texte_mer, pas_de_mer, "" if str(mer.erreur) == "" else " ; dernier échec : " + str(mer.erreur)])
	lignes.append("Voyant, moitié haut-gauche : vert = en ligne et tout est chargé, orange = chargement en cours, rouge = hors ligne.")
	lignes.append("Voyant, moitié bas-droite : bleue = mer simulée, blanche = météo simulée (inventées faute de vraie réponse ; les deux : un quart de chaque), sinon de la même couleur ; hors ligne, rond tout rouge.")
	return "\n".join(lignes)


func _process(delta: float) -> void:
	_attente -= delta
	if monde == null or _attente > 0.0:
		return
	_attente = 0.5
	var tuiles: Node = monde.get_node("Tuiles")
	var meteo: Node = monde.get_node("Meteo")
	var lacs: Node = monde.get_node("Lacs")
	var rivieres: Node = monde.get_node("Rivieres")
	var sol_reel: Node = monde.get_node("SolReel")
	var nouveau := evaluer(bool(tuiles.hors_ligne), int(tuiles.en_attente()), int(monde.get_node("Cotes").en_chargement()) + int(lacs.en_chargement()) + int(rivieres.en_chargement()) + int(sol_reel.en_chargement()),   # côtes, lacs, rivières et sol
		str(meteo.source), str(meteo.erreur), str(monde.get_node("EtatMer").source), bool(monde.get_node("EtatMer").sans_donnees))
	var cotes: Node = monde.get_node("Cotes")
	var mer: Node = monde.get_node("EtatMer")
	var attendues := int(tuiles.en_attente())
	_pic_tuiles = 0 if attendues == 0 else maxi(_pic_tuiles, attendues)   # repart de zéro quand tout est arrivé
	var meteo_prete: bool = str(meteo.source) in ["réelle", "test"]
	var mer_prete: bool = str(mer.source) in ["réelle", "test", "aucune ici"]
	pourcentage = calculer_pourcentage(attendues, _pic_tuiles, int(cotes.en_chargement()) + int(lacs.en_chargement()) + int(rivieres.en_chargement()) + int(sol_reel.en_chargement()), 4 * int(cotes.cases_autour()), meteo_prete, mer_prete)   # côtes, lacs, rivières, sol : mêmes cases
	var meteo_sim := est_simule(str(meteo.source))
	var mer_sim := est_simule(str(monde.get_node("EtatMer").source))
	if nouveau != etat or meteo_sim != meteo_simulee or mer_sim != mer_simulee:
		etat = nouveau
		meteo_simulee = meteo_sim
		mer_simulee = mer_sim
		queue_redraw()


func _draw() -> void:
	var couleurs: Array[Color] = [CHARTE.ETAT_EN_LIGNE, CHARTE.ETAT_CHARGEMENT, CHARTE.ETAT_HORS_LIGNE]
	var c := size / 2.0                                # centre du rond
	draw_circle(c, 7.0, Color(0, 0, 0, 0.6))           # liseré sombre : lisible sur un ciel clair
	draw_circle(c, 5.5, couleurs[etat])                # rond entier : état du réseau
	if etat == HORS_LIGNE:
		return                                         # hors ligne : tout rouge (tout est forcément simulé ou gardé)
	if meteo_simulee and mer_simulee:                  # les deux : quart droit blanc, quart bas bleu
		_part(c, -45.0, 45.0, CHARTE.ETAT_METEO_SIMULEE)
		_part(c, 45.0, 135.0, CHARTE.ETAT_MER_SIMULEE)
	elif meteo_simulee:                                # moitié bas-droite blanche (coupe à 45°)
		_part(c, -45.0, 135.0, CHARTE.ETAT_METEO_SIMULEE)
	elif mer_simulee:                                  # moitié bas-droite bleue
		_part(c, -45.0, 135.0, CHARTE.ETAT_MER_SIMULEE)


# Part du rond entre deux angles (degrés, 0 = droite, 90 = bas à l'écran), en une couleur.
func _part(c: Vector2, debut: float, fin: float, couleur: Color) -> void:
	var points := PackedVector2Array([c])              # pointe au centre (part de tarte)
	for i in 13:                                       # bord arrondi en 12 segments
		points.append(c + Vector2.from_angle(deg_to_rad(lerpf(debut, fin, i / 12.0))) * 5.5)
	draw_colored_polygon(points, couleur)
