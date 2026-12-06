// Couleur du sol réel (aplats greybox, 1.17.0), commune au terrain proche (grille.gdshader) et à
// l'horizon (horizon.gdshader). Fenêtre des cartes de couleurs de noyau/sol_reel.gd autour du personnage
// (un point ≈ 5 m × 4 m en France) : de près, les points voisins mélangés (bords adoucis) ; de loin et en
// vue rasante, les mipmaps filtrées dans le sens du regard (anisotropie : pas de scintillement, pas de
// gris uniforme). Hors de la fenêtre : la couleur donnée (gris d'avant).

uniform sampler2D sol_couleurs : source_color, filter_linear_mipmap_anisotropic, repeat_disable;   // couleur de chaque point
uniform bool sol_actif = false;                    // faux : pas encore de carte (tout gris)
uniform vec2 sol_coin = vec2(0.0);                 // coin sud-ouest de la fenêtre, depuis l'origine (latitude, longitude)
uniform float sol_etendue = 0.15;                  // côté de la fenêtre (degrés)
uniform float sol_origine_lat = 45.0;              // latitude du point x = 0, z = 0

// Couleur du sol réel au point xz du monde ; « defaut » là où rien n'est connu.
vec3 couleur_sol_reel(vec2 xz, vec3 defaut) {
	float lat = -xz.y / 111320.0;                                    // depuis l'origine, en degrés (le nord est vers -z)
	float lon = xz.x / (111320.0 * max(0.002, cos(radians(sol_origine_lat + lat))));
	vec2 uv = vec2((lon - sol_coin.y) / sol_etendue, (sol_coin.x + sol_etendue - lat) / sol_etendue);
	vec3 c = texture(sol_couleurs, uv).rgb;                          // lue avant tout « if » (mipmaps : dérivées)
	if (!sol_actif || uv.x <= 0.0 || uv.y <= 0.0 || uv.x >= 1.0 || uv.y >= 1.0) {
		return defaut;
	}
	return c;
}
