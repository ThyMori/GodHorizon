# Jauges des besoins du corps (santé, puis faim, soif, fatigue, froid) en bas à droite de l'écran : une barre
# par besoin qui se remplit quand il monte, grise tant que ça va, ambre quand il est fort
# (plus de sprint), rouge à bout (marche seule). Créées par ecran.gd, lues dans le nœud Survie.
extends Control

const CHARTE := preload("res://interface/charte.gd")   # couleurs et polices
const SURVIE := preload("res://jeu/survie.gd")         # liste des besoins, noms, seuils

const LARGEUR := 150.0                                 # longueur d'une barre (pixels)
const HAUTEUR := 6.0                                   # épaisseur d'une barre
const ECART := 22.0                                    # distance entre deux lignes
const MARGE := 14.0                                    # marge au bord de l'écran
const COLONNE := 62.0                                  # place du nom à gauche de la barre

## Le nœud Survie (réglé par ecran.gd) ; rien n'est dessiné sans lui.
var survie: Node = null
## (1.53.0) Le nœud Sante (réglé par ecran.gd) : une barre de plus, en haut, pleine quand tout va.
var sante: Node = null
## (1.55.0) Le nœud Humidite (réglé par ecran.gd) : barre « Mouillé » en bas.
var humidite: Node = null


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE         # les clics traversent


func _process(_delta: float) -> void:
	var n := SURVIE.BESOINS.size() + (1 if sante != null else 0) + (1 if humidite != null else 0)
	size = Vector2(COLONNE + LARGEUR, ECART * n)
	position = get_parent().size - size - Vector2(MARGE, MARGE)   # coin bas droit, recalé à chaque image
	queue_redraw()                                     # les valeurs bougent un peu à chaque image


func _draw() -> void:
	if survie == null:
		return
	var police := CHARTE.texte()
	var valeurs: Dictionary = survie.get("valeurs")
	var y := 0.0
	if sante != null:                                  # (1.53.0) santé en premier
		var s := clampf(float(sante.get("sante")), 0.0, 1.0)
		var c := CHARTE.JAUGE_DANGER if s <= 0.25 else (CHARTE.JAUGE_ALERTE if s <= 0.5 else CHARTE.JAUGE_SANTE)
		_barre(police, y, "Santé", s, c)
		y += ECART
	for b: String in SURVIE.BESOINS:
		var x := clampf(float(valeurs.get(b, 0.0)), 0.0, 1.0)
		_barre(police, y, str(SURVIE.NOMS[b]), x, _couleur(x))
		y += ECART
	if humidite != null:                               # (1.55.0) mouillé en dernier
		var m := clampf(float(humidite.get("mouille")), 0.0, 1.0)
		_barre(police, y, "Mouillé", m, CHARTE.JAUGE_ALERTE if m >= 0.7 else CHARTE.JAUGE_MOUILLE)


# Dessine une ligne : nom à gauche, barre remplie à la part x dans la couleur c.
func _barre(police: Font, y: float, nom: String, x: float, c: Color) -> void:
	draw_string(police, Vector2(1, y + 13), nom, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(0, 0, 0, 0.7))   # ombre
	draw_string(police, Vector2(0, y + 12), nom, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, CHARTE.TEXTE)
	var cadre := Rect2(COLONNE, y + 6, LARGEUR, HAUTEUR)
	draw_rect(cadre, CHARTE.JAUGE_FOND)                # fond de la barre
	draw_rect(Rect2(cadre.position, Vector2(LARGEUR * x, HAUTEUR)), c)   # part remplie


# Couleur de la barre selon le niveau du besoin (mêmes seuils que les effets).
func _couleur(x: float) -> Color:
	var n := SURVIE.niveau(x)
	if n >= 3:
		return CHARTE.JAUGE_DANGER
	if n >= 2:
		return CHARTE.JAUGE_ALERTE
	return CHARTE.JAUGE_CALME
