// Sol du monde : couleur selon l'occupation réelle (forêt, champ, ville, route, eau… d'après
// OpenStreetMap), puis sable près de la mer et roche dans les pentes raides et sur les sommets.
// Ajoute du grain et du petit relief pour que le sol ne paraisse pas lisse.
// Depuis 0.24.0 : détail photographique (Poly Haven, CC0) multiplié à la couleur de chaque sol,
// et relief des photos (cartes de normales), près du joueur seulement.
shader_type spatial;
// Éclairage réaliste.
render_mode diffuse_burley, specular_schlick_ggx;

uniform vec3 couleur_sable : source_color = vec3(0.80, 0.68, 0.46);        // sable sec, doré
uniform vec3 couleur_sable_mouille : source_color = vec3(0.46, 0.39, 0.28); // sable mouillé ou sous l'eau
uniform vec3 couleur_herbe : source_color = vec3(0.23, 0.37, 0.12);        // herbe verte
uniform vec3 couleur_herbe_seche : source_color = vec3(0.44, 0.45, 0.21);  // herbe sèche, par plaques
uniform vec3 couleur_roche : source_color = vec3(0.47, 0.45, 0.42);        // roche claire
uniform vec3 couleur_roche_sombre : source_color = vec3(0.23, 0.22, 0.21); // veines sombres de la roche
uniform float hauteur_plage = 2.5;    // altitude (m) où le sable laisse place à l'herbe
uniform float niveau_mouille = 0.0;   // plus haute mer des 6 dernières heures (marée réelle) : sable mouillé en dessous
uniform float pente_roche = 0.30;     // raideur (0 = plat, 1 = vertical) où la roche apparaît
uniform float altitude_roche = 85.0;  // altitude (m) des sommets rocheux (limite des arbres + 300 m, ambiance.gd)
uniform float neige_tombee = 0.0;          // neige tombée pendant la partie (0 à 1, ambiance.gd), par plaques puis partout
uniform float altitude_neige = 100000.0;   // au-dessus : sol enneigé (neiges éternelles, ou plus bas l'hiver selon le climat)
uniform float force_relief = 0.45;    // force du petit relief (0 = sol lisse)
uniform float rayon_trou = 0.0;       // nappe lointaine : rien n'est dessiné à moins de cette distance du joueur
// Bruit gris (taches), fabriqué par Godot dans la scène.
uniform sampler2D grain : filter_linear_mipmap, repeat_enable;
// Même bruit converti en relief, pour les petites bosses.
uniform sampler2D relief_fin : filter_linear_mipmap, repeat_enable;

// Textures photo de détail (scripts/textures.gd) : 0 herbe, 1 litière, 2 terre, 3 sable, 4 roche,
// 5 bitume, 6 gravier, 7 trottoir. Rapport centré sur 0,5 : la couleur reste celle du jeu.
uniform sampler2DArray textures_sol : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2DArray normales_sol : filter_linear_mipmap, repeat_enable;
uniform bool textures_pretes = false;     // faux tant que les photos ne sont pas chargées
uniform float echelle_photo = 0.4;        // répétitions par mètre (une photo couvre 2,5 m)
uniform float force_photo = 0.55;         // relief des photos

#include "res://shaders/occupation.gdshaderinc"

const int COUCHE_HERBE = 0;
const int COUCHE_LITIERE = 1;
const int COUCHE_TERRE = 2;
const int COUCHE_SABLE = 3;
const int COUCHE_ROCHE = 4;
const int COUCHE_BITUME = 5;
const int COUCHE_GRAVIER = 6;
const int COUCHE_TROTTOIR = 7;

varying vec3 position_monde;   // position du point dans le monde
varying vec3 normale_monde;    // orientation de la surface dans le monde

void vertex() {
	position_monde = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;               // position dans le monde
	normale_monde = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);     // orientation dans le monde
}

// Lit une texture sur les trois faces d'un cube et les mélange selon l'orientation :
// évite que la texture soit étirée sur les falaises.
float triplan(sampler2D tex, vec3 p, vec3 n, float echelle) {
	vec3 w = abs(n);                                  // part de chaque axe
	w /= (w.x + w.y + w.z);                           // total ramené à 1
	return texture(tex, p.zy * echelle).r * w.x       // vue de côté (x)
		+ texture(tex, p.xz * echelle).r * w.y        // vue de dessus
		+ texture(tex, p.xy * echelle).r * w.z;       // vue de face (z)
}

// Lit les 4 points de carte autour de p : leurs numéros de sol et leurs poids (somme = 1).
void lire_quatre(vec2 p, out ivec4 sols, out vec4 parts) {
	vec2 q = (p - origine_occupation) / pas_occupation - 0.5;   // position entre les centres des points
	ivec2 i = ivec2(floor(q));
	vec2 f = q - floor(q);                                        // 0 à 1 entre deux points
	sols = ivec4(classe_point(i), classe_point(i + ivec2(1, 0)), classe_point(i + ivec2(0, 1)), classe_point(i + ivec2(1, 1)));
	parts = vec4((1.0 - f.x) * (1.0 - f.y), f.x * (1.0 - f.y), (1.0 - f.x) * f.y, f.x * f.y);
}

// Somme des poids des points qui portent ce sol.
float poids_de(int sol, ivec4 sols, vec4 parts) {
	return (sols.x == sol ? parts.x : 0.0) + (sols.y == sol ? parts.y : 0.0)
		+ (sols.z == sol ? parts.z : 0.0) + (sols.w == sol ? parts.w : 0.0);
}

// Photo de détail à utiliser pour un sol.
int couche_de(int cl) {
	if (cl == SOL_FORET || cl == SOL_FORET_RESINEUX || cl == SOL_HAIE || cl == SOL_BROUSSAILLES) {
		return COUCHE_LITIERE;
	} else if (cl == SOL_CHAMP) {
		return COUCHE_TERRE;
	} else if (cl == SOL_SABLE) {
		return COUCHE_SABLE;
	} else if (cl == SOL_ROCHE) {
		return COUCHE_ROCHE;
	} else if (cl == SOL_BATI) {
		return COUCHE_TROTTOIR;
	}
	return COUCHE_HERBE;
}

// Détail d'une photo (×1 en moyenne). « proche » vaut 0 au loin : on ne lit rien (économie).
// gx, gy : variation de uv d'un pixel à l'autre, calculée avant tout « if » (sinon les
// niveaux de flou de la texture seraient faux au bord des routes).
vec3 detail(int couche, vec2 uv, vec2 gx, vec2 gy, float proche) {
	if (proche <= 0.0) {
		return vec3(1.0);
	}
	vec3 d = textureGrad(textures_sol, vec3(uv, float(couche)), gx, gy).rgb * 2.0;
	return mix(vec3(1.0), d, proche);
}

// Couleur du dessus d'un sol (avant le sable des plages et la roche des pentes).
vec3 couleur_surface(int cl, vec3 herbe, vec3 roche, float g_fin, float g_moyen, float g_large) {
	if (cl == SOL_FORET || cl == SOL_FORET_RESINEUX) {
		return mix(vec3(0.12, 0.11, 0.06), vec3(0.24, 0.21, 0.11), g_moyen);  // litière de feuilles et d'aiguilles
	} else if (cl == SOL_BROUSSAILLES) {
		return mix(vec3(0.26, 0.24, 0.12), vec3(0.36, 0.29, 0.18), g_moyen);  // lande : ajoncs et bruyère
	} else if (cl == SOL_CHAMP) {
		vec3 terre = mix(vec3(0.30, 0.23, 0.16), vec3(0.40, 0.32, 0.22), g_fin);   // terre labourée
		return mix(terre, couleur_herbe * 0.9, smoothstep(0.4, 0.7, g_large));    // ou culture d'hiver, par champs
	} else if (cl == SOL_BATI) {
		return vec3(0.30, 0.29, 0.28);                                         // dalle sous un bâtiment
	} else if (cl == SOL_VILLE) {
		// Quartier : surtout des jardins (pelouse), avec des cours et allées gravillonnées par endroits
		// (les rues et les maisons sont dessinées à part, d'après OpenStreetMap).
		vec3 pelouse = mix(vec3(0.20, 0.33, 0.12), couleur_herbe, 0.4);
		vec3 cour = mix(vec3(0.42, 0.40, 0.36), vec3(0.50, 0.47, 0.42), g_fin);
		return mix(pelouse, cour, smoothstep(0.62, 0.72, g_moyen) * 0.8);
	} else if (cl == SOL_PARC) {
		return vec3(0.21, 0.38, 0.12);                                         // pelouse tondue
	} else if (cl == SOL_ZONE_HUMIDE) {
		return mix(vec3(0.18, 0.20, 0.10), vec3(0.12, 0.14, 0.10), g_moyen);  // marais
	} else if (cl == SOL_HAIE) {
		return couleur_herbe * 0.6;                                            // pied de haie, à l'ombre
	} else if (cl == SOL_SABLE) {
		return couleur_sable;                                                  // plage ou dune au-dessus de la mer
	} else if (cl == SOL_ROCHE) {
		return roche;                                                          // rochers, carrières
	} else if (cl == SOL_MER) {
		// Estran découvert à marée basse : sable mouillé, et rochers couverts d'algues brunes par endroits.
		return mix(couleur_sable_mouille, mix(vec3(0.16, 0.14, 0.08), vec3(0.24, 0.20, 0.10), g_fin), smoothstep(0.6, 0.72, g_moyen));
	}
	return herbe;                                                              // prairie, route, eau ou inconnu
}

void fragment() {
	vec3 p = position_monde;
	if (rayon_trou > 0.0 && distance(p.xz, CAMERA_POSITION_WORLD.xz) < rayon_trou) {
		discard;                                      // les morceaux proches s'en chargent
	}
	vec3 n = normalize(normale_monde);
	float g_large = texture(grain, p.xz * 0.004).r;   // grandes taches (environ 250 m)
	float g_moyen = triplan(grain, p, n, 0.05);       // taches moyennes (environ 20 m)
	float g_fin = triplan(grain, p, n, 0.5);          // grain fin (environ 2 m)
	float pente = 1.0 - n.y;                          // 0 = plat, 1 = vertical
	// Photos de détail : pleines jusqu'à 120 m, effacées à 250 m (au-delà, le grain de bruit suffit).
	float proche = textures_pretes ? 1.0 - smoothstep(120.0, 250.0, distance(p, CAMERA_POSITION_WORLD)) : 0.0;
	vec2 uv = p.xz * echelle_photo;                   // coordonnées des photos sur le sol
	vec2 gx = dFdx(uv);                               // variation d'un pixel à l'autre (avant tout « if »)
	vec2 gy = dFdy(uv);
	vec2 uv_x = p.zy * echelle_photo;                 // photos des falaises (faces est-ouest et nord-sud)
	vec2 uv_z = p.xy * echelle_photo;
	vec2 gx_x = dFdx(uv_x);
	vec2 gy_x = dFdy(uv_x);
	vec2 gx_z = dFdx(uv_z);
	vec2 gy_z = dFdy(uv_z);

	vec3 sable = mix(couleur_sable_mouille, couleur_sable, smoothstep(niveau_mouille, niveau_mouille + 1.2, p.y));   // mouillé sous la dernière marée haute
	vec3 herbe = mix(couleur_herbe, couleur_herbe_seche, smoothstep(0.35, 0.7, g_large));  // plaques d'herbe sèche
	vec3 roche = mix(couleur_roche_sombre, couleur_roche, smoothstep(0.2, 0.8, g_moyen));  // veines dans la roche

	// Occupation réelle, lissée : on lit les 4 points de carte les plus proches et on mélange
	// leurs couleurs selon la distance (comme une image agrandie en douceur), au lieu de prendre
	// un seul point (bords en escalier de la 0.10.0). Les surfaces sont lues à un point un peu
	// décalé au hasard pour que leurs bords serpentent ; chemins et eau presque au point exact ; rues et trottoirs au point exact.
	vec2 bruit_bord = vec2(g_moyen, texture(grain, p.xz * 0.031).r) - 0.5;   // -0,5 à 0,5
	vec4 parts_surface = vec4(0.0);                                   // poids des 4 points (surfaces)
	ivec4 sols_surface = ivec4(0);
	lire_quatre(p.xz + bruit_bord * 6.0, sols_surface, parts_surface);
	vec4 parts_ligne = vec4(0.0);                                     // poids des 4 points (lignes)
	ivec4 sols_ligne = ivec4(0);
	lire_quatre(p.xz + bruit_bord * 1.5, sols_ligne, parts_ligne);
	// Rues et trottoirs : sans décalage au hasard, et moyennés sur 4 lectures écartées d'un mètre :
	// la carte est faite de cases de 2 m, une rue en biais y fait des marches d'escalier ; la moyenne
	// les efface et laisse des bords droits.
	float poids_route = 0.0;
	float poids_trottoir = 0.0;
	for (int i = 0; i < 4; i++) {
		vec2 ecart = vec2(float(i % 2) - 0.5, float(i / 2) - 0.5) * 2.0;   // (±1 m, ±1 m)
		vec4 parts_rue = vec4(0.0);                                   // poids des 4 points (rues)
		ivec4 sols_rue = ivec4(0);
		lire_quatre(p.xz + ecart, sols_rue, parts_rue);
		poids_route += 0.25 * poids_de(SOL_ROUTE, sols_rue, parts_rue);
		poids_trottoir += 0.25 * poids_de(SOL_TROTTOIR, sols_rue, parts_rue);
	}
	float part_route = smoothstep(0.3, 0.7, poids_route);
	float part_trottoir = smoothstep(0.3, 0.7, poids_trottoir + poids_route);   // trottoir jusqu'au bord de la rue
	float part_chemin = smoothstep(0.3, 0.7, poids_de(SOL_CHEMIN, sols_ligne, parts_ligne));
	float part_eau = smoothstep(0.3, 0.7, poids_de(SOL_EAU, sols_ligne, parts_ligne));
	// Couleur des surfaces : mélange des couleurs des 4 points (les lignes y comptent comme de l'herbe).
	vec3 dessus = vec3(0.0);
	float part_max = 0.0;                                            // sol le plus présent : son relief photo
	int couche_dominante = COUCHE_HERBE;
	for (int i = 0; i < 4; i++) {
		int couche = couche_de(sols_surface[i]);
		dessus += parts_surface[i] * couleur_surface(sols_surface[i], herbe, roche, g_fin, g_moyen, g_large) * detail(couche, uv, gx, gy, proche);
		if (parts_surface[i] > part_max) {
			part_max = parts_surface[i];
			couche_dominante = couche;
		}
	}
	herbe = dessus;
	float limite_plage = hauteur_plage + (g_moyen - 0.5) * 3.0;                // limite sable/herbe irrégulière
	float part_herbe = smoothstep(limite_plage - 0.8, limite_plage + 0.8, p.y);
	if (part_herbe < 0.99) {
		sable *= detail(COUCHE_SABLE, uv, gx, gy, proche);                             // grains de sable
	}
	vec3 c = mix(sable, herbe, part_herbe);                                    // sable puis herbe

	float limite_pente = pente_roche + (g_moyen - 0.5) * 0.15;                 // limite herbe/roche irrégulière
	float part_roche = smoothstep(limite_pente - 0.05, limite_pente + 0.05, pente);
	float sommet = smoothstep(altitude_roche - 10.0, altitude_roche + 10.0, p.y + (g_large - 0.5) * 30.0);
	part_roche = max(part_roche, sommet);                                      // roche en pente ou au sommet
	if (part_roche > 0.01 && proche > 0.0) {
		// Roche : photo posée sur les trois faces (pas étirée dans les falaises).
		vec3 w = abs(n) / (abs(n.x) + abs(n.y) + abs(n.z));
		roche *= detail(COUCHE_ROCHE, uv_x, gx_x, gy_x, proche) * w.x + detail(COUCHE_ROCHE, uv, gx, gy, proche) * w.y
			+ detail(COUCHE_ROCHE, uv_z, gx_z, gy_z, proche) * w.z;
	}
	c = mix(c, roche, part_roche);

	float rugosite = 0.92;                                                     // sol mat
	float bosses = force_relief;
	c *= mix(0.8 + 0.4 * g_fin, 0.92 + 0.16 * g_fin, proche);                  // grain : plus discret là où la photo en donne
	// Routes, chemins et eau recouvrent tout (ni sable ni roche par-dessus), avec des bords fondus.
	vec3 bitume = mix(vec3(0.15, 0.15, 0.16), vec3(0.22, 0.22, 0.23), g_fin);
	vec3 terre_battue = mix(vec3(0.30, 0.25, 0.18), vec3(0.40, 0.34, 0.25), g_fin);
	vec3 beton = mix(vec3(0.33, 0.32, 0.30), vec3(0.41, 0.40, 0.38), g_fin);   // trottoir (enrobé clair ou dalles)
	if (part_chemin > 0.01) {
		terre_battue *= detail(COUCHE_GRAVIER, uv, gx, gy, proche);                    // cailloux du chemin
	}
	if (part_trottoir > 0.01) {
		beton *= detail(COUCHE_TROTTOIR, uv, gx, gy, proche);                          // dalles ou enrobé
	}
	if (part_route > 0.01) {
		bitume *= detail(COUCHE_BITUME, uv * 0.8, gx * 0.8, gy * 0.8, proche);                     // gravillons du bitume
	}
	c = mix(c, terre_battue, part_chemin);
	c = mix(c, beton, part_trottoir);
	c = mix(c, bitume, part_route);
	// Bordure de trottoir : liseré clair là où la rue touche le trottoir, et caniveau sombre côté rue.
	float pres_trottoir = step(0.12, poids_trottoir);
	float bordure = (1.0 - smoothstep(0.0, 0.07, abs(poids_route - 0.42))) * pres_trottoir;
	float caniveau = (1.0 - smoothstep(0.0, 0.07, abs(poids_route - 0.56))) * pres_trottoir;
	c = mix(c, vec3(0.62, 0.61, 0.58), bordure);
	c *= 1.0 - 0.3 * caniveau;
	c = mix(c, vec3(0.04, 0.07, 0.08), part_eau);                              // eau sombre qui reflète le ciel
	rugosite = mix(rugosite, 0.75, max(part_route, part_trottoir));
	bosses = mix(bosses, 0.05, part_trottoir);
	bosses = mix(bosses, 0.2, part_chemin);
	bosses = mix(bosses, 0.05, part_route);
	// Neige au-dessus de altitude_neige (limite irrégulière, même règle que l'herbe) : ni dans les
	// pentes raides, ni sur l'eau ; les rues sont à moitié dégagées.
	float neige = smoothstep(altitude_neige - 30.0, altitude_neige + 30.0, p.y + (g_moyen - 0.5) * 60.0);
	neige = max(neige, smoothstep(g_moyen - 0.1, g_moyen + 0.05, neige_tombee * 1.2));   // neige tombée : plaques qui s'étendent
	neige *= 1.0 - smoothstep(0.3, 0.42, pente);
	neige *= (1.0 - part_eau) * (1.0 - 0.5 * part_route);
	c = mix(c, vec3(0.86, 0.88, 0.92) * (0.94 + 0.06 * g_fin), neige);       // blanc à peine bleuté
	rugosite = mix(rugosite, 0.6, neige);
	bosses = mix(bosses, 0.1, neige);
	bool eau = part_eau > 0.5;
	ALBEDO = c;
	float mouille = (1.0 - smoothstep(niveau_mouille, niveau_mouille + 0.6, p.y)) * (1.0 - part_herbe);   // sable que la mer vient de quitter
	ROUGHNESS = mix(mix(rugosite, 0.45, mouille), 0.06, part_eau);            // le sable mouillé et l'eau brillent

	vec2 r = texture(relief_fin, p.xz * 0.15).rg * 2.0 - 1.0;                  // petites bosses (motif de 6,7 m)
	if (eau) {
		r = texture(relief_fin, p.xz * 0.4 + vec2(TIME * 0.03, TIME * 0.02)).rg * 2.0 - 1.0;   // rides qui bougent
		bosses = 0.08;
	}
	vec3 nd = normalize(n + vec3(r.x, 0.0, r.y) * bosses);                     // orientation avec les bosses
	if (!eau && proche > 0.0) {
		// Relief de la photo du sol le plus présent ici (une seule lecture).
		int couche_relief = couche_dominante;
		if (part_herbe < 0.5) { couche_relief = COUCHE_SABLE; }
		if (part_roche > 0.5) { couche_relief = COUCHE_ROCHE; }
		if (part_chemin > 0.5) { couche_relief = COUCHE_GRAVIER; }
		if (part_trottoir > 0.5) { couche_relief = COUCHE_TROTTOIR; }
		if (part_route > 0.5) { couche_relief = COUCHE_BITUME; }
		vec2 np = textureGrad(normales_sol, vec3(uv, float(couche_relief)), gx, gy).rg * 2.0 - 1.0;   // pente de la photo (x, y)
		nd = normalize(nd + vec3(np.x, 0.0, -np.y) * force_photo * proche);  // y de l'image = vers le nord (-z)
	}
	NORMAL = normalize((VIEW_MATRIX * vec4(nd, 0.0)).xyz);                     // convertie pour la caméra
}
