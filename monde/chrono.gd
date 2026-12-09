# Chronomètre des saccades (1.20.2) : mesure, à chaque image, le temps pris par chaque enfant du Monde
# (relief, horizon, sol réel, côtes, lacs, rivières, mer, interface…) et le reste de l'image (dessin par la
# carte graphique, physique, envois de textures). Garde les 60 dernières secondes ; la commande « saccades »
# montre les images les plus lentes et qui les a ralenties. Mesure seulement : ne change rien au jeu.
# Comment : une petite « borne » est glissée après chaque enfant du Monde ; les nœuds sont traités dans
# l'ordre de l'arbre, donc l'écart entre deux bornes = le temps du nœud qui les sépare (et de ses enfants).
extends Node

const DUREE := 60.0                  # secondes d'images gardées
const LENTE := 25.0                  # ms : au-delà, l'image compte comme une saccade (moins de 40 i/s)
const TELEPORTATION := 2000.0       # (1.48.3) m/s : au-delà, l'image est celle d'un saut, comptée avec l'écran d'attente
const ETAPE_LENTE := 4.0             # (1.48.3) ms : une étape d'un système plus longue est notée (voir etape)

static var _actif: Node              # (1.48.3) chronomètre en service (pour etape, appelable de partout)

var _bornes: Array[Node] = []        # bornes glissées entre les enfants du Monde
var _noms: PackedStringArray = []    # nom du nœud mesuré par chaque borne
var _debut := 0                      # instant du début des traitements de l'image (µs)
var _precedent := 0                  # début de l'image précédente (µs)
var _temps: PackedFloat64Array = []  # ms de chaque nœud pour l'image en cours
var _images: Array = []              # [instant (s), durée totale (ms), traitements (ms), PackedFloat64Array par nœud, vitesse (m/s), physique (ms), compilations, marques, chargement]
var _joueur: Node3D                  # pour noter la vitesse (saccades en se déplaçant vite ?)
var _pos_avant := Vector3.ZERO       # position du joueur à l'image précédente
var _compilations := 0.0             # (1.21.2) compilations de shaders comptées par Godot jusqu'ici (cumul)
var _marques: PackedStringArray = [] # (1.21.2) ce qui s'est passé pendant l'image (ex. « carte du sol envoyée »)


# Script d'une borne : note l'heure quand son tour vient.
class Borne extends Node:
	var chrono: Node                 # chronomètre à prévenir
	var rang := 0                    # numéro de la borne
	func _process(_d: float) -> void:
		chrono.noter(rang)            # temps écoulé depuis la borne d'avant


## Pose les bornes après chaque enfant du monde (appelé une fois tout le monde prêt).
func installer(monde: Node, joueur: Node3D) -> void:
	_joueur = joueur
	_actif = self                                    # les systèmes peuvent noter leurs étapes lentes
	process_priority = -1000                         # traité avant tous les autres nœuds : début de l'image
	_noms.append("Monde (chef d'orchestre)")         # le Monde lui-même passe avant ses enfants
	var enfants: Array[Node] = []                    # copie : l'arbre change pendant qu'on glisse les bornes
	for e: Node in monde.get_children():
		enfants.append(e)
	var premiere := Borne.new()                      # borne juste après le Monde, avant son 1er enfant
	premiere.chrono = self
	premiere.rang = 0
	monde.add_child(premiere)
	monde.move_child(premiere, 0)                    # tout devant (la sauvegarde a déjà fait son travail d'entrée)
	_bornes.append(premiere)
	for e: Node in enfants:
		if e == self:
			continue
		var b := Borne.new()                         # borne après cet enfant
		b.chrono = self
		b.rang = _bornes.size()
		e.add_sibling(b)
		_bornes.append(b)
		_noms.append(str(e.name))
	_temps.resize(_noms.size())


func _process(_d: float) -> void:
	var t := Time.get_ticks_usec()
	if _precedent > 0 and _debut > 0:
		var total := (t - _precedent) / 1000.0         # durée de l'image précédente, du début au début (ms)
		var traitement := 0.0                          # part des traitements des nœuds
		for v: float in _temps:
			traitement += v
		var vitesse := 0.0
		if _joueur != null:
			vitesse = _joueur.position.distance_to(_pos_avant) / maxf(total / 1000.0, 0.001)
			_pos_avant = _joueur.position
		var physique := Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0   # pas de physique (joueur, collisions), ms
		var compilees := _compter_compilations()       # shaders compilés depuis l'image d'avant (gèle l'image)
		var chargement := _joueur != null and bool(_joueur.get("gele"))   # écran d'attente : saccades permises
		chargement = chargement or vitesse > TELEPORTATION   # (1.48.3) image d'un saut (téléportation, repère) : pas une saccade en jeu
		_images.append([t / 1000000.0, total, traitement, _temps.duplicate(), vitesse, physique, compilees - _compilations, _marques, chargement])
		_compilations = compilees
		_marques = []
		while not _images.is_empty() and float(_images[0][0]) < t / 1000000.0 - DUREE:
			_images.pop_front()                        # plus vieux qu'une minute : oublié
	_precedent = t
	_debut = t
	_temps.fill(0.0)


## (1.48.3) Pour les systèmes : note une étape lente (≥ ETAPE_LENTE ms depuis debut_us, en µs de
## Time.get_ticks_usec()), montrée à côté de la saccade, ex. « Batiments collision 40 ms ». Rend la durée (ms).
static func etape(nom: String, debut_us: int) -> float:
	var ms := (Time.get_ticks_usec() - debut_us) / 1000.0   # durée de l'étape
	if ms >= ETAPE_LENTE and _actif != null:
		_actif.signaler("%s %.0f ms" % [nom, ms])   # rangée avec l'image en cours
	return ms


## (1.21.2) Note un événement de l'image en cours (montré à côté d'une saccade dans le rapport).
func signaler(texte: String) -> void:
	_marques.append(texte)


# Nombre total de compilations de shaders (pipelines) faites par Godot depuis le lancement.
func _compter_compilations() -> float:
	var n := 0.0
	for m: int in [Performance.PIPELINE_COMPILATIONS_CANVAS, Performance.PIPELINE_COMPILATIONS_MESH,
			Performance.PIPELINE_COMPILATIONS_SURFACE, Performance.PIPELINE_COMPILATIONS_DRAW,
			Performance.PIPELINE_COMPILATIONS_SPECIALIZATION]:
		n += Performance.get_monitor(m)                # compteurs cumulés (vérifié dans Godot 4.7.2)
	return n


## (Borne) Note le temps passé depuis la borne d'avant.
func noter(rang: int) -> void:
	var t := Time.get_ticks_usec()
	if rang < _temps.size():
		_temps[rang] += (t - _debut) / 1000.0
	_debut = t


## Texte de la commande « saccades » : moyenne, pires images et ce qui les a causées.
func rapport() -> String:
	if _images.size() < 10:
		return "Pas encore assez d'images mesurées."
	var somme := 0.0
	var lentes: Array = []                             # images au-delà de LENTE ms (hors écran d'attente)
	var en_chargement := 0                             # images lentes derrière l'écran d'attente (permises)
	var cumul := PackedFloat64Array()                  # temps cumulé de chaque nœud pendant les saccades
	cumul.resize(_noms.size())
	cumul.fill(0.0)
	var pire := PackedFloat64Array()                   # pire temps de chaque nœud sur la minute
	pire.resize(_noms.size())
	pire.fill(0.0)
	for im: Array in _images:
		somme += float(im[1])
		var tn: PackedFloat64Array = im[3]
		for i: int in tn.size():
			pire[i] = maxf(pire[i], tn[i])
		if float(im[1]) > LENTE and bool(im[8]):
			en_chargement += 1                         # téléportation ou lancement : pas une saccade en jeu
		elif float(im[1]) > LENTE:
			lentes.append(im)
			for i: int in tn.size():
				cumul[i] += tn[i]
	var duree := float(_images[-1][0]) - float(_images[0][0])
	var lignes: PackedStringArray = []
	lignes.append("%d images en %.0f s : %.0f i/s en moyenne, %d saccades en jeu (> %.0f ms), %d images lentes à l'écran d'attente ou en téléportation." % [_images.size(), duree, _images.size() / maxf(duree, 0.001), lentes.size(), LENTE, en_chargement])
	lentes.sort_custom(func(a: Array, b: Array) -> bool: return float(a[1]) > float(b[1]))
	for k: int in mini(6, lentes.size()):
		var im: Array = lentes[k]
		var tn: PackedFloat64Array = im[3]
		var pires: Array = []                          # [ms, nom] des nœuds de cette image
		for i: int in tn.size():
			pires.append([tn[i], _noms[i]])
		pires.sort_custom(func(a: Array, b: Array) -> bool: return float(a[0]) > float(b[0]))
		var detail: PackedStringArray = []
		for j: int in 3:
			if float(pires[j][0]) >= 1.0:
				detail.append("%s %.0f" % [str(pires[j][1]), float(pires[j][0])])
		var plus := ""                                 # compilations de shaders et événements de l'image
		if float(im[6]) > 0.0:
			plus += ", %d shaders compilés" % int(im[6])
		var marques: PackedStringArray = im[7]
		if not marques.is_empty():
			plus += ", " + ", ".join(marques)
		lignes.append("  %.0f ms il y a %.0f s (%.0f m/s) : scripts %.0f ms [%s], physique %.0f ms, dessin et envois à la carte graphique %.0f ms%s" % [
			float(im[1]), float(_images[-1][0]) - float(im[0]), float(im[4]), float(im[2]), ", ".join(detail), float(im[5]), maxf(0.0, float(im[1]) - float(im[2]) - float(im[5])), plus])
	var classes: Array = []                            # nœuds triés par pire temps
	for i: int in _noms.size():
		classes.append([pire[i], _noms[i], cumul[i]])
	classes.sort_custom(func(a: Array, b: Array) -> bool: return float(a[0]) > float(b[0]))
	var haut: PackedStringArray = []
	for j: int in mini(6, classes.size()):
		haut.append("%s %.0f ms" % [str(classes[j][1]), float(classes[j][0])])
	lignes.append("Pire temps par système sur la minute : " + ", ".join(haut) + ".")
	return "\n".join(lignes)


## Remet les mesures à zéro (commande « saccades zero »).
func vider() -> void:
	_images.clear()
