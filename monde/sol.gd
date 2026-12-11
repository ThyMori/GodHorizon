# Sol du monde en greybox : des morceaux carrés de 256 m construits autour du joueur.
# Près du joueur (3 × 3 morceaux) : 65 × 65 points (4 m) avec collision ; plus loin : 17 × 17 points (16 m).
# Chaque morceau attend ses tuiles d'altitude réelles (15 s au plus) ; construit avec le relief
# de secours, il est refait dès que ses tuiles arrivent. Une « jupe » de 10 m pend sous les bords
# pour cacher les fentes entre un morceau fin et un morceau grossier.
# Raccord avec l'horizon lointain (horizon.gd) : la zone des morceaux est calée sur la grille de
# l'horizon (pas_horizon, multiple de 256 m), et les bords extérieurs de la zone sont « cousus » :
# leurs points suivent la ligne droite entre deux points de l'horizon, exactement comme lui.
extends Node3D

const BATIMENTS := preload("res://monde/batiments.gd")   # (1.63.0) chargeur des textures de détail (tableau_textures)
const ALTITUDE := preload("res://noyau/altitude.gd")      # calcul de l'altitude
const GEO := preload("res://noyau/geo.gd")                # mètres ↔ latitude / longitude (rivières en mer)
const TERRASSEMENT := preload("res://noyau/terrassement.gd")   # (1.86.0) trappes des tunnels
const RELIEF := preload("res://noyau/relief.gd")          # relief de secours (ETOPO)
const TAILLE := 256.0                                     # côté d'un morceau (m)
const POINTS_FIN := 65                                    # points par côté, morceaux proches
const POINTS_GROSSIER := 17                               # points par côté, morceaux lointains
const RIDES := preload("res://monde/rides.gd")            # motif des rides de l'eau douce
const PROFIL := preload("res://noyau/profil.gd")         # tailles des zones selon le déplacement (à pied : 1 et 7)
const JUPE := 10.0                                        # hauteur de la jupe des morceaux fins (m)
const JUPE_LOIN := 500.0                                  # jupe des morceaux grossiers : cache la marche avec l'horizon (montagnes)
const ATTENTE_MAX := 15.0                                 # secondes d'attente des tuiles avant le secours
const BUDGET_MS := 6                                      # temps de construction par image (ms)
const ETAPES := ["altitudes", "maillage", "eau des lacs", "eau des rivières", "collision et pose"]   # noms des étapes (saccades)
const LENTE_MS := 8.0                                     # une étape plus longue est notée (commande saccades)
const BUDGET_CHARGEMENT_MS := 30                          # pendant l'écran d'attente (joueur gelé)
const MAREE_BORD := 10.0                                  # près de la mer, l'eau des rivières déborde de 10 m sur la berge (marée haute)
const MASQUE := 32                                        # côté du masque des morceaux construits (en morceaux)

## Calcul de l'altitude (altitude.gd), partagé avec le reste du jeu (monde.gd, joueur).
var altitude
## Le nœud qu'on suit (le joueur).
var cible: Node3D
## Écart entre deux points de l'horizon lointain (m) : 256, 512 ou 1024. Réglé par horizon.gd.
var pas_horizon := 256.0

var _morceaux := {}                                       # Vector2i → {noeud, fin, complet}
var _attente := {}                                        # Vector2i → instant (s) de la 1re demande de tuiles
var etapes_lentes: Array = []                             # [instant (s), étape, fin, ms] des étapes > LENTE_MS de la dernière minute
var _poses := {}                                          # morceaux posés pendant l'image en cours
var _chantier := {}                                       # morceau en construction (voir _commencer) ; vide = aucun
var _materiau: ShaderMaterial                             # matière grise quadrillée, commune
var _materiau_eau: ShaderMaterial                         # matière des lacs et des rivières, commune
var _revoir := 0.0                                        # minuterie : on regarde si des tuiles sont arrivées
var _masque: Image                                        # un point par morceau de la zone : 255 = construit
var _texture_masque: ImageTexture                         # le même, pour la carte graphique (horizon.gdshader)
var _masque_a_jour := false                               # faux = à refaire (morceau ajouté, retiré, ou joueur passé d'un morceau à l'autre)
var _bas := Vector2i.ZERO                                 # premier morceau de la zone (coin nord-ouest)
var _haut := Vector2i.ZERO                                # morceau juste après le dernier de la zone (exclu)
var _bas_masque := Vector2i(1 << 30, 0)                   # premier morceau de la zone lors du dernier masque


func _ready() -> void:
	var relief := RELIEF.new()                            # relief mondial de secours
	if not relief.charger("res://donnees/relief.bin"):   # absent : altitude.gd fera une plaine
		push_warning("Relief de secours introuvable (donnees/relief.bin)")
	altitude = ALTITUDE.new(relief, 7, get_parent().get_node_or_null("Tuiles"))
	altitude.cotes = get_parent().get_node_or_null("Cotes")   # carte terre / mer (polders au sec)
	altitude.lacs = get_parent().get_node_or_null("Lacs")     # lacs réels (fond creusé, eau plate)
	altitude.rivieres = get_parent().get_node_or_null("Rivieres")   # rivières réelles (lit creusé, eau en pente)
	_materiau_eau = ShaderMaterial.new()
	_materiau_eau.shader = preload("res://monde/eau_douce.gdshader")
	_materiau_eau.set_shader_parameter("motif_rides", ImageTexture.create_from_image(RIDES.image()))   # rides toutes faites (bien moins cher)
	_materiau_eau.set_shader_parameter("taille_motif", RIDES.TUILE)
	_materiau = ShaderMaterial.new()                      # une seule matière pour tous les morceaux
	_materiau.shader = preload("res://monde/grille.gdshader")
	_materiau.set_shader_parameter("detail_sol", BATIMENTS.tableau_textures(["sol_herbe", "sol_terre", "sol_gravier", "sol_roche", "sol_sable"]))   # (1.63.0)
	_masque = Image.create(MASQUE, MASQUE, false, Image.FORMAT_R8)   # tout à 0 : rien de construit
	_texture_masque = ImageTexture.create_from_image(_masque)


## Masque des morceaux construits dans la zone proche (un point par morceau, de son coin nord-ouest) :
## l'horizon ne se dessine que là où il n'y a pas de morceau, ce qui évite les trous pendant le chargement.
func texture_masque() -> ImageTexture:
	return _texture_masque


# Refait le masque : un point rouge par morceau construit, depuis le coin nord-ouest de la zone.
func _refaire_masque() -> void:
	_masque.fill(Color(0, 0, 0))
	for cle: Vector2i in _morceaux:
		var i := cle.x - _bas.x                            # place dans le masque
		var j := cle.y - _bas.y
		if i >= 0 and j >= 0 and i < MASQUE and j < MASQUE and _dans_zone(cle):
			_masque.set_pixel(i, j, Color(1, 0, 0))
	_texture_masque.update(_masque)                        # envoie la nouvelle image à la carte graphique
	_masque_a_jour = true
	_bas_masque = _bas


# Calcule la zone des morceaux autour du morceau central : environ « rayon » morceaux de chaque côté,
# bords arrondis aux points de l'horizon (tous les k morceaux), au moins 3 morceaux devant le joueur.
func _calculer_zone(centre: Vector2i) -> void:
	var k := maxi(1, roundi(pas_horizon / TAILLE))         # morceaux entre deux points de l'horizon
	var rayon := mini(12, int(PROFIL.valeur("rayon")))      # 12 au plus : la zone doit tenir dans le masque
	for axe in 2:
		var c: int = centre[axe]
		var bas := roundi(float(c - rayon) / k) * k        # bord arrondi au point de l'horizon le plus proche
		var haut := roundi(float(c + rayon + 1) / k) * k
		while bas > c - 3:
			bas -= k                                       # jamais moins de 3 morceaux derrière…
		while haut < c + 4:
			haut += k                                      # …ni devant
		_bas[axe] = bas
		_haut[axe] = haut


# Vrai si le morceau fait partie de la zone.
func _dans_zone(cle: Vector2i) -> bool:
	return cle.x >= _bas.x and cle.y >= _bas.y and cle.x < _haut.x and cle.y < _haut.y


# Bords du morceau à coudre avec l'horizon (bits : 1 ouest, 2 est, 4 nord, 8 sud) et pas de l'horizon.
func _couture(cle: Vector2i, fin: bool) -> int:
	if fin:
		return 0                                           # les morceaux fins ne touchent jamais le bord
	var bits := 0
	if cle.x == _bas.x: bits |= 1
	if cle.x == _haut.x - 1: bits |= 2
	if cle.y == _bas.y: bits |= 4
	if cle.y == _haut.y - 1: bits |= 8
	return bits | (int(pas_horizon) << 4) if bits != 0 else 0


## Efface tout (téléportation) : les morceaux seront reconstruits autour de la nouvelle origine.
func vider() -> void:
	if not _chantier.is_empty():
		_abandonner_chantier()                            # téléportation : le morceau en cours n'a plus lieu d'être
	for cle: Vector2i in _morceaux:
		(_morceaux[cle]["noeud"] as Node).queue_free()    # retire le morceau de la scène
	_morceaux.clear()
	_attente.clear()
	_masque_a_jour = false


## Refait peu à peu tous les morceaux (une carte terre / mer vient d'arriver).
func refaire_tout() -> void:
	for cle: Vector2i in _morceaux:
		_morceaux[cle]["complet"] = false             # refait dès que ses tuiles et sa carte sont là
	_revoir = 0.0


## (1.76.0) Refait les morceaux touchés par un cercle (x, z, rayon en m) : le relief a changé là (terrassement).
func refaire_en(x: float, z: float, rayon: float) -> void:
	for cle: Vector2i in [_cle_de(x - rayon, z - rayon), _cle_de(x + rayon, z - rayon), _cle_de(x - rayon, z + rayon), _cle_de(x + rayon, z + rayon)]:
		if _morceaux.has(cle):
			_morceaux[cle]["complet"] = false             # refait dès l'image suivante (relief déjà là)
	_revoir = 0.0


## Vrai quand le morceau sous ce point est construit (on peut y poser le joueur).
func pret_en(x: float, z: float) -> bool:
	return _morceaux.has(_cle_de(x, z))


## Vrai quand le morceau sous ce point est construit avec le relief réel (sa collision suit hauteur()).
func complet_en(x: float, z: float) -> bool:
	var cle := _cle_de(x, z)
	return _morceaux.has(cle) and bool(_morceaux[cle]["complet"]) and bool(_morceaux[cle]["fin"])


## Altitude du sol en un point (mètres).
func hauteur(x: float, z: float) -> float:
	return altitude.hauteur(x, z)


## Carré couvert par les morceaux autour du joueur (l'horizon lointain ne se dessine pas dedans).
func zone_proche() -> Rect2:
	if cible == null:
		return Rect2()
	return Rect2(Vector2(_bas) * TAILLE, Vector2(_haut - _bas) * TAILLE)


## Nombre de morceaux construits et voulus (écran de chargement, mesures).
func avancement() -> Vector2i:
	return Vector2i(_morceaux.size(), (_haut.x - _bas.x) * (_haut.y - _bas.y))


# Décalage de la zone (en morceaux) vers où le joueur va : trajet des « avance » secondes à venir,
# borné pour que les morceaux fins autour du joueur restent dans la zone. 0 à pied.
func _avance(rayon_fin: int) -> Vector2i:
	var secondes := PROFIL.valeur("avance")
	var corps := cible as CharacterBody3D                 # le joueur (sa vitesse)
	if secondes <= 0.0 or corps == null:
		return Vector2i.ZERO
	var marge := maxi(0, mini(12, int(PROFIL.valeur("rayon"))) - rayon_fin - 1)   # décalage permis
	var d := Vector2(corps.velocity.x, corps.velocity.z) * secondes / TAILLE        # trajet à venir, en morceaux
	return Vector2i(clampi(roundi(d.x), -marge, marge), clampi(roundi(d.y), -marge, marge))


# Numéro du morceau qui contient un point.
func _cle_de(x: float, z: float) -> Vector2i:
	return Vector2i(floori(x / TAILLE), floori(z / TAILLE))


func _process(delta: float) -> void:
	if cible == null:
		return
	var centre := _cle_de(cible.position.x, cible.position.z)   # morceau du joueur
	var rayon_fin := int(PROFIL.valeur("rayon_fin"))      # morceaux fins autour du joueur (profil)
	_calculer_zone(centre + _avance(rayon_fin))           # zone décalée vers où l'on va (profils rapides)
	# 1. On retire les morceaux sortis de la zone (avec 1 morceau de marge : pas d'aller-retour).
	for cle: Vector2i in _morceaux.keys():
		if cle.x < _bas.x - 1 or cle.y < _bas.y - 1 or cle.x > _haut.x or cle.y > _haut.y:
			(_morceaux[cle]["noeud"] as Node).queue_free()
			_morceaux.erase(cle)
			_masque_a_jour = false
	# 2. Liste des morceaux à (re)construire, les plus proches d'abord.
	_revoir -= delta
	var regarder_tuiles := _revoir <= 0.0                 # toutes les 2 s : des tuiles arrivées ?
	if regarder_tuiles:
		_revoir = 2.0
	var a_faire: Array[Vector2i] = []
	for z in range(_bas.y, _haut.y):
		for x in range(_bas.x, _haut.x):
			var cle := Vector2i(x, z)
			var fin := maxi(absi(x - centre.x), absi(z - centre.y)) <= rayon_fin
			if not _morceaux.has(cle) or _morceaux[cle]["fin"] != fin or _morceaux[cle]["couture"] != _couture(cle, fin):
				a_faire.append(cle)                       # absent, finesse ou couture à changer
			elif regarder_tuiles and not _morceaux[cle]["complet"] and _etat_tuiles(cle) == 1:
				a_faire.append(cle)                       # fait avec le secours, tuiles enfin là
	a_faire.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		return (a - centre).length_squared() < (b - centre).length_squared())
	# 3. On construit dans le temps permis, un morceau à la fois, par petites étapes (1.20.2 : un morceau
	# fin d'un bloc prenait 40 à 100 ms, d'où les saccades en se déplaçant vite).
	if not _chantier.is_empty():
		var c_cle: Vector2i = _chantier["cle"]
		var c_fin := maxi(absi(c_cle.x - centre.x), absi(c_cle.y - centre.y)) <= rayon_fin
		if not _dans_zone(c_cle) or bool(_chantier["fin"]) != c_fin or int(_chantier["couture"]) != _couture(c_cle, c_fin):
			_abandonner_chantier()                        # le joueur a bougé : ce morceau n'est plus voulu ainsi
	var budget := BUDGET_CHARGEMENT_MS if bool(cible.get("gele")) else BUDGET_MS   # écran d'attente : plus vite
	var debut := Time.get_ticks_msec()
	var suivant := 0                                      # prochain morceau de la liste à regarder
	_poses.clear()
	while Time.get_ticks_msec() - debut <= budget:
		if _chantier.is_empty():
			if suivant >= a_faire.size():
				break                                     # plus rien à construire
			var cle: Vector2i = a_faire[suivant]
			suivant += 1
			if _poses.has(cle):
				continue                                  # fini à l'instant (la liste date du début de l'image)
			var etat := _etat_tuiles(cle)
			if etat == 0:                                 # tuiles demandées, pas encore là
				var t0: float = _attente.get_or_add(cle, Time.get_ticks_msec() / 1000.0)
				if Time.get_ticks_msec() / 1000.0 - t0 < ATTENTE_MAX:
					continue                              # on patiente encore
			var fin := maxi(absi(cle.x - centre.x), absi(cle.y - centre.y)) <= rayon_fin
			_commencer(cle, fin, etat == 1)
		var t_etape := Time.get_ticks_usec()                 # durée de l'étape (commande saccades)
		var nom_etape: String = ETAPES[int(_chantier["etape"])]
		var fin_chantier := bool(_chantier["fin"])
		_avancer_chantier(debut, budget)
		if budget == BUDGET_MS:                           # (1.21.2) à l'écran d'attente, les longues étapes sont voulues
			_noter_etape(nom_etape, fin_chantier, (Time.get_ticks_usec() - t_etape) / 1000.0)
		if _chantier.has("tache"):
			break                                         # (1.48.3) maillage dans un fil : la suite à l'image d'après
	if not _masque_a_jour or _bas != _bas_masque:
		_refaire_masque()                                 # l'horizon saura où le sol proche est prêt


# État des tuiles aux 4 coins du morceau : 1 = toutes prêtes, 0 = au moins une attendue, 2 = secours.
func _etat_tuiles(cle: Vector2i) -> int:
	var resultat := 1
	for coin: Vector2 in [Vector2(0, 0), Vector2(1, 0), Vector2(0, 1), Vector2(1, 1)]:
		var e: int = altitude.etat((cle.x + coin.x) * TAILLE, (cle.y + coin.y) * TAILLE)
		if e == 0:
			return 0                                      # une tuile attendue : on attend
		if e == 2:
			resultat = 2                                  # une tuile manquante : secours
	return resultat


# Altitude d'un point d'un morceau. Sur un bord cousu (bord de la zone), le point suit la ligne droite
# entre les deux points de l'horizon qui l'encadrent : le bord du morceau et celui de l'horizon coïncident.
func _hauteur_cousue(x: float, z: float, couture: int) -> float:
	if couture != 0:
		var p := pas_horizon
		var xb := float(_bas.x) * TAILLE                  # bords de la zone (m)
		var xh := float(_haut.x) * TAILLE
		var zb := float(_bas.y) * TAILLE
		var zh := float(_haut.y) * TAILLE
		if ((couture & 1) and is_equal_approx(x, xb)) or ((couture & 2) and is_equal_approx(x, xh)):
			var z0 := floorf(z / p) * p                   # points de l'horizon au-dessus et au-dessous
			return lerpf(altitude.hauteur_sans_eau(x, z0), altitude.hauteur_sans_eau(x, z0 + p), (z - z0) / p)   # comme l'horizon
		if ((couture & 4) and is_equal_approx(z, zb)) or ((couture & 8) and is_equal_approx(z, zh)):
			var x0 := floorf(x / p) * p                   # points de l'horizon à gauche et à droite
			return lerpf(altitude.hauteur_sans_eau(x0, z), altitude.hauteur_sans_eau(x0 + p, z), (x - x0) / p)
	return altitude.hauteur(x, z)


## Courbure de la Terre dans le dessin du sol (commande « courbure »).
func regler_courbure(oui: bool) -> void:
	_materiau.set_shader_parameter("courbure", oui)
	_materiau_eau.set_shader_parameter("courbure", oui)


# Construction d'un morceau en plusieurs étapes, réparties sur plusieurs images (1.20.2) :
# 0 altitudes, une rangée à la fois ; 1 maillage ; 2 eau des lacs ; 3 eau des rivières ; 4 collision et pose.
# L'ancienne version du morceau reste affichée jusqu'à la pose de la nouvelle.
func _commencer(cle: Vector2i, fin: bool, complet: bool) -> void:
	var n := POINTS_FIN if fin else POINTS_GROSSIER       # points par côté
	var m := n + 2                                        # une rangée de plus autour, pour les normales
	var h := PackedFloat32Array()
	h.resize(m * m)
	_chantier = {"cle": cle, "fin": fin, "complet": complet, "couture": _couture(cle, fin), "n": n, "m": m,
		"pas": TAILLE / (n - 1), "x0": cle.x * TAILLE, "z0": cle.y * TAILLE, "h": h, "j": 0, "etape": 0, "noeud": null}


# Note une étape lente (gardée une minute) pour la commande « saccades ».
func _noter_etape(nom: String, fin: bool, ms: float) -> void:
	var t := Time.get_ticks_msec() / 1000.0
	while not etapes_lentes.is_empty() and float(etapes_lentes[0][0]) < t - 60.0:
		etapes_lentes.pop_front()                         # plus vieille qu'une minute : oubliée
	if ms > LENTE_MS:
		etapes_lentes.append([t, nom, fin, ms])


## Résumé des étapes lentes de la dernière minute (commande « saccades »).
func rapport_etapes() -> String:
	if etapes_lentes.is_empty():
		return "Relief proche : aucune étape au-dessus de %d ms." % int(LENTE_MS)
	var pires := {}                                       # « étape (fin/grossier) » → [nombre, pire ms]
	for e: Array in etapes_lentes:
		var cle := "%s (%s)" % [str(e[1]), "fin" if bool(e[2]) else "grossier"]
		var v: Array = pires.get(cle, [0, 0.0])
		pires[cle] = [int(v[0]) + 1, maxf(float(v[1]), float(e[3]))]
	var morceaux: PackedStringArray = []
	for cle: String in pires:
		var v: Array = pires[cle]
		morceaux.append("%s : %d fois, jusqu'à %.0f ms" % [cle, int(v[0]), float(v[1])])
	return "Relief proche, étapes > %d ms : %s." % [int(LENTE_MS), " ; ".join(morceaux)]


# (1.48.3) En quittant : aucun maillage ne se calcule plus dans un fil.
func _exit_tree() -> void:
	_abandonner_chantier()


# Le chantier en cours est jeté (morceau sorti de la zone, ou changé de finesse ou de couture).
func _abandonner_chantier() -> void:
	if _chantier.has("tache"):                            # (1.48.3) maillage en calcul : on attend sa fin (rare)
		WorkerThreadPool.wait_for_task_completion(int(_chantier["tache"]))
	if _chantier.get("noeud") != null:
		(_chantier["noeud"] as Node).free()               # jamais posé dans la scène : libéré tout de suite
	_chantier = {}


# Fait avancer le chantier jusqu'à épuisement du temps permis (étape 0) ou d'une étape (les autres).
func _avancer_chantier(debut: int, budget: int) -> void:
	var c := _chantier
	var n: int = c["n"]
	var m: int = c["m"]
	var pas: float = c["pas"]
	var x0: float = c["x0"]
	var z0: float = c["z0"]
	var etape: int = c["etape"]
	if etape == 0:                                        # altitudes : le plus long (≈ 1 ms par rangée de 67 points)
		var h: PackedFloat32Array = c["h"]                # (copie : remise dans le chantier à la fin)
		var couture: int = c["couture"]
		var k: int = c["j"]                               # (1.21.2) numéro du prochain POINT (avant : d'une rangée)
		var fin_us := debut * 1000 + budget * 1000         # fin du temps permis (µs)
		while k < m * m:
			var j := k / m                                # rangée du point
			var i := k % m                                # colonne du point
			h[k] = _hauteur_cousue(x0 + (i - 1) * pas, z0 + (j - 1) * pas, couture)
			k += 1
			if k % 8 == 0 and Time.get_ticks_usec() > fin_us:
				break                                     # temps écoulé : la suite à l'image d'après
		c["h"] = h
		c["j"] = k
		if k >= m * m:
			c["etape"] = 1
	elif etape == 1:                                      # (1.48.3) maillage calculé dans un fil (jusqu'à 14 ms avant)
		if not c.has("tache"):
			var boite: Array = []                         # le fil y dépose le maillage
			c["boite"] = boite
			c["trous"] = _trous_du_morceau(x0, z0, n, pas) if bool(c["fin"]) else PackedByteArray()   # (1.86.0) trappes des tunnels
			c["tache"] = WorkerThreadPool.add_task(_tache_maillage.bind(c["h"], n, m, pas, bool(c["fin"]), boite, c["trous"]), false, "Maillage du relief")
			return
		if not WorkerThreadPool.is_task_completed(int(c["tache"])):
			return                                        # pas encore fini : on revient à l'image d'après
		WorkerThreadPool.wait_for_task_completion(int(c["tache"]))
		c.erase("tache")
		c["noeud"] = _noeud_maillage((c["boite"] as Array)[0], bool(c["fin"]), x0, z0)
		c["etape"] = 2
	elif etape == 2 or etape == 3:                        # eau des lacs (plate), puis des rivières (en pente)
		var source: Node = altitude.lacs if etape == 2 else altitude.rivieres
		if source == null:
			c["etape"] = etape + 1
			return
		if not c.has("eau"):
			c["eau"] = _commencer_eau(n)                  # relevé neuf pour cette source
		var r: Dictionary = c["eau"]
		var k: int = r["j"]                               # (1.21.2) numéro du prochain point
		var fin_us := debut * 1000 + budget * 1000         # fin du temps permis (µs)
		while k < n * n and Time.get_ticks_usec() <= fin_us:
			var fin_k := mini(k + 8, n * n)               # 8 points à la fois entre deux regards à l'horloge
			_relever_eau(source, r, k, fin_k, x0, z0, n, pas)
			k = fin_k
		var deja := bool(r.get("pret", false))           # relevé fini à une image d'avant ?
		r["j"] = k
		if k >= n * n and not deja:
			r["pret"] = true                              # (1.27.1) maillage à l'image suivante : pas les deux dans la même
		elif k >= n * n:                                  # relevé complet : maillage de l'eau
			var eau := _maillage_eau(source, r, x0, z0, n, pas)
			if eau != null:
				(c["noeud"] as Node).add_child(eau)
			c.erase("eau")
			c["etape"] = etape + 1
	else:
		_poser(c, n, m, pas)
		_chantier = {}


# (1.86.0) Points du morceau (n × n) qui tombent dans une trappe d'entrée de tunnel : 1 = percé. Vide s'il n'y en a pas.
func _trous_du_morceau(x0: float, z0: float, n: int, pas: float) -> PackedByteArray:
	var t := PackedByteArray()
	var a := GEO.lat_lon(x0, z0)
	var b := GEO.lat_lon(x0 + (n - 1) * pas, z0 + (n - 1) * pas)
	if not TERRASSEMENT.trappes_dans(a.x, b.x, a.y, b.y):
		return t
	t.resize(n * n)
	var tout := 0
	for k in n * n:
		var ll := GEO.lat_lon(x0 + (k % n) * pas, z0 + (k / n) * pas)
		if TERRASSEMENT.trappe(ll.x, ll.y):
			t[k] = 1
			tout += 1
	return t if tout > 0 else PackedByteArray()


# (Fil, 1.48.3) Maillage d'un morceau d'après ses altitudes (grille élargie m × m), avec sa jupe, déposé dans
# boite. Ne touche à rien du jeu.
static func _tache_maillage(h: PackedFloat32Array, n: int, m: int, pas: float, fin: bool, boite: Array, trous: PackedByteArray = PackedByteArray()) -> void:
	var sommets := PackedVector3Array()                   # positions des points (repère du morceau)
	var normales := PackedVector3Array()                  # orientation du sol en chaque point
	var indices := PackedInt32Array()                     # triangles (3 numéros de points chacun)
	for j in n:
		for i in n:
			var c := (j + 1) * m + (i + 1)                # le point dans la grille élargie
			sommets.append(Vector3(i * pas, h[c], j * pas))
			normales.append(Vector3(h[c - 1] - h[c + 1], 2.0 * pas, h[c - m] - h[c + m]).normalized())
	for j in n - 1:
		for i in n - 1:
			var a := j * n + i                            # coin nord-ouest de la case
			if not trous.is_empty() and (trous[a] != 0 or trous[a + 1] != 0 or trous[a + n] != 0 or trous[a + n + 1] != 0):
				continue                                  # (1.86.0) case percée : entrée de tunnel
			indices.append_array([a, a + 1, a + n, a + 1, a + n + 1, a + n])   # deux triangles (sens horaire vu du ciel)
	# Jupe : chaque point du bord est recopié 10 m plus bas, et relié à sa copie.
	var nord := PackedInt32Array()                        # numéros des points de chaque bord, dans l'ordre
	var sud := PackedInt32Array()
	var ouest := PackedInt32Array()
	var est := PackedInt32Array()
	for k in n:
		nord.append(k)
		sud.append((n - 1) * n + k)
		ouest.append(k * n)
		est.append(k * n + n - 1)
	var bords: Array[PackedInt32Array] = [nord, sud, ouest, est]
	for bord in bords:
		var premier := sommets.size()                     # numéro de la 1re copie
		for k in bord:
			sommets.append(sommets[k] - Vector3(0.0, JUPE if fin else JUPE_LOIN, 0.0))
			normales.append(normales[k])
		for k in n - 1:
			var haut := bord[k]
			var bas := premier + k
			indices.append_array([haut, bord[k + 1], bas, bord[k + 1], bas + 1, bas])
	var tableaux := []
	tableaux.resize(Mesh.ARRAY_MAX)
	tableaux[Mesh.ARRAY_VERTEX] = sommets
	tableaux[Mesh.ARRAY_NORMAL] = normales
	tableaux[Mesh.ARRAY_INDEX] = indices
	var maillage := ArrayMesh.new()
	maillage.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, tableaux)
	boite.append(maillage)                                # repris par _noeud_maillage sur le fil principal


# Nœud d'un morceau (pas encore dans la scène) autour de son maillage.
func _noeud_maillage(maillage: ArrayMesh, fin: bool, x0: float, z0: float) -> MeshInstance3D:
	var noeud := MeshInstance3D.new()                     # le morceau (pas encore dans la scène)
	noeud.mesh = maillage
	noeud.material_override = _materiau
	noeud.position = Vector3(x0, 0.0, z0)
	noeud.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if fin else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return noeud


# Dernière étape : collision (morceaux fins) puis pose du morceau à la place de l'ancien.
func _poser(c: Dictionary, n: int, m: int, pas: float) -> void:
	var cle: Vector2i = c["cle"]
	var noeud: MeshInstance3D = c["noeud"]
	if bool(c["fin"]):                                    # collision : seulement près du joueur
		# Carte de hauteurs (1.20.2) au lieu de la forme exacte du maillage : mêmes triangles (écart mesuré
		# < 1 mm avec Jolt), 25 fois moins de temps à créer. Elle est à l'échelle du pas : hauteurs ÷ pas.
		var h: PackedFloat32Array = c["h"]
		var donnees := PackedFloat32Array()
		donnees.resize(n * n)
		for j in n:
			for i in n:
				donnees[j * n + i] = h[(j + 1) * m + (i + 1)] / pas
		if c.has("trous") and not (c["trous"] as PackedByteArray).is_empty():
			var trous: PackedByteArray = c["trous"]
			for k in n * n:
				if trous[k] != 0:
					donnees[k] = NAN                      # (1.86.0) point percé : Jolt retire la collision des cases voisines
		var carte := HeightMapShape3D.new()
		carte.map_width = n
		carte.map_depth = n
		carte.map_data = donnees
		var corps := StaticBody3D.new()
		var forme := CollisionShape3D.new()
		forme.shape = carte
		forme.position = Vector3(TAILLE * 0.5, 0.0, TAILLE * 0.5)   # la carte est centrée sur sa forme
		forme.scale = Vector3(pas, pas, pas)              # 1 case = 1 pas (uniforme : hauteurs déjà ÷ pas)
		corps.add_child(forme)
		noeud.add_child(corps)
	if _morceaux.has(cle):                                # remplace l'ancienne version
		_garder_dessus(_morceaux[cle], c, cle)            # (1.52.1) le joueur posé sur l'ancien sol reste dessus
		(_morceaux[cle]["noeud"] as Node).queue_free()
	add_child(noeud)
	_morceaux[cle] = {"noeud": noeud, "fin": c["fin"], "complet": c["complet"], "couture": c["couture"],
		"h": c["h"] if bool(c["fin"]) else PackedFloat32Array(), "m": m, "pas": pas}   # altitudes gardées (morceaux fins)
	_attente.erase(cle)
	_poses[cle] = true
	_masque_a_jour = false


# (1.52.1) Un morceau refait sous le joueur (relief réel arrivé après le relief de secours, carte terre / mer
# arrivée) peut être plus haut que l'ancien : la nouvelle collision passerait au-dessus de ses pieds et il
# tomberait sans fin sous la carte. S'il était sur l'ancien sol (ou au-dessus) et se retrouve sous le nouveau,
# on le remonte dessus ; debout sur un ancien sol plus haut (secours en montagne : jusqu'à 2 km trop haut),
# on le pose sur le nouveau au lieu de le laisser tomber.
func _garder_dessus(ancien: Dictionary, nouveau: Dictionary, cle: Vector2i) -> void:
	var corps := cible as CharacterBody3D                 # le joueur
	if corps == null or not ancien.has("h") or (ancien["h"] as PackedFloat32Array).is_empty() or not bool(nouveau["fin"]):
		return                                            # pas de joueur, ou pas de collision avant ou après
	if _cle_de(corps.position.x, corps.position.z) != cle or bool(corps.get("vol")):
		return                                            # le joueur n'est pas sur ce morceau, ou il vole
	var x := corps.position.x - cle.x * TAILLE            # position dans le morceau (m)
	var z := corps.position.z - cle.y * TAILLE
	var avant := _hauteur_grille(ancien["h"], int(ancien["m"]), float(ancien["pas"]), x, z)   # ancien sol sous lui
	var apres := _hauteur_grille(nouveau["h"], int(nouveau["m"]), TAILLE / (int(nouveau["n"]) - 1), x, z)   # nouveau sol
	var dessous := corps.position.y >= avant - 0.5 and corps.position.y < apres    # était dessus, serait dessous
	var debout := absf(corps.position.y - avant) < 0.5 and apres < avant - 0.5    # debout sur un sol qui descend (pas de chute)
	if dessous or debout:
		corps.position.y = apres + 0.1                    # posé sur le nouveau sol
		corps.velocity.y = 0.0                            # sans garder sa vitesse de chute


## Logique pure : altitude interpolée dans une grille de morceau h (m × m points, une rangée de plus autour,
## écart « pas »), au point (x, z) en mètres depuis le coin nord-ouest du morceau.
static func _hauteur_grille(h: PackedFloat32Array, m: int, pas: float, x: float, z: float) -> float:
	var n := m - 2                                        # points utiles par côté
	var fx := clampf(x / pas, 0.0, n - 1.001)             # position en cases
	var fz := clampf(z / pas, 0.0, n - 1.001)
	var i := int(fx)
	var j := int(fz)
	var tx := fx - i                                      # fraction dans la case
	var tz := fz - j
	var a := h[(j + 1) * m + (i + 1)]                     # les 4 coins de la case
	var b := h[(j + 1) * m + (i + 2)]
	var c := h[(j + 2) * m + (i + 1)]
	var d := h[(j + 2) * m + (i + 2)]
	return lerpf(lerpf(a, b, tx), lerpf(c, d, tx), tz)


# Surface des lacs ou des rivières d'un morceau (source = nœud lacs.gd ou rivieres.gd, qui donne
# eau_en(x, z) = (niveau, dedans)) : une grille d'eau dont chaque point est au niveau de l'eau la plus
# proche (plat sur un lac, en pente sur une rivière). Seules les cases près de l'eau sont gardées (un coin
# à moins de 0,7 pas du bord de l'eau : les ruisseaux plus étroits que la grille restent visibles) ;
# la berge, plus haute que l'eau (altitude.sol_eau), cache le surplus : le bord visible de l'eau suit le
# contour. Près de la mer (rivières) : couleur des points = (part de mer, sous la mer) ; eau_douce.gdshader
# y mène l'eau au niveau de la marée, et la pose un peu sous la mer là où la mer se dessine : les deux eaux
# se rejoignent sans marche ni trou (pas de cases retirées en escalier). Seules les cases tout à fait en
# mer sont laissées de côté. null s'il n'y a pas d'eau.
## (1.21.2) Relève l'eau des points k0 à k1 - 1 de la grille du morceau (numérotés rangée par rangée) dans
## le relevé r (voir _commencer_eau) ; les grandes grilles d'eau sont relevées 8 points à la fois, sur plusieurs images.
func _relever_eau(source: Node, r: Dictionary, k0: int, k1: int, x0: float, z0: float, n: int, pas: float) -> void:
	var eaux: PackedVector2Array = r["eaux"]               # (copie : remise à la fin)
	var mers: PackedFloat32Array = r["mers"]
	var avec_mer := source.has_method("part_mer_en")   # les rivières rejoignent la mer
	var en_mer: Dictionary = r["en_mer"]                  # (dictionnaire : partagé, pas de copie)
	var flots: PackedVector2Array = r["flots"]            # (copie : remise à la fin)
	var avec_courant := source.has_method("courant_riviere_en")
	var une: bool = r["une"]
	for k in range(k0, k1):                               # points k0 à k1 - 1 (numérotés rangée par rangée)
		var i := k % n                                    # colonne
		var j := k / n                                    # rangée
		var e: Vector2 = source.eau_en(x0 + i * pas, z0 + j * pas)
		eaux[k] = e
		if avec_mer and not is_nan(e.x):
			mers[k] = float(source.part_mer_en(x0 + i * pas, z0 + j * pas))
		if not is_nan(e.x):                               # (1.27.1) près de l'eau : ce que le maillage lira, lu ici dans le budget
			_part_mer_point(en_mer, k, x0, z0, n, pas)
			if avec_courant:
				flots[k] = source.courant_riviere_en(x0 + i * pas, z0 + j * pas)
		une = une or e.y + MAREE_BORD * mers[k] > -0.7 * pas
	r["eaux"] = eaux
	r["mers"] = mers
	r["flots"] = flots
	r["une"] = une


## Relevé vide pour n × n points.
func _commencer_eau(n: int) -> Dictionary:
	var eaux := PackedVector2Array()                      # (niveau, dedans) à chaque point ; niveau NAN loin de l'eau
	eaux.resize(n * n)
	var mers := PackedFloat32Array()                      # part de mer de la rivière (0 à 1) à chaque point
	mers.resize(n * n)
	var flots := PackedVector2Array()                     # courant de la rivière à chaque point (lu pendant le relevé)
	flots.resize(n * n)
	return {"eaux": eaux, "mers": mers, "flots": flots, "en_mer": {}, "une": false, "j": 0}


# Surface d'eau d'un morceau d'un seul coup (relevé complet puis maillage).
func _surface_eau(source: Node, x0: float, z0: float, n: int, pas: float) -> MeshInstance3D:
	if source == null:
		return null
	var r := _commencer_eau(n)
	_relever_eau(source, r, 0, n * n, x0, z0, n, pas)     # tout d'un coup
	return _maillage_eau(source, r, x0, z0, n, pas)


# Maillage de l'eau d'après un relevé complet ; null s'il n'y a pas d'eau.
func _maillage_eau(source: Node, r: Dictionary, x0: float, z0: float, n: int, pas: float) -> MeshInstance3D:
	if not bool(r["une"]):
		return null
	var eaux: PackedVector2Array = r["eaux"]
	var mers: PackedFloat32Array = r["mers"]
	var en_mer: Dictionary = r["en_mer"]                  # numéro du point → part de mer de la carte des côtes (déjà lue au relevé, sauf loin de l'eau)
	var courants: PackedVector2Array = r["flots"]         # courant de chaque point, lu au relevé
	var sommets := PackedVector3Array()
	var couleurs := PackedColorArray()
	var flots := PackedVector2Array()                     # courant de la rivière en chaque sommet (est, sud ; m/s), pour le défilement
	var indices := PackedInt32Array()
	var places := {}                                      # numéro du point de la grille → numéro du sommet
	for j in n - 1:
		for i in n - 1:
			var coins: Array[int] = [j * n + i, j * n + i + 1, (j + 1) * n + i, (j + 1) * n + i + 1]
			var proche := -INF                            # le coin le plus « dans l'eau » (plus large près de la mer : la marée monte)
			var moyen := 0.0                              # niveau moyen des coins connus (pour les autres)
			var connus := 0
			for c in coins:
				proche = maxf(proche, eaux[c].y + MAREE_BORD * mers[c])
				if not is_nan(eaux[c].x):
					moyen += eaux[c].x
					connus += 1
			if proche <= -0.7 * pas or connus == 0:
				continue                                  # case loin de l'eau
			var dans_la_mer := 0                          # coins bien en mer
			for c in coins:
				if _part_mer_point(en_mer, c, x0, z0, n, pas) >= 0.75:
					dans_la_mer += 1
			if dans_la_mer == 4:
				continue                                  # tout à fait en mer : c'est la mer qui se dessine
			moyen /= connus
			var numeros: Array[int] = []
			for c in coins:
				if not places.has(c):
					places[c] = sommets.size()
					var y: float = moyen if is_nan(eaux[c].x) else eaux[c].x
					sommets.append(Vector3((c % n) * pas, y, (c / n) * pas))
					var sous := 1.0 if _part_mer_point(en_mer, c, x0, z0, n, pas) >= 0.5 else 0.0
					couleurs.append(Color(maxf(mers[c], sous), sous, 0.0, 1.0))   # part de mer, sous la mer
					flots.append(courants[c])             # (0 loin de l'eau)
				numeros.append(int(places[c]))
			indices.append_array([numeros[0], numeros[1], numeros[2], numeros[1], numeros[3], numeros[2]])   # deux triangles, vus du ciel
	if indices.is_empty():
		return null
	var normales := PackedVector3Array()
	normales.resize(sommets.size())
	normales.fill(Vector3.UP)                             # pente faible : vers le haut
	var tableaux := []
	tableaux.resize(Mesh.ARRAY_MAX)
	tableaux[Mesh.ARRAY_VERTEX] = sommets
	tableaux[Mesh.ARRAY_NORMAL] = normales
	tableaux[Mesh.ARRAY_COLOR] = couleurs
	tableaux[Mesh.ARRAY_TEX_UV] = flots                   # le courant passe par les UV (eau_douce.gdshader)
	tableaux[Mesh.ARRAY_INDEX] = indices
	var maillage := ArrayMesh.new()
	maillage.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, tableaux)
	var eau := MeshInstance3D.new()
	eau.name = source.name                                # « Lacs » ou « Rivieres »
	eau.mesh = maillage
	eau.material_override = _materiau_eau
	eau.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	eau.extra_cull_margin = MAREE_BORD                    # la marée déplace l'eau dans le shader
	return eau


# Part de mer (carte des côtes) d'un point de la grille d'un morceau, lue une seule fois ; 0 si inconnue.
func _part_mer_point(memo: Dictionary, c: int, x0: float, z0: float, n: int, pas: float) -> float:
	if memo.has(c):
		return memo[c]
	var v := 0.0
	if altitude.cotes != null:
		var ll := GEO.lat_lon(x0 + (c % n) * pas, z0 + (c / n) * pas)
		v = maxf(0.0, float(altitude.cotes.part_mer(ll.x, ll.y)))
	memo[c] = v
	return v


## Courant de marée des estuaires (m/s, > 0 vers l'aval), pour le défilement de l'eau (réglé par le monde).
## Matière commune des morceaux (couleurs du sol réel réglées par le monde).
func materiau() -> ShaderMaterial:
	return _materiau


func regler_courant_maree(vitesse: float) -> void:
	_materiau_eau.set_shader_parameter("courant_maree", vitesse)


## Niveau de la mer affiché (marée), pour l'eau des rivières près de la mer (réglé par le monde).
func regler_niveau_mer(niveau: float) -> void:
	_materiau_eau.set_shader_parameter("niveau_mer", niveau)


## (1.63.0) Règle les textures de détail du sol : force 0 à 1 (0 = sans), distance de disparition (m).
func regler_textures(force: float, distance_m: float) -> void:
	_materiau.set_shader_parameter("detail_force", force)
	_materiau.set_shader_parameter("detail_fin", distance_m)
