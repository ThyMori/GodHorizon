// Mer en greybox : plate, gris-bleu, abaissée selon la courbure de la Terre comme l'horizon lointain
// (sinon, au loin, la terre qui « tombe » passerait sous la mer).
shader_type spatial;
render_mode cull_back;

uniform vec3 couleur : source_color = vec3(0.24, 0.34, 0.42);   // gris-bleu
uniform float rayon_terre = 6371000.0;                          // rayon de la Terre (m)
uniform bool courbure = true;                                   // même réglage que horizon.gdshader

void vertex() {
	vec3 p = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;               // position dans le monde
	vec2 d = p.xz - CAMERA_POSITION_WORLD.xz;                      // écart horizontal à la caméra
	if (courbure) {
		VERTEX.y -= dot(d, d) / (2.0 * rayon_terre);              // d² / 2R
	}
}

void fragment() {
	ALBEDO = couleur;
	ROUGHNESS = 0.15;                                             // un peu brillante
}
