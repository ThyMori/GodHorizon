// Touffes d'herbe en formes simples (1.23.0, monde/herbe.gd) : couleur de la touffe (données de l'instance,
// déjà linéaire) × clarté du point (couleur des sommets : sombre au pied, clair à la pointe) ; balancement
// au vent (plus fort en haut) ; touffes rétrécies avant la limite de l'herbe (pas de bord net).
shader_type spatial;
render_mode cull_disabled, specular_disabled;   // brins vus des deux côtés ; pas de reflet

uniform float fin = 60.0;                   // distance (m) où l'herbe s'arrête
uniform float vent = 0.5;                   // force du vent (0 calme à 1 tempête)

varying vec3 teinte;                        // couleur de ce point

void vertex() {
	vec3 pied = MODEL_MATRIX[3].xyz;        // pied de la touffe dans le monde
	float d = distance(pied.xz, CAMERA_POSITION_WORLD.xz);   // distance au regard
	VERTEX *= 1.0 - smoothstep(fin - 15.0, fin, d);           // rapetisse puis disparaît au loin
	float phase = INSTANCE_CUSTOM.a * 6.2832 + pied.x * 0.15 + pied.z * 0.11;   // chaque touffe à son rythme
	float h = VERTEX.y;                     // hauteur du point dans la touffe (0 au pied)
	VERTEX.x += sin(TIME * 1.6 + phase) * 0.12 * vent * h * h;   // la pointe ploie, le pied reste
	VERTEX.z += cos(TIME * 1.3 + phase) * 0.06 * vent * h * h;
	teinte = INSTANCE_CUSTOM.rgb * COLOR.rgb; // couleur de la plante × couleur du point (clarté en gris ; cep : bois et feuilles)
}

void fragment() {
	ALBEDO = teinte;                        // couleur
	ROUGHNESS = 0.9;                        // mat
}
