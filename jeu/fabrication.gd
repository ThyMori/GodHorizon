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
const SOINS := preload("res://jeu/soins.gd")                # (1.84.0) recettes des remèdes
const ARTISANAT := preload("res://noyau/artisanat.gd")    # (1.72.0) recettes en données (donnees/artisanat/recettes.json)

## (1.69.0) Durée (s, temps réel) d'une fabrication quand la recette n'a pas sa « duree ».
const DUREE_DEFAUT := 10.0

## Recettes, dans l'ordre d'affichage : nom affiché, ce qu'il faut (objet → nombre), ce qu'on obtient
## (objet du sac ; « abri » : construit dans le monde), verbe du bouton.
static var RECETTES := {
	"baton": {"duree": 8.0, "nom": "Bâton de marche", "faut": {"branche": 1}, "donne": "baton", "verbe": "Fabriquer",
		"aide": "la marche fatigue 15 % moins tant qu'il est dans le sac"},
	"bandage": {"duree": 8.0, "nom": "Bandage de fortune", "faut": {"chiffon": 2}, "donne": "bandage", "verbe": "Fabriquer",
		"aide": "pour une plaie : arrête l'infection 6 h (E dans le sac : Appliquer)"},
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
	# (1.75.0) Recettes au métal brut (tiré du recyclage des pièces de métal).
	"clous": {"duree": 10.0, "nom": "Poignée de clous", "faut": {"metal_brut": 1}, "donne": "clous", "verbe": "Fabriquer",
		"aide": "pour plus tard (menuiserie)"},
	"couteau": {"duree": 20.0, "nom": "Couteau", "faut": {"metal_brut": 1, "baton": 1, "cordage": 1}, "donne": "couteau", "verbe": "Fabriquer",
		"aide": "pour plus tard (dépecer, tailler)"},
	"barricade_tole": {"duree": 50.0, "nom": "Barricade de tôle", "faut": {"metal_brut": 4, "cordage": 2}, "donne": "barricade_tole", "verbe": "Construire", "atelier": "etabli",
		"aide": "à l'établi ; comme la barricade de planches, mais bien plus solide"},
	"abri": {"duree": 60.0, "nom": "Abri de fortune", "faut": {"branche": 8, "cordage": 2}, "donne": "abri", "verbe": "Construire",
		"aide": "devant toi : à l'abri de la pluie, on peut y dormir"},
	# (1.88.0) Pièce creusée sous le sol : trappe, échelle, paillasse, obscurité (jeu/refuges.gd).
	"refuge": {"duree": 180.0, "nom": "Refuge souterrain", "faut": {"branche": 10, "cordage": 3, "chiffon": 2}, "donne": "refuge", "verbe": "Creuser",
		"outils": ["pelle"], "aide": "une pièce sous le sol devant toi, avec trappe et échelle : à l'abri de tout, mais il y fait noir (prends une torche)"},
}

## (1.75.0) Recyclage : objet → {rend: ce qu'on récupère (une part seulement de ce qu'il a coûté), duree: secondes}.
## Les habits rendent des chiffons, les objets fabriqués leur matière première, les pièces de métal du métal brut.
const RECYCLAGE := {
	"ferraille": {"rend": {"metal_brut": 1}, "duree": 15.0},
	"clous": {"rend": {"metal_brut": 1}, "duree": 8.0},
	"couteau": {"rend": {"metal_brut": 1}, "duree": 10.0},
	"pull_laine": {"rend": {"chiffon": 3}, "duree": 10.0}, "bonnet": {"rend": {"chiffon": 1}, "duree": 5.0},
	"gants": {"rend": {"chiffon": 1}, "duree": 5.0}, "veste_toile": {"rend": {"chiffon": 3}, "duree": 10.0},
	"pantalon_toile": {"rend": {"chiffon": 3}, "duree": 10.0}, "manteau_laine": {"rend": {"chiffon": 4}, "duree": 12.0},
	"cape_laine": {"rend": {"chiffon": 3}, "duree": 10.0}, "cire": {"rend": {"chiffon": 2}, "duree": 8.0},
	"chaussures_marche": {"rend": {"chiffon": 1}, "duree": 8.0},
	"cordage": {"rend": {"chiffon": 2}, "duree": 6.0}, "baton": {"rend": {"branche": 1}, "duree": 4.0},
	"torche": {"rend": {"baton": 1}, "duree": 6.0}, "torche_entamee": {"rend": {"baton": 1}, "duree": 6.0},
	"sac_couchage": {"rend": {"chiffon": 3, "cordage": 1}, "duree": 15.0},
	"casserole": {"rend": {"metal_brut": 1}, "duree": 8.0},   # (1.88.0)
}

var _monde: Node                                          # le nœud Monde
var _sac: Node                                            # le sac


func _ready() -> void:
	_monde = get_parent()
	_sac = _monde.get_node("Sac")
	ARTISANAT.charger()                                   # (1.72.0) les recettes de donnees/artisanat/recettes.json rejoignent la liste
	for id: String in ARTISANAT.recettes:
		if not RECETTES.has(id):
			RECETTES[id] = _normaliser(ARTISANAT.recettes[id])
	for id: String in SOINS.RECETTES:                     # (1.84.0) bandages, onguents, pommades, tisanes
		if not RECETTES.has(id):
			RECETTES[id] = SOINS.RECETTES[id]
	_monde.get_node("Interface/Console").ajouter("fabriquer",
		"fabriquer : recettes et ce qui manque ; fabriquer <recette> : la fabrique. Recettes : " + ", ".join(RECETTES.keys()), _cmd_fabriquer)
	_monde.get_node("Interface/Console").ajouter("recycler",
		"recycler : ce qui se recycle ; recycler <objet> [vite] : le recycle (1.75.0)", _cmd_recycler)   # (1.75.0)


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
		if o.begins_with("feu:") or o.begins_with("eau:"):   # (1.84.0) un feu allumé ou de l'eau qui manque
			morceaux.append(o.replace("feu:allume", "un feu allumé à portée").replace("eau:gourde", "une gorgée dans la gourde"))
			continue
		if o.begins_with("contenant:"):                   # (1.88.0) un contenant (casserole) qui manque
			morceaux.append("un contenant : " + str(SAC.OBJETS[o.trim_prefix("contenant:")]["nom"]).to_lower())
			continue
		if o.begins_with("outil:") or o.begins_with("atelier:"):   # (1.72.0) un outil ou un atelier qui manque
			morceaux.append(o.replace("outil:", "un outil : ").replace("atelier:", "un atelier : "))
			continue
		morceaux.append("%d %s" % [int(faut[o]), str(SAC.OBJETS[o]["nom"]).to_lower() if SAC.OBJETS.has(o) else o])
	return ", ".join(morceaux)


## (1.69.0) Commence à fabriquer une recette : le personnage s'accroupit et travaille `duree` secondes
## (jeu/travail.gd : barre de progression, animation, un pas ou Échap interrompt sans rien perdre) ; les matériaux
## ne sont pris qu'à la fin. Rend le message (« Tu te mets au travail… » ou le refus).
func fabriquer(recette: String) -> String:
	if not RECETTES.has(recette):
		return "Recette inconnue."
	var r: Dictionary = RECETTES[recette]
	var il_manque := manque_complet(_sac.contenu, recette)
	if not il_manque.is_empty():
		return "Il te manque : %s." % texte_faut(il_manque)
	var donne: String = r["donne"]
	if donne == "abri":
		var refus := str(_monde.get_node("Abris").peut_construire())
		if refus != "":
			return refus
	if donne == "refuge":
		var refus := str(_monde.get_node("Refuges").peut_creuser())
		if refus != "":
			return refus
	if donne == "paillasse":
		var refus := str(_monde.get_node("Couchages").peut_poser())
		if refus != "":
			return refus
	if donne == "barricade" or donne == "barricade_tole":
		var refus := str(_monde.get_node("Barricades").peut_poser())
		if refus != "":
			return refus
	var refus_place := _refus_place(r)
	if refus_place != "":
		return refus_place
	return str(_monde.get_node("Travail").commencer("Fabrication : %s" % str(r["nom"]), duree_de(r),
		_terminer.bind(recette)))


## (1.72.0) Ce qui manque pour une recette, sac, outils et atelier compris (objet → nombre ; « outil:hache » et
## « atelier:etabli » pour ce qui n'est pas un objet à consommer). Vide : tout y est.
func manque_complet(contenu: Dictionary, recette: String) -> Dictionary:
	var r := manque(contenu, recette)
	var def: Dictionary = RECETTES[recette]
	var outils := _monde.get_node_or_null("Outils")
	for type: String in def.get("outils", []):
		if outils == null or not bool(outils.call("a_sac", type)):
			r["outil:" + type] = 1
	if bool(def.get("feu", false)):                       # (1.84.0) tisanes, sirop : il faut un feu allumé à portée
		var feux := _monde.get_node_or_null("Feux")
		if feux == null or not bool(feux.call("pres_d_un_feu")):
			r["feu:allume"] = 1
	var contenant := str(def.get("contenant", ""))        # (1.88.0) la casserole reste dans le sac (elle n'est pas consommée)
	if contenant != "" and int(_sac.contenu.get(contenant, 0)) <= 0:
		r["contenant:" + contenant] = 1
	if int(def.get("eau", 0)) > int(_sac.gourde):          # (1.84.0) gorgées de gourde pour l'infusion
		r["eau:gourde"] = 1
	var atelier := str(def.get("atelier", ""))
	if atelier != "":
		var poses := _monde.get_node_or_null("Poses")
		if poses == null or not bool(poses.call("pres", atelier)):
			r["atelier:" + atelier] = 1
	return r


## (1.88.0) Faire bouillir l'eau de la gourde (casserole dans le sac, feu allumé à portée) : une fois bouillie, l'eau de la
## gourde ne donne plus mal au ventre (jusqu'à ce qu'on la remplisse à nouveau à la source). Rend le message.
func faire_bouillir() -> String:
	if int(_sac.gourde) <= 0:
		return "Ta gourde est vide : rien à faire bouillir."
	if bool(_sac.gourde_propre):
		return "L'eau de ta gourde est déjà bouillie."
	if int(_sac.contenu.get("casserole", 0)) <= 0:
		return "Il te faut une casserole (contenant) pour faire bouillir de l'eau."
	var feux := _monde.get_node_or_null("Feux")
	if feux == null or not bool(feux.call("pres_d_un_feu")):
		return "Il te faut un feu allumé à portée pour faire bouillir de l'eau."
	return str(_monde.get_node("Travail").commencer("Cuisine : faire bouillir l'eau", 20.0, _bouillie))


# Fin du travail : l'eau est bouillie (re-vérifie le feu et la gourde, le personnage a pu bouger).
func _bouillie() -> String:
	var feux := _monde.get_node_or_null("Feux")
	if feux == null or not bool(feux.call("pres_d_un_feu")) or int(_sac.gourde) <= 0:
		return "L'eau n'a pas bouilli : le feu est trop loin ou la gourde est vide."
	_sac.gourde_propre = true
	return "L'eau de la gourde a bouilli : tu peux la boire sans risque."


## (1.72.0) Durée (s) d'une recette pour ce personnage : niveau de la compétence, efficacité du premier outil.
func duree_de(r: Dictionary) -> float:
	var niveau := 0.0
	var competences := _monde.get_node_or_null("Competences")
	if competences != null and str(r.get("competence", "")) != "":
		niveau = float(competences.call("niveau", str(r["competence"])))
	var eff := 1.0
	var outils := _monde.get_node_or_null("Outils")
	var types: Array = r.get("outils", [])
	if outils != null and not types.is_empty():
		eff = maxf(0.2, float(outils.call("efficacite_sac", str(types[0]))))
	return ARTISANAT.duree(float(r.get("duree", DUREE_DEFAUT)), niveau, eff)


# (1.72.0) Recette de recettes.json au format des recettes de ce fichier (« donne » : l'objet principal, « sorties » : tout).
static func _normaliser(d: Dictionary) -> Dictionary:
	var r: Dictionary = d.duplicate(true)
	var sorties: Dictionary = r["donne"]
	r["sorties"] = sorties
	r["donne"] = str(sorties.keys()[0])
	r["verbe"] = str(r.get("verbe", "Fabriquer"))
	r["aide"] = str(r.get("aide", ""))
	return r


# (1.72.0) Ce que la recette donne : objet → nombre (les recettes anciennes : un exemplaire de « donne »).
static func _sorties(r: Dictionary) -> Dictionary:
	return (r["sorties"] as Dictionary) if r.has("sorties") else {str(r["donne"]): 1}


# (1.72.0) Message de refus si le sac n'aurait pas la place de ce que la recette donne (vide : ça tient).
func _refus_place(r: Dictionary) -> String:
	var donne: String = r["donne"]
	if donne in ["abri", "refuge", "paillasse", "barricade", "barricade_tole"]:
		return ""
	var apres: Dictionary = _sac.contenu.duplicate()
	var faut: Dictionary = r["faut"]
	for o: String in faut:
		apres[o] = int(apres.get(o, 0)) - int(faut[o])
	var sorties := _sorties(r)
	for o: String in sorties:
		var n := int(sorties[o])
		if SAC.ajout_possible(apres, n, o) < n:
			return "Ton sac n'aurait pas la place pour le résultat."
		apres[o] = int(apres.get(o, 0)) + n
	return ""


## Fabrique tout de suite (sans attente) : la fin d'un travail, ou la commande d'essai `fabriquer <recette> vite`.
func _terminer(recette: String) -> String:
	var r: Dictionary = RECETTES[recette]
	var il_manque := manque_complet(_sac.contenu, recette)
	if not il_manque.is_empty():
		return "Il te manque : %s." % texte_faut(il_manque)
	var donne: String = r["donne"]
	if donne == "abri":
		var refus := str(_monde.get_node("Abris").peut_construire())
		if refus != "":
			return refus
	if donne == "refuge":
		var refus := str(_monde.get_node("Refuges").peut_creuser())
		if refus != "":
			return refus
	if donne == "paillasse":
		var refus := str(_monde.get_node("Couchages").peut_poser())
		if refus != "":
			return refus
	if donne == "barricade" or donne == "barricade_tole":
		var refus := str(_monde.get_node("Barricades").peut_poser())
		if refus != "":
			return refus
	var refus_place := _refus_place(r)
	if refus_place != "":
		return refus_place
	var faut: Dictionary = r["faut"]
	for o: String in faut:
		_sac.retirer(o, int(faut[o]))
	_sac.gourde = int(_sac.gourde) - int(r.get("eau", 0))   # (1.84.0) l'infusion boit une gorgée
	var suite := ""                                       # (1.72.0) outil cassé, niveau gagné
	var outils := _monde.get_node_or_null("Outils")
	if outils != null:
		for type: String in r.get("outils", []):
			var m := str(outils.call("user_sac", type))
			suite += (" " + m) if m != "" else ""
	var competences := _monde.get_node_or_null("Competences")
	if competences != null and str(r.get("competence", "")) != "":
		var m := str(competences.call("exercer", str(r["competence"]), float(r.get("difficulte", 0.0))))
		suite += (" " + m) if m != "" else ""
	if donne == "abri":
		return str(_monde.get_node("Abris").construire())
	if donne == "refuge":
		return str(_monde.get_node("Refuges").creuser()) + suite
	if donne == "paillasse":
		return str(_monde.get_node("Couchages").poser("paillasse"))
	if donne == "barricade" or donne == "barricade_tole":
		return str(_monde.get_node("Barricades").poser("tole" if donne == "barricade_tole" else "planches")) + suite
	var sorties := _sorties(r)
	for o: String in sorties:
		_sac.ajouter(o, int(sorties[o]))                  # (la place a été vérifiée)
	return ("Tu fabriques : %s." % str(r["nom"]).to_lower()) + suite


## (1.75.0) Logique pure : vrai si l'objet se recycle.
static func recyclable(objet: String) -> bool:
	return RECYCLAGE.has(objet)


## (1.75.0) Logique pure : texte de ce que rend le recyclage (« 3 chiffons »).
static func texte_rend(objet: String) -> String:
	return texte_faut(RECYCLAGE[objet]["rend"]) if RECYCLAGE.has(objet) else ""


## (1.75.0) Commence à recycler un objet du sac (même travail chronométré que la fabrication, interruptible).
func recycler(objet: String) -> String:
	if not RECYCLAGE.has(objet):
		return "Ça ne se recycle pas."
	if int(_sac.contenu.get(objet, 0)) <= 0:
		return "Tu n'as pas ça dans ton sac."
	var nom: String = str(SAC.OBJETS[objet]["nom"]).to_lower()
	return str(_monde.get_node("Travail").commencer("Recyclage : %s" % nom, float(RECYCLAGE[objet]["duree"]), _recycler_fin.bind(objet)))


## Recycle tout de suite : la fin du travail, ou la commande d'essai `recycler <objet> vite`.
func _recycler_fin(objet: String) -> String:
	if not RECYCLAGE.has(objet) or not _sac.retirer(objet, 1):
		return "Tu n'as plus ça dans ton sac."
	var rend: Dictionary = RECYCLAGE[objet]["rend"]
	var perdu := false
	for o: String in rend:
		if _sac.ajouter(o, int(rend[o])) < int(rend[o]):
			perdu = true                                   # sac plein : le reste est laissé
	return "Tu recycles : %s.%s" % [texte_rend(objet), " Le sac est plein, une partie est perdue." if perdu else ""]


# Commande « recycler ».
func _cmd_recycler(m: PackedStringArray) -> String:
	if m.size() == 1:
		return recycler(m[0])
	if m.size() == 2 and m[1] == "vite":
		return _recycler_fin(m[0])
	var lignes: Array[String] = []
	for o: String in RECYCLAGE:
		lignes.append("%s → %s" % [o, texte_rend(o)])
	return "recycler <objet> (ou « vite ») :\n" + "\n".join(lignes)


# Commande « fabriquer ».
func _cmd_fabriquer(m: PackedStringArray) -> String:
	if m.size() == 1:
		return fabriquer(m[0])
	if m.size() == 2 and m[1] == "vite" and RECETTES.has(m[0]):
		return _terminer(m[0])                            # (1.69.0) essai : sans attendre
	var lignes: Array[String] = []
	for nom: String in RECETTES:
		var il_manque := manque_complet(_sac.contenu, nom)
		lignes.append("%s (%s) : %s" % [nom, texte_faut(RECETTES[nom]["faut"]),
			"possible" if il_manque.is_empty() else "il manque " + texte_faut(il_manque)])
	return "\n".join(lignes)
