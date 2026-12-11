# (1.53.0) Santé et mort (choix de Thierry : « santé et mort », pour toutes les jauges).
# La santé (1 = pleine, 0 = mort) baisse quand une jauge (faim, soif, fatigue, froid) est à bout,
# d'autant plus vite que plusieurs le sont ; elle remonte doucement quand aucune n'est forte,
# deux fois plus vite en dormant. À zéro : tu meurs et tu reviens au dernier refuge (dernier endroit
# à l'abri sous un toit ou près d'un feu allumé ; la base au tout début), la santé à moitié, les
# jauges à bout ramenées juste au-dessus de « se fait sentir ». Le sac reste là où l'on est mort
# (choix de Thierry, jeu/sacs_perdus.gd) ; les habits portés restent sur le dos.
# Comme les jauges, rien ne bouge quand le jeu est fermé. Les règles sont des fonctions pures.
extends Node

const GEO := preload("res://noyau/geo.gd")             # mètres ↔ latitude / longitude
const SURVIE := preload("res://jeu/survie.gd")         # seuils des jauges

## Heures pour perdre toute la santé quand cette jauge est à bout (elles s'additionnent).
const HEURES_MORT := {"froid": 2.0, "soif": 6.0, "faim": 12.0, "fatigue": 12.0}
## Heures pour regagner toute la santé quand aucune jauge n'est forte (deux fois moins en dormant).
const HEURES_SOIN := 12.0
## Santé et jauges après une mort.
const SANTE_APRES := 0.5
const JAUGE_APRES := 0.55
## Seuils de la santé pour les messages (vers le bas).
const SEUILS_SANTE: Array[float] = [0.5, 0.25]
const MESSAGES_SANTE: Array[String] = ["Ta santé baisse : occupe-toi de toi.", "Ta santé est au plus bas : tu vas mourir."]
## Causes de la mort, selon la jauge qui a pesé le plus.
const CAUSES := {"froid": "de froid", "soif": "de soif", "faim": "de faim", "fatigue": "d'épuisement", "rodeur": "sous les coups d'une créature de la nuit",
	"brulure": "brûlé dans un feu", "plaie": "d'une plaie infectée", "rhume": "d'une maladie", "ventre": "d'une eau souillée"}   # (1.78.0)
## Distance (m) au-delà de laquelle le retour au refuge passe par une téléportation (monde refait).
const LOIN := 1500.0
## (1.70.0) Secondes après un coup reçu pendant lesquelles la santé ne remonte pas.
const REPIT_SOIN := 30.0
## Secondes entre deux relevés du refuge.
const PERIODE_REFUGE := 2.0

## Santé, de 0 (mort) à 1 (pleine).
var sante := 1.0
## Altitude du refuge quand il n'est pas encore connu (la base au tout début : posé au sol).
const INCONNUE := -9999.0
## Dernier refuge : latitude, longitude, altitude (m).
var refuge := Vector3(GEO.BASE.x, GEO.BASE.y, INCONNUE)
## Nombre de morts (pour info, commande « sante »).
var morts := 0
## Instant (s, horloge de l'appareil) du dernier coup reçu d'un agresseur ; la santé ne remonte pas juste après.
var _dernier_coup := -999.0
var _causee_par := ""                                  # agresseur du dernier coup (cause de la mort si récent)

var _monde: Node                                       # le nœud Monde
var _joueur: CharacterBody3D                           # le personnage
var _survie: Node                                      # jauges (jeu/survie.gd)
var _temps: Node                                       # horloge du jeu
var _niveau := 0                                       # dernier seuil de santé passé (messages)
var _attente := 0.0                                    # secondes avant le prochain relevé du refuge


func _ready() -> void:
	_monde = get_parent()
	_joueur = _monde.get_node("Joueur")
	_survie = _monde.get_node("Survie")
	_temps = _monde.get_node("Temps")
	_monde.get_node("Interface/Console").ajouter("sante",
		"sante : santé, ce qui la fait baisser, refuge ; sante <0-100> : régler ; sante refuge : le refuge est ici ; sante mourir : essai de la mort", _cmd_sante)


func _process(delta: float) -> void:
	if _joueur.gele:
		return                                         # rien pendant le chargement
	_attente -= delta
	if _attente <= 0.0:
		_attente = PERIODE_REFUGE
		_noter_refuge()
	if not bool(_survie.get("actif")):
		return                                         # jauges figées (commande « survie non »)
	var heures := delta * float(_temps.vitesse) * float(_survie.get("vitesse")) / 3600.0
	var v := variation(_survie.get("valeurs"), _joueur.allure == "sommeil")
	var soins := _monde.get_node_or_null("Soins")      # (1.78.0) maux : plaie, brûlure, rhume
	if soins != null:
		if v > 0.0 and bool(soins.call("bloque")):
			v = 0.0                                    # un mal un peu fort : la santé ne remonte pas
		v -= float(soins.call("perte"))                # et il ronge la santé
	if v > 0.0 and _secondes() - _dernier_coup < REPIT_SOIN:
		v = 0.0                                        # blessé à l'instant : pas de soin tout de suite
	sante = clampf(sante + v * heures, 0.0, 1.0)
	_prevenir()
	if sante <= 0.0:
		mourir()


## (1.70.0) Un coup d'un agresseur (jeu/rodeurs.gd) : la santé baisse de « montant » (part de 1) ; à zéro, mort.
func blesser(montant: float, agresseur: String) -> void:
	sante = clampf(sante - montant, 0.0, 1.0)
	_dernier_coup = _secondes()
	_causee_par = agresseur
	var soins := _monde.get_node_or_null("Soins")
	if soins != null and agresseur != "brulure":
		soins.call("ouvrir_plaie", maxf(0.25, montant * 4.0))   # (1.78.0) un coup ouvre une plaie (à soigner)
	_prevenir()
	if sante <= 0.0:
		mourir()


# Secondes de l'horloge de l'appareil (pour le répit après un coup).
static func _secondes() -> float:
	return float(Time.get_ticks_msec()) / 1000.0


## Logique pure : variation de la santé par heure d'après les jauges (négative si une jauge est à bout).
static func variation(v: Dictionary, dort: bool) -> float:
	var perte := 0.0
	for b: String in HEURES_MORT.keys():
		if SURVIE.niveau(float(v.get(b, 0.0))) >= 3:
			perte += 1.0 / float(HEURES_MORT[b])       # chaque jauge à bout ronge la santé
	if perte > 0.0:
		return -perte
	for b: String in HEURES_MORT.keys():
		if SURVIE.niveau(float(v.get(b, 0.0))) >= 2:
			return 0.0                                 # une jauge forte : la santé ne remonte pas
	return (2.0 if dort else 1.0) / HEURES_SOIN


## Logique pure : la jauge qui ronge le plus la santé (cause de la mort), ou "" s'il n'y en a pas.
static func cause(v: Dictionary) -> String:
	var meilleure := ""
	var vitesse := 0.0
	for b: String in HEURES_MORT.keys():
		if SURVIE.niveau(float(v.get(b, 0.0))) >= 3 and 1.0 / float(HEURES_MORT[b]) > vitesse:
			meilleure = b
			vitesse = 1.0 / float(HEURES_MORT[b])
	return meilleure


# Retient l'endroit si l'on y est à l'abri sous un toit ou près d'un feu allumé (posé au sol, pas dans l'eau).
func _noter_refuge() -> void:
	if _joueur.vol or _joueur.nage or not _joueur.is_on_floor():
		return
	var abri := bool(_monde.get_node("Precipitations").get("abrite"))
	var feux := _monde.get_node_or_null("Feux")
	var feu := feux != null and float(feux.call("distance_feu", _joueur.global_position)) < 4.0
	if abri or feu:
		var p := _joueur.global_position
		var ll := GEO.lat_lon(p.x, p.z)
		refuge = Vector3(ll.x, ll.y, p.y)


# Message quand la santé passe un seuil vers le bas.
func _prevenir() -> void:
	var n := 0
	for s: float in SEUILS_SANTE:
		if sante <= s:
			n += 1
	if n > _niveau:
		_monde.avertir(MESSAGES_SANTE[n - 1], 5.0)
	_niveau = n


## Mort : retour au refuge, santé à moitié, jauges à bout ramenées un peu au-dessus de « se fait sentir ».
func mourir() -> void:
	var valeurs: Dictionary = _survie.get("valeurs")
	var c := _causee_par if (_causee_par != "" and _secondes() - _dernier_coup < 5.0) else cause(valeurs)
	var soins := _monde.get_node_or_null("Soins")
	if c == "" and soins != null:
		c = str(soins.call("cause"))                   # (1.78.0) mort des suites d'un mal
	if soins != null:
		soins.call("apres_mort")                       # on repart sans mal
	_causee_par = ""
	var neuves := {}
	for b: String in SURVIE.BESOINS:
		neuves[b] = minf(float(valeurs.get(b, 0.0)), JAUGE_APRES)
	_survie.call("reprendre", neuves)
	sante = SANTE_APRES
	_niveau = 0
	morts += 1
	var sommeil := _monde.get_node_or_null("Sommeil")
	if sommeil != null and bool(sommeil.get("couche")):
		sommeil.call("lever")                          # on ne se réveille pas couché ailleurs
	var perdus := _monde.get_node_or_null("SacsPerdus")
	if perdus != null:
		perdus.call("laisser")                         # le sac reste là, avec un repère « Mon sac »
	var rodeurs := _monde.get_node_or_null("Rodeurs")
	if rodeurs != null:
		rodeurs.call("apres_mort")                      # les créatures proches disparaissent, un peu de répit
	_ramener()
	_monde.avertir("Tu es mort%s. Tu reviens à ton dernier refuge ; ton sac est resté là-bas (repère « Mon sac »)." % ("" if c == "" else " " + str(CAUSES[c])), 8.0)


# Ramène le personnage au refuge : tout près, on le pose ; loin, on s'y téléporte (le monde est refait).
func _ramener() -> void:
	var ici := GEO.xz(refuge.x, refuge.y)
	var p := _joueur.global_position
	_joueur.velocity = Vector3.ZERO
	if refuge.z == INCONNUE or Vector2(ici.x - p.x, ici.y - p.z).length() > LOIN:
		_monde.call("teleporter", refuge.x, refuge.y)  # le joueur est posé au sol du refuge
		return
	_joueur.global_position = Vector3(ici.x, refuge.z + 0.3, ici.y)


## (1.78.0) Rend de la santé (remède) : part de 1.
func soigner(montant: float) -> void:
	sante = clampf(sante + montant, 0.0, 1.0)


## Valeurs à sauvegarder (persistance/sauvegarde.gd).
func pour_sauvegarde() -> Dictionary:
	return {"sante": sante, "refuge": refuge, "morts": morts}


## Valeurs relues à la sauvegarde.
func reprendre(d: Dictionary) -> void:
	sante = clampf(float(d.get("sante", 1.0)), 0.0, 1.0)
	var r: Variant = d.get("refuge", refuge)
	if r is Vector3:
		refuge = r
	morts = int(d.get("morts", 0))
	_niveau = 0
	for s: float in SEUILS_SANTE:
		if sante <= s:
			_niveau += 1                               # pas de message redonné au lancement


## Texte de l'état, pour la console.
func texte() -> String:
	var v := variation(_survie.get("valeurs"), _joueur.allure == "sommeil")
	var c := cause(_survie.get("valeurs"))
	return "Santé %d %% (%s%d %%/h%s) ; refuge %s%s ; morts : %d" % [roundi(sante * 100.0), "+" if v > 0.0 else "",
		roundi(v * 100.0), "" if c == "" else ", surtout " + str(SURVIE.NOMS[c]).to_lower(),
		GEO.texte(Vector2(refuge.x, refuge.y)), " (base, jamais à l'abri)" if refuge.z == INCONNUE else "", morts]


# Commande « sante ».
func _cmd_sante(m: PackedStringArray) -> String:
	if m.size() == 1 and m[0] == "mourir":
		mourir()
		return "Mort pour essai."
	if m.size() == 1 and m[0] == "refuge":
		var p := _joueur.global_position
		var ll := GEO.lat_lon(p.x, p.z)
		refuge = Vector3(ll.x, ll.y, p.y)
	elif m.size() == 1 and m[0].is_valid_float():
		sante = clampf(m[0].replace(",", ".").to_float() / 100.0, 0.0, 1.0)
		_niveau = 0
	return texte()
