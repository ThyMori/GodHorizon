// Eau des rivières, ruisseaux et lacs : surface sombre et lisse qui reflète le ciel,
// avec de petites rides qui bougent lentement. Opaque (moins coûteux que l'eau transparente de la mer).
shader_type spatial;
// Reflets nets, pas d'ombre propre.
render_mode specular_schlick_ggx;

uniform vec3 couleur : source_color = vec3(0.05, 0.08, 0.07);   // eau douce un peu verte, chargée
uniform sampler2D rides : filter_linear_mipmap, repeat_enable;    // bruit en relief (le même que le sol)
uniform float force_rides = 0.12;                                 // hauteur des rides

varying vec3 position_monde;   // position du point dans le monde

void vertex() {
	position_monde = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	ALBEDO = couleur;
	ROUGHNESS = 0.04;                                              // presque un miroir
	SPECULAR = 0.6;
	// Deux couches de rides qui glissent dans des sens différents.
	vec2 a = texture(rides, position_monde.xz * 0.15 + TIME * vec2(0.02, 0.01)).rg * 2.0 - 1.0;
	vec2 b = texture(rides, position_monde.xz * 0.31 - TIME * vec2(0.015, 0.025)).rg * 2.0 - 1.0;
	vec3 nd = normalize(vec3((a.x + b.x) * force_rides, 1.0, (a.y + b.y) * force_rides));
	NORMAL = normalize((VIEW_MATRIX * vec4(nd, 0.0)).xyz);         // convertie pour la caméra
}
