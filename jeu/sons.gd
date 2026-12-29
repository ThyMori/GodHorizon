# Sons du monde (1.75.0, demande de Thierry : des sons réalistes, enregistrés et non synthétisés, pour l'immersion).
# Tous les fichiers de sons/ sont des enregistrements CC0 (provenance : sons/PROVENANCE.md, fabrication : outils/importer_sons.py).
# Ce nœud ne contient aucune règle de mélange : les parts (vent, pluie, oiseaux…) viennent de noyau/sons_mix.gd (fonctions pures).
#
# - Ambiances en boucle (lecteurs lissés, 0,5 s entre deux mesures) : vent, vent fort, pluie (dehors / sous un toit), mer, rivière,
#   forêt de jour, oiseaux, grillons de nuit, ton de pièce dans un bâtiment, feu qui crépite (lecteur 3D posé sur le feu allumé le plus proche).
# - Ponctuels : tonnerre (après chaque éclair du ciel), chouettes et loups lointains (3D) la nuit, pas (revêtement : herbe, gravier, dur,
#   sable, boue, neige, bois, eau), atterrissage, brasse, porte qu'on franchit, fouille, manger, boire, outils des travaux.
# - Dans un bâtiment : ambiances étouffées (filtre passe-bas sur le bus « Ambiances ») et réverbération sur « Pas » et « Actions ».
# - Musique lointaine : une pièce à la fois, rarement (longs silences), fondus lents, choisie d'après le jour, la météo, le froid, le danger
#   et le feu (voir sons_mix.gd `piste_voulue`) ; bus « Musique » à part (passe-bas : elle reste en arrière-plan).
# - Volumes par catégorie (général, ambiances, pas, actions, musique) : menu Échap › Sons, commande « son », gardés dans user://sons.cfg.
# Un fichier absent ne casse rien : le son correspondant reste muet (commande « son » : liste des manquants).
extends Node3D

const MIX := preload("res://noyau/sons_mix.gd")            # mélange (logique pure)
const GEO := preload("res://noyau/geo.gd")                  # mètres ↔ latitude / longitude
const SOLEIL := preload("res://noyau/soleil.gd")            # hauteur du soleil

const DOSSIER := "res://sons/"                              # dossier des enregistrements
const REGLAGES := "user://sons.cfg"                         # volumes gardés (à part de la sauvegarde de partie)
const PERIODE := 0.5                                        # secondes entre deux mesures de l'entourage
const MAX_VARIANTES := 8                                    # un son court peut avoir `_1` à `_8`
## Ambiances en boucle : nom → niveau de base (dB, avant le volume de la catégorie et la part calculée).
const AMBIANCES := {"vent": -5.0, "vent_fort": -3.0, "pluie": -4.0, "pluie_toit": -3.0, "mer": -4.0, "riviere": -4.0,
	"foret_jour": -6.0, "oiseaux_matin": -7.0, "grillons": -8.0, "interieur": -14.0}
## Les 5 bus créés au démarrage : nom → catégorie de volume qui les règle.
const BUS := {"Ambiances": "ambiances", "Proches": "ambiances", "Pas": "pas", "Actions": "actions", "Musique": "musique"}
const NIVEAU_MUSIQUE := -6.0                                # niveau de base de la musique (dB) : lointaine, discrète
const NIVEAU_FEU := -2.0                                    # niveau de base du feu (dB, au pied du feu)
const PORTEE_FEU := 40.0                                    # distance (m) où le crépitement s'éteint
const RAYON_MER := 350.0                                    # on entend la mer jusqu'à cette distance (m)
const RAYON_RIVIERE := 70.0                                 # on entend une rivière jusqu'à cette distance (m)
const FIN_MUSIQUE := 10.0                                   # secondes avant la fin d'une pièce où commence le fondu de sortie

## Volumes de 0 à 1 par catégorie (menu Sons).
var volumes: Dictionary = MIX.VOLUMES_DEFAUT.duplicate()
## Part de chaque ambiance en ce moment (0 à 1, déjà lissée) : lue par la commande « son ».
var parts := {}
## Revêtement sous les pieds (« herbe », « dur »…).
var revetement := "herbe"
## Musique : état (« silence », « joue », « fin »), pièce en cours et pièce voulue par le contexte.
var musique_etat := "silence"
var musique_piste := ""
var musique_voulue := ""

var _monde: Node                                            # le nœud Monde
var _joueur: CharacterBody3D                                # le personnage
var _couches := {}                                          # ambiance → {p: lecteur, v: part lissée, cible: part visée}
var _lecteur_feu: AudioStreamPlayer3D                       # crépitement posé sur le feu allumé le plus proche
var _feu_v := 0.0                                           # part du feu entendue (lissée)
var _feu_cible := 0.0                                       # part du feu visée
var _variantes := {}                                        # nom court → liste de flux (« pas_herbe » → [_1, _2…])
var _flux := {}                                             # nom → flux chargé (ou null si absent)
var _pas_lecteurs: Array[AudioStreamPlayer] = []            # lecteurs tournants pour les pas
var _pas_suivant := 0                                       # prochain lecteur de pas
var _action_lecteurs: Array[AudioStreamPlayer] = []         # lecteurs tournants pour les actions
var _action_suivant := 0                                    # prochain lecteur d'action
var _derniere_variante := {}                                # nom → dernière variante jouée (pas de répétition immédiate)
var _rng := RandomNumberGenerator.new()
var _attente_mesure := 0.0                                  # secondes avant la prochaine mesure
var _dedans := 0.0                                          # 0 dehors, 1 dans un bâtiment (lissé)
var _dedans_cible := 0.0                                    # valeur visée
var _batiment_avant := false                                # on était dans un bâtiment à la mesure précédente
var _position_avant := Vector3.INF                          # position à la mesure précédente (téléportation)
var _distance_pas := 0.0                                    # mètres parcourus depuis le dernier pas
var _en_l_air := 0.0                                        # secondes passées sans toucher le sol
var _brasse := 0.0                                          # secondes avant la prochaine brasse
var _tonnerre_retard := 1.0                                 # retard du tonnerre en cours (s), pour son volume
var _tonnerre_dans := -1.0                                  # secondes avant le tonnerre du dernier éclair (-1 : aucun)
var _eclair_avant := 0.0                                    # éclat de l'éclair à l'image précédente
var _cri_dans := 60.0                                       # secondes avant le prochain cri de nuit (chouette, loup)
var _obscurite := 0.0                                       # nuit (0 jour, 1 nuit) pour le rythme des cris
var _danger := 0.0                                          # menace proche (0 à 1), d'après les rôdeurs
var _contexte := {}                                         # contexte de la musique (dernière mesure)
var _musique: AudioStreamPlayer                             # lecteur de la musique
var _musique_v := 0.0                                       # part de musique entendue (lissée)
var _musique_attente := 45.0                                # silence avant la prochaine pièce (s)
var _travail := ""                                          # sorte de travail en cours (« marteau », « scie », « tissu », « »)
var _travail_dans := 0.0                                    # secondes avant le prochain coup de travail
var _scie: AudioStreamPlayer                                # lecteur de la scie (boucle)
var _scie_v := 0.0                                          # part de scie entendue (lissée)
var _a_sauver := 0.0                                        # secondes avant d'écrire les volumes (0 : rien à écrire)


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS                  # les ambiances continuent pendant le menu (on règle le volume en l'entendant)
	_monde = get_parent()
	_joueur = _monde.get_node("Joueur")
	_rng.randomize()
	_lire_reglages()
	_creer_bus()
	for nom: String in AMBIANCES:                             # une couche par ambiance
		var p := _lecteur("Proches" if nom == "interieur" else "Ambiances")
		var f := _charger(nom)
		if f != null:
			p.stream = f
		_couches[nom] = {"p": p, "v": 0.0, "cible": 0.0}
		parts[nom] = 0.0
	_lecteur_feu = AudioStreamPlayer3D.new()
	_lecteur_feu.bus = "Proches"
	_lecteur_feu.unit_size = 4.0
	_lecteur_feu.max_distance = PORTEE_FEU
	_lecteur_feu.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_SQUARE_DISTANCE
	_lecteur_feu.stream = _charger("feu")
	add_child(_lecteur_feu)
	_scie = _lecteur("Actions")
	_scie.stream = _charger("scie")
	for i in 4:                                               # petits jeux de lecteurs tournants
		_pas_lecteurs.append(_lecteur("Pas"))
		_action_lecteurs.append(_lecteur("Actions"))
	_musique = _lecteur("Musique")
	_appliquer_volumes()
	_monde.get_node("Interface/Console").ajouter("son",
		"son : état du son ; son <categorie> <0-100> : volume (general, ambiances, pas, actions, musique) ; son test <nom> : joue un son ; son musique [piste|stop] : lance ou coupe la musique ; son manquants",
		_cmd_son)


# ---------- chargement ----------

# Charge un son de sons/ (null s'il n'existe pas) ; les ambiances et la scie sont mises en boucle.
func _charger(nom: String) -> AudioStream:
	if _flux.has(nom):
		return _flux[nom]
	var chemin := DOSSIER + nom + ".ogg"
	var f: AudioStream = null
	if ResourceLoader.exists(chemin):
		f = load(chemin) as AudioStream
	if f is AudioStreamOggVorbis and (AMBIANCES.has(nom) or nom in ["feu", "scie"]):
		(f as AudioStreamOggVorbis).loop = true                # boucle sans coupure (fondue à la fabrication)
	_flux[nom] = f
	return f


# Les variantes d'un son court (« pas_herbe_1 » à « pas_herbe_8 », ou « porte » seul) : liste de flux.
func _variantes_de(nom: String) -> Array:
	if _variantes.has(nom):
		return _variantes[nom]
	var liste: Array = []
	var seul := _charger(nom)
	if seul != null:
		liste.append(seul)
	for i in range(1, MAX_VARIANTES + 1):
		var f := _charger("%s_%d" % [nom, i])
		if f != null:
			liste.append(f)
	_variantes[nom] = liste
	return liste


# Crée un lecteur (non positionnel) sur le bus donné.
func _lecteur(bus: String) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.bus = bus
	add_child(p)
	return p


# Crée les bus du jeu (une seule fois) et leurs effets.
func _creer_bus() -> void:
	for nom: String in BUS:
		if AudioServer.get_bus_index(nom) >= 0:
			continue                                            # déjà là (scène relancée)
		AudioServer.add_bus()
		var i := AudioServer.bus_count - 1
		AudioServer.set_bus_name(i, nom)
		AudioServer.set_bus_send(i, "Master")
		if nom == "Ambiances":
			var passe_bas := AudioEffectLowPassFilter.new()     # étouffe les bruits du dehors dans un bâtiment
			passe_bas.cutoff_hz = 20000.0
			AudioServer.add_bus_effect(i, passe_bas)
		elif nom == "Pas" or nom == "Actions":
			var echo := AudioEffectReverb.new()                 # résonance d'une pièce fermée (coupée dehors)
			echo.room_size = 0.12                               # (1.87.1) écho beaucoup plus discret : petite pièce
			echo.damping = 0.8
			echo.wet = 0.05
			echo.dry = 1.0
			AudioServer.add_bus_effect(i, echo)
			AudioServer.set_bus_effect_enabled(i, 0, false)
		elif nom == "Musique":
			var loin := AudioEffectLowPassFilter.new()          # musique « lointaine » : sans aigus
			loin.cutoff_hz = 6500.0
			AudioServer.add_bus_effect(i, loin)


# Règle les bus d'après les volumes (Master = général).
func _appliquer_volumes() -> void:
	AudioServer.set_bus_volume_db(0, MIX.db(float(volumes["general"])))
	for nom: String in BUS:
		var i := AudioServer.get_bus_index(nom)
		if i >= 0:
			AudioServer.set_bus_volume_db(i, MIX.db(float(volumes[BUS[nom]])))


# ---------- réglages ----------

func _lire_reglages() -> void:
	var f := ConfigFile.new()
	if f.load(REGLAGES) != OK:
		return
	for c: String in MIX.CATEGORIES:
		volumes[c] = clampf(float(f.get_value("volumes", c, volumes[c])), 0.0, 1.0)


func _ecrire_reglages() -> void:
	var f := ConfigFile.new()
	for c: String in MIX.CATEGORIES:
		f.set_value("volumes", c, volumes[c])
	f.save(REGLAGES)


## Règle le volume d'une catégorie (0 à 1) ; garde le réglage au repos (menu Sons, commande son).
func regler(categorie: String, valeur: float) -> void:
	if not volumes.has(categorie):
		return
	volumes[categorie] = clampf(valeur, 0.0, 1.0)
	_appliquer_volumes()
	_a_sauver = 1.0


# ---------- boucle ----------

func _process(delta: float) -> void:
	if _a_sauver > 0.0:
		_a_sauver -= delta
		if _a_sauver <= 0.0:
			_ecrire_reglages()
	_lisser_couches(delta)                                    # les fondus continuent même pendant le menu
	_regler_musique(delta)
	if get_tree().paused or _joueur.gele:
		return
	_attente_mesure -= delta
	if _attente_mesure <= 0.0:
		_attente_mesure = PERIODE
		_mesurer()
	_dedans = MIX.lisser(_dedans, _dedans_cible, delta, 0.7)
	_regler_effets()
	_pas(delta)
	_tonnerre(delta)
	_cris(delta)
	_travaux(delta)


# Fait avancer chaque ambiance (et le feu, la scie) vers sa part visée, règle le volume et lance ou arrête le lecteur.
func _lisser_couches(delta: float) -> void:
	for nom: String in _couches:
		var c: Dictionary = _couches[nom]
		var v := MIX.lisser(float(c["v"]), float(c["cible"]), delta, 2.5)
		c["v"] = v
		parts[nom] = v
		_regler_lecteur(c["p"] as AudioStreamPlayer, v, AMBIANCES[nom])
	_feu_v = MIX.lisser(_feu_v, _feu_cible, delta, 1.5)
	if _feu_v < 0.01:
		if _lecteur_feu.playing:
			_lecteur_feu.stop()
	else:
		_lecteur_feu.volume_db = linear_to_db(_feu_v) + NIVEAU_FEU
		if not _lecteur_feu.playing and _lecteur_feu.stream != null:
			_lecteur_feu.play(_rng.randf() * _lecteur_feu.stream.get_length())
	var cible_scie := 1.0 if _travail == "scie" else 0.0
	_scie_v = MIX.lisser(_scie_v, cible_scie, delta, 0.25)
	_regler_lecteur(_scie, _scie_v, -4.0)


# Volume d'un lecteur en boucle selon sa part ; démarre à un endroit au hasard, s'arrête quand on ne l'entend plus.
func _regler_lecteur(p: AudioStreamPlayer, part: float, niveau: float) -> void:
	if p.stream == null:
		return
	if part < 0.01:
		if p.playing:
			p.stop()
		return
	p.volume_db = linear_to_db(part) + niveau
	if not p.playing:
		p.play(_rng.randf() * p.stream.get_length())


# Étouffe les ambiances et ajoute de la résonance aux pas et aux actions quand on est dans un bâtiment.
func _regler_effets() -> void:
	var i := AudioServer.get_bus_index("Ambiances")
	if i >= 0:
		var passe_bas := AudioServer.get_bus_effect(i, 0) as AudioEffectLowPassFilter
		if passe_bas != null:
			passe_bas.cutoff_hz = MIX.coupure_ambiances(_dedans)
	for nom: String in ["Pas", "Actions"]:
		var j := AudioServer.get_bus_index(nom)
		if j >= 0:
			AudioServer.set_bus_effect_enabled(j, 0, _dedans > 0.5)


# ---------- mesure de l'entourage ----------

# Relève tout ce qui décide des sons (météo, heure, lieu, bâtiment, danger) et fixe les parts visées.
func _mesurer() -> void:
	var meteo: Node = _monde.get_node("Meteo")
	var ciel: Node = _monde.get_node("Ciel")
	var p := _joueur.global_position
	var vers_soleil: Vector3 = ciel.get("vers_soleil")
	var h := SOLEIL.hauteur(vers_soleil)                      # hauteur du soleil (degrés)
	var pluie := float(meteo.get("pluie"))
	var neige: bool = bool(meteo.get("neige"))
	var vent := float(meteo.get("vent_vitesse"))
	var rafales := float(meteo.get("rafales"))
	var temp := float(meteo.get("temperature"))
	var pluie_eff := pluie * (0.12 if neige else 1.0)         # la neige qui tombe fait à peine de bruit
	# --- où est-on ? bâtiment, forêt, ville, mer, rivière
	var abrite: bool = bool(_monde.get_node("Precipitations").get("abrite"))
	var batiment := abrite and not (_monde.get_node("Batiments").call("avec_porte_pres", Vector2(p.x, p.z), 0.2) as Array).is_empty()
	_dedans_cible = 1.0 if batiment else (0.35 if abrite else 0.0)
	if batiment != _batiment_avant:
		# (1.87.1) plus de grincement de porte à l'entrée (inutile, demande de Thierry)
		_batiment_avant = batiment
	_position_avant = p
	var sol_reel: Node = _monde.get_node("SolReel")
	var foret := 0.0
	var ville := 0.0
	var n := 0
	for dx: float in [0.0, 25.0, -25.0]:                      # 9 points autour : la part de forêt et de ville
		for dz: float in [0.0, 25.0, -25.0]:
			var ll := GEO.lat_lon(p.x + dx, p.z + dz)
			var cl: int = sol_reel.call("classe", ll.x, ll.y)
			if cl < 0:
				continue
			n += 1
			if cl == 3 or cl == 19:
				foret += 1.0                                  # forêt, marécage boisé
			elif cl in [8, 9, 11, 12]:
				ville += 1.0                                  # ville, zone d'activité, bâtiment, route
	if n > 0:
		foret /= n
		ville /= n
	var d_mer := _distance_mer(p)
	var d_riviere := _distance_riviere(p)
	var neige_cm := float(meteo.call("neige_au_sol"))
	# --- revêtement sous les pieds
	var ll0 := GEO.lat_lon(p.x, p.z)
	var classe0: int = sol_reel.call("classe", ll0.x, ll0.y)
	var voilier := _monde.get_node_or_null("Voilier")
	var a_bord: bool = voilier != null and bool(voilier.get("a_bord"))   # (1.99.4) sur le voilier : pas de « flac flac », le pont et la cabine sonnent comme du bois
	var dans_eau := _dans_l_eau(p, ll0) and not a_bord
	revetement = MIX.revetement(classe0, neige_cm, dans_eau, batiment or a_bord)
	# --- danger : le rôdeur qui chasse (ou rôde tout près) le plus proche
	_danger = _mesurer_danger(p)
	# --- parts visées
	var dehors := 1.0 - 0.65 * _dedans_cible
	var pp := MIX.part_pluie(pluie_eff)
	var oiseaux := MIX.part_oiseaux(h, pluie, rafales, temp)
	_viser("vent", MIX.part_vent(vent) * (1.0 - 0.25 * foret) * dehors)
	_viser("vent_fort", MIX.part_vent_fort(rafales) * dehors)
	_viser("pluie", pp * (0.15 if batiment else (0.55 if abrite else 1.0)))
	_viser("pluie_toit", pp * (1.0 if batiment else (0.4 if abrite else 0.0)))
	_viser("mer", MIX.proche(d_mer, RAYON_MER) * (0.6 + 0.4 * MIX.part_vent(vent)) * dehors)
	_viser("riviere", MIX.proche(d_riviere, RAYON_RIVIERE) * dehors)
	_viser("foret_jour", oiseaux * foret * dehors)
	_viser("oiseaux_matin", oiseaux * (1.0 - 0.7 * foret) * (1.0 - 0.6 * ville) * dehors)
	_viser("grillons", MIX.part_insectes(h, pluie, rafales, temp) * (1.0 - 0.7 * ville) * (1.0 - clampf(_danger * 1.5, 0.0, 1.0)) * dehors)
	_viser("interieur", 1.0 if batiment else 0.0)
	_mesurer_feu(p)
	# --- contexte de la musique
	var sante := float(_monde.get_node("Sante").get("sante"))
	var chaleur := float(_monde.get_node("Chaleur").get("ressenti"))
	_contexte = {"jour": MIX.part_jour(h), "pluie": pluie_eff, "neige": (neige and pluie > 0.1) or neige_cm >= 2.0,
		"ressenti": chaleur, "danger": _danger, "feu": _feu_cible > 0.45, "sante": sante, "abri": abrite}
	musique_voulue = MIX.piste_voulue(_contexte)
	_obscurite = 1.0 - MIX.part_jour(h)



# Fixe la part visée d'une ambiance.
func _viser(nom: String, part: float) -> void:
	(_couches[nom] as Dictionary)["cible"] = clampf(part, 0.0, 1.0)


# Distance (m) à la mer la plus proche autour du personnage (huit directions, trois portées) ; INF si loin.
func _distance_mer(p: Vector3) -> float:
	var cotes: Node = _monde.get_node("Cotes")
	var meilleure := INF
	var ll := GEO.lat_lon(p.x, p.z)
	if float(cotes.call("part_mer", ll.x, ll.y)) >= 0.5:
		return 0.0
	for d: float in [30.0, 100.0, 250.0]:
		if d >= meilleure:
			break
		for k in 8:
			var a := k * TAU / 8.0
			var q := GEO.lat_lon(p.x + cos(a) * d, p.z + sin(a) * d)
			if float(cotes.call("part_mer", q.x, q.y)) >= 0.5:
				meilleure = minf(meilleure, d)
				break
	return meilleure


# Distance (m) à la rivière la plus proche (huit directions, quatre portées) ; INF si loin.
func _distance_riviere(p: Vector3) -> float:
	var rivieres: Node = _monde.get_node("Rivieres")
	for d: float in [0.0, 6.0, 20.0, 50.0]:
		for k in (1 if d == 0.0 else 8):
			var a := k * TAU / 8.0
			var e: Vector2 = rivieres.call("eau_en", p.x + cos(a) * d, p.z + sin(a) * d)
			if not is_nan(e.x) and e.y > 0.0:
				return d                                      # la première portée qui touche l'eau est la plus proche
	return INF


# Vrai si les pieds sont dans une eau peu profonde (lac, rivière ou mer à hauteur de cheville).
func _dans_l_eau(p: Vector3, ll: Vector2) -> bool:
	var lac: Vector2 = _monde.get_node("Lacs").call("eau", ll.x, ll.y)
	if not is_nan(lac.x) and lac.y > 0.0:
		return true
	var riv: Vector2 = _monde.get_node("Rivieres").call("eau", ll.x, ll.y)
	if not is_nan(riv.x) and riv.y > 0.0:
		return true
	return p.y < 0.35 and float(_monde.get_node("Cotes").call("part_mer", ll.x, ll.y)) >= 0.5


# Menace proche (0 à 1) : un rôdeur qui chasse compte pleinement jusqu'à 45 m, un rôdeur qui rôde moitié moins.
func _mesurer_danger(p: Vector3) -> float:
	var rodeurs: Node = _monde.get_node_or_null("Rodeurs")
	if rodeurs == null:
		return 0.0
	var pire := 0.0
	for e: Dictionary in rodeurs.get("liste"):
		var n: Node3D = e["n"]
		if not is_instance_valid(n):
			continue
		var d := Vector2(n.global_position.x - p.x, n.global_position.z - p.z).length()
		var poids := 1.0 if str(e["etat"]) == "chasse" else 0.5
		pire = maxf(pire, MIX.proche(d, 45.0) * poids * 2.0)
	return clampf(pire, 0.0, 1.0)


# Cherche le feu allumé le plus proche (60 m) : le lecteur 3D s'y pose et le crépitement se règle d'après la distance.
func _mesurer_feu(p: Vector3) -> void:
	var feux: Node = _monde.get_node("Feux")
	var instant := float(_monde.get_node("Temps").call("maintenant"))
	var meilleure := 60.0
	var pos := Vector3.INF
	for f: Array in feux.get("feux"):
		if float(feux.call("reste", float(f[3]), instant)) <= 0.0:
			continue                                          # éteint
		var q: Vector3 = feux.call("_position", f)
		var d := p.distance_to(q)
		if d < meilleure:
			meilleure = d
			pos = q
	if pos == Vector3.INF:
		_feu_cible = 0.0
		return
	_lecteur_feu.global_position = pos + Vector3(0.0, 0.3, 0.0)
	_feu_cible = clampf(1.0 - maxf(meilleure - 6.0, 0.0) / 54.0, 0.0, 1.0)   # plein à 6 m, rien à 60 m


# ---------- pas ----------

func _pas(delta: float) -> void:
	var sol := _joueur.is_on_floor()
	if not sol and not _joueur.nage and not _joueur.vol:
		_en_l_air += delta
	elif sol:
		if _en_l_air > 0.35:
			_un_pas("course", 5.0)                            # atterrissage : un pas appuyé
		_en_l_air = 0.0
	if _joueur.vol or _joueur.endormi or _joueur.occupe:
		_distance_pas = 0.0
		return
	var v := Vector2(_joueur.velocity.x, _joueur.velocity.z).length()
	if _joueur.nage:                                          # brasses
		if v > 0.2:
			_brasse -= delta
			if _brasse <= 0.0:
				_brasse = 1.3
				_jouer_variante("pas_eau", true, -3.0, 0.7)
		return
	if not sol or v < 0.4:
		return
	var allure := str(_joueur.allure)
	_distance_pas += v * delta
	if _distance_pas >= MIX.longueur_pas(allure):
		_distance_pas = 0.0
		_un_pas(allure, 0.0)


# Un pas sur le revêtement actuel (db : niveau ajouté).
func _un_pas(allure: String, db: float) -> void:
	_jouer_variante("pas_" + revetement, true, MIX.niveau_pas(allure) + db + _rng.randf_range(-1.5, 1.5), _rng.randf_range(0.92, 1.08))


# Joue une variante au hasard (jamais deux fois la même d'affilée) sur le prochain lecteur des pas ou des actions.
func _jouer_variante(nom: String, pas: bool, db: float, pitch: float) -> void:
	var liste := _variantes_de(nom)
	if liste.is_empty():
		return
	var k := _rng.randi() % liste.size()
	if liste.size() > 1 and k == int(_derniere_variante.get(nom, -1)):
		k = (k + 1) % liste.size()
	_derniere_variante[nom] = k
	var p: AudioStreamPlayer
	if pas:
		p = _pas_lecteurs[_pas_suivant % _pas_lecteurs.size()]
		_pas_suivant += 1
	else:
		p = _action_lecteurs[_action_suivant % _action_lecteurs.size()]
		_action_suivant += 1
	p.stream = liste[k]
	p.volume_db = db
	p.pitch_scale = pitch
	p.play()


## Joue un son d'action une fois (porte, fouille, manger, boire, marteau, cloche…), au niveau `db` près ; appelé par les systèmes du jeu.
func jouer(nom: String, db := 0.0) -> void:
	_jouer_variante(nom, false, db, _rng.randf_range(0.95, 1.05))


# Joue un son ponctuel dans l'espace (cri lointain) : lecteur 3D qui disparaît à la fin.
func _jouer_3d(nom: String, pos: Vector3, db: float, portee: float) -> void:
	var liste := _variantes_de(nom)
	if liste.is_empty():
		return
	var p := AudioStreamPlayer3D.new()
	p.stream = liste[_rng.randi() % liste.size()]
	p.bus = "Ambiances"
	p.unit_size = portee * 0.25
	p.max_distance = portee * 2.5
	p.volume_db = db
	p.pitch_scale = _rng.randf_range(0.95, 1.05)
	add_child(p)
	p.global_position = pos
	p.finished.connect(p.queue_free)
	p.play()


# ---------- tonnerre et cris de nuit ----------

# Le tonnerre suit chaque éclair du ciel, plus ou moins tard (distance de l'orage).
func _tonnerre(delta: float) -> void:
	var eclair := float(_monde.get_node("Ciel").get("_eclair"))
	if eclair > _eclair_avant + 0.5:                          # front montant : un éclair vient d'éclater
		_tonnerre_retard = _rng.randf_range(0.4, 7.0)         # 0,4 s = tout près, 7 s = à 2,4 km
		_tonnerre_dans = _tonnerre_retard
	_eclair_avant = eclair
	if _tonnerre_dans < 0.0:
		return
	_tonnerre_dans -= delta
	if _tonnerre_dans <= 0.0:
		var proche := 1.0 - _tonnerre_retard / 7.0
		_tonnerre_dans = -1.0
		var liste := _variantes_de("tonnerre")
		if not liste.is_empty():
			var p := _lecteur("Ambiances")                    # (non positionnel : le ciel entier)
			p.stream = liste[_rng.randi() % liste.size()]
			p.volume_db = lerpf(-6.0, 2.0, proche)
			p.finished.connect(p.queue_free)
			p.play()


# Cris lointains la nuit : chouette (3D, 25 à 70 m), loup (3D, 120 à 220 m) ; plus rares le jour (aucun).
func _cris(delta: float) -> void:
	if _obscurite < 0.6:
		return
	_cri_dans -= delta
	if _cri_dans > 0.0:
		return
	_cri_dans = MIX.attente_cri(_obscurite, _rng.randf())
	var a := _rng.randf() * TAU
	var loup := _rng.randf() < 0.3
	var d := _rng.randf_range(120.0, 220.0) if loup else _rng.randf_range(25.0, 70.0)
	var pos := _joueur.global_position + Vector3(cos(a) * d, 4.0, sin(a) * d)
	_jouer_3d("loup" if loup else "chouette", pos, -4.0 if loup else 0.0, 150.0 if loup else 60.0)


# ---------- travaux ----------

## Un travail commence (jeu/travail.gd) : les bruits d'outils suivent le titre (« Fabrication : Torche »).
func travail_debut(titre: String) -> void:
	var t := titre.to_lower()
	if "abattage" in t or "coup de hache" in t:
		_travail = "coupe"                                    # (1.88.0) coups de hache au rythme du geste (1,53 s)
	elif "barricade" in t or "abri" in t:
		_travail = "marteau"
	elif "bâton" in t:
		_travail = "hache"                                    # on taille une branche à la hache
	elif "corde" in t or "sac de couchage" in t or "paillasse" in t:
		_travail = "tissu"
	else:
		_travail = "scie"
	_travail_dans = 0.65 if _travail == "coupe" else 0.2   # (la hache frappe aux 0,65 s du geste)


## Le travail est fini ou interrompu.
func travail_fin() -> void:
	_travail = ""


# Coups de marteau ou froissements pendant un travail (la scie tourne en boucle).
func _travaux(delta: float) -> void:
	if _travail == "" or _travail == "scie":
		return
	_travail_dans -= delta
	if _travail_dans > 0.0:
		return
	if _travail == "coupe":
		jouer("hache", 1.0)                                   # (1.88.0) la hache mord le tronc
		_travail_dans = 1.53                                  # un geste de « Sword_Attack » dure 1,53 s
	elif _travail == "marteau":
		jouer("marteau", -2.0)
		_travail_dans = _rng.randf_range(0.7, 1.3)
	elif _travail == "hache":
		jouer("hache", -2.0)
		_travail_dans = _rng.randf_range(0.9, 1.5)
	else:
		jouer("fouille", -9.0)
		_travail_dans = _rng.randf_range(2.2, 3.6)


# ---------- musique ----------

# Machine de la musique : silence long → fondu entrant → une pièce → fondu sortant → silence.
func _regler_musique(delta: float) -> void:
	var cible := 1.0 if musique_etat == "joue" else 0.0
	_musique_v = MIX.lisser(_musique_v, cible, delta, 5.0 if musique_etat == "joue" else 3.0)
	if _musique.playing:
		_musique.volume_db = linear_to_db(maxf(_musique_v, 0.0001)) + NIVEAU_MUSIQUE
	match musique_etat:
		"silence":
			if get_tree().paused or _joueur.gele:
				return
			_musique_attente -= delta
			if _musique_attente <= 0.0 and musique_voulue != "" and float(volumes["musique"]) > 0.02:
				_lancer_musique(musique_voulue)
		"joue":
			var fin := not _musique.playing or (_musique.stream != null and _musique.get_playback_position() > _musique.stream.get_length() - FIN_MUSIQUE)
			var menace := musique_voulue == "musique_danger" and musique_piste != "musique_danger"
			if fin or menace:
				musique_etat = "fin"                          # la pièce s'efface (plus vite si le danger arrive)
				if menace:
					_musique_attente = 6.0
		"fin":
			if _musique_v < 0.02 or not _musique.playing:
				_musique.stop()
				_musique_v = 0.0
				musique_etat = "silence"
				if musique_voulue == "musique_danger" and musique_piste != "musique_danger":
					_musique_attente = 6.0                    # le danger relance vite
				else:
					_musique_attente = MIX.silence_avant(musique_voulue, _rng.randf())
				musique_piste = ""


# Lance une pièce (si le fichier existe) ; sinon, nouveau silence.
func _lancer_musique(piste: String) -> void:
	var f := _charger(piste)
	if f == null:
		_musique_attente = 120.0
		return
	_musique.stream = f
	_musique_v = 0.0
	_musique.volume_db = -60.0
	_musique.play()
	musique_piste = piste
	musique_etat = "joue"


# ---------- commande ----------

func _cmd_son(m: PackedStringArray) -> String:
	if m.size() >= 3 and m[1] == "test":
		var nom := m[2]
		var liste := _variantes_de(nom)
		if liste.is_empty():
			return "Son introuvable : %s" % nom
		jouer(nom)
		return "Joue : %s (%d variantes)" % [nom, liste.size()]
	if m.size() >= 2 and m[1] == "musique":
		if m.size() >= 3 and m[2] == "stop":
			musique_etat = "fin"
			return "Musique : fondu de sortie."
		var piste := m[2] if m.size() >= 3 else musique_voulue
		if piste == "" or _charger(piste) == null:
			return "Piste introuvable : %s" % piste
		_musique.stop()
		_lancer_musique(piste)
		return "Musique : %s" % piste
	if m.size() >= 2 and m[1] == "manquants":
		var manque: Array[String] = []
		for nom: String in AMBIANCES:
			if _charger(nom) == null:
				manque.append(nom)
		for nom: String in ["feu", "scie", "tonnerre_1", "chouette_1", "loup_1", "porte_1", "fouille", "manger", "boire", "marteau_1", "hache_1", "arbre_chute",
				"pas_herbe_1", "pas_gravier_1", "pas_dur_1", "pas_bois_1", "pas_neige_1", "pas_boue_1", "pas_sable_1", "pas_eau_1",
				"musique_jour", "musique_calme", "musique_nuit", "musique_danger", "musique_froid", "musique_feu"]:
			if _charger(nom) == null:
				manque.append(nom)
		return "Manquants : " + (", ".join(manque) if not manque.is_empty() else "aucun")
	if m.size() >= 3 and volumes.has(m[1]):
		regler(m[1], float(m[2]) / 100.0)
		return "Volume %s : %d %%" % [m[1], roundi(float(volumes[m[1]]) * 100.0)]
	var lignes: Array[String] = []
	var vols: Array[String] = []
	for c: String in MIX.CATEGORIES:
		vols.append("%s %d %%" % [c, roundi(float(volumes[c]) * 100.0)])
	lignes.append("Volumes : " + ", ".join(vols))
	var ambiances: Array[String] = []
	for nom: String in parts:
		if float(parts[nom]) >= 0.01:
			ambiances.append("%s %d %%" % [nom, roundi(float(parts[nom]) * 100.0)])
	lignes.append("Ambiances entendues : " + (", ".join(ambiances) if not ambiances.is_empty() else "aucune") + (" ; feu %d %%" % roundi(_feu_v * 100.0) if _feu_v >= 0.01 else ""))
	lignes.append("Pas : %s ; dans un bâtiment : %d %% ; danger : %d %%" % [revetement, roundi(_dedans * 100.0), roundi(_danger * 100.0)])
	lignes.append("Musique : %s (%s), voulue : %s, prochaine dans %d s" % [musique_piste if musique_piste != "" else "aucune", musique_etat, musique_voulue if musique_voulue != "" else "silence", maxi(0, roundi(_musique_attente))])
	return "\n".join(lignes)
