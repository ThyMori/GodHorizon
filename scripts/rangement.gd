# Un rangement de l'inventaire : soit une grille (le sac : chaque objet occupe sa place, comme
# des pièces de Tetris), soit un emplacement (tête, torse… ou une case de la ceinture) qui
# reçoit UN objet ou une pile, quelle que soit sa taille. Logique pure : ni écran ni réseau.
#
# Une « pile » est un dictionnaire :
#   id (catalogue objets.gd), qte (nombre d'objets), x, y (case en haut à gauche),
#   tourne (vrai = couché d'un quart de tour), etat (1 neuf → 0 hors d'usage),
#   contenu (litres dans un contenant).
extends RefCounted

const OBJETS := preload("res://scripts/objets.gd")   # catalogue des objets

## Nom affiché (« Sac à dos », « Tête », « 1 »…).
var nom := ""
## Taille de la grille en cases (1 × 1 pour un emplacement).
var largeur := 1
var hauteur := 1
## Vrai : emplacement à un seul objet (équipement, ceinture). Faux : grille.
var emplacement := false
## Genres acceptés (vide = tous). Ex. ["tete"] pour l'emplacement de la tête.
var genres: Array[String] = []
## Vrai : seulement les objets qui vont à la ceinture.
var ceinture := false
## Vrai : on ne peut rien en sortir (le sac porté sur le dos, tant qu'il n'y a qu'un sac).
var fixe := false
## Les piles rangées ici.
var piles: Array[Dictionary] = []


func _init(n: String = "", l: int = 1, h: int = 1, est_emplacement := false) -> void:
	nom = n
	largeur = l
	hauteur = h
	emplacement = est_emplacement


## Nouvelle pile (pas encore rangée).
static func nouvelle_pile(id: String, qte := 1, etat := 1.0, contenu := 0.0) -> Dictionary:
	return {"id": id, "qte": qte, "x": 0, "y": 0, "tourne": false, "etat": etat, "contenu": contenu}


## Place occupée par la pile, en cases.
static func taille_pile(p: Dictionary) -> Vector2i:
	var id: String = p["id"]
	var tourne: bool = p["tourne"]
	return OBJETS.taille(id, tourne)


## Vrai si ce rangement accepte cet objet (genre, ceinture).
func accepte(id: String) -> bool:
	var f := OBJETS.fiche(id)
	if ceinture:
		var va: bool = f["ceinture"]
		if not va:
			return false
	if genres.is_empty():
		return true
	var g: String = f["genre"]
	return g in genres


## Pile qui couvre la case (x, y), ou {} s'il n'y en a pas.
func pile_en(x: int, y: int) -> Dictionary:
	for p in piles:
		if emplacement:
			return p                                         # un emplacement n'a qu'une pile
		var t := taille_pile(p)
		var px: int = p["x"]
		var py: int = p["y"]
		if x >= px and x < px + t.x and y >= py and y < py + t.y:
			return p
	return {}


## Vrai si la pile p peut être posée en (x, y), tournée ou non. « ignorer » : pile qui ne compte
## pas comme obstacle (celle qu'on est en train de déplacer).
func peut_poser(p: Dictionary, x: int, y: int, tourne: bool, ignorer: Dictionary = {}) -> bool:
	var id: String = p["id"]
	if not accepte(id):
		return false
	if emplacement:                                          # emplacement : il doit être libre
		for q in piles:
			if not is_same(q, ignorer):
				return false
		return true
	var t := OBJETS.taille(id, tourne)
	if x < 0 or y < 0 or x + t.x > largeur or y + t.y > hauteur:
		return false                                         # déborde de la grille
	for q in piles:
		if is_same(q, ignorer):
			continue
		var tq := taille_pile(q)
		var qx: int = q["x"]
		var qy: int = q["y"]
		if x < qx + tq.x and qx < x + t.x and y < qy + tq.y and qy < y + t.y:
			return false                                     # chevauche une autre pile
	return true


## Range la pile en (x, y) si la place est libre. Renvoie vrai si c'est fait.
func poser(p: Dictionary, x: int, y: int, tourne: bool) -> bool:
	if not peut_poser(p, x, y, tourne, p):
		return false
	p["x"] = 0 if emplacement else x
	p["y"] = 0 if emplacement else y
	p["tourne"] = false if emplacement else tourne
	if not piles.has(p):
		piles.append(p)
	return true


## Sort la pile de ce rangement.
func retirer(p: Dictionary) -> void:
	piles.erase(p)


## Première place libre pour la pile (de haut en bas, puis de gauche à droite ; essaie aussi
## couché). Renvoie (x, y, 1 si tourné sinon 0), ou (-1, -1, 0) si rien ne tient.
func trouver_place(p: Dictionary) -> Vector3i:
	if emplacement:
		return Vector3i(0, 0, 0) if peut_poser(p, 0, 0, false, p) else Vector3i(-1, -1, 0)
	for tourne: bool in [false, true]:
		for y in hauteur:
			for x in largeur:
				if peut_poser(p, x, y, tourne, p):
					return Vector3i(x, y, 1 if tourne else 0)
	return Vector3i(-1, -1, 0)


## Range la pile à la première place libre, après avoir rempli les piles identiques déjà là.
## Renvoie le nombre d'objets qui n'ont pas trouvé de place (0 = tout est rangé).
func ranger(p: Dictionary) -> int:
	var id: String = p["id"]
	if not accepte(id):
		var tout: int = p["qte"]
		return tout
	completer_piles(p)                                       # d'abord dans les piles du même objet
	var reste: int = p["qte"]
	if reste <= 0:
		return 0
	var place := trouver_place(p)
	if place.x < 0:
		return reste                                         # plus de place
	poser(p, place.x, place.y, place.z == 1)
	return 0


## Verse la pile p dans les piles identiques déjà rangées, tant qu'il y a de la place.
func completer_piles(p: Dictionary) -> void:
	var id: String = p["id"]
	var maxi := OBJETS.pile_max(id)
	if maxi <= 1:
		return                                               # objet qui ne s'empile pas
	for q in piles:
		var qid: String = q["id"]
		if is_same(q, p) or qid != id:
			continue
		var qq: int = q["qte"]
		var pq: int = p["qte"]
		var verse := mini(maxi - qq, pq)
		if verse > 0:
			q["qte"] = qq + verse
			p["qte"] = pq - verse


## Poids de tout ce qui est rangé ici (kg), contenu des gourdes compris (1 L d'eau = 1 kg).
func poids() -> float:
	var total := 0.0
	for p in piles:
		total += poids_pile(p)
	return total


## Poids d'une pile (kg).
static func poids_pile(p: Dictionary) -> float:
	var id: String = p["id"]
	var f := OBJETS.fiche(id)
	var unite: float = f["poids"]
	var qte: int = p["qte"]
	var contenu: float = p["contenu"]
	return unite * qte + contenu


## Copie des piles pour la sauvegarde.
func exporter() -> Array:
	var copie := []
	for p in piles:
		copie.append(p.duplicate())
	return copie


## Reprend les piles d'une sauvegarde ; celles qui ne tiennent plus sont rangées ailleurs si possible.
## Renvoie les piles qui n'ont pas trouvé de place.
func importer(liste: Array) -> Array[Dictionary]:
	piles.clear()
	var refusees: Array[Dictionary] = []
	for brut in liste:
		if not (brut is Dictionary):
			continue
		var p: Dictionary = nouvelle_pile("")
		p.merge(brut, true)                                  # champs sauvegardés, champs manquants par défaut
		var x: int = p["x"]
		var y: int = p["y"]
		var tourne: bool = p["tourne"]
		if not poser(p, x, y, tourne) and ranger(p) > 0:
			refusees.append(p)
	return refusees
