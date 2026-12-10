# Icônes des objets (1.68.0) : un petit dessin en formes simples (cercles, polygones) pour chaque objet du
# sac, dessiné en code (greybox : pas d'image). La forme et la couleur de chaque objet sont dans
# interface/charte.gd (ICONES). `Icone` est un Control qui se dessine ; `dessiner` sert à tout autre élément.
extends Control

const CHARTE := preload("res://interface/charte.gd")    # formes et couleurs des icônes
const ARTISANAT := preload("res://noyau/artisanat.gd")  # (1.72.0) icônes des objets d'artisanat (données)

## Objet à dessiner (clé de CHARTE.ICONES) ; vide : rien. Si on le change, l'icône se redessine.
var objet := "":
	set(v):
		objet = v
		queue_redraw()


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE            # le clic passe au bouton dessous


func _draw() -> void:
	var cote := minf(size.x, size.y)
	dessiner(self, objet, Rect2((size - Vector2(cote, cote)) * 0.5, Vector2(cote, cote)))


## (1.72.0) [forme, couleur] d'un objet : CHARTE.ICONES, sinon le champ « icone » des données d'artisanat ; [] : rien.
static func icone_de(objet_nom: String) -> Array:
	if CHARTE.ICONES.has(objet_nom):
		return CHARTE.ICONES[objet_nom]
	ARTISANAT.charger()
	if ARTISANAT.objets.has(objet_nom) and (ARTISANAT.objets[objet_nom] as Dictionary).get("icone") is Array:
		var ic: Array = (ARTISANAT.objets[objet_nom] as Dictionary)["icone"]
		return [str(ic[0]), CHARTE.COULEURS_METIERS.get(str(ic[1]), Color(0.6, 0.6, 0.6))]
	return []


## Dessine l'objet dans le carré r de l'élément c.
static func dessiner(c: CanvasItem, objet_nom: String, r: Rect2) -> void:
	if objet_nom == "":
		return
	var def: Array = icone_de(objet_nom)
	if def.is_empty():
		return
	var forme: String = def[0]
	var col: Color = def[1]
	var sombre := col.darkened(0.4)
	var clair := col.lightened(0.35)
	var contour: Color = CHARTE.ICONE_CONTOUR
	match forme:
		"baies":                                          # trois mûres
			for q: Vector3 in [Vector3(0.35, 0.60, 0.17), Vector3(0.62, 0.62, 0.17), Vector3(0.48, 0.36, 0.17)]:
				_disque(c, r, Vector2(q.x, q.y), q.z, col, contour)
		"cerises":                                        # deux cerises et leur queue
			c.draw_line(_p(r, 0.36, 0.55), _p(r, 0.52, 0.15), CHARTE.ICONES["branche"][1], 2.0)
			c.draw_line(_p(r, 0.66, 0.55), _p(r, 0.52, 0.15), CHARTE.ICONES["branche"][1], 2.0)
			_disque(c, r, Vector2(0.34, 0.66), 0.18, col, contour)
			_disque(c, r, Vector2(0.66, 0.66), 0.18, col, contour)
		"grappe":                                         # pyramide de grains
			for i in 3:
				for j in 3 - i:
					_disque(c, r, Vector2(0.28 + 0.22 * j + 0.11 * i, 0.30 + 0.20 * i), 0.11, col, contour)
		"fruit":                                          # pomme ou poire : corps, queue, feuille
			_disque(c, r, Vector2(0.5, 0.58), 0.30, col, contour)
			c.draw_line(_p(r, 0.5, 0.30), _p(r, 0.52, 0.14), CHARTE.ICONES["branche"][1], 2.0)
			c.draw_colored_polygon(_pts(r, [0.54, 0.18, 0.74, 0.12, 0.64, 0.28]), Color(0.30, 0.45, 0.20))
		"chataigne":                                      # bogue piquante
			_disque(c, r, Vector2(0.5, 0.52), 0.26, col, contour)
			for k in 10:
				var a := TAU * k / 10.0
				c.draw_line(_p(r, 0.5 + cos(a) * 0.26, 0.52 + sin(a) * 0.26), _p(r, 0.5 + cos(a) * 0.38, 0.52 + sin(a) * 0.38), sombre, 2.0)
		"branche", "baton":                               # bout de bois, avec une brindille
			var l := 4.0 if forme == "baton" else 6.0
			c.draw_line(_p(r, 0.15, 0.82), _p(r, 0.85, 0.18), contour, l + 2.0)
			c.draw_line(_p(r, 0.15, 0.82), _p(r, 0.85, 0.18), col, l)
			if forme == "branche":
				c.draw_line(_p(r, 0.48, 0.52), _p(r, 0.66, 0.66), col, 3.0)
				c.draw_line(_p(r, 0.60, 0.40), _p(r, 0.40, 0.28), col, 3.0)
		"lingot":                                         # (1.75.0) barre de métal et reflet
			c.draw_colored_polygon(_pts(r, [0.14, 0.62, 0.30, 0.34, 0.86, 0.34, 0.70, 0.62]), col)
			c.draw_colored_polygon(_pts(r, [0.14, 0.62, 0.70, 0.62, 0.70, 0.76, 0.14, 0.76]), col.darkened(0.3))
			c.draw_polyline(_pts(r, [0.14, 0.62, 0.30, 0.34, 0.86, 0.34, 0.70, 0.62, 0.14, 0.62]), contour, 1.5)
			c.draw_line(_p(r, 0.34, 0.42), _p(r, 0.74, 0.42), col.lightened(0.35), 2.0)
		"chiffon":                                        # tissu déchiré
			c.draw_colored_polygon(_pts(r, [0.16, 0.30, 0.46, 0.22, 0.84, 0.30, 0.78, 0.60, 0.86, 0.80, 0.50, 0.72, 0.20, 0.82, 0.26, 0.55]), col)
			c.draw_polyline(_pts(r, [0.16, 0.30, 0.46, 0.22, 0.84, 0.30, 0.78, 0.60, 0.86, 0.80, 0.50, 0.72, 0.20, 0.82, 0.26, 0.55, 0.16, 0.30]), contour, 1.5)
		"tasse":                                          # (1.84.0) tasse de tisane fumante
			c.draw_colored_polygon(_pts(r, [0.22, 0.42, 0.70, 0.42, 0.64, 0.80, 0.28, 0.80]), CHARTE.ICONES["chiffon"][1])
			c.draw_colored_polygon(_pts(r, [0.26, 0.46, 0.66, 0.46, 0.65, 0.54, 0.27, 0.54]), col)
			c.draw_arc(_p(r, 0.76, 0.56), r.size.x * 0.10, -PI * 0.5, PI * 0.5, 10, contour, 3.0)
			c.draw_line(_p(r, 0.38, 0.32), _p(r, 0.42, 0.14), clair, 2.0)
			c.draw_line(_p(r, 0.56, 0.32), _p(r, 0.52, 0.14), clair, 2.0)
		"herbe":                                          # (1.82.0) trois feuilles sur leurs tiges
			for q: Vector3 in [Vector3(0.32, 0.46, -0.3), Vector3(0.50, 0.30, 0.0), Vector3(0.68, 0.46, 0.3)]:
				c.draw_line(_p(r, 0.5, 0.88), _p(r, q.x, q.y + 0.18), sombre, 2.0)
				c.draw_colored_polygon(_ellipse(r, Vector2(q.x, q.y), Vector2(0.10, 0.20)), col)
		"fleur":                                          # (1.82.0) fleur à pétales et tige
			c.draw_line(_p(r, 0.5, 0.88), _p(r, 0.5, 0.50), Color(0.25, 0.42, 0.20), 3.0)
			for k in 6:
				var a := TAU * k / 6.0
				_disque(c, r, Vector2(0.5 + cos(a) * 0.15, 0.38 + sin(a) * 0.15), 0.09, col, contour)
			_disque(c, r, Vector2(0.5, 0.38), 0.07, Color(0.90, 0.70, 0.20), contour)
		"rosette":                                        # (1.82.0) rosette de feuilles (joubarbe, mousse)
			for k in 8:
				var a := TAU * k / 8.0
				c.draw_colored_polygon(_ellipse(r, Vector2(0.5 + cos(a) * 0.17, 0.55 + sin(a) * 0.17), Vector2(0.11, 0.11)), col if k % 2 == 0 else sombre)
			_disque(c, r, Vector2(0.5, 0.55), 0.10, clair, contour)
		"ecorce":                                         # (1.82.0) bande d'écorce roulée
			_boite_ronde(c, r, Rect2(0.16, 0.34, 0.68, 0.34), col, contour)
			c.draw_line(_p(r, 0.20, 0.51), _p(r, 0.80, 0.51), sombre, 2.0)
		"goutte":                                         # (1.82.0) goutte de résine
			c.draw_colored_polygon(_pts(r, [0.50, 0.14, 0.68, 0.52, 0.64, 0.72, 0.50, 0.82, 0.36, 0.72, 0.32, 0.52]), col)
			c.draw_line(_p(r, 0.42, 0.50), _p(r, 0.46, 0.68), clair, 2.0)
		"bandage":                                        # (1.78.0) rouleau de bande et son bout qui pend
			_boite_ronde(c, r, Rect2(0.18, 0.30, 0.64, 0.40), col, contour)
			c.draw_line(_p(r, 0.18, 0.50), _p(r, 0.82, 0.50), sombre, 2.0)
			c.draw_colored_polygon(_pts(r, [0.60, 0.70, 0.78, 0.70, 0.84, 0.88, 0.66, 0.88]), clair)
		"corde":                                          # corde enroulée
			for k in 3:
				c.draw_arc(_p(r, 0.5, 0.5), r.size.x * (0.14 + 0.09 * k), 0.0, TAU, 20, col if k % 2 == 0 else sombre, 4.0)
		"eclat":                                          # éclat de verre : triangle clair aux arêtes vives
			c.draw_colored_polygon(_pts(r, [0.20, 0.78, 0.46, 0.16, 0.82, 0.62, 0.52, 0.84]), col)
			c.draw_colored_polygon(_pts(r, [0.46, 0.16, 0.82, 0.62, 0.52, 0.52]), clair)
			c.draw_polyline(_pts(r, [0.20, 0.78, 0.46, 0.16, 0.82, 0.62, 0.52, 0.84, 0.20, 0.78]), contour, 1.5)
		"miroir":                                         # miroir de poche : glace ronde, poignée
			c.draw_line(_p(r, 0.50, 0.62), _p(r, 0.50, 0.92), contour, 8.0)
			c.draw_line(_p(r, 0.50, 0.62), _p(r, 0.50, 0.92), CHARTE.MIROIR_CADRE, 6.0)
			_disque(c, r, Vector2(0.5, 0.38), 0.30, CHARTE.MIROIR_CADRE, contour)
			_disque(c, r, Vector2(0.5, 0.38), 0.24, col, contour)
			c.draw_line(_p(r, 0.38, 0.28), _p(r, 0.50, 0.22), clair, 2.5)
		"torche":                                         # manche, chiffon et flamme
			c.draw_line(_p(r, 0.5, 0.92), _p(r, 0.5, 0.40), contour, 8.0)
			c.draw_line(_p(r, 0.5, 0.92), _p(r, 0.5, 0.40), col, 6.0)
			c.draw_colored_polygon(_pts(r, [0.38, 0.40, 0.62, 0.40, 0.58, 0.26, 0.42, 0.26]), CHARTE.ICONES["chiffon"][1])
			c.draw_colored_polygon(_pts(r, [0.40, 0.28, 0.60, 0.28, 0.54, 0.12, 0.50, 0.02, 0.44, 0.14]), CHARTE.FEU_FLAMME)
		"rouleau":                                        # sac de couchage roulé
			_boite_ronde(c, r, Rect2(0.14, 0.30, 0.72, 0.42), col, contour)
			c.draw_line(_p(r, 0.34, 0.30), _p(r, 0.34, 0.72), CHARTE.ICONES["cordage"][1], 3.0)
			c.draw_line(_p(r, 0.66, 0.30), _p(r, 0.66, 0.72), CHARTE.ICONES["cordage"][1], 3.0)
		"paillasse":                                      # matelas vu de dessus avec son oreiller
			_boite_ronde(c, r, Rect2(0.12, 0.28, 0.76, 0.44), col, contour)
			_boite_ronde(c, r, Rect2(0.16, 0.34, 0.20, 0.32), clair, contour)
		"abri":                                           # appentis : toit incliné et poteaux
			c.draw_colored_polygon(_pts(r, [0.10, 0.34, 0.90, 0.58, 0.90, 0.68, 0.10, 0.44]), col)
			c.draw_line(_p(r, 0.16, 0.40), _p(r, 0.16, 0.88), CHARTE.ICONES["branche"][1], 4.0)
			c.draw_line(_p(r, 0.82, 0.62), _p(r, 0.82, 0.88), CHARTE.ICONES["branche"][1], 4.0)
		"barricade":                                      # panneau de planches cloué sur deux liteaux
			for k in 4:
				c.draw_rect(Rect2(_p(r, 0.14, 0.18 + 0.17 * k), r.size * Vector2(0.72, 0.13)), col)
			c.draw_line(_p(r, 0.28, 0.12), _p(r, 0.28, 0.88), CHARTE.ICONES["branche"][1], 4.0)
			c.draw_line(_p(r, 0.72, 0.12), _p(r, 0.72, 0.88), CHARTE.ICONES["branche"][1], 4.0)
		"conserve":                                       # boîte cylindrique
			_boite_ronde(c, r, Rect2(0.26, 0.24, 0.48, 0.58), col, contour)
			c.draw_rect(Rect2(_p(r, 0.26, 0.42), r.size * Vector2(0.48, 0.18)), CHARTE.ICONES["abri"][1])
			c.draw_line(_p(r, 0.26, 0.28), _p(r, 0.74, 0.28), clair, 2.0)
		"paquet", "sachet":                               # paquet ou sachet fermé en haut
			_boite_ronde(c, r, Rect2(0.24, 0.20, 0.52, 0.64), col, contour)
			c.draw_rect(Rect2(_p(r, 0.30, 0.38), r.size * Vector2(0.40, 0.22)), clair)
			if forme == "sachet":
				c.draw_line(_p(r, 0.24, 0.22), _p(r, 0.76, 0.22), sombre, 3.0)
		"pain":                                           # miche
			c.draw_colored_polygon(_ellipse(r, Vector2(0.5, 0.58), Vector2(0.36, 0.26)), col)
			for k in 3:
				c.draw_line(_p(r, 0.34 + 0.15 * k, 0.40), _p(r, 0.42 + 0.15 * k, 0.56), sombre, 2.0)
		"pot":                                            # pot de miel et son couvercle
			_boite_ronde(c, r, Rect2(0.26, 0.34, 0.48, 0.48), col, contour)
			c.draw_rect(Rect2(_p(r, 0.22, 0.22), r.size * Vector2(0.56, 0.14)), CHARTE.ICONES["conserve"][1])
		"bouteille":                                      # goulot et corps
			c.draw_colored_polygon(_pts(r, [0.42, 0.10, 0.58, 0.10, 0.58, 0.30, 0.72, 0.42, 0.72, 0.88, 0.28, 0.88, 0.28, 0.42, 0.42, 0.30]), col)
			c.draw_rect(Rect2(_p(r, 0.28, 0.58), r.size * Vector2(0.44, 0.14)), clair)
		"gourde":                                         # gourde ronde et bouchon
			_disque(c, r, Vector2(0.5, 0.60), 0.30, col, contour)
			c.draw_rect(Rect2(_p(r, 0.42, 0.12), r.size * Vector2(0.16, 0.18)), sombre)
		"veste", "pull":                                  # haut avec manches
			c.draw_colored_polygon(_pts(r, [0.34, 0.14, 0.66, 0.14, 0.92, 0.34, 0.80, 0.52, 0.70, 0.42, 0.70, 0.88, 0.30, 0.88, 0.30, 0.42, 0.20, 0.52, 0.08, 0.34]), col)
			if forme == "veste":
				c.draw_line(_p(r, 0.5, 0.14), _p(r, 0.5, 0.88), sombre, 2.0)
		"manteau", "cape":                                # long manteau, cape évasée
			if forme == "cape":
				c.draw_colored_polygon(_pts(r, [0.38, 0.12, 0.62, 0.12, 0.92, 0.88, 0.08, 0.88]), col)
			else:
				c.draw_colored_polygon(_pts(r, [0.34, 0.10, 0.66, 0.10, 0.92, 0.36, 0.80, 0.52, 0.70, 0.42, 0.72, 0.92, 0.28, 0.92, 0.30, 0.42, 0.20, 0.52, 0.08, 0.36]), col)
			c.draw_line(_p(r, 0.5, 0.10), _p(r, 0.5, 0.90), sombre, 2.0)
		"pantalon":                                       # deux jambes
			c.draw_colored_polygon(_pts(r, [0.28, 0.10, 0.72, 0.10, 0.78, 0.90, 0.56, 0.90, 0.50, 0.38, 0.44, 0.90, 0.22, 0.90]), col)
		"chaussure":                                      # botte
			c.draw_colored_polygon(_pts(r, [0.30, 0.14, 0.58, 0.14, 0.58, 0.58, 0.88, 0.70, 0.88, 0.84, 0.26, 0.84]), col)
			c.draw_rect(Rect2(_p(r, 0.26, 0.80), r.size * Vector2(0.62, 0.07)), sombre)
		"bonnet":                                         # bonnet et pompon
			c.draw_colored_polygon(_ellipse(r, Vector2(0.5, 0.56), Vector2(0.32, 0.30)), col)
			c.draw_rect(Rect2(_p(r, 0.18, 0.66), r.size * Vector2(0.64, 0.14)), sombre)
			_disque(c, r, Vector2(0.5, 0.18), 0.09, clair, contour)
		"gant":                                           # moufle
			c.draw_colored_polygon(_pts(r, [0.30, 0.90, 0.30, 0.40, 0.34, 0.16, 0.58, 0.16, 0.66, 0.40, 0.84, 0.46, 0.70, 0.60, 0.70, 0.90]), col)
		"pierre":                                         # (1.72.0) caillou
			c.draw_colored_polygon(_pts(r, [0.20, 0.72, 0.28, 0.42, 0.50, 0.28, 0.76, 0.40, 0.84, 0.70, 0.60, 0.80]), col)
			c.draw_colored_polygon(_pts(r, [0.28, 0.42, 0.50, 0.28, 0.46, 0.50]), clair)
		"rondin":                                         # tronçon vu de côté, bout rond à gauche
			c.draw_rect(Rect2(_p(r, 0.22, 0.30), r.size * Vector2(0.62, 0.40)), col)
			c.draw_rect(Rect2(_p(r, 0.22, 0.58), r.size * Vector2(0.62, 0.12)), sombre)
			c.draw_colored_polygon(_ellipse(r, Vector2(0.22, 0.50), Vector2(0.10, 0.20)), clair)
		"planche":                                        # planche posée en biais, avec ses veines
			c.draw_colored_polygon(_pts(r, [0.14, 0.62, 0.70, 0.18, 0.86, 0.32, 0.30, 0.78]), col)
			c.draw_line(_p(r, 0.26, 0.60), _p(r, 0.66, 0.30), sombre, 1.5)
		"hache":                                          # manche et tête
			c.draw_colored_polygon(_pts(r, [0.44, 0.88, 0.50, 0.88, 0.58, 0.20, 0.52, 0.20]), Color(0.46, 0.34, 0.20))
			c.draw_colored_polygon(_pts(r, [0.50, 0.16, 0.84, 0.10, 0.80, 0.42, 0.52, 0.34]), col)
		"pelle":                                          # (1.76.0) manche, poignée et lame
			c.draw_colored_polygon(_pts(r, [0.47, 0.10, 0.53, 0.10, 0.53, 0.60, 0.47, 0.60]), Color(0.46, 0.34, 0.20))
			c.draw_rect(Rect2(_p(r, 0.40, 0.06), r.size * Vector2(0.20, 0.07)), Color(0.46, 0.34, 0.20))
			c.draw_colored_polygon(_pts(r, [0.34, 0.58, 0.66, 0.58, 0.62, 0.90, 0.50, 0.96, 0.38, 0.90]), col)
		"terre":                                          # (1.76.0) tas de terre
			c.draw_colored_polygon(_pts(r, [0.14, 0.78, 0.30, 0.46, 0.50, 0.30, 0.70, 0.44, 0.86, 0.78]), col)
			c.draw_colored_polygon(_pts(r, [0.30, 0.46, 0.50, 0.30, 0.46, 0.52]), clair)
			c.draw_line(_p(r, 0.14, 0.78), _p(r, 0.86, 0.78), sombre, 2.0)
		"marteau":                                        # manche et masse
			c.draw_colored_polygon(_pts(r, [0.46, 0.90, 0.54, 0.90, 0.54, 0.26, 0.46, 0.26]), Color(0.46, 0.34, 0.20))
			c.draw_rect(Rect2(_p(r, 0.24, 0.12), r.size * Vector2(0.52, 0.20)), col)
		"scie":                                           # lame dentée et poignée
			c.draw_colored_polygon(_pts(r, [0.14, 0.40, 0.80, 0.30, 0.80, 0.52, 0.14, 0.62]), col)
			for k in 7:
				c.draw_line(_p(r, 0.18 + 0.09 * k, 0.62 - 0.015 * k), _p(r, 0.22 + 0.09 * k, 0.72 - 0.015 * k), sombre, 1.5)
			c.draw_rect(Rect2(_p(r, 0.78, 0.26), r.size * Vector2(0.12, 0.30)), Color(0.46, 0.34, 0.20))
		"table":                                          # plateau et pieds
			c.draw_rect(Rect2(_p(r, 0.14, 0.38), r.size * Vector2(0.72, 0.12)), col)
			c.draw_rect(Rect2(_p(r, 0.20, 0.50), r.size * Vector2(0.08, 0.36)), sombre)
			c.draw_rect(Rect2(_p(r, 0.72, 0.50), r.size * Vector2(0.08, 0.36)), sombre)
		"panneau":                                        # panneau de planches et traverses
			c.draw_rect(Rect2(_p(r, 0.24, 0.14), r.size * Vector2(0.52, 0.72)), col)
			c.draw_line(_p(r, 0.24, 0.30), _p(r, 0.76, 0.30), sombre, 2.0)
			c.draw_line(_p(r, 0.24, 0.70), _p(r, 0.76, 0.70), sombre, 2.0)
			c.draw_line(_p(r, 0.24, 0.30), _p(r, 0.76, 0.70), sombre, 2.0)
		_:
			_disque(c, r, Vector2(0.5, 0.5), 0.25, col, contour)


# Point du carré r (x, y de 0 à 1).
static func _p(r: Rect2, x: float, y: float) -> Vector2:
	return r.position + Vector2(x, y) * r.size


# Points d'un polygone à partir d'une liste x, y, x, y… de 0 à 1.
static func _pts(r: Rect2, xy: Array) -> PackedVector2Array:
	var v := PackedVector2Array()
	for i in range(0, xy.size(), 2):
		v.append(_p(r, float(xy[i]), float(xy[i + 1])))
	return v


# Disque plein avec un contour sombre ; rayon en part du carré.
static func _disque(c: CanvasItem, r: Rect2, centre: Vector2, rayon: float, col: Color, contour: Color) -> void:
	var q := _p(r, centre.x, centre.y)
	c.draw_circle(q, rayon * r.size.x + 1.5, contour)
	c.draw_circle(q, rayon * r.size.x, col)


# Ellipse pleine (polygone de 20 points).
static func _ellipse(r: Rect2, centre: Vector2, rayons: Vector2) -> PackedVector2Array:
	var v := PackedVector2Array()
	for k in 20:
		var a := TAU * k / 20.0
		v.append(_p(r, centre.x + cos(a) * rayons.x, centre.y + sin(a) * rayons.y))
	return v


# Rectangle plein avec un contour sombre (x, y, largeur, hauteur en part du carré).
static func _boite_ronde(c: CanvasItem, r: Rect2, q: Rect2, col: Color, contour: Color) -> void:
	var rect := Rect2(_p(r, q.position.x, q.position.y), q.size * r.size)
	c.draw_rect(rect.grow(1.5), contour)
	c.draw_rect(rect, col)
