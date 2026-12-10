// Sol en greybox : aplats de couleur du sol réel (sol_reel.gdshaderinc ; gris là où rien n'est connu), un quadrillage tous les 10 m (trait fin) et tous les 100 m (trait marqué)
// pour juger les distances, pentes raides un peu plus sombres pour lire le relief.
shader_type spatial;
render_mode cull_disabled;                         // les jupes des morceaux sont vues des deux côtés

uniform vec3 couleur : source_color = vec3(0.46, 0.46, 0.44);   // gris du sol
uniform vec3 couleur_pente : source_color = vec3(0.30, 0.30, 0.29); // gris des pentes raides
uniform float force_traits = 0.4;                  // assombrissement des traits
uniform float rayon_terre = 6371000.0;             // rayon de la Terre (m)
uniform sampler2DArray detail_sol : filter_linear_mipmap_anisotropic, repeat_enable;   // (1.63.0) 0 herbe, 1 terre, 2 gravier (routes, villes), 3 roche, 4 sable (monde/textures, niveaux de gris)
uniform float detail_force = 1.0;                  // (1.63.0) 0 : sans texture (commande textures non)
uniform float detail_fin = 90.0;                   // (1.63.0) distance (m) où la texture a disparu (profil « textures_sol »)
uniform bool courbure = true;                      // même réglage que horizon.gdshader et mer.gdshader
#include "res://monde/sol_reel.gdshaderinc"          // couleurs du sol réel (forêts, champs, routes…)

varying vec3 pos_monde;                            // position du point dans le monde
varying vec3 normale_monde;                        // orientation du sol dans le monde
varying float distance_vue;                        // (1.63.0) distance à la caméra (m)

void vertex() {
	pos_monde = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;          // du morceau vers le monde
	normale_monde = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	distance_vue = -(MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).z;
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
	// (1.63.0) Texture de détail du sol selon la couleur (la classe OSM n'arrive pas jusqu'ici) : vert = herbe, gris = gravier
	// (routes, villes), jaune clair = sable, brun = terre, pente raide = roche. Deux lectures à deux échelles (3 m et 17 m)
	// multipliées : pas de motif répété. Dérivées hors « if », aucune lecture au-delà de detail_fin.
	float mx = max(base.r, max(base.g, base.b));
	float sat = (mx - min(base.r, min(base.g, base.b))) / max(mx, 0.001);
	float vert = (base.g - max(base.r, base.b)) / max(base.g, 0.001);
	float lum = dot(base, vec3(0.3, 0.59, 0.11));
	float couche = raide > 0.5 ? 3.0 : (vert > 0.08 ? 0.0 : (sat < 0.2 ? 2.0 : (lum > 0.45 && base.b < base.r * 0.75 ? 4.0 : 1.0)));
	vec2 plan = raide > 0.5 ? vec2(pos_monde.x + pos_monde.z, pos_monde.y) : pos_monde.xz;
	vec2 uv1 = plan / 3.0;
	vec2 uv2 = vec2(plan.x * 0.8 - plan.y * 0.6, plan.x * 0.6 + plan.y * 0.8) / 17.0;   // tournée : les deux motifs ne s'alignent jamais
	vec2 d1x = dFdx(uv1); vec2 d1y = dFdy(uv1);
	vec2 d2x = dFdx(uv2); vec2 d2y = dFdy(uv2);
	if (distance_vue < detail_fin && detail_force > 0.0) {
		float fondu = (1.0 - smoothstep(0.45 * detail_fin, detail_fin, distance_vue)) * detail_force;
		vec3 t = textureGrad(detail_sol, vec3(uv1, couche), d1x, d1y).rgb * textureGrad(detail_sol, vec3(uv2, couche), d2x, d2y).rgb * 2.25;
		c *= mix(vec3(1.0), t, fondu);
	}
	c = avec_neige(c, pos_monde.y, normale_monde.y);             // (1.50.0) neige au sol
	ALBEDO = c * (1.0 - force_traits * t);                       // traits plus sombres
	ROUGHNESS = 0.95;                                            // sol mat
}
