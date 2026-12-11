# (1.53.0) Sacs perdus (choix de Thierry : à la mort, le sac reste sur place).
# Quand le personnage meurt (jeu/sante.gd), tout le contenu du sac (gourde comprise) est posé au sol
# là où il est mort, sous la forme d'un sac (boîte brune), avec un repère personnel « Mon sac » pour
# le retrouver de loin (jeu/reperes.gd). E tout près le reprend : son contenu revient dans le sac
# (autant que la place le permet ; le reste demeure à terre). Les habits portés restent sur le dos.
# E est lu ici AVANT les autres systèmes (_input plutôt que _unhandled_input) : reprendre son sac passe
# avant cueillir, entretenir un feu, boire ou dormir.
extends Node

const GEO := preload("res://noyau/geo.gd")             # mètres ↔ latitude / longitude
const CHARTE := preload("res://interface/charte.gd")   # couleur du sac
const SAC := preload("res://jeu/sac.gd")               # places du sac (logique pure)

## Distance (m, à plat) où E reprend un sac.
const PORTEE := 2.0
## Nom du repère posé avec le sac.
const NOM_REPERE := "Mon sac"

## Sacs à terre : [lat, lon, altitude, contenu (objet → nombre, « gourde » = gorgées)].
var sacs: Array = []
## Texte de l'indice à l'écran (vide : pas de sac à portée).
var indice := ""

var _monde: Node                                       # le nœud Monde
var _joueur: CharacterBody3D                           # le personnage
var _dessins: Array[MeshInstance3D] = []               # une boîte par sac (même ordre que sacs)
var _origine_vue := Vector2.INF                        # origine du monde lors du dernier placement
var _proche := -1                                      # sac à portée (-1 : aucun)


func _ready() -> void:
	_monde = get_parent()
	_joueur = _monde.get_node("Joueur")


## Pose tout le sac du personnage à ses pieds ; rien s'il est vide.
func laisser() -> void:
	var sac := _monde.get_node("Sac")
	var contenu: Dictionary = sac.call("pour_sauvegarde")
	if SAC.total(contenu) == 0:
		return                                         # sac vide (la gourde compte : total la compte comme un objet)
	var p := _joueur.global_position
	var ll := GEO.lat_lon(p.x, p.z)
	sacs.append([ll.x, ll.y, p.y, contenu])
	sac.call("reprendre", {})                          # sac vide, gourde vide
	var reperes := _monde.get_node_or_null("Reperes")
	if reperes != null:
		reperes.call("poser", NOM_REPERE)              # piquet « Mon sac » visible de loin
	_origine_vue = Vector2.INF                         # dessins à refaire


func _process(_delta: float) -> void:
	if GEO.origine != _origine_vue or _dessins.size() != sacs.size():
		_refaire()
	_proche = -1
	indice = ""
	var p := _joueur.global_position
	for k: int in sacs.size():
		var q := _dessins[k].position
		if Vector2(q.x - p.x, q.z - p.z).length() < PORTEE and absf(q.y - p.y) < 2.5:
			_proche = k
			indice = "E : reprendre ton sac"
			return


func _input(event: InputEvent) -> void:
	if _proche < 0 or not event.is_action_pressed("activer") or event.is_echo() or not _joueur.commandes_actives:
		return
	reprendre_sac(_proche)
	get_viewport().set_input_as_handled()              # E ne sert à rien d'autre cette fois


## Remet le contenu du sac numéro k dans le sac du personnage (autant que la place le permet).
func reprendre_sac(k: int) -> void:
	var s: Array = sacs[k]
	var contenu: Dictionary = s[3]
	var sac := _monde.get_node("Sac")
	if contenu.has("gourde"):
		sac.set("gourde", maxi(int(sac.get("gourde")), int(contenu["gourde"])))   # la gourde revient
		contenu.erase("gourde")
	contenu.erase("gourde_propre")                     # (1.88.0) l'eau bouillie ne se garde pas dans un sac laissé à terre
	var reste := {}
	for o: String in contenu:
		var n := int(contenu[o])
		var mis := int(sac.call("ajouter", o, n))
		if mis < n:
			reste[o] = n - mis                         # plus de place : il en reste à terre
	if reste.is_empty():
		sacs.remove_at(k)
		_effacer_repere(Vector2(float(s[0]), float(s[1])))
		_monde.avertir("Tu reprends ton sac.", 3.0)
	else:
		s[3] = reste
		_monde.avertir("Ton sac est plein : il reste des affaires à terre.", 3.0)
	_origine_vue = Vector2.INF


# Efface le repère « Mon sac » le plus proche de ce lieu (s'il est encore là).
func _effacer_repere(ll: Vector2) -> void:
	var reperes := _monde.get_node_or_null("Reperes")
	if reperes == null:
		return
	var liste: Array[Dictionary] = reperes.get("liste")
	var meilleur := -1
	var meilleure_d := 0.0002                          # ≈ 20 m en degrés
	for i: int in liste.size():
		var d := Vector2(float(liste[i]["lat"]) - ll.x, float(liste[i]["lon"]) - ll.y).length()
		if str(liste[i]["nom"]) == NOM_REPERE and d < meilleure_d:
			meilleur = i
			meilleure_d = d
	if meilleur >= 0:
		reperes.call("effacer", meilleur)


# Refait une boîte par sac, placée d'après l'origine actuelle du monde.
func _refaire() -> void:
	for d: MeshInstance3D in _dessins:
		d.queue_free()
	_dessins.clear()
	for s: Array in sacs:
		var b := MeshInstance3D.new()
		var forme := BoxMesh.new()
		forme.size = Vector3(0.45, 0.35, 0.3)          # un sac à dos posé
		var matiere := StandardMaterial3D.new()
		matiere.albedo_color = CHARTE.SAC_PERDU
		forme.material = matiere
		b.mesh = forme
		var xz := GEO.xz(float(s[0]), float(s[1]))
		b.position = Vector3(xz.x, float(s[2]) + 0.17, xz.y)   # posé au sol
		add_child(b)
		_dessins.append(b)
	_origine_vue = GEO.origine


## Sacs à sauvegarder.
func pour_sauvegarde() -> Array:
	return sacs.duplicate(true)


## Sacs relus à la sauvegarde.
func reprendre(a: Array) -> void:
	sacs = []
	for s: Variant in a:
		if s is Array and (s as Array).size() == 4 and (s as Array)[3] is Dictionary:
			sacs.append(s)
	_origine_vue = Vector2.INF
