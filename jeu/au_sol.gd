# Objets au sol (1.90.0, demande de Thierry : « on doit pouvoir lâcher des choses de l'inventaire au sol »).
# « Lâcher » (un) ou « Lâcher tout » dans le sac pose l'objet devant les pieds du personnage, sous la forme d'une petite
# boîte de la couleur de son icône. E tout près le ramasse (toute la pile). Des piles du même objet à moins de 0,5 m
# se fondent en une. Une pile n'a pas de durée de vie (les denrées ne pourrissent pas dans ce jeu : voir jeu/sac.gd).
# Pas dans l'eau ni en vol ; la gourde, la torche entamée et les habits portés ne se lâchent pas. Sauvegarde :
# [monde] au_sol. E est lu ici avant les autres systèmes (_input) : ramasser ce qu'on a posé passe d'abord.
extends Node3D

const GEO := preload("res://noyau/geo.gd")                # mètres ↔ latitude / longitude
const ICONES := preload("res://interface/icones.gd")      # couleur de l'objet
const SAC := preload("res://jeu/sac.gd")                  # noms des objets

## Distance (m, à plat) où E ramasse une pile.
const PORTEE := 1.6
## Distance (m) devant le personnage où l'objet est posé.
const DEVANT := 0.7
## Deux piles du même objet plus proches que ça (m) n'en font qu'une.
const FUSION := 0.5
## Nombre de piles gardées au plus (les plus anciennes disparaissent).
const MAX_PILES := 300

## Piles au sol : [objet, nombre, latitude, longitude, altitude (m)].
var piles: Array = []
## Texte de l'indice à l'écran (vide : rien à ramasser).
var indice := ""

var _monde: Node                                          # le nœud Monde
var _joueur: CharacterBody3D                              # le personnage
var _dessins: Array[MeshInstance3D] = []                  # une boîte par pile (même ordre que piles)
var _origine_vue := Vector2.INF                           # origine du monde lors du dernier placement
var _proche := -1                                         # pile à portée (-1 : aucune)
var _matieres := {}                                       # couleur → matière


func _ready() -> void:
	_monde = get_parent()
	_joueur = _monde.get_node("Joueur")
	_monde.get_node("Interface/Console").ajouter("sol",
		"sol : objets posés à terre près de toi ; sol oublier : tout est effacé", _cmd)


## Logique pure : vrai si cet objet peut se lâcher.
static func lachable(objet: String) -> bool:
	return objet != "gourde" and objet != "torche_entamee" and SAC.OBJETS.has(objet)


## Lâche `n` exemplaires de l'objet du sac devant le personnage ; rend le message.
func lacher(objet: String, n: int) -> String:
	var sac := _monde.get_node("Sac")
	if not lachable(objet):
		return "Ça ne se lâche pas."
	if _joueur.nage or _joueur.vol or _joueur.endormi:
		return "Pas dans l'eau, en l'air ni couché."
	n = mini(n, int(sac.contenu.get(objet, 0)))
	if n <= 0 or not bool(sac.retirer(objet, n)):
		return "Tu n'as pas ça dans ton sac."
	var avant := -_joueur.global_transform.basis.z
	avant.y = 0.0
	var p := _joueur.global_position + avant.normalized() * DEVANT
	var ll := GEO.lat_lon(p.x, p.z)
	var fondu := false
	for pile: Array in piles:                             # une pile du même objet tout près : on y ajoute
		if str(pile[0]) == objet and absf(float(pile[4]) - _joueur.global_position.y) < 1.0:
			var q := GEO.xz(float(pile[2]), float(pile[3]))
			if Vector2(q.x - p.x, q.y - p.z).length() < FUSION:
				pile[1] = int(pile[1]) + n
				fondu = true
				break
	if not fondu:
		piles.append([objet, n, ll.x, ll.y, _joueur.global_position.y])
		if piles.size() > MAX_PILES:
			piles.remove_at(0)
	_origine_vue = Vector2.INF                            # dessins à refaire
	var sons := _monde.get_node_or_null("Sons")
	if sons != null:
		sons.call("jouer", "fouille")
	return "Tu poses %d × %s par terre." % [n, str(SAC.OBJETS[objet]["nom"]).to_lower()]


func _process(_delta: float) -> void:
	if GEO.origine != _origine_vue or _dessins.size() != piles.size():
		_refaire()
	_proche = -1
	indice = ""
	if _joueur.gele or _joueur.vol or _joueur.nage or not _joueur.commandes_actives or _joueur.endormi:
		return
	var p := _joueur.global_position
	var meilleur := PORTEE
	for k: int in piles.size():
		var q := _dessins[k].position
		var d := Vector2(q.x - p.x, q.z - p.z).length()
		if d < meilleur and absf(q.y - p.y) < 2.0:
			meilleur = d
			_proche = k
	if _proche >= 0:
		var pile: Array = piles[_proche]
		indice = "E : ramasser %d × %s" % [int(pile[1]), str(SAC.OBJETS[str(pile[0])]["nom"]).to_lower()]


func _input(event: InputEvent) -> void:
	if _proche < 0 or not event.is_action_pressed("activer") or event.is_echo() or not _joueur.commandes_actives:
		return
	_monde.avertir(ramasser(_proche), 2.0)
	get_viewport().set_input_as_handled()


## Ramasse la pile k (autant que la place le permet) ; rend le message.
func ramasser(k: int) -> String:
	var pile: Array = piles[k]
	var objet := str(pile[0])
	var n := int(pile[1])
	var mis := int(_monde.get_node("Sac").ajouter(objet, n))
	if mis <= 0:
		return "Ton sac est plein."
	if mis >= n:
		piles.remove_at(k)
	else:
		pile[1] = n - mis
	_origine_vue = Vector2.INF
	return "Tu ramasses %d × %s.%s" % [mis, str(SAC.OBJETS[objet]["nom"]).to_lower(), " Le reste demeure à terre." if mis < n else ""]


# Refait une boîte par pile, placée d'après l'origine actuelle du monde.
func _refaire() -> void:
	for d: MeshInstance3D in _dessins:
		d.queue_free()
	_dessins.clear()
	for pile: Array in piles:
		var b := MeshInstance3D.new()
		var forme := BoxMesh.new()
		var grandeur := clampf(0.14 + 0.03 * sqrt(float(int(pile[1]))), 0.14, 0.4)
		forme.size = Vector3(grandeur * 1.3, grandeur, grandeur)
		var ic: Array = ICONES.icone_de(str(pile[0]))
		var couleur: Color = ic[1] if ic.size() >= 2 else Color(0.6, 0.6, 0.6)
		forme.material = _matiere(couleur)
		b.mesh = forme
		var xz := GEO.xz(float(pile[2]), float(pile[3]))
		b.position = Vector3(xz.x, float(pile[4]) + grandeur * 0.5, xz.y)
		add_child(b)
		_dessins.append(b)
	_origine_vue = GEO.origine


# Matière unie de cette couleur (gardée pour la réutiliser).
func _matiere(c: Color) -> StandardMaterial3D:
	var cle := c.to_html()
	if not _matieres.has(cle):
		var m := StandardMaterial3D.new()
		m.albedo_color = c
		m.roughness = 0.9
		_matieres[cle] = m
	return _matieres[cle]


## Piles à sauvegarder.
func pour_sauvegarde() -> Array:
	return piles.duplicate(true)


## Piles relues à la sauvegarde.
func reprendre(a: Array) -> void:
	piles = []
	for s: Variant in a:
		if s is Array and (s as Array).size() == 5 and SAC.OBJETS.has(str((s as Array)[0])):
			piles.append(s)
	_origine_vue = Vector2.INF


# Commande « sol ».
func _cmd(m: PackedStringArray) -> String:
	if m.size() == 1 and m[0] == "oublier":
		piles = []
		_origine_vue = Vector2.INF
		return "Tout ce qui traînait est effacé."
	var p := _joueur.global_position
	var lignes: Array[String] = []
	for pile: Array in piles:
		var q := GEO.xz(float(pile[2]), float(pile[3]))
		var d := Vector2(q.x - p.x, q.y - p.z).length()
		if d < 30.0:
			lignes.append("%d × %s à %d m" % [int(pile[1]), str(pile[0]), roundi(d)])
	return "%d pile(s) au total ; près de toi :\n%s" % [piles.size(), "\n".join(lignes) if not lignes.is_empty() else "aucune"]
