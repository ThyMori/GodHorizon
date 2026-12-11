# Objets posés dans le monde (1.72.0) : l'établi, la porte et le volet, fabriqués avec des
# planches (jeu/fabrication.gd, donnees/artisanat/recettes.json) puis posés depuis le sac (« Poser ») devant le
# personnage, tournés comme lui, sur le sol ou le plancher qui est là (un rayon vers le bas, couche 1).
# La liste des objets posables (taille, couleur, solidité, durée de vie, ce qu'on récupère) est dans
# donnees/artisanat/poses.json : ajouter un meuble = ajouter une entrée.
# - Établi : les recettes qui demandent un atelier (porte, volet…) se font à moins de sa portée (`pres`).
# - Porte, volet : E les ouvre et les ferme (elles pivotent sur leur gond) ; fermées, on ne passe pas.
# - Porte et volet : les rôdeurs de la nuit (jeu/rodeurs.gd) qui sont coincés contre eux les entament (`frapper_pres`) ;
#   à zéro, ils tombent en planches. Solidité visible dans l'indice. (Les barricades ont leur système : jeu/barricades.gd.)
# - Maj + E démonte et rend une partie des planches (« rend »). Ça pourrit après `duree` jours réels (même jeu fermé).
# Gardé dans la sauvegarde ([monde] poses).
extends Node3D

const GEO := preload("res://noyau/geo.gd")                # mètres ↔ latitude / longitude
const CHARTE := preload("res://interface/charte.gd")      # couleurs du bois
const ARTISANAT := preload("res://noyau/artisanat.gd")    # définitions des objets posables
const SAC := preload("res://jeu/sac.gd")                  # objets

## Distance (m) devant le personnage où l'objet se pose.
const DEVANT := 1.3
## Distance (m) au centre d'un objet posé pour le manipuler (plus la moitié de sa largeur).
const PORTEE := 1.6
## Pas d'angle de pose (rad) : 15°.
const PAS_ANGLE := PI / 12.0
## Indices d'une entrée de `poses`.
enum { TYPE, LAT, LON, HAUTEUR, AZIMUT, INSTANT, SOLIDITE, OUVERT }

## Objets posés : [type, latitude, longitude, altitude (m), azimut (rad), instant de pose (s, UTC), solidité restante, ouvert (0 ou 1)].
var poses: Array = []
## Texte de l'indice à l'écran (vide : rien à manipuler ici).
var indice := ""

var _monde: Node                                          # le nœud Monde
var _joueur: CharacterBody3D                              # le personnage
var _noeuds: Array[Node3D] = []                           # dessin et collision de chaque objet (même ordre)
var _gonds: Array[Node3D] = []                            # pivot des portes et volets (même ordre ; autre : le nœud lui-même)
var _matieres := {}                                       # nom de couleur → matière
var _origine := Vector2.INF                               # origine du monde lors du dernier placement (téléportation)
var _recherche := 0.0                                     # secondes avant la prochaine recherche
var _proche := -1                                         # objet à portée (indice dans poses), -1 : aucun
var _revue := 0.0                                         # secondes avant la prochaine revue (pourriture)


func _ready() -> void:
	_monde = get_parent()
	_joueur = _monde.get_node("Joueur")
	ARTISANAT.charger()
	_monde.get_node("Interface/Console").ajouter("poses",
		"poses : objets posés près de toi ; poses poser <type> : en pose un devant toi sans matériaux (essai) ; poses oublier : tous retirés. Types : " + ", ".join(ARTISANAT.poses.keys()), _cmd_poses)


## Logique pure : angle (rad) arrondi au pas de pose.
static func arrondir_angle(a: float) -> float:
	return roundf(a / PAS_ANGLE) * PAS_ANGLE


## Logique pure : vrai si un objet posé à « debut » (durée de vie « jours », 0 : éternel) tient encore.
static func tient(debut: float, instant: float, jours: float) -> bool:
	return jours <= 0.0 or (instant - debut < jours * 86400.0 and instant >= debut - 60.0)


## Logique pure : solidité restante après des dégâts.
static func apres_degats(solidite: float, degats: float) -> float:
	return maxf(0.0, solidite - maxf(0.0, degats))


## Vrai s'il y a un objet de ce type (« etabli ») à moins de sa portée du personnage (atelier).
func pres(type: String) -> bool:
	if not ARTISANAT.poses.has(type):
		return false
	var portee := float((ARTISANAT.poses[type] as Dictionary).get("portee", 3.0))
	var p := _joueur.global_position
	for e: Array in poses:
		if str(e[TYPE]) == type:
			var q := GEO.xz(float(e[LAT]), float(e[LON]))
			if Vector2(q.x - p.x, q.y - p.z).length() <= portee and absf(float(e[HAUTEUR]) - p.y) < 3.0:
				return true
	return false


## Pose un objet du sac (« Poser » dans le sac) devant le personnage ; rend le message (« Tu poses… » ou le refus).
func poser_depuis_sac(objet: String) -> String:
	var sac := _monde.get_node("Sac")
	if not SAC.OBJETS.has(objet) or not (SAC.OBJETS[objet] as Dictionary).has("pose") or int(sac.contenu.get(objet, 0)) < 1:
		return "Tu n'as pas ça dans ton sac."
	var type := str((SAC.OBJETS[objet] as Dictionary)["pose"])
	var refus := _refus(type)
	if refus != "":
		return refus
	sac.retirer(objet, 1)
	return _poser(type)


## Pose un objet de ce type devant le personnage sans rien retirer (commande d'essai) ; rend le message.
func poser_essai(type: String) -> String:
	if not ARTISANAT.poses.has(type):
		return "Type inconnu. Types : " + ", ".join(ARTISANAT.poses.keys())
	var refus := _refus(type)
	return refus if refus != "" else _poser(type)


# Message de refus si l'on ne peut pas poser ici (vide : on peut).
func _refus(type: String) -> String:
	if _joueur.nage or _joueur.vol or _joueur.endormi:
		return "Pas dans l'eau, en l'air ni couché."
	var c := _centre()
	var p: Vector3 = c[0]
	for e: Array in poses:
		var q := GEO.xz(float(e[LAT]), float(e[LON]))
		if Vector2(q.x - p.x, q.y - p.z).length() < 0.5 and absf(float(e[HAUTEUR]) - p.y) < 1.0:
			return "Il y a déjà quelque chose ici."
	return ""


# Point de pose (au sol, devant le personnage) et azimut arrondi : [Vector3, float].
func _centre() -> Array:
	var avant := -_joueur.global_transform.basis.z
	avant.y = 0.0
	avant = avant.normalized()
	var p := _joueur.global_position + avant * DEVANT
	var depart := Vector3(p.x, _joueur.global_position.y + 1.2, p.z)
	var rq := PhysicsRayQueryParameters3D.create(depart, depart + Vector3(0.0, -3.0, 0.0), 1)
	rq.exclude = [_joueur.get_rid()]
	var touche := get_world_3d().direct_space_state.intersect_ray(rq)
	if touche.is_empty():
		p.y = float(_monde.get_node("Sol").altitude.hauteur(p.x, p.z))
	else:
		p.y = (touche["position"] as Vector3).y            # plancher d'un bâtiment, sol, seuil
	return [p, arrondir_angle(atan2(avant.x, avant.z))]


# Pose l'objet « type » devant le personnage.
func _poser(type: String) -> String:
	var c := _centre()
	var p: Vector3 = c[0]
	var def: Dictionary = ARTISANAT.poses[type]
	var ll := GEO.lat_lon(p.x, p.z)
	poses.append([type, ll.x, ll.y, p.y, float(c[1]), _maintenant(), float(def.get("solidite", 0.0)), 0])
	_noeuds.append(null)
	_gonds.append(null)
	_construire(poses.size() - 1)
	return "Tu poses : %s." % str(def["nom"]).to_lower()


func _process(delta: float) -> void:
	_revue -= delta
	if _revue <= 0.0:
		_revue = 5.0
		var instant := _maintenant()
		for k: int in range(poses.size() - 1, -1, -1):
			var e: Array = poses[k]
			var def: Dictionary = ARTISANAT.poses.get(str(e[TYPE]), {})
			if def.is_empty() or not tient(float(e[INSTANT]), instant, float(def.get("duree", 0.0))):
				_retirer(k)                               # pourri, ou type disparu des données
	while _noeuds.size() < poses.size():                 # objets relus de la sauvegarde
		_noeuds.append(null)
		_gonds.append(null)
		_construire(_noeuds.size() - 1)
	if GEO.origine != _origine:                           # téléportation : l'origine a changé, on replace tout
		_origine = GEO.origine
		for k: int in _noeuds.size():
			_placer(k)
	_recherche -= delta
	if _recherche > 0.0:
		return
	_recherche = 0.2
	_chercher()


# Cherche l'objet posé le plus proche et l'indice à afficher.
func _chercher() -> void:
	_proche = -1
	indice = ""
	var travail := _monde.get_node_or_null("Travail")
	if _joueur.gele or _joueur.vol or _joueur.nage or not _joueur.commandes_actives or (travail != null and bool(travail.get("en_cours"))):
		return
	var p := _joueur.global_position
	var meilleur := INF
	for k: int in poses.size():
		var e: Array = poses[k]
		var def: Dictionary = ARTISANAT.poses.get(str(e[TYPE]), {})
		if def.is_empty():
			continue
		var q := GEO.xz(float(e[LAT]), float(e[LON]))
		var d := Vector2(q.x - p.x, q.y - p.z).length() - float((def["boite"] as Array)[0]) * 0.5
		if d < PORTEE and d < meilleur and absf(float(e[HAUTEUR]) + 1.0 - p.y) < 3.0:
			meilleur = d
			_proche = k
	if _proche < 0:
		return
	var t: Array = poses[_proche]
	var d: Dictionary = ARTISANAT.poses[str(t[TYPE])]
	var nom := str(d["nom"]).to_lower()
	var etat := ""
	if float(d.get("solidite", 0.0)) > 0.0:
		etat = " (solidité %d %%)" % roundi(float(t[SOLIDITE]) / float(d["solidite"]) * 100.0)
	if bool(d.get("ouvrable", false)):
		indice = "E : %s %s%s · Maj + E : démonter" % ["fermer" if int(t[OUVERT]) == 1 else "ouvrir", nom, etat]
	else:
		indice = "Maj + E : démonter %s%s" % [nom, etat] if str(t[TYPE]) != "etabli" else "E : travailler à l'établi · Maj + E : le démonter"   # (1.88.0)


func _unhandled_input(event: InputEvent) -> void:
	if not event.is_action_pressed("activer") or event.is_echo() or _proche < 0 or not _joueur.commandes_actives:
		return
	var t: Array = poses[_proche]
	var d: Dictionary = ARTISANAT.poses[str(t[TYPE])]
	if Input.is_key_pressed(KEY_SHIFT):
		_monde.avertir(demonter(_proche), 3.0)
	elif bool(d.get("ouvrable", false)):
		basculer(_proche)
	elif str(t[TYPE]) == "etabli":                        # (1.88.0) E à l'établi : la liste des fabrications, grosses choses comprises
		_monde.get_node("Interface/FenetreSac").call("ouvrir_atelier")
	else:
		return
	get_viewport().set_input_as_handled()


## Ouvre ou ferme la porte ou le volet k.
func basculer(k: int) -> void:
	var e: Array = poses[k]
	e[OUVERT] = 0 if int(e[OUVERT]) == 1 else 1
	_gond_angle(k, true)


## Démonte l'objet k : une partie des planches revient dans le sac. Rend le message.
func demonter(k: int) -> String:
	var e: Array = poses[k]
	var def: Dictionary = ARTISANAT.poses[str(e[TYPE])]
	var sac := _monde.get_node("Sac")
	var rend: Dictionary = def.get("rend", {})
	var perdu := false
	for o: String in rend:
		var n := int(rend[o])
		if int(sac.ajouter(o, n)) < n:
			perdu = true                                  # le sac n'a pas tout pris : le reste est perdu
	_retirer(k)
	return "Tu démontes : %s.%s" % [str(def["nom"]).to_lower(), " Une partie est restée par terre (sac plein)." if perdu else ""]


## Un rôdeur coincé cogne le point `pt` (monde) : la porte ou le volet posé le plus proche (à moins de 1,3 m) perd
## `degats` de solidité ; à zéro il tombe. Rend vrai si quelque chose a été touché.
func frapper_pres(pt: Vector3, degats: float) -> bool:
	var meilleur := 1.3
	var trouve := -1
	for k: int in poses.size():
		var e: Array = poses[k]
		if float((ARTISANAT.poses[str(e[TYPE])] as Dictionary).get("solidite", 0.0)) <= 0.0:
			continue                                      # un établi ne se casse pas à coups de griffes
		var q := GEO.xz(float(e[LAT]), float(e[LON]))
		var d := Vector2(q.x - pt.x, q.y - pt.z).length()
		if d < meilleur and absf(float(e[HAUTEUR]) + 1.0 - pt.y) < 2.5:
			meilleur = d
			trouve = k
	if trouve < 0:
		return false
	var t: Array = poses[trouve]
	t[SOLIDITE] = apres_degats(float(t[SOLIDITE]), degats)
	if float(t[SOLIDITE]) <= 0.0:
		_retirer(trouve)
		_monde.avertir("Un panneau cède sous les coups.", 3.0)
	return true


# Retire l'objet k.
func _retirer(k: int) -> void:
	poses.remove_at(k)
	if k < _noeuds.size():
		if _noeuds[k] != null:
			_noeuds[k].queue_free()
		_noeuds.remove_at(k)
		_gonds.remove_at(k)


# Construit le dessin et la collision de l'objet k.
func _construire(k: int) -> void:
	var e: Array = poses[k]
	var def: Dictionary = ARTISANAT.poses.get(str(e[TYPE]), {})
	if def.is_empty():
		return
	var boite: Array = def["boite"]
	var l := float(boite[0])
	var h := float(boite[1])
	var ep := float(boite[2])
	var nom_couleur := str(def.get("couleur", "bois_clair"))
	var racine := Node3D.new()
	add_child(racine)
	var gond := Node3D.new()                              # la porte pivote autour de son bord (x = -l/2) ; les autres objets : sans effet
	racine.add_child(gond)
	if bool(def.get("ouvrable", false)):
		gond.position = Vector3(-l * 0.5, 0.0, 0.0)
	var modele := "res://modeles/artisanat/%s.glb" % str(e[TYPE])   # (Thierry préfère Blender) un modèle .glb remplace les boîtes s'il existe
	var avec_modele := ResourceLoader.exists(modele)
	if avec_modele:
		var scene: Variant = load(modele)
		if scene is PackedScene:
			gond.add_child((scene as PackedScene).instantiate())
		else:
			avec_modele = false
	var corps := StaticBody3D.new()
	corps.collision_layer = 1
	corps.collision_mask = 0
	gond.add_child(corps)
	var decalage := Vector3(l * 0.5, 0.0, 0.0) if bool(def.get("ouvrable", false)) else Vector3.ZERO
	if avec_modele:
		pass                                              # le modèle est déjà là (origine : milieu du bas ; porte : gond à gauche)
	elif str(e[TYPE]) == "etabli":                        # plateau et deux pieds pleins
		_boite(gond, Vector3(l, 0.1, ep), Vector3(0.0, h - 0.05, 0.0), nom_couleur)
		_boite(gond, Vector3(0.12, h - 0.1, ep * 0.9), Vector3(-l * 0.5 + 0.1, (h - 0.1) * 0.5, 0.0), "bois_sombre")
		_boite(gond, Vector3(0.12, h - 0.1, ep * 0.9), Vector3(l * 0.5 - 0.1, (h - 0.1) * 0.5, 0.0), "bois_sombre")
		_boite(gond, Vector3(l * 0.9, 0.08, ep * 0.8), Vector3(0.0, 0.3, 0.0), "bois_sombre")   # étagère basse
	else:                                                 # panneau plein, avec deux traverses
		_boite(gond, Vector3(l, h, ep), decalage + Vector3(0.0, h * 0.5, 0.0), nom_couleur)
		_boite(gond, Vector3(l * 0.96, 0.09, ep * 1.4), decalage + Vector3(0.0, h * 0.25, 0.0), "bois_sombre")
		_boite(gond, Vector3(l * 0.96, 0.09, ep * 1.4), decalage + Vector3(0.0, h * 0.75, 0.0), "bois_sombre")
	var forme := CollisionShape3D.new()
	var bx := BoxShape3D.new()
	bx.size = Vector3(l, h, maxf(ep, 0.12))
	forme.shape = bx
	forme.position = decalage + Vector3(0.0, h * 0.5, 0.0)
	corps.add_child(forme)
	_noeuds[k] = racine
	_gonds[k] = gond
	_placer(k)
	_gond_angle(k, false)


# Une boîte simple de la matière « nom » à la place « centre » (dans le nœud parent).
func _boite(parent: Node3D, taille: Vector3, centre: Vector3, nom: String) -> void:
	var mi := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = taille
	mi.mesh = b
	mi.position = centre
	mi.material_override = _matiere(nom)
	parent.add_child(mi)


func _matiere(nom: String) -> StandardMaterial3D:
	if not _matieres.has(nom):
		var m := StandardMaterial3D.new()
		m.albedo_color = CHARTE.COULEURS_METIERS.get(nom, CHARTE.ARBRE_MORT)
		_matieres[nom] = m
	return _matieres[nom]


# Place l'objet k sur le monde (téléportation comprise).
func _placer(k: int) -> void:
	if _noeuds[k] == null:
		return
	var e: Array = poses[k]
	var p := GEO.xz(float(e[LAT]), float(e[LON]))
	_noeuds[k].global_transform = Transform3D(Basis(Vector3.UP, float(e[AZIMUT])), Vector3(p.x, float(e[HAUTEUR]), p.y))


# Angle du gond de l'objet k : porte ouverte = 90° (vers l'extérieur), avec une petite animation si « anime ».
func _gond_angle(k: int, anime: bool) -> void:
	var g := _gonds[k]
	if g == null:
		return
	var voulu := -PI * 0.5 if int((poses[k] as Array)[OUVERT]) == 1 else 0.0
	if anime:
		g.create_tween().tween_property(g, "rotation:y", voulu, 0.35)
	else:
		g.rotation.y = voulu


# Instant du jeu (s, UTC).
func _maintenant() -> float:
	return float(_monde.get_node("Temps").maintenant())


## Objets à sauvegarder.
func pour_sauvegarde() -> Array:
	return poses.duplicate(true)


## Objets relus de la sauvegarde (dessinés à l'image suivante).
func reprendre(a: Array) -> void:
	for n: Node3D in _noeuds:
		if n != null:
			n.queue_free()
	_noeuds.clear()
	_gonds.clear()
	poses = []
	for e: Variant in a:
		if e is Array and (e as Array).size() == 8:
			poses.append((e as Array).duplicate())


# Commande « poses ».
func _cmd_poses(m: PackedStringArray) -> String:
	if m.size() == 2 and m[0] == "poser":
		return poser_essai(m[1])
	if m.size() == 1 and m[0] == "oublier":
		reprendre([])
		return "Objets posés retirés."
	var p := _joueur.global_position
	var lignes: Array[String] = []
	for e: Array in poses:
		var q := GEO.xz(float(e[LAT]), float(e[LON]))
		lignes.append("%s à %.0f m (solidité %d)" % [str(e[TYPE]), Vector2(q.x - p.x, q.y - p.z).length(), roundi(float(e[SOLIDITE]))])
	return "%d objets posés : %s" % [poses.size(), "; ".join(lignes) if not lignes.is_empty() else "aucun"]
