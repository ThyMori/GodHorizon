# Forêt en formes simples (1.22.0, greybox) : des arbres là où la carte du sol réel (OpenStreetMap) dit
# « forêt ». Choix de Thierry : cônes (conifères), boules (feuillus) et troncs morts, à remplacer plus
# tard ; une classe du sol à la fois (la forêt d'abord ; champs et prairies viendront ensuite).
# - Toujours le même arbre au même endroit : les arbres sont tirés sur une grille fixe en latitude /
#   longitude (un point tous les PAS mètres, décalé au hasard), le hasard ne dépend que du numéro du
#   point. Ni la téléportation ni l'ordre de construction ne changent la forêt.
# - Forêt laissée à elle-même : clairières (bruit lent), bosquets de conifères ou de feuillus, jeunes
#   pousses et arbres morts mêlés, aucun alignement.
# - Léger : par bloc de 128 m, un MultiMesh par forme (la carte graphique dessine tous les arbres d'une
#   forme en un seul appel). Près (PROFIL « arbres_detail ») : formes à 8 côtés avec ombres ; plus loin :
#   formes à 3-4 côtés sans ombre ; rien au-delà de PROFIL « arbres ». Construction étalée sur les images
#   (BUDGET_MS par image), comme le relief.
# - 1.30.0 (demande de Thierry) : collisions. Un cylindre par tronc (rayon du pied du tronc, toute la
#   hauteur) et par rocher, sauf ce qu'on enjambe (ENJAMBABLE : plus bas que 0,5 m). Seulement dans les
#   blocs à moins de PROFIL « collisions » du joueur, un corps statique par bloc (PhysicsServer3D direct :
#   pas de nœud par arbre). Les couronnes ne bloquent pas (on passe sous les branches).
# - 1.25.0 : les arbres vieillissent (stades de Wurm, noyau/age_arbres.gd) d'après l'instant du jeu : rien
#   n'est sauvegardé, la forêt a avancé quand on revient. Chaque place vit des générations successives
#   (l'espèce peut changer d'une génération à l'autre). Un bloc est replanté quand un de ses arbres
#   change de stade (ou au plus tard toutes les VALIDITE_MAX secondes, pour la croissance).
# - 1.46.0 : saisons des feuillus (monde/arbre.gdshader) : jeunes feuilles, jaune-roux en octobre, chute
#   en novembre, ramure nue l'hiver ; chaque arbre a son avance ou son retard (instance : a).
# - 1.26.0 : quelques feuillus sont des fruitiers sauvages (pommier, poirier, merisier, châtaignier) qui
#   vieillissent plus vite (un an par mois) et fleurissent puis portent leurs fruits au vrai calendrier
#   (noyau/fruits.gd) : des points de couleur sur la couronne, de près seulement. Rien en hiver.
extends Node3D

const BATIMENTS := preload("res://monde/batiments.gd")   # (1.63.0) chargeur des textures de détail (tableau_textures)
const GEO := preload("res://noyau/geo.gd")                # mètres ↔ latitude / longitude
const PROFIL := preload("res://noyau/profil.gd")          # distances des arbres (selon le déplacement)
const SOL_REEL := preload("res://noyau/sol_reel.gd")      # numéros des classes du sol (FORET…)
const CHARTE := preload("res://interface/charte.gd")      # couleurs des arbres
const SHADER := preload("res://monde/arbre.gdshader")     # couleur des sommets × nuance de l'arbre
const AGE := preload("res://noyau/age_arbres.gd")         # stades de la vie des arbres (logique pure)
const SAISONS := preload("res://noyau/saisons.gd")        # (1.46.0) calendrier des feuillus
const CLIMAT := preload("res://noyau/climat.gd")          # (1.49.0) biome du lieu (conifères, palmiers, densité, limite des arbres)
const FRUITS := preload("res://noyau/fruits.gd")          # calendrier des fleurs et des fruits (logique pure)
const CUEILLIES := preload("res://noyau/cueillies.gd")    # (1.41.0) places déjà cueillies (fruits pas encore repoussés)
const ABATTUS := preload("res://noyau/abattus.gd")        # (1.73.0) arbres abattus : souche puis repousse

const BLOC := 128.0                                       # côté d'un bloc d'arbres (m)
const PAS := 6.0                                          # écart moyen entre deux places possibles (m)
const DENSITE := 0.6                                      # part des places occupées dans une forêt dense
const BUDGET_MS := 2                                      # temps de plantation par image (ms)
const BUDGET_CHARGEMENT_MS := 20                          # pendant l'écran d'attente (joueur gelé)
const ATTENTE_MAX := 15.0                                 # secondes d'attente du relief réel avant de planter quand même
enum { CONIFERE, FEUILLU, MORT, CONIF_SURANNE, FEUILLU_SURANNE, REJETS, POINTS, FLEURS, ROCHER, PALMIER, SOUCHE }   # les formes (POINTS : fruits sur la couronne ; FLEURS : fleurs, plus nombreuses ; ROCHER : blocs de pierre, 1.29.0 ; PALMIER : climats chauds, 1.49.0)
const NOMS_FORMES := ["conifères", "feuillus", "arbres morts", "conifères surannés", "feuillus surannés", "souches à rejets", "fruits", "fleurs", "rochers", "palmiers", "souches"]
const NB_FORMES := 11                                     # nombre de formes
const RAYONS_TRONCS := [0.016, 0.022, 0.03, 0.018, 0.024, 0.35, 0.0, 0.0, 0.0, 0.02, 0.0]   # (1.30.0) rayon du pied du tronc dans chaque forme (× largeur ; souche : en mètres)
const DENSITE_ROCHERS := 0.3                              # (1.29.0) part des places occupées par un rocher sur la roche (le reste : éboulis, herbe.gd)
const DENSITE_ROCHERS_GLACE := 0.03                       # quelques blocs sur les glaciers (moraines)
const PART_FRUITIERS := 0.08                              # part des places de feuillus qui sont des fruitiers sauvages
const VIE_FRUITIER_MIN := 50.0                            # durée d'une génération de fruitier (années) : de…
const VIE_FRUITIER_MAX := 100.0                           # …à
const DENSITE_MARECAGE := 0.45                            # (1.28.0) part des places occupées dans un marécage boisé (saules, aulnes)
const DENSITE_HUMIDE := 0.04                              # saules isolés dans les prairies humides et les roselières
const DENSITES_URBAINES := {SOL_REEL.VILLE: 0.1, SOL_REEL.EQUIPEMENT: 0.06, SOL_REEL.ACTIVITE: 0.025}   # (1.31.0) arbres des jardins, parcs, friches
const PART_FRUITIERS_VILLE := 0.25                        # part des arbres des jardins qui sont des fruitiers
const DENSITE_HAIE := 0.35                                # (1.31.0) places occupées le long d'un bord de champ ou de route (haie arborée)
const DENSITE_ISOLES := 0.006                             # arbres isolés au milieu des champs et prairies
const BORD_HAIE := 4.0                                    # distance (m) d'un bord où pousse la haie arborée
const DENSITE_VERGER := 0.85                              # part des places occupées dans un verger (le reste : arbres disparus)
const SEUIL_POINTS := 0.2                                 # fleurs ou fruits montrés au-delà de cette part de la saison
const VIE_MIN := 100.0                                    # durée d'une génération d'arbre (années) : de…
const VIE_MAX := 250.0                                    # …à (tirée par place)
const OUVERTES := [SOL_REEL.CHAMP, SOL_REEL.PRAIRIE, SOL_REEL.VILLE, SOL_REEL.EQUIPEMENT, SOL_REEL.ACTIVITE, SOL_REEL.VERGER, SOL_REEL.VIGNE, SOL_REEL.LANDE]   # (1.31.0) parcelles ouvertes : une haie pousse entre deux d'entre elles
const ENJAMBABLE := 0.5                                   # (1.30.0) un obstacle plus bas (m) s'enjambe : pas de collision
const RAYON_TRONC_MIN := 0.06                             # rayon de collision minimal d'un tronc (jeunes arbres, m)
const OBSTACLES_PAR_IMAGE := 80                          # nombre de cylindres de collision créés au plus par image
const VALIDITE_MAX := 600.0                               # un bloc est replanté au moins toutes les 10 min du jeu (croissance)

## Le nœud du relief (sol.gd) : altitude des pieds des arbres.
var sol: Node3D
## Le sol réel (sol_reel.gd) : où est la forêt.
var sol_reel: Node
## Le joueur (on plante autour de lui).
var cible: Node3D
## Faux : forêt cachée (commande « foret non »).
var active := true
## Distance voulue par la commande « foret distance » (m) ; -1 = celle du profil.
var distance_voulue := -1.0
## L'horloge du jeu (temps.gd) : âge des arbres. Sans elle : l'heure du PC.
var temps: Node
## Vitesse du vieillissement (52,2 = un an d'arbre par semaine réelle), commande « foret vitesse », sauvegardée.
var vitesse := AGE.VITESSE_FORET

var _blocs := {}                                          # Vector2i → {noeud, arbres, complet}
var _chantier := {}                                       # bloc en cours de plantation ; vide = aucun
var _attente := {}                                        # Vector2i → instant (s) où le bloc a été voulu pour la 1re fois
var _maillages: Array = []                                # [forme][0 près, 1 loin] → ArrayMesh
var _materiau: ShaderMaterial                             # matière commune
var _a_refaire := false                                   # vrai : tous les blocs sont replantés (relief changé)
var _collisions := {}                                     # (1.30.0) Vector2i → {corps, formes, fait} : corps statique d'un bloc proche
var duree_bloc := 0.0                                     # temps de plantation du dernier bloc (ms, commande foret)


func _ready() -> void:
	_materiau = ShaderMaterial.new()
	_materiau.shader = SHADER
	_materiau.set_shader_parameter("detail_arbre", BATIMENTS.tableau_textures(["ecorce", "feuillage"]))   # (1.63.0) écorce et feuillage
	_materiau.set_shader_parameter("debourre", SAISONS.DEBOURRE)   # (1.46.0) calendrier des feuillus (noyau/saisons.gd)
	_materiau.set_shader_parameter("jaunit", SAISONS.JAUNIT)
	_materiau.set_shader_parameter("chute", SAISONS.CHUTE)
	_materiau.set_shader_parameter("ecart", SAISONS.ECART_ARBRES)
	_materiau.set_shader_parameter("ramure", SAISONS.RAMURE)
	_materiau.set_shader_parameter("couleur_tendre", CHARTE.FEUILLE_TENDRE)   # couleurs de la charte (sRGB : le shader les convertit)
	_materiau.set_shader_parameter("couleur_jaune", CHARTE.FEUILLE_JAUNE)
	_materiau.set_shader_parameter("couleur_roux", CHARTE.FEUILLE_ROUSSE)
	_materiau.set_shader_parameter("couleur_ramure", CHARTE.ARBRE_RAMURE)
	_maillages = [
		[_conifere(8), _conifere(4)],
		[_feuillu(8), _feuillu(4)],
		[_mort(5, true), _mort(3, false)],
		[_conifere_suranne(8), _conifere_suranne(4)],
		[_feuillu_suranne(8), _feuillu_suranne(4)],
		[_rejets(6), _rejets(3)],
		[points_sur(Vector3(0.0, 0.68, 0.0), Vector3(0.29, 0.32, 0.29), 28, 0.018, false), null],   # fruits (de près seulement)
		[points_sur(Vector3(0.0, 0.68, 0.0), Vector3(0.29, 0.32, 0.29), 90, 0.013, false), null],   # fleurs (de près seulement)
		[rocher(8, 5, 0, CHARTE.ROCHER.srgb_to_linear()), rocher(5, 3, 0, CHARTE.ROCHER.srgb_to_linear())],   # rochers (taille 1 m)
		[_palmier(6, 7), _palmier(3, 4)],                 # (1.49.0) palmiers
		[_souche(6), _souche(3)],                         # (1.73.0) souches des arbres abattus
	]


## (1.46.0) Saison des feuillus : jour de l'année du lieu (hémisphère nord ; monde/saisons.gd l'envoie
## une fois par seconde). Tout se fait dans le shader : rien à replanter.
## (1.50.0) Neige sur les arbres : altitude de la neige du climat (m) et neige récente (0-1).
func regler_neige(ligne: float, recente: float) -> void:
	_materiau.set_shader_parameter("neige_ligne", ligne)
	_materiau.set_shader_parameter("neige_recente", recente)
	_materiau.set_shader_parameter("neige_couleur", CHARTE.NEIGE)


func regler_saison(jour: float, biome: Dictionary = {}) -> void:
	_materiau.set_shader_parameter("jour", jour)
	var c := SAISONS.calendrier(biome)                    # (1.49.0) calendrier du climat du lieu
	_materiau.set_shader_parameter("debourre", c[0])
	_materiau.set_shader_parameter("jaunit", c[1])
	_materiau.set_shader_parameter("chute", c[2])


## Instant du jeu (s depuis 1970, UTC).
func maintenant() -> float:
	return float(temps.call("maintenant")) if temps != null else Time.get_unix_time_from_system()


## Distance (m) jusqu'où l'on plante.
func distance() -> float:
	return distance_voulue if distance_voulue >= 0.0 else PROFIL.valeur("arbres")


## Efface tout (téléportation : l'origine change).
func vider() -> void:
	_chantier = {}
	for cle: Vector2i in _blocs:
		(_blocs[cle]["noeud"] as Node).queue_free()
	_blocs.clear()
	_attente.clear()
	for cle: Vector2i in _collisions.keys():
		_retirer_collision(cle)                           # (1.30.0) plus de troncs invisibles à l'ancien endroit


## Replante peu à peu tous les blocs (côtes, lacs ou rivières arrivés : le relief a changé).
func refaire_tout() -> void:
	_a_refaire = true


func _process(_delta: float) -> void:
	if cible == null or sol == null or sol_reel == null:
		return
	visible = active
	var d := distance()
	var p := Vector2(cible.position.x, cible.position.z)
	var centre := Vector2i(floori(p.x / BLOC), floori(p.y / BLOC))
	var r := int(ceil(d / BLOC))                          # blocs de chaque côté
	# 1. Blocs trop loin (avec un bloc de marge : pas d'aller-retour) : retirés.
	for cle: Vector2i in _blocs.keys():
		if _distance_bloc(cle, p) > d + BLOC:
			(_blocs[cle]["noeud"] as Node).queue_free()
			_blocs.erase(cle)
	_suivre_collisions(p)                                 # (1.30.0) corps des blocs proches
	if _a_refaire:
		_a_refaire = false
		for cle: Vector2i in _blocs:
			_blocs[cle]["complet"] = false               # replanté quand son tour revient
		_chantier = {}
	if not active:
		return
	# Blocs dont un arbre a changé de stade (ou dont la croissance a avancé) : à replanter.
	var t_jeu := maintenant()
	for cle: Vector2i in _blocs:
		var b: Dictionary = _blocs[cle]
		if bool(b["complet"]) and (t_jeu >= float(b["jusqua"]) or t_jeu < float(b["depuis"])):
			b["complet"] = false                          # replanté quand son tour revient
	# 2. Le bloc en cours est-il encore voulu ?
	if not _chantier.is_empty() and _distance_bloc(_chantier["cle"], p) > d:
		_chantier = {}
	var budget := BUDGET_CHARGEMENT_MS if bool(cible.get("gele")) else BUDGET_MS
	var fin_us := Time.get_ticks_usec() + budget * 1000   # fin du temps permis (µs)
	# 3. Prochain bloc : le plus proche des blocs absents ou incomplets.
	if _chantier.is_empty():
		var meilleur := Vector2i.MAX
		var meilleure_d := INF
		for dz in range(-r, r + 1):
			for dx in range(-r, r + 1):
				var cle := centre + Vector2i(dx, dz)
				var dc := _distance_bloc(cle, p)
				if dc > d or dc >= meilleure_d:
					continue
				if _blocs.has(cle) and bool(_blocs[cle]["complet"]):
					continue                              # déjà planté avec le vrai relief
				if not _pret(cle):
					continue                              # relief ou carte du sol pas encore là
				meilleur = cle
				meilleure_d = dc
		if meilleur != Vector2i.MAX:
			_commencer(meilleur)
	# 4. Plantation dans le temps permis.
	if not _chantier.is_empty():
		_avancer(fin_us)


# Distance (m) du joueur au plus proche point d'un bloc.
func _distance_bloc(cle: Vector2i, p: Vector2) -> float:
	var x0 := cle.x * BLOC
	var z0 := cle.y * BLOC
	var dx := maxf(0.0, maxf(x0 - p.x, p.x - (x0 + BLOC)))
	var dz := maxf(0.0, maxf(z0 - p.y, p.y - (z0 + BLOC)))
	return sqrt(dx * dx + dz * dz)


# Vrai quand on peut planter ce bloc : carte du sol réel là (ou jamais) et relief réel là (ou attendu assez).
func _pret(cle: Vector2i) -> bool:
	var t := Time.get_ticks_msec() / 1000.0
	var t0: float = _attente.get_or_add(cle, t)
	for coin: Vector2 in [Vector2(0.5, 0.5), Vector2(0.05, 0.05), Vector2(0.95, 0.95), Vector2(0.05, 0.95), Vector2(0.95, 0.05)]:
		var x := (cle.x + coin.x) * BLOC
		var z := (cle.y + coin.y) * BLOC
		var ll := GEO.lat_lon(x, z)
		if sol_reel.classe(ll.x, ll.y) < 0 and sol_reel.en_chargement() > 0:
			return false                                  # la carte du sol arrive encore
		if int(sol.altitude.etat(x, z)) == 0 and t - t0 < ATTENTE_MAX:
			return false                                  # le relief réel arrive encore
	return true


# Prépare la plantation d'un bloc : rangées de la grille fixe qui le traversent.
func _commencer(cle: Vector2i) -> void:
	var x0 := cle.x * BLOC
	var z0 := cle.y * BLOC
	var nord := GEO.lat_lon(x0, z0 - PAS)                  # un peu au-delà du bloc (les points sont décalés)
	var sud := GEO.lat_lon(x0, z0 + BLOC + PAS)
	var dlat := PAS / GEO.METRES_PAR_DEGRE                  # écart entre deux rangées (degrés)
	_chantier = {
		"cle": cle, "x0": x0, "z0": z0,
		"i": floori(sud.x / dlat), "i_fin": ceili(nord.x / dlat),   # rangées du sud au nord
		"j": 0, "j_fin": 0, "rangee": false,                # points de la rangée en cours (rangee faux : à calculer)
		"tampons": _tampons_vides(),                        # données par forme
		"instant": maintenant(),                            # même instant pour tous les arbres du bloc
		"jusqua": maintenant() + VALIDITE_MAX,              # instant où un arbre du bloc changera de stade
		"stades": PackedInt32Array([0, 0, 0, 0, 0, 0, 0]),  # nombre d'arbres par stade (commande foret)
		"complet": true, "debut": Time.get_ticks_usec(), "duree": 0,
		"cueillables": [],                                  # (1.41.0) fruitiers aux fruits mûrs : [clé, espèce, pied, rayon]
		"abattables": PackedFloat32Array(),                 # (1.73.0) arbres qu'on peut abattre : 8 nombres chacun (i, j, x, pied y, z, rayon, hauteur, forme)
		"sol_attendu": int(sol_reel.en_chargement()) > 0,   # vrai : des cartes du sol arrivent encore
	}


# Un tableau de données vide par forme.
func _tampons_vides() -> Array:
	var t: Array = []
	for f: int in NB_FORMES + 1:                         # (+ 1 : les obstacles, 1.30.0)
		t.append(PackedFloat32Array())
	return t


# Plante jusqu'à fin_us (µs), puis pose le bloc quand toutes ses rangées sont faites.
func _avancer(fin_us: int) -> void:
	var c := _chantier
	var t0 := Time.get_ticks_usec()
	var x0: float = c["x0"]
	var z0: float = c["z0"]
	var dlat := PAS / GEO.METRES_PAR_DEGRE
	var i: int = c["i"]
	var i_fin: int = c["i_fin"]
	var j: int = c["j"]
	var j_fin: int = c["j_fin"]
	var rangee: bool = c["rangee"]
	var tampons: Array = c["tampons"]                       # (tableau partagé : les données y sont ajoutées)
	var n := 0
	while i <= i_fin:
		var lat_rangee := (i + 0.5) * dlat                  # latitude de la rangée i
		var dlon := PAS / (GEO.METRES_PAR_DEGRE * maxf(0.01, cos(deg_to_rad(lat_rangee))))   # écart en longitude sur cette rangée
		if not rangee:                                    # nouvelle rangée : ses points qui touchent le bloc
			var ouest := GEO.lat_lon(x0 - PAS, z0).y
			var est := GEO.lat_lon(x0 + BLOC + PAS, z0).y
			j = floori(ouest / dlon)
			j_fin = ceili(est / dlon)
			rangee = true
		while j <= j_fin:
			var t := _planter(i, j, dlat, dlon, x0, z0)    # [forme, 16 nombres] ou []
			if not t.is_empty():
				_ajouter(tampons, int(t[0]), t[1])         # données rangées avec leur forme
				var obstacle: PackedFloat32Array = t[2]
				if not obstacle.is_empty():
					_ajouter(tampons, NB_FORMES, obstacle)   # (1.30.0) collisions : [x, y du pied, z, rayon, hauteur] par obstacle
			j += 1
			n += 1
			if n % 16 == 0 and Time.get_ticks_usec() > fin_us:
				break
		if j > j_fin:                                     # rangée finie : la suivante sera calculée
			i += 1
			rangee = false
		if Time.get_ticks_usec() > fin_us:
			break
	c["i"] = i
	c["j"] = j
	c["j_fin"] = j_fin
	c["rangee"] = rangee
	c["duree"] = int(c["duree"]) + Time.get_ticks_usec() - t0
	if i > i_fin:
		_poser()


# Ajoute les données d'un arbre au tableau de sa forme (un PackedFloat32Array lu dans un Array est une
# copie : on la remet en place après l'ajout).
func _ajouter(tampons: Array, forme: int, donnees: PackedFloat32Array) -> void:
	var t: PackedFloat32Array = tampons[forme]
	t.append_array(donnees)
	tampons[forme] = t


# Un point de la grille fixe : un arbre ou rien. Rend [forme, données de l'instance] ou [].
func _planter(i: int, j: int, dlat: float, dlon: float, x0: float, z0: float) -> Array:
	var lat := (i + 0.5 + 0.9 * (alea(i, j, 1) - 0.5)) * dlat   # place décalée au hasard dans sa case
	var lon := (j + 0.5 + 0.9 * (alea(i, j, 2) - 0.5)) * dlon
	var p := GEO.xz(lat, lon)
	if p.x < x0 or p.x >= x0 + BLOC or p.y < z0 or p.y >= z0 + BLOC:
		return []                                         # appartient à un bloc voisin
	var u := lat * GEO.METRES_PAR_DEGRE                   # position en mètres sur une grille fixe (bruits)
	var v := lon * GEO.METRES_PAR_DEGRE * cos(deg_to_rad(lat))
	var chance := DENSITE * smoothstep(0.28, 0.5, bruit(u / 45.0, v / 45.0, 3))   # clairières
	var tirage := alea(i, j, 4)
	if not _chantier.has("biome"):
		_chantier["biome"] = CLIMAT.biome(lat, lon)       # (1.49.0) biome du bloc (lu au premier arbre)
	var bio: Dictionary = _chantier["biome"]
	var densite_climat := float(bio["densite"])           # moins d'arbres dans les steppes, plus sous les tropiques
	chance = minf(0.85, chance * maxf(densite_climat, 1.0))
	if tirage >= maxf(chance, DENSITE_VERGER):
		return []                                         # place vide (tirage d'abord : évite de lire la carte)
	var classe: int = sol_reel.classe(lat, lon)
	if classe < 0:
		if bool(_chantier["sol_attendu"]):
			_chantier["complet"] = false                  # carte du sol pas encore là : on réessaiera (sinon : jamais là)
		return []
	if classe == SOL_REEL.ROCHE or classe == SOL_REEL.GLACE:
		return _rocher_ici(i, j, p, u, v, tirage, classe, x0, z0)   # (1.29.0) blocs de pierre, pas d'arbre
	var verger := classe == SOL_REEL.VERGER               # verger (1.27.0) : fruitiers en rangs
	var haie := false                                     # (1.31.0) arbre d'une haie (bord de champ ou de route)
	if verger:
		var p0 := GEO.xz((i + 0.5) * dlat, (j + 0.5) * dlon)   # place exacte de la grille (rangs alignés)
		if tirage >= DENSITE_VERGER or p0.x < x0 or p0.x >= x0 + BLOC or p0.y < z0 or p0.y >= z0 + BLOC:
			return []                                     # arbre disparu, ou place d'un bloc voisin
		p = p0
	elif classe == SOL_REEL.MARECAGE:
		if tirage >= DENSITE_MARECAGE * smoothstep(0.2, 0.45, bruit(u / 45.0, v / 45.0, 3)):
			return []                                     # mares et clairières du marécage
	elif classe == SOL_REEL.HUMIDE or classe == SOL_REEL.ROSELIERE:
		if tirage >= DENSITE_HUMIDE:
			return []                                     # un saule de loin en loin
	elif DENSITES_URBAINES.has(classe):                  # (1.31.0) ville, équipement, zone d'activité : arbres épars
		if tirage >= float(DENSITES_URBAINES[classe]):
			return []
	elif classe == SOL_REEL.PRAIRIE or classe == SOL_REEL.CHAMP:   # (1.31.0) arbres isolés, haies des bords
		if tirage >= DENSITE_HAIE:
			return []
		if tirage >= DENSITE_ISOLES:
			if bord(sol_reel, lat, lon, classe, BORD_HAIE) == 0:
				return []                                 # ni bord de route, ni bord de champ : pas de haie ici
			haie = true
	elif classe != SOL_REEL.FORET or tirage >= chance:
		return []
	var mouille := classe == SOL_REEL.MARECAGE or classe == SOL_REEL.HUMIDE or classe == SOL_REEL.ROSELIERE   # (1.28.0) saules et aulnes
	if not verger and densite_climat < 1.0 and alea(i, j, 18) >= densite_climat:
		return []                                         # (1.49.0) climat sec ou froid : arbres rares
	var h: float = sol.altitude.hauteur(p.x, p.y)
	if h < 0.3:
		return []                                         # pas dans la mer
	var limite := float(bio["limite_arbres"])             # (1.49.0) au-dessus : plus d'arbres (montagne)
	if h > limite or alea(i, j, 19) < smoothstep(limite - 300.0, limite, h):
		return []                                         # de plus en plus rares en montant
	var climat_chaud := String(bio["code"]).begins_with("A") or String(bio["code"]).begins_with("B")   # tropiques, déserts : pas de pommiers
	# Âge : la place vit des générations successives ; tout dépend de l'instant du bloc et du numéro de la place.
	var resineux := float(bio["resineux"])                # (1.49.0) part moyenne de conifères du climat (0,5 à Canéjan)
	resineux = maxf(resineux, smoothstep(limite - 600.0, limite - 100.0, h) * 0.9)   # près de la limite des arbres : sapins
	var part_conif := 0.0 if mouille or haie else smoothstep(0.3, 0.7, bruit(u / 160.0, v / 160.0, 7) + (resineux - 0.5) * 1.2)
	if DENSITES_URBAINES.has(classe):
		part_conif *= 0.4                                 # (1.31.0) jardins et parcs : surtout des feuillus   # bosquets de conifères ou de feuillus (aucun conifère les pieds dans l'eau)
	var part_fruit := PART_FRUITIERS_VILLE if classe == SOL_REEL.VILLE else PART_FRUITIERS   # (1.31.0) jardins : beaucoup de fruitiers
	var fruitier := verger or (not mouille and not climat_chaud and alea(i, j, 16) < part_fruit * (1.0 - part_conif))    # place d'un fruitier (toujours la même)
	var espece: String = FRUITS.FRUITIERS[int(alea(i, j, 17) * FRUITS.FRUITIERS.size()) % FRUITS.FRUITIERS.size()] if fruitier else ""
	if verger:
		espece = FRUITS.VERGERS[int(alea(i, j, 17) * FRUITS.VERGERS.size()) % FRUITS.VERGERS.size()]   # pommiers surtout
	var vite := AGE.VITESSE_FRUITIERS if fruitier else vitesse   # fruitiers : un an par mois
	var vie := lerpf(VIE_FRUITIER_MIN, VIE_FRUITIER_MAX, alea(i, j, 14)) if fruitier else lerpf(VIE_MIN, VIE_MAX, alea(i, j, 14))   # durée d'une génération à cette place (années)
	var ans := AGE.annees(float(_chantier["instant"]), vite)
	var e := AGE.etat(ans, vie, alea(i, j, 15))           # [génération, stade, part du stade, part de la vie]
	var generation: int = e[0]
	var stade: int = e[1]
	var part: float = e[2]
	var avant := AGE.avant_changement(ans, vie, alea(i, j, 15)) * AGE.AN / vite   # secondes du jeu avant le prochain stade
	_chantier["jusqua"] = minf(float(_chantier["jusqua"]), float(_chantier["instant"]) + avant + 1.0)
	var g := 64 + (generation & 4095) * 8                 # graines de cette génération (espèce, taille, pose…)
	if stade == AGE.REJETS:
		g = 64 + ((generation - 1) & 4095) * 8            # la souche est celle de l'arbre d'avant
	var stades: PackedInt32Array = _chantier["stades"]
	stades[stade] += 1
	_chantier["stades"] = stades
	var conif := alea(i, j, g) < part_conif and not fruitier   # l'espèce peut changer d'une génération à l'autre
	var adulte := lerpf(12.0, 26.0, alea(i, j, g + 1)) if conif else lerpf(9.0, 20.0, alea(i, j, g + 1))   # taille adulte (m)
	match espece:
		"pommier", "poirier":
			adulte = lerpf(4.0, 6.5, alea(i, j, g + 1)) if verger else lerpf(5.0, 9.0, alea(i, j, g + 1))   # petits arbres (taillés au verger)
		"merisier":
			adulte = lerpf(10.0, 18.0, alea(i, j, g + 1))
		"chataignier":
			adulte = lerpf(12.0, 22.0, alea(i, j, g + 1))
	if haie and espece == "":
		adulte = lerpf(6.0, 14.0, alea(i, j, g + 1))      # (1.31.0) arbre de haie : plus petit (taillé autrefois)
	var largeur := lerpf(0.8, 1.25, alea(i, j, g + 2))
	var mouillee := Vector3.ONE                           # teinte de l'espèce des lieux mouillés (× teinte de l'âge)
	if mouille:
		var saule := classe != SOL_REEL.MARECAGE or alea(i, j, g + 7) < 0.6   # isolés : toujours des saules ; marécage : saules et aulnes
		if saule:
			adulte = lerpf(5.0, 11.0, alea(i, j, g + 1))  # saule : petit, large, argenté
			largeur = lerpf(1.2, 1.6, alea(i, j, g + 2))
			mouillee = CHARTE.ARBRE_SAULE
		else:
			adulte = lerpf(10.0, 18.0, alea(i, j, g + 1)) # aulne : plus haut, plus sombre
			largeur = lerpf(0.75, 1.0, alea(i, j, g + 2))
			mouillee = CHARTE.ARBRE_AULNE
	var palmier := not conif and not fruitier and not mouille and alea(i, j, g + 9) < float(bio["palmiers"])   # (1.49.0) palmier
	if palmier:
		adulte = lerpf(8.0, 18.0, alea(i, j, g + 1))      # palmier : haut et étroit
		largeur = lerpf(0.6, 0.8, alea(i, j, g + 2))
	elif not conif:
		var teinte_climat: Vector3 = bio["teinte"]        # (1.49.0) feuillage du climat (vert profond, vert-gris…)
		mouillee *= teinte_climat
	var hauteur := adulte * AGE.taille(stade, part)
	var forme := CONIFERE if conif else (PALMIER if palmier else FEUILLU)
	var nuance := 0.82 + 0.3 * alea(i, j, g + 5)          # arbre plus clair ou plus sombre
	var teinte := mouillee                                # teinte selon l'espèce et l'âge (multipliée à la nuance)
	var penche := 0.06 * (alea(i, j, g + 4) - 0.5)        # légère inclinaison
	match stade:
		AGE.JEUNE:
			teinte *= Vector3(1.08, 1.12, 0.9)            # vert tendre
		AGE.TRES_VIEUX:
			largeur *= 1.15                               # couronne étalée
			teinte *= Vector3(0.85, 0.85, 0.85)           # plus sombre
		AGE.SURANNE:
			forme = CONIF_SURANNE if conif else FEUILLU_SURANNE
			teinte *= Vector3(1.05, 0.92, 0.65)           # feuillage qui jaunit
			penche *= 2.0
		AGE.FLETRI:
			forme = MORT
			hauteur *= lerpf(0.9, 0.7, part)              # cime qui casse peu à peu
			penche = 0.22 * (alea(i, j, g + 4) - 0.5) * (1.0 + part)   # penche de plus en plus
			largeur = 1.0
		AGE.REJETS:
			forme = REJETS
			hauteur = lerpf(0.6, 1.4, part)               # pousses qui montent (forme en mètres)
			largeur = 1.0
	var abattu := ABATTUS.ecoule(ABATTUS.cle(i, j), float(_chantier["instant"]))   # (1.73.0) arbre abattu : souche, puis repousse
	if abattu >= 0.0 and forme != REJETS:
		_chantier["jusqua"] = minf(float(_chantier["jusqua"]), float(_chantier["instant"]) + ABATTUS.avant_changement(abattu))
		if abattu < ABATTUS.SOUCHE_S:
			var rs := maxf(0.15, hauteur * largeur * float(RAYONS_TRONCS[forme]) * 1.25)   # la souche a le pied de l'arbre
			var bs := Basis(Vector3.UP, alea(i, j, g + 3) * TAU) * Basis.from_scale(Vector3(rs, 0.45, rs))
			var os := Vector3(p.x - x0 - BLOC * 0.5, h - 0.05, p.y - z0 - BLOC * 0.5)
			return [SOUCHE, PackedFloat32Array([
				bs.x.x, bs.y.x, bs.z.x, os.x,
				bs.x.y, bs.y.y, bs.z.y, os.y,
				bs.x.z, bs.y.z, bs.z.z, os.z,
				nuance, nuance, nuance, alea(i, j, g + 8)]), PackedFloat32Array()]   # (0,45 m : on l'enjambe, pas de collision)
		if forme == MORT or forme == CONIF_SURANNE or forme == FEUILLU_SURANNE:
			forme = CONIFERE if conif else (PALMIER if palmier else FEUILLU)   # la repousse est un jeune arbre vivant
		hauteur *= ABATTUS.facteur(abattu)                # repousse : de 6 % à toute la taille
		teinte *= Vector3(1.08, 1.12, 0.9)                # vert tendre
		penche = 0.0
	var w := hauteur * largeur
	if forme == REJETS:
		w = 1.0                                           # souche à sa taille (m)
	var angle := alea(i, j, g + 3) * TAU
	var base := Basis(Vector3.UP, angle) * Basis(Vector3.RIGHT, penche) * Basis.from_scale(Vector3(w, hauteur, w))
	var o := Vector3(p.x - x0 - BLOC * 0.5, h - 0.3, p.y - z0 - BLOC * 0.5)   # depuis le milieu du bloc ; un peu enfoncé (pente)
	var chaud := 0.06 * (alea(i, j, g + 6) - 0.5)         # un peu plus jaune ou plus bleu
	var d := PackedFloat32Array([
		base.x.x, base.y.x, base.z.x, o.x,
		base.x.y, base.y.y, base.z.y, o.y,
		base.x.z, base.y.z, base.z.z, o.z,
		nuance * (1.0 + chaud) * teinte.x, nuance * teinte.y, nuance * (1.0 - chaud) * teinte.z, alea(i, j, g + 8)])   # a : avance ou retard de l'arbre sur la saison (1.46.0)
	if forme == MORT or forme == CONIF_SURANNE or forme == FEUILLU_SURANNE:   # (1.43.0) bois mort au pied des arbres morts ou mourants
		(_chantier["cueillables"] as Array).append([CUEILLIES.cle("b", i, j, g), "bois_mort", Vector3(p.x, h, p.y), 0.8])   # (déjà ramassé : écarté à la recherche)
	if fruitier and (stade == AGE.MATURE or stade == AGE.VIEUX or stade == AGE.TRES_VIEUX):
		var jour := FRUITS.jour_du_lieu(float(_chantier["instant"]), lat)
		var c := couleur_saison(espece, jour)             # fleurs ou fruits de la saison
		if c.a > 0.0 and CUEILLIES.murs(espece, jour):    # (1.41.0) fruits mûrs : à cueillir, sauf si on vient de le faire
			var cle := CUEILLIES.cle("a", i, j, g)        # place et génération de cet arbre
			if CUEILLIES.cueillie(cle, float(_chantier["instant"])):
				c.a = 0.0                                 # cueilli : plus de fruits jusqu'à ce qu'ils repoussent
			else:
				(_chantier["cueillables"] as Array).append([cle, espece, Vector3(p.x, h, p.y), 1.2])   # au pied (branches basses, fruits tombés)
		if c.a > 0.0:
			var cl := c.srgb_to_linear()
			var en_fleurs := FRUITS.etat(espece, FRUITS.jour_du_lieu(float(_chantier["instant"]), lat)).x > SEUIL_POINTS
			_ajouter(_chantier["tampons"], FLEURS if en_fleurs else POINTS, PackedFloat32Array([
				base.x.x, base.y.x, base.z.x, o.x,
				base.x.y, base.y.y, base.z.y, o.y,
				base.x.z, base.y.z, base.z.z, o.z,
				cl.r, cl.g, cl.b, 1.0]))
		_chantier["fruitiers"] = int(_chantier.get("fruitiers", 0)) + 1
	# (1.30.0) Collision : le tronc (rayon de son pied dans la forme × largeur), sauf ce qu'on enjambe.
	var obstacle := PackedFloat32Array()
	var haut := 0.7 if forme == REJETS else hauteur       # souche : 0,7 m
	if haut >= ENJAMBABLE:
		var rayon := maxf(RAYON_TRONC_MIN, w * float(RAYONS_TRONCS[forme]))
		obstacle = PackedFloat32Array([o.x, o.y, o.z, rayon, haut + 0.3])   # (le pied est enfoncé de 0,3 m)
	if forme != REJETS and hauteur >= 2.5 and abattu < 0.0:   # (1.73.0) un arbre qu'on peut abattre (pas une souche, pas une pousse)
		var liste: PackedFloat32Array = _chantier["abattables"]
		liste.append_array(PackedFloat32Array([i, j, p.x, h, p.y, maxf(RAYON_TRONC_MIN, w * float(RAYONS_TRONCS[forme])), hauteur, forme]))
		_chantier["abattables"] = liste                   # (copie : remise en place)
	return [forme, d, obstacle]


# Rocher (1.29.0) : bloc de 0,4 à 3,5 m, plus gros par endroits (chaos de blocs), à moitié enterré,
# tourné et aplati au hasard fixe ; lichens (teinte un peu verte ou rousse) dans la nuance.
func _rocher_ici(i: int, j: int, p: Vector2, u: float, v: float, tirage: float, classe: int, x0: float, z0: float) -> Array:
	if tirage >= (DENSITE_ROCHERS if classe == SOL_REEL.ROCHE else DENSITE_ROCHERS_GLACE):
		return []
	var h: float = sol.altitude.hauteur(p.x, p.y)
	if h < -50.0:
		return []                                         # (relief absent)
	var chaos := lerpf(0.6, 1.6, bruit(u / 30.0, v / 30.0, 51))   # zones de gros blocs
	var t := alea(i, j, 52)
	var s := lerpf(0.4, 3.5, t * t) * chaos               # surtout des petits, quelques gros
	var base := Basis(Vector3.UP, alea(i, j, 53) * TAU) * Basis(Vector3.RIGHT, 0.3 * (alea(i, j, 54) - 0.5)) * Basis.from_scale(
		Vector3(s * lerpf(0.8, 1.4, alea(i, j, 55)), s * lerpf(0.55, 1.0, alea(i, j, 56)), s * lerpf(0.8, 1.4, alea(i, j, 57))))
	var o := Vector3(p.x - x0 - BLOC * 0.5, h - 0.12 * s, p.y - z0 - BLOC * 0.5)   # un peu enterré (pente)
	var n := lerpf(0.8, 1.15, alea(i, j, 58))             # pierre plus claire ou plus sombre
	var lichen := 0.08 * (alea(i, j, 59) - 0.5)           # un peu vert (lichen) ou un peu roux
	# (1.30.0) Collision : cylindre du bas au haut de la boule (forme : -0,2 à 0,6 × hauteur), large de 0,9 × le
	# plus petit côté ; rien si le dessus dépasse le sol de moins d'ENJAMBABLE.
	var obstacle := PackedFloat32Array()
	var sy := base.y.length()                             # hauteur du rocher (échelle en y)
	if o.y + 0.6 * sy - h >= ENJAMBABLE:
		var rayon := 0.45 * minf(base.x.length(), base.z.length())
		obstacle = PackedFloat32Array([o.x, o.y - 0.2 * sy, o.z, rayon, 0.8 * sy])
	return [ROCHER, PackedFloat32Array([
		base.x.x, base.y.x, base.z.x, o.x,
		base.x.y, base.y.y, base.z.y, o.y,
		base.x.z, base.y.z, base.z.z, o.z,
		n * (1.0 + lichen), n * (1.0 + absf(lichen) * 0.6), n * (1.0 - lichen), 1.0]), obstacle]


## (1.31.0) Bord d'une parcelle (logique de lecture de la carte du sol, sert aussi à herbe.gd) : regarde à « m »
## mètres au nord, au sud, à l'est et à l'ouest. Rend 1 si une route, un chemin ou une voie ferrée y passe,
## 2 si une autre parcelle de terre ouverte commence (champ, prairie, jardin… : là pousse la haie), 0 sinon.
static func bord(sol_reel: Node, lat: float, lon: float, classe: int, m: float) -> int:
	var dlat := m / GEO.METRES_PAR_DEGRE                  # m mètres en latitude…
	var dlon := m / (GEO.METRES_PAR_DEGRE * maxf(0.01, cos(deg_to_rad(lat))))   # …et en longitude
	var trouve := 0
	for d: Vector2 in [Vector2(dlat, 0.0), Vector2(-dlat, 0.0), Vector2(0.0, dlon), Vector2(0.0, -dlon)]:
		var k: int = sol_reel.classe(lat + d.x, lon + d.y)
		if k == SOL_REEL.ROUTE or k == SOL_REEL.CHEMIN or k == SOL_REEL.RAIL:
			return 1                                      # bord de route : le plus fort
		if k != classe and OUVERTES.has(k):
			trouve = 2                                    # autre parcelle ouverte : bord de champ
	return trouve


## Logique pure (forme) : un rocher de 1 m (boule bosselée à faces plates, posée à y 0, un peu enterrée),
## « cotes » × « anneaux » ; « graine » change les bosses. Sert aussi aux cailloux de herbe.gd.
static func rocher(cotes: int, anneaux: int, graine: int, couleur: Color) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var centre := Vector3(0.0, 0.2, 0.0)                  # le bas de la boule est sous le sol
	var points: Array[PackedVector3Array] = []
	for a in anneaux + 1:
		var anneau := PackedVector3Array()
		var phi := PI * a / anneaux                       # 0 au sommet, PI en bas
		for k in cotes:
			var q := TAU * (k + 0.5 * (a % 2)) / cotes    # anneaux décalés d'un demi-côté : facettes en losanges
			var bosse := 0.75 + 0.5 * alea(a, k if a > 0 and a < anneaux else 0, 60 + graine)   # (pôles : un seul point)
			anneau.append(centre + Vector3(sin(phi) * cos(q), cos(phi) * 0.8, sin(phi) * sin(q)) * 0.5 * bosse)
		points.append(anneau)
	for a in anneaux:
		for k in cotes:
			var k2 := (k + 1) % cotes
			var tris: Array = [[points[a][k], points[a][k2], points[a + 1][k]], [points[a][k2], points[a + 1][k2], points[a + 1][k]]]
			for t: Array in tris:
				var p0: Vector3 = t[0]
				var p1: Vector3 = t[1]
				var p2: Vector3 = t[2]
				var nf := (p1 - p0).cross(p2 - p0)        # normale de la face
				if nf.length() < 1e-6:
					continue                              # triangle plat (pôle)
				if nf.dot((p0 + p1 + p2) / 3.0 - centre) < 0.0:
					nf = -nf                              # vers l'extérieur
					var e := p1
					p1 = p2
					p2 = e
				nf = nf.normalized()
				for q: Vector3 in [p0, p2, p1]:           # (Godot : face avant dans le sens horaire vue de dehors)
					st.set_normal(nf)
					st.set_color(couleur)
					st.add_vertex(q)
	return st.commit()


## (1.41.0) Fruitiers aux fruits mûrs à moins de « portee » m du point p (bord de la zone sous l'arbre) :
## liste de [clé, espèce, pied, rayon], sans ceux qu'on vient de cueillir.
func cueillables_pres(p: Vector3, portee: float) -> Array:
	var liste := []
	var instant := maintenant()
	var centre := Vector2i(floori(p.x / BLOC), floori(p.z / BLOC))
	for dz in range(-1, 2):
		for dx in range(-1, 2):
			var cle := centre + Vector2i(dx, dz)
			if not _blocs.has(cle):
				continue
			for f: Array in _blocs[cle]["cueillables"]:
				var q: Vector3 = f[2]
				var rayon: float = f[3]
				if Vector2(q.x - p.x, q.z - p.z).length() - rayon > portee or absf(q.y - p.y) > 3.0:
					continue                              # trop loin
				if CUEILLIES.cueillie(str(f[0]), instant):
					continue                              # déjà cueilli
				liste.append(f)
	return liste


## (1.73.0) Arbres qu'on peut abattre à moins de « portee » m du point p (bord du tronc) : liste de
## [clé, rayon du pied, hauteur, forme, pied (Vector3)], sans ceux déjà abattus. Le plus proche d'abord.
func abattables_pres(p: Vector3, portee: float) -> Array:
	var liste := []
	var instant := maintenant()
	var centre := Vector2i(floori(p.x / BLOC), floori(p.z / BLOC))
	for dz in range(-1, 2):
		for dx in range(-1, 2):
			var cle := centre + Vector2i(dx, dz)
			if not _blocs.has(cle):
				continue
			var a: PackedFloat32Array = _blocs[cle]["abattables"]
			for k in range(0, a.size(), 8):
				var d := Vector2(a[k + 2] - p.x, a[k + 4] - p.z).length() - a[k + 5]
				if d > portee or absf(a[k + 3] - p.y) > 3.0:
					continue
				var c := ABATTUS.cle(int(a[k]), int(a[k + 1]))
				if ABATTUS.ecoule(c, instant) >= 0.0:
					continue                              # déjà abattu (le bloc sera replanté)
				liste.append([c, a[k + 5], a[k + 6], int(a[k + 7]), Vector3(a[k + 2], a[k + 3], a[k + 4]), d])
	liste.sort_custom(func(u: Array, v: Array) -> bool: return float(u[5]) < float(v[5]))
	return liste


## (1.41.0) Replante le bloc qui contient ce point (fruits cueillis ou repoussés).
func replanter_pres(p: Vector3) -> void:
	var cle := Vector2i(floori(p.x / BLOC), floori(p.z / BLOC))
	if _blocs.has(cle):
		_blocs[cle]["complet"] = false                    # replanté quand son tour revient


## Couleur des fleurs ou des fruits d'une espèce au jour j (du lieu), d'après la charte ; alpha 0 = rien
## à montrer (hors saison, rien en hiver).
static func couleur_saison(espece: String, j: float) -> Color:
	var s := FRUITS.etat(espece, j)
	var couleurs: Array = CHARTE.FRUITS_COULEURS[espece]
	if s.x > SEUIL_POINTS:
		return couleurs[0]                                # en fleurs
	if s.y > SEUIL_POINTS:
		var demi: Color = couleurs[1]
		var mur: Color = couleurs[2]
		if s.z < 0.5:
			return CHARTE.FRUIT_VERT.lerp(demi, s.z * 2.0)   # vert qui tourne
		return demi.lerp(mur, s.z * 2.0 - 1.0)            # puis mûr
	return Color(0.0, 0.0, 0.0, 0.0)


# Bloc fini : un nœud au milieu du bloc, deux MultiMesh par forme (près avec ombres, loin sans).
func _poser() -> void:
	var c := _chantier
	var cle: Vector2i = c["cle"]
	var noeud := Node3D.new()
	noeud.position = Vector3(float(c["x0"]) + BLOC * 0.5, 0.0, float(c["z0"]) + BLOC * 0.5)
	var detail := PROFIL.valeur("arbres_detail")
	var tampons: Array = c["tampons"]
	var total := 0
	for forme: int in NB_FORMES:
		var donnees: PackedFloat32Array = tampons[forme]
		var nombre := donnees.size() / 16
		if nombre == 0:
			continue
		total += nombre
		for loin: int in 2:
			if _maillages[forme][loin] == null:
				continue                                  # (fleurs et fruits : pas de forme lointaine)
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.use_custom_data = true                     # nuance de chaque arbre
			mm.mesh = _maillages[forme][loin]
			mm.instance_count = nombre
			mm.buffer = donnees                           # 12 nombres de position + 4 de nuance par arbre
			var mi := MultiMeshInstance3D.new()
			mi.multimesh = mm
			mi.material_override = _materiau
			if loin == 0:
				mi.visibility_range_end = detail          # formes détaillées près du joueur
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if forme == POINTS or forme == FLEURS else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
			else:
				mi.visibility_range_begin = detail        # formes simples au-delà
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			noeud.add_child(mi)
	if _blocs.has(cle):
		(_blocs[cle]["noeud"] as Node).queue_free()       # remplace l'ancienne version
	add_child(noeud)
	_blocs[cle] = {"noeud": noeud, "arbres": total, "complet": bool(c["complet"]),
		"depuis": float(c["instant"]) - 1.0, "jusqua": float(c["jusqua"]), "stades": c["stades"],
		"fruitiers": int(c.get("fruitiers", 0)), "points": ((tampons[POINTS] as PackedFloat32Array).size() + (tampons[FLEURS] as PackedFloat32Array).size()) / 16,
		"obstacles": tampons[NB_FORMES],                  # (1.30.0) collisions du bloc (5 nombres par obstacle)
		"cueillables": c["cueillables"],                  # (1.41.0) fruitiers aux fruits mûrs
		"abattables": c["abattables"]}                    # (1.73.0) arbres à abattre
	_retirer_collision(cle)                               # anciens troncs : refaits à l'image suivante avec les nouveaux
	duree_bloc = int(c["duree"]) / 1000.0
	_chantier = {}


# (1.30.0) Collisions : un corps statique pour chaque bloc posé à moins de PROFIL « collisions » du joueur,
# créé peu à peu (OBSTACLES_PAR_IMAGE cylindres par image), retiré au-delà (avec un bloc de marge).
func _suivre_collisions(p: Vector2) -> void:
	var portee := PROFIL.valeur("collisions")
	for cle: Vector2i in _collisions.keys():
		if not _blocs.has(cle) or _distance_bloc(cle, p) > portee + BLOC * 0.5:
			_retirer_collision(cle)                       # bloc parti ou trop loin
	var reste := OBSTACLES_PAR_IMAGE
	for cle: Vector2i in _blocs:
		if reste <= 0:
			return
		if _distance_bloc(cle, p) > portee:
			continue
		var b: Dictionary = _blocs[cle]
		var obstacles: PackedFloat32Array = b["obstacles"]
		if not _collisions.has(cle):
			var corps := PhysicsServer3D.body_create()
			PhysicsServer3D.body_set_mode(corps, PhysicsServer3D.BODY_MODE_STATIC)
			PhysicsServer3D.body_set_space(corps, get_world_3d().space)
			PhysicsServer3D.body_set_state(corps, PhysicsServer3D.BODY_STATE_TRANSFORM, Transform3D(Basis(), (b["noeud"] as Node3D).position))   # au milieu du bloc
			PhysicsServer3D.body_set_collision_layer(corps, 1)    # même couche que le relief
			PhysicsServer3D.body_set_collision_mask(corps, 0)     # (immobile : ne cherche rien)
			_collisions[cle] = {"corps": corps, "formes": [], "fait": 0}
		var c: Dictionary = _collisions[cle]
		var fait: int = c["fait"]
		var formes: Array = c["formes"]
		while fait < obstacles.size() and reste > 0:
			var forme := PhysicsServer3D.cylinder_shape_create()
			var hauteur := obstacles[fait + 4]
			PhysicsServer3D.shape_set_data(forme, {"radius": obstacles[fait + 3], "height": hauteur})
			PhysicsServer3D.body_add_shape(c["corps"], forme, Transform3D(Basis(), Vector3(obstacles[fait], obstacles[fait + 1] + hauteur * 0.5, obstacles[fait + 2])))   # cylindre posé sur son pied
			formes.append(forme)
			fait += 5
			reste -= 1
		c["fait"] = fait


# Retire le corps d'un bloc et ses formes (moteur physique : à libérer à la main).
func _retirer_collision(cle: Vector2i) -> void:
	if not _collisions.has(cle):
		return
	var c: Dictionary = _collisions[cle]
	PhysicsServer3D.free_rid(c["corps"])                  # le corps d'abord (il tient les formes)
	for forme: RID in c["formes"]:
		PhysicsServer3D.free_rid(forme)
	_collisions.erase(cle)


func _exit_tree() -> void:
	for cle: Vector2i in _collisions.keys():
		_retirer_collision(cle)                           # rien ne reste dans le moteur physique en quittant


## Nombre de cylindres de collision posés (commande « foret »).
func obstacles_poses() -> int:
	var n := 0
	for cle: Vector2i in _collisions:
		n += int(_collisions[cle]["fait"]) / 5
	return n


## Texte de la commande « foret ».
func detail() -> String:
	var arbres := 0
	var stades := PackedInt32Array([0, 0, 0, 0, 0, 0, 0])
	var prochain := INF
	var fruitiers := 0
	var garnis := 0
	for cle: Vector2i in _blocs:
		arbres += int(_blocs[cle]["arbres"]) - int(_blocs[cle]["points"])   # (les fleurs et fruits ne sont pas des arbres)
		fruitiers += int(_blocs[cle]["fruitiers"])
		garnis += int(_blocs[cle]["points"])
		var s: PackedInt32Array = _blocs[cle]["stades"]
		for k: int in s.size():
			stades[k] += s[k]
		prochain = minf(prochain, float(_blocs[cle]["jusqua"]))
	var liste := PackedStringArray()
	for k: int in stades.size():
		liste.append("%s %d" % [AGE.NOMS[k], stades[k]])
	var texte := "Forêt %s : %d blocs de %d m plantés, %d arbres, jusqu'à %.0f m (détail jusqu'à %.0f m), dernier bloc planté en %.0f ms de calcul%s." % [
		"affichée" if active else "cachée", _blocs.size(), int(BLOC), arbres, distance(), PROFIL.valeur("arbres_detail"),
		duree_bloc, " (plantation en cours)" if not _chantier.is_empty() else ""]
	texte += "\nÂge : vitesse x%.0f (un an d'arbre en %s), stades : %s." % [vitesse, _duree_texte(AGE.AN / vitesse), ", ".join(liste)]
	texte += "\nFruitiers sauvages : %d (en âge de porter : %d avec fleurs ou fruits en ce moment)." % [fruitiers, garnis]
	texte += "\nCollisions : %d troncs et rochers dans %d blocs (jusqu'à %.0f m, rien sous %.1f m)." % [obstacles_poses(), _collisions.size(), PROFIL.valeur("collisions"), ENJAMBABLE]
	if prochain < INF:
		texte += "\nProchain changement de stade dans %s." % _duree_texte(maxf(0.0, prochain - maintenant()))
	return texte


# Durée (s) en texte court : « 8 h 46 », « 3 min », « 12 j ».
static func _duree_texte(s: float) -> String:
	if s >= 2.0 * 86400.0:
		return "%.0f j" % (s / 86400.0)
	if s >= 3600.0:
		return "%d h %02d" % [int(s / 3600.0), int(fmod(s, 3600.0) / 60.0)]
	if s >= 60.0:
		return "%.0f min" % (s / 60.0)
	return "%.0f s" % s


## Logique pure : nombre au hasard entre 0 et 1, toujours le même pour (i, j, s).
static func alea(i: int, j: int, s: int) -> float:
	var h := (i * 374761393 + j * 668265263 + s * 1442695041) & 0x7FFFFFFF
	h = ((h ^ (h >> 13)) * 1274126177) & 0x7FFFFFFF
	h = (h ^ (h >> 16)) & 0xFFFFFF
	return h / 16777216.0


## Logique pure : bruit lent entre 0 et 1 (valeurs au hasard aux nœuds entiers, lissées entre eux).
static func bruit(u: float, v: float, s: int) -> float:
	var iu := floori(u)
	var iv := floori(v)
	var fu := u - iu
	var fv := v - iv
	fu = fu * fu * (3.0 - 2.0 * fu)                       # fondu sans cassure
	fv = fv * fv * (3.0 - 2.0 * fv)
	var a := lerpf(alea(iu, iv, s), alea(iu + 1, iv, s), fu)
	var b := lerpf(alea(iu, iv + 1, s), alea(iu + 1, iv + 1, s), fu)
	return lerpf(a, b, fv)


# --- Formes (hauteur 1, pied en 0 ; agrandies par arbre) ---

# Conifère : tronc et deux cônes empilés (loin : un seul cône).
func _conifere(cotes: int) -> ArrayMesh:
	var st := _outil()
	var tronc := CHARTE.ARBRE_TRONC.srgb_to_linear()
	var vert := CHARTE.ARBRE_CONIFERE.srgb_to_linear()
	_tronc_de_cone(st, Transform3D.IDENTITY, 0.016, 0.012, 0.0, 0.3, maxi(3, cotes - 2), tronc)
	if cotes >= 8:
		_tronc_de_cone(st, Transform3D.IDENTITY, 0.2, 0.0, 0.12, 0.66, cotes, vert, true)
		_tronc_de_cone(st, Transform3D.IDENTITY, 0.15, 0.0, 0.45, 1.0, cotes, vert, true)
	else:
		_tronc_de_cone(st, Transform3D.IDENTITY, 0.2, 0.0, 0.12, 1.0, cotes, vert, true)
	return _finir(st)


## (1.46.0) Couleur (charte, sRGB) d'une couronne caduque : en linéaire, alpha 0,5 = « suit les saisons »
## (monde/arbre.gdshader : jaunit, se vide l'hiver).
static func caduque(c: Color) -> Color:
	var l := c.srgb_to_linear()                           # couleurs des sommets en linéaire
	l.a = 0.5                                             # marque lue par le shader
	return l


# (1.49.0) Palmier : tronc fin et haut, un peu courbé, et une couronne de palmes (cônes aplatis qui
# retombent). Palmes toujours vertes (pas marquées caduques).
func _palmier(cotes: int, palmes: int) -> ArrayMesh:
	var st := _outil()
	var tronc := CHARTE.PALMIER_TRONC.srgb_to_linear()
	var vert := CHARTE.PALMIER_PALMES.srgb_to_linear()
	_tronc_de_cone(st, Transform3D.IDENTITY, 0.02, 0.014, 0.0, 0.86, maxi(3, cotes), tronc)
	for k: int in palmes:
		var a := TAU * k / palmes + 0.3 * (k % 2)         # direction de la palme
		var penche := 1.25 + 0.35 * float(k % 3) / 2.0    # angle depuis la verticale (elles retombent)
		var b := Basis(Vector3.UP, a) * Basis(Vector3.RIGHT, penche) * Basis.from_scale(Vector3(1.0, 1.0, 0.25))   # cône aplati, tourné, penché
		_tronc_de_cone(st, Transform3D(b, Vector3(0.0, 0.86, 0.0)), 0.07, 0.0, 0.0, 0.34, 4, vert)
	return _finir(st)


# Feuillu : tronc et boule un peu aplatie.
func _feuillu(cotes: int) -> ArrayMesh:
	var st := _outil()
	_tronc_de_cone(st, Transform3D.IDENTITY, 0.022, 0.016, 0.0, 0.55, maxi(3, cotes - 2), CHARTE.ARBRE_TRONC.srgb_to_linear())
	_boule(st, Vector3(0.0, 0.68, 0.0), Vector3(0.28, 0.31, 0.28), cotes, maxi(3, cotes / 2 + 1), caduque(CHARTE.ARBRE_FEUILLU))
	return _finir(st)


# Arbre mort : tronc nu et, de près, deux branches cassées.
func _mort(cotes: int, branches: bool) -> ArrayMesh:
	var st := _outil()
	var bois := CHARTE.ARBRE_MORT.srgb_to_linear()
	_tronc_de_cone(st, Transform3D.IDENTITY, 0.03, 0.01, 0.0, 1.0, cotes, bois)
	if branches:
		for b: Array in [[0.55, 0.9, 0.0], [0.72, -0.8, 2.2]]:   # [hauteur, inclinaison, direction]
			var t := Transform3D(Basis(Vector3.UP, float(b[2])) * Basis(Vector3.FORWARD, float(b[1])), Vector3(0.0, float(b[0]), 0.0))
			_tronc_de_cone(st, t, 0.012, 0.005, 0.0, 0.22, 4, bois)
	return _finir(st)


# Conifère suranné : tronc nu sur la moitié, cône étroit en haut seulement.
func _conifere_suranne(cotes: int) -> ArrayMesh:
	var st := _outil()
	_tronc_de_cone(st, Transform3D.IDENTITY, 0.018, 0.012, 0.0, 0.6, maxi(3, cotes - 2), CHARTE.ARBRE_TRONC.srgb_to_linear())
	_tronc_de_cone(st, Transform3D.IDENTITY, 0.12, 0.0, 0.45, 1.0, cotes, CHARTE.ARBRE_CONIFERE.srgb_to_linear(), true)
	return _finir(st)


# Feuillu suranné : couronne clairsemée (trois petites boules séparées, des trous entre elles).
func _feuillu_suranne(cotes: int) -> ArrayMesh:
	var st := _outil()
	var vert := caduque(CHARTE.ARBRE_FEUILLU)            # (1.46.0) couronne qui suit les saisons
	_tronc_de_cone(st, Transform3D.IDENTITY, 0.024, 0.014, 0.0, 0.7, maxi(3, cotes - 2), CHARTE.ARBRE_TRONC.srgb_to_linear())
	var anneaux := maxi(3, cotes / 2 + 1)
	_boule(st, Vector3(0.12, 0.62, 0.05), Vector3(0.13, 0.12, 0.13), cotes, anneaux, vert)
	_boule(st, Vector3(-0.1, 0.74, -0.08), Vector3(0.12, 0.11, 0.12), cotes, anneaux, vert)
	if cotes >= 8:
		_boule(st, Vector3(0.02, 0.86, 0.1), Vector3(0.09, 0.08, 0.09), cotes, anneaux, vert)
	return _finir(st)


# Souche à rejets (en mètres, pas agrandie par la taille de l'arbre) : souche de 0,7 m et pousses autour,
# hautes de 1 m (agrandies de 0,6 à 1,4 selon leur âge).
func _rejets(cotes: int) -> ArrayMesh:
	var st := _outil()
	_tronc_de_cone(st, Transform3D.IDENTITY, 0.35, 0.28, 0.0, 0.7, cotes, CHARTE.ARBRE_MORT.srgb_to_linear(), false)
	_tronc_de_cone(st, Transform3D(Basis(), Vector3(0.0, 0.7, 0.0)), 0.28, 0.0, 0.0, 0.0001, cotes, CHARTE.ARBRE_MORT.srgb_to_linear())   # dessus de la souche
	var vert := caduque(CHARTE.ARBRE_FEUILLU)            # (1.46.0) pousses qui perdent leurs feuilles l'hiver
	var pousses := 5 if cotes >= 6 else 3
	for k: int in pousses:
		var a := TAU * k / pousses + 0.4
		var r := 0.45 + 0.1 * (k % 2)
		var t := Transform3D(Basis(Vector3(-sin(a), 0.0, cos(a)), 0.25), Vector3(cos(a) * r, 0.0, sin(a) * r))   # pousse un peu penchée vers l'extérieur
		_tronc_de_cone(st, t, 0.16, 0.0, 0.0, 0.8 + 0.25 * (k % 3), 4, vert, true)
	return _finir(st)


## Petits points (octaèdres de rayon r) répartis sur une boule étirée (centre, rayons) : fleurs, fruits,
## baies. haut_seul : seulement la moitié du dessus (buissons). Couleur blanche (la teinte vient de l'instance).
static func points_sur(centre: Vector3, rayons: Vector3, n: int, r: float, haut_seul: bool) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var faits := 0
	var k := 0
	while faits < n and k < n * 4:
		var y := 1.0 - 2.0 * (k + 0.5) / (n * (2 if haut_seul else 1) * 1.15)   # du haut vers le bas, régulièrement (spirale d'or)
		k += 1
		if y < (0.05 if haut_seul else -0.55):
			continue                                      # pas dessous (caché)
		var rr := sqrt(maxf(0.0, 1.0 - y * y))
		var a := k * 2.39996                              # angle d'or
		var c := centre + Vector3(cos(a) * rr, y, sin(a) * rr) * rayons * 1.03   # un peu dehors
		var axes := [Vector3(r, 0, 0), Vector3(-r, 0, 0), Vector3(0, r, 0), Vector3(0, -r, 0), Vector3(0, 0, r), Vector3(0, 0, -r)]
		for f: Array in [[0, 2, 4], [2, 1, 4], [1, 3, 4], [3, 0, 4], [2, 0, 5], [1, 2, 5], [3, 1, 5], [0, 3, 5]]:
			for q: int in [0, 2, 1]:                      # (ordre : face vers l'extérieur)
				var sommet: Vector3 = axes[int(f[q])]
				st.set_normal(sommet.normalized())
				st.set_color(Color.WHITE)
				st.add_vertex(c + sommet)
		faits += 1
	return st.commit()


# (1.73.0) Souche d'un arbre abattu (en mètres : rayon 1 et hauteur 1, agrandis par l'instance) : fût court,
# dessus clair (bois coupé).
func _souche(cotes: int) -> ArrayMesh:
	var st := _outil()
	_tronc_de_cone(st, Transform3D.IDENTITY, 1.0, 0.86, 0.0, 1.0, cotes, CHARTE.ARBRE_MORT.srgb_to_linear())
	_tronc_de_cone(st, Transform3D(Basis(), Vector3(0.0, 1.0, 0.0)), 0.86, 0.0, 0.0, 0.0001, cotes, CHARTE.COULEURS_METIERS["bois_clair"].srgb_to_linear())   # dessus coupé
	return _finir(st)


func _outil() -> SurfaceTool:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	return st


func _finir(st: SurfaceTool) -> ArrayMesh:
	st.generate_normals()                                 # faces plates (style greybox)
	return st.commit()


# Un triangle (ordre des sommets : face visible de l'extérieur pour Godot).
func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, couleur: Color) -> void:
	for p: Vector3 in [a, c, b]:
		st.set_color(couleur)
		st.add_vertex(p)


# Tronc de cône vertical (rayons r0 en bas, r1 en haut ; r1 = 0 : cône), avec fond si demandé.
func _tronc_de_cone(st: SurfaceTool, t: Transform3D, r0: float, r1: float, y0: float, y1: float, cotes: int, couleur: Color, fond := false) -> void:
	for k in cotes:
		var a0 := TAU * k / cotes
		var a1 := TAU * (k + 1) / cotes
		var b0 := t * Vector3(cos(a0) * r0, y0, sin(a0) * r0)
		var b1 := t * Vector3(cos(a1) * r0, y0, sin(a1) * r0)
		var h0 := t * Vector3(cos(a0) * r1, y1, sin(a0) * r1)
		var h1 := t * Vector3(cos(a1) * r1, y1, sin(a1) * r1)
		_tri(st, b0, h0, b1, couleur)
		if r1 > 0.0:
			_tri(st, b1, h0, h1, couleur)
		if fond:
			_tri(st, t * Vector3(0.0, y0, 0.0), b0, b1, couleur)


# Boule (sphère étirée par « rayons ») en « cotes » quartiers et « anneaux » tranches.
func _boule(st: SurfaceTool, centre: Vector3, rayons: Vector3, cotes: int, anneaux: int, couleur: Color) -> void:
	for a in anneaux:
		var p0 := PI * a / anneaux                        # angle depuis le haut
		var p1 := PI * (a + 1) / anneaux
		for k in cotes:
			var q0 := TAU * k / cotes
			var q1 := TAU * (k + 1) / cotes
			var s00 := centre + Vector3(sin(p0) * cos(q0), cos(p0), sin(p0) * sin(q0)) * rayons
			var s01 := centre + Vector3(sin(p0) * cos(q1), cos(p0), sin(p0) * sin(q1)) * rayons
			var s10 := centre + Vector3(sin(p1) * cos(q0), cos(p1), sin(p1) * sin(q0)) * rayons
			var s11 := centre + Vector3(sin(p1) * cos(q1), cos(p1), sin(p1) * sin(q1)) * rayons
			if a > 0:
				_tri(st, s00, s01, s10, couleur)
			if a < anneaux - 1:
				_tri(st, s01, s11, s10, couleur)


## (1.63.0) Règle les textures de détail des arbres : force 0 à 1 (0 = sans), distance de disparition (m).
func regler_textures(force: float, distance_m: float) -> void:
	_materiau.set_shader_parameter("detail_force", force)
	_materiau.set_shader_parameter("detail_fin", distance_m)
