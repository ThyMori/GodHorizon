// Feuillage des arbres : couleur de l'espèce, teinte propre à chaque arbre, balancement au vent.
shader_type spatial;
// Positions en coordonnées du monde : le vent souffle dans le même sens pour tous les arbres, quelle que soit leur rotation.
render_mode diffuse_burley, world_vertex_coords;

uniform vec3 couleur : source_color = vec3(0.16, 0.30, 0.10); // couleur de base des feuilles
uniform float force_vent = 0.004;                              // amplitude du balancement
uniform vec2 direction_vent = vec2(1.0, 0.6);                  // vers où souffle le vent (x, z)

void vertex() {
	vec3 origine = MODEL_MATRIX[3].xyz;                                     // pied de cet arbre dans le monde
	float v = sin(TIME * 1.3 + origine.x * 0.21 + origine.z * 0.17);        // chaque arbre a son propre rythme
	float hauteur = VERTEX.y - origine.y;                                   // hauteur du point au-dessus du pied
	float souplesse = hauteur * hauteur;                                    // le haut bouge plus que le bas
	vec2 sens = normalize(direction_vent) * (0.5 + 0.5 * v);                // penche avec le vent, avec des à-coups
	VERTEX.x += sens.x * force_vent * souplesse;
	VERTEX.z += sens.y * force_vent * souplesse;
}

void fragment() {
	ALBEDO = couleur * COLOR.rgb;     // COLOR contient la teinte propre à l'arbre
	ROUGHNESS = 0.85;                 // feuilles assez mates
	BACKLIGHT = couleur * 0.5;        // la lumière traverse un peu les feuilles
}
