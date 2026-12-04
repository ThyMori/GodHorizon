// Oiseaux et chauves-souris (faune.gd) : un même petit modèle (corps et deux ailes), dessiné
// par centaines d'un coup (MultiMesh). Les ailes battent dans le shader, sans calcul pour le processeur.
// Données propres à chaque oiseau (INSTANCE_CUSTOM) : x = décalage du battement (0 à 1),
// y = battements par seconde, z = vol plané (1 = ailes immobiles), w = espèce / 8.
// Couleur des points du modèle : r = 1 sur les ailes, g = 1 au bout des ailes.
shader_type spatial;
render_mode cull_disabled, diffuse_burley;

// Couleurs par espèce : mouette, corbeau, étourneau, chauve-souris.
const vec3 CORPS[4] = vec3[4](vec3(0.90, 0.90, 0.88), vec3(0.03, 0.03, 0.035), vec3(0.07, 0.06, 0.06), vec3(0.12, 0.09, 0.07));
const vec3 AILES[4] = vec3[4](vec3(0.60, 0.63, 0.66), vec3(0.03, 0.03, 0.035), vec3(0.08, 0.07, 0.07), vec3(0.10, 0.08, 0.07));
const vec3 BOUTS[4] = vec3[4](vec3(0.04, 0.04, 0.04), vec3(0.03, 0.03, 0.035), vec3(0.08, 0.07, 0.07), vec3(0.10, 0.08, 0.07));

varying vec3 couleur;

void vertex() {
	float aile = abs(VERTEX.x);                                       // distance au corps (0 à 0,5)
	float battement = sin((TIME * INSTANCE_CUSTOM.y + INSTANCE_CUSTOM.x) * 6.2832);
	float plane = INSTANCE_CUSTOM.z;
	VERTEX.y += battement * (1.0 - plane) * aile * 0.9 + plane * aile * 0.12;   // en planant : ailes un peu relevées
	int espece = int(INSTANCE_CUSTOM.w * 8.0 + 0.5);
	espece = clamp(espece, 0, 3);
	couleur = mix(CORPS[espece], AILES[espece], COLOR.r);
	couleur = mix(couleur, BOUTS[espece], COLOR.g);
}

void fragment() {
	ALBEDO = pow(couleur, vec3(2.2));                                // couleurs choisies à l'œil (sRGB) → linéaires
	ROUGHNESS = 0.9;
}
