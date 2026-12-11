# Ciel réel : place le soleil, la Lune et les étoiles à leur vraie position (instant UTC du jeu,
# lieu du personnage), donne à la Lune sa vraie phase, et colore le ciel, la brume et la lumière
# selon la hauteur du soleil (jour, aube, nuit) et la météo (nuages, brume, éclairs d'orage).
extends Node

const SOLEIL := preload("res://noyau/soleil.gd")      # position du soleil et couleurs du ciel
const ASTRO := preload("res://noyau/astro.gd")        # Lune, phase, rotation du ciel étoilé
const ETOILES := preload("res://noyau/etoiles.gd")    # image des vraies étoiles

## (1.67.0) Nuit jouable : lumière ambiante au plus noir (sans lune), ajout par la pleine lune levée, et
## énergie du clair de lune à la pleine lune (retour de Thierry : la nuit était trop sombre pour jouer).
## Sans lune, le monde reste sombre : la torche ou le feu y servent encore.
const NUIT_NOIRE := Color(0.085, 0.10, 0.145)
const NUIT_LUNE := Color(0.07, 0.09, 0.13)
const CLAIR_DE_LUNE := 0.9

const INTERVALLE := 0.25                               # ciel recalculé au plus 4 fois par seconde

@onready var _temps: Node = $"../Temps"                # horloge du jeu (UTC) et lieu du personnage
@onready var _soleil: DirectionalLight3D = $"../Soleil"
@onready var _lune: DirectionalLight3D = $"../Lune"    # clair de lune (n'est pas dessiné dans le ciel)
@onready var _env: Environment = ($"../Ambiance" as WorldEnvironment).environment
@onready var _ciel: ShaderMaterial = _env.sky.sky_material as ShaderMaterial
@onready var _meteo: Node = $"../Meteo"                # météo réelle (ou gardée, simulée, de test)
@onready var _horizon: Node = $"../Horizon"            # distance de vue (bord de la brume par beau temps)

## Direction vers le soleil et vers la Lune (longueur 1), mises à jour avec le ciel.
var vers_soleil := Vector3.UP
var vers_lune := Vector3.DOWN
var _attente := INF                                    # temps depuis le dernier calcul (INF = tout de suite)
var _scintillement := 0.0                              # horloge du scintillement des étoiles
var _nuages := -1.0                                    # couverture affichée (suit la vraie en douceur ; -1 = pas encore)
var _visibilite := -1.0                                # visibilité affichée (m), lissée de même
var _decalage := Vector2.ZERO                          # déplacement des nuages poussés par le vent
var _eclair := 0.0                                     # éclat de l'éclair en cours (0 à 1)
var _prochain_eclair := 5.0                            # secondes avant le prochain éclair (orage)


func _ready() -> void:
	WorkerThreadPool.add_task(_dessiner_etoiles)       # image des étoiles dessinée à part (≈ 1 s)
	var bruit := FastNoiseLite.new()                   # bruit qui dessine les nuages
	bruit.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	bruit.frequency = 0.004
	bruit.fractal_octaves = 5
	var texture := NoiseTexture2D.new()
	texture.width = 512
	texture.height = 512
	texture.seamless = true                            # se répète sans couture
	texture.generate_mipmaps = true
	texture.noise = bruit
	_ciel.set_shader_parameter("bruit_nuages", texture)
	var console: Node = $"../Interface/Console"
	console.ajouter("soleil", "hauteur et direction du soleil (vraie position, selon l'heure du jeu et le lieu)",
		func(_m: PackedStringArray) -> String: return texte_soleil())
	console.ajouter("lune", "hauteur, direction et phase de la Lune", func(_m: PackedStringArray) -> String: return texte_lune())


# (Fil à part) Dessine l'image des étoiles, puis la donne au ciel.
func _dessiner_etoiles() -> void:
	var image := ETOILES.fabriquer("res://donnees/etoiles.bin")
	if image != null:
		_etoiles_pretes.call_deferred(ImageTexture.create_from_image(image))


func _etoiles_pretes(texture: ImageTexture) -> void:
	_ciel.set_shader_parameter("carte_etoiles", texture)
	_ciel.set_shader_parameter("etoiles_pretes", true)


func _process(delta: float) -> void:
	_env.ambient_light_energy = _energie_ambiante()      # (1.88.0) chaque image : on s'enfonce progressivement dans le noir
	_attente += delta
	_scintillement += delta
	# Nuages poussés par le vent (il va à l'opposé d'où il vient ; nord = -z).
	var a := deg_to_rad(float(_meteo.vent_provenance))
	_decalage += Vector2(-sin(a), cos(a)) * float(_meteo.vent_vitesse) * delta * 0.00004
	# Éclairs d'orage : un flash bref, à intervalles irréguliers.
	_eclair = maxf(0.0, _eclair - delta * 6.0)
	if _meteo.orage():
		_prochain_eclair -= delta
		if _prochain_eclair <= 0.0:
			_eclair = 1.0
			_prochain_eclair = randf_range(4.0, 20.0)
	if _eclair > 0.0:                                  # pendant l'éclair, on met à jour à chaque image
		_attente = INTERVALLE
	if _attente < INTERVALLE:
		return
	_attente = 0.0
	regler()


# (1.88.0) Lumière ambiante : 1 dehors, presque rien sous terre (jeu/refuges.gd, aussi dans les tunnels).
func _energie_ambiante() -> float:
	var refuges := get_node_or_null("../Refuges")
	return 1.0 if refuges == null else float(refuges.call("lumiere", float(refuges.get("sous_terre"))))


## Recalcule tout de suite le soleil, la Lune, les étoiles et les couleurs.
func regler() -> void:
	var lieu: Vector2 = _temps.lieu
	var t: float = _temps.maintenant()
	vers_soleil = SOLEIL.direction(t, lieu.x, lieu.y)
	vers_lune = ASTRO.direction_lune(t, lieu.x, lieu.y)
	var h := SOLEIL.hauteur(vers_soleil)                 # hauteur du soleil en degrés
	var c := SOLEIL.couleurs(h)
	# Météo lissée : le ciel change en douceur (≈ 5 s), sauf au premier calcul.
	var douceur := 1.0 if _nuages < 0.0 else 0.05
	_nuages = lerpf(_nuages if _nuages >= 0.0 else 0.0, float(_meteo.nuages), douceur)
	var vis_voulue := float(_meteo.visibilite)
	_visibilite = vis_voulue if _visibilite < 0.0 else lerpf(_visibilite, vis_voulue, douceur)
	var gris := _nuages * 0.85                           # ciel couvert : couleurs grisées
	for cle: String in ["zenith", "horizon"]:
		var coul: Color = c[cle]
		var lum := coul.get_luminance()
		c[cle] = coul.lerp(Color(lum, lum, lum * 1.05) * 0.85, gris)
	# Soleil : la lumière va du soleil vers le sol ; sous l'horizon, elle s'éteint.
	_soleil.basis = _orientation(vers_soleil)
	var force: float = c["intensite"]
	_soleil.light_energy = 1.3 * force * (1.0 - 0.75 * _nuages)   # couvert : lumière tamisée
	_soleil.light_color = (c["soleil"] as Color).lerp(Color(0.85, 0.87, 0.9), _nuages * 0.8)
	_soleil.visible = force > 0.0                        # pas d'ombres à calculer la nuit
	# Lune : clair de lune selon sa phase et sa hauteur, seulement quand le soleil est couché.
	var part := ASTRO.part_eclairee(vers_lune, vers_soleil)
	var levee := smoothstep(-1.0, 6.0, SOLEIL.hauteur(vers_lune))
	var nuit := 1.0 - smoothstep(-6.0, 2.0, h)           # 0 le jour, 1 la nuit
	_lune.basis = _orientation(vers_lune)
	_lune.light_energy = CLAIR_DE_LUNE * pow(part, 1.2) * levee * nuit * (1.0 - 0.7 * _nuages) + 2.5 * _eclair
	_lune.visible = _lune.light_energy > 0.002
	if _eclair > 0.0:
		_lune.basis = _orientation(Vector3(0.3, 1.0, 0.2).normalized())   # l'éclair éclaire d'en haut
	# Couleurs du ciel et de la brume.
	var horizon: Color = c["horizon"]
	_ciel.set_shader_parameter("couleur_zenith", c["zenith"])
	_ciel.set_shader_parameter("couleur_horizon", horizon)
	_env.fog_light_color = horizon                       # la brume prend la couleur de l'horizon
	# Brume : bord à la distance de vue par beau temps, plus près si la visibilité réelle est moindre.
	var distance: float = _horizon.distance
	var fin := clampf(_visibilite * 1.5, 150.0, distance)
	_env.fog_depth_end = fin
	_env.fog_depth_begin = fin * (0.3 if fin >= distance else 0.05)
	_env.fog_sky_affect = clampf(1.0 - fin / 4000.0, 0.0, 1.0)   # brouillard : le ciel disparaît aussi
	_ciel.set_shader_parameter("couverture", _nuages)
	_ciel.set_shader_parameter("decalage_nuages", _decalage)
	_ciel.set_shader_parameter("couleur_nuages", horizon.lerp(Color(1, 1, 1), 0.35 * force) * lerpf(1.0, 0.55, maxf(_nuages - 0.6, 0.0) * 2.5))
	_ciel.set_shader_parameter("eclair", _eclair)
	# Ciel étoilé : il tourne avec la Terre (temps sidéral) ; on le voit quand le soleil est bien couché.
	_ciel.set_shader_parameter("axe_pole", ASTRO.axe_pole(lieu.x))
	_ciel.set_shader_parameter("axe_sud", ASTRO.axe_sud(lieu.x))
	_ciel.set_shader_parameter("axe_ouest", ASTRO.axe_ouest())
	_ciel.set_shader_parameter("temps_sideral", ASTRO.temps_sideral(t, lieu.y))
	_ciel.set_shader_parameter("etoiles", (1.0 - smoothstep(-14.0, -4.0, h)) * (1.0 - 0.5 * pow(part, 2.0) * levee) * (1.0 - _nuages))   # pleine lune ou nuages : moins d'étoiles
	_ciel.set_shader_parameter("vers_lune", vers_lune)
	_ciel.set_shader_parameter("vers_soleil", vers_soleil)
	_ciel.set_shader_parameter("eclat_lune", lerpf(0.3, 1.0, nuit))   # le jour, la Lune est pâle
	_ciel.set_shader_parameter("scintillement", _scintillement)
	# Lumière ambiante (le ciel éclaire les ombres) : moyenne du ciel, avec un plancher de nuit
	# un peu plus clair sous la pleine lune, pour que le relief reste lisible.
	var ambiance := (c["zenith"] as Color).lerp(horizon, 0.5)
	var plancher := NUIT_NOIRE + NUIT_LUNE * part * levee
	_env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	_env.ambient_light_color = Color(maxf(ambiance.r, plancher.r), maxf(ambiance.g, plancher.g), maxf(ambiance.b, plancher.b))
	_env.ambient_light_energy = _energie_ambiante()      # (1.88.0) sous terre : presque noir


# Orientation d'une lumière qui vient de la direction « vers » (elle éclaire dans l'autre sens).
static func _orientation(vers: Vector3) -> Basis:
	if absf(vers.y) < 0.999:
		return Basis.looking_at(-vers, Vector3.UP)
	return Basis.looking_at(-vers, Vector3.FORWARD)      # astre au zénith exact


# Nom de la direction d'un azimut (degrés) : « nord », « sud-est »…
static func _point_cardinal(a: float) -> String:
	const POINTS := ["nord", "nord-est", "est", "sud-est", "sud", "sud-ouest", "ouest", "nord-ouest"]
	return POINTS[roundi(a / 45.0) % 8]


## Texte pour la console : hauteur et direction du soleil.
func texte_soleil() -> String:
	regler()
	var h := SOLEIL.hauteur(vers_soleil)
	var a := SOLEIL.azimut(vers_soleil)
	var etat := "jour" if h > 0.0 else ("aube ou crépuscule" if h > -12.0 else "nuit")
	return "Soleil à %s° de hauteur, azimut %d° (%s) : %s." % [("%.1f" % h).replace(".", ","), roundi(a), _point_cardinal(a), etat]


## Texte pour la console : hauteur, direction et phase de la Lune.
func texte_lune() -> String:
	regler()
	var h := SOLEIL.hauteur(vers_lune)
	var a := SOLEIL.azimut(vers_lune)
	var part := ASTRO.part_eclairee(vers_lune, vers_soleil)
	var lieu: Vector2 = _temps.lieu
	var phase := ASTRO.nom_phase(part, ASTRO.croissante(vers_lune, vers_soleil, lieu.x))
	var ou := "levée" if h > 0.0 else "couchée"
	return "Lune %s, à %s° de hauteur, azimut %d° (%s) : %s, éclairée à %d %%." % [ou, ("%.1f" % h).replace(".", ","), roundi(a), _point_cardinal(a), phase, roundi(part * 100.0)]
