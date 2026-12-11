# Troncs au sol (1.73.0, 1.74.0) : un arbre abattu (jeu/abattage.gd) tombe, puis reste couché là où il est tombé :
# un tronc posé sur le sol (cylindre, couronne à son bout), avec une collision (on le contourne ou on le longe ;
# un très petit tronc s'enjambe). On le travaille à la hache, avec E, dans cet ordre :
# 1. élaguer la couronne : les branches vont dans le sac (sans outil : à mains nues, plus lentement) ;
# 2. débiter le tronc : un rondin de 2 m par travail (la hache, jeu/outils.gd), qui prend 3 places du sac ;
#    le reste du tronc attend là (rien n'est perdu si le sac est plein).
# Les rondins se scient en planches, se fendent en bois de chauffe (recettes, donnees/artisanat/recettes.json).
# Un tronc laissé pourrit au bout de DUREE jours réels (même jeu fermé). Gardé dans la sauvegarde ([monde] troncs).
# La chute est animée (`chuter`) : le fût tourne autour de son pied et tombe en 2 s (avec le son « arbre_chute »).
# 1.88.0 : la couronne suit la saison (feuilles, jaune-roux, ramure nue : même calendrier que les feuillus debout) ;
# le tronc se couche le long de la pente du terrain (`pente`) au lieu de rester horizontal à hauteur du pied, et
# se replace sur le sol tant qu'on est près (le relief se charge après coup).
extends Node3D

const GEO := preload("res://noyau/geo.gd")                # mètres ↔ latitude / longitude
const CHARTE := preload("res://interface/charte.gd")      # couleurs du bois et des feuillages
const ARTISANAT := preload("res://noyau/artisanat.gd")    # règles pures (rondins, branches, durées)
const SAC := preload("res://jeu/sac.gd")                  # objets
const SAISONS := preload("res://noyau/saisons.gd")        # (1.88.0) feuilles de la saison (couronne du tronc couché)

## Durée (s, temps réel) avant qu'un tronc pourrisse.
const DUREE := 8.0 * 86400.0
## Longueur d'un rondin (m).
const RONDIN := 2.0
## Distance (m) du joueur au tronc (bord) pour le travailler.
const PORTEE := 1.7
## Durée de la chute (s).
const CHUTE_S := 2.0
## Rayon (m) en dessous duquel un tronc couché s'enjambe (pas de collision).
const ENJAMBABLE := 0.12
## Indices d'une entrée de `troncs`.
enum { LAT, LON, AZIMUT, RONDINS, BRANCHES, RAYON, HAUTEUR, TYPE, INSTANT, RONDINS0, VISIBLE }

## Troncs : [latitude, longitude du pied, azimut (rad, direction où le tronc est tombé), rondins restants, branches
## restantes, rayon du pied (m), hauteur de l'arbre (m), type (« conifere », « feuillu », « mort », « palmier »),
## instant de la chute (s, UTC), rondins au départ, visible (faux pendant la chute)].
var troncs: Array = []
## Texte de l'indice à l'écran (vide : rien à travailler ici).
var indice := ""

var _monde: Node                                          # le nœud Monde
var _joueur: CharacterBody3D                              # le personnage
var _noeuds: Array[Node3D] = []                           # dessin et collision de chaque tronc (même ordre)
var _matieres := {}                                       # nom de couleur → matière
var _origine := Vector2.INF                               # origine du monde lors du dernier placement (téléportation)
var _recherche := 0.0                                     # secondes avant la prochaine recherche
var _proche := -1                                         # tronc travaillable (indice dans troncs), -1 : aucun
var _action := ""                                         # « elaguer » ou « debiter »
var _saison_dans := 0.0                                   # (1.88.0) secondes avant la prochaine mise à jour de la couleur des feuilles
var _revue := 0.0                                         # secondes avant la prochaine revue (pourriture)


func _ready() -> void:
	_monde = get_parent()
	_joueur = _monde.get_node("Joueur")
	_monde.get_node("Interface/Console").ajouter("troncs",
		"troncs : troncs au sol près de toi ; troncs oublier : les retire tous", _cmd_troncs)


## Logique pure : vrai si un tronc tombé à « debut » est encore là à cet instant.
static func debout(debut: float, instant: float) -> bool:
	return instant - debut < DUREE and instant >= debut - 60.0


## (1.88.0) Logique pure : comment poser un tronc sur un terrain en pente. `hauteurs` : altitudes du sol (m) à
## intervalles égaux le long du tronc, du pied au bout ; `longueur` : sa longueur (m). Rend Vector2(angle de montée en
## radians, relèvement en m) : la droite du pied au bout, remontée juste assez pour ne rien traverser.
static func pente(hauteurs: Array[float], longueur: float) -> Vector2:
	var n := hauteurs.size()
	if n < 2 or longueur < 0.1:
		return Vector2.ZERO
	var angle := atan2(hauteurs[n - 1] - hauteurs[0], longueur)
	var releve := 0.0
	for i: int in n:
		var droite := hauteurs[0] + tan(angle) * longueur * float(i) / float(n - 1)
		releve = maxf(releve, hauteurs[i] - droite)       # une bosse au milieu : on remonte tout le tronc
	return Vector2(angle, releve)


## (1.88.0) Logique pure : couleur (alpha = opacité) de la couronne d'un feuillu. `f` = SAISONS.feuillus : x part des
## feuilles, y automne, z jeunes feuilles ; couleurs de la charte passées en paramètres.
static func couleur_feuilles(f: Vector3, vert: Color, tendre: Color, jaune: Color, roux: Color, ramure: Color) -> Color:
	var c := vert.lerp(tendre, f.z * 0.7)
	c = c.lerp(jaune.lerp(roux, 0.5), f.y)
	var nu := 1.0 - clampf(f.x, 0.0, 1.0)
	c = c.lerp(ramure, nu)
	c.a = lerpf(1.0, 0.35, nu)                            # nu : seule une ramure claire reste
	return c


## Logique pure : distance (m) d'un point (plan) au segment [a, b].
static func distance_segment(p: Vector2, a: Vector2, b: Vector2) -> float:
	var ab := b - a
	var l2 := ab.length_squared()
	var t := 0.0 if l2 <= 0.0001 else clampf((p - a).dot(ab) / l2, 0.0, 1.0)
	return p.distance_to(a + ab * t)


## Fait tomber un arbre : animation de chute, puis le tronc reste couché. `pied` : base de l'arbre ; `azimut` :
## direction de la chute ; rondins et branches : ce qu'il donnera. Rend l'indice du tronc.
func chuter(pied: Vector3, azimut: float, rondins: int, branches: int, rayon: float, hauteur: float, type: String) -> int:
	var ll := GEO.lat_lon(pied.x, pied.z)
	troncs.append([ll.x, ll.y, azimut, rondins, branches, rayon, hauteur, type, _maintenant(), rondins, false])
	var k := troncs.size() - 1
	_noeuds.append(_construire(k))
	_placer(k)
	var accessoire := _chute_dessin(pied, azimut, rondins, rayon, hauteur, type, branches > 0)
	var tween := accessoire.create_tween()
	var axe := Vector3.UP.cross(Vector3(sin(azimut), 0.0, cos(azimut))).normalized()
	var angle_final := PI * 0.5 - _pente_de(k).x            # il finit couché le long de la pente
	tween.tween_method(func(t: float) -> void: accessoire.basis = Basis(axe, t * angle_final), 0.0, 1.0, CHUTE_S).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	var sons := _monde.get_node_or_null("Sons")             # (1.88.0) le bruit de l'arbre qui tombe
	if sons != null:
		sons.call("jouer", "arbre_chute", 0.0)
	var entree: Array = troncs[k]
	tween.tween_callback(func() -> void:
		accessoire.queue_free()
		entree[VISIBLE] = true                            # le tronc couché apparaît à la place du fût qui tombait
		var i := troncs.find(entree)
		if i >= 0 and i < _noeuds.size():
			_noeuds[i].visible = true)
	return k


# Le dessin de la chute : un fût debout (et sa couronne) qui bascule autour de son pied.
func _chute_dessin(pied: Vector3, azimut: float, rondins: int, rayon: float, hauteur: float, type: String, couronne: bool) -> Node3D:
	var pivot := Node3D.new()
	add_child(pivot)
	pivot.global_position = pied + Vector3(0.0, rayon, 0.0)
	var longueur := maxf(1.0, rondins * RONDIN)
	pivot.add_child(_fut(longueur, rayon, rayon * 0.8, Vector3(0.0, longueur * 0.5, 0.0), Basis()))
	if couronne:
		pivot.add_child(_couronne(hauteur, type, Vector3(0.0, longueur, 0.0), Basis()))
	return pivot


## Pose un tronc déjà tombé (sans animation) : commande d'essai, ou reprise.
func poser(pied: Vector3, azimut: float, rondins: int, branches: int, rayon: float, hauteur: float, type: String) -> void:
	var ll := GEO.lat_lon(pied.x, pied.z)
	troncs.append([ll.x, ll.y, azimut, rondins, branches, rayon, hauteur, type, _maintenant(), rondins, true])
	_noeuds.append(_construire(troncs.size() - 1))
	_placer(troncs.size() - 1)


func _process(delta: float) -> void:
	_revue -= delta
	if _revue <= 0.0:
		_revue = 5.0
		var instant := _maintenant()
		for k: int in range(troncs.size() - 1, -1, -1):
			if not debout(float((troncs[k] as Array)[INSTANT]), instant):
				_retirer(k)                               # le tronc a pourri
	_saison_dans -= delta
	if _saison_dans <= 0.0:
		_saison_dans = 20.0
		_maj_feuilles()                                   # (1.88.0) feuilles de la saison
		var moi := Vector2(_joueur.global_position.x, _joueur.global_position.z)
		for k: int in _noeuds.size():                     # (1.88.0) le relief se charge après coup : on repose les troncs proches sur le sol
			var u: Array = troncs[k]
			if GEO.xz(float(u[LAT]), float(u[LON])).distance_to(moi) < 150.0:
				_placer(k)
	while _noeuds.size() < troncs.size():                # troncs relus de la sauvegarde
		_noeuds.append(_construire(_noeuds.size()))
		_placer(_noeuds.size() - 1)
	if GEO.origine != _origine:                           # téléportation : l'origine a changé, on replace tout
		_origine = GEO.origine
		for k: int in _noeuds.size():
			_placer(k)
	_recherche -= delta
	if _recherche > 0.0:
		return
	_recherche = 0.2
	_chercher()


# Cherche le tronc travaillable le plus proche et l'indice à afficher.
func _chercher() -> void:
	_proche = -1
	_action = ""
	indice = ""
	var travail := _monde.get_node_or_null("Travail")
	if _joueur.gele or _joueur.vol or _joueur.nage or not _joueur.commandes_actives or (travail != null and bool(travail.get("en_cours"))):
		return
	var cueillette := _monde.get_node_or_null("Cueillette")
	if cueillette != null and str(cueillette.get("indice")) != "":
		return                                            # E sert à cueillir
	var p := Vector2(_joueur.global_position.x, _joueur.global_position.z)
	var meilleur := PORTEE
	for k: int in troncs.size():
		var u: Array = troncs[k]
		if not bool(u[VISIBLE]):
			continue
		var d := _distance(u, p)
		if d < meilleur:
			meilleur = d
			_proche = k
	if _proche < 0:
		return
	var t: Array = troncs[_proche]
	var outils := _monde.get_node_or_null("Outils")
	var hache := outils != null and bool(outils.call("a", "hache"))
	if int(t[BRANCHES]) > 0:
		_action = "elaguer"
		indice = "E : élaguer (%d branches%s)" % [int(t[BRANCHES]), "" if hache else ", à mains nues"]
	elif int(t[RONDINS]) > 0:
		_action = "debiter"
		indice = ("E : débiter un rondin (%d restants)" % int(t[RONDINS])) if hache else ("Il faut une hache EN MAIN pour débiter ce tronc (%d rondins)" % int(t[RONDINS]))


# Distance (m) du point p au tronc (sa partie qui reste, plus sa couronne) en retirant le rayon.
func _distance(e: Array, p: Vector2) -> float:
	var b := GEO.xz(float(e[LAT]), float(e[LON]))
	var dir := Vector2(sin(float(e[AZIMUT])), cos(float(e[AZIMUT])))
	var debut := (float(e[RONDINS0]) - float(e[RONDINS])) * RONDIN
	var fin := float(e[RONDINS0]) * RONDIN
	var d := INF
	if int(e[RONDINS]) > 0:
		d = distance_segment(p, b + dir * debut, b + dir * fin) - float(e[RAYON])
	if int(e[BRANCHES]) > 0:
		var taille := clampf(float(e[HAUTEUR]) * 0.2, 0.6, 3.5)
		d = minf(d, p.distance_to(b + dir * (fin + taille * 0.8)) - taille)   # la couronne au bout
	return d


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("activer") and not event.is_echo() and _proche >= 0 and _action != "" and _joueur.commandes_actives:
		_travailler()
		get_viewport().set_input_as_handled()


# Commence le travail sur le tronc proche (élaguer ou débiter).
func _travailler() -> void:
	var e: Array = troncs[_proche]
	var outils := _monde.get_node_or_null("Outils")
	var hache := outils != null and bool(outils.call("a", "hache"))
	if _action == "debiter" and not hache:
		_monde.avertir("Il te faut une hache en main pour débiter un tronc.", 3.0)
		return
	var niveau := 0.0
	var competences := _monde.get_node_or_null("Competences")
	if competences != null:
		niveau = float(competences.call("niveau", "bucheronnage"))
	var eff := float(outils.call("efficacite", "hache")) if hache else 0.35
	var base := (6.0 + 1.0 * int(e[BRANCHES])) if _action == "elaguer" else (10.0 + float(e[RAYON]) * 40.0)
	var cible: Array = e                                  # (le même tableau : retrouvé à la fin par son identité)
	var message := str(_monde.get_node("Travail").commencer(
		"Élagage" if _action == "elaguer" else "Débitage en rondin", ARTISANAT.duree(base, niveau, eff), _fin.bind(cible, _action)))
	_monde.avertir(message, 2.5)


# Fin du travail : branches ou rondin dans le sac.
func _fin(e: Array, action: String) -> String:
	var k := troncs.find(e)
	if k < 0:
		return "Le tronc n'est plus là."
	var sac := _monde.get_node("Sac")
	var camps := _monde.get_node_or_null("Camps")
	var suite := ""
	var outils := _monde.get_node_or_null("Outils")
	if action == "elaguer":
		var n := int(e[BRANCHES])
		var pris := int(sac.ajouter("branche", n))
		if pris == 0:
			return "Ton sac est plein."
		e[BRANCHES] = n - pris
		if outils != null and bool(outils.call("a", "hache")):
			suite = str(outils.call("user", "hache"))
		_monde.get_node("Objectifs").marquer("bois")
		if camps != null:
			camps.call("prelever", "bois", _joueur.global_position, float(pris) * 0.5)
		if int(e[BRANCHES]) == 0:
			_reconstruire(k)                              # plus de couronne
		return ("Tu élagues : %d branches dans ton sac. %s" % [pris, suite]).strip_edges()
	var pris := int(sac.ajouter("rondin", 1))             # (3 places)
	if pris == 0:
		return "Ton sac est trop plein : un rondin prend 3 places. Le tronc attend là."
	e[RONDINS] = int(e[RONDINS]) - 1
	if outils != null:
		suite = str(outils.call("user", "hache"))
	var competences := _monde.get_node_or_null("Competences")
	if competences != null:
		var m := str(competences.call("exercer", "bucheronnage", 10.0 + float(e[RAYON]) * 30.0))
		suite += (" " + m) if m != "" else ""
	if camps != null:
		camps.call("prelever", "bois", _joueur.global_position, 1.5)
	if int(e[RONDINS]) <= 0 and int(e[BRANCHES]) <= 0:
		_retirer(k)
	else:
		_reconstruire(k)
	return ("Tu débites un rondin. %s" % suite).strip_edges()


# Retire le tronc k (pourri, ou fini).
func _retirer(k: int) -> void:
	troncs.remove_at(k)
	if k < _noeuds.size():
		_noeuds[k].queue_free()
		_noeuds.remove_at(k)


# Refait le dessin du tronc k (il a changé).
func _reconstruire(k: int) -> void:
	if k < _noeuds.size():
		_noeuds[k].queue_free()
		_noeuds[k] = _construire(k)
		_placer(k)


# Dessin et collision du tronc k, en coordonnées locales (origine : pied de l'arbre, axe z local = direction de chute).
func _construire(k: int) -> Node3D:
	var e: Array = troncs[k]
	var n := Node3D.new()
	add_child(n)
	var rondins := int(e[RONDINS])
	var debut := (float(e[RONDINS0]) - rondins) * RONDIN
	var fin := float(e[RONDINS0]) * RONDIN
	var r := float(e[RAYON])
	n.visible = bool(e[VISIBLE])
	if rondins > 0:
		var longueur := rondins * RONDIN
		var r0 := lerpf(r, r * 0.55, debut / maxf(fin, 0.1))
		n.add_child(_fut(longueur, r0, r * 0.55, Vector3(0.0, r0, debut + longueur * 0.5), Basis(Vector3.RIGHT, PI * 0.5)))
		if r >= ENJAMBABLE:
			var corps := StaticBody3D.new()
			corps.collision_layer = 1
			corps.collision_mask = 0
			var forme := CollisionShape3D.new()
			var cyl := CylinderShape3D.new()
			cyl.radius = r0 * 0.85
			cyl.height = longueur
			forme.shape = cyl
			forme.transform = Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(0.0, r0, debut + longueur * 0.5))
			corps.add_child(forme)
			n.add_child(corps)
	if int(e[BRANCHES]) > 0:
		n.add_child(_couronne(float(e[HAUTEUR]), str(e[TYPE]), Vector3(0.0, r, fin), Basis(Vector3.RIGHT, PI * 0.5)))
	return n


# Un fût : cylindre de rayon r (qui s'amincit vers le haut), de « longueur » m, à la place « centre ».
func _fut(longueur: float, r: float, r_haut: float, centre: Vector3, base: Basis) -> MeshInstance3D:
	var m := CylinderMesh.new()
	m.height = longueur
	m.bottom_radius = r
	m.top_radius = r_haut
	m.radial_segments = 8
	m.rings = 1
	var mi := MeshInstance3D.new()
	mi.mesh = m
	mi.material_override = _matiere("fut")
	mi.transform = Transform3D(base, centre)
	return mi


# La couronne : une boule (feuillus, palmiers) ou un cône (conifères), au bout du fût ; branches nues pour un arbre mort.
func _couronne(hauteur: float, type: String, centre: Vector3, base: Basis) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var taille := clampf(hauteur * 0.2, 0.6, 3.5)
	if type == "conifere":
		var c := CylinderMesh.new()
		c.top_radius = 0.0
		c.bottom_radius = taille * 0.7
		c.height = taille * 2.2
		c.radial_segments = 8
		mi.mesh = c
		mi.material_override = _matiere("conifere")
		mi.transform = Transform3D(base, centre + base * Vector3(0.0, taille * 1.0, 0.0))
	else:
		var b := SphereMesh.new()
		b.radius = taille
		b.height = taille * 1.6
		b.radial_segments = 8
		b.rings = 4
		mi.mesh = b
		mi.material_override = _matiere("bois_sombre" if type == "mort" else ("palmier" if type == "palmier" else "feuillu"))   # (1.88.0) le palmier garde ses palmes
		mi.transform = Transform3D(base, centre + base * Vector3(0.0, taille * 0.8, 0.0))
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


# Matière simple par nom de couleur (celles de la charte).
func _matiere(nom: String) -> StandardMaterial3D:
	if not _matieres.has(nom):
		var m := StandardMaterial3D.new()
		match nom:
			"conifere":
				m.albedo_color = CHARTE.ARBRE_CONIFERE
			"feuillu":
				m.albedo_color = CHARTE.ARBRE_FEUILLU
				call_deferred("_maj_feuilles")                # (1.88.0) puis la couleur de la saison
			"fut":
				m.albedo_color = CHARTE.ARBRE_TRONC
			"palmier":
				m.albedo_color = CHARTE.ARBRE_FEUILLU
			_:
				m.albedo_color = CHARTE.COULEURS_METIERS.get(nom, CHARTE.ARBRE_MORT)
		_matieres[nom] = m
	return _matieres[nom]


# Pente du sol sous le tronc k (voir `pente`) : Vector2(angle de montée, relèvement).
func _pente_de(k: int) -> Vector2:
	var e: Array = troncs[k]
	var p := GEO.xz(float(e[LAT]), float(e[LON]))
	var dir := Vector2(sin(float(e[AZIMUT])), cos(float(e[AZIMUT])))
	var altitude: Object = _monde.get_node("Sol").altitude
	var longueur := maxf(1.0, float(e[RONDINS0]) * RONDIN)
	var n := maxi(2, ceili(longueur / 2.0) + 1)
	var hs: Array[float] = []
	for i: int in n:
		var q := p + dir * (longueur * float(i) / float(n - 1))
		hs.append(float(altitude.call("hauteur", q.x, q.y)))
	return pente(hs, longueur)


# Place le tronc k : au pied de l'arbre, sur le relief, tourné dans le sens de la chute et incliné comme la pente.
func _placer(k: int) -> void:
	var e: Array = troncs[k]
	var p := GEO.xz(float(e[LAT]), float(e[LON]))
	var h := float(_monde.get_node("Sol").altitude.hauteur(p.x, p.y))
	var inclinaison := _pente_de(k)
	var base := Basis(Vector3.UP, float(e[AZIMUT])) * Basis(Vector3.RIGHT, -inclinaison.x)   # (+z local = sens de la chute ; monte si le sol monte)
	_noeuds[k].global_transform = Transform3D(base, Vector3(p.x, h + inclinaison.y, p.y))


# (1.88.0) Couleur des feuilles de la couronne des feuillus : la saison du lieu du personnage.
func _maj_feuilles() -> void:
	var saisons := _monde.get_node_or_null("Saisons")
	if saisons == null:
		return
	var f := SAISONS.feuillus(float(saisons.get("jour")), saisons.get("biome") as Dictionary)
	var c := couleur_feuilles(f, CHARTE.ARBRE_FEUILLU, CHARTE.FEUILLE_TENDRE, CHARTE.FEUILLE_JAUNE, CHARTE.FEUILLE_ROUSSE, CHARTE.ARBRE_RAMURE)
	var m := _matiere("feuillu")
	m.albedo_color = c
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA if c.a < 0.99 else BaseMaterial3D.TRANSPARENCY_DISABLED


# Instant du jeu (s, UTC).
func _maintenant() -> float:
	return float(_monde.get_node("Temps").maintenant())


## Troncs à sauvegarder.
func pour_sauvegarde() -> Array:
	var r: Array = []
	for e: Array in troncs:
		var c := e.duplicate()
		c[VISIBLE] = true
		r.append(c)
	return r


## Troncs relus de la sauvegarde (dessinés à l'image suivante).
func reprendre(a: Array) -> void:
	for n: Node3D in _noeuds:
		n.queue_free()
	_noeuds.clear()
	troncs = []
	for e: Variant in a:
		if e is Array and (e as Array).size() == 11:
			troncs.append((e as Array).duplicate())


# Commande « troncs ».
func _cmd_troncs(m: PackedStringArray) -> String:
	if m.size() == 1 and m[0] == "oublier":
		reprendre([])
		return "Troncs retirés."
	var instant := _maintenant()
	var p := _joueur.global_position
	var lignes: Array[String] = []
	for e: Array in troncs:
		var q := GEO.xz(float(e[LAT]), float(e[LON]))
		lignes.append("à %.0f m : %d rondins, %d branches, encore %.1f j" % [Vector2(q.x - p.x, q.y - p.z).length(), int(e[RONDINS]), int(e[BRANCHES]), (DUREE - (instant - float(e[INSTANT]))) / 86400.0])
	return "%d troncs : %s" % [troncs.size(), "; ".join(lignes) if not lignes.is_empty() else "aucun"]
