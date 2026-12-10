# Torche (1.57.0) : une torche fabriquée (jeu/fabrication.gd) s'allume depuis le sac (« Allumer ») et brûle
# DUREE en temps réel. Allumée, elle est tenue à droite du personnage : une petite flamme et une lumière
# orangée autour de lui. Elle s'éteint dans l'eau, sous une averse à découvert (≥ PLUIE_FORTE mm/h) ou
# quand on l'éteint depuis le sac (elle est alors perdue : le chiffon a brûlé).
# La lumière n'a pas d'ombre (moins chère qu'un feu de camp) : de près, elle passe un peu à travers les murs.
# L'heure de fin est gardée dans la sauvegarde ([corps] torche) : une torche allumée brûle aussi jeu fermé.
extends Node3D

const CHARTE := preload("res://interface/charte.gd")      # couleurs de la flamme et de la lumière

## Durée d'une torche (s, temps réel).
const DUREE := 45.0 * 60.0
## Pluie qui éteint une torche à découvert (mm/h).
const PLUIE_FORTE := 4.0
## Place de la flamme par rapport aux pieds du personnage (à droite, devant, à hauteur d'épaule).
const PLACE := Vector3(0.38, 1.3, -0.65)

## Instant (s, UTC) où la torche allumée s'éteint ; 0 : pas de torche allumée.
var fin := 0.0
## (1.71.0) Durée restante (s) de la torche entamée rangée dans le sac (objet « torche_entamee ») ; rien ne se consume éteinte.
var reserve := 0.0

var _monde: Node                                          # le nœud Monde
var _joueur: CharacterBody3D                              # le personnage
var _flamme: MeshInstance3D                               # petite flamme émissive
var _lumiere: OmniLight3D                                 # lumière autour du personnage


func _ready() -> void:
	_monde = get_parent()
	_joueur = _monde.get_node("Joueur")
	var manche := MeshInstance3D.new()                    # le bâton de la torche, sous la flamme
	var boite := BoxMesh.new()
	boite.size = Vector3(0.035, 0.45, 0.035)
	manche.mesh = boite
	manche.position = Vector3(0.0, -0.22, 0.0)
	manche.material_override = _matiere(CHARTE.FEU_BUCHE, false)
	add_child(manche)
	_flamme = MeshInstance3D.new()
	var cone := CylinderMesh.new()                        # flamme : cône pointu, comme le feu de camp
	cone.top_radius = 0.0
	cone.bottom_radius = 0.045
	cone.height = 0.16
	cone.radial_segments = 6
	_flamme.mesh = cone
	_flamme.position = Vector3(0.0, 0.08, 0.0)
	_flamme.material_override = _matiere(CHARTE.FEU_FLAMME, true)
	_flamme.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_flamme)
	_lumiere = OmniLight3D.new()
	_lumiere.light_color = CHARTE.FEU_LUMIERE
	_lumiere.omni_range = 8.0                             # éclaire autour de soi
	_lumiere.shadow_enabled = false                       # pas d'ombre : une lumière de plus ne coûte presque rien
	_lumiere.position = Vector3(0.0, 0.15, 0.0)
	add_child(_lumiere)
	visible = false
	_monde.get_node("Interface/Console").ajouter("torche",
		"torche : état de la torche ; torche allumer : en allume une du sac ; torche eteindre", _cmd_torche)


## Logique pure : temps restant (s) d'une torche qui finit à « f », à cet instant.
static func reste(f: float, instant: float) -> float:
	return maxf(f - instant, 0.0)


## Vrai si une torche est allumée.
func allumee() -> bool:
	return reste(fin, _maintenant()) > 0.0


## Allume une torche du sac (d'abord l'entamée, sinon une neuve) ; rend le message à afficher.
func allumer() -> String:
	if allumee():
		return "Ta torche est déjà allumée."
	if _joueur.nage:
		return "Pas dans l'eau."
	var sac := _monde.get_node("Sac")
	if reserve > 0.0 and bool(sac.retirer("torche_entamee", 1)):
		fin = _maintenant() + reserve                         # (1.71.0) on reprend où on s'était arrêté
		var m := int(ceil(reserve / 60.0))
		reserve = 0.0
		return "Tu rallumes ta torche (encore %d min)." % m
	reserve = 0.0
	if not bool(sac.retirer("torche", 1)):
		return "Tu n'as pas de torche : fabrique-la (un bâton et un chiffon)."
	fin = _maintenant() + DUREE
	return "Tu allumes ta torche (%d min)." % int(DUREE / 60.0)


## (1.71.0) L (ou le sac) : éteint la torche allumée, ou en allume une.
func basculer() -> String:
	if allumee():
		eteindre()
		return ""
	return allumer()


## Éteint la torche : ce qui reste se range dans le sac (« torche entamée »), rien ne se consume éteinte ;
## plus que quelques secondes ou sac plein : elle est perdue.
func eteindre(message: String = "Tu éteins ta torche.") -> void:
	if fin <= 0.0:
		return
	var restant := reste(fin, _maintenant())
	fin = 0.0
	if restant > 30.0 and int(_monde.get_node("Sac").ajouter("torche_entamee", 1)) > 0:
		reserve = minf(reserve + restant, DUREE)              # (une seule torche entamée : les restes s'additionnent)
		_monde.avertir("%s Elle est rangée dans ton sac (encore %d min)." % [message, int(ceil(reserve / 60.0))], 3.5)
	else:
		_monde.avertir(message, 3.0)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("torche") and not event.is_echo() and bool(_joueur.commandes_actives) and not _joueur.occupe:
		var m := basculer()                                   # (1.71.0) L
		if m != "":
			_monde.avertir(m, 3.0)
		get_viewport().set_input_as_handled()


func _process(_delta: float) -> void:
	var instant := _maintenant()
	if fin > 0.0 and reste(fin, instant) <= 0.0:
		eteindre("Ta torche s'est consumée.")
	if fin > 0.0 and _joueur.nage:
		eteindre("Ta torche s'éteint dans l'eau.")
	if fin > 0.0 and float(_monde.get_node("Meteo").get("pluie")) >= PLUIE_FORTE and not bool(_monde.get_node("Precipitations").get("abrite")):
		eteindre("L'averse éteint ta torche.")
	visible = fin > 0.0
	if not visible:
		return
	global_transform = _joueur.global_transform * Transform3D(Basis(), PLACE)   # suit le personnage
	var t := Time.get_ticks_msec() / 1000.0
	var vacille := 1.0 + 0.15 * sin(t * 13.0) + 0.08 * sin(t * 21.7)   # flamme qui danse
	_flamme.scale = Vector3(vacille, vacille * (1.0 + 0.1 * sin(t * 9.0)), vacille)
	var force := clampf(reste(fin, instant) / 300.0, 0.3, 1.0)   # elle baisse pendant ses 5 dernières minutes
	_lumiere.light_energy = 1.3 * force * vacille


# Matière simple (émissive pour la flamme), comme celles du feu de camp (déjà compilées).
func _matiere(c: Color, emissive: bool) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	if emissive:
		m.emission_enabled = true
		m.emission = c
		m.emission_energy_multiplier = 2.5
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return m


# Instant du jeu (s, UTC).
func _maintenant() -> float:
	return float(_monde.get_node("Temps").maintenant())


# Commande « torche ».
func _cmd_torche(m: PackedStringArray) -> String:
	if m.size() == 1 and m[0] == "allumer":
		return allumer()
	if m.size() == 1 and m[0] == "eteindre":
		eteindre()
		return "Torche éteinte."
	if m.size() == 1 and m[0] == "basculer":
		return basculer()
	if allumee():
		return "Torche allumée : encore %d min." % int(reste(fin, _maintenant()) / 60.0)
	return "Pas de torche allumée (%d neuves dans le sac, entamée : %d min)." % [int(_monde.get_node("Sac").contenu.get("torche", 0)), int(reserve / 60.0)]
