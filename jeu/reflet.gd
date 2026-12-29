# Reflet des miroirs (1.89.0) : un VRAI reflet sur la glace des miroirs muraux (jeu/fouilles.gd, jeu/miroirs.gd).
# Principe : une caméra « miroir » dans un SubViewport (même monde que le jeu) est placée à l'image de tes yeux
# de l'autre côté de la glace ; son plan proche EST la glace (projection décalée : le mur est coupé), donc ce
# qu'elle voit est exactement ce qu'un miroir montre. L'image est plaquée sur la glace.
# Coût maîtrisé (Iris Xe) : UN seul reflet à la fois (le miroir regardé le plus proche), seulement à moins de
# PORTEE m, dans la direction du regard, dans la pièce, à petite résolution (réglage « Reflet des miroirs » du
# menu Affichage, « Non » = glace unie) ; rien n'est dessiné le reste du temps (SubViewport éteint).
extends Node

const AFFICHAGE := preload("res://noyau/affichage.gd")   # réglage « miroir » (largeur de l'image)

## Distance maximale (m) d'un miroir reflétant.
const PORTEE := 6.0
## Cosinus de l'angle maximal entre le regard et la direction du miroir (≈ 65°) : on ne dessine pas dans son dos.
const COS_REGARD := 0.42
## Plus loin que cela (m), la caméra du reflet ne dessine rien.
const LOIN := 90.0
## Calque de la glace : la caméra du reflet ne le voit pas (sinon elle se verrait elle-même).
const COUCHE_GLACE := 20
## Distance (m) de la surface de la glace devant le centre de la boîte du miroir (demi-épaisseur 0,018 + un souffle).
const AVANT := 0.019

var _monde: Node                                          # le nœud Monde
var _camera_joueur: Camera3D                              # les yeux du joueur
var _corps: Node                                          # personnage (tête visible dans le reflet)
var _fouilles: Node                                       # liste des miroirs
var _vue: SubViewport                                     # rendu du reflet
var _camera: Camera3D                                     # caméra miroir
var _glace: MeshInstance3D                                # plaque qui montre l'image
var _matiere: StandardMaterial3D                          # image sur la glace
var _cle := ""                                            # miroir actuellement reflété ("" : aucun)
var _revue := 0.0                                         # secondes avant la prochaine recherche
var _largeur := 0                                         # largeur actuelle de l'image (px)
## Miroir actif : [clé, centre, vers, l, h] (vide : aucun).
var _actif: Array = []


func _ready() -> void:
	_monde = get_parent().get_parent()
	_camera_joueur = _monde.get_node("Joueur/Tete/Camera3D")
	_corps = _monde.get_node("Joueur/Personnage")
	_fouilles = _monde.get_node("Fouilles")
	_vue = SubViewport.new()
	_vue.size = Vector2i(320, 320)
	_vue.own_world_3d = false                             # même monde 3D que le jeu
	_vue.gui_disable_input = true
	_vue.positional_shadow_atlas_size = 1024              # ombres des feux dans le reflet
	_vue.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(_vue)
	_camera = Camera3D.new()
	_camera.projection = Camera3D.PROJECTION_FRUSTUM
	_camera.keep_aspect = Camera3D.KEEP_HEIGHT
	_camera.far = LOIN
	_camera.cull_mask = (_camera_joueur.cull_mask & ~(1 << (COUCHE_GLACE - 1))) | (1 << 18)   # (1.99.1) + couche 19 : la tête n'est vue que dans le reflet
	_vue.add_child(_camera)
	_camera.current = true
	_matiere = StandardMaterial3D.new()
	_matiere.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_matiere.albedo_color = Color(0.93, 0.97, 1.0)        # glace très légèrement bleutée
	_matiere.albedo_texture = _vue.get_texture()
	_matiere.disable_fog = true
	_glace = MeshInstance3D.new()
	_glace.material_override = _matiere
	_glace.layers = 1 << (COUCHE_GLACE - 1)
	_glace.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_glace.visible = false
	add_child(_glace)


func _process(delta: float) -> void:
	_revue -= delta
	if _revue <= 0.0:
		_revue = 0.12
		_chercher()
	if _actif.is_empty():
		return
	_viser()                                              # la caméra suit tes yeux à chaque image


# Choisit le miroir à refléter (le mieux visé dans la portée) ou éteint le reflet.
func _chercher() -> void:
	var largeur := int(AFFICHAGE.valeur("miroir"))
	var joueur := _monde.get_node("Joueur") as CharacterBody3D
	if largeur <= 0 or joueur.gele or joueur.endormi:
		_eteindre()
		return
	var yeux := _camera_joueur.global_position
	var regard := -_camera_joueur.global_transform.basis.z
	var meilleur: Array = []
	var score := -2.0
	for m: Array in _fouilles.miroirs():
		var s := score_miroir(yeux, regard, m[1], m[2], PORTEE, COS_REGARD)
		if s > score:
			score = s
			meilleur = m
	if meilleur.is_empty():
		_eteindre()
		return
	if str(meilleur[0]) != _cle or largeur != _largeur:
		_preparer(meilleur, largeur)
	_actif = meilleur
	_vue.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_glace.visible = true
	_corps.call("regler_reflet", true)


# Éteint le reflet (plus de dessin du tout) et remet la tête comme avant.
func _eteindre() -> void:
	if _actif.is_empty() and _cle == "":
		return
	_actif = []
	_cle = ""
	_vue.render_target_update_mode = SubViewport.UPDATE_DISABLED
	_glace.visible = false
	_corps.call("regler_reflet", false)


# Prépare l'image et la plaque pour un miroir (résolution, forme, coordonnées d'image).
func _preparer(m: Array, largeur: int) -> void:
	_cle = str(m[0])
	_largeur = largeur
	var l: float = m[3]
	var h: float = m[4]
	_vue.size = Vector2i(largeur, clampi(roundi(largeur * h / l), 64, largeur * 2))
	var vers2: Vector2 = m[2]
	var vers := Vector3(vers2.x, 0.0, vers2.y)
	var b := Basis.looking_at(vers, Vector3.UP)           # axes de la caméra miroir : x droite, y haut, vers = avant
	var c: Vector3 = (m[1] as Vector3) + vers * AVANT
	var maillage := ArrayMesh.new()
	var sommets := PackedVector3Array()
	var uvs := PackedVector2Array()
	var normales := PackedVector3Array()
	var coins: Array[Vector2] = [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]
	for k: Vector2 in coins:
		sommets.append(c + b.x * (k.x * l * 0.5) + b.y * (k.y * h * 0.5))
		uvs.append(Vector2(0.5 + k.x * 0.5, 0.5 - k.y * 0.5))   # image : x suit la droite de la caméra miroir
		normales.append(vers)
	var ordre := PackedInt32Array([0, 1, 2, 0, 2, 3])
	if (sommets[1] - sommets[0]).cross(sommets[2] - sommets[0]).dot(vers) > 0.0:
		ordre = PackedInt32Array([0, 2, 1, 0, 3, 2])      # Godot : faces avant dans le sens des aiguilles d'une montre
	var tableaux := []
	tableaux.resize(Mesh.ARRAY_MAX)
	tableaux[Mesh.ARRAY_VERTEX] = sommets
	tableaux[Mesh.ARRAY_NORMAL] = normales
	tableaux[Mesh.ARRAY_TEX_UV] = uvs
	tableaux[Mesh.ARRAY_INDEX] = ordre
	maillage.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, tableaux)
	_glace.mesh = maillage


# Place la caméra miroir à l'image de tes yeux et règle sa projection sur la glace.
func _viser() -> void:
	var vers2: Vector2 = _actif[2]
	var vers := Vector3(vers2.x, 0.0, vers2.y)
	var c: Vector3 = (_actif[1] as Vector3) + vers * AVANT
	var g := cadrage(_camera_joueur.global_position, c, vers, float(_actif[3]), float(_actif[4]))
	var position_image: Vector3 = g["position"]
	var decalage: Vector2 = g["decalage"]
	var proche: float = g["proche"]
	_camera.global_transform = Transform3D(Basis.looking_at(vers, Vector3.UP), position_image)
	_camera.set_frustum(float(_actif[4]), decalage, proche, LOIN)


## Logique pure : note d'un miroir pour des yeux et un regard (–2 : à ignorer ; sinon plus c'est grand, mieux c'est visé).
## Il faut être du côté de la pièce (« vers »), à moins de « portee », pas plus d'un étage plus haut ou plus bas
## et avoir le miroir à peu près devant soi (cosinus ≥ « cos_min »).
static func score_miroir(yeux: Vector3, regard: Vector3, centre: Vector3, vers2: Vector2, portee: float, cos_min: float) -> float:
	var d := centre - yeux
	var distance := d.length()
	if distance > portee or absf(d.y) > 1.5:
		return -2.0
	var vers := Vector3(vers2.x, 0.0, vers2.y)
	if d.dot(vers) >= -0.05:
		return -2.0                                       # derrière la glace (de l'autre côté du mur)
	var visee := (d / maxf(distance, 0.01)).dot(regard)
	if visee < cos_min:
		return -2.0
	return visee - distance * 0.02


## Logique pure : caméra miroir. Rend « position » (image de tes yeux de l'autre côté du plan de la glace),
## « proche » (distance de cette image au plan : le plan proche est la glace) et « decalage » (Vector2 : où se
## trouve le centre de la glace par rapport à l'axe de la caméra, à droite et en haut, dans le plan proche).
static func cadrage(yeux: Vector3, centre: Vector3, vers: Vector3, _l: float, _h: float) -> Dictionary:
	var dist := (yeux - centre).dot(vers)                 # distance signée des yeux au plan (positive côté pièce)
	var image := yeux - vers * (2.0 * dist)
	var base := Basis.looking_at(vers, Vector3.UP)
	var rel := centre - image
	return {"position": image, "proche": maxf(absf(dist), 0.05), "decalage": Vector2(rel.dot(base.x), rel.dot(base.y))}
