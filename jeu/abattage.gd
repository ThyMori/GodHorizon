# Abattage (1.73.0) : avec une hache dans le sac (jeu/outils.gd), près du pied d'un arbre de la forêt (celui qu'on
# regarde, à moins de PORTEE m), l'écran propose « E : abattre ». 1.88.0 (à la Wurm) : un arbre ne tombe plus après un seul long travail ; il faut
# plusieurs SESSIONS de hache (SESSION_S s chacune, geste « Sword_Attack » et coups de hache sur le tronc), leur
# nombre dépend de la grosseur et de la hauteur de l'arbre (`sessions`). On peut mettre jusqu'à FILE_MAX actions en file
# d'attente (E pendant une session) ; un pas interrompt, les sessions déjà faites restent comptées. La durée d'une
# session dépend de l'efficacité de la hache et du niveau de bûcheronnage (noyau/artisanat.gd). À la dernière : la place de l'arbre est notée (noyau/abattus.gd) et son bloc de forêt est replanté (monde/foret.gd :
# une souche à la place, puis une pousse qui regrandit en trois semaines), le fût tombe en 2 s et reste
# couché (jeu/troncs.gd : élaguer, débiter). Chaque arbre abattu pèse sur le bois du terroir (jeu/camps.gd) :
# autour d'un camp, il y a de moins en moins de gros arbres à couper vite.
# Maj + E abat aussi un arbre fruitier (E y cueille d'abord). Commande `abattre` (essai).
extends Node

const GEO := preload("res://noyau/geo.gd")                # mètres ↔ latitude / longitude
const ARTISANAT := preload("res://noyau/artisanat.gd")    # durées, rondins, branches
const ABATTUS := preload("res://noyau/abattus.gd")        # places abattues

## Distance (m) du bord du tronc à laquelle on peut abattre.
const PORTEE := 1.4
## Un arbre doit faire au moins cette hauteur (m) : en dessous, c'est un arbrisseau.
const HAUTEUR_MIN := 3.0
## Usages de hache pour 20 s de travail.
const SECONDES_PAR_USAGE := 20.0
## (1.88.0) Durée de base (s) d'une session de hache.
const SESSION_S := 7.0
## (1.88.0) Nombre d'actions que la file d'attente peut contenir (la session en cours comprise).
const FILE_MAX := 3
## (1.88.0) Travail (s de hache) que représente une session pour le calcul de leur nombre.
const TRAVAIL_PAR_SESSION := 9.0

## Texte de l'indice à l'écran (vide : rien à abattre ici).
var indice := ""

var _monde: Node                                          # le nœud Monde
var _joueur: CharacterBody3D                              # le personnage
var _foret: Node                                          # arbres
var _cible: Array = []                                    # arbre visé : [clé, rayon, hauteur, forme, pied, distance], vide : aucun
var _fruitier := false                                    # l'arbre visé porte des fruits à cueillir (E cueille, Maj + E abat)
var _recherche := 0.0                                     # secondes avant la prochaine recherche
var _faites := {}                                         # (1.88.0) clé de l'arbre → sessions de hache déjà données
var _file := 0                                            # (1.88.0) sessions en attente derrière celle en cours
var _en_session := false                                  # (1.88.0) une session de hache est en cours
var _cible_session: Array = []                            # (1.88.0) l'arbre de la session en cours
var _menage := 0.0                                        # secondes avant le prochain oubli des places repoussées


func _ready() -> void:
	_monde = get_parent()
	_joueur = _monde.get_node("Joueur")
	_foret = _monde.get_node("Foret")
	_monde.get_node("Interface/Console").ajouter("abattre",
		"abattre : arbre visé ; abattre vite : l'abat tout de suite, sans hache ni attente (essai)", _cmd_abattre)


## Logique pure : vrai si l'arbre est dans le champ de vision (cap du regard et direction du pied, plan).
static func en_face(regard: Vector2, vers: Vector2) -> bool:
	if regard.length() < 0.001 or vers.length() < 0.001:
		return true
	return regard.normalized().dot(vers.normalized()) > 0.5


## Logique pure : usages de hache pour un travail de cette durée (s).
static func usages(duree: float) -> int:
	return maxi(1, roundi(duree / SECONDES_PAR_USAGE))


## (1.88.0) Logique pure : nombre de sessions de hache pour abattre un arbre (selon son rayon et sa hauteur).
static func sessions(rayon: float, hauteur: float) -> int:
	return clampi(ceili((ARTISANAT.duree_abattage(rayon) + hauteur * 0.4) / TRAVAIL_PAR_SESSION), 2, 10)


## Logique pure : type du tronc couché (conifère, feuillu, mort, palmier) selon la forme de l'arbre (monde/foret.gd).
static func type_de(forme: int) -> String:
	match forme:
		0, 3:
			return "conifere"
		2:
			return "mort"
		9:
			return "palmier"
		_:
			return "feuillu"


func _process(delta: float) -> void:
	_menage -= delta
	if _menage <= 0.0:
		_menage = 60.0
		ABATTUS.nettoyer(_maintenant())                   # places repoussées en entier : oubliées
	_recherche -= delta
	if _recherche > 0.0:
		return
	_recherche = 0.25
	_cible = []
	_fruitier = false
	indice = ""
	var travail := _monde.get_node_or_null("Travail")
	var occupe := travail != null and bool(travail.get("en_cours"))
	if _en_session and not occupe:
		_en_session = false                               # (1.88.0) interrompu (un pas, Échap) : la file est vidée
		_file = 0
	if _en_session and occupe:
		_cible = _cible_session                            # on garde l'arbre : E ajoute une session à la file
		indice = ("E : une session de plus en file (%d/%d)" % [_file + 1, FILE_MAX]) if _file + 1 < FILE_MAX else ("File pleine (%d/%d)" % [FILE_MAX, FILE_MAX])
		return
	if _joueur.gele or _joueur.vol or _joueur.nage or not _joueur.commandes_actives or occupe:
		return
	var outils := _monde.get_node_or_null("Outils")
	if outils == null or not bool(outils.call("a", "hache")):
		return                                            # pas de hache : rien à proposer
	var p := _joueur.global_position
	var avant := -_joueur.global_transform.basis.z
	for a: Array in _foret.abattables_pres(p, PORTEE):
		if float(a[2]) < HAUTEUR_MIN:
			continue
		var q: Vector3 = a[4]
		if en_face(Vector2(avant.x, avant.z), Vector2(q.x - p.x, q.z - p.z)):
			_cible = a
			break
	if _cible.is_empty():
		return
	var cueillette := _monde.get_node_or_null("Cueillette")
	var fruits := cueillette != null and str(cueillette.get("indice")) != ""   # E y cueille : l'abattage passe par Maj + E
	var faites := int(_faites.get(str(_cible[0]), 0))
	var total := sessions(float(_cible[1]), float(_cible[2]))
	var reste := "" if faites == 0 else " ; %d/%d faites" % [faites, total]
	indice = ("Maj + E : abattre l'arbre (laisse les fruits)" if fruits else "E : abattre l'arbre") + " (%d sessions de hache%s)" % [total, reste]
	_fruitier = fruits


func _unhandled_input(event: InputEvent) -> void:
	if not event.is_action_pressed("activer") or event.is_echo() or _cible.is_empty() or not _joueur.commandes_actives:
		return
	if _en_session:                                       # (1.88.0) file d'attente à la Wurm : jusqu'à FILE_MAX actions
		if _file + 1 < FILE_MAX:
			_file += 1
			_monde.avertir("File d'attente : %d session%s en plus." % [_file, "s" if _file > 1 else ""], 2.0)
		get_viewport().set_input_as_handled()
		return
	var maj := Input.is_key_pressed(KEY_SHIFT)
	if _fruitier and not maj:
		return                                            # un fruitier : E cueille (jeu/cueillette.gd)
	abattre()
	get_viewport().set_input_as_handled()


## Commence à abattre l'arbre visé (une première session de hache) ; rend le message.
func abattre() -> String:
	if _cible.is_empty():
		return "Pas d'arbre à abattre ici."
	_file = 0
	var message := _commencer_session(_cible.duplicate())
	_monde.avertir(message, 2.5)
	return message


# (1.88.0) Une session de hache sur l'arbre a : le personnage se tourne vers lui, lève la hache (Sword_Attack).
func _commencer_session(a: Array) -> String:
	var outils := _monde.get_node("Outils")
	var rayon := float(a[1])
	var total := sessions(rayon, float(a[2]))
	var faites := int(_faites.get(str(a[0]), 0))
	var niveau := float(_monde.get_node("Competences").call("niveau", "bucheronnage"))
	var duree := ARTISANAT.duree(SESSION_S, niveau, float(outils.call("efficacite", "hache")))
	var pied: Vector3 = a[4]
	var p := _joueur.global_position
	if Vector2(pied.x - p.x, pied.z - p.z).length() > 0.05:
		_joueur.rotation.y = atan2(-(pied.x - p.x), -(pied.z - p.z))   # face au tronc
	var travail := _monde.get_node("Travail")
	var message := str(travail.commencer("Abattage : session %d/%d" % [faites + 1, total], duree, _fin_session.bind(a), "Sword_Attack"))
	_en_session = bool(travail.get("en_cours"))
	_cible_session = a
	return message


# (1.88.0) Fin d'une session : la hache s'use un peu, puis soit l'arbre tombe (dernière session), soit la suivante de la
# file commence, soit on s'arrête là.
func _fin_session(a: Array) -> String:
	var cle := str(a[0])
	_en_session = false
	if ABATTUS.ecoule(cle, _maintenant()) >= 0.0:
		_file = 0
		return "Cet arbre est déjà à terre."
	var rayon := float(a[1])
	var total := sessions(rayon, float(a[2]))
	var faites := int(_faites.get(cle, 0)) + 1
	_faites[cle] = faites
	var suite := ""
	var outils := _monde.get_node_or_null("Outils")
	var cassee := false
	if outils != null:
		var m := str(outils.call("user", "hache"))
		if m != "":
			suite = " " + m
			cassee = not bool(outils.call("a", "hache"))
	var competences := _monde.get_node_or_null("Competences")
	if competences != null:
		var m := str(competences.call("exercer", "bucheronnage", (10.0 + rayon * 60.0) / float(total)))
		suite += (" " + m) if m != "" else ""
	if faites >= total:
		_file = 0
		_faites.erase(cle)
		return (_fin(a) + suite).strip_edges()
	var etat := ("Le tronc entaillé craque (%d/%d)." % [faites, total]) if faites * 2 >= total else ("La hache mord le tronc (%d/%d)." % [faites, total])
	if _file > 0 and not cassee and not _joueur.nage:
		_file -= 1
		var suivante := _commencer_session(a)
		return (etat + suite + " " + suivante).strip_edges()
	_file = 0
	return (etat + suite + " E pour continuer.").strip_edges()


# Fin du dernier coup : l'arbre tombe.
func _fin(a: Array) -> String:
	var cle := str(a[0])
	if ABATTUS.ecoule(cle, _maintenant()) >= 0.0:
		return "Cet arbre est déjà à terre."
	var pied: Vector3 = a[4]
	var rayon := float(a[1])
	var hauteur := float(a[2])
	var parties := cle.split(":")
	var rondins := ARTISANAT.rondins_de(hauteur, rayon)
	var branches := ARTISANAT.branches_de(hauteur)
	var camps := _monde.get_node_or_null("Camps")
	var rare := ""
	if camps != null:                                     # (1.64.0) le bois du terroir s'épuise
		var f := float(camps.call("facteur_ici", "bois", pied))
		rondins = maxi(1, int(camps.call("quantite", rondins, f))) if rondins > 0 else 0
		branches = maxi(1, int(camps.call("quantite", branches, f)))
		camps.call("prelever", "bois", pied, float(rondins) * 1.5)
		rare = str(camps.call("rarete_texte", "bois", pied))
	var ll := GEO.lat_lon(pied.x, pied.z)
	ABATTUS.noter(cle, _maintenant(), ll.x, ll.y)         # la place est abattue : souche, puis repousse
	_foret.replanter_pres(pied)                           # le bloc est replanté (souche à la place de l'arbre)
	var p := _joueur.global_position
	var azimut := atan2(pied.x - p.x, pied.z - p.z)       # il tombe à l'opposé du bûcheron
	_monde.get_node("Troncs").chuter(pied, azimut, rondins, branches, rayon, hauteur, type_de(int(a[3])))
	_monde.get_node("Objectifs").marquer("bois")
	_cible = []
	if parties.size() != 2:
		return "L'arbre s'abat."
	return ("L'arbre s'abat : %d rondins et %d branches à travailler. %s" % [rondins, branches, rare]).strip_edges()


# Instant du jeu (s, UTC).
func _maintenant() -> float:
	return float(_monde.get_node("Temps").maintenant())


# Commande « abattre ».
func _cmd_abattre(m: PackedStringArray) -> String:
	var p := _joueur.global_position
	var proches: Array = _foret.abattables_pres(p, 6.0)
	if proches.is_empty():
		return "Aucun arbre à moins de 6 m."
	var a: Array = proches[0]
	if m.size() == 1 and m[0] == "vite":
		return _fin(a)
	_cible = a
	return "Arbre à %.1f m : hauteur %.1f m, rayon du pied %.2f m, %d sessions de hache (%d s chacune)." % [float(a[5]), float(a[2]), float(a[1]), sessions(float(a[1]), float(a[2])), roundi(SESSION_S)]
