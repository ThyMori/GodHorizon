// Matière du voilier (voilier.gd, fabrique_voilier.gd). Une seule matière pour tout le bateau :
// la couleur (sRGB) vient des sommets, l'alpha des sommets dit de quelle matière il s'agit
// (0 coque, 0,1 pont, 0,2 bois verni, 0,3 peinture, 0,4 métal, 0,5 toile, 0,6 noir, 0,7 verre, 0,8 laiton,
// 0,9 jour vu de l'intérieur d'un hublot, 1 ampoule). Un alpha décalé de 0,04 marque l'aménagement intérieur.
// Les deux faces sont dessinées : vue de dedans, la coque est doublée de bois et le pont fait un plafond crème.
// À l'intérieur, la lumière du ciel est réduite (AO) : la cabine est sombre, éclairée par ses hublots et ses lampes.
// Les photos de détail (acier rouillé, lattes de teck, bois) sont plaquées « en trois projections »
// dans le repère du bateau : elles collent au bateau quand il bouge, sans coordonnées de texture.
shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;

// Photos de détail (textures.gd, couches « coque », « pont », « bois ») : rapport à la moyenne, centré sur 0,5.
uniform sampler2DArray textures_bateau : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2DArray normales_bateau : filter_linear_mipmap, repeat_enable;
uniform bool textures_pretes = false;   // faux tant que les photos ne sont pas lues
uniform vec3 couleur_jour : source_color = vec3(0.75, 0.82, 0.92);   // le ciel vu par un hublot
uniform float jour = 1.0;               // 0 la nuit, 1 en plein jour (voilier.gd)
uniform float lampes = 0.0;             // 1 quand les lampes de la cabine sont allumées
uniform float lumiere_dedans = 0.3;     // part de la lumière du ciel qui entre dans la cabine

varying vec3 pos_bateau;   // position du point dans le repère du bateau (m)
varying vec3 nor_bateau;   // normale dans le repère du bateau

void vertex() {
	pos_bateau = VERTEX;   // avant tout déplacement : repère du bateau
	nor_bateau = NORMAL;
}

// Lecture d'une couche en trois projections (faces tournées vers x, y ou z), taille du motif « echelle » (m).
// Renvoie le détail (rgb) et la normale perturbée dans le repère du bateau.
vec3 detail(int couche, float echelle, vec3 p, vec3 n, out vec3 n_relief, float force_relief) {
	vec3 w = pow(abs(n), vec3(4.0));
	w /= (w.x + w.y + w.z);                            // part de chaque projection
	vec2 ux = vec2(p.z, -p.y) / echelle;               // flancs : coulures verticales
	vec2 uy = vec2(p.z, p.x) / echelle;                // dessus : lattes dans la longueur du bateau
	vec2 uz = vec2(p.x, -p.y) / echelle;               // faces avant et arrière
	vec3 d = texture(textures_bateau, vec3(ux, float(couche))).rgb * w.x
		+ texture(textures_bateau, vec3(uy, float(couche))).rgb * w.y
		+ texture(textures_bateau, vec3(uz, float(couche))).rgb * w.z;
	// Relief : pente lue dans la carte des normales, ajoutée selon les deux axes de chaque projection.
	vec2 rx = texture(normales_bateau, vec3(ux, float(couche))).rg * 2.0 - 1.0;
	vec2 ry = texture(normales_bateau, vec3(uy, float(couche))).rg * 2.0 - 1.0;
	vec2 rz = texture(normales_bateau, vec3(uz, float(couche))).rg * 2.0 - 1.0;
	vec3 pente = w.x * (vec3(0.0, 0.0, 1.0) * rx.x + vec3(0.0, 1.0, 0.0) * rx.y)
		+ w.y * (vec3(0.0, 0.0, 1.0) * ry.x + vec3(1.0, 0.0, 0.0) * ry.y)
		+ w.z * (vec3(1.0, 0.0, 0.0) * rz.x + vec3(0.0, 1.0, 0.0) * rz.y);
	n_relief = normalize(n + pente * force_relief);
	return d;
}

void fragment() {
	int couche = int(round(COLOR.a * 10.0));            // matière de ce point
	bool amenagement = abs(COLOR.a * 10.0 - round(COLOR.a * 10.0)) > 0.2;   // alpha décalé : meuble intérieur
	bool dedans = amenagement || !FRONT_FACING;         // face vue de l'intérieur du bateau
	vec3 c = COLOR.rgb;                                 // couleur choisie (sRGB)
	vec3 n = normalize(nor_bateau);
	if (!FRONT_FACING) {
		n = -n;                                         // envers d'une face : la normale regarde la caméra
		if (couche == 0) {
			couche = 2;                                 // coque vue de dedans : doublage en lattes de bois clair
			c = vec3(0.66, 0.52, 0.36);
		} else if (couche == 1 || couche == 3) {
			couche = 11;                                // dessous du pont ou du rouf : plafond peint crème
			c = vec3(0.84, 0.81, 0.72);
		}
	}
	vec3 n_finale = n;
	float rugosite = 0.6;
	float metal = 0.0;
	float speculaire = 0.5;
	vec3 d = vec3(0.5);                                 // détail neutre
	if (couche == 0) {
		// Coque : antifouling sous la flottaison, bande blanche, puis la peinture rouge du bordé.
		float y = pos_bateau.y;
		if (y < 0.06) {
			c = vec3(0.20, 0.07, 0.06);                 // antifouling brun-rouge
			rugosite = 0.8;
		} else if (y < 0.18) {
			c = vec3(0.86, 0.85, 0.80);                 // bande de flottaison
		}
		if (textures_pretes) {
			d = detail(0, 2.6, pos_bateau, n, n_finale, 0.35);
		}
		rugosite = mix(rugosite, 0.5, 0.3);
	} else if (couche == 1) {
		if (textures_pretes) {
			d = detail(1, 1.1, pos_bateau, n, n_finale, 0.6);   // lattes d'environ 9 cm
		}
		rugosite = 0.82;
	} else if (couche == 2) {
		if (textures_pretes) {
			d = detail(2, 1.2, pos_bateau, n, n_finale, 0.25);
		}
		rugosite = 0.32;                                // vernis
	} else if (couche == 3) {
		if (textures_pretes) {
			vec3 nr;
			d = mix(vec3(0.5), detail(0, 2.6, pos_bateau, n, nr, 0.2), 0.22);   // peinture à peine marquée
			n_finale = normalize(mix(n, nr, 0.5));
		}
		rugosite = 0.55;
	} else if (couche == 4) {
		metal = 0.9;
		rugosite = 0.3;
	} else if (couche == 5) {
		rugosite = 0.95;
		speculaire = 0.2;
	} else if (couche == 6) {
		rugosite = 0.75;
	} else if (couche == 7) {
		rugosite = 0.04;                                // verre : reflets nets
		speculaire = 0.9;
		metal = 0.3;
	} else if (couche == 9 || couche == 10) {
		rugosite = 0.9;                                 // jour et ampoules : seulement leur propre lumière
	} else if (couche == 11) {
		rugosite = 0.7;                                 // plafond peint
	} else {
		metal = 0.85;
		rugosite = 0.4;
	}
	c *= 2.0 * d;                                       // le détail de la photo assombrit ou éclaircit
	ALBEDO = pow(clamp(c, 0.0, 1.0), vec3(2.2));       // sRGB → linéaire
	if (couche == 9) {
		ALBEDO = vec3(0.0);
		EMISSION = couleur_jour * (0.08 + 1.6 * jour);  // le ciel par le hublot (un peu de lune la nuit)
	} else if (couche == 10) {
		ALBEDO = vec3(0.2);
		EMISSION = vec3(1.0, 0.72, 0.42) * 6.0 * lampes;   // ampoule chaude
	}
	if (dedans) {
		AO = lumiere_dedans;                            // la lumière du ciel n'entre qu'à peine
		AO_LIGHT_AFFECT = 0.0;                          // le soleil (avec ses ombres) et les lampes, eux, comptent
	}
	ROUGHNESS = rugosite;
	METALLIC = metal;
	SPECULAR = speculaire;
	// Normale perturbée : du repère du bateau vers celui de la caméra.
	NORMAL = normalize((VIEW_MATRIX * MODEL_MATRIX * vec4(n_finale, 0.0)).xyz);
}
