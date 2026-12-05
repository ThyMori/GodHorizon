# Interface par-dessus le jeu : aide des touches (en haut à gauche)
# météo du moment, version et images par seconde (en bas à gauche).
extends CanvasLayer

const AIDE := "Z Q S D : marcher · Maj : sprint · Espace : sauter · Ctrl : s'accroupir (double appui : rester accroupi) · F : ouvrir, allumer · O : vue 1re / 3e personne · L : lampe torche · B : retour à bord du voilier\nTab : inventaire · 1 à 5 : objets de la ceinture\nSouris ou flèches : regarder · Alt maintenu : regarder autour · F11 : plein écran · Échap : libérer la souris\nH : avancer d'une heure (test) · Maj + H : reculer d'une heure · M : carte (téléportation) · T : météo de test · G : grossir la houle · F3 : mesures\nE : monter dans l'eVTOL ou en descendre · en vol : Z Q S D pencher, Espace monter, C descendre, souris tourner"
const ASTRO := preload("res://scripts/astro.gd")   # noms des directions
const BOUSSOLE := preload("res://scripts/boussole.gd")  # bandeau de boussole
const ESSAIS := preload("res://scripts/essais_rendu.gd")   # Alt + touches 1 à 9 et 0 : couper les effets
const INVENTAIRE := preload("res://scripts/inventaire.gd")   # ce que porte le joueur
const ECRAN_INVENTAIRE := preload("res://scripts/ecran_inventaire.gd")   # écran de l'inventaire (Tab)
const ECRAN_METEO := preload("res://scripts/ecran_meteo.gd")   # gouttes et flocons sur l'écran
const CARTE := preload("res://scripts/carte.gd")   # carte et téléportation
const VOYANT := preload("res://scripts/voyant.gd") # rond vert / orange / rouge : météo réelle ou non
const AIDE_PAUSE := "Clique dans la fenêtre pour reprendre"

var _aide: Label        # texte d'aide
var _version: Label     # texte de version
var _meteo_texte: Label # ligne météo, au-dessus de la version
var _boussole: Control  # boussole en haut au centre
var _carte: Control     # carte (touche M)
var _essais: Node       # essais de vitesse (Alt + touches 1 à 9 et 0)
## Ce que porte le joueur (inventaire.gd) : sac, équipement, ceinture.
var inventaire: Node
var _ecran_inventaire: Control   # écran de l'inventaire, et ceinture en bas quand il est fermé
## Gouttes et flocons sur l'écran (réglés par ambiance.gd).
var ecran_meteo: ColorRect
var _mesures: Label     # mesures de performance (touche F3)
var _voyant: Control    # rond d'état de la connexion, à gauche de la version
var _indice: Label      # action possible là où l'on regarde (« F : ouvrir la descente »), au centre
var _temps := 0.0       # secondes écoulées depuis le lancement


func _ready() -> void:
	ecran_meteo = ECRAN_METEO.new()    # en premier : les textes restent par-dessus les gouttes
	add_child(ecran_meteo)
	_aide = _creer_etiquette(18)       # aide en taille 18
	_aide.position = Vector2(16, 12)   # en haut à gauche
	_aide.text = AIDE
	_version = _creer_etiquette(14)    # version en petit
	_voyant = VOYANT.new()             # rond d'état de la météo réelle
	_voyant.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_voyant)
	_meteo_texte = _creer_etiquette(15)  # météo, juste au-dessus
	_boussole = BOUSSOLE.new()         # boussole en haut au centre
	_boussole.mouse_filter = Control.MOUSE_FILTER_IGNORE  # ne gêne pas la souris
	add_child(_boussole)
	_mesures = _creer_etiquette(14)    # mesures, cachées au départ
	_indice = _creer_etiquette(17)     # action possible, sous le centre de l'écran
	_mesures.visible = false
	_essais = ESSAIS.new()
	add_child(_essais)
	inventaire = INVENTAIRE.new()      # données de l'inventaire (sauvegardées à part)
	inventaire.name = "Inventaire"
	add_child(inventaire)
	_ecran_inventaire = ECRAN_INVENTAIRE.new()   # avant la carte : la carte passe par-dessus
	_ecran_inventaire.inventaire = inventaire
	add_child(_ecran_inventaire)
	_carte = CARTE.new()               # carte, cachée au départ
	add_child(_carte)


## Vrai quand la carte est affichée.
func carte_ouverte() -> bool:
	return _carte != null and _carte.visible


# Crée un texte lisible sur tous les fonds (contour sombre).
func _creer_etiquette(taille: int) -> Label:
	var e := Label.new()
	e.add_theme_font_size_override("font_size", taille)                  # taille du texte
	e.add_theme_constant_override("outline_size", 5)                     # épaisseur du contour
	e.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.6))  # contour noir translucide
	add_child(e)
	return e


func _process(delta: float) -> void:
	_temps += delta
	var version: String = ProjectSettings.get_setting("application/config/version")  # lue dans project.godot
	var etat := _etat_connexion()                        # [couleur, texte]
	_voyant.couleur = etat[0]
	_version.text = "v%s · %d i/s · %s" % [version, Engine.get_frames_per_second(), etat[1]]
	var bas := get_viewport().get_visible_rect().size.y
	_voyant.position = Vector2(23, bas - 20)             # en bas à gauche, devant la version
	_version.position = Vector2(36, bas - 30)            # toujours en bas
	_meteo_texte.position = Vector2(16, bas - 54)        # juste au-dessus
	_meteo_texte.text = _texte_meteo()
	if _mesures.visible:
		_mesures.position = Vector2(16, bas - 190)       # au-dessus de la ligne météo
		_mesures.text = _texte_mesures()
	_boussole.cap = _cap()                               # direction du regard
	var voilier = get_parent().get_node_or_null("Voilier")      # le voilier (sans type : on appelle son script)
	_indice.text = voilier.action_visee() if voilier != null and not _carte.visible else ""
	var ecran := get_viewport().get_visible_rect().size
	_indice.position = Vector2((ecran.x - _indice.get_minimum_size().x) * 0.5, ecran.y * 0.5 + 40.0)   # centré, sous le viseur
	_boussole.visible = not _carte.visible               # la carte a sa propre aide en haut
	_aide.visible = not _carte.visible and not _ecran_inventaire.ouvert   # l'inventaire a sa propre aide
	if get_parent().en_chargement:                       # le sol réel n'est pas encore arrivé
		_aide.text = "Chargement du relief réel : " + get_parent().nom_lieu + "…"
		_aide.modulate.a = 1.0
		_temps = 0.0                                     # l'aide des touches s'affichera ensuite
	elif Input.mouse_mode != Input.MOUSE_MODE_CAPTURED and not _ecran_inventaire.ouvert:  # souris libérée : jeu « en pause »
		_aide.text = AIDE_PAUSE
		_aide.modulate.a = 1.0                           # bien visible
	else:
		_aide.text = AIDE
		# Visible 8 secondes, puis s'efface en 2 secondes.
		_aide.modulate.a = clampf(1.0 - (_temps - 8.0) / 2.0, 0.0, 1.0)


# Ligne météo : « Lannion · 23 h 59 (test +2 h) · 9 °C · vent d'ouest 6 m/s · nuages 80 % · pluie · mer 1,2 m, 9 s · eau 13 °C · marée +1,8 m ↑ ».
func _texte_meteo() -> String:
	var monde := get_parent()
	var temps = monde.get_node("Temps")
	var m = monde.get_node("Meteo")
	var t: String = _position(monde) + " · " + temps.heure_locale_texte() + " · " + temps.heure_tu_texte()   # heure du lieu et temps universel
	if temps.decalage_heures != 0:                                   # heure de test
		t += " (test %+d h)" % temps.decalage_heures
	t += " · %d °C" % roundi(m.temperature)
	var dir: String = ASTRO.nom_direction(m.vent_provenance)
	var de := "d'" if dir.begins_with("e") or dir.begins_with("o") else "de "   # « d'ouest », « de nord-est »
	t += " · vent " + de + dir + " %d m/s" % roundi(m.vent_vitesse)
	t += " · nuages %d %%" % roundi(m.nuages * 100.0)
	if m.pluie > 0.02:
		t += " · neige" if m.neige else " · pluie"
	if m.orage:
		t += " · orage"
	if m.rafales > m.vent_vitesse + 3.0:                             # rafales nettement plus fortes que le vent moyen
		t += " · rafales %d m/s" % roundi(m.rafales)
	if m.brouillard > 0.3:
		t += " · brouillard"
	var amb = monde.get_node("Ambiance_meteo")
	t += " · " + _texte_lune(amb.part_lune, amb.lune_croissante)       # phase de la vraie Lune
	if not amb.climat.is_empty():
		t += " · climat " + amb.climat["nom"] + " (" + amb.climat["code"] + ")"   # climat de Köppen du lieu
	t += (" · mer %.1f m, %d s" % [m.vagues_hauteur * m.facteur_houle, roundi(m.houle_periode * pow(m.facteur_houle, 0.35))]).replace(".", ",")   # hauteur des vagues, période de la houle
	if not is_nan(m.temperature_mer):
		t += " · eau %d °C" % roundi(m.temperature_mer)               # température de la mer
	if m.maree_reelle:
		t += (" · marée %+.1f m %s" % [m.niveau_mer, "↑" if m.maree_montante else "↓"]).replace(".", ",")   # niveau et sens
	if m.courant_vitesse > 0.1:
		t += (" · courant %.1f nœud" % (m.courant_vitesse * 1.944)).replace(".", ",")   # 1 m/s = 1,944 nœud
	t += " · " + _source_relief(monde)
	var j: Vector3 = monde.get_node("Joueur").global_position
	t += " · " + monde.get_node("Occupation").etat_texte(j.x, j.z)   # forêts et champs réels ou non
	if monde.get_node("Joueur").nage:
		t += " · à la nage"                                          # le joueur nage
	var evtol = monde.get_node_or_null("Evtol")
	if evtol != null and evtol.texte() != "":
		t = evtol.texte() + " · " + t                                # en tête : « E : monter » ou vitesse et hauteur
	var son = monde.get_node_or_null("Son")
	if son != null and son.coupe:
		t += " · son coupé (V)"                                      # rappel : le son est coupé
	if m.mode_test != 0:
		t += " · MÉTÉO DE TEST : " + m.NOMS_TEST[m.mode_test] + " (T)"
	if m.facteur_houle != 1.0:
		t += (" · HOULE ×%.1f (G)" % m.facteur_houle).replace(".", ",")
	return t


# État de la connexion à la météo réelle : [couleur du rond, texte court à côté de la version].
func _etat_connexion() -> Array:
	var m = get_parent().get_node("Meteo")
	var vert := Color(0.30, 0.85, 0.35)
	var orange := Color(0.98, 0.65, 0.15)
	var rouge := Color(0.92, 0.25, 0.22)
	if m.mode_test != 0:
		return [orange, "météo de test (T pour revenir à la réelle)"]
	if not m.temps_reel:
		if m.erreur == "":
			return [Color(0.6, 0.6, 0.6), "météo : en attente de la première réponse"]
		return [rouge, "météo simulée, pas de connexion (" + m.erreur + ")"]   # cause affichée pour chercher la panne
	if m.erreur != "":
		var minutes := roundi((Time.get_ticks_msec() / 1000.0 - m.derniere_reponse) / 60.0)
		return [orange, "connexion perdue (%s), météo réelle d'il y a %d min" % [m.erreur, minutes]]
	if not m.mer_reelle or m.erreur_mer != "":
		return [orange, "météo réelle, mer simulée" + ((" (" + m.erreur_mer + ")") if m.erreur_mer != "" else "")]
	return [vert, "météo réelle"]


# Nom de la phase de la Lune : « pleine lune », « lune croissante 40 % »…
func _texte_lune(part: float, croissante: bool) -> String:
	if part < 0.03:
		return "nouvelle lune"
	if part > 0.97:
		return "pleine lune"
	return "lune %s %d %%" % ["croissante" if croissante else "décroissante", roundi(part * 100.0)]


# Position du joueur en latitude / longitude : « 48,7312° N 3,4598° O ».
func _position(monde: Node) -> String:
	var p: Vector3 = monde.get_node("Joueur").global_position
	var ll: Vector2 = monde.get_node("Terrain").lat_lon(p.x, p.z)
	var texte := "%.4f° %s %.4f° %s" % [absf(ll.x), "N" if ll.x >= 0.0 else "S", absf(ll.y), "E" if ll.y >= 0.0 else "O"]
	return texte.replace(".", ",")


# Direction du regard en degrés : 0 = nord (vers -z), 90 = est (+x), 180 = sud, 270 = ouest.
func _cap() -> float:
	var camera := get_viewport().get_camera_3d()          # caméra du joueur
	if camera == null:
		return 0.0
	var devant := -camera.global_transform.basis.z         # vers où regarde la caméra
	return fposmod(rad_to_deg(atan2(devant.x, -devant.z)), 360.0)   # angle depuis le nord, sens des aiguilles


# Dit si le sol sous le joueur vient des tuiles réelles ou du relief de secours.
func _source_relief(monde: Node) -> String:
	var p: Vector3 = monde.get_node("Joueur").global_position
	return "relief réel" if monde.get_node("Terrain").est_reel(p.x, p.z) else "relief de secours (tuiles absentes)"


# F3 affiche ou cache les mesures de performance.
func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_F3:
		_mesures.visible = not _mesures.visible


# Mesures utiles pour trouver ce qui ralentit : temps de calcul, dessin, quantité de géométrie.
func _texte_mesures() -> String:
	var t := "Image : %.1f ms (image entière côté processeur %.1f ms, physique %.1f ms)\n" % [
		1000.0 / maxf(1.0, Engine.get_frames_per_second()),
		Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0, Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0]
	t += "Appels de dessin : %d · objets : %d · triangles : %d k\n" % [
		Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME),
		Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME) / 1000]
	t += "Mémoire vidéo : %d Mo · nœuds : %d\n" % [Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576, Performance.get_monitor(Performance.OBJECT_NODE_COUNT)]
	t += get_parent().get_node("Terrain").etat_texte() + "\n"  # morceaux de terrain construits / en attente
	t += _essais.texte()                                  # effets allumés ou coupés
	return t
