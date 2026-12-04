# Chef d'orchestre de l'ambiance : place le soleil selon l'heure réelle à Lannion,
# colore le ciel, et applique la météo (nuages, brume, pluie, vent, houle) à toute la scène.
# Les changements de météo sont adoucis sur une vingtaine de secondes.
extends Node

const ASTRO := preload("res://scripts/astro.gd")   # formules du soleil et couleurs du ciel
const TERRAIN_REEL := preload("res://scripts/terrain_reel.gd")  # lieu où se trouve le monde (origine)
const SAISONS := preload("res://scripts/saisons.gd")   # feuilles et herbe selon la date
const ETOILES := preload("res://scripts/etoiles.gd")   # carte des vraies étoiles
const CLIMAT := preload("res://scripts/climat.gd")     # climat du lieu (Köppen) : herbe, neige, arbres
# Couleurs d'herbe de référence (climat tempéré océanique, la Bretagne) : les autres climats les multiplient.
const HERBE_REFERENCE := Color(0.23, 0.37, 0.12)
const HERBE_SECHE_REFERENCE := Color(0.44, 0.45, 0.21)

@onready var _monde: Node3D = get_parent()
@onready var _temps = _monde.get_node("Temps")                     # horloge (heure réelle + test)
@onready var _meteo = _monde.get_node("Meteo")                     # météo réelle ou simulée
@onready var _soleil: DirectionalLight3D = _monde.get_node("Soleil")
@onready var _lune: DirectionalLight3D = _monde.get_node("Lune")
@onready var _env: Environment = (_monde.get_node("Ambiance") as WorldEnvironment).environment
@onready var _ciel: ShaderMaterial = _env.sky.sky_material
@onready var _ocean: ShaderMaterial = (_monde.get_node("Ocean") as MeshInstance3D).mesh.material
@onready var _ocean_loin: ShaderMaterial = (_monde.get_node("OceanLointain") as MeshInstance3D).mesh.material
@onready var _herbe: ShaderMaterial = (_monde.get_node("Herbe") as GeometryInstance3D).material_override
@onready var _arbres = _monde.get_node("Arbres")
@onready var _precipitations = _monde.get_node("Precipitations")
@onready var _camera: Camera3D = _monde.get_node("Joueur/Tete/Camera")

# Valeurs appliquées, qui rejoignent doucement celles de la météo.
var _nuages := -1.0          # -1 = pas encore initialisé
var _pluie := 0.0
var _brouillard := 0.0
var _vent := Vector2(6, 0)   # vers où va le vent, multiplié par sa vitesse (m/s)
var _decalage_nuages := Vector2.ZERO
var _angle_houle := 0.0      # direction où va la houle (radians)
var _longueur_houle := 1.0   # facteur de longueur des grandes vagues
var _raideur_houle := 0.3    # facteur de raideur des grandes vagues


## Faux pour couper les ombres du soleil (essais de vitesse, touche 3).
var ombres_autorisees := true

## Émis à chaque éclair (le son du tonnerre suit, avec un retard selon la distance).
signal eclair_tombe
## Hauteur du soleil en degrés (négative la nuit), lue par le son (oiseaux le jour).
var hauteur_soleil := 0.0
## Force du vent avec les rafales, en m/s, lue par le son.
var force_vent := 0.0
## Part éclairée de la Lune (0 = nouvelle lune, 1 = pleine lune), affichée par l'interface.
var part_lune := 0.0
## Hauteur de la Lune en degrés (négative quand elle est couchée).
var hauteur_lune := 0.0
## Vrai entre la nouvelle lune et la pleine lune (la Lune grossit chaque soir).
var lune_croissante := true

var _eclair := 0.0           # éclat de l'éclair en cours (1 = au plus fort, 0 = rien)
var _attente_eclair := 5.0   # secondes avant le prochain éclair (pendant un orage)
var _eau_ecran := 0.0        # eau sur l'objectif de la caméra (0 à 1)
var _neige_ecran := 0.0      # flocons sur l'objectif (0 à 1)
var _ecran_meteo             # gouttes et flocons sur l'écran (créés par l'interface, cherchés au premier passage)
var _attente_saison := 0.0   # secondes avant de recalculer la saison
var _herbe_base := {}        # couleurs d'herbe d'origine (été), avant la teinte de la saison
var climat := {}             # biome du lieu (climat.gd), lu par l'interface
var _lisse := {}             # valeurs du climat et de la saison appliquées, qui rejoignent doucement les cibles
var _sauter := true          # vrai : appliquer les cibles d'un coup (démarrage, téléportation)
var neige_tombee := 0.0      # neige tombée au sol pendant la partie (0 = rien, 1 = tout blanc)
var _couverture_posee := -1.0  # dernière couverture de neige envoyée aux shaders

func _ready() -> void:
	WorkerThreadPool.add_task(_dessiner_etoiles)                      # carte des étoiles dessinée à part (≈ 1 s)


# Dessine la carte des vraies étoiles (dans un fil à part), puis la confie au ciel.
func _dessiner_etoiles() -> void:
	var image := ETOILES.fabriquer("res://donnees/etoiles.bin")
	if image != null:
		call_deferred("_etoiles_pretes", ImageTexture.create_from_image(image))


# Reçoit la carte des étoiles dans le fil principal.
func _etoiles_pretes(texture: ImageTexture) -> void:
	_ciel.set_shader_parameter("carte_etoiles", texture)
	_ciel.set_shader_parameter("etoiles_pretes", true)


func _process(delta: float) -> void:
	# 1. Le soleil à sa vraie place.
	var hj: Dictionary = ASTRO.heure_et_jour(_temps.maintenant(), TERRAIN_REEL.origine.y)
	var vers_soleil: Vector3 = ASTRO.direction_soleil(TERRAIN_REEL.origine.x, hj["jour"], hj["heures"])
	var hauteur := rad_to_deg(asin(vers_soleil.y))                     # hauteur en degrés
	hauteur_soleil = hauteur                                           # gardée pour le son
	_soleil.basis = Basis.looking_at(-vers_soleil, Vector3.UP)         # la lumière va du soleil vers le sol
	# 1 bis. La Lune et les étoiles à leur vraie place (heure, latitude, longitude).
	var lat: float = TERRAIN_REEL.origine.x
	var lon: float = TERRAIN_REEL.origine.y
	var axes: Dictionary = ASTRO.axes_ciel(lat)
	_ciel.set_shader_parameter("axe_pole", axes["p"])
	_ciel.set_shader_parameter("axe_sud", axes["m"])
	_ciel.set_shader_parameter("axe_ouest", axes["w"])
	_ciel.set_shader_parameter("temps_sideral", ASTRO.temps_sideral(_temps.maintenant(), lon))
	var vers_lune: Vector3 = ASTRO.direction_lune(_temps.maintenant(), lat, lon)
	_ciel.set_shader_parameter("vers_lune", vers_lune)
	_ciel.set_shader_parameter("vers_soleil", vers_soleil)
	part_lune = ASTRO.part_eclairee(vers_lune, vers_soleil)            # phase : 0 nouvelle lune, 1 pleine lune
	hauteur_lune = rad_to_deg(asin(clampf(vers_lune.y, -1.0, 1.0)))
	lune_croissante = vers_soleil.cross(vers_lune).dot(axes["p"]) > 0.0   # Lune à l'est du Soleil : elle grossit

	# 2. La météo, adoucie (environ 20 secondes pour passer d'un état à l'autre).
	var douceur := clampf(delta * (0.6 if _meteo.transition_rapide > 0.0 else 0.05), 0.0, 1.0)  # rapide après la touche T
	if _nuages < 0.0:                                                  # premier passage : valeurs directes
		_nuages = _meteo.nuages
		douceur = 1.0
	_nuages = lerpf(_nuages, _meteo.nuages, douceur)
	_pluie = lerpf(_pluie, _meteo.pluie, douceur)
	_brouillard = lerpf(_brouillard, _meteo.brouillard, douceur)
	var vent_cible: Vector2 = ASTRO.vers_ou_ca_va(_meteo.vent_provenance) * _meteo.vent_vitesse
	_vent = _vent.lerp(vent_cible, douceur)

	# 3. Couleurs : celles du beau temps, grisées par les nuages.
	var c: Dictionary = ASTRO.couleurs_ciel(hauteur)
	var jour := smoothstep(-12.0, 6.0, hauteur)                        # 0 = nuit noire, 1 = jour
	# Gris d'un ciel couvert à cette heure (la nuit, un gris-bleu sombre mais pas noir).
	var gris := Color(0.58, 0.6, 0.63).lerp(Color(0.09, 0.1, 0.14), 1.0 - jour) * lerpf(0.35, 1.0, jour)
	gris *= 1.0 - 0.4 * _pluie                                         # forte pluie : ciel plus sombre
	var eclat := _eclairs(delta)                                       # éclair d'orage (0 à 1)
	var zenith: Color = (c["zenith"] as Color).lerp(gris * 0.9, _nuages * 0.9)
	var horizon: Color = (c["horizon"] as Color).lerp(gris, _nuages * 0.9)  # couvert : l'aube reste grise, à peine teintée
	zenith = zenith.lerp(Color(0.8, 0.84, 1.0), eclat * 0.7)           # l'éclair illumine le ciel
	horizon = horizon.lerp(Color(0.85, 0.88, 1.0), eclat * 0.7)
	_ciel.set_shader_parameter("couleur_zenith", zenith)
	_ciel.set_shader_parameter("couleur_horizon", horizon)
	_ciel.set_shader_parameter("couverture", _nuages)
	var dore := 0.5 * (1.0 - smoothstep(0.0, 15.0, hauteur)) * (1.0 - _nuages * 0.8)  # nuages dorés au couchant, si le ciel est ouvert
	var teinte_nuages := Color(1, 1, 1).lerp(c["soleil"], dore)
	_ciel.set_shader_parameter("couleur_nuages", teinte_nuages * lerpf(0.12, 1.0, jour))
	_ciel.set_shader_parameter("etoiles", (1.0 - smoothstep(-14.0, -4.0, hauteur)) * (1.0 - _nuages))
	_decalage_nuages += _vent * delta * 0.00004                        # les nuages dérivent avec le vent
	_ciel.set_shader_parameter("decalage_nuages", _decalage_nuages)

	# 4. Lumières : soleil voilé par les nuages, faible clair de lune la nuit.
	_soleil.light_color = (c["soleil"] as Color).lerp(Color(0.85, 0.87, 0.9), _nuages * 0.8)  # couvert : lumière grise
	_soleil.light_energy = c["intensite"] / 3.5 * 1.5 * (1.0 - 0.75 * _nuages)
	_soleil.shadow_enabled = hauteur > -2.0 and ombres_autorisees                           # pas d'ombres du soleil la nuit
	# Clair de lune selon la phase et la hauteur de la Lune (un fond très faible reste : ciel nocturne).
	var lune_levee := smoothstep(-1.0, 6.0, hauteur_lune)
	_lune.light_energy = (0.035 + 0.3 * pow(part_lune, 1.5) * lune_levee) * (1.0 - jour) * (1.0 - 0.6 * _nuages)
	if vers_lune.y > 0.05:
		_lune.basis = Basis.looking_at(-vers_lune, Vector3.UP)          # la lumière vient de la Lune
	else:
		_lune.basis = Basis.looking_at(-Vector3(0.3, 1.0, 0.2).normalized(), Vector3.UP)   # Lune couchée : lueur d'en haut
	_ciel.set_shader_parameter("eclat_lune", lerpf(1.0, 0.3, jour))   # le jour, la Lune est pâle
	_lune.light_energy += 2.5 * eclat                                  # l'éclair éclaire le paysage d'en haut

	# 5. Brume : plus dense par temps couvert, pluie ou brouillard ; couleur de l'horizon.
	_env.fog_light_color = horizon
	# Brume allégée en 0.21.0 (Thierry trouvait le ciel trop voilé) : on voit loin par temps sec.
	_env.fog_density = 0.00015 + _nuages * 0.00025 + _pluie * 0.0015 + _brouillard * 0.012
	_env.volumetric_fog_density = 0.002 + _pluie * 0.008 + _brouillard * 0.04
	_env.tonemap_exposure = lerpf(2.6, 1.25, jour)                     # l'œil s'habitue un peu à la nuit

	# 6. Vent : herbe, arbres, rides de l'eau, mer du vent.
	var force := _vent.length() * _rafale()                            # vitesse en m/s, avec les rafales
	force_vent = force                                                 # gardée pour le son
	var direction := _vent.normalized() if force > 0.1 else Vector2(1, 0)
	_herbe.set_shader_parameter("force_vent", clampf(force / 6.0, 0.15, 2.5))
	_herbe.set_shader_parameter("direction_vent", direction)
	_arbres.regler_vent(clampf(force / 6.0, 0.15, 2.5), direction)
	for m in [_ocean, _ocean_loin]:
		m.set_shader_parameter("force_rides", 0.12 + clampf(force / 10.0, 0.0, 1.0) * 0.4)
		m.set_shader_parameter("angle_vent", atan2(direction.y, direction.x))
		m.set_shader_parameter("raideur_vent", clampf(force / 8.0, 0.1, 1.4))

	# 7. Houle réelle : direction, hauteur et longueur des grandes vagues.
	var vers_houle: Vector2 = ASTRO.vers_ou_ca_va(_meteo.houle_provenance)
	var longueur := clampf(pow(_meteo.houle_periode / 6.35, 2.0), 0.7, 2.5)  # longueur liée à la période (physique)
	var raideur := clampf(_meteo.houle_hauteur / (2.9 * longueur), 0.05, 1.5)  # hauteur des vagues ≈ houle réelle
	if douceur >= 1.0:                                                 # premier passage : valeurs directes
		_angle_houle = atan2(vers_houle.y, vers_houle.x)
	_angle_houle = lerp_angle(_angle_houle, atan2(vers_houle.y, vers_houle.x), douceur)
	_longueur_houle = lerpf(_longueur_houle, longueur, douceur)
	_raideur_houle = lerpf(_raideur_houle, raideur, douceur)
	for m in [_ocean, _ocean_loin]:
		m.set_shader_parameter("angle_houle", _angle_houle)
		m.set_shader_parameter("longueur_houle", _longueur_houle)
		m.set_shader_parameter("raideur_houle", _raideur_houle)

	# 8. Pluie ou neige autour de la caméra.
	_precipitations.regler(_pluie, _meteo.neige, _vent, _camera.global_position)

	# 8 bis. Neige qui tient au sol : elle s'accumule tant qu'il neige (tout blanc en une dizaine de
	# minutes de neige moyenne) et fond au-dessus de 1 °C (plus vite s'il fait doux ou qu'il pleut).
	if _meteo.neige and _pluie > 0.02:
		neige_tombee = minf(neige_tombee + delta * _pluie / 300.0, 1.0)
	elif _meteo.temperature > 1.0:
		var fonte: float = (_meteo.temperature - 0.5) / 3600.0 * (3.0 if _pluie > 0.02 else 1.0)   # par seconde
		neige_tombee = maxf(neige_tombee - delta * fonte, 0.0)
	# Neige mesurée par Open-Meteo : 10 cm couvrent tout (on ne la fait pas fondre plus vite que la vraie).
	var couverture := maxf(neige_tombee, clampf(_meteo.epaisseur_neige / 0.1, 0.0, 1.0))
	if absf(couverture - _couverture_posee) > 0.005:
		_couverture_posee = couverture
		var terrain = _monde.get_node("Terrain")
		for m in [terrain.materiau, terrain.materiau_lointain, _herbe]:
			if m != null:
				m.set_shader_parameter("neige_tombee", couverture)
		terrain.regler_neige_bati(couverture)                           # toits blancs aussi

	# 9. Gouttes ou flocons sur l'écran : plus nombreux quand on regarde vers le ciel ou face au vent.
	var pousse := _vent * (0.3 if _meteo.neige else 0.08)              # même inclinaison que les gouttes qui tombent
	var vient_de := Vector3(-pousse.x, 1.0, -pousse.y).normalized()     # d'où arrivent la pluie ou la neige
	var face := clampf(-_camera.global_transform.basis.z.dot(vient_de), 0.0, 1.0)   # 1 = on regarde droit dedans
	var cible := _pluie * (0.25 + 0.75 * face)                         # ce que l'écran devrait recevoir
	var cible_eau := 0.0 if _meteo.neige else cible
	var cible_neige := cible if _meteo.neige else 0.0
	# L'eau arrive en quelques secondes et sèche lentement (environ 12 secondes).
	_eau_ecran = move_toward(_eau_ecran, cible_eau, delta * (0.4 if cible_eau > _eau_ecran else 0.08))
	_neige_ecran = move_toward(_neige_ecran, cible_neige, delta * (0.3 if cible_neige > _neige_ecran else 0.06))
	if _ecran_meteo == null:
		_ecran_meteo = _monde.get_node("Interface").ecran_meteo        # l'interface est prête après nous
	_ecran_meteo.regler(_eau_ecran, _neige_ecran)

	# 10. Saisons : feuilles des arbres et couleur de l'herbe (recalculées toutes les 10 secondes).
	_attente_saison -= delta
	if _attente_saison <= 0.0:
		_attente_saison = 1.0                                          # chaque seconde : le climat suit le joueur
		_saisons()


# Applique la saison du jour (date réelle, décalage de test compris) et le climat de l'endroit où
# se trouve le joueur aux arbres, au sol et à l'herbe : couleurs, neige, limite des arbres.
# Appelée chaque seconde ; les valeurs glissent vers leur cible en une trentaine de secondes,
# pour que le passage d'un climat à l'autre en marchant (ou en volant) se fasse en douceur.
func _saisons() -> void:
	var p := _camera.global_position
	var lieu: Vector2 = TERRAIN_REEL.lat_lon(p.x, p.z)                 # latitude, longitude du joueur
	climat = CLIMAT.biome(lieu.x, lieu.y)                              # climat ici (case de 2 km)
	var etat: Dictionary = SAISONS.etat(_temps.maintenant(), lieu.x, climat)
	var descente: float = climat["descente_neige"] * smoothstep(climat["seuil_hiver"], climat["seuil_hiver"] + 0.15, etat["hiver"])
	var feuilles: Color = climat["feuilles"]
	# Cibles : nombres et couleurs que le paysage doit atteindre ici.
	var cibles := {
		"feuilles": etat["feuilles"], "automne": etat["automne"], "printemps": etat["printemps"],
		"terne": etat["herbe_terne"],                                  # herbe d'hiver (ou d'été sec), moins verte
		"vert": _rapport(climat["herbe"], HERBE_REFERENCE),            # teinte du climat par rapport à la Bretagne
		"sec": _rapport(climat["herbe_seche"], HERBE_SECHE_REFERENCE),
		"teinte_feuilles": feuilles,
		"altitude_neige": climat["limite_neige"] - descente,           # neiges éternelles, plus bas l'hiver
		"limite": climat["limite_arbres"],
		"densite": climat["densite"],
	}
	for cle in cibles:
		if _sauter or not _lisse.has(cle):
			_lisse[cle] = cibles[cle]                                  # d'un coup
		elif cibles[cle] is Color:
			_lisse[cle] = (_lisse[cle] as Color).lerp(cibles[cle], 0.08)   # environ 30 s pour changer de climat
		else:
			_lisse[cle] = lerpf(_lisse[cle], cibles[cle], 0.08)
	_sauter = false
	var l := _lisse
	_arbres.regler_saison({"feuilles": l["feuilles"], "automne": l["automne"], "printemps": l["printemps"]})
	_arbres.regler_climat({"feuilles": l["teinte_feuilles"]})          # teinte des feuillages
	var terne: float = l["terne"]
	var vert: Color = l["vert"]
	var sec: Color = l["sec"]
	var sec_vert := Color(0.30, 0.33, 0.18) * sec                     # couleur terne, dans les teintes du climat
	var limite: float = l["limite"]
	var terrain = _monde.get_node("Terrain")
	for m in [terrain.materiau, terrain.materiau_lointain]:
		_teinter(m, "couleur_herbe", Color(0.23, 0.37, 0.12), sec_vert, terne * 0.6, vert)
		_teinter(m, "couleur_herbe_seche", HERBE_SECHE_REFERENCE, sec_vert, 0.0, sec)
		if m != null:
			m.set_shader_parameter("altitude_neige", l["altitude_neige"])
			m.set_shader_parameter("altitude_roche", maxf(limite + 300.0, 600.0))   # roche au-dessus des alpages
	_teinter(_herbe, "couleur_pointe", Color(0.42, 0.55, 0.18), Color(0.44, 0.46, 0.26) * sec, terne * 0.6, vert)
	_teinter(_herbe, "couleur_base", Color(0.17, 0.27, 0.08), Color(0.20, 0.24, 0.11) * sec, terne * 0.5, vert)
	_herbe.set_shader_parameter("altitude_neige", l["altitude_neige"])
	_herbe.set_shader_parameter("altitude_max", limite + 300.0)        # alpages jusqu'à 300 m au-dessus des arbres
	_herbe.set_shader_parameter("densite_climat", clampf(l["densite"] * 1.5, 0.08, 1.0))   # désert : herbe rare


## Recalcule tout de suite la saison et le climat (après une téléportation).
func rafraichir_saison() -> void:
	_attente_saison = 0.0
	_sauter = true                                                     # nouveau lieu : pas de transition


# Rapport couleur par couleur (a / b) : facteur qui transforme la couleur b en a.
func _rapport(a: Color, b: Color) -> Color:
	return Color(a.r / b.r, a.g / b.g, a.b / b.b)


# Mélange une couleur d'un shader (gardée à sa valeur d'origine) vers une autre, d'une part donnée.
# « defaut » : la valeur écrite dans le shader, quand la scène ne la change pas.
# « facteur » : teinte du climat, qui multiplie la couleur d'origine.
func _teinter(m: ShaderMaterial, nom: String, defaut: Color, vers: Color, part: float, facteur := Color(1, 1, 1)) -> void:
	if m == null:
		return
	var cle := str(m.get_instance_id()) + nom                         # une couleur d'origine par matière et par nom
	if not _herbe_base.has(cle):
		_herbe_base[cle] = m.get_shader_parameter(nom)                 # couleur d'été, lue une seule fois
	var base = _herbe_base[cle]
	if base == null:
		base = defaut                                                  # pas réglée dans la scène : valeur du shader
	if base is Vector3:                                                # couleur rangée en vecteur dans le shader
		base = Color(base.x, base.y, base.z)
	if base is Color:
		m.set_shader_parameter(nom, ((base as Color) * facteur).lerp(vers, part))


# Facteur des rafales (1 = vent moyen) : le vent forcit par moments jusqu'à la vitesse des rafales.
func _rafale() -> float:
	if _meteo.vent_vitesse < 0.5:
		return 1.0
	var t := Time.get_ticks_msec() / 1000.0
	var houle_vent := (sin(t * 0.9) + sin(t * 0.37 + 1.3) + sin(t * 2.3 + 4.0)) / 3.0   # -1 à 1, irrégulier
	var part := smoothstep(0.1, 0.8, houle_vent)                       # rafale seulement par moments
	return lerpf(1.0, _meteo.rafales / _meteo.vent_vitesse, part)


# Éclairs pendant un orage : renvoie l'éclat du moment (0 à 1), avec un scintillement.
func _eclairs(delta: float) -> float:
	_eclair = maxf(0.0, _eclair - delta * 3.0)                         # l'éclair s'éteint en un tiers de seconde
	if _meteo.orage:
		_attente_eclair -= delta
		if _attente_eclair <= 0.0:                                     # c'est l'heure d'un éclair
			_eclair = 1.0
			eclair_tombe.emit()                                        # prévient le son (tonnerre)
			_attente_eclair = randf_range(4.0, 15.0)                   # le suivant arrive au hasard
	var t := Time.get_ticks_msec() / 1000.0
	return _eclair * (0.6 + 0.4 * sin(t * 47.0))                       # scintille pendant qu'il s'éteint
