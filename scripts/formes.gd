# Petites formes simples (pavés, troncs de cône) pour fabriquer des objets par script :
# lampadaires, voitures, bancs, poteaux… Chaque Formes remplit une surface (SurfaceTool),
# avec la couleur dans les sommets. « t » place l'objet en cours dans le monde (pied, cap, inclinaison).
extends RefCounted

## Placement de l'objet en cours : les coordonnées données aux fonctions sont dans son repère.
var t := Transform3D.IDENTITY
var _st := SurfaceTool.new()
var _vide := true                   # rien d'ajouté depuis le dernier commencer()


## Commence une nouvelle surface vide.
func commencer() -> void:
	_st.clear()
	_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_vide = true


## Ajoute la surface à un maillage (avec sa matière) ; ne fait rien si elle est vide. Renvoie vrai si ajoutée.
func ajouter_a(maillage: ArrayMesh, matiere: Material) -> bool:
	if _vide:
		return false
	_st.set_material(matiere)
	_st.commit(maillage)
	return true


## Tronc de cône de a à b (rayons r0 en a et r1 en b), à « cotes » faces, couvercle en haut,
## et en bas si « fond » est vrai (objet vu d'en dessous).
func cylindre(a: Vector3, b: Vector3, r0: float, r1: float, cotes: int, couleur: Color, fond := false) -> void:
	var axe := (b - a).normalized()
	var u := axe.cross(Vector3.FORWARD if absf(axe.z) < 0.9 else Vector3.RIGHT).normalized()   # perpendiculaire à l'axe
	var v := axe.cross(u)
	var decale := 0.0 if cotes == 3 else PI / cotes        # carré bien droit ; triangle pointe en haut (panneau)
	for i in cotes:
		var t0 := TAU * i / cotes + decale
		var t1 := TAU * (i + 1) / cotes + decale
		var d0 := u * cos(t0) + v * sin(t0)                 # direction d'un bord de la face
		var d1 := u * cos(t1) + v * sin(t1)
		var n := (d0 + d1).normalized()                     # normale de la face (faces plates)
		triangle(a + d0 * r0, b + d0 * r1, b + d1 * r1, n, couleur)
		triangle(a + d0 * r0, b + d1 * r1, a + d1 * r0, n, couleur)
		if r1 > 0.0:
			triangle(b, b + d1 * r1, b + d0 * r1, axe, couleur)    # couvercle
		if fond and r0 > 0.0:
			triangle(a, a + d0 * r0, a + d1 * r0, -axe, couleur)   # fond


## Pavé centré en c, de demi-côtés d. « sans_dessous » : pas de face du bas (posé au sol, jamais vue).
func pave(c: Vector3, d: Vector3, couleur: Color, sans_dessous := false) -> void:
	for axe in 3:
		for signe: float in [-1.0, 1.0]:
			if sans_dessous and axe == 1 and signe < 0.0:
				continue
			var n := Vector3.ZERO
			n[axe] = signe                                  # normale de cette face
			var u := Vector3.ZERO
			u[(axe + 1) % 3] = d[(axe + 1) % 3]
			var v := Vector3.ZERO
			v[(axe + 2) % 3] = d[(axe + 2) % 3]
			var centre := c + n * d[axe]
			triangle(centre - u - v, centre + u - v, centre + u + v, n, couleur)
			triangle(centre - u - v, centre + u + v, centre - u + v, n, couleur)


## Quadrilatère a-b-c-d (dans l'ordre du tour), tourné vers n.
func quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, n: Vector3, couleur: Color) -> void:
	triangle(a, b, c, n, couleur)
	triangle(a, c, d, n, couleur)


## Un triangle placé par t, tourné vers sa normale n (l'ordre des sommets est corrigé si besoin).
func triangle(a: Vector3, b: Vector3, c: Vector3, n: Vector3, couleur: Color) -> void:
	var nm := (t.basis * n).normalized()                    # normale dans le monde
	var pa := t * a
	var pb := t * b
	var pc := t * c
	if (pb - pa).cross(pc - pa).dot(nm) > 0.0:
		var e := pb                                         # Godot dessine les faces dans le sens des aiguilles d'une montre
		pb = pc
		pc = e
	for p: Vector3 in [pa, pb, pc]:
		_st.set_color(couleur)
		_st.set_normal(nm)
		_st.add_vertex(p)
	_vide = false


## Triangle aux normales lissées (une normale par sommet), placé par t ; l'ordre des sommets est
## corrigé d'après la normale moyenne. Sert aux surfaces courbes (coque du voilier).
func triangle_lisse(a: Vector3, b: Vector3, c: Vector3, na: Vector3, nb: Vector3, nc: Vector3, couleur: Color) -> void:
	var pa := t * a
	var pb := t * b
	var pc := t * c
	var ma := (t.basis * na).normalized()                   # normales dans le monde
	var mb := (t.basis * nb).normalized()
	var mc := (t.basis * nc).normalized()
	if (pb - pa).cross(pc - pa).dot(ma + mb + mc) > 0.0:    # mauvais sens : on échange b et c
		var e := pb
		pb = pc
		pc = e
		var m := mb
		mb = mc
		mc = m
	for i in 3:
		_st.set_color(couleur)
		_st.set_normal([ma, mb, mc][i])
		_st.add_vertex([pa, pb, pc][i])
	_vide = false
