# Camps et terroir (1.64.0, chantier « camps de base et nomadisme ») : l'idée de Thierry est un dilemme
# permanent, rester dans un camp devenu sûr et douillet ou repartir plus loin. Ce fichier pose les deux
# premiers ressorts.
# 1. Le TERROIR s'épuise (1.64.0) : chaque fois qu'on ramasse du bois mort, cueille des fruits ou fouille un
#    meuble, on pèse sur la case de terrain autour (400 m, ses 8 voisines comptent pour moitié). Plus on
#    prélève, moins on trouve (bois et fruits : quantité réduite, puis plus rien) et plus un meuble vidé met
#    de temps à se remplir. La pression retombe lentement en temps réel (même jeu fermé) : rester coûte de
#    plus en plus, partir à 1 km redonne du neuf.
# 2. Un CAMP est un lieu où l'on a dormi (E sous un toit) : il retient le nombre de nuits et la date.
# 3. (1.65.0) Le camp SE DÉGRADE : une usure de 0 (remis à neuf) à 1 (le lieu ne protège plus), en temps réel même
#    jeu fermé. Elle va vite par grand froid et sous la pluie, plus vite dans un abri de fortune (branchages) que
#    dans un bâtiment, lentement par temps doux. Un camp bien tenu est douillet : jusqu'à +BONUS_CHAUD degrés
#    ressentis sous son toit (jeu/chaleur.gd) ; usé, il laisse passer le courant d'air (jusqu'à −BONUS_CHAUD).
#    E (sous le toit du camp, à moins de ENTRETIEN_PORTEE du centre) l'entretient : ENTRETIEN_BRANCHES branches
#    de bois mort, ce qui ramène au terroir qui s'épuise : le bois proche se raréfie, l'entretien coûte.
# Les règles sont des fonctions pures ; l'état se garde dans la sauvegarde ([monde] camps).
extends Node

const GEO := preload("res://noyau/geo.gd")                # mètres ↔ latitude / longitude

## Ressources qui s'épuisent : « seuil » = pression qui les épuise tout à fait, « retour » = pression qui
## retombe par jour réel, « nom » pour les messages.
const RESSOURCES := {
	"bois": {"seuil": 18.0, "retour": 3.0, "nom": "de bois mort"},
	"vivres": {"seuil": 16.0, "retour": 4.0, "nom": "de quoi manger"},
	"fouilles": {"seuil": 6.0, "retour": 1.0, "nom": "de meubles à fouiller"},
}
## Côté d'une case de terrain (degrés de latitude, ≈ 400 m) et poids des 8 cases voisines.
const CASE := 0.0036
const POIDS_VOISINES := 0.5
## Plus long temps de remplissage d'un meuble : multiple du temps normal.
const FOUILLE_MULTIPLE_MAX := 6.0
## (1.65.0) Usure : par jour par temps doux (≥ 15 °C), part ajoutée par jour par grand froid (−10 °C et moins),
## part ajoutée par la pluie forte (4 mm/h et plus), multiples selon l'abri, usure par jour d'un camp loin du joueur.
const USURE_DOUX := 0.08
const USURE_FROID := 0.42
const USURE_PLUIE := 0.5
const USURE_ABRI_FORTUNE := 1.5
const USURE_BATIMENT := 0.4
const USURE_ABSENT := 0.1
## Distance (m) du joueur sous laquelle on connaît la météo d'un camp, et durée maximale (s) comptée d'un coup.
const METEO_RAYON := 5000.0
const USURE_DUREE_MAX := 30.0 * 86400.0
## Usure avant laquelle on n'entretient pas, usure retirée par un entretien, branches qu'il coûte, portée (m).
const ENTRETIEN_MIN := 0.2
const ENTRETIEN_GAIN := 0.5
const ENTRETIEN_BRANCHES := 2
const ENTRETIEN_PORTEE := 15.0
## Degrés ressentis en plus (camp neuf) ou en moins (camp usé), sous le toit du camp.
const BONUS_CHAUD := 4.0
## Distance (m) du centre d'un camp pour y être « chez soi » (bonus de chaleur).
const CHEZ_SOI := 40.0
## Distance (m) d'un abri de fortune pour qu'un camp soit de ce type.
const ABRI_PRES := 8.0
## Distance (m) du centre d'un camp sous laquelle une nuit compte une nuit compte pour ce camp, et temps (s) entre deux nuits comptées.
const RAYON_CAMP := 200.0
const ENTRE_NUITS := 6.0 * 3600.0

## Pression par case : « i:j » → {ressource → [pression, instant de la mesure (s)]}.
var terroir := {}
## Camps : [latitude, longitude, instant de la première nuit (s), instant de la dernière nuit (s), nombre de nuits,
## (1.65.0) usure 0 à 1, instant de la dernière mise à jour de l'usure (s), type : 1 abri de fortune, 0 bâtiment].
var camps: Array = []
## (1.65.0) Texte de l'indice à l'écran (« E : entretenir le camp », vide : rien à faire).
var indice := ""

var _monde: Node                                          # le nœud Monde
var _joueur: CharacterBody3D                              # le personnage
var _menage := 0.0                                        # secondes avant le prochain oubli des cases revenues à zéro
var _usure_attente := 0.0                                 # secondes avant la prochaine mise à jour de l'usure
var _alerte := {}                                         # camp (numéro) → dernier palier d'usure annoncé (0, 1 ou 2)


func _ready() -> void:
	_monde = get_parent()
	_joueur = _monde.get_node("Joueur")
	_monde.get_node("Interface/Console").ajouter("camp",
		"camp : camps (nuits dormies) et état du terrain autour de toi ; camp prelever <bois|vivres|fouilles> <n> : essai, pèse sur le terrain ici ; camp usure <0 à 1> : essai, usure du camp le plus proche ; camp oublier : tout remettre à neuf", _cmd_camp)


# ---------- logique pure ----------

## Case de terrain d'un lieu.
static func case_de(lat: float, lon: float) -> Vector2i:
	return Vector2i(floori(lat / CASE), floori(lon * cos(deg_to_rad(lat)) / CASE))


## Clé (texte) d'une case.
static func cle_case(c: Vector2i) -> String:
	return "%d:%d" % [c.x, c.y]


## Pression d'une mesure [pression, instant] à un instant, après retour (jamais négative ; instant reculé : inchangée).
static func valeur(mesure: Array, instant: float, retour: float) -> float:
	if mesure.is_empty():
		return 0.0
	var v: float = mesure[0]
	var t: float = mesure[1]
	if instant <= t:
		return v
	return maxf(0.0, v - retour * (instant - t) / 86400.0)


## Part de la ressource qui reste (1 : abondante, 0 : épuisée) pour une pression.
static func facteur(pression: float, seuil: float) -> float:
	return clampf(1.0 - pression / seuil, 0.0, 1.0)


## Quantité ramassée : la base réduite par le facteur, au moins 1 tant qu'il reste quelque chose.
static func quantite(base: int, f: float) -> int:
	if f <= 0.0:
		return 0
	return maxi(1, int(ceil(float(base) * f - 0.001)))


## Multiple du temps de remplissage d'un meuble (1 : normal) pour une pression de fouille.
static func multiple_fouille(pression: float) -> float:
	return minf(1.0 + 3.0 * pression / float(RESSOURCES["fouilles"]["seuil"]), FOUILLE_MULTIPLE_MAX)


## Mot qui dit l'état d'une ressource.
static func etat(f: float) -> String:
	if f > 0.66:
		return "abondant"
	if f > 0.33:
		return "se raréfie"
	if f > 0.0:
		return "rare"
	return "épuisé"


## (1.65.0) Usure par jour d'un camp : température et pluie du lieu (NAN : camp loin, météo inconnue), type d'abri.
static func usure_par_jour(temp: float, pluie: float, fortune: bool) -> float:
	var r := USURE_ABSENT
	if not is_nan(temp):
		var froid := clampf((15.0 - temp) / 25.0, 0.0, 1.0)
		r = USURE_DOUX + USURE_FROID * froid
		r *= 1.0 + USURE_PLUIE * clampf(pluie / 4.0, 0.0, 1.0)
	return r * (USURE_ABRI_FORTUNE if fortune else USURE_BATIMENT)


## (1.65.0) Degrés ressentis en plus (négatifs : courant d'air) sous le toit d'un camp d'usure donnée : +BONUS à 0, 0 à 0,5, −BONUS à 1.
static func bonus_chaleur(usure: float) -> float:
	return BONUS_CHAUD * (1.0 - 2.0 * clampf(usure, 0.0, 1.0))


## (1.65.0) Mot qui dit l'état d'un camp.
static func etat_camp(usure: float) -> String:
	if usure < 0.2:
		return "douillet"
	if usure < 0.5:
		return "correct"
	if usure < 0.8:
		return "se dégrade"
	return "ne protège plus"


# ---------- terroir ----------

## Pression d'une ressource autour d'un lieu (case + voisines à moitié), à un instant.
func pression(ressource: String, lat: float, lon: float, instant: float) -> float:
	var retour: float = RESSOURCES[ressource]["retour"]
	var c := case_de(lat, lon)
	var total := 0.0
	for di in range(-1, 2):
		for dj in range(-1, 2):
			var mesures: Variant = terroir.get(cle_case(Vector2i(c.x + di, c.y + dj)), null)
			if mesures is Dictionary and (mesures as Dictionary).has(ressource):
				var p := valeur((mesures as Dictionary)[ressource], instant, retour)
				total += p if (di == 0 and dj == 0) else p * POIDS_VOISINES
	return total


## Part restante d'une ressource à cette position du monde (mètres).
func facteur_ici(ressource: String, pos: Vector3) -> float:
	var ll := GEO.lat_lon(pos.x, pos.z)
	return facteur(pression(ressource, ll.x, ll.y, _maintenant()), float(RESSOURCES[ressource]["seuil"]))


## Multiple du temps de remplissage d'un meuble fouillé à cette position.
func multiple_fouille_ici(pos: Vector3) -> float:
	var ll := GEO.lat_lon(pos.x, pos.z)
	return multiple_fouille(pression("fouilles", ll.x, ll.y, _maintenant()))


## Pèse « n » sur le terrain à cette position (on vient de prélever).
func prelever(ressource: String, pos: Vector3, n: float) -> void:
	var ll := GEO.lat_lon(pos.x, pos.z)
	var instant := _maintenant()
	var cle := cle_case(case_de(ll.x, ll.y))
	if not terroir.has(cle):
		terroir[cle] = {}
	var mesures: Dictionary = terroir[cle]
	var retour: float = RESSOURCES[ressource]["retour"]
	var avant := valeur(mesures.get(ressource, []), instant, retour)
	mesures[ressource] = [avant + n, instant]


## Phrase qui dit l'état d'une ressource ici, pour un message (vide : abondante).
func rarete_texte(ressource: String, pos: Vector3) -> String:
	var f := facteur_ici(ressource, pos)
	if f > 0.66:
		return ""
	return "Il n'y a plus %s par ici." % RESSOURCES[ressource]["nom"] if f <= 0.0 else "Il y a de moins en moins %s par ici." % RESSOURCES[ressource]["nom"]


# ---------- camps ----------

## Le personnage dort ici : retrouve le camp (ou en fonde un) et compte la nuit. Rend l'indice du camp.
func nuit(pos: Vector3) -> int:
	var ll := GEO.lat_lon(pos.x, pos.z)
	var instant := _maintenant()
	var k := camp_proche(pos, RAYON_CAMP)
	if k < 0:
		camps.append([ll.x, ll.y, instant, instant, 1, 0.0, instant, 1 if _abri_de_fortune_pres(pos) else 0])
		_monde.avertir("Tu fondes un camp ici (camp %d)." % camps.size(), 4.0)
		return camps.size() - 1
	var c: Array = camps[k]
	if instant - float(c[3]) >= ENTRE_NUITS or instant < float(c[3]):
		c[4] = int(c[4]) + 1
		c[3] = instant
	return k


# Vrai s'il y a un abri de fortune (jeu/abris.gd) tout près de cette position.
func _abri_de_fortune_pres(pos: Vector3) -> bool:
	var abris := _monde.get_node_or_null("Abris")
	if abris == null:
		return false
	for a: Array in abris.get("abris"):
		var q := GEO.xz(float(a[0]), float(a[1]))
		if Vector2(q.x - pos.x, q.y - pos.z).length() < ABRI_PRES:
			return true
	return false


## (1.65.0) Usure du camp k (0 à 1).
func usure_de(k: int) -> float:
	return float((camps[k] as Array)[5])


## (1.65.0) Chaleur en plus ou en moins (°C ressentis) quand on est chez soi sous un toit (0 sinon).
func bonus_chaud_ici(pos: Vector3, abrite: bool) -> float:
	if not abrite:
		return 0.0
	var k := camp_proche(pos, CHEZ_SOI)
	return 0.0 if k < 0 else bonus_chaleur(usure_de(k))


## (1.65.0) Entretient le camp le plus proche : branches du sac contre de l'usure. Rend le message.
func entretenir() -> String:
	var k := camp_proche(_joueur.global_position, ENTRETIEN_PORTEE)
	if k < 0:
		return "Il n'y a pas de camp ici."
	var c: Array = camps[k]
	if float(c[5]) < ENTRETIEN_MIN:
		return "Le camp est en bon état."
	if not bool(_monde.get_node("Sac").retirer("branche", ENTRETIEN_BRANCHES)):
		return "Il faut %d branches de bois mort pour entretenir le camp." % ENTRETIEN_BRANCHES
	c[5] = maxf(0.0, float(c[5]) - ENTRETIEN_GAIN)
	_alerte[k] = 0 if float(c[5]) < 0.5 else 1
	return "Tu rafistoles le camp (%s)." % etat_camp(float(c[5]))


# Met à jour l'usure de tous les camps (temps réel écoulé depuis la dernière fois, même jeu fermé).
func _user(instant: float) -> void:
	var meteo := _monde.get_node("Meteo")
	for k in camps.size():
		var c: Array = camps[k]
		var dt := minf(instant - float(c[6]), USURE_DUREE_MAX)
		if dt <= 0.0:
			c[6] = instant
			continue
		var q := GEO.xz(float(c[0]), float(c[1]))
		var loin := Vector2(q.x - _joueur.global_position.x, q.y - _joueur.global_position.z).length() > METEO_RAYON
		var temp := NAN if loin else float(meteo.get("temperature"))
		var pluie := 0.0 if loin else float(meteo.get("pluie"))
		c[5] = minf(1.0, float(c[5]) + usure_par_jour(temp, pluie, int(c[7]) == 1) * dt / 86400.0)
		c[6] = instant
		var palier := 2 if float(c[5]) >= 0.8 else (1 if float(c[5]) >= 0.5 else 0)
		if palier > int(_alerte.get(k, 0)) and not loin:
			_monde.avertir("Le camp %d %s." % [k + 1, "ne protège presque plus (E : l'entretenir)" if palier == 2 else "se dégrade (E : l'entretenir)"], 5.0)
		_alerte[k] = palier


## Numéro du camp le plus proche à moins de « rayon » mètres (-1 : aucun).
func camp_proche(pos: Vector3, rayon: float) -> int:
	var meilleur := rayon
	var k := -1
	for i in camps.size():
		var c: Array = camps[i]
		var q := GEO.xz(float(c[0]), float(c[1]))
		var d := Vector2(q.x - pos.x, q.y - pos.z).length()
		if d < meilleur:
			meilleur = d
			k = i
	return k


func _process(delta: float) -> void:
	_usure_attente -= delta
	if _usure_attente <= 0.0:
		_usure_attente = 2.0
		_user(_maintenant())
		_chercher_entretien()
	_menage -= delta
	if _menage > 0.0:
		return
	_menage = 60.0                                        # une fois par minute : oublie les cases revenues à zéro
	var instant := _maintenant()
	for cle: String in terroir.keys():
		var mesures: Dictionary = terroir[cle]
		for r: String in mesures.keys():
			if valeur(mesures[r], instant, float(RESSOURCES[r]["retour"])) <= 0.0 and instant > float((mesures[r] as Array)[1]):
				mesures.erase(r)
		if mesures.is_empty():
			terroir.erase(cle)


# (1.65.0) Prépare l'indice « E : entretenir le camp » (sous un toit, près du centre d'un camp usé, avec les branches).
func _chercher_entretien() -> void:
	indice = ""
	if _joueur.gele or _joueur.vol or _joueur.nage or not _joueur.commandes_actives or bool(_monde.get_node("Sommeil").get("couche")):
		return
	if not bool(_monde.get_node("Precipitations").get("abrite")):
		return
	var k := camp_proche(_joueur.global_position, ENTRETIEN_PORTEE)
	if k < 0 or usure_de(k) < ENTRETIEN_MIN:
		return
	var contenu: Dictionary = _monde.get_node("Sac").get("contenu")
	if int(contenu.get("branche", 0)) >= ENTRETIEN_BRANCHES:
		indice = "E : entretenir le camp (%d branches, %s)" % [ENTRETIEN_BRANCHES, etat_camp(usure_de(k))]


func _unhandled_input(event: InputEvent) -> void:
	if not indice.begins_with("E :") or not event.is_action_pressed("activer") or event.is_echo() or not _joueur.commandes_actives:
		return
	_monde.avertir(entretenir(), 3.0)
	indice = ""
	_usure_attente = 0.0
	get_viewport().set_input_as_handled()


# ---------- sauvegarde ----------

## Ce qu'on garde dans la sauvegarde ([monde] camps).
func pour_sauvegarde() -> Dictionary:
	return {"terroir": terroir.duplicate(true), "camps": camps.duplicate(true)}


## Relit la sauvegarde (valeurs retapées : un fichier abîmé ne casse pas le jeu).
func reprendre(d: Dictionary) -> void:
	terroir = {}
	camps = []
	var t: Variant = d.get("terroir", {})
	if t is Dictionary:
		for cle: Variant in t:
			var mesures: Variant = (t as Dictionary)[cle]
			if not mesures is Dictionary:
				continue
			var propres := {}
			for r: Variant in mesures:
				var m: Variant = (mesures as Dictionary)[r]
				if RESSOURCES.has(str(r)) and m is Array and (m as Array).size() >= 2:
					propres[str(r)] = [float((m as Array)[0]), float((m as Array)[1])]
			if not propres.is_empty():
				terroir[str(cle)] = propres
	var c: Variant = d.get("camps", [])
	if c is Array:
		for e: Variant in c:
			if e is Array and (e as Array).size() >= 5:
				var a := e as Array
				camps.append([float(a[0]), float(a[1]), float(a[2]), float(a[3]), int(a[4]),
					clampf(float(a[5]), 0.0, 1.0) if a.size() > 5 else 0.0, float(a[6]) if a.size() > 6 else float(a[3]), int(a[7]) if a.size() > 7 else 1])


# Instant du jeu (s, UTC).
func _maintenant() -> float:
	return float(_monde.get_node("Temps").maintenant())


# Durée en jours et heures, pour la commande.
static func _depuis(s: float) -> String:
	var h := int(s / 3600.0)
	return "%d j %d h" % [h / 24, h % 24] if h >= 24 else "%d h" % h


# Commande « camp ».
func _cmd_camp(m: PackedStringArray) -> String:
	if m.size() == 1 and m[0] == "oublier":
		terroir.clear()
		camps.clear()
		return "Terrain remis à neuf, camps oubliés."
	var pos := _joueur.global_position
	if m.size() == 2 and m[0] == "usure" and m[1].is_valid_float():   # essai : fixe l'usure du camp le plus proche
		var k := camp_proche(pos, 1.0e9)
		if k < 0:
			return "Aucun camp : dors d'abord sous un toit."
		(camps[k] as Array)[5] = clampf(float(m[1]), 0.0, 1.0)
		_alerte[k] = 0
	if m.size() == 3 and m[0] == "prelever":
		if not RESSOURCES.has(m[1]) or not m[2].is_valid_float():
			return "camp prelever <bois|vivres|fouilles> <n>"
		prelever(m[1], pos, float(m[2]))
	var instant := _maintenant()
	var ll := GEO.lat_lon(pos.x, pos.z)
	var lignes: Array[String] = ["Terrain autour de toi (case de 400 m, voisines à moitié) :"]
	for r: String in RESSOURCES:
		var seuil: float = RESSOURCES[r]["seuil"]
		var p := pression(r, ll.x, ll.y, instant)
		var f := facteur(p, seuil)
		var extra := "" if r != "fouilles" else ", un meuble vidé se remplit en ×%.1f" % multiple_fouille(p)
		lignes.append("  %s : %s (pression %.1f / %.0f, revient de %.0f par jour%s)" % [r, etat(f), p, seuil, float(RESSOURCES[r]["retour"]), extra])
	if camps.is_empty():
		lignes.append("Aucun camp : dors sous un toit (E) pour en fonder un.")
	for i in camps.size():
		var c: Array = camps[i]
		var q := GEO.xz(float(c[0]), float(c[1]))
		var d := Vector2(q.x - pos.x, q.y - pos.z).length()
		lignes.append("Camp %d (%s) : %d nuit(s), fondé il y a %s, à %s ; état %s (usure %d %%, %+.1f °C sous son toit)." % [i + 1,
			"abri de fortune" if int(c[7]) == 1 else "bâtiment", int(c[4]), _depuis(instant - float(c[2])),
			"%d m" % int(d) if d < 1000.0 else "%.1f km" % (d / 1000.0), etat_camp(float(c[5])), roundi(float(c[5]) * 100.0), bonus_chaleur(float(c[5]))])
	return "\n".join(lignes)
