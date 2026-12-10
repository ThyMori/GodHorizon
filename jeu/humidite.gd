# (1.55.0) Humidité : jauge « Mouillé », de 0 (sec) à 1 (trempé). Elle monte sous la pluie ou la neige
# quand on est dehors (bien moins vite avec un ciré : protection des habits, jeu/vetements.gd) et d'un
# coup quand on nage. Elle redescend quand on est à l'abri de la pluie : lentement à l'air (plus vite
# par temps sec, chaud, venté ou ensoleillé, plus vite encore sous un toit), très vite près d'un feu.
# Mouillé, les habits isolent moins et l'eau qui s'évapore refroidit : jeu/chaleur.gd en tient compte,
# on a froid bien plus vite. Comme les autres jauges, rien ne bouge quand le jeu est fermé.
# Les règles (rythme, effet sur l'isolation) sont des fonctions pures.
extends Node

## Pluie (mm/h) qui trempe en une heure un personnage sans protection.
const PLUIE_TREMPE := 4.0
## La neige mouille moins que la pluie (elle glisse, fond lentement) : part de son effet.
const PART_NEIGE := 0.4
## Part de la pluie qui passe quand même la meilleure protection (cou, poignets, jambes).
const FUITE := 0.15
## Séchage de base à l'air (part de la jauge par heure), puis ce qu'ajoutent le temps et l'abri.
const SECHAGE_AIR := 0.12
const SECHAGE_CHAUD := 0.01                            # par degré au-dessus de 5 °C
const SECHAGE_VENT := 0.03                             # par m/s de vent (dehors)
const SECHAGE_SOLEIL := 0.15                           # plein soleil, ciel clair (dehors)
const ABRI_FOIS := 1.5                                 # sous un toit
## Séchage près d'un feu allumé (part par heure) : SECHAGE_FEU jusqu'à FEU_PRES m, plus rien à FEU_LOIN m.
const SECHAGE_FEU := 1.5
const FEU_PRES := 1.5
const FEU_LOIN := 4.0
## Ce que la mouille fait au corps : part de l'isolation perdue trempé, degrés perdus par l'évaporation.
const PERTE_ISOLATION := 0.6
const DEGRES_EVAPORATION := 3.0
## Seuils des messages (vers le haut).
const SEUILS: Array[float] = [0.3, 0.7]
const MESSAGES: Array[String] = ["Tu es mouillé.", "Tu es trempé : tu as froid bien plus vite. Sèche-toi à l'abri ou près d'un feu."]
## Secondes entre deux calculs.
const PERIODE := 0.5

## De 0 (sec) à 1 (trempé).
var mouille := 0.0
## Dernier rythme calculé (part par heure, négatif quand on sèche), pour la console.
var rythme_actuel := 0.0

var _monde: Node                                       # le nœud Monde
var _joueur: CharacterBody3D                           # le personnage
var _temps: Node                                       # horloge du jeu
var _attente := 0.0                                    # secondes avant le prochain calcul
var _cumul := 0.0                                      # secondes d'image accumulées depuis le dernier calcul
var _niveau := 0                                       # dernier seuil passé (messages)


func _ready() -> void:
	_monde = get_parent()
	_joueur = _monde.get_node("Joueur")
	_temps = _monde.get_node("Temps")
	_monde.get_node("Interface/Console").ajouter("mouille",
		"mouille : jauge Mouillé, ce qui mouille ou sèche, protection des habits ; mouille <0-100> : régler", _cmd_mouille)


func _process(delta: float) -> void:
	if _joueur.gele:
		return                                         # rien pendant le chargement
	_cumul += delta
	_attente -= delta
	if _attente > 0.0:
		return
	_attente = PERIODE
	var survie := _monde.get_node("Survie")
	var heures := _cumul * float(_temps.vitesse) * float(survie.get("vitesse")) / 3600.0   # heures de jeu écoulées
	_cumul = 0.0
	if not bool(survie.get("actif")):
		return                                         # jauges figées (commande « survie non »)
	if bool(_joueur.get("nage")):
		mouille = 1.0                                  # dans l'eau : trempé d'un coup
		rythme_actuel = 0.0
	else:
		rythme_actuel = _rythme()
		mouille = clampf(mouille + rythme_actuel * heures, 0.0, 1.0)
	_prevenir()


# Rythme d'après la météo au lieu du personnage, son abri, ses habits et le feu le plus proche.
func _rythme() -> float:
	var meteo := _monde.get_node("Meteo")
	var feux := _monde.get_node_or_null("Feux")
	var d_feu := INF if feux == null else float(feux.call("distance_feu", _joueur.global_position))
	var soleil := float(_monde.get_node("Chaleur").get("soleil_deg"))
	return rythme(float(meteo.get("pluie")), bool(meteo.get("neige")), float(_monde.get_node("Vetements").call("protection_actuelle")),
		bool(_monde.get_node("Precipitations").get("abrite")), d_feu, float(meteo.get("temperature")),
		float(meteo.get("vent_vitesse")), soleil, float(meteo.get("nuages")))


## Logique pure : rythme de la jauge (part par heure ; négatif quand on sèche).
## pluie en mm/h, protection des habits 0 à 1, d_feu en m (INF : pas de feu), soleil en degrés de hauteur.
static func rythme(pluie: float, neige: bool, protection: float, abri: bool, d_feu: float,
		air: float, vent: float, soleil_deg: float, nuages: float) -> float:
	var sechage_feu := 0.0
	if d_feu < FEU_LOIN:
		sechage_feu = SECHAGE_FEU * clampf((FEU_LOIN - d_feu) / (FEU_LOIN - FEU_PRES), 0.0, 1.0)
	if not abri and pluie > 0.05:
		var passe := maxf(1.0 - protection, FUITE)     # ce que les habits laissent passer
		var mouillant := pluie / PLUIE_TREMPE * passe * (PART_NEIGE if neige else 1.0)
		return mouillant - sechage_feu                 # le feu lutte contre la pluie
	var sechage := SECHAGE_AIR + SECHAGE_CHAUD * maxf(air - 5.0, 0.0)
	if abri:
		sechage *= ABRI_FOIS
	else:
		sechage += SECHAGE_VENT * vent
		if soleil_deg > 0.0:
			sechage += SECHAGE_SOLEIL * sin(deg_to_rad(soleil_deg)) * (1.0 - nuages)
	return -(sechage + sechage_feu)


## Logique pure : isolation des habits une fois mouillés (clo).
static func isolation_mouillee(clo: float, m: float) -> float:
	return clo * (1.0 - PERTE_ISOLATION * m)


## Logique pure : degrés ressentis perdus par l'évaporation.
static func evaporation(m: float) -> float:
	return DEGRES_EVAPORATION * m


# Message quand la jauge passe un seuil vers le haut ; elle peut redonner son message après avoir séché.
func _prevenir() -> void:
	var n := 0
	for s: float in SEUILS:
		if mouille >= s:
			n += 1
	if n > _niveau:
		_monde.avertir(MESSAGES[n - 1], 4.0)
	_niveau = n


## Valeur relue à la sauvegarde (pas de message redonné au lancement).
func reprendre(m: float) -> void:
	mouille = clampf(m, 0.0, 1.0)
	_niveau = 0
	for s: float in SEUILS:
		if mouille >= s:
			_niveau += 1


## Texte de l'état (console).
func texte() -> String:
	var r := _rythme()
	return "Mouillé %d %% (%s%d %%/h) ; protection des habits contre la pluie %d %% ; isolation perdue %d %%, évaporation −%s °C" % [
		roundi(mouille * 100.0), "+" if r > 0.0 else "", roundi(r * 100.0),
		roundi(float(_monde.get_node("Vetements").call("protection_actuelle")) * 100.0),
		roundi(PERTE_ISOLATION * mouille * 100.0), ("%.1f" % evaporation(mouille)).replace(".", ",")]


# Commande « mouille ».
func _cmd_mouille(m: PackedStringArray) -> String:
	if m.size() == 1 and m[0].is_valid_float():
		reprendre(m[0].replace(",", ".").to_float() / 100.0)
	return texte()
