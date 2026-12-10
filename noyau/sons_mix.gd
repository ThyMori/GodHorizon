# Mélange des sons (1.75.0) : toute la logique « combien de vent, de pluie, d'oiseaux… ? » en fonctions pures,
# sans nœud ni lecteur audio (jeu/sons.gd les appelle et joue les fichiers de sons/). Chaque part va de 0 (rien) à 1 (plein).
extends RefCounted

## Catégories de volume réglables par le joueur (menu « Sons », commande « son »), de 0 à 1.
const CATEGORIES := ["general", "ambiances", "pas", "actions", "musique"]
## Volume de départ de chaque catégorie.
const VOLUMES_DEFAUT := {"general": 0.8, "ambiances": 0.8, "pas": 0.7, "actions": 0.8, "musique": 0.4}
## Libellé de chaque catégorie dans le menu.
const LIBELLES := {"general": "Général", "ambiances": "Ambiances (vent, pluie, nature)", "pas": "Pas", "actions": "Actions (portes, outils…)", "musique": "Musique lointaine"}


## Volume linéaire (0 à 1, courbe douce) → décibels pour un bus ; 0 coupe complètement.
static func db(volume: float) -> float:
	var v := clampf(volume, 0.0, 1.0)
	return -80.0 if v <= 0.001 else linear_to_db(v * v)          # courbe en carré : le curseur reste progressif


## Part de vent entendu d'après la vitesse du vent (m/s) : rien sous 1 m/s, plein vers 12 m/s.
static func part_vent(vitesse: float) -> float:
	return smoothstep(1.0, 12.0, vitesse)


## Part de vent violent (rafales en m/s) : commence vers 10 m/s, plein vers 22.
static func part_vent_fort(rafales: float) -> float:
	return smoothstep(10.0, 22.0, rafales)


## Part de pluie entendue d'après les précipitations (mm/h) : bruine dès 0,1, grosse averse vers 6.
static func part_pluie(mm_h: float) -> float:
	return smoothstep(0.05, 6.0, mm_h)


## Part de jour d'après la hauteur du soleil (degrés) : nuit sous -6° (fin du crépuscule civil), plein jour dès 8°.
static func part_jour(hauteur: float) -> float:
	return smoothstep(-6.0, 8.0, hauteur)


## Part de chants d'oiseaux : le jour surtout, plus fournis à l'aube et au crépuscule (soleil bas), nuls par mauvais temps.
static func part_oiseaux(hauteur: float, pluie: float, rafales: float, temperature: float) -> float:
	var aube := 1.0 - smoothstep(12.0, 40.0, hauteur)             # soleil bas : chorale
	var chant := part_jour(hauteur) * (0.55 + 0.45 * aube)
	var calme := (1.0 - part_pluie(pluie)) * (1.0 - part_vent_fort(rafales))
	return chant * calme * smoothstep(1.0, 12.0, temperature)    # peu d'oiseaux par grand froid


## Part de grillons et d'insectes de nuit : nuit tombée, assez doux, pas de pluie ni de gros vent.
static func part_insectes(hauteur: float, pluie: float, rafales: float, temperature: float) -> float:
	var nuit := 1.0 - smoothstep(-8.0, 2.0, hauteur)
	return nuit * smoothstep(9.0, 17.0, temperature) * (1.0 - part_pluie(pluie)) * (1.0 - part_vent_fort(rafales))


## Part de proximité : 1 tout près, 0 à `portee` m ou plus (décroît en douceur, plus vite de près : le son d'une source diminue vite).
static func proche(distance: float, portee: float) -> float:
	if portee <= 0.0 or distance >= portee:
		return 0.0
	var t := 1.0 - distance / portee
	return t * t


## Lissage exponentiel : la valeur `courante` se rapproche de `cible` avec la constante de temps `tau` (s) pendant `dt` s.
static func lisser(courante: float, cible: float, dt: float, tau: float) -> float:
	if tau <= 0.0:
		return cible
	return lerpf(courante, cible, 1.0 - exp(-dt / tau))


## Fréquence de coupure (Hz) du filtre des ambiances : 20 000 dehors, étouffé (~1 400) dans une pièce fermée.
static func coupure_ambiances(dedans: float) -> float:
	return lerpf(20000.0, 1400.0, clampf(dedans, 0.0, 1.0))


## Nom du revêtement entendu sous les pas d'après la classe du sol (numéros de noyau/sol_reel.gd), la neige au sol (cm),
## l'eau et le bâtiment : « herbe », « gravier », « dur », « sable », « boue », « neige », « bois » ou « eau ».
## Les classes sont passées par numéro (le fichier du sol réel n'est pas chargé ici) : voir CLASSES_PAS.
static func revetement(classe: int, neige_cm: float, dans_eau: bool, dans_batiment: bool) -> String:
	if dans_eau:
		return "eau"
	if dans_batiment:
		return "bois"
	var r: String = CLASSES_PAS.get(classe, "herbe")
	if neige_cm >= 2.0 and r in ["herbe", "boue", "gravier"]:
		return "neige"                                           # la neige recouvre l'herbe, la terre et les cailloux, pas le bitume déblayé
	return r


## Revêtement de chaque classe du sol réel (même ordre que SOL_REEL : RIEN, CHAMP, PRAIRIE, FORET, HUMIDE, SABLE, ROCHE, GLACE,
## VILLE, ACTIVITE, EQUIPEMENT, BATI, ROUTE, CHEMIN, RAIL, VERGER, VIGNE, LANDE, ROSELIERE, MARECAGE).
const CLASSES_PAS := {0: "herbe", 1: "herbe", 2: "herbe", 3: "herbe", 4: "boue", 5: "sable", 6: "dur", 7: "neige", 8: "dur", 9: "dur",
	10: "herbe", 11: "dur", 12: "dur", 13: "gravier", 14: "gravier", 15: "herbe", 16: "herbe", 17: "herbe", 18: "boue", 19: "boue"}


## Longueur d'un pas (m) selon l'allure (« marche », « course », « sprint », « discrétion »).
static func longueur_pas(allure: String) -> float:
	match allure:
		"sprint":
			return 1.9
		"course":
			return 1.4
		"discrétion":
			return 0.55
	return 0.78


## Niveau d'un pas (dB, 0 = référence) selon l'allure : la discrétion est feutrée, le sprint claque.
static func niveau_pas(allure: String) -> float:
	match allure:
		"sprint":
			return 3.0
		"course":
			return 0.0
		"discrétion":
			return -12.0
	return -4.0


## Contexte de la musique → nom de la piste voulue ("" = silence conseillé). Contexte : jour (0 à 1), pluie (mm/h),
## neige (bool, qui tombe ou couvre le sol), ressenti (°C), danger (0 à 1), feu (feu allumé à moins de 12 m), sante (0 à 1), abri (sous un toit).
## Ordre des priorités : danger ou santé basse, feu apaisant, froid, nuit, pluie, jour.
static func piste_voulue(c: Dictionary) -> String:
	var danger: float = c.get("danger", 0.0)
	var sante: float = c.get("sante", 1.0)
	var jour: float = c.get("jour", 1.0)
	var ressenti: float = c.get("ressenti", 12.0)
	if danger > 0.3 or sante < 0.3:
		return "musique_danger"
	if bool(c.get("feu", false)):
		return "musique_feu"
	if bool(c.get("neige", false)) or ressenti < 0.0:
		return "musique_froid"
	if jour < 0.4:
		return "musique_nuit"
	if float(c.get("pluie", 0.0)) > 0.3 or jour < 0.7:
		return "musique_calme"
	return "musique_jour"


## Silence (s) avant la prochaine pièce de musique : long et irrégulier ; plus court quand ça va mal (tension), plus long en plein jour calme.
static func silence_avant(piste: String, tirage: float) -> float:
	var base := 60.0 if piste == "musique_danger" else (150.0 if piste == "musique_jour" else 110.0)
	return base * (0.6 + 1.4 * clampf(tirage, 0.0, 1.0))         # de 0,6 à 2 fois la base


## Pause (s) entre deux hurlements ou cris d'animaux de nuit selon l'obscurité (0 à 1) : plus souvent par nuit noire.
static func attente_cri(obscurite: float, tirage: float) -> float:
	return lerpf(160.0, 55.0, clampf(obscurite, 0.0, 1.0)) * (0.5 + clampf(tirage, 0.0, 1.0))
