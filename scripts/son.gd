# Le son du monde, réglé sur la vraie météo et sur l'endroit où se trouve le joueur :
# - vent (force et rafales réelles), pluie, tonnerre après chaque éclair (retard selon la distance) ;
# - ressac quand la mer est proche, au rythme de la vraie houle ;
# - rivière quand une eau qui coule est proche ;
# - oiseaux le jour (plus nombreux près des arbres), chouette la nuit, placés autour du joueur ;
# - cris des mouettes, corbeaux, vaches, moutons et chevaux proches (faune.gd), s'il y a des enregistrements ;
# - pas selon le sol (herbe, route, sable, eau) et brasse à la nage.
# Vrais enregistrements : tout fichier rangé dans le dossier sons/ (voir sons/LISEZMOI.md) remplace
# le son fabriqué par calcul (synthese_sons.gd), qui reste là pour tout ce qui manque.
# Touche V : couper ou remettre le son.
extends Node

const SYNTHESE := preload("res://scripts/synthese_sons.gd")
const OCC := preload("res://scripts/occupation.gd")       # numéros des sols

## Volume général (1 = normal).
@export var volume_general := 1.0
## Volume des pas (0 = muets). Baissé en 0.21.0 : Thierry les trouvait pénibles.
@export var volume_pas := 0.15

## Vrai quand le son est coupé (touche V), lu par l'interface.
var coupe := false

@onready var _monde := get_parent()
@onready var _meteo = _monde.get_node("Meteo")
@onready var _ambiance = _monde.get_node("Ambiance_meteo")
@onready var _terrain = _monde.get_node("Terrain")
@onready var _occupation = _monde.get_node("Occupation")
@onready var _joueur = _monde.get_node("Joueur")

var _sons := {}                    # nom → son (ou tableau de variantes), vide tant que le calcul n'est pas fini
var _reels := {}                   # noms des sons venus de vrais enregistrements (dossier sons/)
var _fonds := {}                   # nom → lecteur en boucle (vent, ressac, pluie, rivière)
var _ponctuels: Array[AudioStreamPlayer3D] = []   # lecteurs placés dans le monde (oiseaux, chouette)
var _lecteur_pas := AudioStreamPlayer.new()       # pas et brasse
var _lecteur_tonnerre := AudioStreamPlayer.new()  # tonnerre

var _distance_mer := INF           # distance de la mer la plus proche (mètres), mise à jour 2 fois par seconde
var _distance_riviere := INF       # distance de l'eau qui coule la plus proche
var _arbres_autour := 0.0          # part de forêts, haies et parcs autour (0 à 1)
var _attente_mesure := 0.0         # secondes avant la prochaine mesure des alentours
var _attente_oiseau := 3.0         # secondes avant le prochain chant
var _attente_bete := 5.0           # secondes avant le prochain cri d'animal
var _phase_vague := 0.0            # avancement dans la vague en cours (0 à 1)
var _dernier_pas := Vector3.INF    # position du dernier pas
var _tonnerres_en_attente: Array[float] = []   # secondes restantes avant chaque tonnerre annoncé


func _ready() -> void:
	_ajouter_touche()
	add_child(_lecteur_pas)
	add_child(_lecteur_tonnerre)
	_ambiance.eclair_tombe.connect(_eclair)
	WorkerThreadPool.add_task(_fabriquer)                  # calcul des sons sans figer le jeu


# Touche V (par position) : couper ou remettre le son.
func _ajouter_touche() -> void:
	if not InputMap.has_action("couper_son"):
		InputMap.add_action("couper_son")
		var e := InputEventKey.new()
		e.physical_keycode = KEY_V
		InputMap.action_add_event("couper_son", e)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("couper_son"):
		coupe = not coupe
		AudioServer.set_bus_mute(0, coupe)                 # coupe tout le son d'un coup


# (Fil à part) Fabrique tous les sons, puis les remet au fil principal.
func _fabriquer() -> void:
	var sons: Dictionary = SYNTHESE.new().tout()
	call_deferred("_sons_prets", sons)


# (Fil principal) Les sons sont prêts : on crée les lecteurs en boucle.
func _sons_prets(sons: Dictionary) -> void:
	_sons = sons
	_charger_enregistrements()                             # les vrais sons remplacent les sons calculés
	for nom in ["vent", "ressac", "pluie", "riviere"]:
		var l := AudioStreamPlayer.new()
		l.stream = sons[nom]
		l.volume_db = -80.0                                # muet au départ, monte en douceur
		add_child(l)
		l.play(randf() * 3.0)                              # départs décalés : pas de motif commun
		_fonds[nom] = l
	for i in 3:                                            # jusqu'à 3 oiseaux en même temps
		var p := AudioStreamPlayer3D.new()
		p.unit_size = 12.0                                 # s'entend bien jusqu'à une trentaine de mètres
		p.max_distance = 120.0
		p.attenuation_filter_cutoff_hz = 6000.0            # un peu étouffé au loin
		add_child(p)
		_ponctuels.append(p)


# Cherche les vrais enregistrements dans res://sons/ (.ogg conseillé, .wav ou .mp3 acceptés).
# Bruits de fond : vent, ressac, pluie, riviere (joués en boucle).
# Sons courts : tonnerre_1, tonnerre_2…, oiseau_1…, chouette_1…, pas_herbe_1…, pas_dur_1…,
# pas_sable_1…, pas_eau_1…, nage_1… (jusqu'à 8 variantes chacun).
func _charger_enregistrements() -> void:
	for nom in ["vent", "ressac", "pluie", "riviere"]:
		var son := _fichier("res://sons/" + nom)
		if son != null:
			_en_boucle(son)
			_sons[nom] = son
			_reels[nom] = true
	var courts := {"tonnerre": "tonnerre", "oiseaux": "oiseau", "chouette": "chouette", "pas_herbe": "pas_herbe",
		"pas_dur": "pas_dur", "pas_sable": "pas_sable", "pas_gravier": "pas_gravier", "pas_eau": "pas_eau", "nage": "nage",
		"mouette": "mouette", "corbeau": "corbeau", "vache": "vache", "mouton": "mouton", "cheval": "cheval"}   # bêtes : seulement si les fichiers existent
	for nom in courts:
		var liste := []
		for i in range(1, 9):                              # variantes 1 à 8
			var son := _fichier("res://sons/%s_%d" % [courts[nom], i])
			if son != null:
				liste.append(son)
		if not liste.is_empty():
			_sons[nom] = liste
			_reels[nom] = true


# Charge un son s'il existe, quelle que soit son extension ; sinon null.
func _fichier(chemin: String) -> AudioStream:
	for ext in [".ogg", ".wav", ".mp3"]:
		if ResourceLoader.exists(chemin + ext):
			return load(chemin + ext) as AudioStream
	return null


# Fait tourner un enregistrement en boucle, quel que soit son format.
func _en_boucle(son: AudioStream) -> void:
	if son is AudioStreamWAV:
		var w := son as AudioStreamWAV
		w.loop_mode = AudioStreamWAV.LOOP_FORWARD
		w.loop_begin = 0
		w.loop_end = int(w.get_length() * w.mix_rate)      # boucle sur tout le son
	elif "loop" in son:
		son.set("loop", true)                              # .ogg et .mp3


func _process(delta: float) -> void:
	if _sons.is_empty():
		return                                             # sons encore en calcul
	var p: Vector3 = _joueur.global_position
	_attente_mesure -= delta
	if _attente_mesure <= 0.0:
		_attente_mesure = 0.5
		_mesurer_alentours(p)
	_regler_fonds(delta)
	_oiseaux(delta, p)
	_betes(delta, p)
	_tonnerre(delta)
	_pas(p)


# Regarde autour du joueur : distance de la mer, de l'eau qui coule, part d'arbres.
func _mesurer_alentours(p: Vector3) -> void:
	_distance_mer = INF
	_distance_riviere = INF
	var arbres := 0
	var total := 0
	for d: float in [0.0, 15.0, 35.0, 70.0, 130.0, 220.0]: # anneaux de plus en plus larges
		var directions := 1 if d == 0.0 else 12
		for k in directions:
			var a := TAU * k / directions
			var x: float = p.x + cos(a) * d
			var z: float = p.z + sin(a) * d
			var cl: int = _occupation.classe(x, z)
			if d < _distance_mer and _est_mer(x, z, cl):
				_distance_mer = d
			if d <= 70.0 and d < _distance_riviere and cl == OCC.EAU and _occupation.flux(x, z) != Vector2.ZERO:
				_distance_riviere = d                      # rivière qui coule (sens connu)
			if d <= 70.0:
				total += 1
				if cl == OCC.FORET or cl == OCC.FORET_RESINEUX or cl == OCC.HAIE or cl == OCC.PARC:
					arbres += 1
	_arbres_autour = float(arbres) / maxi(total, 1)


# Vrai si ce point est en mer : sol sous le niveau 0, du côté mer du trait de côte (ou côte inconnue).
func _est_mer(x: float, z: float, cl: int) -> bool:
	if cl != OCC.MER and cl != OCC.INCONNU and cl != OCC.SABLE and cl != OCC.ROCHE:
		return false                                       # terre ferme d'après OpenStreetMap
	return _terrain.hauteur(x, z) < 0.0


# Volumes des bruits de fond, qui rejoignent doucement leur cible.
func _regler_fonds(delta: float) -> void:
	# Vent : de presque rien par temps calme à fort en tempête ; le souffle monte dans l'aigu avec la force.
	var vent: float = _ambiance.force_vent
	var force_vent := clampf(vent / 18.0, 0.0, 1.0)
	_regler("vent", 0.08 + 0.6 * pow(force_vent, 0.8), delta)
	if _reels.has("vent"):
		_fonds["vent"].pitch_scale = 0.9 + 0.25 * force_vent   # vrai vent : juste un peu plus aigu quand il force
	else:
		_fonds["vent"].pitch_scale = 0.75 + 0.6 * force_vent
	# Ressac : au rythme de la vraie houle. Chaque vague monte, se brise, puis se retire.
	var periode: float = maxf(_meteo.houle_periode, 4.0)
	_phase_vague = fmod(_phase_vague + delta / periode, 1.0)
	var brise := exp(-_phase_vague * 5.0)                  # le choc de la vague, qui s'éteint
	var montee := smoothstep(0.7, 1.0, _phase_vague) * 0.4 # la vague suivante qui arrive
	var proche := clampf(1.0 - _distance_mer / 250.0, 0.0, 1.0)
	var houle := clampf(0.3 + _meteo.houle_hauteur / 3.0, 0.3, 1.0)
	if _reels.has("ressac"):                               # vrai enregistrement : ses vagues sont déjà dedans
		_regler("ressac", proche * proche * houle, delta)
	else:
		_regler("ressac", proche * proche * houle * (0.35 + 0.65 * maxf(brise, montee)), delta * 4.0)
		_fonds["ressac"].pitch_scale = 0.8 + 0.25 * brise  # plus clair au moment où la vague se brise
	# Pluie (pas la neige, qui tombe sans bruit).
	var pluie: float = 0.0 if _meteo.neige else _meteo.pluie
	_regler("pluie", clampf(pluie * 1.5, 0.0, 0.9), delta)
	# Rivière qui coule.
	_regler("riviere", clampf(1.0 - _distance_riviere / 60.0, 0.0, 1.0) * 0.7, delta)


# Fait glisser le volume d'un bruit de fond vers sa cible (0 à 1).
func _regler(nom: String, cible: float, delta: float) -> void:
	var l: AudioStreamPlayer = _fonds[nom]
	var actuel := db_to_linear(l.volume_db) / maxf(volume_general, 0.001)
	var nouveau := lerpf(actuel, cible, clampf(delta * 1.5, 0.0, 1.0))
	l.volume_db = linear_to_db(maxf(nouveau * volume_general, 0.0001))


# Oiseaux le jour, chouette la nuit, à une position au hasard autour du joueur.
func _oiseaux(delta: float, p: Vector3) -> void:
	_attente_oiseau -= delta
	if _attente_oiseau > 0.0:
		return
	var jour: bool = _ambiance.hauteur_soleil > -3.0
	var mauvais_temps: bool = _meteo.pluie > 0.25 or _ambiance.force_vent > 14.0
	var loin_des_cotes := _distance_mer > 60.0
	_attente_oiseau = randf_range(2.0, 6.0) + 10.0 * (1.0 - _arbres_autour)   # plus souvent près des arbres
	if mauvais_temps or not loin_des_cotes:
		return                                             # les oiseaux se taisent
	if not jour:
		_attente_oiseau = randf_range(20.0, 60.0)          # la nuit : une chouette de temps en temps
		if _arbres_autour < 0.1:
			return
	var lecteur: AudioStreamPlayer3D = null
	for l in _ponctuels:
		if not l.playing:
			lecteur = l
			break
	if lecteur == null:
		return                                             # déjà trois chants en cours
	var liste: Array = _sons["oiseaux"] if jour else _sons["chouette"]
	lecteur.stream = liste[randi() % liste.size()]
	var a := randf() * TAU
	var d := randf_range(10.0, 40.0)
	lecteur.global_position = p + Vector3(cos(a) * d, randf_range(4.0, 10.0), sin(a) * d)   # dans un arbre voisin
	lecteur.pitch_scale = randf_range(0.85, 1.2)            # chaque oiseau a sa voix
	lecteur.volume_db = linear_to_db(0.5 * volume_general)
	lecteur.play()
	_attente_oiseau = maxf(_attente_oiseau, lecteur.stream.get_length() * 0.7)   # long chant : pas de cacophonie


# Cri d'un animal proche (mouettes, corbeaux, troupeaux), joué à sa place, s'il y a un enregistrement.
func _betes(delta: float, p: Vector3) -> void:
	_attente_bete -= delta
	if _attente_bete > 0.0:
		return
	_attente_bete = randf_range(4.0, 12.0)
	var bete: Array = _monde.get_node("Faune").animal_proche(p, 150.0)
	if bete.is_empty() or not _sons.has(bete[1]):
		return                                             # personne autour, ou pas de fichier pour ce cri
	var lecteur: AudioStreamPlayer3D = null
	for l in _ponctuels:
		if not l.playing:
			lecteur = l
			break
	if lecteur == null:
		return
	var liste: Array = _sons[bete[1]]
	lecteur.stream = liste[randi() % liste.size()]
	lecteur.global_position = bete[0] + Vector3(randf_range(-10, 10), 1.0, randf_range(-10, 10))
	lecteur.pitch_scale = randf_range(0.9, 1.1)
	lecteur.volume_db = linear_to_db(0.7 * volume_general)
	lecteur.play()


# Un éclair vient de tomber : le tonnerre suivra (le son parcourt 340 m par seconde).
func _eclair() -> void:
	_tonnerres_en_attente.append(randf_range(0.4, 7.0))    # éclair entre 150 m et 2,4 km


func _tonnerre(delta: float) -> void:
	for i in range(_tonnerres_en_attente.size() - 1, -1, -1):
		_tonnerres_en_attente[i] -= delta
		if _tonnerres_en_attente[i] <= 0.0:
			_tonnerres_en_attente.remove_at(i)
			var liste: Array = _sons["tonnerre"]
			_lecteur_tonnerre.stream = liste[randi() % liste.size()]
			_lecteur_tonnerre.pitch_scale = randf_range(0.8, 1.1)   # plus ou moins grave
			_lecteur_tonnerre.volume_db = linear_to_db(randf_range(0.5, 1.0) * volume_general)
			_lecteur_tonnerre.play()


# Un pas tous les 1,5 m au sol (2,4 m en courant, 2 m à la nage), avec le bruit du sol sous les pieds.
func _pas(p: Vector3) -> void:
	if not _joueur.is_physics_processing():
		_dernier_pas = Vector3.INF                         # assis dans l'eVTOL ou en chargement : pas de pas
		return
	var nage: bool = _joueur.nage
	var au_sol: bool = _joueur.is_on_floor()
	if not au_sol and not nage:
		return                                             # en l'air : pas de pas
	if _dernier_pas == Vector3.INF:
		_dernier_pas = p
	var foulee := 2.0 if nage else (2.4 if Input.is_action_pressed("courir") else 1.5)   # ~3 pas par seconde (on marche vite : 4,5 m/s)
	var parcouru := Vector2(p.x - _dernier_pas.x, p.z - _dernier_pas.z).length()
	if parcouru < foulee:
		return
	_dernier_pas = p
	var nom := "nage" if nage else _sol_sous_les_pieds(p)
	var liste: Array = _sons[nom]
	_lecteur_pas.stream = liste[randi() % liste.size()]
	_lecteur_pas.pitch_scale = randf_range(0.9, 1.1)
	_lecteur_pas.volume_db = linear_to_db(volume_pas * volume_general)   # discrets : on les devine plus qu'on ne les entend
	_lecteur_pas.play()


# Nom du bruit de pas selon le sol : eau peu profonde, route, sable, ou herbe (par défaut).
func _sol_sous_les_pieds(p: Vector3) -> String:
	if _terrain.niveau_eau(p.x, p.z) > p.y + 0.05:
		return "pas_eau"                                   # on marche dans l'eau
	var cl: int = _occupation.classe(p.x, p.z)
	if cl == OCC.ROUTE or cl == OCC.VILLE or cl == OCC.TROTTOIR:
		return "pas_dur"
	if cl == OCC.CHEMIN or cl == OCC.ROCHE:
		return "pas_gravier"                               # chemin de terre, cailloux : ça crisse
	if cl == OCC.SABLE:
		return "pas_sable"
	if cl == OCC.INCONNU and p.y < 2.5:
		return "pas_sable"                                 # plage sans données : comme le sol inventé
	return "pas_herbe"
