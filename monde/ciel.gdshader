// Ciel réel : dégradé selon la hauteur du soleil, disque du soleil, vraie Lune (place et phase),
// vraies étoiles (catalogue de Yale, ~9 000 étoiles visibles à l'œil nu) qui tournent avec la Terre.
// Tout est réglé par monde/ciel.gd (positions calculées par noyau/soleil.gd et noyau/astro.gd).
// Nuages selon la couverture réelle (noyau/meteo.gd), poussés par le vent.
shader_type sky;

uniform vec3 couleur_zenith : source_color = vec3(0.3, 0.45, 0.66);   // haut du ciel
uniform vec3 couleur_horizon : source_color = vec3(0.74, 0.77, 0.79); // bas du ciel (même couleur que la brume)
uniform float etoiles = 0.0;             // visibilité des étoiles, 0 (jour) à 1 (nuit noire)
uniform sampler2D carte_etoiles : source_color, filter_linear, repeat_enable; // image des étoiles (noyau/etoiles.gd)
uniform bool etoiles_pretes = false;     // faux tant que l'image des étoiles n'est pas dessinée
uniform vec3 axe_pole = vec3(0.0, 0.7, -0.7);    // vers le pôle céleste nord (astro.gd)
uniform vec3 axe_sud = vec3(0.0, 0.7, 0.7);      // vers l'équateur céleste plein sud
uniform vec3 axe_ouest = vec3(-1.0, 0.0, 0.0);   // vers l'ouest
uniform float temps_sideral = 0.0;       // ascension droite qui passe plein sud (radians)
uniform vec3 vers_lune = vec3(0.0, -1.0, 0.0);   // direction de la Lune
uniform vec3 vers_soleil = vec3(0.0, 1.0, 0.0);  // direction du Soleil (même la nuit : il éclaire la Lune)
uniform float eclat_lune = 1.0;          // plus faible le jour (la Lune pâlit dans le ciel bleu)
uniform float scintillement = 0.0;       // avance du scintillement des étoiles (réglé par ciel.gd)
uniform float couverture = 0.3;          // part du ciel couverte par les nuages, 0 à 1
uniform vec2 decalage_nuages = vec2(0.0); // déplacement des nuages poussés par le vent
uniform vec3 couleur_nuages : source_color = vec3(1.0);   // couleur des nuages éclairés
uniform sampler2D bruit_nuages : filter_linear_mipmap, repeat_enable;   // bruit gris qui dessine les nuages
uniform float eclair = 0.0;              // éclair d'orage : le ciel s'illumine un instant

// Nombre pseudo-aléatoire entre 0 et 1, toujours le même pour une même case.
float hasard(vec3 p) {
	return fract(sin(dot(p, vec3(12.9898, 78.233, 37.719))) * 43758.5453);
}

// Bruit doux en 2D (valeurs entre 0 et 1) : dessine les « mers » sombres de la Lune.
float bruit(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);                         // transition adoucie entre les cases
	float a = hasard(vec3(i, 0.0));
	float b = hasard(vec3(i + vec2(1.0, 0.0), 0.0));
	float c = hasard(vec3(i + vec2(0.0, 1.0), 0.0));
	float d = hasard(vec3(i + vec2(1.0, 1.0), 0.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

void sky() {
	vec3 d = EYEDIR;                                     // direction regardée
	float h = d.y;                                       // hauteur du regard (-1 en bas, 1 au zénith)
	vec3 ciel = mix(couleur_horizon, couleur_zenith, pow(clamp(h, 0.0, 1.0), 0.5));   // dégradé
	// Sous l'horizon : couleur de l'horizon (= brume), sinon une bande sombre se voit d'en haut.
	if (h < 0.0) {
		ciel = couleur_horizon;
	}
	// Soleil : disque d'environ 0,5° et halo, seulement au-dessus de l'horizon.
	if (LIGHT0_ENABLED) {
		float face = max(dot(d, LIGHT0_DIRECTION), 0.0);           // 1 en regardant le soleil
		float disque = smoothstep(0.99994, 0.99997, face);
		float halo = pow(face, 300.0) * 0.8 + pow(face, 10.0) * 0.12;
		float voile = pow(1.0 - couverture, 2.0);                // ciel couvert : soleil invisible
		ciel += LIGHT0_COLOR * LIGHT0_ENERGY * (disque * 15.0 + halo) * step(-0.01, h) * voile;
	}
	// Lune : boule éclairée par le Soleil, donc la phase et l'orientation du croissant sont justes.
	float r_lune = 0.0075;                               // rayon apparent : 0,43° (1,65 fois le vrai, pour la voir)
	float sur_lune = 0.0;                                // 1 sur le disque de la Lune (elle cache les étoiles)
	if (dot(d, vers_lune) > cos(r_lune * 1.5) && h > -0.02) {
		vec3 t1 = normalize(cross(vers_lune, vec3(0.0, 1.0, 0.0)) + vec3(0.0001));   // deux axes sur le disque
		vec3 t2 = cross(t1, vers_lune);
		vec2 q = vec2(dot(d, t1), dot(d, t2)) / r_lune;  // position sur le disque (-1 à 1)
		float rr = dot(q, q);
		float bord = 1.0 - smoothstep(0.85, 1.0, rr);    // disque aux bords doux
		vec3 n = t1 * q.x + t2 * q.y - vers_lune * sqrt(max(1.0 - rr, 0.0));   // relief de la boule vue de face
		float eclaire = smoothstep(-0.03, 0.08, dot(n, vers_soleil));          // côté tourné vers le Soleil
		float mers = bruit(q * 2.2 + 3.7) * 0.6 + bruit(q * 5.0 + 1.3) * 0.4;   // « mers » lunaires plus sombres
		vec3 sol_lune = vec3(1.0, 0.97, 0.9) * mix(0.55, 1.0, smoothstep(0.38, 0.62, mers));
		ciel += sol_lune * (eclaire * 2.2 + 0.015) * bord * eclat_lune;        // 0,015 : lumière cendrée
		sur_lune = bord;
	}
	// Nuages : projetés sur une voûte au-dessus de nous ; plus la couverture est forte, plus il y en a.
	float densite = 0.0;                                 // épaisseur du nuage dans cette direction
	if (h > 0.0) {
		vec2 uv = d.xz / (h + 0.08) * 0.12 + decalage_nuages;
		float n = texture(bruit_nuages, uv).r * 0.65 + texture(bruit_nuages, uv * 2.7 + 0.31).r * 0.35;
		float seuil = 1.0 - couverture;
		densite = smoothstep(seuil - 0.2, seuil + 0.2, n) * smoothstep(0.0, 0.12, h);
		densite = max(densite, smoothstep(0.6, 0.95, couverture) * smoothstep(0.0, 0.12, h));   // ciel couvert : voile uni
		float relief = texture(bruit_nuages, uv * 1.6 + decalage_nuages * 0.5).r * 0.6 + texture(bruit_nuages, uv * 5.3 - 0.17).r * 0.4;
		vec3 nuage = couleur_nuages * mix(0.72, 1.18, smoothstep(0.25, 0.8, relief));   // bosses claires, creux sombres
		ciel = mix(ciel, nuage, densite);
	}
	// Étoiles : direction regardée → ascension droite et déclinaison, puis lecture de l'image des étoiles.
	if (etoiles > 0.0 && etoiles_pretes && h > -0.02) {
		float dec = asin(clamp(dot(d, axe_pole), -1.0, 1.0));
		float angle_horaire = atan(dot(d, axe_ouest), dot(d, axe_sud));
		float ad = temps_sideral - angle_horaire;
		vec2 uv = vec2(fract(ad / TAU), 0.5 - dec / PI);
		vec3 e = texture(carte_etoiles, uv).rgb;
		float s = 0.85 + 0.15 * sin(scintillement * 6.0 + hasard(floor(vec3(uv * 4096.0, 1.0))) * 40.0);   // scintillement
		ciel += e * 1.3 * s * etoiles * (1.0 - sur_lune) * pow(1.0 - densite, 3.0) * smoothstep(-0.02, 0.15, h);   // pâles à l'horizon, cachées par les nuages
	}
	ciel += vec3(0.75, 0.78, 0.9) * eclair * (0.4 + densite);   // éclair : surtout les nuages
	COLOR = ciel;
}
