# Saisons de la végétation à l'écran (1.46.0) : une fois par seconde, prend le jour de l'année au lieu du
# personnage (hémisphère sud : six mois de décalage, noyau/fruits.gd) et l'envoie aux feuillus
# (monde/foret.gd → arbre.gdshader), à l'herbe et aux fougères (monde/herbe.gd) et au sol vu de loin (sol
# proche et horizon : sol_reel.gdshaderinc). Tout se règle dans les shaders : rien n'est replanté.
# Commande « saison » : état du jour ; « saison <jour> » ou « saison <mois> » : aperçu d'un autre moment de
# l'année (végétation seulement, pas l'heure ni les fruits) ; « saison reel » : retour au vrai jour.
# 1.49.0 : le calendrier suit le biome du lieu du personnage (noyau/climat.gd) ; commande « climat ».
# Créé par monde._ready (comme le chronomètre), pas de nœud dans la scène.
extends Node

const FRUITS := preload("res://noyau/fruits.gd")          # jour de l'année du lieu
const SAISONS := preload("res://noyau/saisons.gd")        # calendrier de la végétation (logique pure)
const CLIMAT := preload("res://noyau/climat.gd")          # (1.49.0) biome du lieu (climat réel de Köppen)
const CHARTE := preload("res://interface/charte.gd")      # couleurs du sol de loin
const HERBE := preload("res://monde/herbe.gd")            # couleur de l'herbe de saison (aussi pour les prés de loin)
## Mois (pour « saison octobre ») : jour du 15 de chaque mois.
const MOIS := {"janvier": 14, "fevrier": 45, "mars": 73, "avril": 104, "mai": 134, "juin": 165, "juillet": 195,
	"aout": 226, "septembre": 257, "octobre": 287, "novembre": 318, "decembre": 348}

var temps: Node                                           # horloge du jeu (temps.gd : maintenant(), lieu)
var foret: Node                                           # arbres
var herbe: Node                                           # herbe, sous-bois
var materiaux: Array = []                                # sol proche et horizon
var jour_force := -1.0                                    # jour imposé par la commande (-1 : le vrai)
var jour := 0.0                                           # dernier jour envoyé
var biome := {}                                           # (1.49.0) biome du lieu du personnage (noyau/climat.gd)
var _revue := -10.0                                       # instant (s, horloge du PC) du dernier envoi


func _process(_delta: float) -> void:
	var horloge := Time.get_ticks_msec() / 1000.0
	if horloge - _revue < 1.0 or temps == null:
		return                                            # une fois par seconde suffit
	_revue = horloge
	var lieu: Vector2 = temps.get("lieu")                 # lieu du personnage (lat, lon)
	jour = jour_force if jour_force >= 0.0 else FRUITS.jour_du_lieu(float(temps.call("maintenant")), lieu.x)
	biome = CLIMAT.biome(lieu.x, lieu.y)                  # (1.49.0) climat réel ici : calendrier, herbe sèche…
	_envoyer(jour)


# Règle les feuillus, l'herbe et le sol de loin pour le jour j.
func _envoyer(j: float) -> void:
	foret.call("regler_saison", j, biome)                 # feuillus (dans leur shader), calendrier du climat
	herbe.call("regler_saison", j, biome)                 # herbe et fougères
	var s := SAISONS.sol(j, biome)                               # [automne, hiver, sèche]
	var poids := s.x + s.y                                # forêts : roux d'automne ou bois nus
	var bois := CHARTE.SOL_HIVER
	if poids > 0.001:
		bois = (CHARTE.SOL_AUTOMNE * s.x + CHARTE.SOL_HIVER * s.y) / poids   # mélange des deux selon la saison
	var pre := HERBE.couleur_herbe(j, biome)                     # prés : comme l'herbe de près
	for m: ShaderMaterial in materiaux:
		m.set_shader_parameter("sol_saison_bois", Color(bois.r, bois.g, bois.b))
		m.set_shader_parameter("sol_saison_bois_part", minf(poids * 0.6, 0.6))   # conifères mêlés : jamais tout brun
		m.set_shader_parameter("sol_saison_pre", Color(pre.r, pre.g, pre.b))
		m.set_shader_parameter("sol_saison_pre_part", pre.a * 0.8)


## Commande « saison ».
func commande(mots: PackedStringArray) -> String:
	if mots.size() >= 1:
		var mot := mots[0].to_lower()
		if mot == "reel":
			jour_force = -1.0
		elif MOIS.has(mot):
			jour_force = float(MOIS[mot])
		elif mot.is_valid_float():
			jour_force = fposmod(mot.to_float(), 365.0)
		else:
			return "saison <jour 0-364> ou saison <mois> (janvier… decembre, sans accent) ; saison reel : retour au vrai jour."
		_revue = -10.0                                    # envoyé à la prochaine image
		_process(0.0)
	var vrai := jour_force < 0.0
	var f := SAISONS.feuillus(jour, biome)
	return "Jour %d de l'année du lieu%s, climat %s : %s. Feuillus : %d %% des feuilles%s." % [
		int(jour), "" if vrai else " (APERÇU : « saison reel » pour revenir)", biome.get("nom", "?"), SAISONS.nom(jour, biome),
		int(f.x * 100.0), " (couleurs d'automne)" if f.y > 0.3 and f.x > 0.05 else ""]


## (1.49.0) Commande « climat » : climat réel et biome ici.
func commande_climat(_mots: PackedStringArray) -> String:
	var lieu: Vector2 = temps.get("lieu")                 # lieu du personnage
	return CLIMAT.texte(CLIMAT.biome(lieu.x, lieu.y))
