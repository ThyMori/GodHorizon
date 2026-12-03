# Île générée par un bruit (relief aléatoire mais toujours identique pour une même graine).
# Le script fabrique le maillage (la forme 3D), ses couleurs et sa collision.
extends StaticBody3D

## Largeur de la zone de terrain, en mètres.
@export var taille: float = 700.0
## Nombre de points par côté (plus il y en a, plus le relief est fin et lourd).
@export var resolution: int = 220
## Hauteur maximale des collines, en mètres.
@export var hauteur_max: float = 110.0
## Graine du hasard : change-la pour obtenir une autre île.
@export var graine: int = 2026

# Générateur de bruit : donne une valeur douce et continue pour chaque position.
var _bruit := FastNoiseLite.new()


func _ready() -> void:
	_bruit.seed = graine                                   # même graine = même île
	_bruit.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH  # bruit doux, sans motifs carrés
	_bruit.frequency = 0.0045                              # taille des collines (petit = grandes collines)
	_bruit.fractal_type = FastNoiseLite.FRACTAL_FBM        # superpose plusieurs échelles de détails
	_bruit.fractal_octaves = 5                             # nombre d'échelles superposées
	_construire()                                          # fabrique le terrain


## Hauteur du sol (en mètres) à une position x, z. Le niveau de la mer est 0.
func hauteur_a(x: float, z: float) -> float:
	var distance := Vector2(x, z).length() / (taille * 0.5)  # 0 au centre, 1 au bord de la zone
	var bord := 1.0 - smoothstep(0.3, 1.0, distance)         # 1 au centre, descend vers 0 au bord
	var n := _bruit.get_noise_2d(x, z) * 0.5 + 0.5           # bruit ramené entre 0 et 1
	return -22.0 + bord * (26.0 + n * n * hauteur_max)       # fond marin à -22 m, collines au centre


func _construire() -> void:
	var pas := taille / float(resolution - 1)  # distance entre deux points voisins
	var demi := taille * 0.5                   # le terrain est centré sur 0
	var hauteurs := PackedFloat32Array()       # tableau de toutes les hauteurs, calculées une fois
	hauteurs.resize(resolution * resolution)   # une case par point
	for iz in resolution:                      # pour chaque ligne
		for ix in resolution:                  # pour chaque colonne
			hauteurs[iz * resolution + ix] = hauteur_a(-demi + ix * pas, -demi + iz * pas)

	var st := SurfaceTool.new()                # outil de Godot pour assembler un maillage
	st.begin(Mesh.PRIMITIVE_TRIANGLES)         # le maillage sera fait de triangles
	for iz in resolution:
		for ix in resolution:
			var h := hauteurs[iz * resolution + ix]                     # hauteur de ce point
			var pente := _pente(hauteurs, ix, iz, pas)                  # raideur du terrain ici
			st.set_color(_couleur(h, pente))                            # couleur selon hauteur et pente
			st.set_uv(Vector2(ix, iz) / float(resolution - 1))          # coordonnée pour une future texture
			st.add_vertex(Vector3(-demi + ix * pas, h, -demi + iz * pas))  # ajoute le point
	for iz in resolution - 1:                  # relie les points en carrés de deux triangles
		for ix in resolution - 1:
			var a := iz * resolution + ix      # coin haut gauche
			var b := a + 1                     # coin haut droit
			var c := a + resolution            # coin bas gauche
			var d := c + 1                     # coin bas droit
			st.add_index(a)                    # premier triangle : a, b, c
			st.add_index(b)
			st.add_index(c)
			st.add_index(b)                    # second triangle : b, d, c
			st.add_index(d)
			st.add_index(c)
	st.generate_normals()                      # calcule l'orientation de chaque point pour l'éclairage
	var maillage := st.commit()                # produit le maillage final

	var materiau := StandardMaterial3D.new()   # matière du sol
	materiau.vertex_color_use_as_albedo = true # la couleur vient des points (sable, herbe, roche)
	materiau.vertex_color_is_srgb = true       # les couleurs choisies plus bas sont des couleurs d'écran
	materiau.roughness = 0.95                  # sol mat, presque pas de reflet
	maillage.surface_set_material(0, materiau) # applique la matière

	var affichage := MeshInstance3D.new()      # nœud qui affiche le maillage
	affichage.mesh = maillage
	add_child(affichage)                       # l'ajoute sous l'île

	var collision := CollisionShape3D.new()    # nœud qui rend le sol solide
	collision.shape = maillage.create_trimesh_shape()  # forme de collision identique au relief
	add_child(collision)


# Raideur du terrain (0 = plat, 1 = pente à 45°), à partir des hauteurs voisines.
func _pente(h: PackedFloat32Array, ix: int, iz: int, pas: float) -> float:
	var r := resolution
	var g := h[iz * r + mini(ix + 1, r - 1)] - h[iz * r + maxi(ix - 1, 0)]          # écart gauche-droite
	var v := h[mini(iz + 1, r - 1) * r + ix] - h[maxi(iz - 1, 0) * r + ix]          # écart avant-arrière
	return Vector2(g, v).length() / (2.0 * pas)                                     # pente moyenne


# Couleur du sol : sable au bord de l'eau, herbe sur le plat, roche en pente ou en altitude.
func _couleur(h: float, pente: float) -> Color:
	var sable := Color(0.78, 0.71, 0.52)       # sable clair
	var sable_mouille := Color(0.46, 0.42, 0.32)  # sable sous l'eau
	var herbe := Color(0.30, 0.45, 0.18)       # herbe
	var herbe_sombre := Color(0.20, 0.30, 0.13)  # herbe en pente
	var roche := Color(0.43, 0.41, 0.38)       # roche
	if h < 0.0:                                # sous la mer
		return sable_mouille.lerp(sable, clampf((h + 4.0) / 4.0, 0.0, 1.0))
	var c := herbe.lerp(herbe_sombre, clampf(pente, 0.0, 1.0))      # herbe plus sombre dans les pentes
	c = sable.lerp(c, smoothstep(1.0, 3.0, h))                     # plage entre 1 et 3 m d'altitude
	c = c.lerp(roche, smoothstep(0.7, 1.1, pente))                 # roche dans les fortes pentes
	c = c.lerp(roche, smoothstep(70.0, 95.0, h))                   # roche au sommet
	return c
