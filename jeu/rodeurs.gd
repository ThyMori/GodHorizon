# Rôdeurs (1.70.0) : le danger de la nuit (demande de Thierry : zombies ou monstres à la tombée de la nuit,
# façon Minecraft / 7 Days to Die ; style sobre, pas de gore). Choix de départ : des silhouettes sombres, aux
# yeux pâles, qui apparaissent seulement quand il fait nuit (soleil couché ; la pleine lune en laisse moins).
# Le type de menace est une simple table (TYPES) : changer la table change la menace, pas le code.
#
# - Apparition : la nuit seulement, sur un anneau autour du personnage (SPAWN_MIN à profil « rodeurs »), hors
#   de l'eau, hors des toits, pas près d'un feu allumé. Nombre voulu = MAX × obscurité × densité du lieu :
#   plus nombreux sans lune, moins près d'un camp entretenu, plus loin de tout camp.
# - Comportement : ils rôdent en dérivant vers le personnage, le repèrent à une portée qui dépend de son allure
#   (discrétion : moitié, sprint : une fois et demie ; sous un toit : très peu), puis le poursuivent un peu
#   moins vite qu'un sprint. Ils ne passent pas les murs (rayon contre la couche 1) et contournent en longeant.
# - Dégâts : un coup toutes les 1,5 s au contact, qui ronge la santé commune (jeu/sante.gd `blesser`) et réveille.
# - Fuite : un feu allumé repousse tous les rôdeurs (FEU_RAYON), une torche allumée les plus craintifs
#   (TORCHE_RAYON, 3 sur 4) ; à l'aube ils se dissipent.
# Rien n'est sauvegardé : à chaque lancement la nuit est neuve. Aucune lecture de fichier ni gros calcul.
extends Node3D

const GEO := preload("res://noyau/geo.gd")                # mètres ↔ latitude / longitude
const SOLEIL := preload("res://noyau/soleil.gd")          # hauteur du soleil et de la Lune
const ASTRO := preload("res://noyau/astro.gd")            # phase de la Lune
const CHARTE := preload("res://interface/charte.gd")      # couleurs du corps et des yeux
const PROFIL := preload("res://noyau/profil.gd")          # distance d'apparition (profil « rodeurs »)

## Les types de menace (un seul pour l'instant). vitesse_rode / vitesse_chasse : m/s ; detection : portée (m) de base ;
## flair : distance (m) à laquelle ils sentent quoi qu'on fasse ; degats : part de santé par coup ; hauteur : m.
const TYPES := {
	"rodeur": {"nom": "rôdeur", "vitesse_rode": 1.0, "vitesse_chasse": 3.6, "detection": 26.0, "flair": 7.0,
		"degats": 0.05, "hauteur": 1.75, "rayon": 0.3, "casse": 6.0},
}
## Rôdeurs voulus au plus (nuit noire, sans lune, loin de tout camp).
const MAX_NUIT := 4
## Distance minimale d'apparition (m) ; le maximum est profil « rodeurs ».
const SPAWN_MIN := 32.0
## Au-delà de cette part de la distance d'apparition maximale, un rôdeur est oublié.
const OUBLI := 1.7
## Secondes entre deux tentatives d'apparition.
const ENTRE_APPARITIONS := 2.5
## Obscurité (0 à 1) en dessous de laquelle ils se dissipent (aube) et au-dessus de laquelle ils apparaissent.
const OBSCURITE_FIN := 0.12
const OBSCURITE_DEBUT := 0.35
## Rayons (m) autour d'un feu allumé et d'une torche allumée où ils n'entrent pas.
const FEU_RAYON := 15.0
const TORCHE_RAYON := 6.5
## Part des rôdeurs que la torche effraie (les autres, « audacieux », l'ignorent).
const PART_CRAINTIFS := 0.75
## Contact : distance (m) du coup, secondes entre deux coups.
const PORTEE_COUP := 1.6
const ENTRE_COUPS := 1.8
## Camp entretenu : rayon (m) où ils sont rares, usure au-dessous de laquelle le camp compte comme sûr.
const CAMP_RAYON := 150.0
const CAMP_SUR := 0.5
## Plus loin que ça (m) d'un camp : un peu plus de monde.
const LOIN_DU_CAMP := 600.0

## Vrai : le danger de la nuit est en marche (commande « rodeurs non »).
var actif := true
## Obscurité actuelle, de 0 (jour) à 1 (nuit noire), lissée (calculée toutes les 0,5 s).
var obscurite := 0.0
## Obscurité forcée par la commande d'essai (-1 : pas de forçage).
var forcee := -1.0
## Rôdeurs en vie : dictionnaires {n: nœud, type, etat, cap, tourne, vu, coup, craintif, age}.
var liste: Array = []

var _monde: Node                                          # le nœud Monde
var _joueur: CharacterBody3D                              # le personnage
var _ciel: Node                                           # le ciel (directions du soleil et de la Lune)
var _attente_ciel := 0.0                                  # secondes avant le prochain calcul de l'obscurité
var _attente_spawn := 3.0                                 # secondes avant la prochaine tentative d'apparition
var _attente_rayons := 0.0                                # tournant : un rayon par rôdeur et par image
var _origine := Vector2.INF                               # origine du monde au dernier passage (téléportation)
var _rng := RandomNumberGenerator.new()
var _grace := 0.0                                         # secondes sans apparition (après une mort)
var _corps: Mesh                                          # forme commune (corps)
var _tete: Mesh                                           # forme commune (tête)
var _oeil: Mesh                                           # forme commune (œil)
var _m_corps: StandardMaterial3D
var _m_oeil: StandardMaterial3D


func _ready() -> void:
	_monde = get_parent()
	_joueur = _monde.get_node("Joueur")
	_ciel = _monde.get_node("Ciel")
	_rng.randomize()
	var capsule := CapsuleMesh.new()                      # greybox : une capsule, une tête, deux yeux
	capsule.radius = 0.3
	capsule.height = 1.5
	capsule.radial_segments = 8
	capsule.rings = 2
	_corps = capsule
	var sphere := SphereMesh.new()
	sphere.radius = 0.2
	sphere.height = 0.4
	sphere.radial_segments = 8
	sphere.rings = 4
	_tete = sphere
	var boite := BoxMesh.new()
	boite.size = Vector3(0.07, 0.035, 0.03)
	_oeil = boite
	_m_corps = StandardMaterial3D.new()
	_m_corps.albedo_color = CHARTE.RODEUR_CORPS
	_m_corps.roughness = 1.0
	_m_oeil = StandardMaterial3D.new()
	_m_oeil.albedo_color = CHARTE.RODEUR_YEUX
	_m_oeil.emission_enabled = true
	_m_oeil.emission = CHARTE.RODEUR_YEUX
	_m_oeil.emission_energy_multiplier = 1.6
	_monde.get_node("Interface/Console").ajouter("rodeurs",
		"rodeurs : état du danger de la nuit ; rodeurs non|oui : le couper / le remettre ; rodeurs <n> : en fait venir n près de toi (essai) ; rodeurs nuit <0-1|auto> : forcer l'obscurité ; rodeurs oublier : les retire", _cmd_rodeurs)


# ---------- logique pure ----------

## Obscurité de 0 (plein jour) à 1 (nuit noire) d'après la hauteur du soleil (°) et la lumière de la Lune (0 à 1).
static func obscurite_de(hauteur_soleil: float, clair_lune: float) -> float:
	var nuit := 1.0 - smoothstep(-6.0, 2.0, hauteur_soleil)   # même courbe que monde/ciel.gd
	return clampf(nuit * (1.0 - 0.5 * clampf(clair_lune, 0.0, 1.0)), 0.0, 1.0)


## Nombre de rôdeurs voulus : MAX × obscurité × densité, rien à l'aube (sous OBSCURITE_DEBUT).
static func nombre_voulu(obsc: float, densite: float) -> int:
	if obsc < OBSCURITE_DEBUT:
		return 0
	return roundi(float(MAX_NUIT) * obsc * densite)


## Densité du lieu : 1 par défaut, ×0,35 près d'un camp entretenu, ×1,3 loin de tout camp.
## « distance_camp » : distance (m) au camp le plus proche (INF : aucun) ; « usure » : usure de ce camp (0 à 1).
static func densite(distance_camp: float, usure: float) -> float:
	if distance_camp < CAMP_RAYON and usure < CAMP_SUR:
		return 0.35
	if distance_camp > LOIN_DU_CAMP:
		return 1.3
	return 1.0


## Portée (m) à laquelle un rôdeur repère le personnage : base, divisée par 2 en discrétion, ×1,5 au sprint,
## ×0,15 sous un toit, et un peu plus quand la Lune éclaire (la Lune les aide à te voir).
static func portee_detection(base: float, allure: String, abrite: bool, clair_lune: float) -> float:
	var p := base
	if allure == "discrétion":
		p *= 0.5
	elif allure == "sprint":
		p *= 1.5
	if abrite:
		p *= 0.15
	return p * (1.0 + 0.3 * clampf(clair_lune, 0.0, 1.0))   # la Lune les aide à te voir


## Vrai si ce rôdeur est repoussé : par un feu allumé à « d_feu » m de lui, par la torche à « d_torche » m de lui
## (s'il est craintif).
static func repousse(d_feu: float, d_torche: float, craintif: bool) -> bool:
	return d_feu < FEU_RAYON or (craintif and d_torche < TORCHE_RAYON)


## Direction (angle, rad) vers laquelle tourner quand le chemin est barré : on longe l'obstacle du côté « tourne »
## (+1 ou -1), de plus en plus ouvert à chaque essai (0, 1, 2).
static func cap_contourne(cap: float, tourne: float, essai: int) -> float:
	return cap + tourne * deg_to_rad([45.0, 90.0, 135.0][clampi(essai, 0, 2)])


# ---------- boucle ----------

func _process(delta: float) -> void:
	if GEO.origine != _origine:                           # téléportation : tout est périmé
		_origine = GEO.origine
		oublier_tous()
	_attente_ciel -= delta
	if _attente_ciel <= 0.0:
		_attente_ciel = 0.5
		_calculer_obscurite()
	if not actif or _joueur.gele:
		return
	_grace = maxf(0.0, _grace - delta)
	_attente_spawn -= delta
	if _attente_spawn <= 0.0:
		_attente_spawn = ENTRE_APPARITIONS
		_peupler()
	_agir(delta)


# Obscurité d'après le ciel (soleil + Lune), ou la valeur forcée.
func _calculer_obscurite() -> void:
	if forcee >= 0.0:
		obscurite = forcee
		return
	var vers_soleil: Vector3 = _ciel.get("vers_soleil")
	var vers_lune: Vector3 = _ciel.get("vers_lune")
	var clair := ASTRO.part_eclairee(vers_lune, vers_soleil) * smoothstep(-1.0, 6.0, SOLEIL.hauteur(vers_lune))
	obscurite = obscurite_de(SOLEIL.hauteur(vers_soleil), clair)


# Clair de lune actuel (0 à 1) pour la portée de détection.
func _clair_lune() -> float:
	var vers_soleil: Vector3 = _ciel.get("vers_soleil")
	var vers_lune: Vector3 = _ciel.get("vers_lune")
	return ASTRO.part_eclairee(vers_lune, vers_soleil) * smoothstep(-1.0, 6.0, SOLEIL.hauteur(vers_lune))


# Densité du lieu d'après le camp le plus proche (jeu/camps.gd).
func _densite_ici() -> float:
	var camps := _monde.get_node_or_null("Camps")
	if camps == null:
		return 1.0
	var p := _joueur.global_position
	var k := int(camps.call("camp_proche", p, 1.0e6))
	if k < 0:
		return densite(INF, 1.0)
	var c: Array = camps.get("camps")[k]
	var q := GEO.xz(float(c[0]), float(c[1]))
	return densite(Vector2(q.x - p.x, q.y - p.z).length(), float(camps.call("usure_de", k)))


# Fait venir des rôdeurs (la nuit) ou les dissipe (à l'aube) pour approcher le nombre voulu.
func _peupler() -> void:
	if obscurite < OBSCURITE_FIN:
		for e: Dictionary in liste:
			e["etat"] = "fuit"                            # à l'aube : ils s'éloignent puis disparaissent
		return
	if _grace > 0.0 or _joueur.vol or _joueur.nage:
		return
	var voulu := nombre_voulu(obscurite, _densite_ici())
	var vivants := 0
	for e: Dictionary in liste:
		if str(e["etat"]) != "fuit":
			vivants += 1
	if vivants < voulu:
		apparaitre()


## Fait apparaître un rôdeur sur l'anneau autour du personnage ; rend vrai si un endroit convenait.
func apparaitre(proche := false) -> bool:
	var p := _joueur.global_position
	var maxi := PROFIL.valeur("rodeurs")
	for essai in 16:
		var angle := _rng.randf() * TAU
		var d := _rng.randf_range(SPAWN_MIN * (0.5 if proche else 1.0), SPAWN_MIN * 0.7 if proche else maxi)
		var x := p.x + cos(angle) * d
		var z := p.z + sin(angle) * d
		var y := float(_monde.get_node("Sol").altitude.hauteur(x, z))
		if y < 0.4 or absf(y - p.y) > 25.0:
			continue                                      # dans l'eau, ou un autre étage du relief
		if _sous_un_toit(Vector3(x, y, z)) or float(_monde.get_node("Feux").call("distance_feu", Vector3(x, y, z))) < FEU_RAYON * 2.0:
			continue
		_creer("rodeur", Vector3(x, y, z))
		return true
	return false


# Vrai s'il y a un toit (ou un arbre) au-dessus de ce point (rayon vers le haut, couche 1).
func _sous_un_toit(pt: Vector3) -> bool:
	var q := PhysicsRayQueryParameters3D.create(pt + Vector3(0.0, 0.5, 0.0), pt + Vector3(0.0, 9.0, 0.0), 1)
	return not get_world_3d().direct_space_state.intersect_ray(q).is_empty()


# Crée le rôdeur (nœud + données).
func _creer(type: String, pos: Vector3) -> void:
	var t: Dictionary = TYPES[type]
	var n := Node3D.new()
	var corps := MeshInstance3D.new()
	corps.mesh = _corps
	corps.material_override = _m_corps
	corps.position = Vector3(0.0, 0.85, 0.0)
	corps.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	n.add_child(corps)
	var tete := MeshInstance3D.new()
	tete.mesh = _tete
	tete.material_override = _m_corps
	tete.position = Vector3(0.0, float(t["hauteur"]) - 0.2, 0.0)
	tete.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	n.add_child(tete)
	for cote: float in [-1.0, 1.0]:                       # yeux pâles, sur la face avant (-z local)
		var oeil := MeshInstance3D.new()
		oeil.mesh = _oeil
		oeil.material_override = _m_oeil
		oeil.position = Vector3(cote * 0.085, float(t["hauteur"]) - 0.17, -0.18)
		oeil.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		n.add_child(oeil)
	n.position = pos
	add_child(n)
	liste.append({"n": n, "type": type, "etat": "rode", "cap": _rng.randf() * TAU, "tourne": 1.0 if _rng.randf() < 0.5 else -1.0,
		"vu": 0.0, "coup": 0.0, "craintif": _rng.randf() < PART_CRAINTIFS, "age": 0.0, "bloque": 0.0, "essai": 0})


## Retire tous les rôdeurs.
func oublier_tous() -> void:
	for e: Dictionary in liste:
		(e["n"] as Node3D).queue_free()
	liste.clear()


## Après une mort : les rôdeurs proches disparaissent et l'on a 60 s de répit.
func apres_mort() -> void:
	oublier_tous()
	_grace = 60.0


# Fait agir chaque rôdeur : détection, poursuite, fuite, contact.
func _agir(delta: float) -> void:
	var feux := _monde.get_node("Feux")
	var torche := _monde.get_node_or_null("Torche")
	var torche_allumee := torche != null and bool(torche.call("allumee"))
	var joueur := _joueur.global_position
	var abrite := bool(_monde.get_node("Precipitations").get("abrite"))
	var clair := _clair_lune()
	var maxi := PROFIL.valeur("rodeurs")
	var sol := _monde.get_node("Sol")
	for i in range(liste.size() - 1, -1, -1):
		if i >= liste.size():
			continue                                      # la liste a rétréci (mort du personnage : tous retirés)
		var e: Dictionary = liste[i]
		var n: Node3D = e["n"]
		var t: Dictionary = TYPES[str(e["type"])]
		var pos := n.position
		var vers := Vector2(joueur.x - pos.x, joueur.z - pos.z)
		var dist := vers.length()
		e["age"] = float(e["age"]) + delta
		if dist > maxi * OUBLI or (str(e["etat"]) == "fuit" and float(e["age"]) > 0.0 and dist > maxi * 0.9):
			n.queue_free()
			liste.remove_at(i)
			continue
		var d_feu := float(feux.call("distance_feu", pos))
		var d_torche := dist if torche_allumee else INF
		var cap := float(e["cap"])
		var vitesse := float(t["vitesse_rode"])
		var etat := str(e["etat"])
		var peur := repousse(d_feu, d_torche, bool(e["craintif"]))
		if etat != "fuit":
			if peur:
				etat = "recule"
			elif etat == "recule":
				etat = "rode"
			var portee := portee_detection(float(t["detection"]), str(_joueur.allure), abrite, clair)
			var vu := dist < portee or dist < float(t["flair"]) * (0.3 if abrite else 1.0)
			if vu and etat != "recule":
				etat = "chasse"
				e["vu"] = 0.0
			elif etat == "chasse":
				e["vu"] = float(e["vu"]) + delta
				if float(e["vu"]) > 6.0 and dist > portee * 1.5:
					etat = "rode"                         # il a perdu la trace
		e["etat"] = etat
		match etat:
			"chasse":
				cap = atan2(vers.x, vers.y)               # (angle autour de y : 0 vers +z)
				vitesse = float(t["vitesse_chasse"])
			"recule", "fuit":
				cap = atan2(-vers.x, -vers.y)
				vitesse = float(t["vitesse_chasse"]) * 0.8
			_:
				var droit := atan2(vers.x, vers.y)        # rôde en dérivant vers le personnage
				cap = lerp_angle(cap, droit + sin(float(e["age"]) * 0.4 + float(i)) * 1.0, minf(1.0, delta * 0.8))
		# Obstacle : un rayon devant lui à hauteur de poitrine, un rôdeur par image.
		var devant := Vector3(sin(cap), 0.0, cos(cap))
		var libre := true
		if i == int(_attente_rayons) % maxi(1, liste.size()) or float(e["bloque"]) > 0.0:
			var depart := pos + Vector3(0.0, 1.0, 0.0)
			var rq := PhysicsRayQueryParameters3D.create(depart, depart + devant * 1.4, 1)
			rq.exclude = [_joueur.get_rid()]               # le corps du personnage n'est pas un mur
			libre = get_world_3d().direct_space_state.intersect_ray(rq).is_empty()
			if not libre:
				e["bloque"] = 0.5
				e["essai"] = mini(2, int(e["essai"]) + 1)
				cap = cap_contourne(cap, float(e["tourne"]), int(e["essai"]) - 1)
			else:
				e["essai"] = 0
				e["bloque"] = maxf(0.0, float(e["bloque"]) - delta)
		e["cap"] = cap
		if etat == "chasse" and dist < PORTEE_COUP:
			vitesse = 0.0
			e["coup"] = float(e["coup"]) - delta
			if float(e["coup"]) <= 0.0 and absf(pos.y - joueur.y) < 2.2 and _atteignable(pos, joueur):
				e["coup"] = ENTRE_COUPS
				_frapper(float(t["degats"]), str(t["nom"]))
				if liste.is_empty():
					return                                # coup fatal : les rôdeurs ont été retirés, on s'arrête là
		elif etat == "chasse" and float(e["bloque"]) > 0.0:
			var bar := _monde.get_node_or_null("Barricades")   # (1.72.0) coincé contre un panneau : il s'acharne dessus
			if bar != null:
				bar.call("frapper_pres", pos + devant * 1.1, float(t["casse"]) * delta)
			var poses := _monde.get_node_or_null("Poses")   # (1.76.0) une porte ou un volet posés (jeu/poses.gd) : il les cogne aussi
			if poses != null:
				poses.call("frapper_pres", pos + devant * 1.1, float(t["casse"]) * delta)
		if vitesse > 0.0 and (libre or float(e["bloque"]) > 0.0):
			devant = Vector3(sin(cap), 0.0, cos(cap))
			pos.x += devant.x * vitesse * delta
			pos.z += devant.z * vitesse * delta
		pos.y = float(sol.altitude.hauteur(pos.x, pos.z))
		n.position = pos
		n.rotation.y = lerp_angle(n.rotation.y, cap + PI, minf(1.0, delta * 8.0))   # les yeux sont à -z : face au cap
	_attente_rayons += 1.0


# Vrai si rien (mur, porte condamnée) ne sépare le rôdeur du personnage (rayon de poitrine à poitrine).
func _atteignable(de: Vector3, a: Vector3) -> bool:
	var rq := PhysicsRayQueryParameters3D.create(de + Vector3(0.0, 1.1, 0.0), a + Vector3(0.0, 1.1, 0.0), 1)
	rq.exclude = [_joueur.get_rid()]                      # le corps du personnage n'est pas un mur
	return get_world_3d().direct_space_state.intersect_ray(rq).is_empty()


# Un coup : la santé baisse, le sommeil est rompu.
func _frapper(degats: float, nom: String) -> void:
	var sommeil := _monde.get_node_or_null("Sommeil")
	if sommeil != null and bool(sommeil.get("couche")):
		sommeil.call("lever")
	var sante := _monde.get_node_or_null("Sante")
	if sante != null:
		sante.call("blesser", degats, "rodeur")
	_monde.avertir("Un %s t'attaque !" % nom, 2.0)


# Texte de l'état pour la console.
func texte() -> String:
	var pos := _joueur.global_position
	var plus_proche := INF
	var etats := {}
	for e: Dictionary in liste:
		var q := (e["n"] as Node3D).position
		plus_proche = minf(plus_proche, Vector2(q.x - pos.x, q.z - pos.z).length())
		etats[e["etat"]] = int(etats.get(e["etat"], 0)) + 1
	return "Rôdeurs %s : obscurité %d %%%s, densité ici %.2f, voulus %d, présents %d %s%s ; apparition de %.0f à %.0f m%s" % [
		"actifs" if actif else "COUPÉS", roundi(obscurite * 100.0), " (forcée)" if forcee >= 0.0 else "",
		_densite_ici(), nombre_voulu(obscurite, _densite_ici()), liste.size(), str(etats),
		"" if liste.is_empty() else ", le plus proche à %.0f m" % plus_proche, SPAWN_MIN, PROFIL.valeur("rodeurs"),
		", répit %d s" % roundi(_grace) if _grace > 0.0 else ""]


# Commande « rodeurs ».
func _cmd_rodeurs(m: PackedStringArray) -> String:
	if m.size() == 1 and m[0] == "non":
		actif = false
		oublier_tous()
		return "Danger de la nuit coupé."
	if m.size() == 1 and m[0] == "oui":
		actif = true
		return "Danger de la nuit remis."
	if m.size() == 1 and m[0] == "oublier":
		oublier_tous()
		return "Rôdeurs retirés."
	if m.size() == 1 and m[0].is_valid_int():
		var fait := 0
		for k in m[0].to_int():
			if apparaitre(true):
				fait += 1
		return "%d rôdeurs apparus près de toi." % fait
	if m.size() == 2 and m[0] == "nuit":
		forcee = -1.0 if m[1] == "auto" else clampf(m[1].replace(",", ".").to_float(), 0.0, 1.0)
		_calculer_obscurite()
	return texte()
