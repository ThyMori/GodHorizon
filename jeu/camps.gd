# Camps et terroir (1.64.0, chantier « camps de base et nomadisme ») : l'idée de Thierry est un dilemme
# permanent, rester dans un camp devenu sûr et douillet ou repartir plus loin. Ce fichier pose les deux
# premiers ressorts.
# 1. Le TERROIR s'épuise (1.64.0) : chaque fois qu'on ramasse du bois mort, cueille des fruits ou fouille un
#    meuble, on pèse sur la case de terrain autour (400 m, ses 8 voisines comptent pour moitié). Plus on
#    prélève, moins on trouve (bois et fruits : quantité réduite, puis plus rien) et plus un meuble vidé met
#    de temps à se remplir. La pression retombe lentement en temps réel (même jeu fermé) : rester coûte de
#    plus en plus, partir à 1 km redonne du neuf.
# 2. Un CAMP est un lieu où l'on a dormi (E sous un toit) : il retient le nombre de nuits et la date.
#    (1.65.0) il se dégrade, voir plus bas.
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
## Distance (m) au centre d'un camp sous laquelle une nuit compte pour ce camp, et temps (s) entre deux nuits comptées.
const RAYON_CAMP := 200.0
const ENTRE_NUITS := 6.0 * 3600.0

## Pression par case : « i:j » → {ressource → [pression, instant de la mesure (s)]}.
var terroir := {}
## Camps : [latitude, longitude, instant de la première nuit (s), instant de la dernière nuit (s), nombre de nuits].
var camps: Array = []

var _monde: Node                                          # le nœud Monde
var _joueur: CharacterBody3D                              # le personnage
var _menage := 0.0                                        # secondes avant le prochain oubli des cases revenues à zéro


func _ready() -> void:
	_monde = get_parent()
	_joueur = _monde.get_node("Joueur")
	_monde.get_node("Interface/Console").ajouter("camp",
		"camp : camps (nuits dormies) et état du terrain autour de toi ; camp prelever <bois|vivres|fouilles> <n> : essai, pèse sur le terrain ici ; camp oublier : tout remettre à neuf", _cmd_camp)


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
		camps.append([ll.x, ll.y, instant, instant, 1])
		_monde.avertir("Tu fondes un camp ici (camp %d)." % camps.size(), 4.0)
		return camps.size() - 1
	var c: Array = camps[k]
	if instant - float(c[3]) >= ENTRE_NUITS or instant < float(c[3]):
		c[4] = int(c[4]) + 1
		c[3] = instant
	return k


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
				camps.append([float((e as Array)[0]), float((e as Array)[1]), float((e as Array)[2]), float((e as Array)[3]), int((e as Array)[4])])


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
		lignes.append("Camp %d : %d nuit(s), fondé il y a %s, à %s." % [i + 1, int(c[4]), _depuis(instant - float(c[2])),
			"%d m" % int(d) if d < 1000.0 else "%.1f km" % (d / 1000.0)])
	return "\n".join(lignes)
