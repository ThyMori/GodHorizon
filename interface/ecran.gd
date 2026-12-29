# Textes posés sur l'image du jeu : en bas à gauche la version, le lieu, l'heure et les images
# par seconde ; au centre le message de chargement tant que le sol n'est pas prêt.
extends Control

const CHARTE := preload("res://interface/charte.gd")   # couleurs et polices
const GEO := preload("res://noyau/geo.gd")             # position en latitude / longitude
const TOUCHES := preload("res://joueur/touches.gd")    # verrou de course (allure par défaut)
const SENSATIONS := preload("res://noyau/sensations.gd")   # (1.88.0) comment se sent le personnage, en mots
const SURVIE := preload("res://jeu/survie.gd")         # (1.88.0) niveaux des jauges

var monde: Node                                          # le nœud Monde (lit joueur, temps, sol, tuiles)
var _bas: Label                                          # ligne du bas
var _centre: Label                                       # message de chargement
var _sous_l_eau: ColorRect                               # voile bleu-vert quand la caméra est sous la mer
var _voyant: Control                                     # rond vert / orange / rouge de la connexion
var _jauges: Control                                     # faim, soif, fatigue en bas à droite
var _indice: Label                                       # (1.41.0) « E : cueillir… » sous le centre de l'écran
var _objectifs: Control                                  # (1.47.0) objectifs en haut à gauche
var _nuit: ColorRect                                     # (1.45.0) voile sombre pendant le sommeil


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)   # couvre tout l'écran
	mouse_filter = Control.MOUSE_FILTER_IGNORE           # les clics traversent
	add_child(preload("res://interface/gouttes_ecran.gd").new())   # (1.74.0) gouttes de pluie et flocons sur l'objectif (sous tous les textes)
	_sous_l_eau = ColorRect.new()                        # créé en premier : il reste sous les textes
	_sous_l_eau.color = Color(0.08, 0.22, 0.26, 0.72)
	_sous_l_eau.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_sous_l_eau.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_sous_l_eau.visible = false
	add_child(_sous_l_eau)
	_nuit = ColorRect.new()                              # (1.45.0) yeux fermés : l'écran s'assombrit
	_nuit.color = Color(CHARTE.FOND.r, CHARTE.FOND.g, CHARTE.FOND.b, 0.8)
	_nuit.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_nuit.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_nuit.visible = false
	add_child(_nuit)
	_bas = _texte(15)
	_bas.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT, Control.PRESET_MODE_MINSIZE, 12)  # coin bas gauche, marge 12
	_bas.grow_vertical = Control.GROW_DIRECTION_BEGIN    # le texte grandit vers le haut
	_bas.offset_left = 30                                # place pour le voyant à gauche de la dernière ligne
	_voyant = preload("res://interface/voyant.gd").new()
	add_child(_voyant)
	_voyant.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_voyant.position = Vector2(12, get_viewport_rect().size.y - 12 - 16)   # recalé à chaque image (taille de la fenêtre)
	_jauges = preload("res://interface/jauges.gd").new()
	add_child(_jauges)
	_objectifs = preload("res://interface/objectifs.gd").new()
	add_child(_objectifs)
	_centre = _texte(22)
	_centre.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_centre.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_centre.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_indice = _texte(18)
	_indice.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_indice.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_indice.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_indice.offset_top = 70.0                            # un peu sous le centre (le viseur, les messages)
	_indice.offset_bottom = 100.0


# Crée un texte avec ombre, à la police de la charte.
func _texte(taille: int) -> Label:
	var l := Label.new()
	l.add_theme_font_override("font", CHARTE.texte())
	l.add_theme_font_size_override("font_size", taille)
	l.add_theme_color_override("font_color", CHARTE.TEXTE)
	l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.7))
	l.add_theme_constant_override("shadow_offset_x", 1)
	l.add_theme_constant_override("shadow_offset_y", 1)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(l)
	return l


func _process(_delta: float) -> void:
	if monde == null:
		return
	var joueur: Node3D = monde.get_node("Joueur")
	var temps = monde.get_node("Temps")
	var tuiles = monde.get_node("Tuiles")
	var p := joueur.position
	_voyant.monde = monde
	_jauges.survie = monde.get_node_or_null("Survie")      # besoins du corps (jeu/survie.gd)
	_jauges.sante = monde.get_node_or_null("Sante")        # (1.53.0) santé (jeu/sante.gd)
	_jauges.humidite = monde.get_node_or_null("Humidite")  # (1.55.0) mouillé (jeu/humidite.gd)
	_jauges.visible = not joueur.get("gele")              # pas pendant le chargement
	var objectifs := monde.get_node_or_null("Objectifs")   # (1.47.0)
	_objectifs.objectifs = objectifs
	_objectifs.visible = objectifs != null and bool(objectifs.get("visible")) and not joueur.get("gele")
	_voyant.position = Vector2(12, size.y - 12 - 16)      # au niveau de la ligne de la version
	var camera := get_viewport().get_camera_3d()
	_sous_l_eau.visible = camera != null and monde.get_node("Mer").sous_l_eau(camera.global_position)
	var lignes := PackedStringArray()
	var heure: String = "%s  %s  %s  ·  %s" % [temps.date_locale_texte(), temps.heure_locale_texte(), temps.fuseau_texte(), temps.heure_utc_texte()]
	if not temps.est_reel():                             # temps avancé ou accéléré : on le dit EN TÊTE de ligne
		heure = "TEMPS DE TEST%s (« reel » pour revenir)   %s" % ["" if temps.vitesse == 1.0 else " ×" + _nombre(temps.vitesse), heure]
	lignes.append(heure)
	var chaleur := monde.get_node_or_null("Chaleur")     # (1.53.0) température ressentie au lieu du personnage
	lignes.append(monde.get_node("Meteo").texte() + ("" if chaleur == null else " · " + str(chaleur.texte())))   # temps qu'il fait
	lignes.append(_sensations(monde, joueur))             # (1.88.0) « Tu te sens : j'ai froid, j'ai soif »
	var adresses := monde.get_node_or_null("Adresses")
	var adresse := "" if adresses == null else str(adresses.get("ici"))   # (1.48.0) « 12, rue Victor-Hugo »
	lignes.append("%s%s   altitude %d m   %s" % [adresse + "   " if adresse != "" else "", GEO.texte(GEO.lat_lon(p.x, p.z)), roundi(p.y), _allure(joueur)])
	var etat := "%d i/s" % Engine.get_frames_per_second()
	if tuiles.hors_ligne:
		etat += "   HORS LIGNE (essai)"
	elif _voyant.etat == 1:
		etat += "   chargement… %d %%" % _voyant.pourcentage   # relief, côte, météo et mer réunis
	lignes.append("v%s   %s   ² console   Échap menu" % [ProjectSettings.get_setting("application/config/version"), etat])
	_bas.text = "\n".join(lignes)
	# Message de chargement tant que le joueur attend son sol.
	if joueur.get("gele"):                           # le joueur attend son sol
		var av: Vector2i = monde.get_node("Sol").avancement()
		_centre.text = "Chargement du relief réel…\n%d tuiles attendues, %d morceaux prêts" % [tuiles.en_attente(), av.x]
	else:
		_centre.text = str(monde.get("avertissement"))   # message passager (mur invisible…), "" sinon
	var sac := monde.get_node_or_null("Interface/FenetreSac")
	if sac != null and sac.visible:
		_centre.text = ""                                # fenêtre du sac ouverte : elle a ses propres messages
	var cueillette := monde.get_node_or_null("Cueillette")
	var boire := monde.get_node_or_null("Boire")
	var indice := "" if cueillette == null else str(cueillette.get("indice"))   # (1.41.0) fruit à cueillir ici
	var perdus := monde.get_node_or_null("SacsPerdus")
	if perdus != null and str(perdus.get("indice")) != "":
		indice = str(perdus.get("indice"))               # (1.53.0) son sac laissé à la mort passe avant tout
	for nom_noeud: String in ["Poses", "Troncs", "Abattage", "Terrassement", "Refuges", "Voilier"]:   # (1.73.0) porte à ouvrir, tronc à travailler, arbre à abattre
		var travailleur := monde.get_node_or_null(nom_noeud)
		if indice == "" and travailleur != null:
			indice = str(travailleur.get("indice"))
	var miroirs := monde.get_node_or_null("Miroirs")
	if indice == "" and miroirs != null:
		indice = str(miroirs.get("indice"))              # (1.79.0) se regarder dans un miroir (avant le meuble dessous)
	var fouilles := monde.get_node_or_null("Fouilles")
	if indice == "" and fouilles != null:
		indice = str(fouilles.get("indice"))             # (1.56.0) meuble à fouiller dans un bâtiment
	var feux := monde.get_node_or_null("Feux")
	if indice == "" and feux != null:
		indice = str(feux.get("indice"))                 # (1.43.0) feu à entretenir
	if indice == "" and boire != null:
		indice = str(boire.get("indice"))                # (1.42.0) sinon : eau à boire (ou eau de mer)
	var barricades := monde.get_node_or_null("Barricades")
	if indice == "" and barricades != null:
		indice = str(barricades.get("indice"))           # (1.72.0) renforcer ou défaire une barricade
	var camps := monde.get_node_or_null("Camps")
	if indice == "" and camps != null:
		indice = str(camps.get("indice"))                # (1.65.0) entretenir le camp
	var herboristerie := monde.get_node_or_null("Herboristerie")
	if indice == "" and herboristerie != null:
		indice = str(herboristerie.get("indice"))        # (1.82.0) fouiller les herbes (dernier recours de E)
	var sommeil := monde.get_node_or_null("Sommeil")
	if sommeil != null and (indice == "" or bool(sommeil.get("couche"))):
		indice = str(sommeil.get("indice"))              # (1.45.0) se coucher à l'abri, ou « tu dors »
	_nuit.visible = sommeil != null and bool(sommeil.get("couche"))   # écran assombri pendant le sommeil
	_indice.text = "" if joueur.get("gele") else indice


# (1.88.0) Ligne « Tu te sens : … » d'après les jauges, la mouille et les maux.
func _sensations(monde_: Node, joueur: Node3D) -> String:
	var survie := monde_.get_node_or_null("Survie")
	if survie == null:
		return ""
	var niveaux := {}
	var valeurs: Dictionary = survie.get("valeurs")
	for b: String in ["faim", "soif", "fatigue", "froid"]:
		niveaux[b] = SURVIE.niveau(float(valeurs.get(b, 0.0)))
	var chaleur := monde_.get_node_or_null("Chaleur")
	var humidite := monde_.get_node_or_null("Humidite")
	var soins := monde_.get_node_or_null("Soins")
	var maux: Dictionary = {} if soins == null else soins.get("maux")
	return "Tu te sens : " + SENSATIONS.texte(niveaux, chaleur != null and bool(chaleur.call("trop_chaud")),
		0.0 if humidite == null else float(humidite.get("mouille")), maux, str(joueur.get("allure")) == "sommeil")


# Nombre à la française (virgule), sans décimale s'il est rond.
# Allure du joueur en clair : ce qu'il fait, et ce qu'il fera en avançant (verrou de course).
func _allure(joueur: Node3D) -> String:
	var a := str(joueur.get("allure"))
	var noms := {"marche": "tu marches", "course": "tu cours", "sprint": "tu sprintes", "discrétion": "discrétion",
		"nage": "tu nages", "vol": "vol libre", "sommeil": "tu dors"}
	var texte: String = noms.get(a, "arrêté")
	if a == "" and joueur.get("discretion"):
		texte = "accroupi"                               # discrétion à l'arrêt
	if joueur.get("avance_auto"):
		texte += " (avance auto)"
	if a in ["", "marche", "course"]:
		texte += "   ·   allure : " + ("course" if TOUCHES.toujours_courir else "marche")   # état du verrou (Verr. Maj)
	return texte


func _nombre(v: float) -> String:
	return str(int(v)) if v == floorf(v) else ("%.2f" % v).replace(".", ",")
