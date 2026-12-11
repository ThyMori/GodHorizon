# Sauvegarde de la partie dans user://sauvegarde.cfg : où est le personnage (latitude,
# longitude, altitude), où il regarde, s'il vole, la distance de vue et l'état du corps
# (faim, soif, fatigue, section [corps]), le sac ([sac]), les places cueillies ([monde] cueillies), les meubles fouillés ([monde] fouilles), les abris ([monde] abris), la torche ([corps] torche) et les feux ([monde] feux).
# L'heure n'est PAS gardée : le jeu suit toujours le temps réel (UTC), donc au retour le temps
# s'est écoulé comme dans la réalité ; un temps de test (console) s'efface en quittant.
# Le fichier a déjà une section [monde] avec un numéro de format, pour y ranger plus tard
# les changements du monde (constructions, objets posés…).
# Ce nœud est le PREMIER enfant de Monde : il lit le fichier avant que le sol et le reste démarrent.
extends Node

const GEO := preload("res://noyau/geo.gd")            # latitude / longitude ↔ mètres
const CUEILLIES := preload("res://noyau/cueillies.gd")   # (1.41.0) places où l'on a cueilli
const ABATTUS := preload("res://noyau/abattus.gd")       # (1.73.0) arbres abattus

const CHEMIN := "user://sauvegarde.cfg"               # fichier de sauvegarde
const FORMAT := 1                                     # numéro du format du fichier
const INTERVALLE := 10.0                              # écriture automatique toutes les 10 s

var _lu := ConfigFile.new()                           # contenu lu au lancement
var _a_lu := false                                    # vrai si une sauvegarde a été trouvée
var _attente := 0.0                                   # secondes depuis la dernière écriture
var _monde: Node3D                                    # le nœud Monde (parent)
var _joueur: CharacterBody3D                          # le personnage


func _enter_tree() -> void:
	# Avant que les autres nœuds démarrent : le lieu sauvegardé devient l'origine du monde.
	if _lu.load(CHEMIN) == OK and _lu.has_section_key("joueur", "lat"):
		_a_lu = true
		GEO.origine = Vector2(float(_lu.get_value("joueur", "lat")), float(_lu.get_value("joueur", "lon")))
		var places: Variant = _lu.get_value("monde", "cueillies", {})   # (1.41.0) places cueillies, avant la plantation
		if places is Dictionary:
			CUEILLIES.places = (places as Dictionary).duplicate(true)
		var abattus: Variant = _lu.get_value("monde", "abattus", {})   # (1.73.0) arbres abattus, avant la plantation
		if abattus is Dictionary:
			ABATTUS.places = (abattus as Dictionary).duplicate(true)


func _ready() -> void:
	_monde = get_parent()
	_joueur = _monde.get_node("Joueur")
	_monde.ready.connect(_appliquer, CONNECT_ONE_SHOT)  # le reste se règle quand le monde est prêt
	_monde.get_node("Interface/Console").ajouter("sauvegarde",
		"sauvegarde : enregistre maintenant ; sauvegarde oublier : efface (prochain lancement à la base)", _cmd_sauvegarde)


# Remet le regard, le vol et la distance de vue sauvegardés (le monde est prêt).
func _appliquer() -> void:
	if not _a_lu:
		return
	_monde.regler_vue(float(_lu.get_value("reglages", "vue_km", 30.0)))
	var foret: Node = _monde.get_node("Foret")
	var v := float(_lu.get_value("reglages", "foret_vitesse", foret.get("vitesse")))   # vitesse du vieillissement des arbres
	if v != float(foret.get("vitesse")):
		foret.set("vitesse", v)
		foret.call("refaire_tout")                       # (arbres déjà plantés à l'autre vitesse : replantés)
	var gouttes := _monde.get_node_or_null("Interface/Ecran/GouttesEcran")   # (1.74.0) gouttes et flocons sur l'écran : réglage gardé
	if gouttes != null:
		gouttes.set("actif", bool(_lu.get_value("reglages", "effets_ecran", true)))
		var precip := _monde.get_node_or_null("Precipitations")
		if precip != null:
			precip.set("impacts_actifs", bool(_lu.get_value("reglages", "impacts_pluie", true)))
	_joueur.rotation.y = float(_lu.get_value("joueur", "lacet", 0.0))          # direction du regard
	(_joueur.get_node("Tete") as Node3D).rotation.x = float(_lu.get_value("joueur", "tangage", 0.0))
	var corps := _monde.get_node_or_null("Joueur/Personnage")
	if corps != null and _lu.has_section("visage"):   # (1.79.0) visage choisi devant un miroir (noyau/visage.gd)
		var choix := {}
		for cle: String in _lu.get_section_keys("visage"):
			choix[cle] = int(_lu.get_value("visage", cle))
		corps.call("regler_visage", choix)
	var objectifs := _monde.get_node_or_null("Objectifs")
	var atteints: Variant = _lu.get_value("jeu", "objectifs", [])   # (1.47.0) avant le sommeil : il peut cocher « dormir »
	if objectifs != null and atteints is Array:
		objectifs.call("reprendre", atteints, bool(_lu.get_value("jeu", "objectifs_visibles", true)))
	var survie := _monde.get_node_or_null("Survie")
	if survie != null and _lu.has_section("corps"):   # faim, soif, fatigue (jeu/survie.gd)
		var besoins := {}
		for cle: String in _lu.get_section_keys("corps"):
			besoins[cle] = float(_lu.get_value("corps", cle))
		survie.call("reprendre", besoins)
		var sommeil := _monde.get_node_or_null("Sommeil")   # (1.45.0) parti endormi : le sommeil a duré toute l'absence
		if sommeil != null and bool(_lu.get_value("corps", "couche", false)):
			var absence := Time.get_unix_time_from_system() - float(_lu.get_value("partie", "enregistree_utc", Time.get_unix_time_from_system()))
			sommeil.call("reprendre_absence", true, absence)
	var vetements := _monde.get_node_or_null("Vetements")
	if vetements != null and _lu.has_section("vetements"):   # (1.54.0) habits portés (ceux du départ sont donnés juste après, s'il le faut)
		vetements.call("reprendre", {"portes": _lu.get_value("vetements", "portes", {}), "donnes": _lu.get_value("vetements", "donnes", false)})
	var humidite := _monde.get_node_or_null("Humidite")
	if humidite != null:                              # (1.55.0) mouillé
		humidite.call("reprendre", float(_lu.get_value("sante", "mouille", 0.0)))
	var sante := _monde.get_node_or_null("Sante")
	if sante != null and _lu.has_section("sante"):    # (1.53.0) santé, refuge, nombre de morts
		sante.call("reprendre", {"sante": _lu.get_value("sante", "sante", 1.0), "refuge": _lu.get_value("sante", "refuge", null), "morts": _lu.get_value("sante", "morts", 0)})
	var herboristerie := _monde.get_node_or_null("Herboristerie")
	var herbes_lues: Variant = _lu.get_value("monde", "herbes", {})   # (1.82.0) places fouillées
	if herboristerie != null and herbes_lues is Dictionary:
		herboristerie.call("reprendre", herbes_lues)
	var pierres := _monde.get_node_or_null("Pierres")
	var pierres_lues: Variant = _lu.get_value("monde", "pierres", {})   # (1.89.0) tuiles où l'on a ramassé des pierres
	if pierres != null and pierres_lues is Dictionary:
		pierres.call("reprendre", pierres_lues)
	var au_sol := _monde.get_node_or_null("AuSol")
	var au_sol_lu: Variant = _lu.get_value("monde", "au_sol", [])   # (1.90.0) objets lâchés par terre
	if au_sol != null and au_sol_lu is Array:
		au_sol.call("reprendre", au_sol_lu)
	var soins := _monde.get_node_or_null("Soins")
	if soins != null and _lu.has_section("soins"):    # (1.78.0) maux : brûlure, plaie, rhume
		soins.call("reprendre", {"maux": _lu.get_value("soins", "maux", {}), "proteges": _lu.get_value("soins", "proteges", {}), "exposition": _lu.get_value("soins", "exposition", 0.0)})
	var perdus := _monde.get_node_or_null("SacsPerdus")
	var sacs_lus: Variant = _lu.get_value("monde", "sacs_perdus", [])   # (1.53.0) sacs laissés à la mort
	if perdus != null and sacs_lus is Array:
		perdus.call("reprendre", sacs_lus)
	var fouilles := _monde.get_node_or_null("Fouilles")
	var vides_lus: Variant = _lu.get_value("monde", "fouilles", {})   # (1.56.0) meubles vidés, pas encore remplis
	if fouilles != null and vides_lus is Dictionary:
		fouilles.call("reprendre", vides_lus)
	var camps := _monde.get_node_or_null("Camps")
	var camps_lus: Variant = _lu.get_value("monde", "camps", {})   # (1.64.0) terroir épuisé et camps
	if camps != null and camps_lus is Dictionary:
		camps.call("reprendre", camps_lus)
	var abris := _monde.get_node_or_null("Abris")
	var abris_lus: Variant = _lu.get_value("monde", "abris", [])   # (1.57.0) abris de fortune
	if abris != null and abris_lus is Array:
		abris.call("reprendre", abris_lus)
	var terrassement := _monde.get_node_or_null("Terrassement")
	var terrassement_lu: Variant = _lu.get_value("monde", "terrassement", PackedInt32Array())   # (1.76.0) relief creusé, remblayé, nivelé
	if terrassement != null and terrassement_lu is PackedInt32Array:
		terrassement.call("reprendre", terrassement_lu)
	var refuges := _monde.get_node_or_null("Refuges")
	var refuges_lus: Variant = _lu.get_value("monde", "refuges", [])   # (1.88.0) refuges souterrains
	if refuges != null and refuges_lus is Array:
		refuges.call("reprendre", refuges_lus)
	var couchages := _monde.get_node_or_null("Couchages")
	var couchages_lus: Variant = _lu.get_value("monde", "couchages", [])   # (1.66.0) paillasses et sacs de couchage posés
	if couchages != null and couchages_lus is Array:
		couchages.call("reprendre", couchages_lus)
	for nom_noeud: String in ["Troncs", "Poses"]:         # (1.73.0) troncs au sol, objets posés
		var relu: Variant = _lu.get_value("monde", nom_noeud.to_lower(), [])
		var noeud := _monde.get_node_or_null(nom_noeud)
		if noeud != null and relu is Array:
			noeud.call("reprendre", relu)
	var jets := _monde.get_node_or_null("Jets")
	if jets != null:                                  # (1.88.0) jets de dés : option et statistiques
		jets.set("montrer", bool(_lu.get_value("reglages", "jets_visibles", false)))
		var stats_lues: Variant = _lu.get_value("metiers", "jets", {})
		if stats_lues is Dictionary:
			jets.call("reprendre", stats_lues)
	var competences := _monde.get_node_or_null("Competences")
	var niveaux_lus: Variant = _lu.get_value("metiers", "competences", {})   # (1.72.0) niveaux des métiers
	if competences != null and niveaux_lus is Dictionary:
		competences.call("reprendre", niveaux_lus)
	var outils := _monde.get_node_or_null("Outils")
	var usure_lue: Variant = _lu.get_value("metiers", "outils", {})          # (1.72.0) usure des outils entamés
	if outils != null and usure_lue is Dictionary:
		outils.call("reprendre", usure_lue, str(_lu.get_value("metiers", "main", "")))   # (1.88.0) outil en main
	var barricades := _monde.get_node_or_null("Barricades")
	var barricades_lues: Variant = _lu.get_value("monde", "barricades", [])   # (1.72.0) barricades posées
	if barricades != null and barricades_lues is Array:
		barricades.call("reprendre", barricades_lues)
	var torche := _monde.get_node_or_null("Torche")
	if torche != null:                                # (1.57.0) torche allumée : heure de fin (elle brûle aussi jeu fermé)
		torche.set("fin", float(_lu.get_value("corps", "torche", 0.0)))
		torche.set("reserve", float(_lu.get_value("corps", "torche_reserve", 0.0)))   # (1.71.0) torche entamée du sac
	var feux := _monde.get_node_or_null("Feux")
	var lus: Variant = _lu.get_value("monde", "feux", [])   # (1.43.0) feux de camp
	if feux != null and lus is Array:
		feux.call("reprendre", lus)
		var lues_suie: Variant = _lu.get_value("monde", "suie", [])   # (1.61.0) suie des plafonds
		if lues_suie is Array:
			feux.call("suie_reprendre", lues_suie)
	var sac := _monde.get_node_or_null("Sac")
	if sac != null and _lu.has_section("sac"):        # (1.41.0) contenu du sac (jeu/sac.gd)
		var contenu := {}
		for cle: String in _lu.get_section_keys("sac"):
			contenu[cle] = int(_lu.get_value("sac", cle))
		sac.call("reprendre", contenu)
	_joueur.vol = bool(_lu.get_value("joueur", "vol", false))
	if _joueur.vol:                                   # en vol : on le remet à son altitude une fois posé
		var y := float(_lu.get_value("joueur", "altitude", 0.0))
		while _joueur.gele:
			await get_tree().process_frame
		_joueur.position.y = maxf(_joueur.position.y, y)


func _process(delta: float) -> void:
	_attente += delta
	if _attente >= INTERVALLE:
		enregistrer()


## Écrit la sauvegarde (rien tant que le personnage attend son sol : sa position n'est pas encore vraie).
func enregistrer() -> void:
	_attente = 0.0
	if _joueur == null or _joueur.gele:
		return
	var f := ConfigFile.new()
	var p := _joueur.position
	var ll := GEO.lat_lon(p.x, p.z)                   # position réelle du personnage
	f.set_value("partie", "format", FORMAT)
	f.set_value("partie", "version", ProjectSettings.get_setting("application/config/version"))
	f.set_value("partie", "enregistree_utc", int(Time.get_unix_time_from_system()))   # pour info
	f.set_value("joueur", "lat", ll.x)
	f.set_value("joueur", "lon", ll.y)
	f.set_value("joueur", "altitude", p.y)
	f.set_value("joueur", "lacet", _joueur.rotation.y)
	f.set_value("joueur", "tangage", (_joueur.get_node("Tete") as Node3D).rotation.x)
	f.set_value("joueur", "vol", _joueur.vol)
	f.set_value("reglages", "vue_km", _monde.get_node("Horizon").distance / 1000.0)
	f.set_value("reglages", "foret_vitesse", float(_monde.get_node("Foret").get("vitesse")))   # vitesse du vieillissement des arbres
	var gouttes := _monde.get_node_or_null("Interface/Ecran/GouttesEcran")   # (1.74.0) effets d'écran de la pluie et de la neige
	if gouttes != null:
		f.set_value("reglages", "effets_ecran", bool(gouttes.get("actif")))
		f.set_value("reglages", "impacts_pluie", bool(_monde.get_node("Precipitations").get("impacts_actifs")))
	var survie := _monde.get_node_or_null("Survie")
	if survie != null:                                # faim, soif, fatigue (jeu/survie.gd)
		var besoins: Dictionary = survie.call("pour_sauvegarde")
		for cle: String in besoins.keys():
			f.set_value("corps", cle, float(besoins[cle]))
		var sommeil := _monde.get_node_or_null("Sommeil")
		f.set_value("corps", "couche", sommeil != null and bool(sommeil.get("couche")))   # (1.45.0) quitté endormi ?
	var corps := _monde.get_node_or_null("Joueur/Personnage")
	if corps != null:                                 # (1.79.0) visage : un entier par réglage
		var visage: Dictionary = corps.get("visage")
		for cle: String in visage:
			f.set_value("visage", cle, int(visage[cle]))
	f.set_value("monde", "format", FORMAT)            # place réservée aux changements du monde
	var objectifs := _monde.get_node_or_null("Objectifs")
	if objectifs != null:                             # (1.47.0) objectifs atteints, liste affichée ou non
		f.set_value("jeu", "objectifs", objectifs.call("pour_sauvegarde"))
		f.set_value("jeu", "objectifs_visibles", bool(objectifs.get("visible")))
	f.set_value("monde", "cueillies", CUEILLIES.places)   # (1.41.0) fruits cueillis, pas encore repoussés
	f.set_value("monde", "abattus", ABATTUS.places)       # (1.73.0) arbres abattus, pas encore repoussés
	for nom_noeud: String in ["Troncs", "Poses"]:         # (1.73.0) troncs au sol, objets posés (établi, portes…)
		var noeud := _monde.get_node_or_null(nom_noeud)
		if noeud != null:
			f.set_value("monde", nom_noeud.to_lower(), noeud.call("pour_sauvegarde"))
	var jets := _monde.get_node_or_null("Jets")
	if jets != null:                                  # (1.88.0)
		f.set_value("reglages", "jets_visibles", bool(jets.get("montrer")))
		f.set_value("metiers", "jets", jets.call("pour_sauvegarde"))
	var competences := _monde.get_node_or_null("Competences")
	if competences != null:                           # (1.72.0) niveaux des métiers
		f.set_value("metiers", "competences", competences.call("pour_sauvegarde"))
	var outils := _monde.get_node_or_null("Outils")
	if outils != null:                                # (1.72.0) usure des outils entamés
		f.set_value("metiers", "outils", outils.call("pour_sauvegarde"))
		f.set_value("metiers", "main", str(outils.get("main")))   # (1.88.0) outil en main
	var vetements := _monde.get_node_or_null("Vetements")
	if vetements != null:                             # (1.54.0) habits portés, habits du départ déjà donnés
		var v: Dictionary = vetements.call("pour_sauvegarde")
		f.set_value("vetements", "portes", v["portes"])
		f.set_value("vetements", "donnes", v["donnes"])
	var sante := _monde.get_node_or_null("Sante")
	if sante != null:                                 # (1.53.0) santé, refuge, nombre de morts
		var d: Dictionary = sante.call("pour_sauvegarde")
		for cle: String in d:
			f.set_value("sante", cle, d[cle])
	var humidite := _monde.get_node_or_null("Humidite")
	if humidite != null:                              # (1.55.0) mouillé, rangé avec la santé
		f.set_value("sante", "mouille", float(humidite.get("mouille")))
	var herboristerie := _monde.get_node_or_null("Herboristerie")
	if herboristerie != null:                         # (1.82.0) places d'herbes fouillées
		f.set_value("monde", "herbes", herboristerie.call("pour_sauvegarde"))
	var pierres := _monde.get_node_or_null("Pierres")
	if pierres != null:                               # (1.89.0) pierres ramassées
		f.set_value("monde", "pierres", pierres.call("pour_sauvegarde"))
	var au_sol := _monde.get_node_or_null("AuSol")
	if au_sol != null:                                # (1.90.0) objets lâchés
		f.set_value("monde", "au_sol", au_sol.call("pour_sauvegarde"))
	var soins := _monde.get_node_or_null("Soins")
	if soins != null:                                 # (1.78.0) maux
		var ds: Dictionary = soins.call("pour_sauvegarde")
		for cle: String in ds:
			f.set_value("soins", cle, ds[cle])
	var perdus := _monde.get_node_or_null("SacsPerdus")
	if perdus != null:                                # (1.53.0) sacs laissés à la mort
		f.set_value("monde", "sacs_perdus", perdus.call("pour_sauvegarde"))
	var fouilles := _monde.get_node_or_null("Fouilles")
	if fouilles != null:                              # (1.56.0) meubles vidés dans les bâtiments
		f.set_value("monde", "fouilles", fouilles.call("pour_sauvegarde"))
	var camps := _monde.get_node_or_null("Camps")
	if camps != null:                                 # (1.64.0) terroir épuisé et camps
		f.set_value("monde", "camps", camps.call("pour_sauvegarde"))
	var abris := _monde.get_node_or_null("Abris")
	if abris != null:                                 # (1.57.0) abris de fortune
		f.set_value("monde", "abris", abris.call("pour_sauvegarde"))
	var terrassement := _monde.get_node_or_null("Terrassement")
	if terrassement != null:                          # (1.76.0) relief travaillé à la pelle
		f.set_value("monde", "terrassement", terrassement.call("pour_sauvegarde"))
	var refuges := _monde.get_node_or_null("Refuges")
	if refuges != null:                               # (1.88.0) refuges souterrains
		f.set_value("monde", "refuges", refuges.call("pour_sauvegarde"))
	var couchages := _monde.get_node_or_null("Couchages")
	if couchages != null:                             # (1.66.0) couchages posés
		f.set_value("monde", "couchages", couchages.call("pour_sauvegarde"))
	var barricades := _monde.get_node_or_null("Barricades")
	if barricades != null:                            # (1.72.0) barricades posées
		f.set_value("monde", "barricades", barricades.call("pour_sauvegarde"))
	var torche := _monde.get_node_or_null("Torche")
	if torche != null:                                # (1.57.0) fin de la torche allumée (0 : aucune)
		f.set_value("corps", "torche", float(torche.get("fin")))
		f.set_value("corps", "torche_reserve", float(torche.get("reserve")))
	var feux := _monde.get_node_or_null("Feux")
	if feux != null:
		f.set_value("monde", "feux", feux.call("pour_sauvegarde"))   # (1.43.0) feux de camp (lieu, fin)
		f.set_value("monde", "suie", feux.call("suie_pour_sauvegarde"))   # (1.61.0) suie des plafonds
	var sac := _monde.get_node_or_null("Sac")
	if sac != null:                                   # (1.41.0) contenu du sac
		var contenu: Dictionary = sac.call("pour_sauvegarde")
		for cle: String in contenu:
			f.set_value("sac", cle, int(contenu[cle]))
	var tmp := CHEMIN + ".tmp"                        # on écrit à côté puis on remplace : jamais de fichier à moitié écrit
	if f.save(tmp) == OK:
		DirAccess.rename_absolute(ProjectSettings.globalize_path(tmp), ProjectSettings.globalize_path(CHEMIN))


func _notification(quoi: int) -> void:
	if quoi == NOTIFICATION_WM_CLOSE_REQUEST:         # fenêtre fermée
		enregistrer()


func _exit_tree() -> void:
	enregistrer()                                     # « Quitter le jeu » du menu, ou fin du jeu


# « sauvegarde » ou « sauvegarde oublier ».
func _cmd_sauvegarde(mots: PackedStringArray) -> String:
	if mots.size() == 1 and mots[0] == "oublier":
		DirAccess.remove_absolute(ProjectSettings.globalize_path(CHEMIN))
		set_process(false)                            # plus d'écriture automatique…
		_joueur = null                                # …ni en quittant, jusqu'à la fin de cette partie
		return "Sauvegarde effacée : le prochain lancement partira de la base (Canéjan)."
	if _joueur == null:
		return "Sauvegarde coupée pour cette partie (relance le jeu)."
	enregistrer()
	return "Partie enregistrée (" + ProjectSettings.globalize_path(CHEMIN) + ")."
