# Terrassement à la pelle (1.76.0) : avec une pelle dans le sac (jeu/outils.gd, type « pelle »), la touche X travaille
# le sol 2 m devant le personnage : creuser (déblai : on ramasse de la terre), remblayer (on rend de la terre),
# niveler (on tire le sol vers la hauteur où l'on se tient, pour y bâtir une cabane). Maj + X change de geste.
# Le geste est un travail chronométré (jeu/travail.gd ; durée selon la pelle et la compétence « terrassement »).
# Les écarts de hauteur sont rangés par cases de 2 m dans noyau/terrassement.gd (lu par altitude.hauteur : le sol,
# la forêt, l'herbe suivent). Après le geste, on refait seulement les morceaux de sol touchés. Sauvegarde : [monde] terrassement.
# Accroche pour la suite : `terrain_plat(p, rayon, tolerance)` (cabane de rondins, de terre sèche, de briques d'argile) ;
# les tunnels et les refuges sous le sol réutiliseront la même hauteur.
extends Node

const GEO := preload("res://noyau/geo.gd")                # mètres ↔ latitude / longitude
const TERRASSEMENT := preload("res://noyau/terrassement.gd")   # cases, plans, volumes
const ARTISANAT := preload("res://noyau/artisanat.gd")    # durée selon l'outil et la compétence

const MODES: Array[String] = ["creuser", "remblayer", "niveler"]
const VERBES := {"creuser": "Creuser", "remblayer": "Remblayer", "niveler": "Niveler"}
## Distance (m) devant le personnage où porte le coup de pelle, et rayon (m) du coup.
const DEVANT := 2.2
const RAYON := 2.6
const RAYON_NIVELER := 3.4
## Épaisseur (m) enlevée ou ajoutée au centre par un geste.
const PAS := 0.5
## Durée (s) d'un geste avec une pelle d'efficacité 1.
const DUREE_BASE := 12.0
## Distance (m) minimale à l'eau pour travailler la terre (elle suinte).
const MARGE_EAU := 3.0

## Geste en cours de choix.
var mode := "creuser"
## Texte de l'indice à l'écran (vide : rien à proposer ici).
var indice := ""

var _monde: Node                                          # le nœud Monde
var _joueur: CharacterBody3D                              # le personnage
var _sac: Node                                            # le sac
var _recherche := 0.0                                     # secondes avant le prochain regard
var _vu := -1                                             # version du terrassement lors du dernier rafraîchissement du sol


func _ready() -> void:
	_monde = get_parent()
	_joueur = _monde.get_node("Joueur")
	_sac = _monde.get_node("Sac")
	_monde.get_node("Interface/Console").ajouter("terrasser",
		"terrasser : cases travaillées ; terrasser creuser|remblayer|niveler : change de geste ; terrasser vite : le geste, tout de suite, sans pelle ni attente (essai) ; terrasser oublier : tout remettre comme le relief réel",
		_cmd_terrasser)


## Logique pure : geste suivant dans la liste.
static func suivant(m: String) -> String:
	return MODES[(MODES.find(m) + 1) % MODES.size()]


## Point (x, z du monde) où porte le coup de pelle : devant le personnage.
func _point() -> Vector3:
	var dir := -_joueur.global_transform.basis.z
	dir.y = 0.0
	dir = dir.normalized()
	var p := _joueur.global_position + dir * DEVANT
	p.y = float(_monde.get_node("Sol").altitude.hauteur(p.x, p.z))
	return p


## Raison pour laquelle on ne peut pas travailler la terre ici (vide : on peut).
func refus() -> String:
	if _joueur.nage or _joueur.vol or _joueur.endormi or _joueur.gele:
		return "Pas ici : il faut être debout sur la terre ferme."
	var p := _point()
	var alt = _monde.get_node("Sol").altitude
	if float(alt.hauteur_naturelle(p.x, p.z)) < 0.6:
		return "Le sol est trop près du niveau de la mer : il n'y a que du sable gorgé d'eau."
	for source: Variant in [alt.lacs, alt.rivieres]:
		if source != null:
			var e: Vector2 = (source as Node).call("eau_en", p.x, p.z)
			if not is_nan(e.x) and e.y > -MARGE_EAU:
				return "Trop près de l'eau : le trou se remplirait."
	return ""


# Plan du geste au point donné : [changements, volumes (x enlevé, y ajouté), centre (lat, lon)].
func _planifier(m: String, p: Vector3) -> Array:
	var ll := GEO.lat_lon(p.x, p.z)
	var rayon := RAYON_NIVELER if m == "niveler" else RAYON
	var sol := _monde.get_node("Sol")
	var cases: Array = []
	for e: Array in TERRASSEMENT.autour(ll.x, ll.y, rayon):
		var c: Vector2i = e[0]
		var cc := TERRASSEMENT.centre(c)
		var xz := GEO.xz(cc.x, cc.y)
		cases.append([c, e[1], float(sol.altitude.hauteur(xz.x, xz.y))])
	var cible := float(sol.altitude.hauteur(_joueur.global_position.x, _joueur.global_position.z))   # niveler : la hauteur où l'on se tient
	var changements := TERRASSEMENT.plan(m, cases, rayon, PAS, cible)
	return [changements, TERRASSEMENT.volumes(changements), ll]


## Message de refus pour la terre (rien à ramasser, pas assez, sac plein…) ; vide si le plan est jouable.
func _refus_terre(m: String, volumes: Vector2) -> String:
	var gain := TERRASSEMENT.terres(volumes.x)
	var besoin := TERRASSEMENT.terres(volumes.y)
	if volumes.x < 0.05 and volumes.y < 0.05:
		return "Le sol ne bouge plus ici (assez creusé, assez haut, ou déjà plat)."
	var en_sac := int(_sac.contenu.get("terre", 0))
	if besoin > en_sac + gain:
		return "Il te faut %d terre dans le sac (tu en as %d) : creuse ailleurs d'abord." % [besoin - gain, en_sac]
	return ""


## Commence le geste courant : travail chronométré ; rend le message.
func terrasser() -> String:
	var r := refus()
	if r != "":
		return r
	var outils := _monde.get_node("Outils")
	if not bool(outils.call("a", "pelle")):
		return "Il te faut une pelle en main (sac › Prendre en main)."
	var p := _point()
	var plan := _planifier(mode, p)
	var rt := _refus_terre(mode, plan[1])
	if rt != "":
		return rt
	var niveau := float(_monde.get_node("Competences").call("niveau", "terrassement"))
	var duree := ARTISANAT.duree(DUREE_BASE, niveau, float(outils.call("efficacite", "pelle")))
	var message := str(_monde.get_node("Travail").commencer("Terrassement : " + str(VERBES[mode]).to_lower(), duree, _fin.bind(mode, p)))
	_monde.avertir(message, 2.5)
	return message


# Fin du geste : le sol change, la terre passe du sol au sac (ou l'inverse), la pelle s'use.
func _fin(m: String, p: Vector3) -> String:
	var r := refus()
	if r != "":
		return r
	var plan := _planifier(m, p)                          # le sol a pu changer pendant le travail
	var rt := _refus_terre(m, plan[1])
	if rt != "":
		return rt
	return _appliquer(m, plan, p, true)


# Applique un plan : sol, sac, usure, compétence. `outil` faux : essai sans rien user.
func _appliquer(m: String, plan: Array, p: Vector3, outil: bool) -> String:
	var volumes: Vector2 = plan[1]
	var gain := TERRASSEMENT.terres(volumes.x)
	var besoin := TERRASSEMENT.terres(volumes.y)
	TERRASSEMENT.appliquer(plan[0])
	var net := gain - besoin
	var texte := ""
	if net > 0:
		var ajoute: int = _sac.ajouter("terre", net)
		texte = "+%d terre" % ajoute
		if ajoute < net:
			texte += " (sac plein : %d tas laissés)" % (net - ajoute)
	elif net < 0:
		_sac.retirer("terre", -net)
		texte = "%d terre" % net
	_rafraichir(p)
	var suite := ""
	if outil:
		var m_outil := str(_monde.get_node("Outils").call("user", "pelle"))
		if m_outil != "":
			suite += " " + m_outil
		var m_comp := str(_monde.get_node("Competences").call("exercer", "terrassement", 6.0))
		if m_comp != "":
			suite += " " + m_comp
	return ("%s fait : %d cases changées. %s%s" % [str(VERBES[m]), (plan[0] as Array).size(), texte, suite]).strip_edges()


# Refait le sol touché, replante la forêt et l'herbe du bloc, et remet le joueur sur le nouveau sol.
func _rafraichir(p: Vector3) -> void:
	_vu = TERRASSEMENT.version
	_monde.get_node("Sol").refaire_en(p.x, p.z, RAYON_NIVELER + 4.0)
	_monde.get_node("Foret").replanter_pres(p)
	_monde.get_node("Herbe").replanter_pres(p)


## Vrai si le sol à moins de « rayon » m du point (x, y, z du monde) ne varie pas de plus de « tolerance » m.
## Accroche pour la construction : une cabane se pose sur un terrain nivelé.
func terrain_plat(p: Vector3, rayon: float, tolerance: float) -> bool:
	var sol := _monde.get_node("Sol")
	var h := PackedFloat32Array()
	for dx: float in [-1.0, 0.0, 1.0]:
		for dz: float in [-1.0, 0.0, 1.0]:
			h.append(float(sol.altitude.hauteur(p.x + dx * rayon, p.z + dz * rayon)))
	return TERRASSEMENT.plat(h, tolerance)


func _process(delta: float) -> void:
	_recherche -= delta
	if _recherche > 0.0:
		return
	_recherche = 0.25
	indice = ""
	var travail := _monde.get_node_or_null("Travail")
	if _joueur.gele or _joueur.vol or _joueur.nage or not _joueur.commandes_actives or (travail != null and bool(travail.get("en_cours"))):
		return
	if not bool(_monde.get_node("Outils").call("a", "pelle")):
		return
	if Vector2(_joueur.velocity.x, _joueur.velocity.z).length() > 0.5:
		return                                            # en marche : pas d'indice
	if refus() != "":
		return
	indice = "X : %s (Maj + X : %s)" % [str(VERBES[mode]).to_lower(), str(VERBES[suivant(mode)]).to_lower()]


func _unhandled_input(event: InputEvent) -> void:
	if not event.is_action_pressed("terrasser") or event.is_echo() or not _joueur.commandes_actives:
		return
	if Input.is_key_pressed(KEY_SHIFT):
		mode = suivant(mode)
		_monde.avertir("Pelle : " + str(VERBES[mode]).to_lower(), 1.5)
	else:
		_monde.avertir(terrasser(), 2.5)
	get_viewport().set_input_as_handled()


## Terrassement à sauvegarder.
func pour_sauvegarde() -> PackedInt32Array:
	return TERRASSEMENT.pour_sauvegarde()


## Terrassement relu de la sauvegarde.
func reprendre(t: PackedInt32Array) -> void:
	TERRASSEMENT.reprendre(t)


# Commande « terrasser ».
func _cmd_terrasser(m: PackedStringArray) -> String:
	if m.size() == 1 and m[0] in MODES:
		mode = m[0]
		return "Geste : " + str(VERBES[mode]).to_lower() + "."
	if m.size() == 1 and m[0] == "oublier":
		TERRASSEMENT.oublier()
		var p := _joueur.global_position
		_rafraichir(p)
		_monde.get_node("Sol").refaire_tout()
		return "Relief remis comme le relief réel."
	if m.size() == 1 and m[0] == "vite":
		var r := refus()
		if r != "":
			return r
		var p := _point()
		var plan := _planifier(mode, p)
		var rt := _refus_terre(mode, plan[1])
		if rt != "":
			return rt
		return _appliquer(mode, plan, p, false)
	return "%d cases travaillées, geste : %s. Pelle dans le sac : %s." % [TERRASSEMENT.cellules.size(), str(VERBES[mode]).to_lower(), "oui" if bool(_monde.get_node("Outils").call("a", "pelle")) else "non"]
