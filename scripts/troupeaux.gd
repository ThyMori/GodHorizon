# Fabrique les troupeaux d'un morceau de terrain : vaches, moutons et chevaux dans les prés
# (sol PRAIRIE d'OpenStreetMap). Un pré sur une quinzaine environ a son troupeau ; les bêtes
# broutent (tête baissée) ou regardent autour, tournées à peu près dans le même sens.
# Races de Bretagne et de l'Ouest : Pie Noir, Prim'Holstein, Normande ; moutons plutôt sur les
# pentes et en hauteur. Tout le morceau tient dans un seul maillage (couleur des sommets).
extends RefCounted

const OCC := preload("res://scripts/occupation.gd")   # numéros des sols
const FORMES := preload("res://scripts/formes.gd")    # pavés
const CASE := 64.0                 # le morceau est examiné par cases de 64 m
const NOIR := Color(0.05, 0.05, 0.05)
const BLANC := Color(0.86, 0.85, 0.80)
const BRUN := Color(0.40, 0.24, 0.13)
const LAINE := Color(0.78, 0.75, 0.66)
const ROBES := [Color(0.30, 0.18, 0.10), Color(0.48, 0.27, 0.13), Color(0.55, 0.55, 0.53), Color(0.12, 0.10, 0.09)]   # bai, alezan, gris, noir

## Matière des bêtes (couleur des sommets, mate).
var matiere := StandardMaterial3D.new()
## Troupeaux du dernier morceau : [[centre (Vector3), genre « vache », « mouton » ou « cheval »], …] (sons).
var troupeaux := []

var _f = FORMES.new()
var _base := Transform3D.IDENTITY  # placement de la bête en cours


func _init() -> void:
	matiere.vertex_color_use_as_albedo = true
	matiere.vertex_color_is_srgb = true
	matiere.roughness = 0.95


## Construit les troupeaux du morceau k (coin nord-ouest x0, z0). null s'il n'y en a aucun.
func construire(k: Vector2i, x0: float, z0: float, taille: float, hauteur_sol: Callable, classe: Callable) -> ArrayMesh:
	troupeaux = []
	_f.commencer()
	var hasard := RandomNumberGenerator.new()
	hasard.seed = k.x * 73856093 ^ k.y * 19349663 ^ 77   # mêmes troupeaux à chaque passage
	var cases := int(taille / CASE)
	for j in cases:
		for i in cases:
			var tirage := hasard.randf()
			var centre := Vector2(x0 + (i + 0.5) * CASE, z0 + (j + 0.5) * CASE)
			if tirage > 0.07 or not _pre(centre, classe):
				continue
			var y: float = hauteur_sol.call(centre.x, centre.y)
			var pente := absf(hauteur_sol.call(centre.x + 20.0, centre.y) - y) + absf(hauteur_sol.call(centre.x, centre.y + 20.0) - y)
			var t := hasard.randf()
			var genre := "cheval" if t < 0.1 else ("mouton" if t < 0.3 + (0.4 if pente > 4.0 or y > 150.0 else 0.0) else "vache")
			var race := hasard.randi() % 3
			var cap := hasard.randf() * TAU                 # le troupeau regarde à peu près du même côté
			var nombre := hasard.randi_range(3, 6) if genre == "cheval" else hasard.randi_range(5, 14 if genre == "mouton" else 10)
			for n in nombre:
				var p := centre + Vector2(hasard.randf_range(-24, 24), hasard.randf_range(-24, 24))
				if classe.call(p.x, p.y) != OCC.PRAIRIE:
					continue
				var broute := hasard.randf() < 0.6
				var lacet := cap + hasard.randf_range(-0.9, 0.9)
				_base = Transform3D(Basis(Vector3.UP, lacet), Vector3(p.x, hauteur_sol.call(p.x, p.y) - 0.05, p.y))
				match genre:
					"vache": _vache(race, broute, hasard)
					"mouton": _mouton(broute, hasard)
					_: _cheval(ROBES[hasard.randi() % ROBES.size()], broute)
			troupeaux.append([Vector3(centre.x, y, centre.y), genre])
	if troupeaux.is_empty():
		return null
	var maillage := ArrayMesh.new()
	_f.ajouter_a(maillage, matiere)
	return maillage


# Vrai si le centre et quatre points à 15 m sont dans un pré (pas une bordure de route ou de maison).
func _pre(c: Vector2, classe: Callable) -> bool:
	for e: Vector2 in [Vector2.ZERO, Vector2(15, 0), Vector2(-15, 0), Vector2(0, 15), Vector2(0, -15)]:
		if classe.call(c.x + e.x, c.y + e.y) != OCC.PRAIRIE:
			return false
	return true


# Pavé de demi-côtés d, centré en c dans le repère de la bête, penché de « bascule » (radians, tête vers le bas).
func _piece(c: Vector3, d: Vector3, couleur: Color, bascule := 0.0) -> void:
	_f.t = _base * Transform3D(Basis(Vector3.RIGHT, bascule), c)
	_f.pave(Vector3.ZERO, d, couleur)


# Vache : race 0 Pie Noir (noire, ventre et taches blanches), 1 Prim'Holstein (blanche à taches noires),
# 2 Normande (blanche à taches brunes, tête claire).
func _vache(race: int, broute: bool, hasard: RandomNumberGenerator) -> void:
	var fond: Color = [NOIR, BLANC, BLANC][race]
	var tache: Color = [BLANC, NOIR, BRUN][race]
	for x: float in [-0.24, 0.24]:
		for z: float in [-0.6, 0.6]:
			_piece(Vector3(x, 0.38, z), Vector3(0.07, 0.38, 0.07), fond)      # pattes
	_piece(Vector3(0, 1.1, 0), Vector3(0.36, 0.34, 0.85), fond)               # corps
	_piece(Vector3(0, 0.84, 0.05), Vector3(0.365, 0.1, 0.6), tache if race == 0 else fond)   # ventre
	for i in hasard.randi_range(1, 3):                                       # taches sur les flancs
		_piece(Vector3(0, hasard.randf_range(1.0, 1.25), hasard.randf_range(-0.6, 0.6)),
			Vector3(0.365, hasard.randf_range(0.1, 0.2), hasard.randf_range(0.12, 0.25)), tache)
	_piece(Vector3(0, 0.95, -0.87), Vector3(0.025, 0.3, 0.025), fond)        # queue
	var tete := BLANC if race == 2 else fond
	if broute:
		_piece(Vector3(0, 0.95, 1.0), Vector3(0.14, 0.2, 0.26), fond, 0.9)  # cou tendu vers le bas
		_piece(Vector3(0, 0.42, 1.2), Vector3(0.13, 0.25, 0.14), tete)     # tête dans l'herbe
	else:
		_piece(Vector3(0, 1.32, 0.95), Vector3(0.15, 0.2, 0.22), fond, -0.3)
		_piece(Vector3(0, 1.36, 1.22), Vector3(0.13, 0.14, 0.25), tete, 0.4)
		_piece(Vector3(0, 1.52, 1.12), Vector3(0.22, 0.03, 0.03), BLANC * 0.9)   # cornes


# Mouton : laine épaisse un peu salie, tête et pattes sombres.
func _mouton(broute: bool, hasard: RandomNumberGenerator) -> void:
	var laine := LAINE * hasard.randf_range(0.85, 1.05)
	var tete := Color(0.12, 0.11, 0.10) if hasard.randf() < 0.6 else Color(0.75, 0.72, 0.65)
	for x: float in [-0.14, 0.14]:
		for z: float in [-0.3, 0.3]:
			_piece(Vector3(x, 0.22, z), Vector3(0.04, 0.22, 0.04), Color(0.1, 0.1, 0.1))
	_piece(Vector3(0, 0.68, 0), Vector3(0.27, 0.27, 0.45), laine)
	if broute:
		_piece(Vector3(0, 0.36, 0.55), Vector3(0.09, 0.17, 0.11), tete, 0.3)
	else:
		_piece(Vector3(0, 0.86, 0.56), Vector3(0.09, 0.11, 0.17), tete, 0.3)


# Cheval : longues pattes, cou relevé (ou tendu vers l'herbe), crinière et queue sombres.
func _cheval(robe: Color, broute: bool) -> void:
	var crins := robe * 0.4
	for x: float in [-0.19, 0.19]:
		for z: float in [-0.55, 0.55]:
			_piece(Vector3(x, 0.5, z), Vector3(0.06, 0.5, 0.06), robe)
	_piece(Vector3(0, 1.32, 0), Vector3(0.3, 0.32, 0.75), robe)
	_piece(Vector3(0, 1.15, -0.8), Vector3(0.05, 0.38, 0.05), crins, -0.3)   # queue
	if broute:
		_piece(Vector3(0, 1.05, 0.95), Vector3(0.11, 0.42, 0.14), robe, 1.1)
		_piece(Vector3(0, 0.45, 1.32), Vector3(0.1, 0.27, 0.12), robe, 0.2)
	else:
		_piece(Vector3(0, 1.72, 0.85), Vector3(0.11, 0.38, 0.15), robe, 0.55)
		_piece(Vector3(0, 1.74, 0.7), Vector3(0.025, 0.36, 0.08), crins, 0.55)    # crinière
		_piece(Vector3(0, 1.98, 1.15), Vector3(0.1, 0.12, 0.28), robe, 0.7)
