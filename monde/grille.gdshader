// Sol en greybox : aplats de couleur du sol réel (sol_reel.gdshaderinc ; gris là où rien n'est connu), un quadrillage tous les 10 m (trait fin) et tous les 100 m (trait marqué)
// pour juger les distances, pentes raides un peu plus sombres pour lire le relief.
shader_type spatial;
render_mode cull_disabled;                         // les jupes des morceaux sont vues des deux côtés

uniform vec3 couleur : source_color = vec3(0.46, 0.46, 0.44);   // gris du sol
uniform vec3 couleur_pente : source_color = vec3(0.30, 0.30, 0.29); // gris des pentes raides
uniform float force_traits = 0.4;                  // assombrissement des traits
uniform float rayon_terre = 6371000.0;             // rayon de la Terre (m)
uniform bool courbure = true;                      // même réglage que horizon.gdshader et mer.gdshader
#include "res://monde/sol_reel.gdshaderinc"          // couleurs du sol réel (forêts, champs, routes…)

varying vec3 pos_monde;                            // position du point dans le monde
varying vec3 normale_monde;                        // orientation du sol dans le monde

void vertex() {
	pos_monde = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;          // du morceau vers le monde
	normale_monde = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	if (courbure) {
		vec2 d = pos_monde.xz - CAMERA_POSITION_WORLD.xz;          // écart horizontal à la caméra
		VERTEX.y -= dot(d, d) / (2.0 * rayon_terre);              // la Terre est ronde (même chute que l'horizon)
	}
}

// Trait d'une grille de pas donné : 1 sur le trait, 0 ailleurs, sans scintillement au loin.
float trait(vec2 p, float pas) {
	vec2 largeur = fwidth(p) * 1.6;                              // un trait ≈ un point et demi d'écran
	vec2 g = abs(fract(p / pas - 0.5) - 0.5) * pas;              // distance au trait le plus proche
	vec2 t = 1.0 - smoothstep(vec2(0.0), largeur, g);            // 1 près du trait
	float fondu = 1.0 - smoothstep(pas * 0.05, pas * 0.25, max(largeur.x, largeur.y)); // trop serré au loin : effacé
	return max(t.x, t.y) * fondu;
}

void fragment() {
	float raide = smoothstep(0.75, 0.55, normale_monde.y);       // 0 = plat, 1 = pente forte (> 55°)
	vec3 base = couleur_sol_reel(pos_monde.xz, couleur);         // couleur du sol réel (gris si inconnu)
	vec3 c = mix(base, base * (couleur_pente / couleur), raide);  // pentes raides plus sombres, dans la même teinte
	float t = max(trait(pos_monde.xz, 10.0) * 0.6, trait(pos_monde.xz, 100.0)); // grilles de 10 m et 100 m
	c = avec_neige(c, pos_monde.y, normale_monde.y);             // (1.50.0) neige au sol
	ALBEDO = c * (1.0 - force_traits * t);                       // traits plus sombres
	ROUGHNESS = 0.95;                                            // sol mat
}
