// Eau des rivières, ruisseaux et lacs : surface sombre et lisse qui reflète le ciel.
// Les rivières coulent : leurs rides glissent vers l'aval (sens donné par OpenStreetMap, rangé dans la
// couleur des sommets par terrain.gd), avec des traînées plus claires. Les lacs restent presque immobiles.
// Opaque : moins coûteux que l'eau transparente de la mer.
shader_type spatial;
// Reflets nets.
render_mode specular_schlick_ggx;

uniform vec3 couleur : source_color = vec3(0.05, 0.08, 0.07);   // eau douce un peu verte, chargée
uniform sampler2D rides : filter_linear_mipmap, repeat_enable;    // bruit en relief (le même que le sol)
uniform float force_rides = 0.12;                                 // hauteur des rides
uniform float vitesse = 0.6;                                      // vitesse du courant (mètres par seconde environ)
uniform float niveau_mer = 0.0;                                   // marée réelle (m) : les estuaires montent avec elle

varying vec3 position_monde;   // position du point dans le monde
varying vec3 courant;          // x, z = sens du courant ; troisième valeur = 1 si l'eau coule

void vertex() {
	// Estuaire (eau à moins de 3 m d'altitude) : à marée haute, la mer remonte la rivière jusqu'à son niveau.
	if (VERTEX.y < 3.0 && VERTEX.y < niveau_mer) {
		VERTEX.y = niveau_mer - 0.03;
	}
	position_monde = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	courant = vec3(COLOR.r * 2.0 - 1.0, COLOR.b, COLOR.g * 2.0 - 1.0);   // (x, coule ?, z)
}

// Rides emportées par le courant : deux couches décalées d'une demi-période, mélangées pour que
// le motif ne s'étire jamais trop (technique dite « flow map »).
vec2 rides_qui_coulent(vec2 p, vec2 sens, float echelle) {
	float t = TIME * 0.25;
	float phase_a = fract(t);
	float phase_b = fract(t + 0.5);
	vec2 a = texture(rides, p * echelle - sens * phase_a * vitesse * echelle * 4.0).rg * 2.0 - 1.0;
	vec2 b = texture(rides, p * echelle - sens * phase_b * vitesse * echelle * 4.0 + 0.5).rg * 2.0 - 1.0;
	float poids = abs(phase_a * 2.0 - 1.0);                        // passe d'une couche à l'autre en douceur
	return mix(a, b, poids);
}

void fragment() {
	vec2 sens = normalize(courant.xz + vec2(0.0001)) * courant.y;  // (0, 0) pour un lac
	vec2 p = position_monde.xz;
	vec2 r = rides_qui_coulent(p, sens, 0.15) + rides_qui_coulent(p, sens, 0.37) * 0.6;
	// Lac ou eau sans courant connu : petites rides qui dérivent lentement.
	vec2 calme = texture(rides, p * 0.15 + TIME * vec2(0.02, 0.01)).rg * 2.0 - 1.0;
	r = mix(calme, r, courant.y);
	vec3 nd = normalize(vec3(r.x * force_rides, 1.0, r.y * force_rides));
	NORMAL = normalize((VIEW_MATRIX * vec4(nd, 0.0)).xyz);         // convertie pour la caméra
	// Traînées d'écume légère dans le courant.
	float trainee = smoothstep(0.55, 0.9, length(r)) * courant.y * 0.25;
	ALBEDO = mix(couleur, vec3(0.45, 0.5, 0.5), trainee);
	ROUGHNESS = mix(0.04, 0.3, trainee);                           // presque un miroir, sauf l'écume
	SPECULAR = 0.6;
}
