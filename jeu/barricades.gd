# Barricades (1.72.0) : se barricader pour la nuit (demande de Thierry). Un panneau de planches (ou de tôle) posé
# dans une ouverture : porte d'un bâtiment, fenêtre, brèche d'une ruine, ou n'importe où devant soi.
# - Près d'une porte (à moins de PORTE_PRES m) le panneau se cale sur l'embrasure (largeur et hauteur de la porte,
#   monde/plan_interieur.gd) ; ailleurs il est posé devant le personnage, en travers de son regard : on
#   l'aligne soi-même sur une fenêtre ou une brèche (panneau LARGEUR × HAUTEUR).
# - Il a une collision (couche 1, comme les murs) : ni toi ni les rôdeurs ne passent. Les rôdeurs coincés contre lui
#   l'abîment (`frapper_pres`, jeu/rodeurs.gd) : points de vie selon le matériau (MATERIAUX), il s'assombrit en
#   s'abîmant et cède à zéro. Les planches tiennent des jours dehors, la tôle bien plus longtemps.
# - E près d'un panneau abîmé le renforce (1 branche, +RENFORT points) ; panneau intact : E le défait (récupère
#   des branches) : on ne reste jamais enfermé. Maj + E défait un panneau abîmé.
# Gardés dans la sauvegarde ([monde] barricades). Pas de porte à battants : la porte reste un trou (plus tard).
extends Node3D

const GEO := preload("res://noyau/geo.gd")                # mètres ↔ latitude / longitude
const CHARTE := preload("res://interface/charte.gd")      # couleurs des planches et de la tôle

## Matériaux : points de vie, durée (jours réels) avant pourrissement ou rouille, couleur.
const MATERIAUX := {
	"planches": {"nom": "barricade de planches", "pv": 150.0, "jours": 10.0, "couleur": CHARTE.ABRI_BOIS},
	"tole": {"nom": "barricade de tôle", "pv": 400.0, "jours": 40.0, "couleur": CHARTE.BARRICADE_TOLE},
}
## Taille d'un panneau posé librement (m) et épaisseur.
const LARGEUR := 1.8
const HAUTEUR := 2.1
const EPAISSEUR := 0.14
## Distance (m) devant le personnage d'un panneau posé librement.
const DEVANT := 1.4
## Distance (m) du milieu d'une porte en deçà de laquelle le panneau se cale sur elle.
const PORTE_PRES := 3.2
## Distance minimale (m) entre le personnage et le milieu du panneau posé (sinon il serait coincé dedans).
const ECART_MIN := 0.95
## Portée (m) de E sur un panneau.
const PORTEE := 2.4
## Points de vie rendus par un renfort (une branche) ; branches rendues en défaisant.
const RENFORT := 45.0
const BRANCHES_RENDUES := 3
## En dessous de cette part de points de vie, E renforce ; au-dessus : E défait.
const PART_ABIME := 0.9

## Panneaux : [type, latitude, longitude, altitude du bas (m), angle (rad, axe du panneau), instant de pose (s),
## points de vie, largeur (m), hauteur (m)].
var posees: Array = []
## Texte de l'indice à l'écran (« E : renforcer… », vide : rien à faire).
var indice := ""

var _monde: Node                                          # le nœud Monde
var _joueur: CharacterBody3D                              # le personnage
var _noeuds: Array[Node3D] = []                           # dessin et collision de chaque panneau (même ordre)
var _matieres: Array = []                                 # matière (teintée selon l'état) de chaque panneau
var _origine := Vector2.INF                               # origine du monde au dernier placement (téléportation)
var _revue := 0.0                                         # secondes avant la prochaine revue (âge, indice)


func _ready() -> void:
	_monde = get_parent()
	_joueur = _monde.get_node("Joueur")
	_monde.get_node("Interface/Console").ajouter("barricade",
		"barricade : panneaux posés ; barricade poser <planches|tole> : en pose un devant toi (ou sur la porte) sans matériaux (essai) ; barricade casser <pv> : abîme le plus proche ; barricade oublier", _cmd_barricade)


# ---------- logique pure ----------

## Points de vie maximaux d'un matériau.
static func pv_max(type: String) -> float:
	return float((MATERIAUX[type] as Dictionary)["pv"])


## Vrai si un panneau posé à « debut » tient encore à cet instant (pourriture ou rouille).
static func debout(type: String, debut: float, instant: float) -> bool:
	return instant - debut < float((MATERIAUX[type] as Dictionary)["jours"]) * 86400.0 and instant >= debut - 60.0


## Teinte (0 neuf, 1 en miettes) d'un panneau d'après sa part de points de vie.
static func degat(pv: float, maxi: float) -> float:
	return clampf(1.0 - pv / maxi, 0.0, 1.0)


## Points de vie après avoir reçu « coup » (jamais en dessous de zéro).
static func apres_coup(pv: float, coup: float) -> float:
	return maxf(0.0, pv - coup)


## Points de vie après un renfort (jamais au-dessus du maximum).
static func apres_renfort(pv: float, maxi: float) -> float:
	return minf(maxi, pv + RENFORT)


# ---------- pose ----------

# Porte la plus proche à moins de PORTE_PRES m : {centre: Vector2, axe: Vector2, largeur, y} ; vide s'il n'y en a pas.
func _porte_proche(pos: Vector3) -> Dictionary:
	var batiments := _monde.get_node_or_null("Batiments")
	if batiments == null:
		return {}
	var meilleur := PORTE_PRES
	var r := {}
	for e: Array in batiments.call("avec_porte_pres", Vector2(pos.x, pos.z), PORTE_PRES + 2.0):
		var d: Dictionary = e[1]
		var bords: PackedVector2Array = d["bords"]
		if bords.size() != 2:
			continue
		var milieu := (bords[0] + bords[1]) * 0.5
		var dist := Vector2(pos.x, pos.z).distance_to(milieu)
		if dist < meilleur and absf(float(d["plancher"]) - pos.y) < 2.0:
			meilleur = dist
			r = {"centre": milieu, "axe": (bords[1] - bords[0]).normalized(), "largeur": bords[0].distance_to(bords[1]) + 0.1, "y": float(d["plancher"])}
	return r


# Où poser : [centre (Vector3, au bas du panneau), angle, largeur, hauteur, sur_une_porte].
func _place() -> Array:
	var pos := _joueur.global_position
	var porte := _porte_proche(pos)
	if not porte.is_empty():
		var c: Vector2 = porte["centre"]
		var axe: Vector2 = porte["axe"]
		return [Vector3(c.x, float(porte["y"]), c.y), atan2(axe.x, axe.y) - PI * 0.5, float(porte["largeur"]), 2.15, true]
	var dir := -_joueur.global_transform.basis.z
	dir.y = 0.0
	dir = dir.normalized()
	var p := pos + dir * DEVANT
	p.y = float(_monde.get_node("Sol").altitude.hauteur(p.x, p.z))
	return [p, atan2(dir.x, dir.z), LARGEUR, HAUTEUR, false]       # l'axe du panneau est en travers du regard


## Message de refus si on ne peut pas poser un panneau ici (vide : on peut).
func peut_poser() -> String:
	if _joueur.nage or _joueur.vol:
		return "Pas de barricade dans l'eau ni en l'air."
	var place := _place()
	var c: Vector3 = place[0]
	if Vector2(_joueur.global_position.x - c.x, _joueur.global_position.z - c.z).length() < ECART_MIN:
		return "Écarte-toi un peu de l'ouverture pour la barricader."
	return ""


## Pose un panneau (sans matériaux) à la bonne place ; rend le message.
func poser(type: String) -> String:
	var place := _place()
	var c: Vector3 = place[0]
	var ll := GEO.lat_lon(c.x, c.z)
	posees.append([type, ll.x, ll.y, c.y, float(place[1]), _maintenant(), pv_max(type), float(place[2]), float(place[3])])
	_noeuds.append(_dessiner(posees.size() - 1))
	_placer(posees.size() - 1)
	var sons := _monde.get_node_or_null("Sons")             # (1.75.0) bruit : coups de marteau
	if sons != null:
		sons.call("jouer", "marteau", 2.0)
	var nom := str((MATERIAUX[type] as Dictionary)["nom"])
	return "Tu poses une %s sur %s (E pour la renforcer ou la défaire)." % [nom, "la porte" if bool(place[4]) else "l'ouverture"]


# ---------- dégâts ----------

## Un rôdeur s'acharne près de ce point : le panneau le plus proche (à moins de sa demi-largeur + 1 m) perd « coup » points.
func frapper_pres(p: Vector3, coup: float) -> void:
	var meilleur := INF
	var k := -1
	for i: int in posees.size():
		var a: Array = posees[i]
		var q := GEO.xz(float(a[1]), float(a[2]))
		var d := Vector2(q.x - p.x, q.y - p.z).length()
		if d < float(a[7]) * 0.5 + 1.0 and d < meilleur and p.y > float(a[3]) - 1.0 and p.y < float(a[3]) + float(a[8]) + 1.0:
			meilleur = d
			k = i
	if k < 0:
		return
	var a: Array = posees[k]
	a[6] = apres_coup(float(a[6]), coup)
	_teinter(k)
	if float(a[6]) <= 0.0:
		_casser(k, true)


# Retire le panneau k ; « message » : prévient le joueur qu'il a cédé.
func _casser(k: int, message: bool) -> void:
	var a: Array = posees[k]
	var q := GEO.xz(float(a[1]), float(a[2]))
	var proche := Vector2(q.x - _joueur.global_position.x, q.y - _joueur.global_position.z).length() < 60.0
	posees.remove_at(k)
	if k < _noeuds.size():
		_noeuds[k].queue_free()
		_noeuds.remove_at(k)
		_matieres.remove_at(k)
	if message and proche:
		_monde.avertir("La barricade a cédé !", 3.0)


# ---------- E : renforcer / défaire ----------

# Panneau à portée de E (devant les yeux) : son numéro, -1 s'il n'y en a pas.
func _proche() -> int:
	var pos := _joueur.global_position
	var meilleur := PORTEE
	var k := -1
	for i: int in posees.size():
		var a: Array = posees[i]
		var q := GEO.xz(float(a[1]), float(a[2]))
		var d := Vector2(q.x - pos.x, q.y - pos.z).length()
		if d < meilleur and pos.y > float(a[3]) - 1.5 and pos.y < float(a[3]) + float(a[8]):
			meilleur = d
			k = i
	return k


# Prépare l'indice.
func _chercher() -> void:
	indice = ""
	if _joueur.gele or _joueur.vol or _joueur.nage or not _joueur.commandes_actives or bool(_monde.get_node("Sommeil").get("couche")):
		return
	var k := _proche()
	if k < 0:
		return
	var a: Array = posees[k]
	var part := float(a[6]) / pv_max(str(a[0]))
	if part >= PART_ABIME:
		indice = "E : défaire la barricade (+%d branches)" % BRANCHES_RENDUES
	elif int((_monde.get_node("Sac").get("contenu") as Dictionary).get("branche", 0)) >= 1:
		indice = "E : renforcer la barricade (%d %%, 1 branche)   Maj + E : la défaire" % roundi(part * 100.0)
	else:
		indice = "Barricade à %d %% (1 branche pour la renforcer)   Maj + E : la défaire" % roundi(part * 100.0)


func _unhandled_input(event: InputEvent) -> void:
	if not event.is_action_pressed("activer") or event.is_echo() or not _joueur.commandes_actives or indice == "":
		return
	var k := _proche()
	if k < 0:
		return
	var maj := (event as InputEventKey).shift_pressed
	var a: Array = posees[k]
	var part := float(a[6]) / pv_max(str(a[0]))
	var sac := _monde.get_node("Sac")
	if maj or part >= PART_ABIME:
		_casser(k, false)                                  # défaire : on récupère des branches (planches seulement)
		var rendu := 0
		if str(a[0]) == "planches":
			rendu = int(sac.call("ajouter", "branche", BRANCHES_RENDUES))
		_monde.avertir("Tu défais la barricade%s." % ("" if rendu == 0 else " (+%d branches)" % rendu), 3.0)
	elif int((sac.get("contenu") as Dictionary).get("branche", 0)) >= 1:
		sac.call("retirer", "branche", 1)
		a[6] = apres_renfort(float(a[6]), pv_max(str(a[0])))
		_teinter(k)
		_monde.avertir("Tu renforces la barricade (%d %%)." % roundi(float(a[6]) / pv_max(str(a[0])) * 100.0), 3.0)
	else:
		return
	indice = ""
	_revue = 0.0
	get_viewport().set_input_as_handled()


# ---------- dessin ----------

# Dessin et collision du panneau k (origine : milieu du bas ; l'axe du panneau est x local, l'épaisseur z).
func _dessiner(k: int) -> Node3D:
	var a: Array = posees[k]
	var type := str(a[0])
	var l := float(a[7])
	var h := float(a[8])
	var n := Node3D.new()
	add_child(n)
	var m := StandardMaterial3D.new()
	m.albedo_color = (MATERIAUX[type] as Dictionary)["couleur"]
	m.roughness = 1.0
	_matieres.append(m)
	if type == "planches":
		var nb := 6                                       # six planches posées en travers, deux liteaux en travers d'elles
		for i in nb:
			_boite(n, Vector3(l, h / nb - 0.05, EPAISSEUR * 0.6), Vector3(0.0, (i + 0.5) * h / nb, 0.0), m)
		for cote: float in [-1.0, 1.0]:
			_boite(n, Vector3(0.1, h, EPAISSEUR), Vector3(cote * (l * 0.5 - 0.15), h * 0.5, 0.0), m)
	else:
		_boite(n, Vector3(l, h, EPAISSEUR * 0.5), Vector3(0.0, h * 0.5, 0.0), m)   # grande tôle
		for i in 5:                                       # nervures verticales
			_boite(n, Vector3(0.06, h, EPAISSEUR), Vector3(-l * 0.4 + i * l * 0.2, h * 0.5, 0.0), m)
	var corps := StaticBody3D.new()                       # collision pleine (couche 1 : murs)
	corps.collision_layer = 1
	corps.collision_mask = 0
	var forme := CollisionShape3D.new()
	var boite := BoxShape3D.new()
	boite.size = Vector3(l, h, EPAISSEUR)
	forme.shape = boite
	forme.position = Vector3(0.0, h * 0.5, 0.0)
	corps.add_child(forme)
	n.add_child(corps)
	return n


static func _boite(parent: Node3D, taille: Vector3, p: Vector3, m: StandardMaterial3D) -> void:
	var mi := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = taille
	mi.mesh = b
	mi.position = p
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)


# Assombrit le panneau k selon son état.
func _teinter(k: int) -> void:
	if k >= _matieres.size():
		return
	var a: Array = posees[k]
	var base: Color = (MATERIAUX[str(a[0])] as Dictionary)["couleur"]
	(_matieres[k] as StandardMaterial3D).albedo_color = base.lerp(CHARTE.BARRICADE_ABIMEE, degat(float(a[6]), pv_max(str(a[0]))) * 0.8)


func _placer(k: int) -> void:
	var a: Array = posees[k]
	var p := GEO.xz(float(a[1]), float(a[2]))
	_noeuds[k].global_transform = Transform3D(Basis(Vector3.UP, float(a[4])), Vector3(p.x, float(a[3]), p.y))
	_teinter(k)


func _process(delta: float) -> void:
	while _noeuds.size() < posees.size():                 # panneaux relus de la sauvegarde
		_noeuds.append(_dessiner(_noeuds.size()))
		_placer(_noeuds.size() - 1)
	if GEO.origine != _origine:                           # téléportation : on replace tout
		_origine = GEO.origine
		for k: int in _noeuds.size():
			_placer(k)
	_revue -= delta
	if _revue > 0.0:
		return
	_revue = 0.5
	var instant := _maintenant()
	for k: int in range(posees.size() - 1, -1, -1):
		if not debout(str((posees[k] as Array)[0]), float((posees[k] as Array)[5]), instant):
			_casser(k, false)                             # pourri ou rouillé
	_chercher()


func _maintenant() -> float:
	return float(_monde.get_node("Temps").maintenant())


## Panneaux à sauvegarder.
func pour_sauvegarde() -> Array:
	return posees.duplicate(true)


## Panneaux relus à la sauvegarde (dessinés à l'image suivante).
func reprendre(a: Array) -> void:
	for n: Node3D in _noeuds:
		n.queue_free()
	_noeuds.clear()
	_matieres.clear()
	posees = []
	for e: Variant in a:
		if e is Array and (e as Array).size() == 9 and MATERIAUX.has(str((e as Array)[0])):
			posees.append((e as Array).duplicate())


# Commande « barricade ».
func _cmd_barricade(m: PackedStringArray) -> String:
	if m.size() == 2 and m[0] == "poser" and MATERIAUX.has(m[1]):
		var refus := peut_poser()
		return refus if refus != "" else poser(m[1])
	if m.size() == 2 and m[0] == "casser" and m[1].is_valid_float():
		var k := _proche()
		if k < 0:
			return "Aucun panneau à portée."
		var a: Array = posees[k]
		a[6] = apres_coup(float(a[6]), m[1].replace(",", ".").to_float())
		_teinter(k)
		if float(a[6]) <= 0.0:
			_casser(k, true)
		return "Panneau abîmé."
	if m.size() == 1 and m[0] == "oublier":
		reprendre([])
		return "Barricades retirées."
	var p := _joueur.global_position
	var lignes: Array[String] = []
	for a: Array in posees:
		var q := GEO.xz(float(a[1]), float(a[2]))
		lignes.append("%s à %.0f m, %d %%" % [str((MATERIAUX[str(a[0])] as Dictionary)["nom"]), Vector2(q.x - p.x, q.y - p.z).length(), roundi(float(a[6]) / pv_max(str(a[0])) * 100.0)])
	return "%d barricades : %s" % [posees.size(), "; ".join(lignes) if not lignes.is_empty() else "aucune"]
