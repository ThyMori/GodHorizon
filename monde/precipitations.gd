# Pluie et neige autour de la caméra, selon la météo (noyau/meteo.gd) : traits de pluie ou flocons,
# plus ou moins nombreux selon l'intensité, penchés et poussés par le vent. Greybox : formes simples.
# (1.49.1, retour de Thierry) La pluie tombe dans le monde autour de la caméra et s'arrête sur les toits :
# une carte des hauteurs vue du ciel (GPUParticlesCollisionHeightField3D, 72 m autour de la caméra,
# refaite tous les 4 m de marche) fait disparaître chaque goutte qui touche un toit, un arbre ou le sol. Dedans,
# on voit donc la pluie dehors par les fenêtres et les portes ; dehors, rien ne tombe dans la maison.
# « abrite » (rayon vers le ciel : un toit au-dessus de la caméra) sert au sommeil (jeu/sommeil.gd).
# (1.53.1, retour de Thierry : « par moments la pluie rentre ») La carte n'était refaite qu'en bougeant : un bâtiment
# posé ensuite sans bouger (au chargement, après un voyage, au réveil) n'y était pas. Elle est maintenant refaite
# aussi quand les bâtiments changent (batiments.version), et monte à 120 m au-dessus de la caméra (tours).
extends Node3D

const AFFICHAGE := preload("res://noyau/affichage.gd")   # (1.87.0) part de particules choisie dans Affichage
const MAX_PLUIE := 6000                                # gouttes au plus (averse très forte)
const MAX_NEIGE := 5000                                # flocons au plus

@onready var _meteo: Node = $"../Meteo"
var _pluie := GPUParticles3D.new()                     # traits de pluie
var _neige := GPUParticles3D.new()                     # flocons
## Vrai quand la caméra est sous un toit ou un plafond (pour dormir à l'abri).
var abrite := false
const MAX_FANTOMES := 2400                             # (1.74.0) gouttes invisibles qui font les impacts
const RAYON_IMPACTS := 11.0                            # (m) autour de la caméra : au-delà, les anneaux seraient trop petits pour se voir
var _fantomes := GPUParticles3D.new()
const MAX_IMPACTS := 1800                              # (1.74.0) anneaux d'impact vivants en même temps
var _impacts := GPUParticles3D.new()                   # (1.74.0) anneaux au sol
var _matiere_pluie := ShaderMaterial.new()             # (1.74.0) aspects réglés selon la météo et la lumière
var _matiere_neige := ShaderMaterial.new()
var _matiere_impact := ShaderMaterial.new()
## (1.74.0) Vrai : les gouttes ont des impacts au sol (commande « gouttes impacts non » pour couper).
var impacts_actifs := true
var _clarte := 1.0                                     # (0 à 1,2) clarté du ciel (lissée)
var _prochaine_clarte := 0.0                           # (s) prochain relevé de la clarté
const HAUT_ABRI := 60.0                                # (m) hauteur où l'on cherche un toit au-dessus de la caméra
const COUCHE_PARTICULES := 20                          # (1.49.1) calque des gouttes : la carte des toits ne les voit pas (le 2 = silhouette cachée)
var _toits := GPUParticlesCollisionHeightField3D.new()   # (1.49.1) carte des hauteurs vue du ciel : toits, arbres, sol
const PAS_TOITS := 4.0                                 # (m) la carte suit la caméra par pas de 4 m : refaite au plus tous les 4 m de marche
const SOUS_TOITS := 40.0                               # (m) (1.53.1) la carte descend jusqu'à 40 m sous la caméra
const SUR_TOITS := 120.0                               # (m) (1.53.1) et monte jusqu'à 120 m au-dessus (toit d'une tour vue du rez-de-chaussée)
var _batiments: Node                                   # (1.53.1) nœud Batiments : sa « version » change à chaque carreau posé ou retiré
var _version_bati := -1                                # (1.53.1) version des bâtiments lors de la dernière carte
var _derniere_carte := -100000                         # (ms) (1.53.1) moment où la carte a été refaite sur place pour la dernière fois
const ECART_CARTE_MS := 500                            # (ms) (1.53.1) au plus 2 cartes refaites par seconde pendant le chargement des bâtiments
var _bascule := false                                  # (1.53.1) petit décalage alterné (1 cm) qui force Godot à refaire la carte sur place


func _ready() -> void:
	_matiere_pluie.shader = load("res://monde/pluie.gdshader")
	_matiere_neige.shader = load("res://monde/neige.gdshader")
	_matiere_impact.shader = load("res://monde/eclaboussure.gdshader")
	_preparer(_pluie, MAX_PLUIE, 1.6, 9.0, 0.0, _matiere_pluie, Vector2(0.6, 1.4))
	_preparer(_neige, MAX_NEIGE, 10.0, 1.2, 0.6, _matiere_neige, Vector2(0.4, 1.6))
	_preparer_impacts()
	_preparer_fantomes()
	_fantomes.sub_emitter = _fantomes.get_path_to(_impacts)   # chaque fantôme posé fait naître un anneau
	_toits.size = Vector3(72.0, SOUS_TOITS + SUR_TOITS, 72.0)   # un peu plus que la zone où naissent les gouttes (60 m), du sol aux toits des tours
	_toits.resolution = GPUParticlesCollisionHeightField3D.RESOLUTION_512   # (1.53.1) un point tous les 14 cm : moins de gouttes le long des murs dedans (au bord, la carte mêle toit et sol)
	_toits.update_mode = GPUParticlesCollisionHeightField3D.UPDATE_MODE_WHEN_MOVED   # refaite seulement quand elle bouge (peu coûteux)
	_toits.heightfield_mask = 0xFFFFF & ~(1 << (COUCHE_PARTICULES - 1)) & ~2   # ce qu'elle voit : tout sauf les gouttes et la silhouette (calque 2)
	_toits.top_level = true                            # placée à la main, par pas de PAS_TOITS (pas à chaque image)
	add_child(_toits)
	_batiments = get_node_or_null("../Batiments")      # (1.53.1) absent dans un essai sans bâtiments


# Fabrique un nuage de particules : nombre, durée de vie (s), couleur de base, vitesse de chute, tourbillon, matière.
# (1.74.0) La forme et l'aspect viennent de shaders (monde/pluie.gdshader, neige.gdshader) : traits à queue qui s'efface
# pour la pluie, flocons doux pour la neige, des tailles et des opacités différentes d'une particule à l'autre.
func _preparer(p: GPUParticles3D, nombre: int, vie: float, chute: float, tourbillon: float, matiere: ShaderMaterial, echelle: Vector2) -> void:
	p.amount = nombre
	p.lifetime = vie
	p.preprocess = vie                                 # déjà en train de tomber quand on les allume
	p.local_coords = false                             # les gouttes restent où elles sont quand on bouge
	p.emitting = false
	p.visibility_aabb = AABB(Vector3(-40, -40, -40), Vector3(80, 80, 80))
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.layers = 1 << (COUCHE_PARTICULES - 1)            # (1.49.1) calque à part (la caméra voit tous les calques)
	p.collision_base_size = 0.02                       # (1.74.0) la goutte (tête du trait) meurt au ras du toit : l'impact est au bon endroit
	var forme := QuadMesh.new()                        # un rectangle unité : le shader le tourne et l'étire
	forme.size = Vector2.ONE
	forme.material = matiere
	p.draw_pass_1 = forme
	var calcul := ParticleProcessMaterial.new()        # comment naissent et bougent les particules
	calcul.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	calcul.emission_box_extents = Vector3(30.0, 8.0, 30.0)
	calcul.direction = Vector3.DOWN
	calcul.spread = 2.0
	calcul.initial_velocity_min = chute * 0.9
	calcul.initial_velocity_max = chute * 1.1
	calcul.gravity = Vector3.ZERO                      # vitesse constante (le vent est ajouté plus bas)
	calcul.scale_min = echelle.x                       # (1.74.0) taille variable d'une particule à l'autre
	calcul.scale_max = echelle.y
	var ramp := Gradient.new()                         # (1.74.0) opacité variable : les gouttes lointaines ou fines sont plus pâles
	ramp.set_color(0, Color(1, 1, 1, 0.45))
	ramp.set_color(1, Color(1, 1, 1, 1.0))
	var tex := GradientTexture1D.new()
	tex.gradient = ramp
	calcul.color_initial_ramp = tex
	calcul.collision_mode = ParticleProcessMaterial.COLLISION_HIDE_ON_CONTACT   # (1.49.1) une goutte qui touche un toit disparaît
	calcul.collision_use_scale = false
	if tourbillon > 0.0:
		calcul.turbulence_enabled = true               # les flocons virevoltent
		calcul.turbulence_noise_strength = tourbillon
		calcul.turbulence_noise_scale = 4.0
	p.process_material = calcul
	add_child(p)


# (1.74.0) Gouttes « fantômes » (invisibles, près de la caméra) : le moteur ne lance les sous-émetteurs qu'à la collision
# rebondissante (COLLISION_RIGID), pas quand la goutte disparaît ; les vraies gouttes (qui disparaissent au contact)
# ne peuvent donc pas faire naître d'anneau. Les fantômes tombent comme elles, se posent, et chacun fait un anneau.
func _preparer_fantomes() -> void:
	_fantomes.amount = MAX_FANTOMES
	_fantomes.lifetime = 2.3                           # le temps de tomber de 20 m
	_fantomes.preprocess = 2.3
	_fantomes.local_coords = false
	_fantomes.emitting = false
	_fantomes.visibility_aabb = AABB(Vector3(-40, -40, -40), Vector3(80, 80, 80))
	_fantomes.draw_pass_1 = null                       # rien à dessiner : seul l'impact se voit
	_fantomes.collision_base_size = 0.02
	var calcul := ParticleProcessMaterial.new()
	calcul.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	calcul.emission_box_extents = Vector3(RAYON_IMPACTS, 8.0, RAYON_IMPACTS)
	calcul.direction = Vector3.DOWN
	calcul.spread = 2.0
	calcul.initial_velocity_min = 8.1
	calcul.initial_velocity_max = 9.9
	calcul.gravity = Vector3.ZERO
	calcul.collision_mode = ParticleProcessMaterial.COLLISION_RIGID
	calcul.collision_bounce = 0.0
	calcul.collision_friction = 1.0                    # elle se pose et reste là jusqu'à la fin de sa vie
	calcul.collision_use_scale = false
	calcul.sub_emitter_mode = ParticleProcessMaterial.SUB_EMITTER_AT_COLLISION
	calcul.sub_emitter_amount_at_collision = 1
	calcul.sub_emitter_keep_velocity = false
	_fantomes.process_material = calcul
	add_child(_fantomes)


# (1.74.0) Impacts : chaque goutte qui touche le sol ou un toit fait naître un anneau plat qui s'élargit (sous-émetteur).
func _preparer_impacts() -> void:
	_impacts.amount = MAX_IMPACTS
	_impacts.lifetime = 0.3
	_impacts.local_coords = false
	_impacts.emitting = false
	_impacts.one_shot = false
	_impacts.visibility_aabb = AABB(Vector3(-40, -40, -40), Vector3(80, 80, 80))
	_impacts.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_impacts.layers = 1 << (COUCHE_PARTICULES - 1)
	var forme := QuadMesh.new()
	forme.size = Vector2.ONE
	forme.orientation = PlaneMesh.FACE_Y                # posé à plat
	forme.material = _matiere_impact
	_impacts.draw_pass_1 = forme
	var calcul := ParticleProcessMaterial.new()
	calcul.gravity = Vector3.ZERO
	calcul.initial_velocity_min = 0.0
	calcul.initial_velocity_max = 0.0
	calcul.scale_min = 0.08                             # (1.88.0) (m) anneau de 4 à 15 cm : discret
	calcul.scale_max = 0.18
	var courbe := Curve.new()                           # s'élargit : 25 % puis 100 % de sa taille
	courbe.add_point(Vector2(0.0, 0.3))
	courbe.add_point(Vector2(1.0, 1.0))
	var tex_courbe := CurveTexture.new()
	tex_courbe.curve = courbe
	calcul.scale_curve = tex_courbe
	var ramp := Gradient.new()                          # s'efface
	ramp.set_color(0, Color(1, 1, 1, 0.7))
	ramp.set_color(1, Color(1, 1, 1, 0.0))
	var tex := GradientTexture1D.new()
	tex.gradient = ramp
	calcul.color_ramp = tex
	_impacts.process_material = calcul
	add_child(_impacts)


## (1.57.0) Carte des toits à refaire (un abri de fortune vient d'être construit) : la pluie s'y arrêtera.
func refaire_carte() -> void:
	_version_bati = -1                                   # comme si des bâtiments avaient changé


# Cherche un toit au-dessus de la caméra (dans la boucle de la physique : l'espace physique y est sûr).
func _physics_process(_delta: float) -> void:
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return
	var depart := camera.global_position
	var requete := PhysicsRayQueryParameters3D.create(depart, depart + Vector3.UP * HAUT_ABRI, 1)   # couche 1 : murs, toits, planchers
	var joueur := get_node_or_null("../Joueur") as CollisionObject3D
	if joueur != null:
		requete.exclude = [joueur.get_rid()]            # pas le personnage lui-même
	abrite = not get_world_3d().direct_space_state.intersect_ray(requete).is_empty()


func _process(_delta: float) -> void:
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return
	global_position = camera.global_position + Vector3(0.0, 10.0, 0.0)   # au-dessus de la tête
	var mm_h: float = _meteo.pluie
	var neige: bool = _meteo.neige
	# Part des particules allumées : 0,1 mm/h = quelques gouttes, 8 mm/h et plus = averse pleine.
	var part := clampf(sqrt(mm_h / 8.0), 0.0, 1.0) if mm_h > 0.02 else 0.0
	var refuges := get_node_or_null("../Refuges")      # (1.88.0) sous terre (refuge, tunnel) : ni pluie ni neige
	if refuges != null and float(refuges.get("sous_terre")) > 0.4:
		part = 0.0
	var c := camera.global_position
	var cale := Vector3(snappedf(c.x, PAS_TOITS), snappedf(c.y, PAS_TOITS), snappedf(c.z, PAS_TOITS))   # (1.49.1) position calée sur la grille de 4 m
	cale.y += (SUR_TOITS - SOUS_TOITS) * 0.5           # (1.53.1) centre de la boîte : 40 m dessous, 120 m dessus
	var version := int(_batiments.version) if _batiments != null else 0   # (1.53.1) bâtiments posés ou retirés depuis la dernière carte ?
	var maintenant := Time.get_ticks_msec()            # (ms) pour ne pas refaire la carte plus de 2 fois par seconde
	if part > 0.0 and version != _version_bati and maintenant - _derniere_carte >= ECART_CARTE_MS:
		_version_bati = version                          # carte à refaire sur place (seulement s'il pleut ou neige : sinon, à la 1re goutte)
		_derniere_carte = maintenant
		_bascule = not _bascule                          # Godot ne la refait que si elle bouge : 1 cm de plus ou de moins
	cale.y += 0.01 if _bascule else 0.0                # (1 cm : sans effet sur les gouttes)
	if cale != _toits.global_position:                 # (1.53.1) comparaison exacte : un écart de 1 cm compte même loin de l'origine
		_toits.global_position = cale                    # bouge (donc se refait) en changeant de case ou quand les bâtiments changent
	_regler(_pluie, 0.0 if neige else part)
	_regler_aspect(part, neige)
	_regler(_neige, part if neige else 0.0)
	# Vent : il pousse les gouttes (accélération horizontale) vers où il va.
	var a := deg_to_rad(float(_meteo.vent_provenance))
	var vent := Vector3(-sin(a), 0.0, cos(a)) * float(_meteo.vent_vitesse)
	(_pluie.process_material as ParticleProcessMaterial).gravity = vent * 0.6
	(_fantomes.process_material as ParticleProcessMaterial).gravity = vent * 0.6
	(_neige.process_material as ParticleProcessMaterial).gravity = vent * 0.15


# Allume ou éteint un nuage de particules et règle la part visible.
func _regler(p: GPUParticles3D, part: float) -> void:
	p.emitting = part > 0.0
	p.amount_ratio = maxf(part * AFFICHAGE.particules(), 0.01)


# (1.74.0) Aspect des gouttes et des flocons : sens du trait (vent compris), opacité selon l'averse, clarté du ciel.
func _regler_aspect(part: float, neige: bool) -> void:
	var temps_s := Time.get_ticks_msec() / 1000.0
	if temps_s >= _prochaine_clarte:                   # la clarté change lentement : 2 relevés par seconde
		_prochaine_clarte = temps_s + 0.5
		var ambiance := get_node_or_null("../Ambiance") as WorldEnvironment
		if ambiance != null and ambiance.environment != null:
			var lum: float = ambiance.environment.fog_light_color.get_luminance()   # couleur de l'horizon = clarté du ciel
			_clarte = clampf(0.2 + lum * 1.3, 0.2, 1.2)
	var a := deg_to_rad(float(_meteo.vent_provenance))
	var vent := Vector3(-sin(a), 0.0, cos(a)) * float(_meteo.vent_vitesse)
	var sens := Vector3(vent.x * 0.5, -9.0, vent.z * 0.5).normalized()   # moyenne du chemin d'une goutte sur sa vie
	_matiere_pluie.set_shader_parameter("axe", sens)
	_matiere_pluie.set_shader_parameter("force", lerpf(0.4, 0.75, part))
	_matiere_pluie.set_shader_parameter("lumiere", _clarte)
	_matiere_neige.set_shader_parameter("force", lerpf(0.7, 0.95, part))
	_matiere_neige.set_shader_parameter("lumiere", minf(_clarte + 0.15, 1.2))
	_matiere_impact.set_shader_parameter("lumiere", _clarte)
	var avec_impacts := impacts_actifs and not neige and part > 0.0
	_fantomes.emitting = avec_impacts
	_fantomes.amount_ratio = maxf(part * 0.45 * AFFICHAGE.particules(), 0.01)   # (1.88.0) moins d'impacts : plus discret
	_impacts.emitting = false                          # piloté par les fantômes
