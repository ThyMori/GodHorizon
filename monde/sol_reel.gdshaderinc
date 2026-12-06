// Couleur du sol réel (aplats greybox), commune au terrain proche (grille.gdshader) et à l'horizon
// (horizon.gdshader). Fenêtre des cartes de noyau/sol_reel.gd autour du personnage (un point ≈ 5 m × 4 m
// en France). De près (1.17.1, 4 × 4 points depuis 1.18.1) : bords lissés : chaque point du sol prend la classe qui pèse le plus parmi
// les 4 points de carte voisins (poids selon la distance) ; les contours deviennent des courbes au lieu de
// marches, avec un fondu d'un pixel d'écran. Autour du joueur (1.18.0) : la même chose sur la carte nette
// à 1 m (sol_nette), fondue vers la carte à 5 m sur ses 64 derniers mètres. De loin et en vue rasante : la carte des couleurs moyennes
// (mipmaps filtrées dans le sens du regard : pas de scintillement). Hors de la fenêtre : la couleur donnée.

uniform sampler2D sol_couleurs : source_color, filter_linear_mipmap_anisotropic, repeat_disable;   // couleur de chaque point (de loin)
uniform sampler2D sol_classes : filter_nearest, repeat_disable;   // classe de chaque point (de près)
uniform sampler2D sol_nette : filter_nearest, repeat_disable;   // classes à 1 m autour du joueur
uniform bool sol_net_actif = false;                // faux : pas encore de carte nette
uniform vec2 sol_net_coin = vec2(0.0);             // coin sud-ouest de la carte nette, depuis l'origine (latitude, longitude)
uniform vec2 sol_net_etendue = vec2(0.01);         // ses côtés (degrés de latitude, de longitude)
uniform vec3 sol_palette[16] : source_color;      // couleur de chaque classe (charte)
uniform bool sol_actif = false;                    // faux : pas encore de carte (tout gris)
uniform vec2 sol_coin = vec2(0.0);                 // coin sud-ouest de la fenêtre, depuis l'origine (latitude, longitude)
uniform float sol_etendue = 0.15;                  // côté de la fenêtre (degrés)
uniform float sol_origine_lat = 45.0;              // latitude du point x = 0, z = 0

// Numéro de classe d'un point d'une carte (bornée à la carte).
int sol_classe(sampler2D carte, ivec2 p, ivec2 dernier) {
	return clamp(int(texelFetch(carte, clamp(p, ivec2(0), dernier), 0).r * 255.0 + 0.5), 0, 15);
}

// Bords lissés (1.18.1) : la classe qui pèse le plus parmi les 4 × 4 points de carte autour de q (position
// en points, entre leurs centres), pesés par une B-spline cubique ; fondue vers la 2e sur environ un pixel
// d'écran (« pixel » = points par pixel). Avec 2 × 2 points (poids bilinéaires, 1.17.1-1.18.0), un bord en
// biais suivait l'escalier des points : festons réguliers d'un point qui « dansaient » quand on bougeait ;
// la B-spline efface ces marches (sa réponse s'annule à la fréquence des points) : bord droit.
vec3 sol_lisse(sampler2D carte, vec2 q, float pixel) {
	ivec2 dernier = textureSize(carte, 0) - 1;
	ivec2 i = ivec2(floor(q));
	vec2 f = fract(q);
	vec2 g = 1.0 - f;
	vec4 wx = vec4(g.x * g.x * g.x, 4.0 - 6.0 * f.x * f.x + 3.0 * f.x * f.x * f.x, 4.0 - 6.0 * g.x * g.x + 3.0 * g.x * g.x * g.x, f.x * f.x * f.x) / 6.0;   // poids des colonnes -1, 0, 1, 2
	vec4 wy = vec4(g.y * g.y * g.y, 4.0 - 6.0 * f.y * f.y + 3.0 * f.y * f.y * f.y, 4.0 - 6.0 * g.y * g.y + 3.0 * g.y * g.y * g.y, f.y * f.y * f.y) / 6.0;   // et des lignes
	float total[16];                                                 // poids cumulé de chaque classe
	for (int k = 0; k < 16; k++) { total[k] = 0.0; }
	for (int y = 0; y < 4; y++) {
		for (int x = 0; x < 4; x++) {
			total[sol_classe(carte, i + ivec2(x - 1, y - 1), dernier)] += wx[x] * wy[y];
		}
	}
	// La classe qui pèse le plus, et la meilleure des autres.
	int premier = 0;
	for (int k = 1; k < 16; k++) {
		if (total[k] > total[premier]) { premier = k; }
	}
	int second = premier == 0 ? 1 : 0;
	for (int k = 0; k < 16; k++) {
		if (k != premier && total[k] > total[second]) { second = k; }
	}
	vec3 teinte = sol_palette[premier];
	if (total[second] > 0.0) {
		float ecart = total[premier] - total[second];             // 0 sur le contour
		float largeur = pixel * 1.2 + 1e-4;                       // variation du poids sur un pixel d'écran
		teinte = mix(mix(sol_palette[second], teinte, 0.5), teinte, smoothstep(0.0, largeur, ecart));
	}
	return teinte;
}

// Couleur du sol réel au point xz du monde ; « defaut » là où rien n'est connu.
vec3 couleur_sol_reel(vec2 xz, vec3 defaut) {
	float lat = -xz.y / 111320.0;                                    // depuis l'origine, en degrés (le nord est vers -z)
	float lon = xz.x / (111320.0 * max(0.002, cos(radians(sol_origine_lat + lat))));
	vec2 uv = vec2((lon - sol_coin.y) / sol_etendue, (sol_coin.x + sol_etendue - lat) / sol_etendue);
	vec3 loin = texture(sol_couleurs, uv).rgb;                       // lue avant tout « if » (mipmaps : dérivées)
	vec2 taille = vec2(textureSize(sol_classes, 0));
	vec2 q = uv * taille - 0.5;                                      // position entre les centres des points de carte
	vec2 empreinte = fwidth(q);                                      // points de carte par pixel d'écran
	float pixel = max(empreinte.x, empreinte.y);
	float part_loin = smoothstep(1.5, 3.0, pixel);                   // plus de 1,5 point par pixel : la moyenne (la B-spline filtre jusque-là)
	// Carte nette (1 m) : même calcul, dérivées prises ici aussi (avant les « if »).
	vec2 uv_net = vec2((lon - sol_net_coin.y) / sol_net_etendue.y, (sol_net_coin.x + sol_net_etendue.x - lat) / sol_net_etendue.x);
	vec2 taille_net = vec2(textureSize(sol_nette, 0));
	vec2 q_net = uv_net * taille_net - 0.5;
	vec2 empreinte_net = fwidth(q_net);
	float pixel_net = max(empreinte_net.x, empreinte_net.y);
	vec2 bord = min(q_net, taille_net - 1.0 - q_net);                // distance au bord de la carte nette (points ≈ m)
	float part_grossier = max(smoothstep(1.5, 3.0, pixel_net), 1.0 - smoothstep(0.0, 64.0, min(bord.x, bord.y)));
	if (!sol_net_actif) {
		part_grossier = 1.0;
	}
	if (!sol_actif || uv.x <= 0.0 || uv.y <= 0.0 || uv.x >= 1.0 || uv.y >= 1.0) {
		return defaut;
	}
	vec3 grossier = loin;                                            // carte à 5 m : lissée de près, moyenne de loin
	if (part_grossier > 0.0 && part_loin < 1.0) {
		grossier = mix(sol_lisse(sol_classes, q, pixel), loin, part_loin);
	}
	if (part_grossier >= 1.0) {
		return grossier;
	}
	return mix(sol_lisse(sol_nette, q_net, pixel_net), grossier, part_grossier);
}
