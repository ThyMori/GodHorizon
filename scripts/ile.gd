# Île générée par des bruits (relief aléatoire mais toujours identique pour une même graine).
# Le script fabrique le maillage (la forme 3D) et sa collision.
# Les couleurs et le grain du sol sont dessinés par shaders/terrain.gdshader.
extends StaticBody3D

## Largeur de la zone de terrain, en mètres.
@export var taille: float = 700.0
## Nombre de points par côté (plus il y en a, plus le relief est fin et lourd).
@export var resolution: int = 280
## Hauteur maximale des collines, en mètres.
@export var hauteur_max: float = 110.0
## Graine du hasard : change-la pour obtenir une autre île.
@export var graine: int = 2026
## Matière du sol (le shader du terrain, réglé dans la scène).
@export var materiau: Material

## Hauteurs de toute la grille (une case par point), remplies à la construction.
var hauteurs := PackedFloat32Array()
## Les mêmes hauteurs sous forme d'image, lue par le shader de l'herbe.
var carte_hauteur: ImageTexture

var _bruit := FastNoiseLite.new()          # collines principales
var _bruit_cote := FastNoiseLite.new()     # découpe de la côte (caps et baies)
var _bruit_falaise := FastNoiseLite.new()  # où la côte est une falaise plutôt qu'une plage
var _bruit_roches := FastNoiseLite.new()   # arêtes rocheuses sur les hauteurs


func _ready() -> void:
	_regler(_bruit, 0, 0.0045, 5)            # grandes collines douces
	_regler(_bruit_cote, 1, 0.006, 3)        # côte : formes de quelques dizaines de mètres
	_regler(_bruit_falaise, 2, 0.008, 2)     # zones de falaises
	_regler(_bruit_roches, 3, 0.012, 4)      # arêtes rocheuses
	_bruit_roches.fractal_type = FastNoiseLite.FRACTAL_RIDGED  # bruit « en crêtes » : arêtes vives
	_construire()                            # fabrique le terrain


# Règle un générateur de bruit : graine décalée, finesse, nombre d'échelles superposées.
func _regler(b: FastNoiseLite, decalage: int, frequence: float, octaves: int) -> void:
	b.seed = graine + decalage                       # chaque bruit a sa propre graine
	b.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH # bruit doux, sans motifs carrés
	b.frequency = frequence                          # petit = grandes formes
	b.fractal_type = FastNoiseLite.FRACTAL_FBM       # superpose plusieurs échelles de détails
	b.fractal_octaves = octaves                      # nombre d'échelles superposées


## Hauteur du sol (en mètres) à une position x, z. Le niveau de la mer est 0.
func hauteur_a(x: float, z: float) -> float:
	var cote := _bruit_cote.get_noise_2d(x, z)                        # -1 à 1 : creuse des baies, avance des caps
	var distance := Vector2(x, z).length() / (taille * 0.5) + cote * 0.18  # 0 au centre, 1 vers le bord
	var falaise := clampf(_bruit_falaise.get_noise_2d(x, z) * 1.6 + 0.5, 0.0, 1.0)  # 0 = plage, 1 = falaise
	var debut := lerpf(0.30, 0.64, falaise)      # où la terre commence à descendre vers la mer
	var fin := lerpf(1.0, 0.74, falaise)         # où elle atteint le fond : proche = pente raide
	var bord := 1.0 - smoothstep(debut, fin, distance)                # 1 dans les terres, 0 en mer
	var n := _bruit.get_noise_2d(x, z) * 0.5 + 0.5                    # collines, entre 0 et 1
	var collines := 26.0 + n * n * hauteur_max                        # hauteur des terres
	var roches := (_bruit_roches.get_noise_2d(x, z) * 0.5 + 0.5) * 10.0  # arêtes jusqu'à 10 m
	roches *= smoothstep(8.0, 45.0, collines)                         # seulement sur les hauteurs
	return -22.0 + bord * (collines + roches)                         # fond marin à -22 m


## Hauteur lue dans la grille déjà calculée (rapide), par interpolation entre les 4 points voisins.
func hauteur_grille(x: float, z: float) -> float:
	var pas := taille / float(resolution - 1)                  # écart entre deux points
	var gx := clampf((x + taille * 0.5) / pas, 0.0, resolution - 1.001)  # colonne (avec décimales)
	var gz := clampf((z + taille * 0.5) / pas, 0.0, resolution - 1.001)  # ligne (avec décimales)
	var ix := int(gx)                                           # colonne entière
	var iz := int(gz)                                           # ligne entière
	var fx := gx - ix                                           # position entre deux colonnes (0 à 1)
	var fz := gz - iz                                           # position entre deux lignes
	var a := hauteurs[iz * resolution + ix]                     # les quatre voisins
	var b := hauteurs[iz * resolution + ix + 1]
	var c := hauteurs[(iz + 1) * resolution + ix]
	var d := hauteurs[(iz + 1) * resolution + ix + 1]
	return lerpf(lerpf(a, b, fx), lerpf(c, d, fx), fz)          # moyenne pondérée


## Raideur du sol (0 = plat, 1 = pente à 45°) d'après la grille.
func pente_grille(x: float, z: float) -> float:
	var dx := hauteur_grille(x + 1.0, z) - hauteur_grille(x - 1.0, z)  # écart est-ouest sur 2 m
	var dz := hauteur_grille(x, z + 1.0) - hauteur_grille(x, z - 1.0)  # écart nord-sud sur 2 m
	return Vector2(dx, dz).length() * 0.5


## Cherche la plage la plus douce : renvoie [position de départ, direction vers la mer].
func point_de_depart() -> Array:
	var meilleure_pente := INF                      # pente la plus faible trouvée
	var depart := Vector3.ZERO                      # position retenue
	var vers_mer := Vector2(1.0, 0.0)               # direction retenue
	for i in 24:                                    # essaie 24 directions autour de l'île
		var angle := TAU * i / 24.0
		var d := Vector2(cos(angle), sin(angle))    # direction à tester
		var r := taille * 0.5                       # part du bord de la zone
		while r > 0.0 and hauteur_a(d.x * r, d.y * r) < 1.5:
			r -= 1.0                                # avance vers le centre tant qu'on est dans l'eau
		var pente := hauteur_a(d.x * (r - 12.0), d.y * (r - 12.0)) - hauteur_a(d.x * r, d.y * r)
		if pente < meilleure_pente:                 # plage plus douce que les précédentes
			meilleure_pente = pente
			var x := d.x * (r - 5.0)                # cinq mètres au-dessus de l'eau
			var z := d.y * (r - 5.0)
			depart = Vector3(x, hauteur_a(x, z) + 1.0, z)
			vers_mer = d
	return [depart, vers_mer]


func _construire() -> void:
	var pas := taille / float(resolution - 1)  # distance entre deux points voisins
	var demi := taille * 0.5                   # le terrain est centré sur 0
	hauteurs.resize(resolution * resolution)   # une case par point
	for iz in resolution:                      # calcule toutes les hauteurs une fois
		for ix in resolution:
			hauteurs[iz * resolution + ix] = hauteur_a(-demi + ix * pas, -demi + iz * pas)
	# Image d'une valeur décimale par pixel : la hauteur en mètres.
	var image := Image.create_from_data(resolution, resolution, false, Image.FORMAT_RF, hauteurs.to_byte_array())
	carte_hauteur = ImageTexture.create_from_image(image)

	var st := SurfaceTool.new()                # outil de Godot pour assembler un maillage
	st.begin(Mesh.PRIMITIVE_TRIANGLES)         # le maillage sera fait de triangles
	for iz in resolution:                      # pour chaque ligne
		for ix in resolution:                  # pour chaque colonne
			var x := -demi + ix * pas
			var z := -demi + iz * pas
			st.set_uv(Vector2(ix, iz) / float(resolution - 1))  # coordonnée pour une future texture
			st.add_vertex(Vector3(x, hauteurs[iz * resolution + ix], z))  # ajoute le point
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

	if materiau == null:                       # sécurité si la scène n'a pas de matière
		materiau = StandardMaterial3D.new()
	maillage.surface_set_material(0, materiau) # applique la matière du sol

	var affichage := MeshInstance3D.new()      # nœud qui affiche le maillage
	affichage.mesh = maillage
	add_child(affichage)                       # l'ajoute sous l'île

	var collision := CollisionShape3D.new()    # nœud qui rend le sol solide
	collision.shape = maillage.create_trimesh_shape()  # forme de collision identique au relief
	add_child(collision)
