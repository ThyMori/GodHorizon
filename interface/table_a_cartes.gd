# Table à cartes du voilier (1.98.0, demande de Thierry) : assis à la table, on consulte la position, la météo du moment, les
# prévisions des prochaines heures (série réelle de la météo, si elle est là), la mer (houle, marée) et la carte du monde.
# Le monde continue de vivre derrière ; le joueur ne bouge plus (comme les autres fenêtres). Échap ou E : se lever.
extends Control

const CHARTE := preload("res://interface/charte.gd")    # couleurs et polices de l'interface
const GEO := preload("res://noyau/geo.gd")              # latitude / longitude du joueur
const METEO := preload("res://noyau/meteo.gd")          # noms du temps, directions du vent

## Envoyé quand la fenêtre s'ouvre ou se ferme (le joueur ne bouge plus pendant qu'elle est ouverte).
signal ouvert_change(ouvert: bool)

const LIGNES := 9                                       # lignes de prévisions (une toutes les 3 h : 24 h)
const PAS_H := 3.0                                      # heures entre deux lignes

var _monde: Node                                        # le nœud Monde
var _position: Label                                    # latitude, longitude, cap du bateau
var _meteo: Label                                       # temps qu'il fait
var _mer: Label                                         # houle, marée, eau
var _grille: GridContainer                              # prévisions
var _note: Label                                        # « pas de prévisions » si la météo n'est pas réelle
var _attente := 0.0                                     # secondes avant le prochain rafraîchissement


func _ready() -> void:
	_monde = get_parent().get_parent()                   # Interface → Monde
	visible = false
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)   # couvre l'écran (les clics à côté ne passent pas au jeu)
	var voile := ColorRect.new()
	voile.color = CHARTE.VOILE                           # assombrit un peu le carré derrière
	voile.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	voile.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(voile)
	var cadre := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = CHARTE.FOND
	style.border_color = CHARTE.BORD
	style.set_border_width_all(1)
	style.set_content_margin_all(22.0)
	cadre.add_theme_stylebox_override("panel", style)
	cadre.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	cadre.grow_horizontal = Control.GROW_DIRECTION_BOTH
	cadre.grow_vertical = Control.GROW_DIRECTION_BOTH
	add_child(cadre)
	var colonne := VBoxContainer.new()
	colonne.add_theme_constant_override("separation", 8)
	colonne.custom_minimum_size = Vector2(640.0, 0.0)    # largeur fixe : la fenêtre ne saute pas
	cadre.add_child(colonne)
	var titre := _texte("TABLE À CARTES", 26, CHARTE.AMBRE)
	titre.add_theme_font_override("font", CHARTE.titre())
	colonne.add_child(titre)
	_position = _texte("", 15, CHARTE.TEXTE)
	colonne.add_child(_position)
	colonne.add_child(HSeparator.new())
	colonne.add_child(_texte("Météo du moment", 16, CHARTE.AMBRE))
	_meteo = _texte("", 15, CHARTE.TEXTE)
	colonne.add_child(_meteo)
	colonne.add_child(_texte("Prévisions", 16, CHARTE.AMBRE))
	_grille = GridContainer.new()
	_grille.columns = 6
	_grille.add_theme_constant_override("h_separation", 18)
	_grille.add_theme_constant_override("v_separation", 3)
	colonne.add_child(_grille)
	_note = _texte("", 13, CHARTE.DOUX)
	colonne.add_child(_note)
	colonne.add_child(_texte("Mer", 16, CHARTE.AMBRE))
	_mer = _texte("", 15, CHARTE.TEXTE)
	colonne.add_child(_mer)
	var bouton := Button.new()
	bouton.text = "Déplier la carte du monde"
	bouton.add_theme_font_override("font", CHARTE.texte())
	bouton.pressed.connect(_ouvrir_carte)
	colonne.add_child(bouton)
	var aide := _texte("Échap ou E : se lever", 13, CHARTE.DOUX)
	aide.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	colonne.add_child(aide)


# Texte à la police de la charte.
func _texte(t: String, taille: int, couleur: Color) -> Label:
	var l := Label.new()
	l.text = t
	l.add_theme_font_override("font", CHARTE.texte())
	l.add_theme_font_size_override("font_size", taille)
	l.add_theme_color_override("font_color", couleur)
	return l


## Ouvre la table à cartes.
func ouvrir() -> void:
	_attente = 0.0
	_rafraichir()
	visible = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE          # souris libre (bouton de la carte)
	ouvert_change.emit(true)


## Ferme la table (on se lève).
func fermer() -> void:
	visible = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	ouvert_change.emit(false)


# Le bouton ouvre la carte du monde par-dessus ; en la fermant on retrouve la table.
func _ouvrir_carte() -> void:
	var carte: Control = _monde.get_node("Interface/Carte")
	visible = false
	carte.ouvrir()
	if not carte.ouvert_change.is_connected(_carte_fermee):
		carte.ouvert_change.connect(_carte_fermee)


func _carte_fermee(ouvert: bool) -> void:
	if not ouvert:
		var voilier: Node = _monde.get_node("Voilier")
		if voilier.get("assis"):
			visible = true                                  # retour à la table
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _process(delta: float) -> void:
	if not visible:
		return
	_attente -= delta
	if _attente <= 0.0:
		_attente = 1.0                                       # une fois par seconde suffit
		_rafraichir()


# Avant tout le reste : Échap ou E se lever (le menu ne s'ouvre pas).
func _input(event: InputEvent) -> void:
	if not visible or not (event is InputEventKey and event.pressed and not event.echo):
		return
	var touche := event as InputEventKey
	if touche.physical_keycode == KEY_ESCAPE or event.is_action_pressed("activer"):
		fermer()
		get_viewport().set_input_as_handled()


func _rafraichir() -> void:
	var joueur: Node3D = _monde.get_node("Joueur")
	var ll := GEO.lat_lon(joueur.position.x, joueur.position.z)
	var voilier: Node = _monde.get_node("Voilier")
	var cap := fposmod(rad_to_deg(-float(voilier.get("cap"))), 360.0)   # le cap du bateau : 0 = proue au nord, tourne vers l'est
	_position.text = "Position : %.4f N ; %.4f %s · cap du bateau : %d° (%s)" % [ll.x, absf(ll.y), "E" if ll.y >= 0.0 else "O", roundi(cap), METEO.direction_abregee(cap)]
	var meteo: Node = _monde.get_node("Meteo")
	_meteo.text = meteo.detail()
	for e in _grille.get_children():
		e.queue_free()                                       # grille refaite
	var lignes: Array[Dictionary] = meteo.previsions(LIGNES, PAS_H)
	if lignes.is_empty():
		_note.text = "Pas de prévisions : la météo est « %s » (il faut la météo réelle, en ligne)." % str(meteo.get("source"))
	else:
		_note.text = "Prévisions toutes les 3 h, heure du lieu. Source : %s." % str(meteo.get("source"))
		for titre in ["Heure", "Temps", "Temp.", "Pluie", "Vent", "Pression"]:
			_grille.add_child(_texte(titre, 13, CHARTE.DOUX))
		var decalage := _decalage_h(ll)
		for l in lignes:
			var h := fposmod(float(l["t"]) / 3600.0 + decalage, 24.0)
			_grille.add_child(_texte("%02d h" % int(h), 14, CHARTE.TEXTE))
			_grille.add_child(_texte(METEO.nom_du_code(int(l["code"]), float(l["nuages"])), 14, CHARTE.TEXTE))
			_grille.add_child(_texte("%d °C" % roundi(float(l["temperature"])), 14, CHARTE.TEXTE))
			_grille.add_child(_texte(("%s mm/h" % ("%.1f" % float(l["pluie"])).replace(".", ",")) if float(l["pluie"]) > 0.05 else "–", 14, CHARTE.TEXTE))
			_grille.add_child(_texte("%s %d km/h" % [METEO.direction_abregee(float(l["provenance"])), roundi(float(l["vent"]) * 3.6)], 14, CHARTE.TEXTE))
			_grille.add_child(_texte("%d hPa" % roundi(float(l["pression"])), 14, CHARTE.TEXTE))
	var mer: Node = _monde.get_node("EtatMer")
	var texte := "Vagues %s m · houle %s m de %d° (%d s) · marée %s, niveau %s m" % [
			_v(float(mer.hauteur_vagues)), _v(float(mer.houle.x)), roundi(float(mer.houle.z)), roundi(float(mer.houle.y)),
			"montante" if mer.montante else "descendante", _v(float(mer.niveau))]
	if not is_nan(float(mer.temperature_eau)):
		texte += " · eau à %d °C" % roundi(float(mer.temperature_eau))
	_mer.text = texte + " · mer " + str(mer.source)


# Heures à ajouter à l'heure UTC pour avoir l'heure du lieu (vrai fuseau horaire, heure d'été comprise).
func _decalage_h(_ll: Vector2) -> float:
	return float(_monde.get_node("Temps").ecart_local()) / 3600.0


# Nombre à la française, une décimale.
static func _v(x: float) -> String:
	return ("%.1f" % x).replace(".", ",")
