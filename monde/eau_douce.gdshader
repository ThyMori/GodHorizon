// Eau douce en greybox (lacs, rivières) : surface au niveau de l'eau, gris-bleu un peu brillant,
// abaissée selon la courbure de la Terre comme le sol (même réglage « courbure »).
shader_type spatial;
render_mode cull_disabled;                         // vue aussi d'en dessous (en plongée)

uniform vec3 couleur : source_color = vec3(0.22, 0.32, 0.36);   // eau dormante, un peu plus verte que la mer
uniform float rayon_terre = 6371000.0;             // rayon de la Terre (m)
uniform bool courbure = true;                      // même réglage que le sol et la mer
uniform float niveau_mer = 0.0;                    // niveau de la mer affiché (marée), réglé par sol.gd
uniform vec3 couleur_mer : source_color = vec3(0.28, 0.38, 0.46);   // teinte moyenne de la mer (mer.gdshader, sans vague)
uniform float sous_la_mer = 0.5;                   // là où la mer se dessine, l'eau douce passe 50 cm dessous (pas de scintillement)

uniform float courant_maree = 0.0;                 // marée dans les estuaires (m/s, > 0 vers l'aval), réglée par sol.gd
uniform float periode = 3.0;                       // durée d'un cycle de défilement (s) : deux motifs se relaient
uniform float force_motif = 0.12;                  // contraste des rides qui suivent le courant

varying float part_mer;                            // 1 au contact de la mer : même teinte qu'elle (pas de bord visible)

varying vec2 flot;                                 // courant (est, sud ; m/s), marée comprise
varying vec2 lieu;                                 // position dans le monde (x, z)

void vertex() {
	part_mer = COLOR.r;
	// Courant de la rivière (UV, sol.gd) ; près de la mer, la marée s'y ajoute (même calcul que
	// rivieres.avec_maree : 30 % de la rivière + la marée dans l'axe du lit).
	vec2 v = UV;
	if (dot(v, v) > 1e-6) {
		v = mix(v, v * 0.3 + normalize(v) * courant_maree, COLOR.r);
	}
	flot = v;
	// Couleur du point (sol.gd) : r = part de mer (1 au contact de la mer, 0 en amont), g = 1 sous la mer.
	// Près de la mer, la rivière rejoint le niveau de la marée : pas de marche entre les deux eaux.
	VERTEX.y = mix(VERTEX.y, niveau_mer - sous_la_mer * COLOR.g, COLOR.r);
	vec3 p = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; // position dans le monde
	lieu = p.xz;
	if (courbure) {
		vec2 d = p.xz - CAMERA_POSITION_WORLD.xz;    // écart horizontal à la caméra
		VERTEX.y -= dot(d, d) / (2.0 * rayon_terre); // la Terre est ronde
	}
}

// Bruit doux (valeur interpolée) : des taches de 1 environ.
float hasard(vec2 c) {
	return fract(sin(dot(c, vec2(127.1, 311.7))) * 43758.5453);
}
float bruit(vec2 p) {
	vec2 c = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);                 // raccord sans cassure
	return mix(mix(hasard(c), hasard(c + vec2(1.0, 0.0)), f.x), mix(hasard(c + vec2(0.0, 1.0)), hasard(c + vec2(1.0, 1.0)), f.x), f.y);
}
// Rides de surface en un point (deux tailles).
float rides(vec2 p) {
	return bruit(p * 0.35) * 0.65 + bruit(p * 1.1 + 7.3) * 0.35;
}

void fragment() {
	// Défilement dans le sens du courant (technique des cartes de flux) : deux motifs décalés d'une
	// demi-période se relaient, chacun emporté par le courant puis remis à zéro quand il est invisible.
	float vitesse = length(flot);
	float motif = 0.5;
	vec2 pente = vec2(0.0);
	if (vitesse > 0.02) {
		float t0 = fract(TIME / periode);
		float t1 = fract(TIME / periode + 0.5);
		vec2 p0 = lieu - flot * t0 * periode;
		vec2 p1 = lieu - flot * t1 * periode + vec2(3.7, 1.9);
		float poids = abs(2.0 * t0 - 1.0);           // 1 quand le motif 0 se remet à zéro : on voit alors le 1
		motif = mix(rides(p0), rides(p1), poids);
		float e = 0.5;                               // pente des rides : les reflets bougent aussi
		pente = vec2(mix(rides(p0 + vec2(e, 0.0)), rides(p1 + vec2(e, 0.0)), poids) - motif,
			mix(rides(p0 + vec2(0.0, e)), rides(p1 + vec2(0.0, e)), poids) - motif) / e;
		float visible = smoothstep(0.02, 0.4, vitesse);   // eau presque immobile : presque rien
		motif = mix(0.5, motif, visible);
		pente *= visible;
	}
	ALBEDO = mix(couleur, couleur_mer, part_mer) * (1.0 + force_motif * (motif - 0.5) * 2.0);   // vers la teinte de la mer près de l'embouchure ; rides
	ROUGHNESS = mix(0.12, 0.18, part_mer);         // surface calme : reflets (un peu moins près de la mer)
	NORMAL = normalize(NORMAL + (VIEW_MATRIX * vec4(-pente.x, 0.0, -pente.y, 0.0)).xyz * 0.15);   // rides : reflets qui bougent
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;                          // vue d'en dessous
	}
}
