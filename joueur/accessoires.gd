# Accessoires visibles sur le personnage (1.71.0) : le haut du corps et les jambes sont peints par
# joueur/personnage.gdshader ; ce qui dépasse du corps est posé en formes simples sur le squelette :
# bonnet (tête), gants (mains), manteau / ciré / cape (jupe sur le bassin). Utilisé par joueur/corps.gd (le jeu,
# vue à la 3e personne) et interface/apercu_personnage.gd (la fenêtre du sac), avec les mêmes formes.
extends RefCounted

const CHARTE := preload("res://interface/charte.gd")    # couleurs des habits (CHARTE.HABITS)

## Nom des nœuds posés (pour les retrouver et les remplacer).
const PREFIXE := "Accessoire_"


## Pose sur le squelette les accessoires des habits portés (emplacement → objet) ; retire ceux qui ne sont plus portés.
static func mettre(squelette: Skeleton3D, portes: Dictionary) -> void:
	if squelette == null:
		return
	for n: Node in squelette.get_children():
		if n.name.begins_with(PREFIXE):
			n.queue_free()                                # on refait tout : peu de pièces
	if portes.has("tete"):
		_tete(squelette, _couleur(str(portes["tete"])))
	if portes.has("mains"):
		for os: String in ["hand_l", "hand_r"]:
			_gant(squelette, os, _couleur(str(portes["mains"])))
	if portes.has("manteau"):
		_jupe(squelette, _couleur(str(portes["manteau"])), str(portes["manteau"]) == "cape_laine")


# Couleur (sRGB) d'un habit ; gris si inconnu.
static func _couleur(objet: String) -> Color:
	return CHARTE.HABITS[objet] if CHARTE.HABITS.has(objet) else Color(0.5, 0.5, 0.5)


# Un point d'attache sur l'os (rien si l'os n'existe pas).
static func _attache(squelette: Skeleton3D, os: String, nom: String) -> BoneAttachment3D:
	if squelette.find_bone(os) < 0:
		return null
	var a := BoneAttachment3D.new()
	a.name = PREFIXE + nom
	a.bone_name = os
	squelette.add_child(a)
	return a


# Bonnet : demi-sphère sur le crâne, bord roulé et pompon.
static func _tete(squelette: Skeleton3D, c: Color) -> void:
	var a := _attache(squelette, "Head", "bonnet")
	if a == null:
		return
	_forme(a, _sphere(0.12, 0.2), Vector3(0.0, 0.175, 0.055), c)
	_forme(a, _cylindre(0.123, 0.123, 0.035), Vector3(0.0, 0.14, 0.055), c.darkened(0.25))   # bord roulé
	_forme(a, _sphere(0.035, 0.07), Vector3(0.0, 0.28, 0.055), c.lightened(0.3))              # pompon


# Gant : une moufle (boîte arrondie) autour de la main.
static func _gant(squelette: Skeleton3D, os: String, c: Color) -> void:
	var a := _attache(squelette, os, "gant_" + os)
	if a == null:
		return
	_forme(a, _sphere(0.055, 0.09), Vector3(0.0, 0.07, 0.0), c)
	_forme(a, _cylindre(0.045, 0.045, 0.07), Vector3(0.0, 0.0, 0.0), c.darkened(0.2))        # poignet


# Jupe du manteau (ciré, manteau, cape) : cône évasé qui descend du bassin sur les cuisses.
static func _jupe(squelette: Skeleton3D, c: Color, longue: bool) -> void:
	var a := _attache(squelette, "pelvis", "manteau")
	if a == null:
		return
	var haut := 0.62 if longue else 0.5
	_forme(a, _cylindre(0.2, 0.31, haut), Vector3(0.0, -haut * 0.5 + 0.05, 0.0), c)


# Une forme avec sa couleur (matière simple, une par pièce).
static func _forme(parent: Node3D, mesh: Mesh, place: Vector3, c: Color) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.position = place
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = 0.95
	mi.material_override = m
	parent.add_child(mi)


static func _sphere(rayon: float, hauteur: float) -> SphereMesh:
	var s := SphereMesh.new()
	s.radius = rayon
	s.height = hauteur
	s.radial_segments = 16
	s.rings = 8
	return s


static func _cylindre(haut_r: float, bas_r: float, hauteur: float) -> CylinderMesh:
	var c := CylinderMesh.new()
	c.top_radius = haut_r
	c.bottom_radius = bas_r
	c.height = hauteur
	c.radial_segments = 20
	c.rings = 1
	return c
