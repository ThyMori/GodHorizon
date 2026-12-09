// Couleur du sol réel (aplats greybox), commune au terrain proche (grille.gdshader) et à l'horizon
// (horizon.gdshader). Fenêtre des cartes de noyau/sol_reel.gd autour du personnage (un point ≈ 5 m × 4 m
// en France). De près (1.17.1 ; distance exacte aux bords depuis 1.20.0) : bords lissés : chaque point du sol prend la classe qui pèse le plus parmi
// les 4 points de carte voisins (poids selon la distance) ; les contours deviennent des courbes au lieu de
// marches, avec un fondu d'un pixel d'écran. Autour du joueur (1.18.0) : la même chose sur la carte nette
// à 1 m (sol_nette), fondue vers la carte à 5 m sur ses 64 derniers mètres. De loin et en vue rasante : la carte des couleurs moyennes
// (mipmaps filtrées dans le sens du regard : pas de scintillement). Hors de la fenêtre : la couleur donnée.

uniform sampler2D sol_couleurs : source_color, filter_linear_mipmap_anisotropic, repeat_disable;   // couleur de chaque point (de loin)
uniform sampler2D sol_classes : filter_nearest, repeat_disable;   // classe et proximité du bord de chaque point (de près)
uniform sampler2D sol_nette : filter_nearest, repeat_disable;   // classes à 1 m autour du joueur, et proximité du bord
uniform bool sol_net_actif = false;                // faux : pas encore de carte nette
uniform vec2 sol_net_coin = vec2(0.0);             // coin sud-ouest de la carte nette, depuis l'origine (latitude, longitude)
uniform vec2 sol_net_etendue = vec2(0.01);         // ses côtés (degrés de latitude, de longitude)
uniform vec3 sol_palette[32] : source_color;      // couleur de chaque classe (charte)
uniform bool sol_actif = false;                    // faux : pas encore de carte (tout gris)
uniform vec2 sol_coin = vec2(0.0);                 // coin sud-ouest de la fenêtre, depuis l'origine (latitude, longitude)
uniform float sol_etendue = 0.15;                  // côté de la fenêtre (degrés)
uniform float sol_origine_lat = 45.0;              // latitude du point x = 0, z = 0
uniform vec3 sol_saison_bois : source_color = vec3(0.36, 0.33, 0.29);   // (1.46.0) forêts vues de loin : roux d'automne, brun gris d'hiver
uniform float sol_saison_bois_part = 0.0;          // part de cette couleur (0 : vert de la charte)
uniform vec3 sol_saison_pre : source_color = vec3(0.62, 0.55, 0.34);    // prairies vues de loin : couleur de l'herbe de saison
uniform float sol_saison_pre_part = 0.0;           // part de cette couleur
uniform float neige_ligne = 99999.0;               // (1.50.0) altitude (m) au-dessus de laquelle le sol est enneigé (climat)
uniform float neige_recente = 0.0;                 // neige tombée ces dernières heures (météo réelle) : 0-1 partout
uniform vec3 neige_couleur : source_color = vec3(0.90, 0.92, 0.95);   // neige (charte)

const float SOL_PORTEE = 2.0;                       // distance au bord gardée dans la carte (points), comme noyau/peinture_sol.gd

// Bords droits (1.20.0) : chaque point de carte porte sa classe (r) et la proximité du vrai bord OSM (g :
// 1 sur le bord, 0 à SOL_PORTEE points ou plus). Pour chaque classe présente parmi les 4 points voisins
// de q, on interpole la distance signée au bord (+ dedans, − dehors) : elle varie comme la vraie distance,
// donc le bord (là où elle s'annule) suit le tracé OSM, droit s'il est droit, sans l'escalier des points
// (1.17.1-1.18.1 lissaient l'escalier lui-même : bords qui « tremblaient »). Fondu d'un pixel d'écran
// (« pixel » = points de carte par pixel).
vec3 sol_lisse(sampler2D carte, vec2 q, float pixel) {
	ivec2 dernier = textureSize(carte, 0) - 1;
	ivec2 i = ivec2(floor(q));
	vec2 f = fract(q);
	vec2 p0 = texelFetch(carte, clamp(i, ivec2(0), dernier), 0).rg;
	vec2 p1 = texelFetch(carte, clamp(i + ivec2(1, 0), ivec2(0), dernier), 0).rg;
	vec2 p2 = texelFetch(carte, clamp(i + ivec2(0, 1), ivec2(0), dernier), 0).rg;
	vec2 p3 = texelFetch(carte, clamp(i + ivec2(1, 1), ivec2(0), dernier), 0).rg;
	ivec4 c = clamp(ivec4(round(vec4(p0.x, p1.x, p2.x, p3.x) * 255.0)), ivec4(0), ivec4(31));   // classes
	vec4 d = SOL_PORTEE * (1.0 - vec4(p0.y, p1.y, p2.y, p3.y));        // distance de chacun au bord (points)
	vec4 w = vec4((1.0 - f.x) * (1.0 - f.y), f.x * (1.0 - f.y), (1.0 - f.x) * f.y, f.x * f.y);
	// Distance signée interpolée pour la classe de chaque voisin : + là où le voisin est de cette classe.
	vec4 s;
	for (int k = 0; k < 4; k++) {
		vec4 signe = vec4(equal(c, ivec4(c[k]))) * 2.0 - 1.0;
		s[k] = dot(w, signe * d);
	}
	int premier = 0;
	for (int k = 1; k < 4; k++) {
		if (s[k] > s[premier]) { premier = k; }
	}
	int second = -1;
	for (int k = 0; k < 4; k++) {
		if (c[k] != c[premier] && (second < 0 || s[k] > s[second])) { second = k; }
	}
	vec3 teinte = sol_palette[c[premier]];
	if (second >= 0) {
		float ecart = 0.5 * (s[premier] - s[second]);              // ≈ distance au bord (points)
		teinte = mix(mix(sol_palette[c[second]], teinte, 0.5), teinte, smoothstep(0.0, 0.5 * pixel + 1e-4, ecart));
	}
	return teinte;
}

// Couleur du sol réel au point xz du monde, sans la saison (voir couleur_sol_reel).
vec3 couleur_sol_brute(vec2 xz, vec3 defaut) {
	float lat = -xz.y / 111320.0;                                    // depuis l'origine, en degrés (le nord est vers -z)
	float lon = xz.x / (111320.0 * max(0.002, cos(radians(sol_origine_lat + lat))));
	vec2 uv = vec2((lon - sol_coin.y) / sol_etendue, (sol_coin.x + sol_etendue - lat) / sol_etendue);
	vec3 loin = texture(sol_couleurs, uv).rgb;                       // lue avant tout « if » (mipmaps : dérivées)
	vec2 taille = vec2(textureSize(sol_classes, 0));
	vec2 q = uv * taille - 0.5;                                      // position entre les centres des points de carte
	vec2 empreinte = fwidth(q);                                      // points de carte par pixel d'écran
	float pixel = max(empreinte.x, empreinte.y);
	float part_loin = smoothstep(0.8, 2.0, pixel);                   // plus d'un point par pixel : la moyenne
	// Carte nette (1 m) : même calcul, dérivées prises ici aussi (avant les « if »).
	vec2 uv_net = vec2((lon - sol_net_coin.y) / sol_net_etendue.y, (sol_net_coin.x + sol_net_etendue.x - lat) / sol_net_etendue.x);
	vec2 taille_net = vec2(textureSize(sol_nette, 0));
	vec2 q_net = uv_net * taille_net - 0.5;
	vec2 empreinte_net = fwidth(q_net);
	float pixel_net = max(empreinte_net.x, empreinte_net.y);
	vec2 bord = min(q_net, taille_net - 1.0 - q_net);                // distance au bord de la carte nette (points ≈ m)
	float part_grossier = max(smoothstep(0.8, 2.0, pixel_net), 1.0 - smoothstep(0.0, 64.0, min(bord.x, bord.y)));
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


// (1.46.0) Couleur du sol réel au point xz du monde, saison comprise ; « defaut » là où rien n'est connu.
// Les couleurs « végétales » (vert dominant : forêts, prairies, zones humides) tirent vers la couleur de la
// saison : les plus sombres (forêts) vers sol_saison_bois, les plus claires (prés) vers sol_saison_pre.
vec3 couleur_sol_reel(vec2 xz, vec3 defaut) {
	vec3 c = couleur_sol_brute(xz, defaut);
	float vert = (c.g - max(c.r, c.b)) / max(c.g, 0.001);           // part de vert en plus (0 : pas une plante)
	float vegetal = smoothstep(0.08, 0.3, vert);                      // 1 : forêt, prairie ; 0 : routes, villes, champs, sable
	float bois = 1.0 - smoothstep(0.08, 0.16, c.g);                   // 1 : vert sombre (forêt) ; 0 : vert clair (pré)
	c = mix(c, sol_saison_bois, sol_saison_bois_part * vegetal * bois);
	return mix(c, sol_saison_pre, sol_saison_pre_part * vegetal * (1.0 - bois));
}


// (1.50.0) Neige au sol : blanchit la couleur c au point d'altitude y (m) selon la ligne du climat et la
// neige récente ; plat = composante verticale de la normale (les pentes raides restent nues).
vec3 avec_neige(vec3 c, float y, float plat) {
	float n = max(smoothstep(neige_ligne - 150.0, neige_ligne + 150.0, y), neige_recente);   // neige ici
	return mix(c, neige_couleur, n * smoothstep(0.55, 0.8, plat) * 0.95);
}
