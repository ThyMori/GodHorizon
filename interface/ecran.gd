# Textes posés sur l'image du jeu : en bas à gauche la version, le lieu, l'heure et les images
# par seconde ; au centre le message de chargement tant que le sol n'est pas prêt.
extends Control

const CHARTE := preload("res://interface/charte.gd")   # couleurs et polices
const GEO := preload("res://noyau/geo.gd")             # position en latitude / longitude

var monde: Node                                          # le nœud Monde (lit joueur, temps, sol, tuiles)
var _bas: Label                                          # ligne du bas
var _centre: Label                                       # message de chargement


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)   # couvre tout l'écran
	mouse_filter = Control.MOUSE_FILTER_IGNORE           # les clics traversent
	_bas = _texte(15)
	_bas.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT, Control.PRESET_MODE_MINSIZE, 12)  # coin bas gauche, marge 12
	_bas.grow_vertical = Control.GROW_DIRECTION_BEGIN    # le texte grandit vers le haut
	_centre = _texte(22)
	_centre.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_centre.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_centre.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER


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
	var lignes := PackedStringArray()
	var heure: String = "%s  %s  %s  ·  %s" % [temps.date_locale_texte(), temps.heure_locale_texte(), temps.fuseau_texte(), temps.heure_utc_texte()]
	if not temps.est_reel():                             # temps avancé ou accéléré : on le dit
		heure += "  (temps de test ×%s)" % _nombre(temps.vitesse)
	lignes.append(heure)
	lignes.append(monde.get_node("Meteo").texte())     # temps qu'il fait (réel, gardé, simulé ou de test)
	lignes.append("%s   altitude %d m" % [GEO.texte(GEO.lat_lon(p.x, p.z)), roundi(p.y)])
	var etat := "%d i/s" % Engine.get_frames_per_second()
	if tuiles.hors_ligne:
		etat += "   HORS LIGNE (essai)"
	lignes.append("v%s   %s   ² console   Échap menu" % [ProjectSettings.get_setting("application/config/version"), etat])
	_bas.text = "\n".join(lignes)
	# Message de chargement tant que le joueur attend son sol.
	if joueur.get("gele"):                           # le joueur attend son sol
		var av: Vector2i = monde.get_node("Sol").avancement()
		_centre.text = "Chargement du relief réel…\n%d tuiles attendues, %d morceaux prêts" % [tuiles.en_attente(), av.x]
	else:
		_centre.text = ""


# Nombre à la française (virgule), sans décimale s'il est rond.
func _nombre(v: float) -> String:
	return str(int(v)) if v == floorf(v) else ("%.2f" % v).replace(".", ",")
