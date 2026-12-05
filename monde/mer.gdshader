// Mer en greybox : vagues réelles près du joueur (mêmes vagues de Gerstner que noyau/vagues.gd,
// réglées par monde/mer.gd d'après l'état réel de la mer), mer plate au loin, abaissée selon la
// courbure de la Terre comme l'horizon lointain. Deux maillages utilisent ce shader :
// la mer proche (« proche » vrai, fine, avec vagues) et la mer lointaine (trouée sous la proche).
shader_type spatial;
render_mode cull_disabled;

uniform vec3 couleur : source_color = vec3(0.20, 0.30, 0.38);       // gris-bleu du creux
uniform vec3 couleur_crete : source_color = vec3(0.42, 0.52, 0.58); // plus clair sur les crêtes
uniform float rayon_terre = 6371000.0;                              // rayon de la Terre (m)
uniform bool courbure = true;                                       // même réglage que horizon.gdshader
uniform bool proche = false;                                        // vrai : mer proche, avec vagues
uniform vec2 centre_proche = vec2(0.0);                             // centre de la mer proche (x, z)
uniform float fondu_debut = 350.0;                                  // les vagues s'effacent de…
uniform float fondu_fin = 560.0;                                    // …à (m du centre)
uniform float trou = 580.0;                                         // mer lointaine : trou carré sous la proche (demi-côté)
uniform int nombre = 0;                                             // nombre de vagues
uniform vec4 vagues[6];                                             // direction x, direction z, amplitude, longueur d'onde
uniform vec4 vagues_b[6];                                           // raideur, phase (rad), -, -

varying float creux;                                                // hauteur de la vague (pour la couleur)
varying vec2 monde_xz;                                              // position dans le monde (pour le trou)

void vertex() {
	vec3 p = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;               // position dans le monde
	monde_xz = p.xz;
	creux = 0.0;
	if (proche) {
		float force = 1.0 - smoothstep(fondu_debut, fondu_fin, max(abs(p.x - centre_proche.x), abs(p.z - centre_proche.y)));
		vec3 d = vec3(0.0);
		vec3 tx = vec3(1.0, 0.0, 0.0);                             // pente le long de x
		vec3 tz = vec3(0.0, 0.0, 1.0);                             // pente le long de z
		for (int i = 0; i < nombre; i++) {
			vec2 dir = vagues[i].xy;
			float a = vagues[i].z * force;
			float k = 6.2831853 / vagues[i].w;
			float q = vagues_b[i].x;
			float th = k * dot(dir, p.xz) - vagues_b[i].y;
			float c = cos(th);
			float s = sin(th);
			d += vec3(q * a * dir.x * c, a * s, q * a * dir.y * c);
			tx += vec3(-q * dir.x * dir.x * k * a * s, dir.x * k * a * c, -q * dir.x * dir.y * k * a * s);
			tz += vec3(-q * dir.x * dir.y * k * a * s, dir.y * k * a * c, -q * dir.y * dir.y * k * a * s);
		}
		VERTEX += d;                                               // le maillage n'est ni tourné ni agrandi
		NORMAL = normalize(cross(tz, tx));
		creux = d.y;
	}
	vec2 e = p.xz - CAMERA_POSITION_WORLD.xz;                      // écart horizontal à la caméra
	if (courbure) {
		VERTEX.y -= dot(e, e) / (2.0 * rayon_terre);              // d² / 2R
	}
}

void fragment() {
	// Mer lointaine : rien sous la mer proche (sinon les deux se mélangent).
	if (!proche && max(abs(monde_xz.x - centre_proche.x), abs(monde_xz.y - centre_proche.y)) < trou) {
		discard;
	}
	ALBEDO = mix(couleur, couleur_crete, clamp(creux * 0.35 + 0.35, 0.0, 1.0));
	ROUGHNESS = 0.18;                                             // un peu brillante
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;                                         // vue d'en dessous (en plongée)
	}
}
