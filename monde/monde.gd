# Chef d'orchestre de la scène : relie les parties entre elles, pose le joueur quand le sol
# est prêt, gère la téléportation et déclare les commandes de console du monde et du temps.
extends Node3D

const GEO := preload("res://noyau/geo.gd")             # latitude / longitude ↔ mètres
const PROFIL := preload("res://noyau/profil.gd")       # tailles des zones selon le déplacement

@onready var _joueur: CharacterBody3D = $Joueur
@onready var _sol: Node3D = $Sol
@onready var _mer: Node3D = $Mer                       # mer visible (vagues, marée)
@onready var _etat_mer: Node = $EtatMer                # état réel de la mer
@onready var _cotes: Node = $Cotes                      # carte terre / mer (trait de côte)
@onready var _temps: Node = $Temps
@onready var _tuiles: Node = $Tuiles
@onready var _meteo: Node = $Meteo
@onready var _console: Control = $Interface/Console
@onready var _menu: Control = $Interface/Menu
@onready var _carte: Control = $Interface/Carte
@onready var _horizon: MeshInstance3D = $Horizon
@onready var _camera: Camera3D = $Joueur/Tete/Camera3D
@onready var _ambiance: Environment = ($Ambiance as WorldEnvironment).environment

const VUE_DEPART := 30.0                                 # distance de vue au lancement (km)


func _ready() -> void:
	_sol.cible = _joueur                                 # le sol se construit autour du joueur
	_joueur.mer = _mer                                   # le joueur nage dans la mer
	_cotes.case_prete.connect(func(_k: Vector2i) -> void:
		_sol.refaire_tout()                              # une carte terre / mer arrive : le sol en tient compte
		$Horizon.refaire())
	_horizon.sol = _sol                                  # l'horizon lit l'altitude et la zone du sol proche
	_horizon.cible = _joueur
	regler_vue(VUE_DEPART)                               # distance de vue, brume, mer, caméra
	$Interface/Ecran.monde = self                        # l'écran lit l'état du monde
	_console.ouverte_change.connect(_fenetre_change)     # console ouverte : le joueur ne bouge plus
	_menu.ouvert_change.connect(_fenetre_change)
	_carte.ouvert_change.connect(_fenetre_change)
	_declarer_commandes()
	_poser_joueur()                                      # attend le sol, puis pose le joueur


# Console ou menu ouvert : le joueur ignore le clavier.
func _fenetre_change(_ouvert: bool) -> void:
	_joueur.commandes_actives = not (_console.ouverte() or _menu.visible or _carte.visible)


func _process(_delta: float) -> void:
	_temps.lieu = GEO.lat_lon(_joueur.position.x, _joueur.position.z)   # l'heure locale est celle du lieu du personnage
	_meteo.lieu = _temps.lieu                            # la météo aussi
	_etat_mer.lieu = _temps.lieu                         # et l'état de la mer
	_cotes.lieu = _temps.lieu                            # et la carte terre / mer autour de lui


# Fige le joueur au point x = 0, z = 0 jusqu'à ce que le sol y soit construit, puis le pose dessus.
func _poser_joueur() -> void:
	_joueur.gele = true
	_joueur.position = Vector3(0.0, 2000.0, 0.0)         # en l'air, en attendant
	while not _sol.pret_en(0.0, 0.0):
		await get_tree().process_frame                   # on réessaie à l'image suivante
	_joueur.position = Vector3(0.0, maxf(_sol.hauteur(0.0, 0.0), 0.0) + 1.0, 0.0)  # au-dessus du sol (ou de la mer)
	_joueur.gele = false


## Distance de vue en km : bord de l'horizon, brume, taille de la mer, portée de la caméra.
func regler_vue(km: float) -> void:
	var d := km * 1000.0                                 # en mètres
	_horizon.regler_distance(d)
	_ambiance.fog_depth_begin = d * 0.3                  # la brume commence à 30 % de la distance…
	_ambiance.fog_depth_end = d                          # …et cache tout au bord
	_camera.far = d * 1.05                               # au-delà, rien n'est dessiné
	_mer.regler_distance(d)                              # la mer couvre toute la vue


## Téléporte le joueur à une latitude / longitude : ce lieu devient l'origine du monde.
func teleporter(lat: float, lon: float) -> void:
	GEO.origine = Vector2(lat, lon)
	_sol.vider()                                         # tout le sol sera refait autour du nouveau lieu
	_horizon.vider()                                     # l'horizon aussi
	_tuiles.oublier_echecs()                             # on redemande les tuiles qui avaient échoué
	_poser_joueur()


# Commandes de console du monde, du joueur et du temps.
func _declarer_commandes() -> void:
	_console.ajouter("tp", "tp <lat> <lon> ou tp <lieu> : se téléporter (lieux : " + ", ".join(GEO.LIEUX.keys()) + ")", _cmd_tp)
	_console.ajouter("carte", "ouvre la carte du monde (clic sur un lieu pour s'y téléporter)", func(_m: PackedStringArray) -> String:
		_ouvrir_carte.call_deferred()                    # après la commande : la console se ferme, la carte s'ouvre
		return "Ouverture de la carte…")
	_console.ajouter("base", "retour à la base (Canéjan)", func(_m: PackedStringArray) -> String:
		teleporter(GEO.BASE.x, GEO.BASE.y)
		return "Retour à la base.")
	_console.ajouter("position", "affiche la position du joueur", func(_m: PackedStringArray) -> String:
		var p := _joueur.position
		return "%s, altitude %.1f m (x %.0f, z %.0f)" % [GEO.texte(GEO.lat_lon(p.x, p.z)), p.y, p.x, p.z])
	_console.ajouter("vol", "vol libre oui/non (Espace monte, Ctrl descend, Maj ×5)", func(_m: PackedStringArray) -> String:
		_joueur.vol = not _joueur.vol
		return "Vol libre " + ("activé." if _joueur.vol else "coupé."))
	_console.ajouter("vue", "vue <km> : distance de vue (3 à 200 ; 30 au départ) ; vue : distance actuelle", _cmd_vue)
	_console.ajouter("courbure", "Terre ronde ou plate au loin (oui/non)", func(_m: PackedStringArray) -> String:
		var m_h: ShaderMaterial = _horizon.material_override
		var oui: bool = not m_h.get_shader_parameter("courbure")
		m_h.set_shader_parameter("courbure", oui)
		_mer.regler_courbure(oui)
		_sol.regler_courbure(oui)
		return "Courbure de la Terre : " + ("oui." if oui else "non (Terre plate)."))
	_console.ajouter("temps", "temps : heure du jeu ; temps +2 / -1,5 : avancer ou reculer (heures) ; temps 18:30 : régler l'heure du jour ; reel : revenir", _cmd_temps)
	_console.ajouter("vitesse", "vitesse <n> : le temps passe n fois plus vite (1 = réel, 60 = 1 min par seconde)", _cmd_vitesse)
	_console.ajouter("reel", "retour à l'heure réelle, vitesse normale", func(_m: PackedStringArray) -> String:
		_temps.revenir_au_reel()
		return "Heure réelle : " + _temps.heure_locale_texte())
	_console.ajouter("meteo", "meteo : temps qu'il fait ; meteo pluie / neige / orage / brouillard / clair : météo de test ; meteo reel : retour au vrai ; meteo maj : redemander", _cmd_meteo)
	_console.ajouter("profil", "profil : tailles des zones calculées ; profil a_pied / cheval / voiture / paquebot : essayer un autre profil de déplacement", _cmd_profil)
	_console.ajouter("cotes", "cotes : où en est la carte terre / mer (trait de côte d'OpenStreetMap) ; ici terre ou mer", func(_m: PackedStringArray) -> String:
		return _cotes.detail())
	_console.ajouter("reseau", "état de la connexion : relief, trait de côte, météo, mer (le voyant en bas à gauche le résume)", func(_m: PackedStringArray) -> String:
		return preload("res://interface/voyant.gd").detail(self))
	_console.ajouter("cote", "comme « cotes »", func(_m: PackedStringArray) -> String:
		return _cotes.detail())
	_console.ajouter("mer", "mer : état de la mer (houle, marée, eau) ; mer calme / forte / tempete : mer de test ; mer reel : retour au vrai ; mer maj : redemander", _cmd_mer)
	_console.ajouter("hors_ligne", "fait comme s'il n'y avait pas d'Internet (oui/non)", func(_m: PackedStringArray) -> String:
		_tuiles.hors_ligne = not _tuiles.hors_ligne
		_meteo.hors_ligne = _tuiles.hors_ligne           # la météo aussi n'utilise plus que ce qu'elle a gardé
		_etat_mer.hors_ligne = _tuiles.hors_ligne        # et l'état de la mer
		_cotes.hors_ligne = _tuiles.hors_ligne           # et le trait de côte
		if not _tuiles.hors_ligne:
			_tuiles.oublier_echecs()                     # réseau revenu : on redemande ce qui manquait
		return "Hors ligne : " + ("oui (seules les tuiles et la météo déjà gardées servent ; essaie « tp » vers un lieu jamais visité)." if _tuiles.hors_ligne else "non.")
	)


# Ferme la console puis ouvre la carte.
func _ouvrir_carte() -> void:
	if _console.ouverte():
		_console.basculer()
	_carte.ouvrir()


# Lit un nombre tapé à la française ou à l'anglaise (« 44,76 » ou « 44.76 »).
static func _nombre(mot: String) -> float:
	return mot.replace(",", ".").to_float()


# « tp 44,76 -0,64 » ou « tp lannion ».
func _cmd_tp(mots: PackedStringArray) -> String:
	if mots.size() == 1 and GEO.LIEUX.has(mots[0].to_lower()):
		var lieu: Vector2 = GEO.LIEUX[mots[0].to_lower()]
		teleporter(lieu.x, lieu.y)
		return "Téléportation : %s (%s)" % [mots[0], GEO.texte(lieu)]
	if mots.size() != 2 or not mots[0].replace(",", ".").is_valid_float() or not mots[1].replace(",", ".").is_valid_float():
		return "Utilisation : tp <latitude> <longitude> (ex. tp 44,76 -0,64) ou tp <lieu>."
	var lat := _nombre(mots[0])
	var lon := _nombre(mots[1])
	if absf(lat) > 85.0 or absf(lon) > 180.0:
		return "Latitude entre -85 et 85, longitude entre -180 et 180."
	teleporter(lat, lon)
	return "Téléportation : " + GEO.texte(Vector2(lat, lon))


# « temps », « temps +2 », « temps -1,5 », « temps 18:30 ».
func _cmd_temps(mots: PackedStringArray) -> String:
	if mots.is_empty():
		return "%s %s, %s, %s, vitesse ×%s" % [_temps.date_locale_texte(), _temps.heure_locale_texte(), _temps.fuseau_texte(), _temps.heure_utc_texte(), (str(int(_temps.vitesse)) if _temps.vitesse == floorf(_temps.vitesse) else str(_temps.vitesse))]
	var m := mots[0]
	if m.contains(":") or m.contains("h"):               # heure à régler : « 18:30 » ou « 18h30 »
		var morceaux := m.replace("h", ":").split(":")
		var voulu := morceaux[0].to_int() * 3600 + (morceaux[1].to_int() * 60 if morceaux.size() > 1 else 0)
		var d := Time.get_datetime_dict_from_unix_time(int(_temps.maintenant()) + _temps.ecart_local())
		var actuel: int = d["hour"] * 3600 + d["minute"] * 60 + d["second"]
		_temps.avancer(voulu - actuel)                   # même jour du lieu du personnage (en avant ou en arrière)
		return "Il est %s le %s (temps de test, « reel » pour revenir)" % [_temps.heure_locale_texte(), _temps.date_locale_texte()]
	if not m.replace(",", ".").is_valid_float():
		return "Utilisation : temps, temps +2, temps -1,5 ou temps 18:30."
	_temps.avancer(_nombre(m) * 3600.0)
	return "Il est %s le %s (temps de test, « reel » pour revenir)" % [_temps.heure_locale_texte(), _temps.date_locale_texte()]


# « meteo », « meteo pluie »…, « meteo reel », « meteo maj ».
func _cmd_meteo(mots: PackedStringArray) -> String:
	if mots.is_empty():
		return _meteo.detail()
	var m := mots[0].to_lower()
	if m in ["pluie", "neige", "orage", "brouillard", "clair"]:
		_meteo.test = m
		return "Météo de test : %s (« meteo reel » pour revenir)." % m
	if m == "reel":
		_meteo.test = ""
		return "Retour à la météo réelle."
	if m == "maj":
		_meteo.demander()
		return "Météo redemandée à Open-Meteo…" if not _meteo.hors_ligne else "Hors ligne : rien à demander."
	return "Utilisation : meteo, meteo pluie|neige|orage|brouillard|clair, meteo reel, meteo maj."


# « mer », « mer calme|forte|tempete », « mer reel », « mer maj ».
func _cmd_mer(mots: PackedStringArray) -> String:
	if mots.is_empty():
		return _etat_mer.detail()
	var m := mots[0].to_lower()
	if m in ["calme", "forte", "tempete"]:
		_etat_mer.test = m
		return "Mer de test : %s (« mer reel » pour revenir)." % m
	if m == "reel":
		_etat_mer.test = ""
		return "Retour à la mer réelle."
	if m == "maj":
		_etat_mer.demander()
		return "État de la mer redemandé à Open-Meteo Marine…" if not _etat_mer.hors_ligne else "Hors ligne : rien à demander."
	return "Utilisation : mer, mer calme|forte|tempete, mer reel, mer maj."


# « profil voiture » : change les tailles des zones calculées (sol fin, préchargement, vagues).
func _cmd_profil(mots: PackedStringArray) -> String:
	if not mots.is_empty() and not PROFIL.choisir(mots[0].to_lower()):
		return "Profils : " + ", ".join(PROFIL.PROFILS.keys()) + "."
	var p: Dictionary = PROFIL.PROFILS[PROFIL.actuel]  # réglages du profil en cours
	return "Profil %s : sol fin sur %d morceau(x) de 256 m autour de toi, sol jusqu'à %d morceaux, préchargement %d s devant, mer à vagues %d m (vagues jusqu'à %d m)." % [
		PROFIL.actuel, int(p["rayon_fin"]), int(p["rayon"]), int(p["avance"]), int(p["mer"]), int(p["vagues_fin"])]


# « vue 60 ».
func _cmd_vue(mots: PackedStringArray) -> String:
	if mots.is_empty():
		return "Distance de vue : %d km." % roundi(_horizon.distance / 1000.0)
	if mots.size() != 1 or not mots[0].replace(",", ".").is_valid_float():
		return "Utilisation : vue <km> (ex. vue 60)."
	var km := clampf(_nombre(mots[0]), 3.0, 200.0)
	regler_vue(km)
	return "Distance de vue : %d km (l'horizon se recalcule en quelques secondes)." % roundi(km)


# « vitesse 60 ».
func _cmd_vitesse(mots: PackedStringArray) -> String:
	if mots.size() != 1 or not mots[0].replace(",", ".").is_valid_float():
		return "Utilisation : vitesse <n> (1 = temps réel)."
	var v := clampf(_nombre(mots[0]), 0.0, 100000.0)
	_temps.regler_vitesse(v)
	return "Le temps passe ×%s." % mots[0]
