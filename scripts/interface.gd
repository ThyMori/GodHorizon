# Interface par-dessus le jeu : aide des touches (en haut à gauche)
# et version + images par seconde (en bas à gauche).
extends CanvasLayer

const AIDE := "Z Q S D : marcher · Maj : courir · Espace : sauter\nSouris ou flèches : regarder · F11 : plein écran · Échap : libérer la souris"
const AIDE_PAUSE := "Clique dans la fenêtre pour reprendre"

var _aide: Label        # texte d'aide
var _version: Label     # texte de version
var _temps := 0.0       # secondes écoulées depuis le lancement


func _ready() -> void:
	_aide = _creer_etiquette(18)       # aide en taille 18
	_aide.position = Vector2(16, 12)   # en haut à gauche
	_aide.text = AIDE
	_version = _creer_etiquette(14)    # version en petit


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
	_version.text = "v%s · %d i/s" % [version, Engine.get_frames_per_second()]
	_version.position = Vector2(16, get_viewport().get_visible_rect().size.y - 30)    # toujours en bas
	if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:    # souris libérée : jeu « en pause »
		_aide.text = AIDE_PAUSE
		_aide.modulate.a = 1.0                           # bien visible
	else:
		_aide.text = AIDE
		# Visible 8 secondes, puis s'efface en 2 secondes.
		_aide.modulate.a = clampf(1.0 - (_temps - 8.0) / 2.0, 0.0, 1.0)
