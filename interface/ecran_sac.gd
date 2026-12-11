# Fenêtre du sac (1.41.0, touche I), refaite en 1.68.0 « à la Skyrim / Wurm » :
# - à gauche, le personnage en 3D (interface/apercu_personnage.gd, on le tourne à la souris) avec ses 7
#   emplacements d'habits autour (une case = l'habit porté, un clic le retire) et son isolation ;
# - à droite, une grille de cases (interface/icones.gd : un dessin par objet, le nombre en bas à droite),
#   la gourde en première case ; un clic sur une case montre le nom, ce qu'il fait et les boutons
#   (Manger, Boire, Porter, Cuire, Allumer, Poser) ; en bas, le feu à faire, la torche allumée ;
# - l'onglet « Fabriquer » : une ligne par recette (icône, ce qu'il faut, ce qui manque).
# Le monde continue de vivre pendant qu'elle est ouverte ; le joueur ne bouge plus et la souris sert
# à cliquer. I ou Échap la ferme.
extends Control

const CHARTE := preload("res://interface/charte.gd")    # couleurs et polices de l'interface
const SAC := preload("res://jeu/sac.gd")                # objets connus (noms, faim calmée)
const VETEMENTS := preload("res://jeu/vetements.gd")    # (1.54.0) habits : emplacements, isolation
const FABRICATION := preload("res://jeu/fabrication.gd")   # (1.57.0) recettes
const ICONES := preload("res://interface/icones.gd")    # (1.68.0) dessin des objets
const ARTISANAT := preload("res://noyau/artisanat.gd")   # (1.88.0) type des outils
const HERBES := preload("res://noyau/herbes_medicinales.gd")   # (1.82.0) plantes médicinales
const SOINS := preload("res://jeu/soins.gd")             # (1.78.0) remèdes et maux
const APERCU := preload("res://interface/apercu_personnage.gd")   # (1.68.0) personnage en 3D

## Envoyé quand la fenêtre s'ouvre ou se ferme (le joueur ne bouge plus pendant qu'elle est ouverte).
signal ouvert_change(ouvert: bool)

## Colonnes de la grille du sac et taille (px) d'une case.
const COLONNES := 6
const CASE := 72.0
## Où se place chaque emplacement d'habit autour du personnage (colonne 0 gauche, 1 droite ; rang 0 en haut).
const PLACES_HABITS := {"tete": Vector2i(0, 0), "manteau": Vector2i(0, 1), "veste": Vector2i(0, 2), "pull": Vector2i(0, 3),
	"mains": Vector2i(1, 1), "pantalon": Vector2i(1, 2), "chaussures": Vector2i(1, 3)}
## Ce que fait un objet qui n'est ni un aliment ni un habit.
const DESCRIPTIONS := {
	"branche": "Bois mort. Sert au feu (3 branches), à l'abri, au bâton, à la paillasse et à entretenir un camp.",
	"chiffon": "Un bout de tissu. Sert à la corde, à la torche, à la paillasse et au sac de couchage.",
	"cordage": "Une corde tressée. Sert à l'abri et au sac de couchage.",
	"baton": "Un bâton de marche : la marche fatigue 15 % moins tant qu'il est dans le sac. Sert aussi de manche de torche.",
	"torche": "Une torche : 45 minutes de lumière une fois allumée. On peut l'éteindre (L) et la rallumer : la durée restante se garde.",
	"eclat_verre": "Un éclat de verre. Avec un chiffon, il devient un miroir de poche.",
	"miroir_poche": "Un petit miroir : on peut s'y regarder et changer de visage (cheveux, barbe, yeux…).",
	"sac_couchage": "Un sac de couchage. Posé au sol, on peut y dormir (E) ; Maj + E le replie.",
}

var _monde: Node                                          # le nœud Monde
var _gauche: Control                                      # colonne du personnage et de ses habits
var _apercu: SubViewportContainer                         # le personnage en 3D
var _habits: Control                                      # les cases d'habits (refaites à chaque mise à jour)
var _isolation: Label                                     # isolation et protection contre la pluie
var _titre: Label                                         # « SAC  n / 40 »
var _grille: GridContainer                                # cases du sac
var _detail: VBoxContainer                                # nom, description et boutons de l'objet choisi
var _outils: VBoxContainer                                # feu à faire, torche allumée
var _fabrication: VBoxContainer                           # recettes
var _page_sac: Control                                    # onglet « Sac »
var _page_fabrication: Control                            # onglet « Fabriquer »
var _onglets: Array[Button] = []                          # boutons des deux onglets
var _message: Label                                       # dernier message (« Tu manges… »)
var _choix := ""                                          # objet choisi dans la grille (« » : aucun ; « gourde » : la gourde)
var _prechauffe := 0                                      # (1.87.1) images d'essai de l'aperçu faites derrière l'écran d'attente
var _onglet := 0                                          # 0 : Sac, 1 : Fabriquer


func _ready() -> void:
	_monde = get_parent().get_parent()                   # Interface → Monde
	visible = false
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)   # couvre l'écran (les clics à côté ne passent pas au jeu)
	var cadre := PanelContainer.new()                    # panneau au centre
	var style := StyleBoxFlat.new()
	style.bg_color = CHARTE.FOND
	style.border_color = CHARTE.BORD
	style.set_border_width_all(1)
	style.set_content_margin_all(20.0)
	cadre.add_theme_stylebox_override("panel", style)
	cadre.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	cadre.grow_horizontal = Control.GROW_DIRECTION_BOTH  # grandit autour du centre
	cadre.grow_vertical = Control.GROW_DIRECTION_BOTH
	add_child(cadre)
	var tout := VBoxContainer.new()
	tout.add_theme_constant_override("separation", 8)
	cadre.add_child(tout)
	var colonnes := HBoxContainer.new()
	colonnes.add_theme_constant_override("separation", 22)
	tout.add_child(colonnes)
	# --- à gauche : le personnage
	_gauche = Control.new()
	_gauche.custom_minimum_size = Vector2(334.0, 540.0)  # largeur et hauteur fixes : la fenêtre ne saute pas
	colonnes.add_child(_gauche)
	var t_gauche := _texte("SUR TOI", 22, CHARTE.AMBRE)
	t_gauche.add_theme_font_override("font", CHARTE.titre())
	t_gauche.position = Vector2(0.0, 0.0)
	_gauche.add_child(t_gauche)
	_apercu = APERCU.new()
	_apercu.position = Vector2(78.0, 36.0)
	_apercu.size = Vector2(174.0, 440.0)
	_gauche.add_child(_apercu)
	_habits = Control.new()
	_gauche.add_child(_habits)
	_isolation = _texte("", 14, CHARTE.DOUX)
	_isolation.position = Vector2(0.0, 486.0)
	_isolation.custom_minimum_size = Vector2(330.0, 0.0)
	_isolation.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_gauche.add_child(_isolation)
	# --- à droite : sac et fabrication
	var droite := VBoxContainer.new()
	droite.add_theme_constant_override("separation", 8)
	droite.custom_minimum_size = Vector2(540.0, 0.0)
	colonnes.add_child(droite)
	var entete := HBoxContainer.new()
	entete.add_theme_constant_override("separation", 8)
	droite.add_child(entete)
	_titre = _texte("SAC", 22, CHARTE.AMBRE)
	_titre.add_theme_font_override("font", CHARTE.titre())
	_titre.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	entete.add_child(_titre)
	for k in 2:
		var b := _bouton(["Sac", "Fabriquer"][k], _choisir_onglet.bind(k))
		b.toggle_mode = true
		b.custom_minimum_size = Vector2(110.0, 34.0)
		entete.add_child(b)
		_onglets.append(b)
	_page_sac = VBoxContainer.new()
	_page_sac.add_theme_constant_override("separation", 8)
	_page_sac.size_flags_vertical = Control.SIZE_EXPAND_FILL
	droite.add_child(_page_sac)
	var defilement := ScrollContainer.new()              # la grille défile si elle est trop longue
	defilement.custom_minimum_size = Vector2(0.0, CASE * 4.0 + 20.0)
	defilement.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_page_sac.add_child(defilement)
	_grille = GridContainer.new()
	_grille.columns = COLONNES
	_grille.add_theme_constant_override("h_separation", 4)
	_grille.add_theme_constant_override("v_separation", 4)
	defilement.add_child(_grille)
	_detail = VBoxContainer.new()
	_detail.add_theme_constant_override("separation", 6)
	_detail.custom_minimum_size = Vector2(0.0, 150.0)
	_page_sac.add_child(_detail)
	_outils = VBoxContainer.new()
	_outils.add_theme_constant_override("separation", 6)
	_page_sac.add_child(_outils)
	_page_fabrication = ScrollContainer.new()
	(_page_fabrication as ScrollContainer).horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_page_fabrication.custom_minimum_size = Vector2(0.0, 500.0)
	_page_fabrication.size_flags_vertical = Control.SIZE_EXPAND_FILL
	droite.add_child(_page_fabrication)
	_fabrication = VBoxContainer.new()
	_fabrication.add_theme_constant_override("separation", 6)
	_fabrication.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_page_fabrication.add_child(_fabrication)
	_message = _texte("", 15, CHARTE.DOUX)
	_message.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tout.add_child(_message)
	var aide := _texte("I ou Échap : fermer      glisser sur le personnage : le tourner", 13, CHARTE.DOUX)
	aide.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tout.add_child(aide)


# Texte à la police de la charte.
func _texte(t: String, taille: int, couleur: Color) -> Label:
	var l := Label.new()
	l.text = t
	l.add_theme_font_override("font", CHARTE.texte())
	l.add_theme_font_size_override("font_size", taille)
	l.add_theme_color_override("font_color", couleur)
	return l


# (1.87.1) La 1re ouverture du sac prenait plusieurs secondes : Godot compilait les shaders du personnage 3D et
# dessinait son petit monde pour la 1re fois. Pendant l'écran d'attente (joueur gelé), l'aperçu est dessiné
# quelques images, fenêtre cachée, puis arrêté : à l'ouverture tout est déjà compilé.
func _process(_delta: float) -> void:
	if _prechauffe >= 4 or visible:
		return
	var joueur: Node = _monde.get_node_or_null("Joueur")
	var corps: Node = _monde.get_node_or_null("Joueur/Personnage")
	if joueur == null or corps == null:
		return
	if bool(joueur.get("gele")):
		_apercu.call("afficher", corps.get("habits"), {}, corps.get("visage"))   # dessiné même fenêtre cachée
		return
	_prechauffe += 1                                      # le jeu a démarré : encore quelques images, puis on arrête
	if _prechauffe >= 4:
		_apercu.call("arreter")


## Ouvre la fenêtre.
func ouvrir() -> void:
	_message.text = ""
	_remplir()
	visible = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE          # souris libre pour cliquer
	ouvert_change.emit(true)


## (1.88.0) Ouvre la fenêtre sur l'onglet « Fabriquer » : on travaille à l'établi (E dessus, jeu/poses.gd).
func ouvrir_atelier() -> void:
	_onglet = 1
	ouvrir()
	_choisir_onglet(1)
	_message.text = "À l'établi : les grosses fabrications (portes, volets, barricades) se font ici."


## Ferme la fenêtre et rend la main au joueur.
func fermer() -> void:
	visible = false
	_apercu.call("arreter")                              # le personnage 3D ne se dessine plus
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED         # la souris sert de nouveau à regarder
	ouvert_change.emit(false)


# Change d'onglet (0 : sac, 1 : fabriquer).
func _choisir_onglet(k: int) -> void:
	_onglet = k
	_remplir()


# Remet toute la fenêtre à jour.
func _remplir() -> void:
	var sac := _monde.get_node("Sac")
	var contenu: Dictionary = sac.contenu
	_titre.text = "SAC   %d / %d" % [SAC.total(contenu), SAC.PLACES]
	for k in _onglets.size():
		_onglets[k].set_pressed_no_signal(k == _onglet)
	_page_sac.visible = _onglet == 0
	_page_fabrication.visible = _onglet == 1
	_remplir_habits()
	if _choix != "" and _choix != "gourde" and int(contenu.get(_choix, 0)) <= 0:
		_choix = ""                                      # l'objet choisi n'est plus là
	if _onglet == 0:
		_remplir_grille(contenu)
		_remplir_detail(contenu)
		_remplir_outils(contenu)
	else:
		_remplir_fabrication(contenu)


# Le personnage et ses cases d'habits (un clic retire l'habit).
func _remplir_habits() -> void:
	for n: Node in _habits.get_children():
		n.queue_free()
	var vetements := _monde.get_node_or_null("Vetements")
	var portes: Dictionary = {} if vetements == null else vetements.get("portes")
	for e: String in VETEMENTS.EMPLACEMENTS:
		var place: Vector2i = PLACES_HABITS[e]
		var objet := str(portes.get(e, ""))
		var b := _case(objet, -1, str(VETEMENTS.NOMS_EMPLACEMENTS[e]))
		b.position = Vector2(2.0 + place.x * 254.0, 40.0 + place.y * 112.0)
		b.size = Vector2(CASE, CASE)
		if objet != "":
			b.pressed.connect(_retirer.bind(e))
			b.tooltip_text = "%s : %s (cliquer pour retirer)" % [str(VETEMENTS.NOMS_EMPLACEMENTS[e]), str(SAC.OBJETS[objet]["nom"])]
		else:
			b.disabled = true
			b.tooltip_text = "%s : rien" % str(VETEMENTS.NOMS_EMPLACEMENTS[e])
		b.set_drag_forwarding(_glisser.bind("habit", objet, e), _peut_deposer.bind("habit", e), _deposer.bind("habit", e))   # (1.70.0)
		_habits.add_child(b)
	var torche := _monde.get_node_or_null("Torche")      # (1.70.0) « En main » : la torche allumée
	var allumee := torche != null and bool(torche.allumee())
	var tenu := str(_monde.get_node("Outils").main)       # (1.88.0) ou l'outil tenu (hache, pelle…)
	var en_main := tenu if tenu != "" else ("torche" if allumee else "")
	var main := _case(en_main, -1, "En main")
	main.position = Vector2(2.0 + 254.0, 40.0)
	main.size = Vector2(CASE, CASE)
	main.disabled = false
	if tenu != "":
		main.tooltip_text = "En main : %s (glisser vers le sac pour le ranger)" % str(SAC.OBJETS[tenu]["nom"]).to_lower()
	else:
		main.tooltip_text = "En main : torche allumée (glisser vers le sac pour l'éteindre)" if allumee else "En main : glisse un outil ou une torche ici"
	main.set_drag_forwarding(_glisser.bind("main", en_main, ""), _peut_deposer.bind("main", ""), _deposer.bind("main", ""))
	_habits.add_child(main)
	_isolation.text = "Isolation %s clo, protection contre la pluie %d %%" % [("%.2f" % VETEMENTS.isolation(portes)).replace(".", ","), roundi(VETEMENTS.protection(portes) * 100.0)]
	var soins := _monde.get_node_or_null("Soins")
	if soins != null:                                    # (1.78.0) maux en cours
		_isolation.text += "\nMaux : " + str(soins.call("texte"))
	var corps := _monde.get_node_or_null("Joueur/Personnage")
	if corps != null:
		_apercu.call("afficher", corps.get("habits"), portes, corps.get("visage"))


# La grille : gourde, puis une case par objet du sac, puis des cases vides jusqu'à 24 au moins.
func _remplir_grille(contenu: Dictionary) -> void:
	for n: Node in _grille.get_children():
		n.queue_free()
	var sac := _monde.get_node("Sac")
	var g := _case("gourde", int(sac.gourde), "Gourde")
	g.pressed.connect(_selectionner.bind("gourde"))
	g.set_pressed_no_signal(_choix == "gourde")
	_grille.add_child(g)
	var n := 1
	for objet: String in contenu:
		var b := _case(objet, int(contenu[objet]), str(SAC.OBJETS[objet]["nom"]))
		b.pressed.connect(_selectionner.bind(objet))
		b.set_pressed_no_signal(_choix == objet)
		b.set_drag_forwarding(_glisser.bind("sac", objet, ""), _peut_deposer.bind("sac", ""), _deposer.bind("sac", ""))   # (1.70.0)
		_grille.add_child(b)
		n += 1
	while n < COLONNES * 4:
		var vide := _case("", -1, "")
		vide.disabled = true
		vide.set_drag_forwarding(Callable(), _peut_deposer.bind("sac", ""), _deposer.bind("sac", ""))   # (1.70.0) déposer ici = retirer
		_grille.add_child(vide)
		n += 1


# Une case carrée : fond, icône de l'objet, nombre en bas à droite (-1 : pas de nombre).
func _case(objet: String, nombre: int, nom: String) -> Button:
	var b := Button.new()
	b.toggle_mode = true
	b.custom_minimum_size = Vector2(CASE, CASE)
	b.tooltip_text = nom
	b.focus_mode = Control.FOCUS_NONE
	var fond := StyleBoxFlat.new()
	fond.bg_color = CHARTE.ICONE_CASE if objet != "" else CHARTE.ICONE_CASE_VIDE
	fond.border_color = CHARTE.BORD
	fond.set_border_width_all(1)
	var survol := fond.duplicate() as StyleBoxFlat
	survol.border_color = CHARTE.DOUX
	var choisi := fond.duplicate() as StyleBoxFlat
	choisi.border_color = CHARTE.AMBRE
	choisi.set_border_width_all(2)
	b.add_theme_stylebox_override("normal", fond)
	b.add_theme_stylebox_override("disabled", fond)
	b.add_theme_stylebox_override("hover", survol)
	b.add_theme_stylebox_override("pressed", choisi)
	b.add_theme_stylebox_override("hover_pressed", choisi)
	var icone := Control.new()
	icone.set_script(ICONES)
	icone.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 8)
	icone.set("objet", objet)
	b.add_child(icone)
	if objet == "" and nom != "":                        # emplacement d'habit vide : son nom en petit
		var vide := _texte(nom, 12, CHARTE.DOUX)
		vide.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
		vide.grow_horizontal = Control.GROW_DIRECTION_BOTH
		vide.grow_vertical = Control.GROW_DIRECTION_BOTH
		vide.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(vide)
	if nombre >= 0 and objet != "":
		var l := _texte(str(nombre), 14, CHARTE.TEXTE)
		l.add_theme_font_override("font", CHARTE.chiffres())
		l.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT, Control.PRESET_MODE_MINSIZE, 4)
		l.grow_horizontal = Control.GROW_DIRECTION_BEGIN
		l.grow_vertical = Control.GROW_DIRECTION_BEGIN
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(l)
	return b


# (1.70.0) Glisser-déposer : on attrape un objet de la grille (ou un habit porté, ou la torche en main) ;
# on le lâche sur son emplacement (habit → case de son emplacement, torche → « En main ») ou, pour le
# retirer, sur la grille. Le clic reste possible. `source` : « sac », « habit » ou « main ».
func _glisser(_pos: Vector2, source: String, objet: String, place: String) -> Variant:
	if objet == "":
		return null                                       # case vide : rien à attraper
	var apercu := Control.new()
	apercu.set_script(ICONES)
	apercu.custom_minimum_size = Vector2(56.0, 56.0)
	apercu.set("objet", objet)
	set_drag_preview(apercu)
	return {"source": source, "objet": objet, "place": place}


# Vrai si ce qu'on tient peut être lâché ici (`cible` : « sac », « habit » ou « main » ; `place` : emplacement d'habit).
func _peut_deposer(_pos: Vector2, data: Variant, cible: String, place: String) -> bool:
	if not (data is Dictionary):
		return false
	var d: Dictionary = data
	var objet := str(d.get("objet", ""))
	if str(d.get("source", "")) == "sac":
		if cible == "habit":
			return VETEMENTS.HABITS.has(objet) and str(VETEMENTS.HABITS[objet]["place"]) == place
		return cible == "main" and (objet == "torche" or objet == "torche_entamee" or ARTISANAT.type_outil(objet, SAC.OBJETS) != "")
	return cible == "sac"                                 # habit porté ou torche en main : on le lâche dans le sac


# Lâche l'objet : le porte, l'allume, le retire ou l'éteint.
func _deposer(_pos: Vector2, data: Variant, cible: String, _place: String) -> void:
	var d: Dictionary = data
	var objet := str(d.get("objet", ""))
	match str(d.get("source", "")):
		"sac":
			if cible == "habit":
				_porter(objet)
			elif cible == "main":
				if ARTISANAT.type_outil(objet, SAC.OBJETS) != "":
					_tenir(objet)                         # (1.88.0) un outil : en main
				else:
					_allumer()
		"habit":
			_retirer(str(d.get("place", "")))
		"main":
			if ARTISANAT.type_outil(objet, SAC.OBJETS) != "":
				_ranger_main()                            # (1.88.0)
			else:
				_eteindre()


# Choisit un objet de la grille (un second clic sur le même le désélectionne).
func _selectionner(objet: String) -> void:
	_choix = "" if _choix == objet else objet
	_remplir()


# Nom, description et boutons de l'objet choisi.
func _remplir_detail(contenu: Dictionary) -> void:
	for n: Node in _detail.get_children():
		n.queue_free()
	if _choix == "":
		_detail.add_child(_texte("Choisis un objet pour voir ce qu'il fait." if not contenu.is_empty() else "Sac vide. Approche-toi d'une ronce, d'un arbre aux fruits mûrs ou d'un meuble dans une maison et appuie sur E.", 15, CHARTE.DOUX))
		return
	var sac := _monde.get_node("Sac")
	var feux := _monde.get_node("Feux")
	var pres_du_feu := bool(feux.pres_d_un_feu())
	var boutons := HBoxContainer.new()
	boutons.add_theme_constant_override("separation", 8)
	if _choix == "gourde":
		_detail.add_child(_texte("Gourde : %d / %d gorgées (soif −%d %% chacune). Se remplit au bord d'un lac ou d'une rivière (E). %s" % [int(sac.gourde), SAC.GOURDE_MAX, roundi(SAC.SOIF_GORGEE * 100.0),
			"Eau bouillie : sans risque." if bool(sac.gourde_propre) else "Eau non traitée : risque de mal de ventre ; casserole + feu pour la faire bouillir."], 15, CHARTE.TEXTE))
		boutons.add_child(_bouton("Boire", _boire))
		boutons.add_child(_bouton("Faire bouillir", _bouillir))   # (1.88.0) casserole + feu : eau sans risque
		var soins_g := _monde.get_node_or_null("Soins")
		if soins_g != null and float(soins_g.maux.get("brulure", 0.0)) > 0.0:   # (1.78.0) eau fraîche sur une brûlure
			boutons.add_child(_bouton("Rafraîchir la brûlure", _soigner_eau))
		_detail.add_child(boutons)
		return
	var o: Dictionary = SAC.OBJETS[_choix]
	var nom := _texte("%s × %d" % [str(o["nom"]), int(contenu[_choix])], 18, CHARTE.AMBRE)
	nom.add_theme_font_override("font", CHARTE.titre())
	_detail.add_child(nom)
	var texte := ""
	if VETEMENTS.HABITS.has(_choix):                     # (1.54.0) habit : se porte
		var h: Dictionary = VETEMENTS.HABITS[_choix]
		texte = "%s. Isolation %s clo, protection contre la pluie %d %%." % [str(VETEMENTS.NOMS_EMPLACEMENTS[str(h["place"])]), ("%.2f" % float(h["clo"])).replace(".", ","), roundi(float(h["pluie"]) * 100.0)]
		boutons.add_child(_bouton("Porter", _porter.bind(_choix)))
	elif SOINS.REMEDES.has(_choix):                      # (1.78.0) remède : s'applique ou se boit
		texte = str(SOINS.REMEDES[_choix].get("texte", ""))
		boutons.add_child(_bouton(str(SOINS.REMEDES[_choix].get("verbe", "Utiliser")), _soigner.bind(_choix)))
	elif SAC.buvable(_choix):                            # (1.56.0) bouteille d'eau : se boit
		texte = "Soif −%d %%." % roundi(float(o["soif"]) * 100.0)
		boutons.add_child(_bouton("Boire", _manger.bind(_choix)))
	elif SAC.mangeable(_choix):
		texte = "Faim −%d %%%s." % [roundi(float(o["faim"]) * 100.0), (", soif −%d %%" % roundi(float(o["soif"]) * 100.0)) if float(o["soif"]) > 0.0 else ""]
		boutons.add_child(_bouton("Manger", _manger.bind(_choix)))
		if pres_du_feu and o.has("cuit"):
			boutons.add_child(_bouton("Cuire", _cuire.bind(_choix)))   # (1.43.0) cru → cuit, au feu
	else:
		texte = str(DESCRIPTIONS.get(_choix, o.get("desc", "")))   # (1.72.0) objets d'artisanat : texte des données
		if texte == "" and HERBES.PLANTES.has(_choix):     # (1.82.0) plante médicinale : à quoi elle sert
			texte = str(HERBES.PLANTES[_choix]["texte"])
	if _choix == "torche" or _choix == "torche_entamee":   # (1.57.0) torche : s'allume (1.71.0 : l'entamée se rallume)
		if _choix == "torche_entamee":
			texte = "Une torche éteinte en route : encore %d min de lumière. Rien ne se consume éteinte." % int(ceil(float(_monde.get_node("Torche").reserve) / 60.0))
		boutons.add_child(_bouton("Allumer" if _choix == "torche" else "Rallumer", _allumer))
	if _choix == "miroir_poche":                         # (1.79.0) miroir de poche : on se regarde
		boutons.add_child(_bouton("Se regarder", _se_regarder))
	if _choix == "sac_couchage":                         # (1.66.0) sac de couchage : se pose au sol
		boutons.add_child(_bouton("Poser", _poser_couchage))
	if FABRICATION.recyclable(_choix):                   # (1.75.0) recyclage : rend une part de la matière
		boutons.add_child(_bouton("Recycler (%s)" % FABRICATION.texte_rend(_choix), _recycler.bind(_choix)))
	if o.get("outil") is Dictionary:                    # (1.72.0) outil : usure du premier exemplaire
		texte += "\nUsure : il reste %d %% à l'exemplaire entamé." % roundi(float(_monde.get_node("Outils").etat(_choix)) * 100.0)
		if str(_monde.get_node("Outils").main) == _choix:   # (1.88.0) en main : on travaille au clic gauche
			boutons.add_child(_bouton("Ranger", _ranger_main))
		else:
			boutons.add_child(_bouton("Prendre en main", _tenir.bind(_choix)))
	if o.has("pose"):                                   # (1.72.0) établi, porte, volet : se posent
		boutons.add_child(_bouton("Poser", _poser_objet.bind(_choix)))
	if _lachable(_choix):                               # (1.90.0) lâcher par terre
		boutons.add_child(_bouton("Lâcher", _lacher.bind(_choix, 1)))
		if int(contenu[_choix]) > 1:
			boutons.add_child(_bouton("Lâcher tout", _lacher.bind(_choix, int(contenu[_choix]))))
	if texte != "":
		var l := _texte(texte, 15, CHARTE.TEXTE)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_detail.add_child(l)
	_detail.add_child(boutons)


# Feu à faire et torche allumée, sous la grille.
func _remplir_outils(contenu: Dictionary) -> void:
	for n: Node in _outils.get_children():
		n.queue_free()
	var feux := _monde.get_node("Feux")
	if int(contenu.get("branche", 0)) >= int(feux.BRANCHES_ALLUMAGE) and not bool(feux.pres_d_un_feu()):
		_outils.add_child(_ligne("Feu de camp : %d branches de bois mort" % int(feux.BRANCHES_ALLUMAGE), "Faire un feu", _faire_feu))   # (1.43.0)
	var torche := _monde.get_node_or_null("Torche")
	if torche != null and bool(torche.allumee()):        # (1.57.0) torche allumée
		_outils.add_child(_ligne("Torche allumée : encore %d min" % int(float(torche.reste(float(torche.fin), float(_monde.get_node("Temps").maintenant()))) / 60.0), "Éteindre", _eteindre))


# (1.57.0) Partie « Fabriquer » : une ligne par recette ; bouton grisé s'il manque quelque chose.
func _remplir_fabrication(contenu: Dictionary) -> void:
	for n: Node in _fabrication.get_children():
		n.queue_free()
	for nom: String in FABRICATION.RECETTES:
		var r: Dictionary = FABRICATION.RECETTES[nom]
		var il_manque: Dictionary = _monde.get_node("Fabrication").manque_complet(contenu, nom)
		var texte := "%s : %s" % [str(r["nom"]), FABRICATION.texte_faut(r["faut"])]
		texte += ("\n%s (%d s)" % [str(r["aide"]), roundi(float(_monde.get_node("Fabrication").duree_de(r)))]) if il_manque.is_empty() else "\nil manque %s" % FABRICATION.texte_faut(il_manque)
		var ligne := HBoxContainer.new()
		ligne.add_theme_constant_override("separation", 10)
		var icone := Control.new()
		icone.set_script(ICONES)
		icone.custom_minimum_size = Vector2(48.0, 48.0)
		icone.set("objet", str(r["donne"]))
		ligne.add_child(icone)
		var l := _texte(texte, 15, CHARTE.TEXTE if il_manque.is_empty() else CHARTE.DOUX)
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART  # le texte passe à la ligne, le bouton reste visible
		ligne.add_child(l)
		var b := _bouton(str(r["verbe"]), _fabriquer.bind(nom))
		b.disabled = not il_manque.is_empty()
		ligne.add_child(b)
		_fabrication.add_child(ligne)


# (1.57.0) Fabrique une recette ; l'abri et la paillasse ferment le sac (pour les voir), le reste remet la liste à jour.
func _fabriquer(nom: String) -> void:
	var message := str(_monde.get_node("Fabrication").fabriquer(nom))
	if message.begins_with("Tu te mets au travail"):     # (1.69.0) le travail commence : on ferme le sac pour le voir
		fermer()
		_monde.avertir(message, 2.5)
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


# (1.72.0) Pose un objet du sac dans le monde (jeu/poses.gd) et ferme le sac pour le voir.
func _poser_objet(objet: String) -> void:
	var message := str(_monde.get_node("Poses").poser_depuis_sac(objet))
	if message.begins_with("Tu poses"):
		fermer()
		_monde.avertir(message, 4.0)
		return
	_message.text = message
	_remplir()


# (1.75.0) Recycle un objet : ferme le sac, le personnage se met au travail.
func _recycler(objet: String) -> void:
	var message := str(_monde.get_node("Fabrication").recycler(objet))
	if message.begins_with("Tu te mets"):
		fermer()
		_monde.avertir(message, 3.0)
		return
	_message.text = message
	_remplir()


# (1.90.0) Vrai si l'objet choisi peut être posé par terre.
func _lachable(objet: String) -> bool:
	return _monde.get_node("AuSol").lachable(objet)


# (1.90.0) Lâche n exemplaires de l'objet devant soi.
func _lacher(objet: String, n: int) -> void:
	_message.text = str(_monde.get_node("AuSol").lacher(objet, n))
	_remplir()


# (1.88.0) Prend un outil en main (hache, pelle…) et remet la liste à jour.
func _tenir(objet: String) -> void:
	_message.text = str(_monde.get_node("Outils").tenir(objet))
	_remplir()


# (1.88.0) Range l'outil en main.
func _ranger_main() -> void:
	_message.text = str(_monde.get_node("Outils").ranger())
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


# (1.79.0) Sort le miroir de poche : le sac se ferme, l'écran du visage s'ouvre.
func _se_regarder() -> void:
	fermer()
	_monde.get_node("Miroirs").call("ouvrir_poche")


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


# (1.88.0) Fait bouillir l'eau de la gourde (casserole dans le sac, feu à portée).
func _bouillir() -> void:
	_message.text = str(_monde.get_node("Fabrication").faire_bouillir())
	_remplir()


# (1.78.0) Utilise un remède et remet la liste à jour.
func _soigner(objet: String) -> void:
	_message.text = str(_monde.get_node("Soins").utiliser(objet))
	_remplir()


# (1.78.0) Verse de l'eau de la gourde sur une brûlure.
func _soigner_eau() -> void:
	_message.text = str(_monde.get_node("Soins").rafraichir())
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
