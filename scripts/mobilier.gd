# Fabrique le mobilier urbain d'un morceau de terrain, le long des routes d'OpenStreetMap
# (occupation.rues_dans), avec le même mélange que les maisons (réel, médiéval, post-apo selon le quartier) :
# - rues de quartier : voitures garées le long du trottoir, poubelles à roulettes, bancs ;
#   dans les vieux centres, des charrettes et des tonneaux remplacent une partie des voitures ;
#   près des zones commerciales, voitures abandonnées (rouillées, sans roues, de travers, brûlées) ;
# - routes de campagne : poteaux électriques en bois et leurs fils ;
# - routes en ville : panneaux au début et à la fin de la route.
# Tout le morceau tient dans un seul maillage à deux surfaces : mat (0) et brillant (1, carrosseries et vitres).
extends RefCounted

const OCC := preload("res://scripts/occupation.gd")   # numéros des sols, largeur des rues
const FORMES := preload("res://scripts/formes.gd")    # pavés et troncs de cône
const LAMPADAIRES := preload("res://scripts/lampadaires.gd")   # quartier d'un point (vieux centre, zone commerciale)
const MARGE_CARREFOUR := 12.0      # pas de voiture garée à moins de 12 m du bout d'une rue (carrefours)
# Couleurs de voitures courantes (blanc, gris, argent, noir, bleu nuit, rouge, beige), un peu ternies.
const CARROSSERIES := [Color(0.82, 0.82, 0.80), Color(0.45, 0.46, 0.47), Color(0.62, 0.63, 0.64), Color(0.08, 0.08, 0.09),
	Color(0.12, 0.17, 0.30), Color(0.50, 0.08, 0.07), Color(0.62, 0.57, 0.46), Color(0.25, 0.30, 0.27)]
const VITRE := Color(0.06, 0.07, 0.08)
const PNEU := Color(0.05, 0.05, 0.05)
const ROUILLE := Color(0.36, 0.20, 0.11)
const BOIS := Color(0.36, 0.25, 0.16)
const BOIS_GRIS := Color(0.38, 0.34, 0.29)        # bois de poteau vieilli
const FER := Color(0.12, 0.12, 0.12)
const POUBELLES := [Color(0.16, 0.30, 0.18), Color(0.30, 0.31, 0.32), Color(0.62, 0.52, 0.12)]   # vert, gris, jaune (tri)

## Matière mate (bois, pneus, rouille…), couleur des sommets.
var matiere_mate := StandardMaterial3D.new()
## Matière brillante (carrosseries, vitres), couleur des sommets.
var matiere_brillante := StandardMaterial3D.new()

var _mat = FORMES.new()
var _brillant = FORMES.new()
var _hauteur_sol: Callable
var _classe: Callable


func _init() -> void:
	for m: StandardMaterial3D in [matiere_mate, matiere_brillante]:
		m.vertex_color_use_as_albedo = true            # la couleur vient des sommets
		m.vertex_color_is_srgb = true
	matiere_mate.roughness = 0.85
	matiere_brillante.roughness = 0.3
	matiere_brillante.metallic = 0.25


## Construit le mobilier du morceau dont le coin nord-ouest est (x0, z0). null s'il n'y a rien.
## « pilote » (le terrain) : on lui rend la main entre deux routes (await pilote.souffler()).
func construire(rues: Array, reperes: Array, x0: float, z0: float, taille: float, hauteur_sol: Callable,
		classe: Callable, pilote = null) -> ArrayMesh:
	_hauteur_sol = hauteur_sol
	_classe = classe
	_mat.commencer()
	_brillant.commencer()
	var dedans := Rect2(x0, z0, taille, taille)
	for r in rues:
		var trace: PackedVector2Array = r[0]
		var largeur: float = r[1]
		var hasard := RandomNumberGenerator.new()
		hasard.seed = int(r[2]) * 7 + 3                    # même mobilier à chaque passage
		if is_equal_approx(largeur, OCC.LARGEUR_RUE):
			_rue(trace, largeur, reperes, dedans, hasard)
		elif largeur <= 5.0:
			_poteaux(trace, largeur, dedans, hasard)
		if largeur >= 7.0 or is_equal_approx(largeur, OCC.LARGEUR_RUE):
			_panneaux(trace, largeur, dedans, hasard)
		if pilote != null:
			await pilote.souffler()
	var maillage := ArrayMesh.new()
	var a: bool = _mat.ajouter_a(maillage, matiere_mate)
	var b: bool = _brillant.ajouter_a(maillage, matiere_brillante)
	return maillage if a or b else null


# Points réguliers le long d'un tracé : [[position, direction, distance depuis le début], …], tous les « pas » m.
func _jalons(trace: PackedVector2Array, pas: float, depart: float) -> Array:
	var liste := []
	var prochain := depart
	var parcouru := 0.0
	for i in trace.size() - 1:
		var a := trace[i]
		var b := trace[i + 1]
		var longueur := a.distance_to(b)
		if longueur < 0.01:
			continue
		var sens := (b - a) / longueur
		while prochain <= parcouru + longueur:
			liste.append([a + sens * (prochain - parcouru), sens, prochain])
			prochain += pas
		parcouru += longueur
	return liste


# Longueur totale d'un tracé.
func _longueur(trace: PackedVector2Array) -> float:
	var l := 0.0
	for i in trace.size() - 1:
		l += trace[i].distance_to(trace[i + 1])
	return l


# Place l'objet suivant : pied en p (x, z) posé sur le sol, +z local le long de « sens », penché si demandé.
func _placer(p: Vector2, sens: Vector2, inclinaison := Basis.IDENTITY, enfonce := 0.0) -> void:
	var y: float = _hauteur_sol.call(p.x, p.y) - enfonce
	var t := Transform3D(inclinaison * Basis(Vector3.UP, atan2(sens.x, sens.y)), Vector3(p.x, y, p.y))
	_mat.t = t
	_brillant.t = t


# ---------- Rues de quartier : voitures, charrettes, poubelles, bancs, tonneaux ----------
func _rue(trace: PackedVector2Array, largeur: float, reperes: Array, dedans: Rect2, hasard: RandomNumberGenerator) -> void:
	var total := _longueur(trace)
	for j in _jalons(trace, 6.0, 3.0):                     # une place de stationnement tous les 6 m
		var axe: Vector2 = j[0]
		var sens: Vector2 = j[1]
		var gauche := Vector2(sens.y, -sens.x)             # perpendiculaire à la rue
		for cote: float in [-1.0, 1.0]:
			var tirage := hasard.randf()                   # tirés même si rien n'est posé : suite stable
			var tirage2 := hasard.randf()
			var bord_route := axe + gauche * cote * (largeur * 0.5 - 0.95)   # voiture contre le trottoir
			var bord_trottoir := axe + gauche * cote * (largeur * 0.5 + OCC.LARGEUR_TROTTOIR - 0.4)   # côté maisons
			var q: Vector2 = LAMPADAIRES.quartier(bord_route, reperes)   # x vieux centre, y zone commerciale
			var loin_carrefour: bool = j[2] > MARGE_CARREFOUR and j[2] < total - MARGE_CARREFOUR
			var vers := sens if hasard.randf() < 0.8 else -sens   # la plupart garées dans le sens de la circulation
			# Voiture (moins dans les vieux centres), ou charrette dans un vieux centre.
			if loin_carrefour and dedans.has_point(bord_route) and _classe.call(bord_route.x, bord_route.y) == OCC.ROUTE:
				if tirage < 0.3 * (1.0 - 0.6 * q.x):
					var abandon := tirage2 < 0.08 + 0.6 * q.y
					_voiture(bord_route, vers, abandon, hasard)
				elif tirage < 0.3 * (1.0 - 0.6 * q.x) + 0.05 * q.x:
					_placer(bord_route, vers.rotated(hasard.randf_range(-0.2, 0.2)))
					_charrette()
			# Sur le trottoir, côté maisons : poubelle, banc, ou tonneaux (vieux centre).
			var ici: int = _classe.call(bord_trottoir.x, bord_trottoir.y)
			if not dedans.has_point(bord_trottoir) or ici == OCC.BATI or ici == OCC.EAU or ici == OCC.INCONNU:
				continue
			if tirage2 > 0.93:
				var renversee := hasard.randf() < 0.1 + 0.5 * q.y     # post-apo : couchée sur le flanc
				var penche := Basis(Vector3(sens.x, 0, sens.y), PI / 2) if renversee else Basis.IDENTITY   # couchée le long de la rue
				_placer(bord_trottoir, gauche * -cote, penche, -0.35 if renversee else 0.0)
				_poubelle(POUBELLES[hasard.randi() % POUBELLES.size()])
			elif tirage2 > 0.90 - 0.08 * q.x:
				_placer(bord_trottoir, gauche * -cote)        # le banc regarde la rue
				_banc(q.y > 0.5 and hasard.randf() < 0.5)
			elif tirage2 > 0.88 - 0.1 * q.x and q.x > 0.3:
				_placer(bord_trottoir, sens)
				_tonneaux(hasard)


# Voiture garée : caisse, habitacle, vitres, roues, feux. Abandonnée : rouillée ou brûlée, sans roues, de travers.
func _voiture(p: Vector2, sens: Vector2, abandon: bool, hasard: RandomNumberGenerator) -> void:
	var couleur: Color = CARROSSERIES[hasard.randi() % CARROSSERIES.size()]
	var longueur := hasard.randf_range(1.85, 2.25)         # demi-longueur : citadine à berline
	var largeur := hasard.randf_range(0.82, 0.9)
	var toit := hasard.randf_range(0.22, 0.32)             # monospace : habitacle plus haut
	var sur_roues := true
	var f = _brillant                                      # carrosserie brillante, ou mate si abandonnée
	if abandon:
		f = _mat
		var brulee := hasard.randf() < 0.25
		couleur = Color(0.09, 0.08, 0.08) if brulee else couleur.lerp(ROUILLE, hasard.randf_range(0.4, 0.85))
		sur_roues = hasard.randf() < 0.4
		var travers := sens.rotated(hasard.randf_range(-0.5, 0.5))   # garée de travers
		var penche := Basis(Vector3(travers.x, 0, travers.y), hasard.randf_range(-0.06, 0.06))
		_placer(p, travers, penche, 0.0 if sur_roues else 0.3)
	else:
		_placer(p, sens.rotated(hasard.randf_range(-0.03, 0.03)))
	f.pave(Vector3(0, 0.56, 0), Vector3(largeur, 0.32, longueur), couleur, true)          # caisse
	f.pave(Vector3(0, 0.88 + toit, -0.15 * longueur), Vector3(largeur - 0.06, toit, longueur * 0.5), couleur)   # habitacle
	var vitre := VITRE if not abandon or hasard.randf() < 0.5 else Color(0.02, 0.02, 0.02)
	f.pave(Vector3(0, 0.88 + toit * 0.95, -0.15 * longueur), Vector3(largeur - 0.05, toit * 0.72, longueur * 0.5 + 0.02), vitre)   # vitres
	if not abandon:                                        # phares et feux arrière
		for x: float in [-largeur + 0.18, largeur - 0.18]:
			_brillant.pave(Vector3(x, 0.66, longueur + 0.005), Vector3(0.13, 0.05, 0.01), Color(0.85, 0.85, 0.8))
			_brillant.pave(Vector3(x, 0.68, -longueur - 0.005), Vector3(0.13, 0.05, 0.01), Color(0.45, 0.04, 0.03))
	if sur_roues:
		for x: float in [-largeur + 0.02, largeur - 0.02]:
			for z: float in [-longueur + 0.55, longueur - 0.55]:
				_mat.cylindre(Vector3(x - 0.11 * signf(x), 0.31, z), Vector3(x + 0.03 * signf(x), 0.31, z), 0.31, 0.31, 10, PNEU)


# Charrette de bois à deux grandes roues, brancards vers l'avant.
func _charrette() -> void:
	_mat.pave(Vector3(0, 0.85, 0), Vector3(0.7, 0.05, 1.1), BOIS)                     # plateau
	for x: float in [-0.68, 0.68]:
		_mat.pave(Vector3(x, 1.05, 0), Vector3(0.03, 0.17, 1.1), BOIS * 0.9)        # ridelles
		_mat.cylindre(Vector3(x * 1.15 - 0.03, 0.65, 0.1), Vector3(x * 1.15 + 0.03, 0.65, 0.1), 0.65, 0.65, 12, BOIS * 0.7)   # roue
		_mat.pave(Vector3(x * 0.6, 0.75, 1.9), Vector3(0.035, 0.035, 0.9), BOIS)    # brancard
	_mat.pave(Vector3(0, 0.65, 0.1), Vector3(0.85, 0.04, 0.04), FER)                  # essieu


# Poubelle à roulettes (couvercle un peu plus sombre).
func _poubelle(couleur: Color) -> void:
	_mat.pave(Vector3(0, 0.5, 0), Vector3(0.3, 0.48, 0.34), couleur, true)
	_mat.pave(Vector3(0, 1.0, 0.02), Vector3(0.32, 0.025, 0.37), couleur * 0.75)


# Banc public : assise et dossier en lattes de bois, pieds en fonte. Cassé : dossier tombé, bois gris.
func _banc(casse: bool) -> void:
	var bois := BOIS_GRIS if casse else BOIS
	for x: float in [-0.7, 0.7]:
		_mat.pave(Vector3(x, 0.22, 0), Vector3(0.03, 0.22, 0.2), FER)                # pieds
	_mat.pave(Vector3(0, 0.45, 0), Vector3(0.85, 0.025, 0.2), bois)                   # assise
	if casse:
		_mat.pave(Vector3(0.2, 0.04, -0.45), Vector3(0.85, 0.15, 0.02), bois)         # dossier tombé derrière
	else:
		_mat.pave(Vector3(0, 0.75, -0.2), Vector3(0.85, 0.15, 0.02), bois)            # dossier


# Deux ou trois tonneaux cerclés de fer.
func _tonneaux(hasard: RandomNumberGenerator) -> void:
	for i in hasard.randi_range(2, 3):
		var c := Vector3(hasard.randf_range(-0.3, 0.3), 0, i * 0.7 - 0.7)
		_mat.cylindre(c, c + Vector3(0, 0.9, 0), 0.3, 0.3, 10, BOIS)
		for h: float in [0.15, 0.72]:
			_mat.cylindre(c + Vector3(0, h, 0), c + Vector3(0, h + 0.04, 0), 0.31, 0.31, 10, FER)


# ---------- Routes de campagne : poteaux électriques en bois et leurs fils ----------
func _poteaux(trace: PackedVector2Array, largeur: float, dedans: Rect2, hasard: RandomNumberGenerator) -> void:
	if hasard.randf() < 0.35:
		return                                             # pas de ligne le long de toutes les routes
	var cote := 1.0 if hasard.randf() < 0.5 else -1.0
	var precedent = null                                   # haut du poteau précédent (pour les fils), s'il existe
	for j in _jalons(trace, 45.0, hasard.randf_range(5.0, 40.0)):
		var sens: Vector2 = j[1]
		var gauche := Vector2(sens.y, -sens.x)
		var p: Vector2 = j[0] + gauche * cote * (largeur * 0.5 + 2.5)
		var ici: int = _classe.call(p.x, p.y)
		if ici == OCC.BATI or ici == OCC.EAU or ici == OCC.ROUTE:
			precedent = null                               # pas de poteau ici : la ligne repart du suivant
			continue
		var y: float = _hauteur_sol.call(p.x, p.y)
		var haut := Vector3(p.x, y + 7.6, p.y)            # bras du poteau
		if dedans.has_point(p):
			_placer(p, sens, Basis.IDENTITY, 0.3)
			_mat.cylindre(Vector3.ZERO, Vector3(0, 8.1, 0), 0.14, 0.1, 7, BOIS_GRIS)
			_mat.pave(Vector3(0, 7.6, 0), Vector3(0.7, 0.05, 0.05), BOIS_GRIS)  # traverse
			if precedent != null:
				_fils(precedent, haut, Vector3(gauche.x, 0, gauche.y))
		precedent = haut


# Deux fils qui pendent entre deux poteaux (flèche de 60 cm), en 4 segments.
func _fils(a: Vector3, b: Vector3, travers: Vector3) -> void:
	for d: float in [-0.55, 0.55]:
		var pa := a + travers * d
		var pb := b + travers * d
		var avant := pa
		for i in range(1, 5):
			var s := i / 4.0
			var p := pa.lerp(pb, s) - Vector3(0, 0.6 * 4.0 * s * (1.0 - s), 0)   # parabole
			var milieu := (avant + p) * 0.5
			var vers := p - avant
			if vers.length() > 0.1:
				_mat.t = Transform3D(Basis.looking_at(vers.normalized(), Vector3.UP if absf(vers.normalized().y) < 0.99 else Vector3.RIGHT), milieu)
				_mat.pave(Vector3.ZERO, Vector3(0.012, 0.012, vers.length() * 0.5), FER)
			avant = p


# ---------- Panneaux au début et à la fin des routes en ville ----------
func _panneaux(trace: PackedVector2Array, largeur: float, dedans: Rect2, hasard: RandomNumberGenerator) -> void:
	if trace.size() < 2:
		return
	for bout: int in [0, 1]:
		if hasard.randf() < 0.5:
			continue
		var a: Vector2 = trace[0] if bout == 0 else trace[trace.size() - 1]
		var b: Vector2 = trace[1] if bout == 0 else trace[trace.size() - 2]
		var sens := (b - a).normalized()                   # vers l'intérieur de la route
		var gauche := Vector2(sens.y, -sens.x)
		var p := a + sens * 9.0 - gauche * (largeur * 0.5 + 1.0)   # à droite en entrant
		var ici: int = _classe.call(p.x, p.y)
		if not dedans.has_point(p) or ici == OCC.BATI or ici == OCC.EAU or ici == OCC.INCONNU:
			continue
		_placer(p, -sens, Basis(Vector3.UP, 0.0) if hasard.randf() < 0.85 else Basis(Vector3(sens.x, 0, sens.y), 0.25), 0.3)
		_mat.cylindre(Vector3.ZERO, Vector3(0, 2.6, 0), 0.03, 0.03, 6, Color(0.5, 0.5, 0.5))   # poteau
		var genre := hasard.randi() % 3
		var y := 2.35
		if genre == 0:                                     # rond rouge et blanc (limitation, interdiction)
			_mat.cylindre(Vector3(0, y, 0.04), Vector3(0, y, 0.07), 0.33, 0.33, 14, Color(0.6, 0.06, 0.05))
			_mat.cylindre(Vector3(0, y, 0.07), Vector3(0, y, 0.08), 0.25, 0.25, 14, Color(0.85, 0.85, 0.82))
		elif genre == 1:                                   # rond bleu (obligation)
			_mat.cylindre(Vector3(0, y, 0.04), Vector3(0, y, 0.07), 0.33, 0.33, 14, Color(0.08, 0.2, 0.5))
			_mat.pave(Vector3(0, y, 0.075), Vector3(0.18, 0.04, 0.005), Color(0.85, 0.85, 0.82))
		else:                                              # triangle rouge et blanc (danger)
			_mat.cylindre(Vector3(0, y + 0.05, 0.04), Vector3(0, y + 0.05, 0.07), 0.42, 0.42, 3, Color(0.6, 0.06, 0.05))
			_mat.cylindre(Vector3(0, y + 0.05, 0.07), Vector3(0, y + 0.05, 0.08), 0.3, 0.3, 3, Color(0.85, 0.85, 0.82))
