// Carte : colore les tuiles d'altitude (un nombre en mètres par point) comme une carte en relief.
// Mer en bleu selon la profondeur, terre du vert au brun puis au blanc selon l'altitude,
// et un ombrage venu du nord-ouest pour faire ressortir les reliefs.
shader_type canvas_item;

uniform float metres_par_point = 100.0;   // distance réelle entre deux points de la tuile
uniform float exageration = 3.0;          // relief exagéré pour mieux le voir

// Couleur de la terre selon l'altitude (mètres).
vec3 couleur_terre(float h) {
	vec3 c = mix(vec3(0.36, 0.52, 0.30), vec3(0.62, 0.66, 0.42), smoothstep(0.0, 250.0, h));  // plaine verte puis collines
	c = mix(c, vec3(0.60, 0.50, 0.36), smoothstep(250.0, 900.0, h));                         // moyenne montagne brune
	c = mix(c, vec3(0.52, 0.46, 0.42), smoothstep(900.0, 2200.0, h));                        // haute montagne grise
	return mix(c, vec3(0.96, 0.96, 0.98), smoothstep(2400.0, 3200.0, h));                    // neiges éternelles
}

void fragment() {
	float h = texture(TEXTURE, UV).r;                                     // altitude du point
	vec2 px = TEXTURE_PIXEL_SIZE;                                         // taille d'un point de la tuile
	float dx = texture(TEXTURE, UV + vec2(px.x, 0.0)).r - texture(TEXTURE, UV - vec2(px.x, 0.0)).r;  // pente est-ouest
	float dy = texture(TEXTURE, UV + vec2(0.0, px.y)).r - texture(TEXTURE, UV - vec2(0.0, px.y)).r;  // pente nord-sud
	vec3 n = normalize(vec3(-dx * exageration, -dy * exageration, 2.0 * metres_par_point));        // orientation du sol
	float ombre = clamp(dot(n, normalize(vec3(-1.0, -1.0, 1.4))), 0.0, 1.0);   // lumière venue du nord-ouest
	vec3 c;
	if (h <= 0.0) {
		c = mix(vec3(0.30, 0.48, 0.62), vec3(0.10, 0.20, 0.34), smoothstep(0.0, 120.0, -h));  // mer claire près des côtes, foncée au large
	} else {
		c = couleur_terre(h) * (0.45 + 0.75 * ombre);                     // terre ombrée
	}
	COLOR = vec4(c, 1.0);
}
