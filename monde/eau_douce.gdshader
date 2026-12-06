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

varying float part_mer;                            // 1 au contact de la mer : même teinte qu'elle (pas de bord visible)

void vertex() {
	part_mer = COLOR.r;
	// Couleur du point (sol.gd) : r = part de mer (1 au contact de la mer, 0 en amont), g = 1 sous la mer.
	// Près de la mer, la rivière rejoint le niveau de la marée : pas de marche entre les deux eaux.
	VERTEX.y = mix(VERTEX.y, niveau_mer - sous_la_mer * COLOR.g, COLOR.r);
	vec3 p = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; // position dans le monde
	if (courbure) {
		vec2 d = p.xz - CAMERA_POSITION_WORLD.xz;    // écart horizontal à la caméra
		VERTEX.y -= dot(d, d) / (2.0 * rayon_terre); // la Terre est ronde
	}
}

void fragment() {
	ALBEDO = mix(couleur, couleur_mer, part_mer);   // vers la teinte de la mer près de l'embouchure
	ROUGHNESS = mix(0.12, 0.18, part_mer);         // surface calme : reflets (un peu moins près de la mer)
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;                          // vue d'en dessous
	}
}
