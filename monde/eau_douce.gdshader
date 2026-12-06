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
uniform sampler2D motif_rides : filter_linear_mipmap, repeat_enable;   // rides toutes faites (rides.gd) : r = hauteur, g et b = pente
uniform float taille_motif = 32.0;                 // côté du motif dans le monde (m), comme rides.TUILE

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

void fragment() {
	// Défilement dans le sens du courant (technique des cartes de flux) : deux motifs décalés d'une
	// demi-période se relaient, chacun emporté par le courant puis remis à zéro quand il est invisible.
	// Motif lu partout (hors de tout « if » : les mipmaps ont besoin des points voisins), effacé où l'eau dort.
	float vitesse = length(flot);
	float t0 = fract(TIME / periode);
	float t1 = fract(TIME / periode + 0.5);
	vec2 p0 = lieu - flot * t0 * periode;
	vec2 p1 = lieu - flot * t1 * periode + vec2(3.7, 1.9);
	float poids = abs(2.0 * t0 - 1.0);               // 1 quand le motif 0 se remet à zéro : on voit alors le 1
	vec3 r0 = texture(motif_rides, p0 / taille_motif).rgb;   // hauteur et pente des rides, toutes faites (rides.gd)
	vec3 r1 = texture(motif_rides, p1 / taille_motif).rgb;
	vec3 r = mix(r0, r1, poids);
	float visible = smoothstep(0.02, 0.4, vitesse);  // eau presque immobile (lacs) : rien
	float motif = mix(0.5, r.r, visible);
	vec2 pente = (r.gb - 0.5) * 2.0 * visible;       // pente (par mètre) : les reflets bougent aussi
	ALBEDO = mix(couleur, couleur_mer, part_mer) * (1.0 + force_motif * (motif - 0.5) * 2.0);   // vers la teinte de la mer près de l'embouchure ; rides
	ROUGHNESS = mix(0.12, 0.18, part_mer);         // surface calme : reflets (un peu moins près de la mer)
	NORMAL = normalize(NORMAL + (VIEW_MATRIX * vec4(-pente.x, 0.0, -pente.y, 0.0)).xyz * 0.15);   // rides : reflets qui bougent
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;                          // vue d'en dessous
	}
}
