# Feux de camp (1.43.0, jalon « survivre une nuit ») : depuis le sac (I), « Faire un feu » brûle
# 3 branches de bois mort et pose un feu devant le personnage. Il brûle en temps réel (20 min par branche,
# 4 h au plus), même jeu fermé, puis s'éteint. Près d'un feu allumé, E y ajoute une branche, et le sac
# propose « Cuire » pour les châtaignes et les pommes. (1.48.2, demande de Thierry) Un feu éteint laisse
# un foyer : sol noirci, bûches carbonisées, tas de cendres grises qui se tasse peu à peu ; E le rallume
# avec 2 branches ; trois jours réels sans feu et il disparaît.
# Chaque feu est gardé par sa latitude, sa longitude et l'instant où il s'éteint (sauvegarde [monde] feux).
# Greybox : pierres, bûches, une flamme qui vacille et une lumière orangée.
extends Node

const AFFICHAGE := preload("res://noyau/affichage.gd")   # (1.87.0) part de particules choisie dans Affichage
const GEO := preload("res://noyau/geo.gd")                # mètres ↔ latitude / longitude
const CHARTE := preload("res://interface/charte.gd")      # couleurs du feu
## Branches pour allumer un feu.
const BRANCHES_ALLUMAGE := 3
## Durée (s) de feu apportée par une branche, et durée maximale d'un feu.
const DUREE_BRANCHE := 20.0 * 60.0
const DUREE_MAX := 4.0 * 3600.0
## Durée (s) pendant laquelle les cendres d'un feu éteint restent visibles (1.48.2 : trois jours).
const CENDRES := 3.0 * 86400.0
## (1.48.2) Branches pour rallumer un foyer éteint.
const BRANCHES_RALLUMAGE := 2
## Distance (m) du feu où l'on peut l'entretenir et cuire.
const PORTEE := 2.5
## (1.47.1) Distance (m) du joueur au-delà de laquelle la lumière d'un feu s'efface (et son ombre plus tôt).
const PORTEE_LUMIERE := 60.0
## Distance (m) devant le personnage où l'on pose le feu.
const DEVANT := 1.3
## (1.55.0) Pluie (mm/h) qui éteint un feu à découvert, et son usure (secondes de bois par seconde).
const PLUIE_FORTE := 4.0
const USURE_FORTE := 40.0
## (1.55.0) Distance (m) au personnage au-delà de laquelle la pluie d'ici ne compte pas (météo du lieu).
const PLUIE_RAYON := 2000.0
## (1.55.0) Hauteur (m) où l'on cherche un toit au-dessus d'un feu.
const TOIT_HAUT := 40.0
## (1.61.0) Suie : hauteur (m) où l'on cherche un plafond au-dessus d'un feu, heures de feu pour noircir tout à fait,
## distance (m) à laquelle un nouveau feu reprend la suie d'un ancien, nombre de traces gardées, nombre envoyé au shader.
const PLAFOND_HAUT := 6.0
const HEURES_SUIE := 2.0
const RAYON_SUIE := 1.5
const SUIE_MAX := 64
const SUIE_SHADER := 8
## (1.74.0) Feu réaliste : durée (s) de la fin du feu où les flammes meurent et où il ne reste que des braises ;
## temps (s) que les braises mettent à refroidir après l'extinction, et que la fumée mince persiste.
const BRAISES_FIN := 8.0 * 60.0
const REFROIDIT := 30.0 * 60.0
const FUMEE_RESTE := 10.0 * 60.0
## (1.74.0) Distance (m) au-delà de laquelle flammes, fumée et étincelles ne sont plus dessinées ni calculées.
const PORTEE_PARTICULES := 70.0
## (1.78.0) Rayon (m) du foyer où l'on se brûle en marchant dedans.
const RAYON_FOYER := 0.42
## (1.74.0) Vitesse du vent (m/s) au-delà de laquelle il ne penche plus la fumée.
const VENT_MAX := 12.0

## Texte de l'indice à l'écran (vide : pas de feu ici).
var indice := ""
## Feux : [latitude, longitude, altitude, instant où il s'éteint (s)].
var feux: Array = []

var _monde: Node                                          # le nœud Monde
var _joueur: CharacterBody3D                              # le personnage
var _noeuds: Array[Node3D] = []                           # dessin de chaque feu (même ordre que feux)
var _recherche := 0.0                                     # secondes avant la prochaine recherche
var _proche := -1                                         # numéro du feu allumé le plus proche (-1 : aucun)
var _abrites := {}                                        # (1.55.0) numéro du feu → vrai s'il a un toit au-dessus (relevé toutes les 2 s)
var _releve_toits := 0.0                                  # (1.55.0) secondes avant le prochain relevé des toits
## (1.61.0) Suie laissée au plafond : [latitude, longitude, altitude du foyer, noirceur 0 à 1]. Reste pour toujours.
var suie: Array = []
var _plafonds := {}                                       # (1.61.0) numéro du feu → vrai s'il a un plafond à moins de PLAFOND_HAUT
var _envoi_suie := 0.0                                    # (1.61.0) secondes avant le prochain envoi de la suie au shader
var _suie_envoyee := 0                                    # (1.61.0) nombre de traces envoyées la dernière fois (pour tout effacer au besoin)
var _echantillon: Node3D                                  # (1.48.3) feu d'essai montré derrière l'écran d'attente, gardé pour le prochain feu


func _ready() -> void:
	_monde = get_parent()
	_joueur = _monde.get_node("Joueur")
	_monde.get_node("Interface/Console").ajouter("feu",
		"feu : feux autour ; feu allumer : un feu devant toi sans branches (essai) ; feu eteindre : éteint le plus proche", _cmd_feu)


## Logique pure : secondes de feu restantes à cet instant (0 : éteint).
static func reste(fin: float, instant: float) -> float:
	return maxf(0.0, fin - instant)


## Logique pure : nouvel instant de fin après une branche ajoutée (plafonné à DUREE_MAX devant soi).
static func avec_branche(fin: float, instant: float) -> float:
	return minf(maxf(fin, instant) + DUREE_BRANCHE, instant + DUREE_MAX)


## (1.55.0) Logique pure : secondes de bois brûlées EN PLUS par seconde sous la pluie (feu à découvert).
## Petite pluie : le feu dure moins ; forte pluie (≥ PLUIE_FORTE mm/h) : il s'éteint en quelques minutes.
static func usure_pluie(pluie: float) -> float:
	if pluie < 0.1:
		return 0.0                                        # pas de pluie
	if pluie >= PLUIE_FORTE:
		return USURE_FORTE                                # averse : 4 h de bois parties en 6 min
	return pluie / 1.5                                    # 1,5 mm/h : le feu brûle deux fois plus vite


## (1.74.0) Logique pure : taille des flammes (0 à 1) selon les secondes de bois restantes. Pleines jusqu'à 40 min de bois,
## puis elles baissent, et dans les BRAISES_FIN dernières secondes elles meurent : il ne reste que des braises.
static func intensite_flamme(r: float) -> float:
	if r <= 0.0:
		return 0.0
	if r >= 2.0 * DUREE_BRANCHE:
		return 1.0
	if r > BRAISES_FIN:
		return lerpf(0.5, 1.0, (r - BRAISES_FIN) / (2.0 * DUREE_BRANCHE - BRAISES_FIN))
	return 0.5 * r / BRAISES_FIN


## (1.74.0) Logique pure : éclat des braises (0 à 1). Un feu allumé a des braises dessous, d'autant plus visibles que les
## flammes baissent ; après l'extinction elles refroidissent en REFROIDIT secondes.
static func lueur_braises(r: float, age: float) -> float:
	if r > 0.0:
		return lerpf(0.55, 1.0, 1.0 - intensite_flamme(r))
	return clampf(1.0 - age / REFROIDIT, 0.0, 1.0) * 0.55


## (1.74.0) Logique pure : quantité de fumée (0 à 1). Un feu en produit plus quand il est vif ; après l'extinction, un filet
## de fumée mince persiste FUMEE_RESTE secondes.
static func quantite_fumee(r: float, age: float) -> float:
	if r > 0.0:
		return 0.35 + 0.65 * intensite_flamme(r)
	return clampf(1.0 - age / FUMEE_RESTE, 0.0, 1.0) * 0.3


## (1.74.0) Logique pure : vacillement de la lumière et de la flamme (autour de 1). Trois ondes qui ne retombent jamais
## ensemble, et de temps en temps un creux plus marqué (un courant d'air) ; la graine décale un feu par rapport à un autre.
static func vacillement(t: float, graine: float) -> float:
	var v := 1.0 + 0.10 * sin(t * 9.0 + graine) + 0.07 * sin(t * 14.7 + 2.0 * graine) + 0.05 * sin(t * 23.1 + 0.7 * graine)
	var rafale := maxf(0.0, sin(t * 2.3 + graine * 1.7) * sin(t * 3.1 + graine))
	return v - 0.22 * rafale * rafale


## (1.74.0) Logique pure : poussée du vent sur la fumée (m/s², x et z du monde) d'après sa vitesse et la direction d'où il vient
## (degrés, 0 = nord, 90 = est ; +x est, +z sud) : la fumée part du côté opposé.
static func poussee_vent(vitesse: float, provenance: float) -> Vector2:
	var vers := deg_to_rad(provenance + 180.0)
	var force := minf(vitesse, VENT_MAX) * 0.22
	return Vector2(sin(vers), -cos(vers)) * force


## Logique pure : texte d'une durée (« 1 h 20 », « 35 min »).
static func duree_texte(s: float) -> String:
	var m := int(ceilf(s / 60.0))
	return "%d h %02d" % [m / 60, m % 60] if m >= 60 else "%d min" % m


func _process(delta: float) -> void:
	if _joueur.gele:
		_prechauffer()                                    # (1.48.3) écran d'attente : shaders du feu compilés maintenant
	elif _echantillon != null and _echantillon.visible:
		_echantillon.visible = false                      # caché, gardé pour le prochain feu allumé
	var instant := _maintenant()
	_oublier_cendres(instant)
	_pluie(delta, instant)                                # (1.55.0) la pluie use ou éteint les feux à découvert
	_noircir(delta, instant)                              # (1.61.0) la suie monte au plafond des feux d'intérieur
	for k: int in feux.size():
		_dessiner(k, instant, delta)
	_recherche -= delta
	if _recherche > 0.0:
		return
	_recherche = 0.25
	_proche = foyer_proche(_joueur.global_position)
	indice = ""
	if _proche < 0 or not _joueur.commandes_actives or _joueur.gele:
		return
	var f: Array = feux[_proche]
	var r := reste(float(f[3]), instant)
	var branches := int(_monde.get_node("Sac").contenu.get("branche", 0))
	if r <= 0.0:                                          # (1.48.2) foyer éteint : on peut le rallumer
		if branches >= BRANCHES_RALLUMAGE:
			indice = "E : rallumer le foyer (%d branches)" % BRANCHES_RALLUMAGE
		else:
			indice = "Foyer éteint : %d branches pour le rallumer" % BRANCHES_RALLUMAGE
	elif branches > 0:
		indice = "E : ajouter une branche au feu (encore %s)" % duree_texte(r)
	else:
		indice = "Feu : encore %s (ramasse du bois mort pour l'entretenir)" % duree_texte(r)


# (1.55.0) Sous la pluie, un feu à découvert proche du personnage brûle plus vite ; une averse l'éteint.
func _pluie(delta: float, instant: float) -> void:
	var meteo := _monde.get_node("Meteo")
	var usure := usure_pluie(float(meteo.get("pluie")))
	if usure <= 0.0:
		return
	var secondes := delta * float(_monde.get_node("Temps").vitesse)   # secondes de jeu de cette image
	var p := _joueur.global_position
	for k: int in feux.size():
		var f: Array = feux[k]
		if reste(float(f[3]), instant) <= 0.0 or bool(_abrites.get(k, false)):
			continue                                      # éteint, ou abrité sous un toit
		var q := _position(f)
		if Vector2(q.x - p.x, q.z - p.z).length() > PLUIE_RAYON:
			continue                                      # trop loin : la météo d'ici ne vaut pas là-bas
		f[3] = float(f[3]) - usure * secondes
		if reste(float(f[3]), instant) <= 0.0:
			f[3] = instant                                # éteint maintenant : les cendres restent 3 jours
			if Vector2(q.x - p.x, q.z - p.z).length() < 40.0:
				_monde.avertir("La pluie a éteint le feu.", 3.0)


# (1.55.0) Relève toutes les 2 s quels feux ont un toit au-dessus (dans la boucle de la physique).
func _physics_process(delta: float) -> void:
	_releve_toits -= delta
	if _releve_toits > 0.0:
		return
	_releve_toits = 2.0
	_abrites.clear()
	_plafonds.clear()
	var espace := get_viewport().get_world_3d().direct_space_state
	var p := _joueur.global_position
	for k: int in feux.size():
		var q := _position(feux[k])
		if Vector2(q.x - p.x, q.z - p.z).length() > PLUIE_RAYON:
			continue
		var depart := q + Vector3.UP * 0.5                # au-dessus des flammes
		var requete := PhysicsRayQueryParameters3D.create(depart, depart + Vector3.UP * TOIT_HAUT, 1)   # couche 1 : murs, toits
		requete.exclude = [_joueur.get_rid()]             # pas le personnage
		_abrites[k] = not espace.intersect_ray(requete).is_empty()
		requete = PhysicsRayQueryParameters3D.create(depart, depart + Vector3.UP * PLAFOND_HAUT, 1)   # (1.61.0) plafond proche ?
		requete.exclude = [_joueur.get_rid()]
		_plafonds[k] = not espace.intersect_ray(requete).is_empty()


## (1.61.0) Logique pure : noirceur (0 à 1) après `secondes` de feu de plus, pleine au bout de HEURES_SUIE heures.
static func suie_apres(noirceur: float, secondes: float) -> float:
	return clampf(noirceur + secondes / (HEURES_SUIE * 3600.0), 0.0, 1.0)


# (1.61.0) Un feu allumé sous un plafond noircit la trace de suie du plafond (en temps de jeu, donc vite avec `temps`).
# Une seule trace par endroit (RAYON_SUIE) ; la suie reste après l'extinction. Rien à dessiner par feu : le shader des
# bâtiments assombrit les plafonds près des traces (au plus SUIE_SHADER envoyées, les plus proches du personnage).
func _noircir(delta: float, instant: float) -> void:
	var secondes := delta * float(_monde.get_node("Temps").vitesse)   # secondes de jeu de cette image
	var change := false
	for k: int in feux.size():
		var f: Array = feux[k]
		if reste(float(f[3]), instant) <= 0.0 or not bool(_plafonds.get(k, false)):
			continue                                      # éteint, ou pas de plafond au-dessus
		var q := _position(f)
		var trouve := -1
		for i: int in suie.size():
			var t := _position(suie[i])
			if Vector2(t.x - q.x, t.z - q.z).length() < RAYON_SUIE and absf(t.y - q.y) < 2.0:
				trouve = i
				break
		if trouve < 0:
			if suie.size() >= SUIE_MAX:
				suie.pop_front()                          # la plus ancienne s'efface
			suie.append([f[0], f[1], f[2], 0.0])
			trouve = suie.size() - 1
		var s: Array = suie[trouve]
		s[3] = suie_apres(float(s[3]), secondes)
		change = true
	_envoi_suie -= delta
	if change or _envoi_suie <= 0.0:
		if _envoi_suie <= 0.0:
			_envoyer_suie()
			_envoi_suie = 1.0


# (1.61.0) Envoie au shader des bâtiments les traces de suie les plus proches du personnage (monde repéré en x, y, z + noirceur).
func _envoyer_suie() -> void:
	if suie.is_empty() and _suie_envoyee == 0:
		return
	var batiments := _monde.get_node_or_null("Batiments")
	if batiments == null:
		return
	var p := _joueur.global_position
	var proches: Array = []
	for s: Array in suie:
		var q := _position(s)
		proches.append([Vector2(q.x - p.x, q.z - p.z).length(), q, float(s[3])])
	proches.sort_custom(func(a: Array, b: Array) -> bool: return float(a[0]) < float(b[0]))
	var liste := PackedVector4Array()
	for i: int in mini(SUIE_SHADER, proches.size()):
		var q: Vector3 = (proches[i] as Array)[1]
		liste.append(Vector4(q.x, q.y, q.z, float((proches[i] as Array)[2])))
	var n := liste.size()
	_suie_envoyee = n
	while liste.size() < SUIE_SHADER:
		liste.append(Vector4.ZERO)
	for m: ShaderMaterial in [batiments.matiere(), batiments.matiere_interieur()]:   # (1.62.0) dehors et dedans
		m.set_shader_parameter("suie_nombre", n)
		m.set_shader_parameter("suie_feux", liste)


## (1.61.0) Traces de suie à sauvegarder.
func suie_pour_sauvegarde() -> Array:
	return suie.duplicate(true)


## (1.61.0) Traces de suie relues à la sauvegarde.
func suie_reprendre(a: Array) -> void:
	suie = []
	for s: Variant in a:
		if s is Array and (s as Array).size() == 4:
			suie.append((s as Array).duplicate())


## (1.78.0) Contact avec le feu en un point p : 0 s'il n'est pas dans le foyer, jusqu'à 1 en pleines flammes ; des braises
## vives (feu qui tombe ou vient de s'éteindre) brûlent encore, moins (jeu/soins.gd). Le foyer fait RAYON_FOYER m de rayon
## (le cercle de pierres est à 0,45 m : on peut le longer) et 1,1 m de haut.
func contact(p: Vector3) -> float:
	var instant := _maintenant()
	var pire := 0.0
	for f: Array in feux:
		var q := _position(f)
		if Vector2(q.x - p.x, q.z - p.z).length() > RAYON_FOYER or p.y - q.y > 1.1 or p.y - q.y < -0.6:
			continue
		var r := reste(float(f[3]), instant)
		var c := intensite_flamme(r)
		if c <= 0.0:
			c = lueur_braises(r, maxf(0.0, instant - float(f[3]))) * 0.5   # braises : jusqu'à la moitié, qui baisse en refroidissant
		else:
			c = maxf(c, 0.6)                              # flammes : toujours une vraie brûlure
		pire = maxf(pire, minf(c, 1.0))
	return pire


## (1.48.2) Numéro du foyer (allumé ou éteint) le plus proche à moins de PORTEE m de p, ou -1 ; un feu
## allumé passe avant un foyer éteint.
func foyer_proche(p: Vector3) -> int:
	var k := feu_proche(p)
	if k >= 0:
		return k
	return feu_proche(p, true)


## Numéro du feu ALLUMÉ le plus proche à moins de PORTEE m de p, ou -1 (éteints compris si « eteints »).
func feu_proche(p: Vector3, eteints := false) -> int:
	var instant := _maintenant()
	var meilleur := -1
	var meilleure_d := PORTEE
	for k: int in feux.size():
		var f: Array = feux[k]
		if reste(float(f[3]), instant) <= 0.0 and not eteints:
			continue                                      # éteint
		var q := _position(f)
		var d := Vector2(q.x - p.x, q.z - p.z).length()
		if d <= meilleure_d and absf(q.y - p.y) < 2.0:
			meilleur = k
			meilleure_d = d
	return meilleur


## (1.53.0) Distance (m, à plat) du feu ALLUMÉ le plus proche de p, INF s'il n'y en a pas (chaleur).
func distance_feu(p: Vector3) -> float:
	var instant := _maintenant()
	var meilleure_d := INF
	for f: Array in feux:
		if reste(float(f[3]), instant) <= 0.0:
			continue                                      # éteint : ne chauffe pas
		var q := _position(f)
		if absf(q.y - p.y) < 3.0:                         # même étage
			meilleure_d = minf(meilleure_d, Vector2(q.x - p.x, q.z - p.z).length())
	return meilleure_d


## Vrai si un feu allumé est à portée du personnage (cuisson dans le sac).
func pres_d_un_feu() -> bool:
	return feu_proche(_joueur.global_position) >= 0


## Allume un feu devant le personnage avec des branches du sac ; rend le message à afficher.
func allumer(sans_bois := false) -> String:
	if _joueur.nage or _joueur.vol:
		return "Pas de feu dans l'eau ni en l'air."
	var sac := _monde.get_node("Sac")
	if not sans_bois and not bool(sac.retirer("branche", BRANCHES_ALLUMAGE)):
		return "Il faut %d branches de bois mort : ramasse-les au pied des arbres morts (E)." % BRANCHES_ALLUMAGE
	var avant := -_joueur.global_transform.basis.z    # devant le personnage
	avant.y = 0.0
	var p := _joueur.global_position + avant.normalized() * DEVANT
	var h := float(_monde.get_node("Sol").altitude.hauteur(p.x, p.z))
	var ll := GEO.lat_lon(p.x, p.z)
	feux.append([ll.x, ll.y, h, _maintenant() + DUREE_BRANCHE * BRANCHES_ALLUMAGE])
	_recherche = 0.0
	_monde.get_node("Objectifs").marquer("feu")                        # (1.47.0) objectif atteint
	return "Tu allumes un feu (%s)." % duree_texte(DUREE_BRANCHE * BRANCHES_ALLUMAGE)


## Ajoute une branche au feu le plus proche (ou rallume le foyer éteint avec BRANCHES_RALLUMAGE branches).
func entretenir() -> void:
	if _proche < 0:
		return
	var f: Array = feux[_proche]
	if reste(float(f[3]), _maintenant()) <= 0.0:          # (1.48.2) foyer éteint
		if not bool(_monde.get_node("Sac").retirer("branche", BRANCHES_RALLUMAGE)):
			return
		f[3] = _maintenant() + DUREE_BRANCHE * BRANCHES_RALLUMAGE
		_monde.avertir("Tu rallumes le foyer (%s)." % duree_texte(DUREE_BRANCHE * BRANCHES_RALLUMAGE), 2.5)
		_recherche = 0.0
		return
	if not bool(_monde.get_node("Sac").retirer("branche", 1)):
		return
	f[3] = avec_branche(float(f[3]), _maintenant())
	_monde.avertir("Tu ajoutes une branche : encore %s de feu." % duree_texte(reste(float(f[3]), _maintenant())), 2.5)
	_recherche = 0.0


func _unhandled_input(event: InputEvent) -> void:
	if not event.is_action_pressed("activer") or event.is_echo() or not _joueur.commandes_actives:
		return
	if str(_monde.get_node("Cueillette").get("indice")) != "":
		return                                            # un fruit ou du bois à portée : E le prend d'abord
	if indice.begins_with("E :"):
		entretenir()
		get_viewport().set_input_as_handled()


# Position d'un feu dans le monde (recalculée : l'origine change à la téléportation).
func _position(f: Array) -> Vector3:
	var p := GEO.xz(float(f[0]), float(f[1]))
	return Vector3(p.x, float(f[2]), p.y)


# Retire les feux éteints depuis plus de CENDRES (et leur dessin).
func _oublier_cendres(instant: float) -> void:
	for k: int in range(feux.size() - 1, -1, -1):
		var f: Array = feux[k]
		if instant - float(f[3]) > CENDRES or instant < float(f[3]) - DUREE_MAX - 60.0:
			feux.remove_at(k)                             # (temps de test reculé avant l'allumage : oublié aussi)
			if k < _noeuds.size():
				_noeuds[k].queue_free()
				_noeuds.remove_at(k)


# Met à jour le dessin d'un feu : place, flammes qui dansent, braises, fumée, étincelles, lumière ; cendres une fois éteint.
# (1.74.0) Les flammes, la fumée et les étincelles sont des particules (un seul nuage par feu) ; seul le feu près du joueur
# les émet. Les valeurs viennent des fonctions pures plus haut (intensite_flamme, lueur_braises, quantite_fumee).
func _dessiner(k: int, instant: float, delta: float) -> void:
	while _noeuds.size() <= k:
		_noeuds.append(_nouveau_dessin())
	var n := _noeuds[k]
	var f: Array = feux[k]
	n.position = _position(f)
	var r := reste(float(f[3]), instant)
	var age := maxf(0.0, instant - float(f[3]))           # secondes depuis l'extinction
	var flamme := n.get_node("Flamme") as MeshInstance3D
	var lumiere := n.get_node("Lumiere") as OmniLight3D
	var buches := n.get_node("Buches") as MeshInstance3D
	var braises := n.get_node("Braises") as MeshInstance3D
	var flammes := n.get_node("Flammes") as GPUParticles3D
	var fumee := n.get_node("Fumee") as GPUParticles3D
	var etincelles := n.get_node("Etincelles") as GPUParticles3D
	var proche := Vector2(n.position.x - _joueur.global_position.x, n.position.z - _joueur.global_position.z).length() < PORTEE_PARTICULES
	var vif := intensite_flamme(r)
	var lueur := lueur_braises(r, age)
	var t := Time.get_ticks_msec() / 1000.0
	var vac := vacillement(t, float(k) * 1.37)
	var pluie := 0.0 if bool(_abrites.get(k, false)) else clampf(float(_monde.get_node("Meteo").get("pluie")) / PLUIE_FORTE, 0.0, 1.0)
	vif *= 1.0 - 0.3 * pluie                              # sous la pluie, à découvert : flammes plus basses
	(buches.material_override as StandardMaterial3D).albedo_color = CHARTE.FEU_BUCHE if r > 0.0 else CHARTE.FEU_CHARBON
	buches.scale = Vector3(1.0, 1.0, 1.0) if r > 0.0 else Vector3(0.75, 0.6, 0.75)   # (1.48.2) éteint : bûches carbonisées, rétrécies
	var cendres := n.get_node("Cendres") as MeshInstance3D
	if r <= 0.0:                                          # (1.48.2) le tas de cendres se tasse au fil des trois jours
		var vieux := clampf(age / CENDRES, 0.0, 1.0)
		cendres.scale = Vector3(lerpf(1.0, 0.6, vieux), lerpf(1.0, 0.3, vieux), lerpf(1.0, 0.6, vieux))
	else:
		cendres.scale = Vector3(0.7, 0.5, 0.7)             # sous un feu allumé : un peu de cendre déjà
	# Braises : tas rougeoyant sous les bûches, qui pulse doucement (plus vite quand le vent souffle dessus).
	braises.visible = lueur > 0.02 and proche
	if braises.visible:
		var pulse := 0.75 + 0.25 * sin(t * 2.6 + k) * sin(t * 4.1 + 0.5 * k) + 0.1 * (vac - 1.0)
		(braises.material_override as StandardMaterial3D).emission_energy_multiplier = 3.0 * lueur * pulse
	# Cœur de la flamme (cône transparent) : un volume discret sous les particules.
	flamme.visible = vif > 0.04 and proche
	if flamme.visible:
		var taille := lerpf(0.35, 1.0, vif) * vac
		flamme.scale = Vector3(taille, taille * lerpf(0.8, 1.15, 0.5 + 0.5 * sin(t * 7.0 + k)), taille)
		(flamme.material_override as StandardMaterial3D).albedo_color = Color(CHARTE.FEU_FLAMME, 0.55)
	# Particules : flammes, fumée (penchée par le vent), étincelles.
	var vent := poussee_vent(float(_monde.get_node("Meteo").get("vent_vitesse")), float(_monde.get_node("Meteo").get("vent_provenance")))
	flammes.emitting = vif > 0.04 and proche
	flammes.amount_ratio = clampf(vif, 0.15, 1.0) * AFFICHAGE.particules()
	(flammes.process_material as ParticleProcessMaterial).gravity = Vector3(vent.x * 0.4, 1.4, vent.y * 0.4)   # la flamme se couche un peu
	var q := quantite_fumee(r, age)
	fumee.emitting = q > 0.03 and proche
	fumee.amount_ratio = clampf(q, 0.1, 1.0) * AFFICHAGE.particules()
	(fumee.process_material as ParticleProcessMaterial).gravity = Vector3(vent.x, 0.7, vent.y)
	etincelles.emitting = r > 0.0 and vif > 0.3 and proche
	etincelles.amount_ratio = clampf(vif, 0.2, 1.0) * AFFICHAGE.particules()
	(etincelles.process_material as ParticleProcessMaterial).gravity = Vector3(vent.x * 1.5, -1.2, vent.y * 1.5)
	# Lumière : orange vif quand le feu est haut, plus rouge et plus faible quand il tombe en braises.
	var visible_lumiere := r > 0.0 or lueur > 0.08
	lumiere.visible = visible_lumiere
	if visible_lumiere:
		var rouge := 1.0 - clampf(vif * 1.4, 0.0, 1.0)
		lumiere.light_color = CHARTE.FEU_LUMIERE.lerp(CHARTE.FEU_ROUGE.lightened(0.25), rouge * 0.8)
		lumiere.light_energy = (lerpf(0.6, 2.4, vif) + 0.5 * lueur) * vac if r > 0.0 else 0.5 * lueur * (0.9 + 0.1 * vac)
		lumiere.omni_range = lerpf(5.0, 9.0, vif) if r > 0.0 else 4.0
		lumiere.shadow_enabled = r > 0.0                 # ombre en cube seulement pour un vrai feu, pas pour des braises mourantes


# (1.48.3) Allumer le premier feu figeait l'image (≈ 0,3 s) : Godot compilait les shaders de la flamme, des cendres
# et surtout de l'ombre en cube de sa lumière sur le sol, l'herbe, les arbres et les murs autour. Pendant l'écran
# d'attente, un feu d'essai est posé devant la caméra (caché par l'écran) : tout est compilé à ce moment-là.
func _prechauffer() -> void:
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return
	if _echantillon == null:
		_echantillon = _construire()
	_echantillon.visible = true
	_echantillon.global_position = camera.global_position - camera.global_transform.basis.z * 3.0 - Vector3(0.0, 1.0, 0.0)   # devant, en contrebas


# Dessin d'un nouveau feu : le feu d'essai s'il est là (déjà construit et compilé), sinon un neuf.
func _nouveau_dessin() -> Node3D:
	if _echantillon != null:
		var n := _echantillon
		_echantillon = null
		n.visible = true
		return n
	return _construire()


# Construit le dessin d'un feu : un cercle de pierres, deux bûches croisées, une flamme, une lumière.
func _construire() -> Node3D:
	var n := Node3D.new()
	add_child(n)
	var pierres := MeshInstance3D.new()
	pierres.mesh = _cercle_de_pierres()
	pierres.material_override = _matiere(CHARTE.ROCHER, false)
	n.add_child(pierres)
	var buches := MeshInstance3D.new()
	buches.name = "Buches"
	buches.mesh = _buches()
	buches.material_override = _matiere(CHARTE.FEU_BUCHE, false)
	n.add_child(buches)
	var noirci := MeshInstance3D.new()                    # (1.48.2) sol noirci autour du foyer
	var disque := CylinderMesh.new()
	disque.top_radius = 0.6
	disque.bottom_radius = 0.6
	disque.height = 0.02
	disque.radial_segments = 12
	noirci.mesh = disque
	noirci.position = Vector3(0.0, 0.01, 0.0)
	noirci.material_override = _matiere(CHARTE.FEU_NOIRCI, false)
	n.add_child(noirci)
	var cendres := MeshInstance3D.new()                   # (1.48.2) tas de cendres grises au milieu
	cendres.name = "Cendres"
	var tas := CylinderMesh.new()
	tas.top_radius = 0.12
	tas.bottom_radius = 0.34
	tas.height = 0.1
	tas.radial_segments = 10
	cendres.mesh = tas
	cendres.position = Vector3(0.0, 0.04, 0.0)
	cendres.material_override = _matiere(CHARTE.FEU_CENDRES, false)
	n.add_child(cendres)
	var braises := MeshInstance3D.new()                   # (1.74.0) tas de braises sous les bûches
	braises.name = "Braises"
	braises.mesh = _tas_de_braises()
	var mb := StandardMaterial3D.new()
	mb.albedo_color = Color(0.12, 0.04, 0.02)
	mb.emission_enabled = true
	mb.emission = CHARTE.FEU_BRAISES
	mb.emission_energy_multiplier = 3.0
	braises.material_override = mb
	braises.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	n.add_child(braises)
	var flamme := MeshInstance3D.new()                    # cœur de la flamme : cône transparent, les particules font le reste
	flamme.name = "Flamme"
	var cone := CylinderMesh.new()
	cone.top_radius = 0.0
	cone.bottom_radius = 0.16
	cone.height = 0.5
	cone.radial_segments = 6
	flamme.mesh = cone
	flamme.position = Vector3(0.0, 0.35, 0.0)
	var mf := _matiere(CHARTE.FEU_FLAMME, true)
	mf.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mf.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	flamme.material_override = mf
	flamme.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	n.add_child(flamme)
	# (1.74.0) Flammes : quelques dizaines de taches lumineuses qui montent, rétrécissent et passent du jaune au rouge.
	n.add_child(_particules("Flammes", 36, 0.8, Vector2(0.36, 0.58), _degrade([0.0, 0.2, 0.65, 1.0],
		[Color(CHARTE.FEU_COEUR, 0.85), Color(CHARTE.FEU_FLAMME, 0.75), Color(CHARTE.FEU_ROUGE, 0.45), Color(CHARTE.FEU_ROUGE, 0.0)]),
		true, 0.16, Vector2(0.55, 1.1), Vector3(0.0, 1.4, 0.0), 12.0, 0.35, [1.0, 0.9, 0.5, 0.0], 0.12))
	# Fumée : volutes grises qui grossissent en montant, poussées par le vent.
	n.add_child(_particules("Fumee", 18, 4.5, Vector2(0.25, 0.5), _degrade([0.0, 0.15, 0.6, 1.0],
		[Color(CHARTE.FEU_FUMEE, 0.0), Color(CHARTE.FEU_FUMEE, 0.22), Color(CHARTE.FEU_FUMEE, 0.10), Color(CHARTE.FEU_FUMEE, 0.0)]),
		false, 0.2, Vector2(0.5, 0.9), Vector3(0.0, 0.7, 0.0), 14.0, 0.5, [0.4, 0.7, 1.2, 1.8], 0.7))
	# Étincelles : petits points vifs projetés vers le haut qui retombent.
	n.add_child(_particules("Etincelles", 10, 1.7, Vector2(0.025, 0.05), _degrade([0.0, 0.5, 1.0],
		[Color(CHARTE.FEU_ETINCELLE, 1.0), Color(CHARTE.FEU_FLAMME, 0.9), Color(CHARTE.FEU_ROUGE, 0.0)]),
		true, 0.12, Vector2(1.2, 2.6), Vector3(0.0, -1.2, 0.0), 40.0, 0.8, [1.0, 1.0, 0.6, 0.2], 0.2))
	var lumiere := OmniLight3D.new()
	lumiere.name = "Lumiere"
	lumiere.light_color = CHARTE.FEU_LUMIERE
	lumiere.omni_range = 9.0                              # éclaire autour du campement
	lumiere.position = Vector3(0.0, 0.8, 0.0)
	lumiere.shadow_enabled = true                         # (1.47.1) la lumière s'arrête aux murs (sans ombre, elle les traversait)
	lumiere.omni_shadow_mode = OmniLight3D.SHADOW_CUBE   # cube : le mode « deux demi-sphères », moins cher, laisse passer la lumière sous les grands murs plats
	lumiere.distance_fade_enabled = true                  # loin du joueur : la lumière (et son ombre) s'efface, rien à calculer
	lumiere.distance_fade_begin = PORTEE_LUMIERE
	lumiere.distance_fade_length = 20.0
	lumiere.distance_fade_shadow = PORTEE_LUMIERE * 0.6   # l'ombre (6 vues, la partie chère) s'arrête avant la lumière
	n.add_child(lumiere)
	return n


# (1.74.0) Un nuage de particules d'un feu. `courbe` : taille relative au fil de la vie ; `ajout` : lumière qui s'additionne
# (flammes, étincelles) ou fumée opaque. Le nuage est en repère du monde (la fumée reste derrière quand le vent la pousse).
func _particules(nom: String, nombre: int, duree: float, taille: Vector2, couleurs: Gradient, ajout: bool, rayon: float,
		vitesse: Vector2, gravite: Vector3, ecart: float, turbulence: float, courbe: Array, depart: float) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.name = nom
	p.amount = nombre
	p.lifetime = duree
	p.local_coords = false                                # la fumée ne suit pas le feu si on le déplace
	p.visibility_aabb = AABB(Vector3(-4.0, -1.0, -4.0), Vector3(8.0, 10.0, 8.0))
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.visibility_range_end = PORTEE_PARTICULES
	p.position = Vector3(0.0, depart, 0.0)
	var m := ParticleProcessMaterial.new()
	m.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	m.emission_sphere_radius = rayon
	m.direction = Vector3.UP
	m.spread = ecart
	m.initial_velocity_min = vitesse.x
	m.initial_velocity_max = vitesse.y
	m.gravity = gravite
	m.scale_min = taille.x
	m.scale_max = taille.y
	m.angle_min = -180.0
	m.angle_max = 180.0
	m.turbulence_enabled = turbulence > 0.0
	m.turbulence_noise_strength = turbulence
	m.turbulence_noise_scale = 2.0
	var c := Curve.new()                                  # taille relative : points répartis sur la vie de la particule
	for i: int in courbe.size():
		c.add_point(Vector2(float(i) / float(courbe.size() - 1), float(courbe[i])))
	var ct := CurveTexture.new()
	ct.curve = c
	m.scale_curve = ct
	var gt := GradientTexture1D.new()
	gt.gradient = couleurs
	m.color_ramp = gt
	p.process_material = m
	var quad := QuadMesh.new()
	quad.size = Vector2(1.0, 1.0)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD if ajout else BaseMaterial3D.BLEND_MODE_MIX
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.billboard_keep_scale = true
	mat.vertex_color_use_as_albedo = true
	mat.albedo_texture = _disque()
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	quad.material = mat
	p.draw_pass_1 = quad
	return p


# (1.74.0) Dégradé de couleurs d'une particule : positions (0 à 1) et couleurs.
func _degrade(positions: Array, couleurs: Array) -> Gradient:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array(positions)
	var cs := PackedColorArray()
	for c: Variant in couleurs:
		cs.append(c as Color)
	g.colors = cs
	return g


static var _disque_commun: GradientTexture2D              # (1.74.0) tache ronde et douce, partagée par tous les feux


# (1.74.0) Tache lumineuse ronde à bord flou (blanche, transparente au bord) : le dessin d'une particule.
func _disque() -> GradientTexture2D:
	if _disque_commun == null:
		var g := Gradient.new()
		g.offsets = PackedFloat32Array([0.0, 0.45, 1.0])
		g.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0.45), Color(1, 1, 1, 0)])
		var t := GradientTexture2D.new()
		t.gradient = g
		t.fill = GradientTexture2D.FILL_RADIAL
		t.fill_from = Vector2(0.5, 0.5)
		t.fill_to = Vector2(0.5, 0.0)
		t.width = 64
		t.height = 64
		_disque_commun = t
	return _disque_commun


# (1.74.0) Tas de braises : sept petits blocs sous les bûches (la matière les fait rougeoyer).
func _tas_de_braises() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var boite := BoxMesh.new()
	boite.size = Vector3(0.11, 0.06, 0.09)
	var a := boite.get_mesh_arrays()
	for k: int in 7:
		var angle := TAU * k / 7.0 + 0.4
		var rayon := 0.0 if k == 0 else 0.17
		var t := Transform3D(Basis(Vector3.UP, angle * 2.3), Vector3(rayon * cos(angle), 0.06, rayon * sin(angle)))
		st.append_from(_maillage(a), 0, t)
	st.generate_normals()
	return st.commit()


# Matière simple (émissive pour la flamme).
func _matiere(c: Color, emissive: bool) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	if emissive:
		m.emission_enabled = true
		m.emission = c
		m.emission_energy_multiplier = 2.5
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return m


# Huit pierres en cercle (petites boîtes), rayon 0,45 m.
func _cercle_de_pierres() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var boite := BoxMesh.new()
	boite.size = Vector3(0.18, 0.12, 0.14)
	var a := boite.get_mesh_arrays()
	for k: int in 8:
		var angle := TAU * k / 8.0
		var t := Transform3D(Basis(Vector3.UP, angle), Vector3(0.45 * cos(angle), 0.05, 0.45 * sin(angle)))
		st.append_from(_maillage(a), 0, t)
	st.generate_normals()
	return st.commit()


# Deux bûches croisées (cylindres couchés).
func _buches() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var c := CylinderMesh.new()
	c.top_radius = 0.06
	c.bottom_radius = 0.06
	c.height = 0.7
	c.radial_segments = 6
	var a := c.get_mesh_arrays()
	for k: int in 2:
		var b := Basis(Vector3.UP, PI * 0.5 * k) * Basis(Vector3.FORWARD, PI * 0.5)   # couchée, tournée de 90° pour la seconde
		st.append_from(_maillage(a), 0, Transform3D(b, Vector3(0.0, 0.08 + 0.1 * k, 0.0)))
	st.generate_normals()
	return st.commit()


# Maillage depuis des tableaux de sommets.
func _maillage(a: Array) -> ArrayMesh:
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	return m


# Instant du jeu (s, UTC).
func _maintenant() -> float:
	return float(_monde.get_node("Temps").maintenant())


## Feux à sauvegarder.
func pour_sauvegarde() -> Array:
	return feux.duplicate(true)


## Feux relus à la sauvegarde.
func reprendre(a: Array) -> void:
	feux = []
	for f: Variant in a:
		if f is Array and (f as Array).size() == 4:
			feux.append((f as Array).duplicate())


# Commande « feu ».
func _cmd_feu(m: PackedStringArray) -> String:
	if m.size() == 1 and m[0] == "allumer":
		return allumer(true)
	if m.size() == 1 and m[0] == "eteindre":
		var k := feu_proche(_joueur.global_position)
		if k >= 0:
			(feux[k] as Array)[3] = _maintenant()
		return "Feu éteint." if k >= 0 else "Pas de feu allumé à portée."
	if m.size() == 1 and m[0] == "suie":
		# Essai : « feu suie » donne la suie la plus proche ; « feu suie pleine » la noircit tout de suite.
		return "Aucune trace de suie." if suie.is_empty() else "Suie : %d traces, la plus noire %.0f %%" % [suie.size(), 100.0 * suie.map(func(s: Array) -> float: return float(s[3])).max()]
	if m.size() == 2 and m[0] == "suie" and m[1] == "pleine":
		for s: Array in suie:
			s[3] = 1.0
		_envoi_suie = 0.0
		return "Suie noircie à fond."
	var instant := _maintenant()
	var lignes: Array[String] = []
	for f: Array in feux:
		var q := _position(f)
		var d := Vector2(q.x - _joueur.global_position.x, q.z - _joueur.global_position.z).length()
		var r := reste(float(f[3]), instant)
		lignes.append("à %.0f m : %s" % [d, ("encore " + duree_texte(r)) if r > 0.0 else "éteint"])
	return "Aucun feu." if lignes.is_empty() else "Feux : " + " ; ".join(lignes)
