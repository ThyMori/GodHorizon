# Fenêtre du sac (1.41.0, touche I) : ce que le personnage porte, une ligne par objet avec un bouton
# « Manger » (un appui = un objet mangé) ; en tête la gourde et son bouton « Boire » (1.42.0) ;
# (1.43.0) « Faire un feu » avec 3 branches, et « Cuire » sur les châtaignes et les pommes près d'un feu.
# (1.54.0) En tête, « Sur toi » : les habits portés, chacun avec « Retirer » (rangé dans le sac), et
# l'isolation totale ; dans la liste du sac, les habits ont un bouton « Porter ».
# (1.57.0) En bas, « Fabriquer » : une ligne par recette (ce qu'il faut, ce qui manque), bouton actif si tout y
# est ; la torche a un bouton « Allumer », et une torche allumée s'éteint d'ici.
# Le monde continue de vivre pendant qu'elle est ouverte ;
# le joueur ne bouge plus et la souris sert à cliquer. I ou Échap la ferme.
extends Control

const CHARTE := preload("res://interface/charte.gd")    # couleurs et polices de l'interface
const SAC := preload("res://jeu/sac.gd")                # objets connus (noms, faim calmée)
const VETEMENTS := preload("res://jeu/vetements.gd")    # (1.54.0) habits : emplacements, isolation
const FABRICATION := preload("res://jeu/fabrication.gd")   # (1.57.0) recettes

## Envoyé quand la fenêtre s'ouvre ou se ferme (le joueur ne bouge plus pendant qu'elle est ouverte).
signal ouvert_change(ouvert: bool)

var _monde: Node                                          # le nœud Monde
var _liste: VBoxContainer                                 # une ligne par objet
var _titre: Label                                         # « SAC  n / 40 »
var _message: Label                                       # dernier message (« Tu manges… »)


func _ready() -> void:
	_monde = get_parent().get_parent()                   # Interface → Monde
	visible = false
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)   # couvre l'écran (les clics à côté ne passent pas au jeu)
	var cadre := PanelContainer.new()                    # panneau au centre
	var style := StyleBoxFlat.new()
	style.bg_color = CHARTE.FOND
	style.border_color = CHARTE.BORD
	style.set_border_width_all(1)
	style.set_content_margin_all(24.0)
	cadre.add_theme_stylebox_override("panel", style)
	cadre.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	cadre.grow_horizontal = Control.GROW_DIRECTION_BOTH  # grandit autour du centre
	cadre.grow_vertical = Control.GROW_DIRECTION_BOTH
	add_child(cadre)
	var colonne := VBoxContainer.new()
	colonne.add_theme_constant_override("separation", 10)
	colonne.custom_minimum_size = Vector2(460.0, 0.0)    # largeur fixe : la fenêtre ne saute pas
	cadre.add_child(colonne)
	_titre = _texte("SAC", 26, CHARTE.AMBRE)
	_titre.add_theme_font_override("font", CHARTE.titre())
	_titre.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	colonne.add_child(_titre)
	var defilement := ScrollContainer.new()              # (1.54.0) la liste défile si elle est trop longue
	defilement.custom_minimum_size = Vector2(0.0, 430.0)   # hauteur fixe : tient dans un écran de 720 px
	defilement.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	colonne.add_child(defilement)
	_liste = VBoxContainer.new()
	_liste.add_theme_constant_override("separation", 6)
	_liste.size_flags_horizontal = Control.SIZE_EXPAND_FILL   # toute la largeur (boutons à droite)
	defilement.add_child(_liste)
	_message = _texte("", 15, CHARTE.DOUX)
	_message.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	colonne.add_child(_message)
	var aide := _texte("I ou Échap : fermer", 13, CHARTE.DOUX)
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


## Ouvre la fenêtre.
func ouvrir() -> void:
	_message.text = ""
	_remplir()
	visible = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE          # souris libre pour cliquer
	ouvert_change.emit(true)


## Ferme la fenêtre et rend la main au joueur.
func fermer() -> void:
	visible = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED         # la souris sert de nouveau à regarder
	ouvert_change.emit(false)


# Une ligne par objet du sac : nom × nombre, faim calmée, bouton « Manger ».
func _remplir() -> void:
	for n: Node in _liste.get_children():
		n.queue_free()                                   # anciennes lignes
	var sac := _monde.get_node("Sac")
	var contenu: Dictionary = sac.contenu
	_titre.text = "SAC   %d / %d" % [SAC.total(contenu), SAC.PLACES]
	var vetements := _monde.get_node_or_null("Vetements")
	if vetements != null:                                # (1.54.0) habits portés
		var portes: Dictionary = vetements.get("portes")
		_liste.add_child(_texte("Sur toi : isolation %s clo, protection contre la pluie %d %%" % [("%.2f" % VETEMENTS.isolation(portes)).replace(".", ","), roundi(VETEMENTS.protection(portes) * 100.0)], 15, CHARTE.AMBRE))
		for e: String in VETEMENTS.EMPLACEMENTS:
			if portes.has(e):
				var porte := str(portes[e])
				_liste.add_child(_ligne("%s : %s   (%s clo)" % [str(VETEMENTS.NOMS_EMPLACEMENTS[e]), str(SAC.OBJETS[porte]["nom"]), ("%.2f" % float(VETEMENTS.HABITS[porte]["clo"])).replace(".", ",")], "Retirer", _retirer.bind(e)))
		_liste.add_child(_texte("Dans le sac :", 15, CHARTE.AMBRE))
	_liste.add_child(_ligne("Gourde : %d / %d gorgées   (soif −%d %% chacune)" % [int(sac.gourde), SAC.GOURDE_MAX, roundi(SAC.SOIF_GORGEE * 100.0)], "Boire", _boire))   # (1.42.0)
	var feux := _monde.get_node("Feux")
	var pres_du_feu := bool(feux.pres_d_un_feu())
	if int(contenu.get("branche", 0)) >= int(feux.BRANCHES_ALLUMAGE) and not pres_du_feu:
		_liste.add_child(_ligne("Feu de camp : %d branches de bois mort" % int(feux.BRANCHES_ALLUMAGE), "Faire un feu", _faire_feu))   # (1.43.0)
	var torche := _monde.get_node_or_null("Torche")
	if torche != null and bool(torche.allumee()):        # (1.57.0) torche allumée
		_liste.add_child(_ligne("Torche allumée : encore %d min" % int(float(torche.reste(float(torche.fin), float(_monde.get_node("Temps").maintenant()))) / 60.0), "Éteindre", _eteindre))
	if contenu.is_empty():
		_fabriquer_lignes(contenu)
		_liste.add_child(_texte("Sac vide. Approche-toi d'une ronce, d'un arbre aux fruits mûrs ou d'un meuble dans une maison et appuie sur E.", 15, CHARTE.TEXTE))
		return
	for objet: String in contenu:
		var o: Dictionary = SAC.OBJETS[objet]
		if VETEMENTS.HABITS.has(objet):                  # (1.54.0) habit : se porte
			var h: Dictionary = VETEMENTS.HABITS[objet]
			_liste.add_child(_ligne("%s × %d   (%s, %s clo)" % [str(o["nom"]), int(contenu[objet]), str(VETEMENTS.NOMS_EMPLACEMENTS[str(h["place"])]).to_lower(), ("%.2f" % float(h["clo"])).replace(".", ",")], "Porter", _porter.bind(objet)))
			continue
		if SAC.buvable(objet):                           # (1.56.0) bouteille d'eau : se boit
			_liste.add_child(_ligne("%s × %d   (soif −%d %%)" % [str(o["nom"]), int(contenu[objet]), roundi(float(o["soif"]) * 100.0)], "Boire", _manger.bind(objet)))
			continue
		if objet == "torche":                            # (1.57.0) torche : s'allume
			_liste.add_child(_ligne("%s × %d   (45 min de lumière)" % [str(o["nom"]), int(contenu[objet])], "Allumer", _allumer))
			continue
		if objet == "sac_couchage":                      # (1.66.0) sac de couchage : se pose au sol
			_liste.add_child(_ligne("%s × %d   (se pose, on y dort)" % [str(o["nom"]), int(contenu[objet])], "Poser", _poser_couchage))
			continue
		if not SAC.mangeable(objet):
			_liste.add_child(_ligne("%s × %d" % [str(o["nom"]), int(contenu[objet])], "", Callable()))   # (branches : pas de bouton)
			continue
		var ligne := _ligne("%s × %d   (faim −%d %%)" % [str(o["nom"]), int(contenu[objet]), roundi(float(o["faim"]) * 100.0)], "Manger", _manger.bind(objet))   # un appui = un objet mangé
		if pres_du_feu and o.has("cuit"):
			ligne.add_child(_bouton("Cuire", _cuire.bind(objet)))   # (1.43.0) cru → cuit, au feu
		_liste.add_child(ligne)
	_fabriquer_lignes(contenu)


# (1.57.0) Partie « Fabriquer » : une ligne par recette ; bouton grisé s'il manque quelque chose.
func _fabriquer_lignes(contenu: Dictionary) -> void:
	_liste.add_child(_texte("Fabriquer :", 15, CHARTE.AMBRE))
	for nom: String in FABRICATION.RECETTES:
		var r: Dictionary = FABRICATION.RECETTES[nom]
		var il_manque := FABRICATION.manque(contenu, nom)
		var texte := "%s : %s" % [str(r["nom"]), FABRICATION.texte_faut(r["faut"])]
		texte += ("   (%s)" % str(r["aide"])) if il_manque.is_empty() else "   (il manque %s)" % FABRICATION.texte_faut(il_manque)
		var ligne := _ligne(texte, str(r["verbe"]), _fabriquer.bind(nom))
		var l := ligne.get_child(0) as Label
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART  # le texte passe à la ligne, le bouton reste visible
		if not il_manque.is_empty():
			l.add_theme_color_override("font_color", CHARTE.DOUX)
			(ligne.get_child(1) as Button).disabled = true
		_liste.add_child(ligne)


# (1.57.0) Fabrique une recette ; l'abri ferme le sac (pour le voir), le reste remet la liste à jour.
func _fabriquer(nom: String) -> void:
	var message := str(_monde.get_node("Fabrication").fabriquer(nom))
	if (nom == "abri" or nom == "paillasse") and message.begins_with("Tu construis"):
		fermer()
		_monde.avertir(message, 3.5)
		return
	_message.text = message
	_remplir()


# (1.66.0) Pose le sac de couchage devant soi et ferme le sac (pour le voir).
func _poser_couchage() -> void:
	var message := str(_monde.get_node("Couchages").poser_sac())
	if message.begins_with("Tu poses"):
		fermer()
		_monde.avertir(message + " E pour y dormir, Maj + E pour le replier.", 4.0)
		return
	_message.text = message
	_remplir()


# (1.57.0) Allume une torche et ferme le sac (pour voir la lumière).
func _allumer() -> void:
	var message := str(_monde.get_node("Torche").allumer())
	fermer()
	_monde.avertir(message, 3.0)


# (1.57.0) Éteint la torche allumée.
func _eteindre() -> void:
	_monde.get_node("Torche").eteindre()
	_message.text = "Tu éteins ta torche."
	_remplir()


# Une ligne : texte à gauche, bouton à droite.
func _ligne(texte: String, action: String, quoi: Callable) -> HBoxContainer:
	var ligne := HBoxContainer.new()
	var l := _texte(texte, 16, CHARTE.TEXTE)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ligne.add_child(l)
	if action != "":
		ligne.add_child(_bouton(action, quoi))
	return ligne


# Bouton de la charte, grande zone à cliquer.
func _bouton(action: String, quoi: Callable) -> Button:
	var b := Button.new()
	b.text = action
	b.custom_minimum_size = Vector2(110.0, 40.0)         # grande zone à cliquer
	b.add_theme_font_override("font", CHARTE.texte_moyen())
	b.add_theme_font_size_override("font_size", 16)
	b.pressed.connect(quoi)
	return b


# (1.43.0) Allume un feu devant le personnage et ferme le sac (pour le voir).
func _faire_feu() -> void:
	var message := str(_monde.get_node("Feux").allumer())
	fermer()
	_monde.avertir(message, 3.0)


# (1.43.0) Cuit un objet au feu et remet la liste à jour.
func _cuire(objet: String) -> void:
	_message.text = str(_monde.get_node("Sac").cuire(objet))
	_remplir()


# (1.42.0) Boit une gorgée de la gourde et remet la liste à jour.
func _boire() -> void:
	_message.text = str(_monde.get_node("Sac").boire())
	_remplir()


# (1.54.0) Porte un habit du sac et remet la liste à jour.
func _porter(objet: String) -> void:
	_message.text = str(_monde.get_node("Vetements").porter(objet))
	_remplir()


# (1.54.0) Retire un habit porté (rangé dans le sac) et remet la liste à jour.
func _retirer(place: String) -> void:
	_message.text = str(_monde.get_node("Vetements").retirer(place))
	_remplir()


# Mange un objet et remet la liste à jour.
func _manger(objet: String) -> void:
	_message.text = str(_monde.get_node("Sac").manger(objet))
	_remplir()


func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed and not event.echo):
		return
	if visible and (event.physical_keycode == KEY_ESCAPE or event.is_action("inventaire")):
		fermer()                                          # I ou Échap : ferme (le menu ne s'ouvre pas)
		get_viewport().set_input_as_handled()
	elif not visible and event.is_action("inventaire") and bool(_monde.get_node("Joueur").commandes_actives) and not bool(_monde.get_node("Joueur").gele):
		ouvrir()
		get_viewport().set_input_as_handled()
