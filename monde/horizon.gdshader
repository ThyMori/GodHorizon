// Horizon lointain en greybox : gris selon la pente, effacé là où les morceaux proches sont dessinés,
// et abaissé selon la courbure de la Terre (au loin, le sol « tombe » derrière l'horizon).
shader_type spatial;
render_mode cull_back;

uniform vec3 couleur : source_color = vec3(0.46, 0.46, 0.44);       // gris du sol (même que grille.gdshader)
uniform vec3 couleur_pente : source_color = vec3(0.30, 0.30, 0.29); // gris des pentes raides
uniform vec4 zone_proche = vec4(0.0);    // carré des morceaux proches (x min, z min, x max, z max) : rien dedans
uniform float rayon_terre = 6371000.0;   // rayon de la Terre (m)
uniform bool courbure = true;            // vrai = sol abaissé selon la distance (Terre ronde)

varying vec3 pos_monde;                   // position dans le monde, avant la courbure
varying vec3 normale_monde;               // orientation du sol

// Abaissement dû à la courbure : d² / (2 R), d = distance horizontale à la caméra.
float chute(vec3 p, vec3 camera) {
	vec2 d = p.xz - camera.xz;
	return dot(d, d) / (2.0 * rayon_terre);
}

void vertex() {
	pos_monde = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;               // du maillage vers le monde
	normale_monde = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	if (courbure) {
		VERTEX.y -= chute(pos_monde, CAMERA_POSITION_WORLD);          // la Terre est ronde
	}
}

void fragment() {
	// Dans le carré des morceaux proches : ce sont eux qu'on voit, pas l'horizon.
	if (pos_monde.x > zone_proche.x && pos_monde.z > zone_proche.y && pos_monde.x < zone_proche.z && pos_monde.z < zone_proche.w) {
		discard;
	}
	float raide = smoothstep(0.75, 0.55, normale_monde.y);           // 0 = plat, 1 = pente forte
	ALBEDO = mix(couleur, couleur_pente, raide);
	ROUGHNESS = 0.95;
}
