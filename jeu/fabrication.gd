# Fabrication (1.57.0) : depuis le sac (touche I, partie « Fabriquer »), on assemble des objets simples avec ce
# qu'on a ramassé (branches de bois mort) ou trouvé dans les maisons (chiffons) :
# - bâton de marche (1 branche) : tant qu'il est dans le sac, la marche fatigue un peu moins (jeu/survie.gd) ;
# - corde tressée (3 chiffons) ;
# - torche (1 bâton + 1 chiffon) : « Allumer » dans le sac, elle éclaire autour de toi (jeu/torche.gd) ;
# - sac de couchage (5 chiffons + 1 corde) : objet du sac, « Poser » au sol pour dormir, E + Maj le reprend ;
# - paillasse (4 branches + 2 chiffons) : construite devant toi, on y dort (jeu/couchages.gd) ;
# - abri de fortune (8 branches + 2 cordes) : construit devant toi, il protège de la pluie (jeu/abris.gd).
# (1.69.0) Chaque recette prend du temps (jeu/travail.gd). Les règles (ce qu'il faut, ce qui manque) sont des fonctions pures.
extends Node

const SAC := preload("res://jeu/sac.gd")                  # noms des objets

## (1.69.0) Durée (s, temps réel) d'une fabrication quand la recette n'a pas sa « duree ».
const DUREE_DEFAUT := 10.0

## Recettes, dans l'ordre d'affichage : nom affiché, ce qu'il faut (objet → nombre), ce qu'on obtient
## (objet du sac ; « abri » : construit dans le monde), verbe du bouton.
const RECETTES := {
	"baton": {"duree": 8.0, "nom": "Bâton de marche", "faut": {"branche": 1}, "donne": "baton", "verbe": "Fabriquer",
		"aide": "la marche fatigue 15 % moins tant qu'il est dans le sac"},
	"cordage": {"duree": 12.0, "nom": "Corde tressée", "faut": {"chiffon": 3}, "donne": "cordage", "verbe": "Fabriquer",
		"aide": "pour l'abri"},
	"miroir_poche": {"duree": 15.0, "nom": "Miroir de poche", "faut": {"eclat_verre": 1, "chiffon": 1}, "donne": "miroir_poche", "verbe": "Fabriquer",
		"aide": "un éclat de verre poli dans un chiffon : on peut se regarder et changer de visage"},
	"torche": {"duree": 10.0, "nom": "Torche", "faut": {"baton": 1, "chiffon": 1}, "donne": "torche", "verbe": "Fabriquer",
		"aide": "éclaire 45 min"},
	"sac_couchage": {"duree": 25.0, "nom": "Sac de couchage", "faut": {"chiffon": 5, "cordage": 1}, "donne": "sac_couchage", "verbe": "Fabriquer",
		"aide": "se pose au sol pour dormir, se reprend"},
	"paillasse": {"duree": 30.0, "nom": "Paillasse", "faut": {"branche": 4, "chiffon": 2}, "donne": "paillasse", "verbe": "Construire",
		"aide": "posée devant toi : on peut y dormir (elle ne se reprend pas)"},
	"barricade": {"duree": 40.0, "nom": "Barricade de planches", "faut": {"branche": 6, "cordage": 2}, "donne": "barricade", "verbe": "Construire",
		"aide": "se cale sur la porte la plus proche, sinon devant toi : ni toi ni les créatures ne passent ; E la renforce ou la défait"},
	"abri": {"duree": 60.0, "nom": "Abri de fortune", "faut": {"branche": 8, "cordage": 2}, "donne": "abri", "verbe": "Construire",
		"aide": "devant toi : à l'abri de la pluie, on peut y dormir"},
}

var _monde: Node                                          # le nœud Monde
var _sac: Node                                            # le sac


func _ready() -> void:
	_monde = get_parent()
	_sac = _monde.get_node("Sac")
	_monde.get_node("Interface/Console").ajouter("fabriquer",
		"fabriquer : recettes et ce qui manque ; fabriquer <recette> : la fabrique. Recettes : " + ", ".join(RECETTES.keys()), _cmd_fabriquer)


## Logique pure : ce qui manque dans le contenu du sac pour une recette (objet → nombre), vide si tout y est.
static func manque(contenu: Dictionary, recette: String) -> Dictionary:
	var r := {}
	var faut: Dictionary = RECETTES[recette]["faut"]
	for o: String in faut:
		var n := int(faut[o]) - int(contenu.get(o, 0))
		if n > 0:
			r[o] = n
	return r


## Logique pure : texte de ce qu'il faut (« 1 bâton de marche, 1 chiffon »).
static func texte_faut(faut: Dictionary) -> String:
	var morceaux: Array[String] = []
	for o: String in faut:
		morceaux.append("%d %s" % [int(faut[o]), str(SAC.OBJETS[o]["nom"]).to_lower() if SAC.OBJETS.has(o) else o])
	return ", ".join(morceaux)


## (1.69.0) Commence à fabriquer une recette : le personnage s'accroupit et travaille `duree` secondes
## (jeu/travail.gd : barre de progression, animation, un pas ou Échap interrompt sans rien perdre) ; les matériaux
## ne sont pris qu'à la fin. Rend le message (« Tu te mets au travail… » ou le refus).
func fabriquer(recette: String) -> String:
	if not RECETTES.has(recette):
		return "Recette inconnue."
	var r: Dictionary = RECETTES[recette]
	var il_manque := manque(_sac.contenu, recette)
	if not il_manque.is_empty():
		return "Il te manque : %s." % texte_faut(il_manque)
	var donne: String = r["donne"]
	if donne == "abri":
		var refus := str(_monde.get_node("Abris").peut_construire())
		if refus != "":
			return refus
	if donne == "paillasse":
		var refus := str(_monde.get_node("Couchages").peut_poser())
		if refus != "":
			return refus
	if donne == "barricade":
		var refus := str(_monde.get_node("Barricades").peut_poser())
		if refus != "":
			return refus
	return str(_monde.get_node("Travail").commencer("Fabrication : %s" % str(r["nom"]), float(r.get("duree", DUREE_DEFAUT)),
		_terminer.bind(recette)))


## Fabrique tout de suite (sans attente) : la fin d'un travail, ou la commande d'essai `fabriquer <recette> vite`.
func _terminer(recette: String) -> String:
	var r: Dictionary = RECETTES[recette]
	var il_manque := manque(_sac.contenu, recette)
	if not il_manque.is_empty():
		return "Il te manque : %s." % texte_faut(il_manque)
	var donne: String = r["donne"]
	if donne == "abri":
		var refus := str(_monde.get_node("Abris").peut_construire())
		if refus != "":
			return refus
	if donne == "paillasse":
		var refus := str(_monde.get_node("Couchages").peut_poser())
		if refus != "":
			return refus
	if donne == "barricade":
		var refus := str(_monde.get_node("Barricades").peut_poser())
		if refus != "":
			return refus
	var faut: Dictionary = r["faut"]
	for o: String in faut:
		_sac.retirer(o, int(faut[o]))
	if donne == "abri":
		return str(_monde.get_node("Abris").construire())
	if donne == "paillasse":
		return str(_monde.get_node("Couchages").poser("paillasse"))
	if donne == "barricade":
		return str(_monde.get_node("Barricades").poser("planches"))
	_sac.ajouter(donne, 1)                                # (les objets retirés ont libéré au moins une place)
	return "Tu fabriques : %s." % str(r["nom"]).to_lower()


# Commande « fabriquer ».
func _cmd_fabriquer(m: PackedStringArray) -> String:
	if m.size() == 1:
		return fabriquer(m[0])
	if m.size() == 2 and m[1] == "vite" and RECETTES.has(m[0]):
		return _terminer(m[0])                            # (1.69.0) essai : sans attendre
	var lignes: Array[String] = []
	for nom: String in RECETTES:
		var il_manque := manque(_sac.contenu, nom)
		lignes.append("%s (%s) : %s" % [nom, texte_faut(RECETTES[nom]["faut"]),
			"possible" if il_manque.is_empty() else "il manque " + texte_faut(il_manque)])
	return "\n".join(lignes)
