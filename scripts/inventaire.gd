# Ce que porte le joueur : équipement (6 emplacements), sac à dos (grille), ceinture (5 objets
# à portée de main, touches 1 à 5). Utiliser, jeter, partager une pile, ranger vite (Maj + clic).
# Gardé dans user://inventaire.cfg à chaque changement. L'écran est dans ecran_inventaire.gd.
extends Node

const OBJETS := preload("res://scripts/objets.gd")       # catalogue des objets
const RANGEMENT := preload("res://scripts/rangement.gd") # grille ou emplacement
const CHARTE := preload("res://scripts/charte.gd")       # écriture des nombres
const FICHIER := "user://inventaire.cfg"                 # sauvegarde de l'inventaire

## Charge portée sans gêne (kg). Au-delà, l'écran l'affiche en rouille (la lenteur viendra avec la survie).
const CHARGE_MAX := 25.0
## Ordre et nom des emplacements d'équipement.
const EQUIPEMENT := [["tete", "Tête"], ["torse", "Torse"], ["jambes", "Jambes"], ["pieds", "Pieds"], ["dos", "Dos"], ["mains", "Mains"]]

## Envoyé à chaque changement (l'écran se redessine).
signal change
## Envoyé avec un court message à afficher (« Tu manges une pomme. »).
signal annonce(texte: String)

var sac = RANGEMENT.new("Sac à dos", 8, 6)               # grille du sac
var equipement := {}                                    # « tete » → rangement à un emplacement
var ceinture: Array = []                                # 5 rangements à un emplacement

@onready var _monde: Node = get_parent().get_parent()   # interface → monde


func _ready() -> void:
	for e: Array in EQUIPEMENT:
		var r = RANGEMENT.new(e[1], 1, 1, true)
		var cle: String = e[0]
		if cle == "mains":
			r.genres.assign(["outil"])                   # en main : un outil (plus tard : une arme, une canne…)
		else:
			r.genres.assign([cle])                       # chaque emplacement prend son genre de vêtement
		equipement[cle] = r
	for i in 5:
		var r = RANGEMENT.new(str(i + 1), 1, 1, true)
		r.ceinture = true                                # seulement les objets qui vont à la ceinture
		ceinture.append(r)
	if not _charger():
		_depart()                                        # premier lancement : affaires de départ
		_sauver()
	_sac_fixe()


# Affaires de départ : de quoi tenir une journée sur la côte.
func _depart() -> void:
	for e: Array in [["tete", "bonnet"], ["torse", "vareuse"], ["jambes", "pantalon"], ["pieds", "bottes"], ["dos", "sac_toile"]]:
		var r = equipement[e[0]]
		r.ranger(RANGEMENT.nouvelle_pile(e[1]))
	for e: Array in [["couteau", 1, 0.0], ["gourde", 1, 0.6], ["lampe", 1, 0.0], ["pain", 1, 0.0]]:
		for r in ceinture:
			if r.piles.is_empty():
				r.ranger(RANGEMENT.nouvelle_pile(e[0], e[1], 1.0, e[2]))
				break
	for e: Array in [["hachette", 1], ["pomme", 3], ["champignon", 5], ["corde", 1], ["briquet", 1], ["bois", 4], ["silex", 2], ["pansement", 2], ["carte", 1]]:
		sac.ranger(RANGEMENT.nouvelle_pile(e[0], e[1]))


# Le sac porté ne se retire pas (il n'y en a qu'un pour l'instant, et il contient tout).
func _sac_fixe() -> void:
	var dos = equipement["dos"]
	dos.fixe = true


## Tous les rangements, dans l'ordre de recherche (Maj + clic, ramassage).
func rangements() -> Array:
	var liste: Array = [sac]
	liste.append_array(ceinture)
	for e: Array in EQUIPEMENT:
		liste.append(equipement[e[0]])
	return liste


## Poids total porté (kg).
func poids() -> float:
	var total := 0.0
	for r in rangements():
		total += r.poids()
	return total


## Ajoute des objets (ramassage, récolte, artisanat) : ceinture déjà garnie du même objet, puis sac.
## Renvoie le nombre d'objets qui n'ont pas trouvé de place.
func ajouter(id: String, qte := 1) -> int:
	var p := RANGEMENT.nouvelle_pile(id, qte)
	for r in ceinture:
		r.completer_piles(p)
	var reste: int = sac.ranger(p) if p["qte"] > 0 else 0
	_changer()
	return reste


## Sort la pile p du rangement r et la remet ailleurs (Maj + clic) : du sac vers l'équipement
## ou la ceinture, et de l'équipement ou de la ceinture vers le sac.
func ranger_vite(r, p: Dictionary) -> void:
	if r.fixe:
		return
	var id: String = p["id"]
	var cibles: Array = []
	if r == sac:
		cibles.append_array(ceinture)                    # un objet de poche va à la ceinture…
		for e: Array in EQUIPEMENT:
			cibles.append(equipement[e[0]])              # …un vêtement sur soi, un outil en main
	else:
		cibles.append(sac)
	for c in cibles:
		if c.accepte(id) and c.trouver_place(p).x >= 0:
			r.retirer(p)
			c.ranger(p)
			_changer()
			return
	annonce.emit("Pas de place pour : " + OBJETS.nom(id) + ".")


## Partage une pile en deux (la moitié va à la première place libre du sac).
func partager(r, p: Dictionary) -> void:
	var qte: int = p["qte"]
	if qte < 2:
		return
	var id: String = p["id"]
	var moitie := qte / 2
	var nouvelle := RANGEMENT.nouvelle_pile(id, moitie)
	var place: Vector3i = sac.trouver_place(nouvelle)
	if place.x < 0:
		annonce.emit("Plus de place dans le sac pour partager.")
		return
	p["qte"] = qte - moitie
	sac.poser(nouvelle, place.x, place.y, place.z == 1)
	_changer()


## Jette la pile (pour l'instant elle disparaît ; plus tard elle restera par terre).
func jeter(r, p: Dictionary) -> void:
	if r.fixe:
		return
	r.retirer(p)
	var qte: int = p["qte"]
	annonce.emit("Jeté : " + OBJETS.nom(p["id"]) + ("" if qte == 1 else " × %d" % qte) + ".")
	_changer()


## Utilise un objet de la pile (manger, boire, se soigner, remplir la gourde).
func utiliser(r, p: Dictionary) -> void:
	var id: String = p["id"]
	var f := OBJETS.fiche(id)
	var usage: String = f["usage"]
	match usage:
		"manger":
			_consommer(r, p)
			annonce.emit("Tu manges : " + OBJETS.nom(id).to_lower() + ".")   # la faim viendra avec la survie
		"soigner":
			_consommer(r, p)
			annonce.emit("Tu poses un bandage.")
		"boire":
			_boire(p)
		_:
			annonce.emit(OBJETS.nom(id) + " : rien à faire avec pour l'instant.")


## Touche 1 à 5 : utilise l'objet de la ceinture.
func utiliser_ceinture(i: int) -> void:
	var r = ceinture[i]
	if r.piles.is_empty():
		annonce.emit("Rien à la ceinture en %d." % (i + 1))
		return
	utiliser(r, r.piles[0])


# Gourde : on boit 0,25 L ; vide, on la remplit si on est au bord d'une eau douce.
func _boire(p: Dictionary) -> void:
	var contenu: float = p["contenu"]
	if contenu > 0.01:
		var gorgee := minf(0.25, contenu)
		p["contenu"] = contenu - gorgee
		annonce.emit("Tu bois. Reste " + CHARTE.nombre(p["contenu"], 2) + " L.")
		_changer()
		return
	remplir(p)


## Remplit la gourde au bord d'une rivière ou d'un lac (pas à la mer : l'eau est salée).
func remplir(p: Dictionary) -> void:
	var eau := _eau_proche()
	if eau == 0:
		annonce.emit("Gourde vide. Approche-toi d'une rivière ou d'un lac pour la remplir.")
	elif eau == 2:
		annonce.emit("Eau de mer : salée, imbuvable.")
	else:
		var f := OBJETS.fiche(p["id"])
		p["contenu"] = f.get("contenance", 1.0)
		annonce.emit("Gourde remplie.")
		_changer()


# Eau à moins de 2 m des pieds : 0 aucune, 1 eau douce, 2 mer.
func _eau_proche() -> int:
	var terrain = _monde.get_node("Terrain")
	var pieds: Vector3 = _monde.get_node("Joueur").global_position
	var trouve := 0
	for d: Vector2 in [Vector2.ZERO, Vector2(1.5, 0), Vector2(-1.5, 0), Vector2(0, 1.5), Vector2(0, -1.5)]:
		var x := pieds.x + d.x
		var z := pieds.z + d.y
		var niveau: float = terrain.niveau_eau(x, z)
		var sol: float = terrain.hauteur(x, z)
		if niveau > sol + 0.1 and niveau > pieds.y - 2.0:       # de l'eau, et à portée de main
			var mer := absf(niveau - float(terrain.niveau_mer)) < 0.05
			if not mer:
				return 1                                         # eau douce : on peut remplir
			trouve = 2
	return trouve


# Enlève un objet de la pile ; la pile vide disparaît.
func _consommer(r, p: Dictionary) -> void:
	var qte: int = p["qte"]
	p["qte"] = qte - 1
	if qte - 1 <= 0:
		r.retirer(p)
	_changer()


## À appeler après tout déplacement fait par l'écran : sauvegarde et redessin.
func _changer() -> void:
	_sauver()
	change.emit()


## Déplacement fait par l'écran (glisser-déposer) : même suite qu'un changement.
func a_change() -> void:
	_changer()


func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed and not event.echo):
		return
	var touche: InputEventKey = event
	if touche.alt_pressed or touche.ctrl_pressed:
		return                                           # Alt + chiffre : essais de rendu
	var i: int = touche.physical_keycode - KEY_1            # touche 1 → 0 … touche 5 → 4
	if i >= 0 and i < 5:
		utiliser_ceinture(i)
		get_viewport().set_input_as_handled()


# Sauvegarde : une liste de piles par rangement.
func _sauver() -> void:
	var f := ConfigFile.new()
	f.set_value("inventaire", "sac", sac.exporter())
	for e: Array in EQUIPEMENT:
		f.set_value("equipement", e[0], equipement[e[0]].exporter())
	for i in ceinture.size():
		f.set_value("ceinture", str(i + 1), ceinture[i].exporter())
	f.save(FICHIER)


# Reprend la sauvegarde. Renvoie faux s'il n'y en a pas.
func _charger() -> bool:
	var f := ConfigFile.new()
	if f.load(FICHIER) != OK:
		return false
	var perdues: Array[Dictionary] = []
	for e: Array in EQUIPEMENT:
		perdues.append_array(equipement[e[0]].importer(f.get_value("equipement", e[0], [])))
	for i in ceinture.size():
		perdues.append_array(ceinture[i].importer(f.get_value("ceinture", str(i + 1), [])))
	perdues.append_array(sac.importer(f.get_value("inventaire", "sac", [])))
	for p in perdues:                                    # objets sans place : on essaie encore le sac
		sac.ranger(p)
	return true
