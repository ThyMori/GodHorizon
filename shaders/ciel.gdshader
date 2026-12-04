// Ciel : dégradé selon l'heure, disque du soleil, vraie Lune (place et phase), vraies étoiles,
// nuages selon la couverture réelle.
// Les couleurs et la couverture sont envoyées par scripts/ambiance.gd.
shader_type sky;

uniform vec3 couleur_zenith : source_color = vec3(0.3, 0.45, 0.66);   // haut du ciel
uniform vec3 couleur_horizon : source_color = vec3(0.74, 0.77, 0.79); // bas du ciel
uniform vec3 couleur_sol : source_color = vec3(0.04, 0.08, 0.12);     // sous l'horizon (rarement visible)
uniform vec3 couleur_nuages : source_color = vec3(1.0);               // couleur des nuages éclairés
uniform float couverture = 0.3;          // part du ciel couverte, 0 à 1
uniform vec2 decalage_nuages = vec2(0.0); // déplacement des nuages poussés par le vent
uniform float etoiles = 0.0;             // visibilité des étoiles, 0 à 1
uniform sampler2D bruit_nuages : filter_linear_mipmap, repeat_enable; // bruit gris qui dessine les nuages
uniform sampler2D carte_etoiles : filter_linear, repeat_enable; // vraies étoiles (scripts/etoiles.gd)
uniform bool etoiles_pretes = false;     // faux tant que la carte des étoiles n'est pas dessinée
uniform vec3 axe_pole = vec3(0.0, 0.75, -0.66);   // vers le pôle céleste nord (astro.gd, axes_ciel)
uniform vec3 axe_sud = vec3(0.0, 0.66, 0.75);     // vers l'équateur céleste plein sud
uniform vec3 axe_ouest = vec3(-1.0, 0.0, 0.0);    // vers l'ouest
uniform float temps_sideral = 0.0;       // ascension droite qui passe plein sud (radians)
uniform vec3 vers_lune = vec3(0.0, -1.0, 0.0);    // direction de la Lune
uniform vec3 vers_soleil = vec3(0.0, 1.0, 0.0);   // direction du Soleil (éclaire la Lune : phase)
uniform float eclat_lune = 1.0;          // plus faible le jour (la Lune pâlit dans le ciel bleu)

// Nombre pseudo-aléatoire entre 0 et 1, toujours le même pour une même case.
float hasard(vec3 p) {
	return fract(sin(dot(p, vec3(12.9898, 78.233, 37.719))) * 43758.5453);
}

void sky() {
	vec3 d = EYEDIR;                                     // direction regardée
	float h = d.y;                                       // hauteur du regard (-1 en bas, 1 au zénith)
	vec3 ciel = mix(couleur_horizon, couleur_zenith, pow(clamp(h, 0.0, 1.0), 0.5)); // dégradé
	if (h < 0.0) {
		ciel = mix(couleur_horizon, couleur_sol, clamp(-h * 4.0, 0.0, 1.0));       // sous l'horizon
	}
	float cote_soleil = 0.0;                             // 1 en regardant le soleil
	if (LIGHT0_ENABLED) {
		cote_soleil = max(dot(d, LIGHT0_DIRECTION), 0.0);
		float disque = smoothstep(0.99994, 0.99997, cote_soleil);              // disque d'environ 0,5°
		float halo = pow(cote_soleil, 300.0) * 0.8 + pow(cote_soleil, 10.0) * 0.12;  // lueur autour
		float voile = pow(1.0 - couverture, 2.0);      // ciel couvert : soleil invisible
		ciel += LIGHT0_COLOR * LIGHT0_ENERGY * (disque * 15.0 + halo) * voile;
	}

	// Lune : disque éclairé par le Soleil, donc la phase et l'orientation du croissant sont justes.
	float r_lune = 0.0075;                               // rayon apparent : 0,43° (un peu plus grand que le vrai 0,26°)
	if (dot(d, vers_lune) > cos(r_lune * 1.5) && h > -0.02) {
		vec3 t1 = normalize(cross(vers_lune, vec3(0.0, 1.0, 0.0)) + vec3(0.0001));   // deux axes sur le disque
		vec3 t2 = cross(t1, vers_lune);
		vec2 q = vec2(dot(d, t1), dot(d, t2)) / r_lune;  // position sur le disque (-1 à 1)
		float rr = dot(q, q);
		float bord = 1.0 - smoothstep(0.85, 1.0, rr);    // disque aux bords doux
		vec3 n = t1 * q.x + t2 * q.y - vers_lune * sqrt(max(1.0 - rr, 0.0));   // relief de la boule vue de face
		float eclaire = smoothstep(-0.03, 0.08, dot(n, vers_soleil));          // côté tourné vers le Soleil
		float mers = texture(bruit_nuages, q * 0.18 + vec2(0.37, 0.61)).r;     // « mers » lunaires plus sombres
		vec3 sol_lune = vec3(1.0, 0.97, 0.9) * mix(0.55, 1.0, smoothstep(0.4, 0.62, mers));
		ciel += sol_lune * (eclaire * 2.2 + 0.015) * bord * eclat_lune;        // 0,015 : lumière cendrée
	}

	float densite = 0.0;                                 // épaisseur du nuage dans cette direction
	if (h > 0.0) {
		vec2 uv = d.xz / (h + 0.08) * 0.12 + decalage_nuages;   // projection sur une « voûte » de nuages
		float n = texture(bruit_nuages, uv).r * 0.65 + texture(bruit_nuages, uv * 2.7 + 0.31).r * 0.35;
		float seuil = 1.0 - couverture;                  // plus la couverture est forte, plus il y a de nuages
		densite = smoothstep(seuil - 0.2, seuil + 0.2, n) * smoothstep(0.0, 0.12, h);
		densite = max(densite, smoothstep(0.6, 0.95, couverture) * smoothstep(0.0, 0.12, h)); // ciel couvert : voile uni
		vec3 nuage = couleur_nuages * mix(0.85, 1.2, cote_soleil) * mix(1.0, 0.72, couverture); // plus sombre si couvert
		// Relief des nuages : bosses claires et creux sombres, même par ciel couvert (plus de voile gris uni).
		float relief = texture(bruit_nuages, uv * 1.6 + decalage_nuages * 0.5).r * 0.6 + texture(bruit_nuages, uv * 5.3 - 0.17).r * 0.4;
		nuage *= mix(0.72, 1.18, smoothstep(0.25, 0.8, relief));
		ciel = mix(ciel, nuage, densite);
	}

	if (etoiles > 0.0 && etoiles_pretes && h > -0.02) {
		// Direction regardée → ascension droite et déclinaison, puis lecture de la carte des étoiles.
		float dec = asin(clamp(dot(d, axe_pole), -1.0, 1.0));
		float angle_horaire = atan(dot(d, axe_ouest), dot(d, axe_sud));
		float ad = temps_sideral - angle_horaire;
		vec2 uv = vec2(fract(ad / TAU), 0.5 - dec / PI);
		vec3 e = texture(carte_etoiles, uv).rgb;
		float scintille = 0.85 + 0.15 * sin(TIME * 6.0 + hasard(floor(vec3(uv * 4096.0, 1.0))) * 40.0);   // scintillement
		ciel += e * 1.3 * scintille * etoiles * pow(1.0 - densite, 3.0) * smoothstep(-0.02, 0.15, h);   // pâles à l'horizon, cachées par les nuages
	}
	COLOR = ciel;
}
