# Touches du joueur : liste des commandes, touches par défaut (celles de Skyrim sur PC), touches
# choisies par Thierry (gardées dans user://touches.cfg) et leur pose dans le moteur (InputMap).
# Chaque touche est retenue par sa POSITION sur le clavier (« physical_keycode ») : la touche
# « W » de Skyrim est la touche « Z » d'un clavier français, à la même place.
extends RefCounted

const FICHIER := "user://touches.cfg"                    # touches choisies + verrou de course

## Commandes, dans l'ordre de l'écran « Touches » : [nom, libellé, touche par défaut, prête].
## « prête » faux = commande réservée pour plus tard (place gardée, pas encore utilisée en jeu).
const ACTIONS := [
	["avancer", "Avancer", KEY_W, true],                 # Z sur AZERTY
	["reculer", "Reculer", KEY_S, true],                 # S
	["gauche", "Pas à gauche", KEY_A, true],             # Q sur AZERTY
	["droite", "Pas à droite", KEY_D, true],             # D
	["sauter", "Sauter (monter en vol, remonter à la nage)", KEY_SPACE, true],
	["marcher_courir", "Marcher / courir (maintenir)", KEY_SHIFT, true],   # inverse l'allure le temps de l'appui
	["verrou_course", "Verrouiller course ou marche", KEY_CAPSLOCK, true], # Verr. Maj, comme Skyrim
	["sprinter", "Sprinter (maintenir)", KEY_ALT, true], # Alt gauche
	["discretion", "Discrétion (descendre en vol, plonger)", KEY_CTRL, true],   # Ctrl gauche
	["avance_auto", "Avance automatique", KEY_C, true],  # C
	["tourner_gauche", "Regarder à gauche", KEY_LEFT, true],   # flèches : regarder sans souris
	["tourner_droite", "Regarder à droite", KEY_RIGHT, true],
	["lever_tete", "Regarder en haut", KEY_UP, true],
	["baisser_tete", "Regarder en bas", KEY_DOWN, true],
	["activer", "Activer, prendre, cueillir", KEY_E, true],
	["degainer", "Dégainer, ranger (plus tard)", KEY_R, false],
	["vue", "Vue 1re / 3e personne", KEY_F, true],
	["inventaire", "Sac (inventaire)", KEY_I, true],
	["torche", "Allumer ou éteindre la torche", KEY_L, true],   # (1.71.0)
	["terrasser", "Pelle : creuser, remblayer, niveler (Maj : changer de geste)", KEY_X, true],   # (1.76.0)
	["repere", "Poser ou modifier un repère personnel", KEY_B, true],   # (1.44.0) B, libre dans Skyrim
	["favoris", "Favoris (plus tard)", KEY_Q, false],     # A sur AZERTY
	["attendre", "Attendre (plus tard)", KEY_T, false],
	["journal", "Objectifs (journal)", KEY_J, true],
	["personnage", "Feuille de personnage (compétences)", KEY_K, true],   # (1.88.0)
]

## Touches réservées au jeu lui-même : jamais données à une commande (² console, Échap menu, F3 mesures).
const RESERVEES := [KEY_QUOTELEFT, KEY_ESCAPE, KEY_F3, KEY_F11]

## Noms français des touches spéciales (les lettres prennent le nom du clavier de Thierry).
const NOMS := {
	KEY_SPACE: "Espace", KEY_SHIFT: "Maj", KEY_CTRL: "Ctrl", KEY_ALT: "Alt",
	KEY_CAPSLOCK: "Verr. Maj", KEY_TAB: "Tab", KEY_ENTER: "Entrée", KEY_BACKSPACE: "Retour arrière",
	KEY_LEFT: "Flèche gauche", KEY_RIGHT: "Flèche droite", KEY_UP: "Flèche haut", KEY_DOWN: "Flèche bas",
	KEY_QUOTELEFT: "²", KEY_ESCAPE: "Échap", KEY_DELETE: "Suppr", KEY_INSERT: "Inser",
	KEY_HOME: "Début", KEY_END: "Fin", KEY_PAGEUP: "Page préc.", KEY_PAGEDOWN: "Page suiv.",
}

## Touche choisie pour chaque commande (nom → code de position physique).
static var choix := {}
## Vrai = on court sans rien tenir (comme Skyrim au départ) ; Verr. Maj le change, gardé d'une partie à l'autre.
static var toujours_courir := true


## Touche par défaut d'une commande (0 si la commande n'existe pas).
static func par_defaut(action: String) -> int:
	for a: Array in ACTIONS:                             # recherche dans la liste
		if a[0] == action:
			return int(a[2])
	return 0


## Remet toutes les touches par défaut (sans enregistrer).
static func remettre_par_defaut() -> void:
	choix.clear()
	for a: Array in ACTIONS:
		choix[String(a[0])] = int(a[2])                  # touche de Skyrim


## Lit les touches gardées ; une commande absente du fichier prend sa touche par défaut.
static func charger() -> void:
	remettre_par_defaut()                                # base : touches de Skyrim
	var f := ConfigFile.new()
	if f.load(FICHIER) != OK:                            # pas encore de fichier : on garde les défauts
		return
	for a: Array in ACTIONS:
		var nom: String = a[0]
		var t: int = int(f.get_value("touches", nom, int(a[2])))
		if t not in RESERVEES:                           # une touche réservée (fichier modifié à la main) est ignorée
			choix[nom] = t
	toujours_courir = bool(f.get_value("etat", "toujours_courir", true))


## Écrit les touches et le verrou de course dans user://touches.cfg.
static func enregistrer() -> void:
	var f := ConfigFile.new()
	for nom: String in choix:
		f.set_value("touches", nom, choix[nom])          # une ligne par commande
	f.set_value("etat", "toujours_courir", toujours_courir)
	f.save(FICHIER)


## Pose les touches choisies dans le moteur (remplace celles d'avant).
static func appliquer() -> void:
	for a: Array in ACTIONS:
		var nom: String = a[0]
		if not InputMap.has_action(nom):
			InputMap.add_action(nom)                     # la commande n'existait pas encore
		InputMap.action_erase_events(nom)                # retire l'ancienne touche
		var e := InputEventKey.new()
		e.physical_keycode = int(choix.get(nom, int(a[2])))   # position sur le clavier, pas la lettre
		InputMap.action_add_event(nom, e)


## Logique pure : donne la touche à la commande dans « table » (nom → touche). Si une autre commande
## l'avait, elle prend en échange l'ancienne touche (jamais deux commandes sur la même touche).
## Renvoie le message à afficher ; table n'est pas touchée si la touche est refusée.
static func affecter_dans(table: Dictionary, action: String, touche: int) -> String:
	if touche in RESERVEES:
		return "%s est réservée (² console, Échap menu, F3 mesures)." % nom_touche(touche)
	var ancienne: int = int(table.get(action, 0))
	if ancienne == touche:
		return ""                                        # rien ne change
	var message := ""
	for autre: String in table.keys():
		if autre != action and int(table[autre]) == touche:
			table[autre] = ancienne                      # échange : l'autre commande prend l'ancienne touche
			message = "%s était prise : « %s » passe sur %s (échange)." % [nom_touche(touche), libelle(autre), nom_touche(ancienne)]
	table[action] = touche
	return message


## Donne la touche à la commande (avec échange si besoin), la pose et l'enregistre.
static func affecter(action: String, touche: int) -> String:
	var m := affecter_dans(choix, action, touche)
	appliquer()                                          # effet immédiat
	enregistrer()                                        # gardé pour la prochaine partie
	return m


## Libellé d'une commande (pour l'écran).
static func libelle(action: String) -> String:
	for a: Array in ACTIONS:
		if a[0] == action:
			return String(a[1])
	return action


## Nom de la touche tel qu'il est écrit sur le clavier de Thierry (Z et non W sur AZERTY).
static func nom_touche(touche: int) -> String:
	if NOMS.has(touche):
		return String(NOMS[touche])                      # nom français des touches spéciales
	var lettre := DisplayServer.keyboard_get_keycode_from_physical(touche)   # lettre du clavier réel
	var t := OS.get_keycode_string(lettre if lettre != KEY_NONE else touche)
	return t if t != "" else "?"
