// Eau douce en greybox (lacs) : surface plate au niveau du lac, gris-bleu un peu brillant,
// abaissée selon la courbure de la Terre comme le sol (même réglage « courbure »).
shader_type spatial;
render_mode cull_disabled;                         // vue aussi d'en dessous (en plongée)

uniform vec3 couleur : source_color = vec3(0.22, 0.32, 0.36);   // eau dormante, un peu plus verte que la mer
uniform float rayon_terre = 6371000.0;             // rayon de la Terre (m)
uniform bool courbure = true;                      // même réglage que le sol et la mer

void vertex() {
	vec3 p = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; // position dans le monde
	if (courbure) {
		vec2 d = p.xz - CAMERA_POSITION_WORLD.xz;    // écart horizontal à la caméra
		VERTEX.y -= dot(d, d) / (2.0 * rayon_terre); // la Terre est ronde
	}
}

void fragment() {
	ALBEDO = couleur;
	ROUGHNESS = 0.12;                              // surface calme : reflets
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;                          // vue d'en dessous
	}
}
