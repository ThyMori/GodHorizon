// Horizon lointain en greybox : gris selon la pente, effacé là où les morceaux proches sont dessinés,
// et abaissé selon la courbure de la Terre (au loin, le sol « tombe » derrière l'horizon).
shader_type spatial;
render_mode cull_disabled;                // vu de dessous aussi : là où la nappe passe au-dessus du sol proche, on voit du gris, pas le ciel

uniform vec3 couleur : source_color = vec3(0.46, 0.46, 0.44);       // gris du sol (même que grille.gdshader)
uniform vec3 couleur_pente : source_color = vec3(0.30, 0.30, 0.29); // gris des pentes raides
uniform vec4 zone_proche = vec4(0.0);    // carré des morceaux proches (x min, z min, x max, z max)
uniform sampler2D masque : filter_nearest; // un point par morceau de ce carré : rouge = construit (rien de l'horizon dessous)
uniform float taille_morceau = 256.0;    // côté d'un morceau proche (m)
uniform float rayon_terre = 6371000.0;   // rayon de la Terre (m)
uniform bool courbure = true;            // vrai = sol abaissé selon la distance (Terre ronde)
#include "res://monde/sol_reel.gdshaderinc"   // mêmes couleurs du sol réel que les morceaux proches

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
	vec3 base = couleur_sol_reel(pos_monde.xz, couleur);           // couleur du sol réel (gris si inconnu), avant le discard (dérivées)
	// Sur un morceau proche déjà construit : c'est lui qu'on voit, pas l'horizon.
	if (pos_monde.x > zone_proche.x && pos_monde.z > zone_proche.y && pos_monde.x < zone_proche.z && pos_monde.z < zone_proche.w) {
		ivec2 k = ivec2(floor((pos_monde.xz - zone_proche.xy) / taille_morceau));   // quel morceau
		if (texelFetch(masque, k, 0).r > 0.5) {
			discard;
		}
	}
	float raide = smoothstep(0.75, 0.55, abs(normale_monde.y));     // vu de dessous : même gris           // 0 = plat, 1 = pente forte
	ALBEDO = avec_neige(mix(base, base * (couleur_pente / couleur), raide), pos_monde.y, abs(normale_monde.y));   // (1.50.0) neige au sol
	ROUGHNESS = 0.95;
}
