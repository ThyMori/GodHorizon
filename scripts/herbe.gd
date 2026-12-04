# Herbe autour du joueur : une grille de touffes qui le suit.
# Le placement réel (sur le sol, au hasard, seulement sur les zones vertes) est fait
# par shaders/herbe.gdshader : le script ne fait que fabriquer la grille.
extends MultiMeshInstance3D

## Nombre de touffes par côté de la grille (120 × 120 = 14 400 touffes, sur environ 50 m).
@export var nombre_cote: int = 120
## Écart entre deux touffes, en mètres (doit être le même que dans le shader).
@export var espacement: float = 0.42
## Nombre de brins par touffe (7 jusqu'à 0.34.0 ; 5 un peu plus larges : même aspect, herbe moins chère).
@export var brins: int = 5


## Prépare la grille de touffes (appelé une fois au démarrage). L'herbe reste cachée
## tant que le terrain n'a pas fourni sa carte des hauteurs (regler_carte).
func preparer() -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D   # positions en 3D
	mm.mesh = _touffe()                            # forme d'une touffe
	mm.instance_count = nombre_cote * nombre_cote  # nombre de touffes
	var milieu := nombre_cote * 0.5                # la grille est centrée sur le joueur
	for iz in nombre_cote:
		for ix in nombre_cote:
			var pos := Vector3((ix - milieu) * espacement, 0.0, (iz - milieu) * espacement)
			mm.set_instance_transform(iz * nombre_cote + ix, Transform3D(Basis(), pos))
	multimesh = mm
	# Boîte englobante large : sinon Godot croit l'herbe au niveau 0 et la cache en regardant ailleurs.
	custom_aabb = AABB(Vector3(-40.0, -100.0, -40.0), Vector3(80.0, 1200.0, 80.0))
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF  # pas d'ombre : trop coûteux
	var m := material_override as ShaderMaterial   # matière réglée dans la scène
	m.set_shader_parameter("espacement", espacement)
	m.set_shader_parameter("rayon", nombre_cote * espacement * 0.5 - 2.0)  # juste avant le bord de la grille
	m.set_shader_parameter("carte_prete", false)


## Reçoit du terrain la carte des hauteurs autour du joueur : image, coin nord-ouest (x, z),
## mètres entre deux points, points par côté.
func regler_carte(carte: Texture2D, origine: Vector2, pas: float, cote: int) -> void:
	var m := material_override as ShaderMaterial
	m.set_shader_parameter("carte_hauteur", carte)
	m.set_shader_parameter("origine_carte", origine)
	m.set_shader_parameter("pas_carte", pas)
	m.set_shader_parameter("cote_carte", cote)
	m.set_shader_parameter("carte_prete", true)


## Cache l'herbe en attendant une nouvelle carte des hauteurs (après une téléportation).
func oublier_carte() -> void:
	(material_override as ShaderMaterial).set_shader_parameter("carte_prete", false)


## Recentre la grille sur le joueur, par sauts d'une case pour que l'herbe ne glisse pas.
func suivre(p: Vector3) -> void:
	global_position = Vector3(snappedf(p.x, espacement), 0.0, snappedf(p.z, espacement))


# Fabrique une touffe : quelques brins fins, chacun en 3 triangles (pied, milieu, pointe).
func _touffe() -> ArrayMesh:
	var hasard := RandomNumberGenerator.new()
	hasard.seed = 3                                # toujours la même touffe
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in brins:
		var pied := Vector3(hasard.randf_range(-0.2, 0.2), 0.0, hasard.randf_range(-0.2, 0.2))
		var angle := hasard.randf() * TAU          # orientation du brin
		var cote := Vector3(cos(angle), 0.0, sin(angle)) * 0.06  # demi-largeur du brin
		var penche := Vector3(sin(angle), 0.0, -cos(angle)) * hasard.randf_range(0.05, 0.2)  # inclinaison
		var h := hasard.randf_range(0.35, 0.6)     # hauteur du brin
		var milieu := pied + Vector3(0.0, h * 0.5, 0.0) + penche * 0.4
		var pointe := pied + Vector3(0.0, h, 0.0) + penche
		# Sommets : UV.y donne la hauteur relative (0 au pied, 1 à la pointe), lue par le shader.
		var points := [
			[pied - cote, 0.0], [pied + cote, 0.0],
			[milieu - cote * 0.6, 0.5], [milieu + cote * 0.6, 0.5],
			[pointe, 1.0]]
		for t in [[0, 1, 2], [1, 3, 2], [2, 3, 4]]:  # trois triangles par brin
			for k in t:
				st.set_normal(Vector3.UP)          # orientée vers le ciel (lumière douce)
				st.set_uv(Vector2(0.0, points[k][1]))
				st.add_vertex(points[k][0])
	return st.commit()
