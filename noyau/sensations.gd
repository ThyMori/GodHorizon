# (1.88.0, demande de Thierry) Comment le personnage se sent, en mots, à côté de la température ressentie :
# « j'ai froid », « je meurs de soif », « je tousse », « je me sens bien »… Logique pure : on donne les niveaux
# des jauges (0 rien, 1 se fait sentir, 2 fort, 3 à bout : jeu/survie.gd) et les maux (jeu/soins.gd), on reçoit
# des phrases. Les phrases évitent les accords (le personnage n'a pas de genre imposé).
extends RefCounted

## Phrases par jauge et par niveau (1, 2, 3).
const FROID := ["", "j'ai froid", "j'ai très froid", "je gèle"]
const SOIF := ["", "j'ai soif", "j'ai très soif", "je meurs de soif"]
const FAIM := ["", "j'ai un petit creux", "j'ai faim", "je meurs de faim"]
const FATIGUE := ["", "j'ai besoin de repos", "je n'en peux plus", "je tombe de sommeil"]
const CHAUD := "j'ai trop chaud"


## Phrases décrivant l'état du personnage, les plus graves d'abord ; « je me sens bien » si rien ne cloche.
## `niveaux` : faim, soif, fatigue, froid → 0 à 3 ; `chaud` : trop chaud ; `mouille` : 0 à 1 ;
## `maux` : mal → gravité (0 à 1) ; `dort` : le personnage dort.
static func phrases(niveaux: Dictionary, chaud: bool, mouille: float, maux: Dictionary, dort := false) -> Array[String]:
	var liste: Array[String] = []
	var g_rhume := float(maux.get("rhume", 0.0))
	if g_rhume >= 0.5:
		liste.append("je me sens malade, je tousse")
	elif g_rhume >= 0.15:
		liste.append("je tousse")
	var g_ventre := float(maux.get("ventre", 0.0))
	if g_ventre >= 0.5:
		liste.append("j'ai très mal au ventre")
	elif g_ventre >= 0.1:
		liste.append("j'ai mal au ventre")
	var g_brulure := float(maux.get("brulure", 0.0))
	if g_brulure >= 0.5:
		liste.append("je suis brûlé, ça fait très mal")
	elif g_brulure >= 0.1:
		liste.append("ça me brûle")
	var g_plaie := float(maux.get("plaie", 0.0))
	if g_plaie >= 0.5:
		liste.append("ma plaie est infectée")
	elif g_plaie >= 0.1:
		liste.append("ma plaie me fait mal")
	var froid := clampi(int(niveaux.get("froid", 0)), 0, 3)
	if froid > 0:
		liste.append(FROID[froid])
	elif chaud:
		liste.append(CHAUD)
	for jauge: String in ["soif", "faim", "fatigue"]:
		var n := clampi(int(niveaux.get(jauge, 0)), 0, 3)
		if n > 0:
			liste.append(_table(jauge)[n])
	if mouille >= 0.7:
		liste.append("je suis trempé")
	elif mouille >= 0.3:
		liste.append("je suis mouillé")
	if liste.is_empty():
		liste.append("je dors" if dort else "je me sens bien")
	return liste


## Le texte à afficher : « Tu te sens : j'ai froid, j'ai soif » (la première lettre n'est pas modifiée).
static func texte(niveaux: Dictionary, chaud: bool, mouille: float, maux: Dictionary, dort := false) -> String:
	return ", ".join(phrases(niveaux, chaud, mouille, maux, dort))


# Table des phrases d'une jauge.
static func _table(jauge: String) -> Array:
	match jauge:
		"soif":
			return SOIF
		"faim":
			return FAIM
	return FATIGUE
