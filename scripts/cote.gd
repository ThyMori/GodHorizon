# Forme des côtes : plages en pente douce, côtes rocheuses plus raides, falaises gardées.
# Le relief des tuiles (environ 12 m par point, lissé) ne sait pas dessiner une plage : il laissait
# des marches et des trous au bord de l'eau. On calcule donc, d'après la carte d'occupation
# (OpenStreetMap), la distance de chaque endroit au trait de côte, tous les 8 m, et le genre de rivage
# le plus proche (sable ou vase = plage ; mer directe ou rochers = côte raide). Puis profil() donne
# l'altitude « corrigée » : le trait de côte d'OpenStreetMap est la limite des plus hautes mers,
# il est donc posé à la hauteur de la marée haute ; côté terre le sol ne descend jamais en dessous
# (pas de trou) ; côté mer, l'estran descend en pente douce (2 % sur le sable, 9 % sur les rochers,
# avec des blocs), puis rejoint le fond réel au large. Une falaise du relief réel reste une falaise.
# Le calcul de la carte des distances se fait dans un fil à part (moins d'une seconde).
extends RefCounted

# Numéros des sols, les mêmes que dans occupation.gd (qui charge ce script : pas de chargement croisé).
const SOL_ZONE_HUMIDE := 7
const SOL_SABLE := 8
const SOL_ROCHE := 9
const SOL_EAU := 10
const SOL_MER := 14
const SOL_INCONNU := 255
const PAS := 8.0                   # mètres entre deux points de la carte des distances
const PORTEE := 300.0              # au-delà de 300 m de la côte, le relief réel reprend tout
const PENTE_PLAGE := 0.02          # estran de sable : 2 cm par mètre (une plage bretonne à marée basse)
const PENTE_ROCHE := 0.09          # côte rocheuse ou quai : 9 cm par mètre
const PENTE_DUNE := 0.035          # haut de plage, vers la dune

## Hauteur de la marée haute du lieu (m) : le trait de côte est posé juste au-dessus.
## Réglée par terrain.gd d'après la série de marée d'Open-Meteo (0,8 m tant qu'elle manque).
var haute_mer := 0.8

var _n := 0                        # points par côté de la carte des distances (0 = pas encore calculée)
var _origine := Vector2.ZERO       # coin nord-ouest (x, z en mètres)
var _signee := PackedFloat32Array()   # distance au trait de côte (m) : positive à terre, négative en mer
var _plage := PackedFloat32Array()    # genre du rivage le plus proche : 1 = plage, 0 = côte raide
var _poids := PackedFloat32Array()    # 1 = profil appliqué, 0 = relief réel seul (sol inconnu, rivière, loin)
var _estuaire := PackedFloat32Array() # 1 = rivière reliée à la mer (estuaire) : profil seulement si elle est basse


## Altitude corrigée en un point (x, z) dont le relief réel vaut « reel ». Hors de la carte : reel.
func profil(x: float, z: float, reel: float) -> float:
	if _n == 0 or is_nan(reel):
		return reel
	var u := (x - _origine.x) / PAS - 0.5                  # position en points de la carte (centres des cases)
	var v := (z - _origine.y) / PAS - 0.5
	if u < 0.0 or v < 0.0 or u >= _n - 1 or v >= _n - 1:
		return reel
	var i := int(u)
	var j := int(v)
	var fu := u - i
	var fv := v - j
	var a := j * _n + i                                    # les quatre points autour
	var poids := _bilineaire(_poids, a, fu, fv)
	if poids <= 0.001:
		return reel                                        # loin de la côte, ou sol inconnu : relief réel
	# Rivière reliée à la mer : estuaire seulement là où le relief réel est bas (pas la rivière en amont).
	poids *= 1.0 - _bilineaire(_estuaire, a, fu, fv) * smoothstep(2.0, 5.0, reel)
	var d := _bilineaire(_signee, a, fu, fv)
	var plage := _bilineaire(_plage, a, fu, fv)
	return lerpf(reel, _forme(x, z, reel, d, plage), poids)


# Interpolation entre les quatre points d'une case (a = coin nord-ouest).
func _bilineaire(t: PackedFloat32Array, a: int, fu: float, fv: float) -> float:
	var haut := lerpf(t[a], t[a + 1], fu)
	var bas := lerpf(t[a + _n], t[a + _n + 1], fu)
	return lerpf(haut, bas, fv)


# Altitude d'après la distance à la côte d (m, positive à terre) et le genre de rivage (1 = plage).
func _forme(x: float, z: float, reel: float, d: float, plage: float) -> float:
	var cote := haute_mer + 0.15                           # le trait de côte : juste au-dessus des plus hautes mers
	if d >= 0.0:
		# Terre : jamais sous la marée haute près du rivage (sinon un trou où la mer ne vient pas).
		var plancher := cote + 0.02 * minf(d, 40.0)
		var libre := lerpf(maxf(reel, plancher), reel, smoothstep(40.0, 80.0, d))
		# Plage : haut de plage en pente douce jusqu'à la dune, même si le relief lissé y montait d'un coup.
		var haut_plage := cote + PENTE_DUNE * d
		return lerpf(libre, haut_plage, plage * (1.0 - smoothstep(20.0, 90.0, d)))
	var e := -d                                            # distance en mer
	var pente := lerpf(PENTE_ROCHE, PENTE_PLAGE, plage)
	var estran := maxf(cote - e * pente, cote - 40.0)      # l'estran descend vers le large
	# Plus loin : jamais moins profond que l'estran (bancs inventés par le relief lissé effacés)…
	var h := lerpf(estran, minf(estran, reel), smoothstep(40.0, 140.0, e))
	# … et au large, le fond réel.
	return lerpf(h, reel, smoothstep(PORTEE - 100.0, PORTEE, e))


## Calcule la carte des distances d'après une carte d'occupation (RGB8, numéro du sol dans le rouge),
## de « cote » points à « pas » mètres, coin nord-ouest « origine ». À lancer dans un fil à part.
## Renvoie [n, origine, signée, plage, poids], à donner ensuite à publier().
@warning_ignore("integer_division")
static func preparer(img: Image, origine: Vector2, cote: int, pas: float) -> Array:
	var saut := int(PAS / pas)                             # points de la carte d'occupation par case de 8 m
	var n := cote / saut
	var octets := img.get_data()                           # 3 octets par point (rouge, vert, bleu)
	var sol := PackedByteArray()
	sol.resize(n * n)
	for j in n:
		for i in n:
			sol[j * n + i] = octets[((j * saut + saut / 2) * cote + i * saut + saut / 2) * 3]   # sol au milieu de la case
	# 1. Côté mer (« bas ») : la mer, et les plages, rochers et vasières qui la touchent (l'estran),
	#    trouvés de proche en proche à partir de la mer.
	var genre := PackedByteArray()                         # 0 = terre, 1 = mer ou estran, 2 = inconnu ou eau douce, 3 = estuaire
	genre.resize(n * n)
	var file := PackedInt32Array()
	for k in n * n:
		var s := sol[k]
		if s == SOL_MER:
			genre[k] = 1
			file.append(k)
		elif s == SOL_INCONNU or s == SOL_EAU:
			genre[k] = 2
	var tete := 0
	while tete < file.size():
		var k := file[tete]
		tete += 1
		var i := k % n
		var j := k / n
		for v: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var ii := i + v.x
			var jj := j + v.y
			if ii < 0 or jj < 0 or ii >= n or jj >= n:
				continue
			var q := jj * n + ii
			if genre[q] == 0 and (sol[q] == SOL_SABLE or sol[q] == SOL_ROCHE or sol[q] == SOL_ZONE_HUMIDE):
				genre[q] = 1                               # estran relié à la mer
				file.append(q)
			elif genre[q] == 2 and sol[q] == SOL_EAU:
				genre[q] = 3                               # rivière reliée à la mer (estuaire, chenal dans la baie)
				file.append(q)
	# 2. Points de départ : la terre qui touche le côté mer. Plage si elle touche du sable ou de la vase.
	var dist := PackedFloat32Array()
	dist.resize(n * n)
	dist.fill(1e9)
	var plage := PackedFloat32Array()
	plage.resize(n * n)
	for j in n:
		for i in n:
			var k := j * n + i
			if genre[k] != 0:
				continue
			var touche := false
			var sable := 0.0
			for v: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				var ii := i + v.x
				var jj := j + v.y
				if ii < 0 or jj < 0 or ii >= n or jj >= n:
					continue
				var q := jj * n + ii
				if genre[q] == 1 or genre[q] == 3:
					touche = true
					if sol[q] == SOL_SABLE or sol[q] == SOL_ZONE_HUMIDE:
						sable = 1.0
			if touche:
				dist[k] = 0.0
				plage[k] = sable
	# 3. Distance à ces points (deux passages, diagonales comprises), le genre du rivage suit.
	var diag := PAS * sqrt(2.0)
	for j in n:
		for i in n:
			var k := j * n + i
			if i > 0:
				_essayer(dist, plage, k, k - 1, PAS)
			if j > 0:
				_essayer(dist, plage, k, k - n, PAS)
				if i > 0:
					_essayer(dist, plage, k, k - n - 1, diag)
				if i < n - 1:
					_essayer(dist, plage, k, k - n + 1, diag)
	for j in range(n - 1, -1, -1):
		for i in range(n - 1, -1, -1):
			var k := j * n + i
			if i < n - 1:
				_essayer(dist, plage, k, k + 1, PAS)
			if j < n - 1:
				_essayer(dist, plage, k, k + n, PAS)
				if i < n - 1:
					_essayer(dist, plage, k, k + n + 1, diag)
				if i > 0:
					_essayer(dist, plage, k, k + n - 1, diag)
	# 4. Distance signée (le trait de côte passe entre deux cases) et poids du profil.
	var signee := PackedFloat32Array()
	signee.resize(n * n)
	var poids := PackedFloat32Array()
	poids.resize(n * n)
	var estuaire := PackedFloat32Array()
	estuaire.resize(n * n)
	var bord := PORTEE / PAS                               # près du bord de la carte, la côte peut être plus loin
	for j in n:
		for i in n:
			var k := j * n + i
			var d := dist[k]
			var en_mer := genre[k] == 1 or genre[k] == 3
			signee[k] = clampf(-(d - PAS * 0.5) if en_mer else d + PAS * 0.5, -PORTEE, PORTEE)
			estuaire[k] = 1.0 if genre[k] == 3 else 0.0
			var marge := float(mini(mini(i, j), mini(n - 1 - i, n - 1 - j)))
			poids[k] = 0.0 if genre[k] == 2 or d >= PORTEE else smoothstep(0.0, bord, marge)
	# 5. Genre du rivage et poids adoucis (7 cases, environ 56 m) : pas de cassure entre plage et rochers.
	plage = _flou(plage, n, 3)
	poids = _flou(poids, n, 1)
	estuaire = _flou(estuaire, n, 1)
	# 6. Image pour la mer (distance et confiance côte à côte) : les vagues tournent vers le rivage.
	var rg := PackedFloat32Array()
	rg.resize(n * n * 2)
	for k in n * n:
		rg[k * 2] = signee[k]
		rg[k * 2 + 1] = poids[k] if absf(signee[k]) < PORTEE - 1.0 else 0.0
	return [n, origine, signee, plage, poids, rg, estuaire]


# Un passage de la distance : le point k peut-il être plus proche de la côte en passant par q ?
static func _essayer(dist: PackedFloat32Array, plage: PackedFloat32Array, k: int, q: int, pas: float) -> void:
	var d := dist[q] + pas
	if d < dist[k]:
		dist[k] = d
		plage[k] = plage[q]                                # même rivage que le voisin


# Flou en boîte (rayon r cases), d'abord en largeur puis en hauteur.
static func _flou(t: PackedFloat32Array, n: int, r: int) -> PackedFloat32Array:
	var a := PackedFloat32Array()
	a.resize(n * n)
	for j in n:
		var somme := 0.0
		for i in range(-r, r + 1):
			somme += t[j * n + clampi(i, 0, n - 1)]
		for i in n:
			a[j * n + i] = somme / (2 * r + 1)
			somme += t[j * n + mini(i + r + 1, n - 1)] - t[j * n + maxi(i - r, 0)]
	var b := PackedFloat32Array()
	b.resize(n * n)
	for i in n:
		var somme := 0.0
		for j in range(-r, r + 1):
			somme += a[clampi(j, 0, n - 1) * n + i]
		for j in n:
			b[j * n + i] = somme / (2 * r + 1)
			somme += a[mini(j + r + 1, n - 1) * n + i] - a[maxi(j - r, 0) * n + i]
	return b


## Remplace la carte des distances par celle que preparer() a calculée.
## Donne aussi la carte aux matières de la mer et des embruns (vagues.gdshaderinc).
func publier(r: Array, matieres: Array) -> void:
	_origine = r[1]
	_signee = r[2]
	_plage = r[3]
	_poids = r[4]
	_estuaire = r[6]
	_n = r[0]
	var rg: PackedFloat32Array = r[5]
	var image := Image.create_from_data(_n, _n, false, Image.FORMAT_RGF, rg.to_byte_array())
	var texture := ImageTexture.create_from_image(image)
	for m: ShaderMaterial in matieres:
		m.set_shader_parameter("carte_cote", texture)
		m.set_shader_parameter("origine_cote", _origine + Vector2.ONE * PAS * 0.5)   # centre du premier point
		m.set_shader_parameter("pas_cote", PAS)
		m.set_shader_parameter("cote_cote", _n)
		m.set_shader_parameter("cote_prete", true)


## Oublie la carte (téléportation : les coordonnées du monde changent).
func vider(matieres: Array) -> void:
	_n = 0
	haute_mer = 0.8
	for m: ShaderMaterial in matieres:
		m.set_shader_parameter("cote_prete", false)
