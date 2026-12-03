// Feuillage des arbres : couleur de l'espèce, teinte propre à chaque arbre, balancement au vent.
shader_type spatial;
render_mode diffuse_burley;

uniform vec3 couleur : source_color = vec3(0.16, 0.30, 0.10); // couleur de base des feuilles
uniform float force_vent = 0.004;                              // amplitude du balancement

void vertex() {
	vec3 origine = MODEL_MATRIX[3].xyz;                                     // pied de cet arbre dans le monde
	float v = sin(TIME * 1.3 + origine.x * 0.21 + origine.z * 0.17);        // chaque arbre a son propre rythme
	float souplesse = VERTEX.y * VERTEX.y;                                  // le haut bouge plus que le bas
	VERTEX.x += v * force_vent * souplesse;                                 // balancement est-ouest
	VERTEX.z += v * force_vent * 0.6 * souplesse;                           // et un peu nord-sud
}

void fragment() {
	ALBEDO = couleur * COLOR.rgb;     // COLOR contient la teinte propre à l'arbre
	ROUGHNESS = 0.85;                 // feuilles assez mates
	BACKLIGHT = couleur * 0.5;        // la lumière traverse un peu les feuilles
}
