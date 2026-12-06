// Couleur du sol réel (aplats greybox), commune au terrain proche (grille.gdshader) et à l'horizon
// (horizon.gdshader). Fenêtre des cartes de noyau/sol_reel.gd autour du personnage (un point ≈ 5 m × 4 m
// en France). De près (1.17.1) : bords lissés : chaque point du sol prend la classe qui pèse le plus parmi
// les 4 points de carte voisins (poids selon la distance) ; les contours deviennent des courbes au lieu de
// marches, avec un fondu d'un pixel d'écran. De loin et en vue rasante : la carte des couleurs moyennes
// (mipmaps filtrées dans le sens du regard : pas de scintillement). Hors de la fenêtre : la couleur donnée.

uniform sampler2D sol_couleurs : source_color, filter_linear_mipmap_anisotropic, repeat_disable;   // couleur de chaque point (de loin)
uniform sampler2D sol_classes : filter_nearest, repeat_disable;   // classe de chaque point (de près)
uniform vec3 sol_palette[16] : source_color;      // couleur de chaque classe (charte)
uniform bool sol_actif = false;                    // faux : pas encore de carte (tout gris)
uniform vec2 sol_coin = vec2(0.0);                 // coin sud-ouest de la fenêtre, depuis l'origine (latitude, longitude)
uniform float sol_etendue = 0.15;                  // côté de la fenêtre (degrés)
uniform float sol_origine_lat = 45.0;              // latitude du point x = 0, z = 0

// Numéro de classe d'un point de la carte (bornée à la fenêtre).
int sol_classe(ivec2 p, ivec2 dernier) {
	return clamp(int(texelFetch(sol_classes, clamp(p, ivec2(0), dernier), 0).r * 255.0 + 0.5), 0, 15);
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
	float part_loin = smoothstep(0.8, 2.0, max(empreinte.x, empreinte.y));   // plus d'un point par pixel : la moyenne
	if (!sol_actif || uv.x <= 0.0 || uv.y <= 0.0 || uv.x >= 1.0 || uv.y >= 1.0) {
		return defaut;
	}
	if (part_loin >= 1.0) {
		return loin;
	}
	// Les 4 points voisins et leur poids (interpolation bilinéaire).
	ivec2 i = ivec2(floor(q));
	vec2 f = fract(q);
	ivec2 dernier = ivec2(taille) - 1;
	int c0 = sol_classe(i, dernier);
	int c1 = sol_classe(i + ivec2(1, 0), dernier);
	int c2 = sol_classe(i + ivec2(0, 1), dernier);
	int c3 = sol_classe(i + ivec2(1, 1), dernier);
	vec4 w = vec4((1.0 - f.x) * (1.0 - f.y), f.x * (1.0 - f.y), (1.0 - f.x) * f.y, f.x * f.y);
	// Poids total de la classe de chaque coin (les coins de même classe s'additionnent).
	vec4 total = vec4(
		w.x + (c1 == c0 ? w.y : 0.0) + (c2 == c0 ? w.z : 0.0) + (c3 == c0 ? w.w : 0.0),
		w.y + (c0 == c1 ? w.x : 0.0) + (c2 == c1 ? w.z : 0.0) + (c3 == c1 ? w.w : 0.0),
		w.z + (c0 == c2 ? w.x : 0.0) + (c1 == c2 ? w.y : 0.0) + (c3 == c2 ? w.w : 0.0),
		w.w + (c0 == c3 ? w.x : 0.0) + (c1 == c3 ? w.y : 0.0) + (c2 == c3 ? w.z : 0.0));
	int cl[4] = int[4](c0, c1, c2, c3);
	// La classe qui pèse le plus, et la meilleure des autres.
	int premier = 0;
	for (int k = 1; k < 4; k++) {
		if (total[k] > total[premier]) { premier = k; }
	}
	int second = -1;
	for (int k = 0; k < 4; k++) {
		if (cl[k] != cl[premier] && (second < 0 || total[k] > total[second])) { second = k; }
	}
	vec3 teinte = sol_palette[cl[premier]];
	if (second >= 0) {
		// Fondu sur environ un pixel d'écran de part et d'autre du contour (pas de dents de scie).
		float ecart = total[premier] - total[second];             // 0 sur le contour
		float largeur = max(empreinte.x, empreinte.y) * 1.2 + 1e-4;   // variation du poids sur un pixel d'écran
		teinte = mix(mix(sol_palette[cl[second]], teinte, 0.5), teinte, smoothstep(0.0, largeur, ecart));
	}
	return mix(teinte, loin, part_loin);
}
