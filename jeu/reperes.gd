# Repères personnels (1.43.0) : des traces de passage posées par Thierry là où il est allé dans la vraie vie
# (« mon hôtel », « le théâtre »…). Chacun garde un nom, sa latitude / longitude, son altitude et sa date de pose.
# Dans le monde : un piquet à fanion ambre et, au-dessus, son nom et sa distance, lisibles à travers les murs
# jusqu'à la distance « reperes » du profil. Sur la carte : un point ambre cliquable (téléportation).
# Gardés dans leur propre fichier, user://reperes.cfg, écrit à chaque changement : « sauvegarde oublier »
# (retour à la base) ne les efface pas. Touche B : poser ou modifier (interface/fenetre_repere.gd).
extends Node3D

const GEO := preload("res://noyau/geo.gd")               # latitude / longitude ↔ mètres
const PROFIL := preload("res://noyau/profil.gd")         # distance où les repères se voient
const CHARTE := preload("res://interface/charte.gd")     # couleur des repères, police

const FICHIER := "user://reperes.cfg"                    # fichier des repères (séparé de la sauvegarde)
const RAYON_MODIFIER := 15.0                             # à moins de 15 m d'un repère, B le modifie au lieu d'en poser un autre
const RAYON_TERRE := 6371000.0                           # rayon moyen de la Terre (m), pour les distances lointaines

## Les repères : chacun un dictionnaire {nom, lat, lon, alt, pose (secondes UTC)}, dans l'ordre de pose.
var liste: Array[Dictionary] = []
## Vrai : piquets et noms affichés dans le monde (commande « reperes non / oui »).
var montres := true

var _joueur: CharacterBody3D                              # le personnage
var _piquets: Array[Node3D] = []                          # un piquet par repère, même ordre que la liste
var _origine_vue := Vector2.INF                           # origine du monde lors du dernier placement des piquets
var _attente := 0.0                                       # secondes avant la prochaine mise à jour des distances


func _ready() -> void:
	_joueur = get_parent().get_node("Joueur")
	charger()
	var console: Node = get_parent().get_node("Interface/Console")
	console.ajouter("repere", "repere <nom> : pose un repère ici (comme la touche B) ; repere : le repère le plus proche", _cmd_repere)
	console.ajouter("reperes", "reperes : la liste (numéro, nom, date, distance) ; reperes aller <n|nom> : y aller ; reperes effacer <n|nom> ; reperes renommer <n> <nom> ; reperes non / oui : cacher / montrer dans le monde", _cmd_reperes)


# --- Logique pure (sans accès au jeu) ---

## Distance (m) entre deux points de la Terre (latitude, longitude en degrés), par la formule de haversine.
static func distance(a: Vector2, b: Vector2) -> float:
	var p1 := deg_to_rad(a.x)                             # latitudes en radians
	var p2 := deg_to_rad(b.x)
	var dp := p2 - p1                                     # écart de latitude
	var dl := deg_to_rad(b.y - a.y)                       # écart de longitude
	var h := sin(dp * 0.5) * sin(dp * 0.5) + cos(p1) * cos(p2) * sin(dl * 0.5) * sin(dl * 0.5)
	return 2.0 * RAYON_TERRE * asin(sqrt(clampf(h, 0.0, 1.0)))


## Distance lisible : « 35 m », « 1,2 km », « 840 km ».
static func texte_distance(m: float) -> String:
	if m < 1000.0:
		return "%d m" % roundi(m)                         # en mètres sous le kilomètre
	if m < 10000.0:
		return ("%.1f km" % (m / 1000.0)).replace(".", ",")   # une décimale, virgule à la française
	return "%d km" % roundi(m / 1000.0)                   # au-delà, en kilomètres ronds


## Mot simplifié pour chercher : minuscules, sans accents (« Théâtre » → « theatre »).
static func simplifier(t: String) -> String:
	var s := t.to_lower().strip_edges()
	var accents := {"à": "a", "â": "a", "ä": "a", "é": "e", "è": "e", "ê": "e", "ë": "e", "î": "i", "ï": "i",
		"ô": "o", "ö": "o", "ù": "u", "û": "u", "ü": "u", "ç": "c", "œ": "oe", "æ": "ae", "ÿ": "y"}
	for a: String in accents:
		s = s.replace(a, str(accents[a]))                 # chaque lettre accentuée devient la lettre simple
	return s


## Rang (0…) du repère désigné par un numéro (1…) ou un bout de nom ; -1 si aucun.
## Un nom exact gagne sur un nom qui ne fait que contenir le mot cherché.
static func trouver(reperes: Array[Dictionary], mot: String) -> int:
	if mot.is_valid_int():
		var n := mot.to_int() - 1                         # numéros affichés à partir de 1
		return n if n >= 0 and n < reperes.size() else -1
	var cherche := simplifier(mot)
	if cherche == "":
		return -1
	var partiel := -1                                     # premier repère qui contient le mot
	for i: int in reperes.size():
		var nom := simplifier(str(reperes[i]["nom"]))
		if nom == cherche:
			return i                                      # nom exact : trouvé
		if partiel < 0 and nom.contains(cherche):
			partiel = i
	return partiel


## Rang du repère le plus proche d'une latitude / longitude, à moins de « rayon » mètres ; -1 si aucun.
static func plus_proche(reperes: Array[Dictionary], ll: Vector2, rayon: float) -> int:
	var meilleur := -1
	var d_min := rayon
	for i: int in reperes.size():
		var d := distance(ll, Vector2(float(reperes[i]["lat"]), float(reperes[i]["lon"])))
		if d <= d_min:
			d_min = d
			meilleur = i
	return meilleur


## Date de pose lisible, en heure UTC (« 09/12/2026 »).
static func texte_date(secondes: int) -> String:
	var d := Time.get_datetime_dict_from_unix_time(secondes)
	return "%02d/%02d/%04d" % [int(d["day"]), int(d["month"]), int(d["year"])]


# --- Fichier ---

## Lit les repères gardés (aucun si le fichier n'existe pas encore).
func charger() -> void:
	liste.clear()
	var f := ConfigFile.new()
	if f.load(FICHIER) != OK:
		return
	var lus: Variant = f.get_value("reperes", "liste", [])
	if lus is Array:
		for r: Variant in (lus as Array):
			if r is Dictionary and (r as Dictionary).has("lat") and (r as Dictionary).has("lon"):
				liste.append((r as Dictionary).duplicate())   # repère valable : gardé
	montres = bool(f.get_value("reglages", "montres", true))
	_origine_vue = Vector2.INF                            # piquets à refaire


## Écrit les repères tout de suite (écriture à côté puis remplacement : jamais de fichier à moitié écrit).
func enregistrer() -> void:
	var f := ConfigFile.new()
	f.set_value("reperes", "format", 1)                  # numéro du format, pour plus tard
	f.set_value("reperes", "liste", liste)
	f.set_value("reglages", "montres", montres)
	var tmp := FICHIER + ".tmp"
	if f.save(tmp) == OK:
		DirAccess.rename_absolute(ProjectSettings.globalize_path(tmp), ProjectSettings.globalize_path(FICHIER))


# --- Actions ---

## Latitude / longitude du personnage.
func position_joueur() -> Vector2:
	return GEO.lat_lon(_joueur.global_position.x, _joueur.global_position.z)


## Rang du repère à moins de 15 m du personnage (celui que B modifie), -1 sinon.
func proche_du_joueur() -> int:
	return plus_proche(liste, position_joueur(), RAYON_MODIFIER)


## Pose un repère un pas devant le personnage (on le voit tout de suite) ; renvoie son rang.
func poser(nom: String) -> int:
	var devant := -_joueur.global_transform.basis.z       # direction où regarde le personnage
	devant.y = 0.0
	var p := _joueur.global_position + devant.normalized() * 1.2   # 1,2 m devant ses pieds
	var ll := GEO.lat_lon(p.x, p.z)
	liste.append({"nom": nom.strip_edges(), "lat": ll.x, "lon": ll.y,
		"alt": _joueur.global_position.y,                 # hauteur de ses pieds (étage compris)
		"pose": int(Time.get_unix_time_from_system())})   # date réelle de la pose
	enregistrer()
	_origine_vue = Vector2.INF                            # piquets à refaire
	return liste.size() - 1


## Change le nom d'un repère.
func renommer(i: int, nom: String) -> void:
	liste[i]["nom"] = nom.strip_edges()
	enregistrer()
	_origine_vue = Vector2.INF


## Efface un repère.
func effacer(i: int) -> void:
	liste.remove_at(i)
	enregistrer()
	_origine_vue = Vector2.INF


## Téléporte le personnage sur un repère ; "" si c'est fait, sinon la raison du refus.
func aller(i: int) -> String:
	return str(get_parent().teleporter(float(liste[i]["lat"]), float(liste[i]["lon"])))


# --- Affichage dans le monde ---

func _process(delta: float) -> void:
	if GEO.origine != _origine_vue:
		_refaire_piquets()                                # téléportation ou liste changée : piquets replacés
	_attente -= delta
	if _attente > 0.0:
		return
	_attente = 0.5                                        # deux fois par seconde suffit pour les distances
	var portee := PROFIL.valeur("reperes")                # au-delà, le repère ne se montre pas
	var ici := _joueur.global_position
	for i: int in _piquets.size():
		var p := _piquets[i]
		var d := Vector2(p.position.x - ici.x, p.position.z - ici.z).length()   # distance à plat
		p.visible = montres and d <= portee
		if p.visible:
			var etiquette := p.get_node("Nom") as Label3D
			etiquette.text = str(liste[i]["nom"]) + "\n" + texte_distance(d)   # nom puis distance


# Recrée un piquet par repère, placé d'après l'origine actuelle du monde.
func _refaire_piquets() -> void:
	_origine_vue = GEO.origine
	for p: Node3D in _piquets:
		p.queue_free()
	_piquets.clear()
	for r: Dictionary in liste:
		var piquet := _piquet()
		var xz := GEO.xz(float(r["lat"]), float(r["lon"]))   # position dans le monde actuel
		piquet.position = Vector3(xz.x, float(r["alt"]), xz.y)
		add_child(piquet)
		_piquets.append(piquet)
	_attente = 0.0                                        # distances écrites tout de suite


# Un piquet greybox : mât fin, fanion ambre, nom au-dessus (toujours face à la caméra, visible à travers les murs).
func _piquet() -> Node3D:
	var racine := Node3D.new()
	var bois := StandardMaterial3D.new()
	bois.albedo_color = CHARTE.REPERE_MAT                 # mât : bois sombre
	var mat := MeshInstance3D.new()
	var cylindre := CylinderMesh.new()
	cylindre.top_radius = 0.035                           # mât de 7 cm
	cylindre.bottom_radius = 0.035
	cylindre.height = 2.6                                 # dont 30 cm enfoncés (le sol simplifié varie)
	cylindre.radial_segments = 6
	cylindre.material = bois
	mat.mesh = cylindre
	mat.position.y = 1.0                                  # pied à -0,3 m, sommet à 2,3 m
	racine.add_child(mat)
	var tissu := StandardMaterial3D.new()
	tissu.albedo_color = CHARTE.REPERE                    # fanion : ambre
	tissu.emission_enabled = true                         # un peu lumineux : se voit la nuit
	tissu.emission = CHARTE.REPERE
	tissu.emission_energy_multiplier = 0.4
	tissu.cull_mode = BaseMaterial3D.CULL_DISABLED        # visible des deux côtés
	var fanion := MeshInstance3D.new()
	var boite := BoxMesh.new()
	boite.size = Vector3(0.55, 0.35, 0.02)                # fanion de 55 × 35 cm
	boite.material = tissu
	fanion.mesh = boite
	fanion.position = Vector3(0.3, 2.1, 0.0)              # accroché en haut du mât
	racine.add_child(fanion)
	var nom := Label3D.new()
	nom.name = "Nom"
	nom.font = CHARTE.texte_moyen()
	nom.font_size = 40
	nom.outline_size = 12                                 # contour sombre : lisible sur tous les fonds
	nom.modulate = CHARTE.REPERE
	nom.outline_modulate = Color(0.0, 0.0, 0.0, 0.8)
	nom.billboard = BaseMaterial3D.BILLBOARD_ENABLED      # toujours face à la caméra
	nom.fixed_size = true                                 # même taille à l'écran, de près comme de loin
	nom.pixel_size = 0.0008                               # taille à l'écran
	nom.no_depth_test = true                              # visible à travers murs et relief (pour retrouver le lieu)
	nom.render_priority = 10                              # dessiné par-dessus le reste
	nom.position.y = 2.8                                  # au-dessus du fanion
	racine.add_child(nom)
	return racine


# --- Console ---

# Une ligne de la liste : « 2. Le théâtre · 09/12/2026 · 1,2 km ».
func _ligne(i: int, ici: Vector2) -> String:
	var r := liste[i]
	var d := distance(ici, Vector2(float(r["lat"]), float(r["lon"])))
	return "%d. %s · %s · %s" % [i + 1, str(r["nom"]), texte_date(int(r.get("pose", 0))), texte_distance(d)]


# « repere Mon hôtel » : pose ; « repere » : le plus proche.
func _cmd_repere(mots: PackedStringArray) -> String:
	if mots.is_empty():
		if liste.is_empty():
			return "Aucun repère. Touche B (ou « repere <nom> ») pour en poser un ici."
		var ici := position_joueur()
		return "Le plus proche : " + _ligne(plus_proche(liste, ici, INF), ici)
	var i := poser(" ".join(mots))
	return "Repère posé : " + _ligne(i, position_joueur())


# « reperes », « reperes aller 2 », « reperes effacer hotel », « reperes renommer 2 Le théâtre », « reperes non ».
func _cmd_reperes(mots: PackedStringArray) -> String:
	if mots.is_empty():
		if liste.is_empty():
			return "Aucun repère. Touche B (ou « repere <nom> ») pour en poser un ici."
		var ici := position_joueur()
		var lignes: Array[String] = []
		for i: int in liste.size():
			lignes.append(_ligne(i, ici))
		return "\n".join(lignes)
	var action := mots[0].to_lower()
	if action == "non" or action == "oui":
		montres = action == "oui"
		enregistrer()
		_attente = 0.0
		return "Repères " + ("montrés" if montres else "cachés") + " dans le monde (toujours sur la carte)."
	if mots.size() < 2:
		return "Utilisation : reperes aller <n|nom>, reperes effacer <n|nom>, reperes renommer <n> <nom>, reperes non / oui."
	var i := trouver(liste, mots[1] if action == "renommer" else " ".join(mots.slice(1)))
	if i < 0:
		return "Aucun repère « %s ». Tape « reperes » pour la liste." % " ".join(mots.slice(1))
	var nom := str(liste[i]["nom"])
	match action:
		"aller":
			var refus := aller(i)
			return "Téléportation : " + nom if refus == "" else refus
		"effacer":
			effacer(i)
			return "Repère effacé : " + nom
		"renommer":
			if mots.size() < 3:
				return "Utilisation : reperes renommer <n> <nouveau nom>."
			renommer(i, " ".join(mots.slice(2)))
			return "Repère renommé : %s → %s" % [nom, str(liste[i]["nom"])]
	return "Utilisation : reperes aller <n|nom>, reperes effacer <n|nom>, reperes renommer <n> <nom>, reperes non / oui."
