# Lecture des tuiles vectorielles (format « Mapbox Vector Tile », MVT : ce que servent OpenFreeMap et les
# autres fournisseurs de cartes OpenStreetMap). Logique pure, sans nœud ni réseau : des octets en entrée,
# des objets en sortie. Une tuile est un message « protobuf » (nombres codés sur 1 à 10 octets, textes
# précédés de leur longueur) qui contient des couches (water, waterway, landcover…), chacune avec ses objets.
# Un objet = numéro OSM, genre (1 point, 2 ligne, 3 surface), étiquettes (class = lake…), géométrie en
# points de la tuile (0 à « étendue », 4096 en général ; y vers le sud). Les couches non voulues sont sautées.
extends RefCounted

enum { POINT = 1, LIGNE = 2, SURFACE = 3 }             # genres d'objets


## Couches voulues d'une tuile : { nom: {"etendue": int, "objets": [objet…]} } ;
## objet = {"id": int, "genre": int, "tags": Dictionary, "geometrie": [PackedVector2Array…]}.
## Pour une surface, chaque PackedVector2Array est un anneau fermé (contour ou trou) ; pour une ligne, un tracé.
static func lire(octets: PackedByteArray, voulues: PackedStringArray) -> Dictionary:
	var couches := {}
	var i := 0
	var fin := octets.size()
	while i < fin:
		var cle := _varint(octets, i)                  # [valeur, position suivante]
		i = cle[1]
		var champ: int = cle[0] >> 3
		var type: int = cle[0] & 7
		if champ == 3 and type == 2:                   # une couche
			var l := _varint(octets, i)
			var debut: int = l[1]
			var taille: int = l[0]
			i = debut + taille
			var nom := _nom_couche(octets, debut, debut + taille)
			if nom in voulues:
				couches[nom] = _couche(octets, debut, debut + taille)
		else:
			i = _sauter(octets, i, type)
	return couches


# Nom d'une couche (champ 1), sans lire le reste.
static func _nom_couche(o: PackedByteArray, i: int, fin: int) -> String:
	while i < fin:
		var cle := _varint(o, i)
		i = cle[1]
		if cle[0] == (1 << 3 | 2):
			var l := _varint(o, i)
			return o.slice(l[1], l[1] + l[0]).get_string_from_utf8()
		i = _sauter(o, i, cle[0] & 7)
	return ""


# Une couche : étendue, clés, valeurs, puis les objets (lus à la fin, quand clés et valeurs sont connues).
static func _couche(o: PackedByteArray, i: int, fin: int) -> Dictionary:
	var cles: Array[String] = []
	var valeurs: Array = []
	var etendue := 4096
	var objets_bruts: Array[Vector2i] = []             # (début, fin) de chaque objet
	while i < fin:
		var cle := _varint(o, i)
		i = cle[1]
		var champ: int = cle[0] >> 3
		var type: int = cle[0] & 7
		if type == 2:
			var l := _varint(o, i)
			var d: int = l[1]
			var f: int = d + l[0]
			if champ == 2:
				objets_bruts.append(Vector2i(d, f))
			elif champ == 3:
				cles.append(o.slice(d, f).get_string_from_utf8())
			elif champ == 4:
				valeurs.append(_valeur(o, d, f))
			i = f
		elif champ == 5 and type == 0:
			var e := _varint(o, i)
			etendue = e[0]
			i = e[1]
		else:
			i = _sauter(o, i, type)
	var objets: Array = []
	for b: Vector2i in objets_bruts:
		objets.append(_objet(o, b.x, b.y, cles, valeurs))
	return {"etendue": etendue, "objets": objets}


# Une valeur d'étiquette : texte, nombre ou vrai/faux.
static func _valeur(o: PackedByteArray, i: int, fin: int) -> Variant:
	var v: Variant = null
	while i < fin:
		var cle := _varint(o, i)
		i = cle[1]
		var champ: int = cle[0] >> 3
		var type: int = cle[0] & 7
		if champ == 1 and type == 2:                   # texte
			var l := _varint(o, i)
			v = o.slice(l[1], l[1] + l[0]).get_string_from_utf8()
			i = l[1] + l[0]
		elif champ == 2 and type == 5:                 # nombre à virgule (4 octets)
			v = o.decode_float(i)
			i += 4
		elif champ == 3 and type == 1:                 # nombre à virgule (8 octets)
			v = o.decode_double(i)
			i += 8
		elif type == 0:                                # entier (4, 5 : tel quel ; 6 : zigzag ; 7 : vrai/faux)
			var n := _varint(o, i)
			i = n[1]
			if champ == 6:
				v = _zigzag(n[0])
			elif champ == 7:
				v = n[0] != 0
			else:
				v = n[0]
		else:
			i = _sauter(o, i, type)
	return v


# Un objet : numéro, étiquettes, genre, géométrie.
static func _objet(o: PackedByteArray, i: int, fin: int, cles: Array[String], valeurs: Array) -> Dictionary:
	var id := 0
	var genre := 0
	var tags := {}
	var commandes := PackedInt64Array()
	while i < fin:
		var cle := _varint(o, i)
		i = cle[1]
		var champ: int = cle[0] >> 3
		var type: int = cle[0] & 7
		if champ == 1 and type == 0:
			var n := _varint(o, i)
			id = n[0]
			i = n[1]
		elif champ == 3 and type == 0:
			var n := _varint(o, i)
			genre = n[0]
			i = n[1]
		elif (champ == 2 or champ == 4) and type == 2:  # suites de nombres serrées (étiquettes, géométrie)
			var l := _varint(o, i)
			var j: int = l[1]
			var f: int = j + l[0]
			var nombres := PackedInt64Array()
			while j < f:
				var n := _varint(o, j)
				nombres.append(n[0])
				j = n[1]
			if champ == 2:
				for t: int in range(0, nombres.size() - 1, 2):
					if nombres[t] < cles.size() and nombres[t + 1] < valeurs.size():
						tags[cles[nombres[t]]] = valeurs[nombres[t + 1]]
			else:
				commandes = nombres
			i = f
		else:
			i = _sauter(o, i, type)
	return {"id": id, "genre": genre, "tags": tags, "geometrie": _geometrie(commandes, genre)}


## Logique pure : commandes de dessin d'un objet → tracés (lignes) ou anneaux fermés (surfaces).
## 1 = aller à (sans tracer), 2 = tracer jusqu'à, 7 = refermer ; positions relatives, codées en zigzag.
static func _geometrie(c: PackedInt64Array, genre: int) -> Array:
	var traces: Array = []
	var courant := PackedVector2Array()
	var x := 0
	var y := 0
	var i := 0
	while i < c.size():
		var commande := int(c[i]) & 7
		var nombre := int(c[i]) >> 3
		i += 1
		if commande == 7:                              # refermer : on revient au premier point
			if courant.size() > 0:
				courant.append(courant[0])
			continue
		for _n: int in nombre:
			if i + 1 >= c.size():
				break                                  # géométrie tronquée : on garde ce qu'on a
			x += _zigzag(c[i])
			y += _zigzag(c[i + 1])
			i += 2
			if commande == 1:                          # nouveau tracé
				if courant.size() > 0:
					traces.append(courant)
				courant = PackedVector2Array()
			courant.append(Vector2(x, y))
	if courant.size() > 0:
		traces.append(courant)
	if genre == SURFACE:
		return traces.filter(func(t: PackedVector2Array) -> bool: return t.size() >= 4)
	return traces


# Nombre codé sur 1 à 10 octets (7 bits par octet) : [valeur, position suivante].
static func _varint(o: PackedByteArray, i: int) -> Array[int]:
	var v := 0
	var decalage := 0
	while i < o.size():
		var b := o[i]
		i += 1
		v |= (b & 0x7f) << decalage
		decalage += 7
		if b < 0x80:
			break
	return [v, i]


# Zigzag : 0, -1, 1, -2… codés 0, 1, 2, 3…
static func _zigzag(n: int) -> int:
	return (n >> 1) ^ -(n & 1)


# Saute un champ qu'on ne lit pas.
static func _sauter(o: PackedByteArray, i: int, type: int) -> int:
	match type:
		0:
			return _varint(o, i)[1]
		1:
			return i + 8
		2:
			var l := _varint(o, i)
			return l[1] + l[0]
		5:
			return i + 4
	return o.size()                                    # type inconnu : on s'arrête
