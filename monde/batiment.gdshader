// Matière des bâtiments (1.60.0) : couleur de chaque face dans ses sommets (charte), comme avant. Sur les ruines,
// l'alpha des sommets choisit un aspect dessiné ici d'après la position dans le monde (aucune texture à charger) :
//   1   : bâtiment intact (couleur seule, rien de plus) ;
//   0,8 : toit de ruine (taches de crasse, mousse) ;
//   0,6 : mur de ruine (enduit qui s'écaille sur des pierres, coulures d'humidité, suie, mousse, lierre) ;
//   0,4 : pierre nue (bords des brèches, dessus des murs, gravats) ;
//   0,2 : bois (poutres brisées, planches).
// Même matière pour les intérieurs des ruines (monde/interieurs.gd) : une seule compilation.
shader_type spatial;
render_mode cull_disabled;                         // murs et toits vus aussi de l'intérieur, par la porte

uniform vec3 pierre : source_color = vec3(0.47, 0.44, 0.39);     // moellons (charte RUINE_PIERRE)
uniform vec3 joint : source_color = vec3(0.30, 0.28, 0.25);      // joints entre les pierres
uniform vec3 mousse : source_color = vec3(0.30, 0.36, 0.20);     // mousse verte
uniform vec3 lierre : source_color = vec3(0.17, 0.27, 0.13);     // lierre sombre
uniform vec3 suie : source_color = vec3(0.10, 0.09, 0.09);       // traces de feu
uniform vec3 bois : source_color = vec3(0.27, 0.20, 0.14);       // bois vieilli
uniform int suie_nombre = 0;                       // (1.61.0) traces de suie de feux d'intérieur près du joueur
uniform vec4 suie_feux[8];                         // (1.61.0) x, y, z du foyer (monde) et noirceur 0 à 1
uniform sampler2DArray detail : filter_linear_mipmap, repeat_enable;   // (1.62.0) 0 plâtre, 1 façade, 2 tuiles, 3 plancher (monde/textures, niveaux de gris)
uniform float detail_force = 1.0;                  // (1.62.0) 0 : sans texture (commande textures non)
uniform float detail_fin = 45.0;                   // (1.62.0) distance (m) où la texture a disparu (profil « textures »)
uniform bool interieur = false;                    // (1.62.0) vrai pour la matière des intérieurs : planchers et plafonds
uniform float rugosite = 0.95;                     // crépi, béton : mat

varying vec3 pos_monde;                            // position du point dans le monde
varying vec3 normale_monde;                        // orientation de la face dans le monde
varying float distance_vue;                        // (1.62.0) distance à la caméra (m)

void vertex() {
	pos_monde = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	normale_monde = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	distance_vue = -(MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).z;
}

// Hasard fixe d'une case entière (0 à 1).
float hasard(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

// Bruit doux (valeur interpolée) : 0 à 1.
float bruit(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);                                // lissage
	return mix(mix(hasard(i), hasard(i + vec2(1.0, 0.0)), u.x), mix(hasard(i + vec2(0.0, 1.0)), hasard(i + vec2(1.0, 1.0)), u.x), u.y);
}

// Bruit à trois octaves : taches de tailles variées.
float taches(vec2 p) {
	return bruit(p) * 0.55 + bruit(p * 2.3 + 17.0) * 0.3 + bruit(p * 5.1 + 41.0) * 0.15;
}

// sRGB (couleurs de la charte, dans les sommets) vers linéaire, comme vertex_color_is_srgb.
vec3 lineaire(vec3 c) {
	return mix(c / 12.92, pow((c + 0.055) / 1.055, vec3(2.4)), step(0.04045, c));
}

void fragment() {
	vec3 c = lineaire(COLOR.rgb);                                    // couleur de la face (charte)
	float genre = COLOR.a;
	ROUGHNESS = rugosite;
	// (1.62.0) Texture de détail multipliée sur la couleur des faces intactes, seulement de près. Les dérivées sont
	// prises hors de tout « if » ; au-delà de detail_fin, aucune lecture de texture (couleur unie).
	vec3 nd = normalize(normale_monde);
	bool paroi = abs(nd.y) <= 0.6;
	vec2 hori = normalize(nd.xz + vec2(1e-4));                       // sens de la pente d'un toit
	bool pente = !paroi && nd.y < 0.97 && nd.y > 0.0 && !interieur;  // toit en pente
	bool rouge = COLOR.r > COLOR.b + 0.12;                           // (1.62.2) toit rouge ou brun : tuiles canal ; sinon ardoise ou tôle
	float echelle = paroi ? 3.2 : (pente ? (rouge ? 1.7 : 1.6) : (nd.y > 0.0 && interieur ? 0.9 : 3.0));   // mètres par texture
	vec2 uv = paroi ? vec2(dot(pos_monde.xz, normalize(vec2(-nd.z, nd.x) + vec2(1e-4))), pos_monde.y) / echelle
		: pente ? vec2(dot(pos_monde.xz, vec2(-hori.y, hori.x)), dot(pos_monde.xz, hori) / max(nd.y, 0.5)) / echelle
		: pos_monde.xz / echelle;
	float couche = paroi ? (interieur ? 0.0 : 1.0) : (nd.y < 0.0 ? 0.0 : (interieur ? 3.0 : (pente ? (rouge ? 2.0 : 4.0) : 1.0)));
	vec2 duv_x = dFdx(uv);
	vec2 duv_y = dFdy(uv);
	vec2 uv2 = uv.yx * 0.37 + vec2(0.31, 0.57);                      // (1.62.2) 2e lecture : autre échelle, tournée, pour casser la répétition
	if (genre > 0.95 && distance_vue < detail_fin && detail_force > 0.0) {
		float fondu = (1.0 - smoothstep(0.55 * detail_fin, detail_fin, distance_vue)) * detail_force;
		vec3 t = textureGrad(detail, vec3(uv, couche), duv_x, duv_y).rgb;
		if (!pente) {                                                // murs, sols, plafonds : deux échelles multipliées (moyenne gardée)
			vec3 t2 = textureGrad(detail, vec3(uv2, couche), duv_y * 0.37, duv_x * 0.37).rgb;
			t *= t2 * 1.5;
		}
		// teinte qui varie sur quelques mètres (un bâtiment à l'autre, un pan à l'autre) : ni deux murs ni deux toits identiques
		float teinte = mix(0.82, 1.18, taches(pos_monde.xz * 0.11 + couche * 7.0));
		c *= mix(vec3(1.0), t * 1.5 * teinte, fondu);
	}
	if (genre < 0.95) {
		vec3 n = normalize(normale_monde);
		// Coordonnées sur la face : le long du mur et en hauteur ; sur un sol ou un toit, x et z.
		vec2 plan_mur = vec2(dot(pos_monde.xz, normalize(vec2(-n.z, n.x) + vec2(1e-4))), pos_monde.y);
		vec2 q = abs(n.y) > 0.6 ? pos_monde.xz : plan_mur;
		// Moellons : assises de 0,3 m, pierres de 0,45 à 0,7 m décalées à chaque rang.
		float rang = floor(q.y / 0.3);
		float decale = hasard(vec2(rang, 3.0)) * 0.7;
		float longueur = 0.45 + hasard(vec2(rang, 7.0)) * 0.25;
		float cle = floor((q.x + decale) / longueur);
		vec2 dans = vec2(fract((q.x + decale) / longueur) * longueur, fract(q.y / 0.3) * 0.3);   // position dans la pierre (m)
		float bord = min(min(dans.x, longueur - dans.x), min(dans.y, 0.3 - dans.y));
		float loin = smoothstep(0.02, 0.08, length(fwidth(q)));          // pierres trop petites à l'écran : fondues
		float est_joint = (1.0 - smoothstep(0.012, 0.03, bord)) * (1.0 - loin) * 0.8;   // joint de 2 à 3 cm
		vec3 moellon = pierre * mix(0.8 + 0.35 * hasard(vec2(cle, rang)), 0.95, loin) * (0.92 + 0.16 * bruit(q * 9.0));
		vec3 maconnerie = mix(moellon, joint, est_joint);
		float t = taches(q * 0.9);                                       // grandes taches (enduit, mousse)
		float coulure = bruit(vec2(q.x * 3.0, q.y * 0.25));              // coulures verticales (humidité)
		vec3 r = c;
		if (genre > 0.7) {                                               // toit de ruine : crasse et mousse
			r = c * mix(0.6, 1.0, t);
			r = mix(r, mousse, smoothstep(0.6, 0.8, taches(q * 1.7 + 5.0)) * 0.45);
		} else if (genre > 0.5) {                                        // mur de ruine
			float enduit = smoothstep(0.34, 0.38, t + bruit(q * 6.0) * 0.06);   // enduit resté (bord net et dentelé : écaillé)
			vec3 platre = c * (0.72 + 0.14 * bruit(q * 4.0)) * mix(0.85, 1.0, taches(q * 3.0 + 2.0));   // enduit vieilli, sale
			r = mix(maconnerie, platre, enduit);
			r *= mix(0.72, 1.0, smoothstep(0.2, 0.7, coulure));         // coulures sombres
			r = mix(r, suie, smoothstep(0.8, 0.95, taches(q * 0.3 + 9.0)) * 0.7);   // suie d'un vieil incendie, rare
			r = mix(r, mousse, smoothstep(0.66, 0.85, taches(q * 1.1 + 23.0)) * 0.35);
			float feuilles = bruit(q * 6.0) * 0.35 + taches(q * 0.45 + 31.0);   // lierre en grappes, ici et là
			r = mix(r, lierre * (0.8 + 0.4 * bruit(q * 11.0)), smoothstep(1.0, 1.08, feuilles) * 0.9);
		} else if (genre > 0.3) {                                        // pierre nue
			r = maconnerie * mix(0.7, 1.0, coulure);
			r = mix(r, mousse, smoothstep(0.65, 0.85, t) * 0.35);
		} else {                                                         // bois vieilli, fendu
			float veine = bruit(vec2(q.x * 1.5, q.y * 30.0)) * bruit(vec2(q.y * 1.5, q.x * 30.0) + 3.0);
			r = bois * (0.7 + 0.6 * veine);
			ROUGHNESS = 1.0;
		}
		c = r;
	}
	// (1.61.0) Suie d'un feu d'intérieur : le plafond au-dessus noircit, les murs un peu tout en haut. Rien à lire, peu de calcul.
	for (int i = 0; i < suie_nombre; i++) {
		vec4 s = suie_feux[i];
		float h = pos_monde.y - s.y;                                 // hauteur au-dessus du foyer
		float dh = length(pos_monde.xz - s.xz);                      // distance horizontale
		float rayon = 1.0 + 2.2 * s.w;                               // la tache grandit en noircissant
		float plafond = step(normale_monde.y, -0.5) * step(1.0, h) * (1.0 - smoothstep(3.5, 4.5, h));
		float mur = (1.0 - step(0.5, abs(normale_monde.y))) * smoothstep(1.6, 2.6, h) * (1.0 - smoothstep(3.5, 4.5, h)) * 0.5;
		float zone = (1.0 - smoothstep(0.2 * rayon, rayon, dh + 0.5 * taches(pos_monde.xz * 1.3))) * max(plafond, mur);
		c = mix(c, suie * 0.6, clamp(zone * s.w * 1.1, 0.0, 0.93));
	}
	ALBEDO = c;
}
