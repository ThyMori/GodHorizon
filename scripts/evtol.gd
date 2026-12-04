# eVTOL monoplace (drone à 8 hélices, cockpit ouvert), posé à côté du joueur.
# E : monter ou descendre (à moins de 4,5 m). En vol : Z Q S D penchent l'engin
# (il avance du côté où il penche), Espace monte, C descend, la souris tourne,
# Maj penche plus (plus rapide). Sans pilote, il se pose tout seul puis coupe les moteurs.
# Physique simple mais juste : la poussée tient l'altitude, l'inclinaison donne
# l'accélération (g × tangente de l'angle), l'air freine (proportionnel à la vitesse²).
extends CharacterBody3D

## Inclinaison maximale en vol normal (radians, 0,44 ≈ 25° → ~100 km/h, comme un Jetson One réel).
@export var inclinaison_max := 0.44
## Inclinaison maximale avec Maj (0,61 ≈ 35° → ~125 km/h).
@export var inclinaison_rapide := 0.61
## Vitesse de montée ou de descente demandée (m/s).
@export var vitesse_verticale := 6.0
## Freinage de l'air : accélération = trainee × vitesse² (vitesse maxi ≈ √(g·tan(angle)/trainee)).
@export var trainee := 0.0059
## Distance maximale pour monter à bord (mètres).
@export var portee_embarquement := 4.5

## Vrai quand le joueur est aux commandes (lu par l'interface et monde.gd).
var pilote := false

const HAUTEUR_CENTRE := 0.9            # le corps penche autour de ce point (centre de gravité)
var _gravite: float = ProjectSettings.get_setting("physics/3d/default_gravity")   # 9,8 m/s²
var _moteurs := 0.0                    # régime des moteurs : 0 arrêtés, 1 en marche
var _inclinaison := Vector2.ZERO       # x = penché à droite, y = penché en arrière (radians)
var _cap := 0.0                        # direction du nez (rotation autour de la verticale)
var _poussee := 1.0                    # poussée / poids, pour le son (1 = vol stationnaire)
var _corps := Node3D.new()             # partie visible, qui penche
var _helices: Array[Node3D] = []       # pales qui tournent
var _disques: Array[MeshInstance3D] = []   # disques flous des hélices en rotation
var _matiere_disque := StandardMaterial3D.new()   # matière translucide des disques
var _son := AudioStreamPlayer3D.new()  # bourdonnement des moteurs

@onready var _monde = get_parent()                         # scène Monde
@onready var _joueur: CharacterBody3D = _monde.get_node("Joueur")
@onready var _terrain = _monde.get_node("Terrain")         # hauteur du sol et de l'eau


func _ready() -> void:
	_ajouter_touches()                                     # E et C
	_construire_forme()                                    # cadre, siège, bras, hélices
	var boite := CollisionShape3D.new()                    # volume solide (le joueur s'y cogne)
	var forme := BoxShape3D.new()
	forme.size = Vector3(3.4, 1.3, 3.4)                    # hélices comprises
	boite.shape = forme
	boite.position.y = 0.65                                # posé sur les patins
	add_child(boite)
	floor_max_angle = deg_to_rad(40.0)                     # tient sur une pente de 40°
	_son.unit_size = 8.0                                   # s'entend bien jusqu'à une dizaine de mètres
	_son.position.y = HAUTEUR_CENTRE
	add_child(_son)
	WorkerThreadPool.add_task(_fabriquer_son)              # le bourdonnement se calcule à part (pas d'à-coup)


# Ajoute les commandes « embarquer » (E) et « descendre » (C), par position physique.
func _ajouter_touches() -> void:
	for paire in [["embarquer", KEY_E], ["descendre", KEY_C]]:
		if not InputMap.has_action(paire[0]):
			InputMap.add_action(paire[0])                  # nouvelle commande
			var ev := InputEventKey.new()
			ev.physical_keycode = paire[1]                 # touche par position (AZERTY ou QWERTY)
			InputMap.action_add_event(paire[0], ev)


## Pose l'engin au sol à côté du joueur (devant à droite), moteurs coupés.
func poser_pres_du_joueur() -> void:
	abandonner()                                           # personne à bord
	var lacet := _joueur.rotation.y                        # direction du regard du joueur
	var p := _joueur.global_position + Basis(Vector3.UP, lacet) * Vector3(3.0, 0.0, -6.0)
	global_position = Vector3(p.x, _sol(p.x, p.z) + 0.3, p.z)   # juste au-dessus du sol
	velocity = Vector3.ZERO
	_cap = lacet                                           # nez dans le même sens que le joueur
	rotation = Vector3(0.0, _cap, 0.0)
	_moteurs = 0.0
	_inclinaison = Vector2.ZERO


## Libère la place sans toucher au joueur (téléportation en vol).
func abandonner() -> void:
	if pilote:
		pilote = false
		remove_collision_exception_with(_joueur)           # le joueur se cogne de nouveau à l'engin


# Hauteur sur laquelle l'engin se pose : le sol, ou l'eau si elle est plus haute.
func _sol(x: float, z: float) -> float:
	return maxf(_terrain.hauteur(x, z), _terrain.niveau_eau(x, z))


func _unhandled_input(event: InputEvent) -> void:
	if not event.is_action_pressed("embarquer") or event.is_echo():
		return
	if pilote:
		if is_physics_processing():                        # pas pendant que la carte est ouverte
			_debarquer()
	elif _joueur.is_physics_processing() and _joueur.global_position.distance_to(global_position) < portee_embarquement:
		_embarquer()


# Le joueur s'assoit : il ne marche plus, l'engin le transporte.
func _embarquer() -> void:
	pilote = true
	_joueur.set_physics_process(false)                     # plus de marche ni de pesanteur pour lui
	_joueur.velocity = Vector3.ZERO
	add_collision_exception_with(_joueur)                  # assis dedans : pas de choc avec son propre engin
	_joueur.rotation.y = _cap                              # regard dans l'axe du nez


# Le joueur descend par la gauche, avec la vitesse de l'engin (en vol, il tombe).
func _debarquer() -> void:
	pilote = false
	var p := global_position + Basis(Vector3.UP, _cap) * Vector3(-2.6, 0.0, 0.0)   # 2,6 m à gauche
	_joueur.global_position = Vector3(p.x, maxf(_sol(p.x, p.z) + 0.1, global_position.y + 0.2), p.z)
	_joueur.velocity = velocity                            # garde l'élan de l'engin
	_joueur.set_physics_process(true)                      # il remarche
	remove_collision_exception_with(_joueur)


func _physics_process(delta: float) -> void:
	if _monde.en_chargement:
		return                                             # sol pas encore construit
	var commande := Vector2.ZERO                           # inclinaison demandée (-1 à 1 sur chaque axe)
	var verticale := 0.0                                   # montée (+1) ou descente (-1) demandée
	var rapide := false
	var sol := _sol(global_position.x, global_position.z)
	var hauteur := global_position.y - sol                 # hauteur des patins au-dessus du sol
	var pose := is_on_floor() or hauteur < 0.15            # sur le sol (ou sur l'eau)
	if pilote:
		commande = Input.get_vector("gauche", "droite", "avancer", "reculer")
		verticale = Input.get_axis("descendre", "sauter")  # Espace monte, C descend
		rapide = Input.is_action_pressed("courir")
		_joueur.rotate_y(Input.get_axis("tourner_droite", "tourner_gauche") * 1.2 * delta)   # flèches : tourner
		_cap = lerp_angle(_cap, _joueur.rotation.y, 1.0 - exp(-3.0 * delta))   # le nez suit le regard, avec un temps de retard
	elif not pose:
		verticale = -0.4                                   # sans pilote en l'air : descente douce, 2,4 m/s
	# Moteurs : en marche avec un pilote ou en l'air ; ils montent en régime en 1,5 s et s'arrêtent en 2 s.
	var allumes := pilote or not pose
	_moteurs = move_toward(_moteurs, 1.0 if allumes else 0.0, delta * (0.67 if allumes else 0.5))

	# Inclinaison : suit la commande en douceur ; au sol, l'engin reste à plat.
	var maxi := inclinaison_rapide if rapide else inclinaison_max
	var cible := commande * maxi
	if pose and verticale <= 0.0:
		cible = Vector2.ZERO
	_inclinaison = _inclinaison.lerp(cible, 1.0 - exp(-2.5 * delta))

	var acceleration := Vector3.ZERO
	# Penché d'un angle a, la poussée pousse de côté avec g × tan(a) (elle garde aussi l'engin en l'air).
	var cote := Vector3(tan(_inclinaison.x), 0.0, tan(_inclinaison.y)) * _gravite * _moteurs
	acceleration += Basis(Vector3.UP, _cap) * cote         # dans le repère du monde
	# Vertical : la poussée vise la vitesse de montée demandée (entre 0 et 2 fois le poids).
	var vise := verticale * vitesse_verticale
	_poussee = clampf(1.0 + (vise - velocity.y) * 2.5 / _gravite, 0.0, 2.0)
	acceleration.y = _poussee * _gravite * _moteurs - _gravite
	# Freinage de l'air, opposé à la vitesse.
	acceleration -= velocity * velocity.length() * trainee
	velocity += acceleration * delta
	if pose and _moteurs < 0.5:                            # au sol moteurs coupés : les patins frottent
		velocity.x = move_toward(velocity.x, 0.0, 8.0 * delta)
		velocity.z = move_toward(velocity.z, 0.0, 8.0 * delta)
	rotation = Vector3(0.0, _cap, 0.0)                     # le volume solide ne fait que tourner
	move_and_slide()                                       # glisse contre le sol, les murs, les arbres…
	# Plancher de secours : loin du joueur le sol n'est pas solide, on ne passe jamais dessous.
	sol = _sol(global_position.x, global_position.z)
	if global_position.y < sol:
		global_position.y = sol
		velocity.y = maxf(velocity.y, 0.0)

	if pilote:                                             # le joueur reste assis (dans le sens du regard)
		_joueur.global_position = global_position + Basis(Vector3.UP, _cap) * Vector3(0.0, 0.0, 0.15)


func _process(delta: float) -> void:
	# Le corps visible penche (nez en bas pour avancer, côté en bas pour glisser de côté).
	_corps.basis = Basis.from_euler(Vector3(_inclinaison.y, 0.0, -_inclinaison.x))
	# Hélices : pales visibles au ralenti, disque flou à plein régime.
	var vitesse_rotation := _moteurs * 70.0                # radians par seconde (au plus ~670 tours/min affichés)
	for i in _helices.size():
		_helices[i].rotate_y(vitesse_rotation * delta * (1.0 if i % 2 == 0 else -1.0))   # contrarotatives
		_helices[i].visible = _moteurs < 0.6
	_matiere_disque.albedo_color.a = 0.28 * smoothstep(0.3, 0.8, _moteurs)
	for d in _disques:
		d.visible = _moteurs > 0.3
	# Son : plus fort et plus aigu quand la poussée augmente.
	if _son.stream != null:
		if _moteurs > 0.01 and not _son.playing:
			_son.play()
		elif _moteurs <= 0.01 and _son.playing:
			_son.stop()
		_son.volume_db = linear_to_db(maxf(_moteurs * (0.35 + 0.15 * _poussee), 0.0001))
		_son.pitch_scale = 0.6 + 0.4 * _moteurs * (0.8 + 0.2 * _poussee)


## Texte pour l'interface : aide pour monter à bord, ou vitesse et hauteur en vol.
func texte() -> String:
	if pilote:
		var kmh := Vector2(velocity.x, velocity.z).length() * 3.6
		var h := global_position.y - _sol(global_position.x, global_position.z)
		return "eVTOL : %d km/h · %d m sol · E : descendre" % [roundi(kmh), roundi(h)]
	if _joueur.global_position.distance_to(global_position) < portee_embarquement:
		return "E : monter dans l'eVTOL"
	return ""


# ---------- Forme (cubes, cylindres et sphères, sans modèle importé) ----------

# Matière simple, sans reflet de plastique.
func _matiere(couleur: Color, rugosite := 0.6, metal := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = couleur
	m.roughness = rugosite
	m.metallic = metal
	return m


# Ajoute une pièce au corps. La position est donnée depuis le bas des patins.
func _piece(maillage: Mesh, matiere: Material, lieu: Vector3, rotation_y := 0.0) -> MeshInstance3D:
	var p := MeshInstance3D.new()
	p.mesh = maillage
	p.material_override = matiere
	p.position = lieu - Vector3(0.0, HAUTEUR_CENTRE, 0.0)   # le corps penche autour du centre de gravité
	p.rotation.y = rotation_y
	_corps.add_child(p)
	return p


# Pavé de taille donnée.
func _boite(taille: Vector3) -> BoxMesh:
	var b := BoxMesh.new()
	b.size = taille
	return b


# Cylindre (rayon, hauteur).
func _cylindre(rayon: float, hauteur: float) -> CylinderMesh:
	var c := CylinderMesh.new()
	c.top_radius = rayon
	c.bottom_radius = rayon
	c.height = hauteur
	c.radial_segments = 24
	return c


func _construire_forme() -> void:
	_corps.position.y = HAUTEUR_CENTRE
	add_child(_corps)
	var carbone := _matiere(Color(0.09, 0.09, 0.1), 0.45, 0.2)    # tubes en carbone
	var coque := _matiere(Color(0.86, 0.87, 0.88), 0.35)          # carénage blanc
	var orange := _matiere(Color(0.95, 0.42, 0.08), 0.5)          # touches de couleur
	var siege := _matiere(Color(0.15, 0.15, 0.16), 0.9)           # siège en tissu
	var pale := _matiere(Color(0.12, 0.12, 0.12), 0.4)
	_matiere_disque.albedo_color = Color(0.1, 0.1, 0.1, 0.0)
	_matiere_disque.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_matiere_disque.cull_mode = BaseMaterial3D.CULL_DISABLED      # visible dessus et dessous
	_matiere_disque.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	# Patins et jambes.
	for x in [-0.55, 0.55]:
		_piece(_boite(Vector3(0.07, 0.07, 2.2)), carbone, Vector3(x, 0.035, 0.0))
		for z in [-0.7, 0.7]:
			_piece(_boite(Vector3(0.05, 0.5, 0.05)), carbone, Vector3(x, 0.3, z))
	# Baquet, nez arrondi, dossier.
	_piece(_boite(Vector3(0.9, 0.3, 1.7)), coque, Vector3(0.0, 0.65, 0.0))
	var nez := SphereMesh.new()
	nez.radius = 0.45
	nez.height = 0.6
	var n := _piece(nez, coque, Vector3(0.0, 0.78, -0.85))
	n.scale = Vector3(1.0, 1.0, 1.4)                                # allongé vers l'avant
	_piece(_boite(Vector3(0.84, 0.12, 0.9)), siege, Vector3(0.0, 0.85, 0.2))      # assise
	_piece(_boite(Vector3(0.8, 0.8, 0.1)), siege, Vector3(0.0, 1.2, 0.72))        # dossier
	_piece(_boite(Vector3(0.92, 0.05, 1.72)), orange, Vector3(0.0, 0.81, 0.0))    # liseré orange
	_piece(_boite(Vector3(0.05, 0.25, 0.05)), carbone, Vector3(0.0, 0.95, -0.45)) # manche de pilotage
	# Quatre bras en diagonale, chacun avec deux hélices superposées (8 hélices).
	for i in 4:
		var angle := PI / 4.0 + i * PI / 2.0                       # 45°, 135°, 225°, 315°
		var bout := Vector3(cos(angle), 0.0, sin(angle)) * 1.9      # extrémité du bras
		var bras := _piece(_boite(Vector3(0.08, 0.08, 1.9)), carbone, Vector3(bout.x * 0.5, 1.0, bout.z * 0.5))
		bras.rotation.y = atan2(bout.x, bout.z)                     # orienté vers l'extrémité
		_piece(_cylindre(0.09, 0.32), orange, Vector3(bout.x, 1.0, bout.z))   # moteurs (haut et bas)
		for etage in [1.17, 0.83]:                                 # hélice du dessus, hélice du dessous
			var rotor := _piece(_boite(Vector3(1.4, 0.015, 0.11)), pale, Vector3(bout.x, etage, bout.z), angle)
			_helices.append(rotor)
			var disque := _piece(_cylindre(0.7, 0.01), _matiere_disque, Vector3(bout.x, etage, bout.z))
			disque.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			_disques.append(disque)
	# Feux de position : rouge à gauche, vert à droite (comme les avions).
	for feu in [[Vector3(-0.46, 0.7, -0.6), Color(1.0, 0.1, 0.05)], [Vector3(0.46, 0.7, -0.6), Color(0.1, 1.0, 0.2)]]:
		var m := _matiere(feu[1])
		m.emission_enabled = true
		m.emission = feu[1]
		m.emission_energy_multiplier = 3.0
		var boule := SphereMesh.new()
		boule.radius = 0.04
		boule.height = 0.08
		_piece(boule, m, feu[0])


# ---------- Son des moteurs ----------

# Bourdonnement d'une seconde qui boucle sans raccord : uniquement des fréquences entières
# (chacune fait un nombre entier de tours en 1 s). Huit hélices un peu décalées → battements.
func _fabriquer_son() -> void:
	const FREQUENCE := 22050
	var hasard := RandomNumberGenerator.new()
	hasard.seed = 7                                        # toujours le même son
	var partiels: Array = []                               # [fréquence, force, phase]
	for f in [96, 99, 103, 106]:                           # passage des pales de chaque paire d'hélices
		for h in 6:
			partiels.append([f * (h + 1), 0.6 / (h + 1.0), hasard.randf() * TAU])
	for i in 30:                                           # souffle de l'air : bruit fait de sons purs au hasard
		partiels.append([hasard.randi_range(300, 3000), 0.06, hasard.randf() * TAU])
	var s := PackedFloat32Array()
	s.resize(FREQUENCE)
	var plus_fort := 0.0001
	for i in FREQUENCE:
		var t := float(i) / FREQUENCE
		var v := 0.0
		for p in partiels:
			v += p[1] * sin(TAU * p[0] * t + p[2])
		s[i] = v
		plus_fort = maxf(plus_fort, absf(v))
	var octets := PackedByteArray()
	octets.resize(FREQUENCE * 2)                           # 16 bits par échantillon
	for i in FREQUENCE:
		octets.encode_s16(i * 2, int(s[i] / plus_fort * 0.8 * 32767.0))
	var son := AudioStreamWAV.new()
	son.format = AudioStreamWAV.FORMAT_16_BITS
	son.mix_rate = FREQUENCE
	son.data = octets
	son.loop_mode = AudioStreamWAV.LOOP_FORWARD           # tourne en boucle
	son.loop_end = FREQUENCE
	call_deferred("_recevoir_son", son)                    # remis au fil principal


# Reçoit le son calculé (voir _fabriquer_son).
func _recevoir_son(son: AudioStreamWAV) -> void:
	_son.stream = son
