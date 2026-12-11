# Gouttes de pluie et flocons posés sur « l'objectif » (1.74.0, demande de Thierry : immersion). Un voile plein écran
# (interface/gouttes_ecran.gdshader) qui n'existe que quand il y en a besoin : pluie ou neige dehors, vue à la
# 1re personne, hors de l'eau. « mouille » monte vite sous l'averse, redescend lentement dehors une fois la pluie finie,
# plus vite à l'abri (les gouttes rétrécissent une à une : essuyage progressif). Coupé dans une maison, sous un toit,
# sous l'eau, en vue 3e personne, ou par la commande « gouttes non » (réglage gardé dans la sauvegarde).
# Coût : une lecture de l'image du jeu par pixel, seulement tant que mouille > 0.
extends ColorRect

const MONTEE := 0.12                                    # (par seconde) mouillage sous une averse pleine
const SECHAGE_DEHORS := 1.0 / 40.0                      # (par seconde) séchage à l'air libre (≈ 40 s pour tout sécher)
const SECHAGE_ABRI := 1.0 / 12.0                        # (par seconde) séchage à l'abri : on s'essuie, ≈ 12 s
const FONTE_NEIGE := 1.0 / 45.0                         # (par seconde) les flocons fondent
const VOILE_MAX := 0.6                                  # force du voile de buée à pleine mouillure

## Vrai : effets d'écran allumés (réglage « gouttes non » / « gouttes oui », gardé dans la sauvegarde).
var actif := true
## Eau sur l'objectif (0 à 1), pour les autres systèmes et la console.
var mouille := 0.0
## Vrai : ce sont des flocons qui sont posés (et non de l'eau).
var neige := false
var _force := -1.0                                      # (0 à 1) mouillure imposée par la console ; < 0 = automatique
var _force_neige := false
var _monde: Node
var _matiere := ShaderMaterial.new()


func _ready() -> void:
	name = "GouttesEcran"                               # (la sauvegarde et la console la retrouvent par ce nom)
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	color = Color(1, 1, 1, 1)                           # la couleur ne compte pas : le shader dessine tout
	_matiere.shader = load("res://interface/gouttes_ecran.gdshader")
	material = _matiere
	visible = false
	_monde = get_parent().get_parent().get_parent()   # gouttes → Ecran → Interface → Monde
	_monde.get_node("Interface/Console").ajouter("gouttes",
		"gouttes : gouttes et flocons sur l'écran (état) ; gouttes non / oui : couper ou allumer ; gouttes pluie|neige <0-100> : forcer pour essayer ; gouttes auto : retour à la météo ; gouttes impacts non / oui : anneaux au sol", _cmd)


func _process(delta: float) -> void:
	var but := 0.0                                      # mouillure visée
	var flocons := neige
	var exposee := false                                # vrai : dehors, à la 1re personne, hors de l'eau
	if actif:
		exposee = _est_dehors()
	if _force >= 0.0:                                   # essai à la console : on force (même à l'abri, pour voir l'effet)
		but = _force
		flocons = _force_neige
		exposee = actif
	elif exposee:
		var meteo := _monde.get_node("Meteo")
		var mm: float = meteo.pluie
		if mm > 0.02:
			but = clampf(sqrt(mm / 8.0), 0.0, 1.0) * 0.8   # (1.88.0) un peu moins chargé      # même loi que la densité de gouttes (monde/precipitations.gd)
			flocons = bool(meteo.neige)
	if flocons != neige and (mouille < 0.05 or but > 0.0):
		neige = flocons                                 # on ne change d'aspect que quand l'objectif est presque sec
	if but > mouille and exposee:
		mouille = minf(but, mouille + delta * MONTEE * (0.4 + but))
	elif but < mouille:
		var vitesse := SECHAGE_ABRI if not exposee else (FONTE_NEIGE if neige else SECHAGE_DEHORS)
		mouille = maxf(but, mouille - delta * vitesse)
	visible = actif and mouille > 0.004
	if visible:
		_matiere.set_shader_parameter("mouille", mouille)
		_matiere.set_shader_parameter("neige", 1.0 if neige else 0.0)
		_matiere.set_shader_parameter("buee", VOILE_MAX * mouille * (0.3 if neige else 1.0))
		_matiere.set_shader_parameter("rapport", size.x / maxf(size.y, 1.0))


# Dehors : sous le ciel (pas de toit au-dessus), en vue 1re personne, ni dans l'eau, ni couché, ni pendant le chargement.
func _est_dehors() -> bool:
	var joueur := _monde.get_node("Joueur")
	if bool(joueur.get("gele")) or bool(joueur.get("endormi")):
		return false
	var corps := joueur.get_node_or_null("Personnage")
	if corps != null and bool(corps.get("troisieme")):
		return false
	var precipitations := _monde.get_node_or_null("Precipitations")
	if precipitations != null and bool(precipitations.get("abrite")):
		return false
	var camera := get_viewport().get_camera_3d()
	return camera != null and not _monde.get_node("Mer").sous_l_eau(camera.global_position)


func _cmd(m: PackedStringArray) -> String:
	if m.size() >= 2:
		match m[1]:
			"non":
				actif = false
				return "Gouttes et flocons sur l'écran : coupés."
			"oui":
				actif = true
				return "Gouttes et flocons sur l'écran : allumés."
			"auto":
				_force = -1.0
				return "Retour à la météo réelle."
			"pluie", "neige":
				_force = clampf(float(m[2]) / 100.0 if m.size() >= 3 else 0.7, 0.0, 1.0)
				_force_neige = m[1] == "neige"
				actif = true
				return "Forcé : %s à %d %% (gouttes auto pour revenir)." % [m[1], roundi(_force * 100.0)]
			"impacts":
				var pr := _monde.get_node("Precipitations")
				pr.set("impacts_actifs", not (m.size() >= 3 and m[2] == "non"))
				return "Anneaux d'impact au sol : " + ("allumés." if bool(pr.get("impacts_actifs")) else "coupés.")
	return "Gouttes sur l'écran : %s, eau sur l'objectif %d %%%s%s." % [
		"allumées" if actif else "coupées", roundi(mouille * 100.0), " (flocons)" if neige else "",
		" · forcé" if _force >= 0.0 else ""]
