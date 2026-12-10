# (1.53.0) Chaleur du corps : température ressentie au lieu du personnage, d'après la vraie météo
# (air, vent, soleil), l'abri (un toit au-dessus : plus de vent) et les feux allumés tout près.
# On la compare à ce que les habits portés permettent de supporter (leur isolation) et à l'effort
# (marcher, courir réchauffe ; dormir refroidit) : en dessous, la jauge du froid monte (jeu/survie.gd) ;
# au-dessus, elle redescend, vite près d'un feu. Quand il fait trop chaud, la soif vient plus vite.
# Comme les autres jauges, rien ne bouge quand le jeu est fermé.
# Les règles sont des fonctions pures (sans accès au jeu), pour être essayées à part.
extends Node

const SOLEIL := preload("res://noyau/soleil.gd")       # hauteur du soleil au lieu du personnage

## Isolation de chaque habit porté (clo : 1 = tenue de ville). Les sous-vêtements comptent toujours.
## (L'étape 2 fera des vêtements de vrais objets du sac, chacun avec son isolation.)
const ISOLATION := {"veste": 0.35, "pantalon": 0.25, "chaussures": 0.1}
const ISOLATION_DESSOUS := 0.2                         # tee-shirt et sous-vêtements, toujours portés
## Température ressentie (°C) supportable sans habit, au repos ; chaque clo la baisse de CLO_DEGRES.
const CONFORT_NU := 22.0
const CLO_DEGRES := 10.0
## Chaleur produite par l'effort, comptée en degrés ressentis en plus (dormir : en moins).
const EFFORT_DEGRES := {"sommeil": -2.0, "": 0.0, "marche": 3.0, "discrétion": 3.0, "course": 7.0, "sprint": 10.0, "nage": 4.0, "vol": 0.0}
## Degrés de manque pour une jauge du froid pleine en une heure (plus grand = froid plus lent).
const DEGRES_PAR_HEURE := 30.0
## Réchauffement : (DEGRES_RECHAUFFE + degrés d'avance) / HEURES_RECHAUFFE de jauge par heure.
const DEGRES_RECHAUFFE := 2.0
const HEURES_RECHAUFFE := 8.0
## Chaleur d'un feu allumé : FEU_DEGRES en plus jusqu'à FEU_PRES m, puis rien au-delà de FEU_LOIN m.
const FEU_DEGRES := 20.0
const FEU_PRES := 1.5
const FEU_LOIN := 5.0
## Soleil franc : jusqu'à SOLEIL_DEGRES de plus (soleil haut, ciel sans nuages, pas sous un toit).
const SOLEIL_DEGRES := 5.0
## Trop chaud quand le ressenti (effort compris) dépasse le confort de CHAUD_ECART ; la soif monte alors
## d'une fois de plus tous les CHAUD_DEGRES de trop, jusqu'à CHAUD_MAX fois.
const CHAUD_ECART := 14.0
const CHAUD_DEGRES := 8.0
const CHAUD_MAX := 2.5
## Dans l'eau, on perd sa chaleur bien plus vite : l'eau compte comme de l'air EAU_DEGRES plus froid.
const EAU_DEGRES := 8.0
## Secondes entre deux calculs (la météo bouge lentement).
const PERIODE := 0.5

## Dernières valeurs calculées (commande « ressenti », ligne du bas).
var ressenti := 12.0                                   # température ressentie (°C), sans l'effort
var confort := 13.0                                    # température supportable avec les habits portés
var detail := {}                                       # morceaux du calcul (air, vent, soleil, abri, feu…)

var _monde: Node                                       # le nœud Monde
var _joueur: CharacterBody3D                           # le personnage (allure, nage)
var _survie: Node                                      # jauges (jeu/survie.gd)
var _attente := 0.0                                    # secondes avant le prochain calcul
var _chaud := false                                    # vrai quand il fait trop chaud (message une fois)


func _ready() -> void:
	_monde = get_parent()
	_joueur = _monde.get_node("Joueur")
	_survie = _monde.get_node("Survie")
	_monde.get_node("Interface/Console").ajouter("ressenti",
		"ressenti : température ressentie, ce qui la fait (air, vent, soleil, abri, feu), isolation des habits et rythme du froid", _cmd_ressenti)


func _process(delta: float) -> void:
	_attente -= delta
	if _attente > 0.0:
		return
	_attente = PERIODE
	_calculer()


# Calcule le ressenti et règle les rythmes de la jauge du froid et de la soif.
func _calculer() -> void:
	var meteo := _monde.get_node("Meteo")
	var air := float(meteo.get("temperature"))
	var vent := float(meteo.get("vent_vitesse"))
	var nuages := float(meteo.get("nuages"))
	var lieu: Vector2 = meteo.get("lieu")
	var instant := float(_monde.get_node("Temps").maintenant())
	var soleil := SOLEIL.hauteur(SOLEIL.direction(instant, lieu.x, lieu.y))   # degrés, négatif la nuit
	var abri := bool(_monde.get_node("Precipitations").get("abrite"))
	var feux := _monde.get_node_or_null("Feux")
	var d_feu := INF if feux == null else float(feux.call("distance_feu", _joueur.global_position))
	var eau := NAN
	if bool(_joueur.get("nage")):
		var mer := float(_monde.get_node("EtatMer").get("temperature_eau"))
		eau = mer if not is_nan(mer) else air          # lac ou rivière : à peu près l'air
	detail = morceaux(air, vent, soleil, nuages, abri, d_feu, eau)
	ressenti = float(detail["ressenti"])
	confort = confort_habits(isolation(_joueur.get_node("Personnage").get("habits")))
	var effort: float = EFFORT_DEGRES.get(str(_joueur.get("allure")), 0.0)
	_survie.set("rythme_froid", rythme_froid(ressenti + effort, confort))
	var soif := soif_chaleur(ressenti - float(detail["feu"]) + effort, confort)   # un feu de camp n'assoiffe pas
	_survie.set("soif_chaleur", soif)
	if soif > 1.0 and not _chaud:
		_monde.avertir("Il fait chaud : la soif vient plus vite.", 4.0)
	_chaud = soif > 1.0


## Logique pure : refroidissement éolien (formule canadienne, vent en m/s) ; sans effet au-dessus de 10 °C
## ou par vent presque nul.
static func refroidissement_eolien(air: float, vent: float) -> float:
	var kmh := vent * 3.6
	if air > 10.0 or kmh < 4.8:
		return air
	var v := pow(kmh, 0.16)
	return minf(air, 13.12 + 0.6215 * air - 11.37 * v + 0.3965 * air * v)


## Logique pure : température ressentie et ses morceaux. « eau » : température de l'eau si l'on nage
## (NAN sinon). Rend {air, vent, soleil, feu, ressenti} en °C (vent, soleil, feu : ce qu'ils ajoutent).
static func morceaux(air: float, vent: float, soleil_deg: float, nuages: float, abri: bool, d_feu: float, eau: float) -> Dictionary:
	var base := air
	var par_vent := 0.0
	var par_soleil := 0.0
	if not is_nan(eau):
		base = eau - EAU_DEGRES                        # l'eau prend la chaleur bien plus vite que l'air
	elif not abri:
		par_vent = refroidissement_eolien(air, vent) - air
		if soleil_deg > 0.0:
			par_soleil = SOLEIL_DEGRES * sin(deg_to_rad(soleil_deg)) * (1.0 - nuages)
	var par_feu := 0.0
	if is_nan(eau) and d_feu < FEU_LOIN:
		par_feu = FEU_DEGRES * clampf((FEU_LOIN - d_feu) / (FEU_LOIN - FEU_PRES), 0.0, 1.0)
	return {"air": base, "vent": par_vent, "soleil": par_soleil, "feu": par_feu,
		"ressenti": base + par_vent + par_soleil + par_feu}


## Logique pure : isolation (clo) des habits portés (emplacement → couleur).
static func isolation(habits: Dictionary) -> float:
	var clo := ISOLATION_DESSOUS
	for e: String in habits.keys():
		clo += float(ISOLATION.get(e, 0.0))
	return clo


## Logique pure : température ressentie supportable au repos avec cette isolation.
static func confort_habits(clo: float) -> float:
	return CONFORT_NU - CLO_DEGRES * clo


## Logique pure : rythme de la jauge du froid (part par heure) ; « chaud » = ressenti, effort compris.
static func rythme_froid(chaud: float, supportable: float) -> float:
	var manque := supportable - chaud
	if manque > 0.0:
		return manque / DEGRES_PAR_HEURE               # on se refroidit, d'autant plus vite qu'il manque de degrés
	return -(DEGRES_RECHAUFFE - manque) / HEURES_RECHAUFFE   # on se réchauffe, vite près d'un feu


## Logique pure : multiplicateur de la soif quand il fait trop chaud (1 sinon).
static func soif_chaleur(chaud: float, supportable: float) -> float:
	var trop := chaud - (supportable + CHAUD_ECART)
	return 1.0 if trop <= 0.0 else minf(1.0 + trop / CHAUD_DEGRES, CHAUD_MAX)


## Texte court pour la ligne du bas.
func texte() -> String:
	return "ressenti %d °C" % roundi(ressenti)


# Commande « ressenti ».
func _cmd_ressenti(_m: PackedStringArray) -> String:
	if detail.is_empty():
		_calculer()
	var morceaux_txt: Array[String] = ["%s %d °C" % ["eau" if bool(_joueur.get("nage")) else "air", roundi(float(detail["air"]))]]
	for nom: String in ["vent", "soleil", "feu"]:
		var v := float(detail[nom])
		if absf(v) >= 0.5:
			morceaux_txt.append("%s %+d" % [nom, roundi(v)])
	var effort: float = EFFORT_DEGRES.get(str(_joueur.get("allure")), 0.0)
	var rythme := float(_survie.get("rythme_froid"))
	return "Ressenti %d °C (%s)%s ; habits %s clo : supportable jusqu'à %d °C au repos ; effort %+d ; froid %s%d %%/h ; soif ×%s" % [
		roundi(ressenti), ", ".join(morceaux_txt), " ; à l'abri" if bool(_monde.get_node("Precipitations").get("abrite")) else "",
		("%.1f" % isolation(_joueur.get_node("Personnage").get("habits"))).replace(".", ","), roundi(confort), roundi(effort),
		"+" if rythme > 0.0 else "", roundi(rythme * 100.0), ("%.1f" % float(_survie.get("soif_chaleur"))).replace(".", ",")]
