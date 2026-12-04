// Ciel : dégradé selon l'heure, disque du soleil, nuages selon la couverture réelle, étoiles la nuit.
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

	if (etoiles > 0.0 && h > 0.0) {
		vec3 case_ciel = floor(d * 700.0);               // le ciel découpé en petites cases
		float r = hasard(case_ciel);                     // une étoile dans une case sur 700 environ
		float etoile = step(0.9986, r) * (0.4 + 0.6 * hasard(case_ciel + 1.0));
		ciel += vec3(etoile) * etoiles * pow(1.0 - densite, 3.0) * smoothstep(0.0, 0.2, h); // cachées par les nuages
	}
	COLOR = ciel;
}
