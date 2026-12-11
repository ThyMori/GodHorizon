# Profil de déplacement : les tailles des zones calculées autour du joueur, réunies en un seul endroit.
# À pied (par défaut), un sol fin sur 3 × 3 morceaux suffit ; un cheval, une voiture de course ou un
# paquebot (yeux à 30 m) demandent un sol fin plus large, un préchargement dans le sens de la marche
# et des vagues plus loin. Le sol (sol.gd) et la mer (mer.gd) lisent leurs tailles ici à chaque image :
# changer de profil (commande « profil ») les fait suivre tout seuls. Logique pure, sans nœud.
extends RefCounted

const AFFICHAGE := preload("res://noyau/affichage.gd")   # (1.87.0) réglages d'affichage de Thierry

## Les profils. rayon_fin : morceaux de 256 m fins (4 m, collision) autour du joueur ; rayon : morceaux
## affichés (12 au plus, à cause du masque de l'horizon) ; avance : secondes de trajet préchargées devant ;
## mer : côté de la mer à vagues (m, 300 points par côté) ; vagues_fin : distance où les vagues sont effacées (m) ;
## sol_net : demi-côté (m) de la carte du sol réel à 1 m autour du joueur (noyau/sol_reel.gd, 2 × sol_net points par côté) ;
## 0 = pas de carte nette, seulement la carte à 5 m (bâtiments en ronds) ; 1.20.3 : 1 024 m à pied (repeinte tous les 340 m,
## 8 Mo envoyés à la carte graphique au lieu de 19), commande « sol net <m> » pour essayer une autre taille ;
## arbres : distance (m) jusqu'où la forêt est plantée (monde/foret.gd) ; arbres_detail : au-delà, formes simplifiées ;
## herbe : distance (m) jusqu'où pousse l'herbe des prairies et champs (monde/herbe.gd) ;
## collisions : distance (m) jusqu'où les troncs, rochers et murs bloquent (monde/foret.gd 1.30.0, monde/batiments.gd) ;
## batiments : distance (m) jusqu'où les bâtiments sont construits (monde/batiments.gd, 1.32.0) ;
## interieurs : distance (m) jusqu'où les bâtiments à porte ont leur intérieur (monde/interieurs.gd, 1.33.0) ;
## fenetres : distance (m) jusqu'où les fenêtres sont de vrais trous vitrés, au-delà des aplats sombres (monde/batiments.gd, 1.36.0) ;
## reperes : distance (m) jusqu'où les repères personnels montrent leur nom dans le monde (jeu/reperes.gd, 1.44.0) ;
## plaques : distance (m) jusqu'où les plaques de numéro sont posées près des portes (monde/plaques.gd, 1.48.0) ;
## textures_herbe : distance (m) jusqu'où l'herbe, les fougères, les ronces et les autres plantes ont une texture de feuillage (monde/herbe.gdshader, 1.67.0) ;
## rodeurs : distance (m) maximale d'apparition des rôdeurs de la nuit (jeu/rodeurs.gd, 1.70.0) ;
## textures : distance (m) jusqu'où les murs, toits et planchers ont leur texture de détail, fondue dès 55 % de cette distance, couleur unie au-delà (monde/batiment.gdshader, 1.62.0).
const PROFILS := {
	"a_pied": {"rayon_fin": 1, "rayon": 7, "avance": 0.0, "mer": 1200.0, "vagues_fin": 560.0, "sol_net": 1024.0, "arbres": 400.0, "arbres_detail": 150.0, "herbe": 60.0, "collisions": 150.0, "batiments": 1200.0, "interieurs": 40.0, "fenetres": 200.0, "reperes": 5000.0, "plaques": 60.0, "textures": 45.0, "textures_sol": 90.0, "textures_arbres": 70.0, "textures_herbe": 16.0, "rodeurs": 70.0},     # marche, course, voilier
	"cheval": {"rayon_fin": 2, "rayon": 7, "avance": 3.0, "mer": 1200.0, "vagues_fin": 560.0, "sol_net": 1024.0, "arbres": 400.0, "arbres_detail": 150.0, "herbe": 60.0, "collisions": 150.0, "batiments": 1200.0, "interieurs": 40.0, "fenetres": 200.0, "reperes": 5000.0, "plaques": 60.0, "textures": 45.0, "textures_sol": 90.0, "textures_arbres": 70.0, "textures_herbe": 16.0, "rodeurs": 70.0},     # galop, jetski (≈ 15 m/s)
	"voiture": {"rayon_fin": 2, "rayon": 10, "avance": 5.0, "mer": 1200.0, "vagues_fin": 560.0, "sol_net": 1536.0, "arbres": 600.0, "arbres_detail": 200.0, "herbe": 40.0, "collisions": 250.0, "batiments": 1500.0, "interieurs": 40.0, "fenetres": 300.0, "reperes": 20000.0, "plaques": 60.0, "textures": 45.0, "textures_sol": 90.0, "textures_arbres": 70.0, "textures_herbe": 16.0, "rodeurs": 70.0},   # voiture rapide (jusqu'à 80 m/s)
	"paquebot": {"rayon_fin": 1, "rayon": 7, "avance": 0.0, "mer": 3000.0, "vagues_fin": 1400.0, "sol_net": 1024.0, "arbres": 400.0, "arbres_detail": 150.0, "herbe": 40.0, "collisions": 150.0, "batiments": 1200.0, "interieurs": 40.0, "fenetres": 200.0, "reperes": 20000.0, "plaques": 60.0, "textures": 45.0, "textures_sol": 90.0, "textures_arbres": 70.0, "textures_herbe": 16.0, "rodeurs": 70.0},  # yeux à 30 m, lent
}

## Nom du profil en cours (le même pour tout le jeu).
static var actuel := "a_pied"


## Valeur d'un réglage du profil en cours.
static func valeur(nom: String) -> float:
	var p: Dictionary = PROFILS[actuel]                # réglages du profil en cours
	return float(p[nom]) * AFFICHAGE.echelle_profil(nom)   # (1.87.0) × le réglage « Affichage » du joueur


## Change de profil ; faux si le nom est inconnu.
static func choisir(nom: String) -> bool:
	if not PROFILS.has(nom):
		return false
	actuel = nom
	return true
