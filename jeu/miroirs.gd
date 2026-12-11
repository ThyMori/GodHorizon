# Miroirs (1.79.0) : se regarder pour changer de visage (cheveux, barbe, yeux, teint, carrure : noyau/visage.gd,
# écran interface/ecran_visage.gd). Deux façons :
# - un miroir de bâtiment (salle de bains, sanitaires, parfois chambre : posé par jeu/fouilles.gd, glace sur le
#   mur ou sur la porte d'une armoire) : on le regarde de près, « E : te regarder dans le miroir » ;
# - un miroir de poche (objet « miroir_poche » du sac, trouvé dans les maisons ou fabriqué : jeu/fabrication.gd),
#   bouton « Se regarder » du sac : on le tire où l'on veut.
# La « vue de face » est l'aperçu 3D en gros plan de l'écran. Depuis 1.89.0 la glace des miroirs muraux montre aussi
# un vrai reflet (jeu/reflet.gd, réglable ou coupé dans Affichage). Le visage choisi est gardé dans la sauvegarde ([visage]).
extends Node

const VISAGE := preload("res://noyau/visage.gd")           # choix du visage
const REFLET := preload("res://jeu/reflet.gd")             # (1.89.0) vrai reflet sur la glace

## Distance (m) à partir de laquelle on peut se regarder dans un miroir mural.
const PORTEE := 1.6
## Il faut avoir le miroir dans la direction du regard : cosinus de l'angle (≈ 28°).
const VISEE := 0.88

## Texte de l'indice à l'écran (vide : rien à proposer).
var indice := ""
## Vrai quand on regarde un miroir mural de près : E ouvre l'écran (le meuble dessous n'est alors pas fouillé).
var vise := false

var _monde: Node                                          # le nœud Monde
var _joueur: CharacterBody3D                              # le personnage
var _camera: Camera3D                                     # ses yeux
var _fouilles: Node                                       # meubles et miroirs des intérieurs
var _revue := 0.0                                         # secondes avant la prochaine recherche


func _ready() -> void:
	_monde = get_parent()
	_joueur = _monde.get_node("Joueur")
	_camera = _joueur.get_node("Tete/Camera3D")
	_fouilles = _monde.get_node("Fouilles")
	var reflet := REFLET.new()                            # (1.89.0) le reflet vit sous ce nœud
	reflet.name = "Reflet"
	add_child(reflet)
	_monde.get_node("Interface/Console").ajouter("visage",
		"visage : ton visage ; visage ouvrir : l'écran du miroir ; visage hasard ; visage <coiffure|cheveux|barbe|yeux|peau|carrure> <rang> (essai)", _cmd_visage)
	_monde.get_node("Interface/Console").ajouter("miroir",
		"miroir : met un miroir de poche dans le sac", _cmd_miroir)


func _process(delta: float) -> void:
	_revue -= delta
	if _revue > 0.0:
		return
	_revue = 0.1                                          # dix fois par seconde suffisent
	vise = false
	indice = ""
	if _joueur.gele or _joueur.vol or _joueur.nage or not _joueur.commandes_actives or _joueur.endormi:
		return
	var yeux := _camera.global_position
	var regard := -_camera.global_transform.basis.z
	var meilleur := -1.0
	for m: Array in _fouilles.miroirs():
		var centre: Vector3 = m[1]
		var vers: Vector2 = m[2]
		var vers3 := Vector3(vers.x, 0.0, vers.y)
		var d := centre - yeux
		var distance := d.length()
		if distance > PORTEE or absf(yeux.y - centre.y) > 0.9:
			continue                                      # trop loin, ou un autre étage
		if d.dot(vers3) > 0.0:
			continue                                      # on est derrière la glace (de l'autre côté du mur)
		var vise_ici := (d / maxf(distance, 0.01)).dot(regard)
		if vise_ici > VISEE and vise_ici > meilleur:
			meilleur = vise_ici
			vise = true
	if vise:
		indice = "E : te regarder dans le miroir"


func _input(event: InputEvent) -> void:
	if not vise or not event.is_action_pressed("activer") or event.is_echo() or not _joueur.commandes_actives:
		return
	if str(_monde.get_node("SacsPerdus").get("indice")) != "":
		return                                            # son sac laissé à la mort passe avant
	ouvrir("Un miroir au mur : tu te regardes.")
	get_viewport().set_input_as_handled()


## Ouvre l'écran du visage (« origine » : la phrase montrée en haut).
func ouvrir(origine: String) -> void:
	var fenetre := _monde.get_node("Interface/FenetreVisage")
	fenetre.call("ouvrir", origine)


## Miroir de poche tiré du sac.
func ouvrir_poche() -> void:
	ouvrir("Ton miroir de poche : tu te regardes de près.")


# Console : « visage » affiche, « visage ouvrir » montre l'écran, « visage hasard » tire un visage, « visage <clé> <rang> » règle un choix.
func _cmd_visage(m: PackedStringArray) -> String:
	var corps := _monde.get_node("Joueur/Personnage")
	var visage: Dictionary = corps.get("visage")
	if m.is_empty():
		return "Visage : " + VISAGE.texte(visage)
	if m[0] == "ouvrir":
		ouvrir("Console : écran du visage.")
		return "Écran du visage ouvert."
	if m[0] == "hasard":
		var rng := RandomNumberGenerator.new()
		rng.randomize()
		corps.call("regler_visage", VISAGE.hasard(rng))
		return "Visage tiré au hasard : " + VISAGE.texte(corps.get("visage"))
	if m.size() == 2 and VISAGE.CHAMPS.any(func(c: Array) -> bool: return c[0] == m[0]):
		var neuf := visage.duplicate()
		neuf[m[0]] = m[1].to_int()
		corps.call("regler_visage", neuf)
		return "Visage : " + VISAGE.texte(corps.get("visage"))
	return "visage, visage ouvrir, visage hasard ou visage <coiffure|cheveux|barbe|yeux|peau|carrure> <rang>."


func _cmd_miroir(_m: PackedStringArray) -> String:
	_monde.get_node("Sac").call("ajouter", "miroir_poche", 1)
	return "Un miroir de poche dans le sac."
