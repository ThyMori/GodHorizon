// Sol du monde : couleur selon l'occupation réelle (forêt, champ, ville, route, eau… d'après
// OpenStreetMap), puis sable près de la mer et roche dans les pentes raides et sur les sommets.
// Ajoute du grain et du petit relief pour que le sol ne paraisse pas lisse.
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
uniform float pente_roche = 0.30;     // raideur (0 = plat, 1 = vertical) où la roche apparaît
uniform float altitude_roche = 85.0;  // altitude (m) des sommets rocheux
uniform float force_relief = 0.45;    // force du petit relief (0 = sol lisse)
uniform float rayon_trou = 0.0;       // nappe lointaine : rien n'est dessiné à moins de cette distance du joueur
// Bruit gris (taches), fabriqué par Godot dans la scène.
uniform sampler2D grain : filter_linear_mipmap, repeat_enable;
// Même bruit converti en relief, pour les petites bosses.
uniform sampler2D relief_fin : filter_linear_mipmap, repeat_enable;

#include "res://shaders/occupation.gdshaderinc"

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

	vec3 sable = mix(couleur_sable_mouille, couleur_sable, smoothstep(0.0, 1.2, p.y));     // mouillé près de l'eau
	vec3 herbe = mix(couleur_herbe, couleur_herbe_seche, smoothstep(0.35, 0.7, g_large));  // plaques d'herbe sèche
	vec3 roche = mix(couleur_roche_sombre, couleur_roche, smoothstep(0.2, 0.8, g_moyen));  // veines dans la roche

	// Occupation réelle : les lignes (routes, chemins, eau) sont lues au point exact,
	// les surfaces à un point un peu décalé au hasard pour que leurs bords ne soient pas en escalier.
	int ligne = classe_sol(p.xz);
	vec2 decale = (vec2(g_moyen, texture(grain, p.xz * 0.031).r) - 0.5) * 8.0;
	int surface = classe_sol(p.xz + decale);
	int cl = (ligne == SOL_ROUTE || ligne == SOL_CHEMIN || ligne == SOL_EAU) ? ligne : surface;
	if (cl == SOL_FORET || cl == SOL_FORET_RESINEUX) {
		herbe = mix(vec3(0.12, 0.11, 0.06), vec3(0.24, 0.21, 0.11), g_moyen);  // litière de feuilles et d'aiguilles
	} else if (cl == SOL_BROUSSAILLES) {
		herbe = mix(vec3(0.26, 0.24, 0.12), vec3(0.36, 0.29, 0.18), g_moyen);  // lande : ajoncs et bruyère
	} else if (cl == SOL_CHAMP) {
		vec3 terre = mix(vec3(0.30, 0.23, 0.16), vec3(0.40, 0.32, 0.22), g_fin);   // terre labourée
		herbe = mix(terre, couleur_herbe * 0.9, smoothstep(0.4, 0.7, g_large));   // ou culture d'hiver, par champs
	} else if (cl == SOL_VILLE) {
		herbe = mix(vec3(0.36, 0.35, 0.34), couleur_herbe, smoothstep(0.55, 0.75, g_moyen) * 0.6);  // bitume, cours, jardins
	} else if (cl == SOL_PARC) {
		herbe = vec3(0.21, 0.38, 0.12);                                         // pelouse tondue
	} else if (cl == SOL_ZONE_HUMIDE) {
		herbe = mix(vec3(0.18, 0.20, 0.10), vec3(0.12, 0.14, 0.10), g_moyen);  // marais
	} else if (cl == SOL_HAIE) {
		herbe = couleur_herbe * 0.6;                                            // pied de haie, à l'ombre
	} else if (cl == SOL_SABLE) {
		herbe = couleur_sable;                                                  // plage ou dune au-dessus de la mer
	} else if (cl == SOL_ROCHE) {
		herbe = roche;                                                          // rochers, carrières
	}

	float limite_plage = hauteur_plage + (g_moyen - 0.5) * 3.0;                // limite sable/herbe irrégulière
	float part_herbe = smoothstep(limite_plage - 0.8, limite_plage + 0.8, p.y);
	vec3 c = mix(sable, herbe, part_herbe);                                    // sable puis herbe

	float limite_pente = pente_roche + (g_moyen - 0.5) * 0.15;                 // limite herbe/roche irrégulière
	float part_roche = smoothstep(limite_pente - 0.05, limite_pente + 0.05, pente);
	float sommet = smoothstep(altitude_roche - 10.0, altitude_roche + 10.0, p.y + (g_large - 0.5) * 30.0);
	part_roche = max(part_roche, sommet);                                      // roche en pente ou au sommet
	c = mix(c, roche, part_roche);

	float rugosite = 0.92;                                                     // sol mat
	float bosses = force_relief;
	// Routes, chemins et eau recouvrent tout (ni sable ni roche par-dessus).
	if (cl == SOL_ROUTE) {
		c = mix(vec3(0.15, 0.15, 0.16), vec3(0.22, 0.22, 0.23), g_fin);        // bitume
		rugosite = 0.75;
		bosses = 0.05;
	} else if (cl == SOL_CHEMIN) {
		c = mix(vec3(0.30, 0.25, 0.18), vec3(0.40, 0.34, 0.25), g_fin);        // terre battue
		bosses = 0.2;
	}
	bool eau = cl == SOL_EAU;
	c *= 0.8 + 0.4 * g_fin;                                                    // grain : variations de clarté
	if (eau) {
		c = vec3(0.04, 0.07, 0.08);                                            // eau sombre qui reflète le ciel
		rugosite = 0.06;
	}
	ALBEDO = c;
	float mouille = (1.0 - smoothstep(0.0, 0.6, p.y)) * (1.0 - part_herbe);    // sable au ras de l'eau
	ROUGHNESS = eau ? rugosite : mix(rugosite, 0.45, mouille);                 // le sable mouillé brille un peu

	vec2 r = texture(relief_fin, p.xz * 0.15).rg * 2.0 - 1.0;                  // petites bosses (motif de 6,7 m)
	if (eau) {
		r = texture(relief_fin, p.xz * 0.4 + vec2(TIME * 0.03, TIME * 0.02)).rg * 2.0 - 1.0;   // rides qui bougent
		bosses = 0.08;
	}
	vec3 nd = normalize(n + vec3(r.x, 0.0, r.y) * bosses);                     // orientation avec les bosses
	NORMAL = normalize((VIEW_MATRIX * vec4(nd, 0.0)).xyz);                     // convertie pour la caméra
}
