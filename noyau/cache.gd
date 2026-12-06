# Cache sur le disque : relief (user://tuiles), carte terre / mer (user://cotes) et lacs (user://lacs), rivières (user://rivieres), tuiles vectorielles OSM (user://osm), sol réel (user://sol) des zones visitées,
# gardés pour revenir hors ligne sans rien retélécharger. Pour qu'il ne grossisse pas sans fin :
# taille maximale réglable (2 Go par défaut) et, si on le veut, oubli des zones pas visitées depuis
# N jours. On efface d'abord les zones visitées il y a le plus longtemps ; jamais celle où l'on est.
# Une « zone » = une case de 1° (environ 110 × 80 km en France). Commande de console « cache ».
extends Node

const GEO := preload("res://noyau/geo.gd")              # lieu de départ (avant que le monde donne le lieu)
const REGLAGES := "user://cache.cfg"                   # réglages et dates de visite des zones
const DOSSIERS := ["user://tuiles/", "user://cotes/", "user://lacs/", "user://rivieres/", "user://osm/", "user://sol/"]  # ce qui est gardé (et peut être purgé)
const ZONE := 1.0                                      # côté d'une zone (degrés)
const MAX_GO := 2.0                                    # taille maximale par défaut (Go)
const VERIFIER := 10.0                                 # la zone du personnage est notée toutes les 10 s

var lieu := Vector2.ZERO                               # lieu du personnage (réglé par le monde)
var max_go := MAX_GO                                   # taille maximale (Go)
var age_jours := 0                                     # oublier les zones pas visitées depuis N jours (0 = jamais)
var dernier_bilan := ""                                # résultat de la dernière purge (affiché par « cache »)

var _visites := {}                                     # "lat_lon" de la zone → instant unix de la dernière visite
var _attente := 0.0                                    # minuterie de la visite
var _tache := -1                                       # purge en cours dans un fil (-1 = aucune)
var _resultat: Array = [""]                            # le fil y dépose son bilan


func _ready() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(REGLAGES) == OK:                       # réglages et visites gardés
		max_go = float(cfg.get_value("reglages", "max_go", MAX_GO))
		age_jours = int(cfg.get_value("reglages", "age_jours", 0))
		for z: String in cfg.get_section_keys("visites") if cfg.has_section("visites") else PackedStringArray():
			_visites[z] = int(cfg.get_value("visites", z, 0))
	purger()                                           # au lancement, dans un fil (le jeu ne fige pas)


func _process(delta: float) -> void:
	_attente -= delta
	if _attente <= 0.0 and lieu != Vector2.ZERO:
		_attente = VERIFIER
		var z := zone(lieu.x, lieu.y)
		var avant: int = _visites.get(z, 0)
		var maintenant := int(Time.get_unix_time_from_system())
		_visites[z] = maintenant
		if maintenant - avant > 3600:                  # au plus une écriture par heure et par zone
			_enregistrer()
	if _tache >= 0 and WorkerThreadPool.is_task_completed(_tache):
		WorkerThreadPool.wait_for_task_completion(_tache)
		_tache = -1
		dernier_bilan = str(_resultat[0])


## Nom de la zone d'un lieu, « 44_-1 » (latitude et longitude arrondies vers le bas au degré).
static func zone(lat: float, lon: float) -> String:
	return "%d_%d" % [floori(lat / ZONE), floori(lon / ZONE)]


## Zone d'un fichier du cache d'après son nom ; "" si on ne sait pas (fichier jamais purgé par zone).
static func zone_fichier(dossier: String, nom: String) -> String:
	var m := nom.get_basename().split("_")
	if (dossier.ends_with("tuiles/") or dossier.ends_with("osm/")) and m.size() == 3:   # « z_x_y » : centre de la tuile
		var n := float(1 << m[0].to_int())
		var lon := (m[1].to_int() + 0.5) / n * 360.0 - 180.0
		var lat := rad_to_deg(atan(sinh(PI * (1.0 - 2.0 * (m[2].to_int() + 0.5) / n))))
		return zone(lat, lon)
	if (dossier.ends_with("cotes/") or dossier.ends_with("lacs/") or dossier.ends_with("rivieres/") or dossier.ends_with("sol/")) and m.size() == 3:    # « v1_i_j » : case de 0,05°
		return zone((m[1].to_int() + 0.5) * 0.05, (m[2].to_int() + 0.5) * 0.05)
	return ""


## Lance la purge dans un fil : zones trop vieilles, puis les moins récemment visitées jusqu'à la taille maximale.
func purger() -> void:
	if _tache >= 0:
		return                                         # déjà en cours
	var visites := _visites.duplicate()                # copie : le fil ne touche pas aux données du jeu
	var ou := lieu if lieu != Vector2.ZERO else GEO.origine   # au lancement : le lieu sauvegardé
	var ici := zone(ou.x, ou.y)
	var max_octets := int(max_go * 1e9)
	var age := age_jours
	var resultat := _resultat
	_tache = WorkerThreadPool.add_task(func() -> void:
		resultat[0] = _purger(visites, ici, max_octets, age))


## Taille et contenu du cache (lu tout de suite : quelques dixièmes de seconde pour un gros cache).
func bilan() -> String:
	var fichiers := _lister()
	var total := 0
	var zones := {}
	for f: Array in fichiers:
		total += int(f[1])
		zones[f[2]] = true
	var texte := "Cache : %s pour %d fichiers, %d zone(s) de 1°. Maximum %s Go%s." % [_taille(total), fichiers.size(), zones.size(), _nombre(max_go), "" if age_jours <= 0 else ", zones oubliées après %d jours sans visite" % age_jours]
	if _tache >= 0:
		texte += "\nPurge en cours…"
	elif dernier_bilan != "":
		texte += "\nDernière purge : " + dernier_bilan
	return texte


## Change la taille maximale (Go) et la garde.
func regler_max(go: float) -> void:
	max_go = maxf(go, 0.1)
	_enregistrer()


## Change l'âge au-delà duquel une zone non visitée est oubliée (0 = jamais) et le garde.
func regler_age(jours: int) -> void:
	age_jours = maxi(jours, 0)
	_enregistrer()


func _enregistrer() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("reglages", "max_go", max_go)
	cfg.set_value("reglages", "age_jours", age_jours)
	for z: String in _visites:
		cfg.set_value("visites", z, _visites[z])
	cfg.save(REGLAGES)


# (Fil possible) Tous les fichiers du cache : [chemin, taille, zone, date de dernière modification].
static func _lister() -> Array:
	var fichiers: Array = []
	for dossier: String in DOSSIERS:
		var d := DirAccess.open(dossier)
		if d == null:
			continue
		for nom: String in d.get_files():
			if nom.ends_with(".cfg"):
				continue                               # niveaux des lacs et profils des rivières : petits, jamais purgés
			var chemin := dossier + nom
			var f := FileAccess.open(chemin, FileAccess.READ)
			var taille := 0 if f == null else int(f.get_length())
			fichiers.append([chemin, taille, zone_fichier(dossier, nom), int(FileAccess.get_modified_time(chemin))])
	return fichiers


# (Fil) Efface ce qui dépasse ; renvoie le bilan en une ligne.
static func _purger(visites: Dictionary, ici: String, max_octets: int, age_jours: int) -> String:
	var fichiers := _lister()
	var total := 0
	for f: Array in fichiers:
		total += int(f[1])
		# Date de la dernière visite de la zone du fichier ; sinon, date du fichier.
		f.append(int(visites.get(f[2], f[3])))
	fichiers.sort_custom(func(a: Array, b: Array) -> bool: return int(a[4]) < int(b[4]))   # plus vieilles visites d'abord
	var limite := int(Time.get_unix_time_from_system()) - age_jours * 86400
	var effaces := 0
	var liberes := 0
	for f: Array in fichiers:
		if str(f[2]) == ici:
			continue                                   # jamais la zone où l'on est
		var trop_vieux := age_jours > 0 and int(f[4]) < limite
		if not trop_vieux and total <= max_octets:
			continue                                   # ni trop vieux, ni de place à faire
		if DirAccess.remove_absolute(str(f[0])) == OK:
			total -= int(f[1])
			liberes += int(f[1])
			effaces += 1
	if effaces == 0:
		return "rien à effacer (%s)." % _taille(total)
	return "%d fichier(s) effacé(s), %s libérés ; reste %s." % [effaces, _taille(liberes), _taille(total)]


# « 1,2 Go », « 350 Mo ».
static func _taille(octets: int) -> String:
	if octets >= 1000000000:
		return "%s Go" % _nombre(octets / 1e9)
	return "%d Mo" % roundi(octets / 1e6)


# Nombre à la française, une décimale au plus.
static func _nombre(v: float) -> String:
	return str(int(v)) if is_equal_approx(v, roundf(v)) else ("%.1f" % v).replace(".", ",")
