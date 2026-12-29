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
uniform sampler2D masque_cotes : filter_linear, repeat_disable;     // carte terre / mer autour du joueur (blanc = mer)
uniform bool masque_actif = false;                                  // faux : pas encore de carte
uniform vec2 masque_coin = vec2(0.0);                               // coin sud-ouest de la carte, depuis l'origine (latitude, longitude)
uniform float masque_etendue = 0.15;                                // côté de la carte (degrés)
uniform float origine_lat = 45.0;                                   // latitude du point x = 0, z = 0
uniform bool voilier_present = false;                               // vrai : un voilier est tout près (pas de mer dans sa coque)
uniform vec3 voilier = vec3(0.0);                                   // voilier : x, z du milieu, cap (rad)

const float FLOTTAISON[41] = float[41](0.45, 0.45, 0.45, 0.669, 0.846, 0.983, 1.096, 1.192, 1.277, 1.351, 1.414, 1.471, 1.521, 1.564, 1.601, 1.631, 1.655, 1.673, 1.686, 1.694, 1.696, 1.692, 1.68, 1.659, 1.629, 1.588, 1.536, 1.472, 1.396, 1.307, 1.203, 1.076, 0.932, 0.761, 0.558, 0.321, 0.3, 0.45, 0.45, 0.45, 0.45);   // demi-largeur de la flottaison du voilier (m, tous les 0,3025 m)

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
	// Pas de mer sur la terre (trait de côte d'OpenStreetMap) : polders et terres basses restent au sec.
	if (masque_actif) {
		float lat = -monde_xz.y / 111320.0;                       // depuis l'origine, en degrés (le nord est vers -z)
		float lon = monde_xz.x / (111320.0 * max(0.002, cos(radians(origine_lat + lat))));
		vec2 uv = vec2((lon - masque_coin.y) / masque_etendue, (masque_coin.x + masque_etendue - lat) / masque_etendue);
		if (uv.x > 0.0 && uv.y > 0.0 && uv.x < 1.0 && uv.y < 1.0 && texture(masque_cotes, uv).r < 0.5) {
			discard;
		}
	}
	// Pas de mer dans la coque du voilier : demi-largeur de sa flottaison, mesurée sur le modèle (outils/fabriquer_voilier.py, « FLOTTAISON »).
	if (voilier_present) {
		vec2 d = monde_xz - voilier.xy;
		float c = cos(voilier.z);
		float s = sin(voilier.z);
		vec2 l = vec2(c * d.x - s * d.y, s * d.x + c * d.y) / 1.0;   // repère du bateau (-y = avant), ramené à l'échelle 1 du modèle (ECHELLE 1,0)
		float k = (-l.y + 6.05) / 0.3025;                         // numéro de station (0 arrière, 40 étrave)
		if (k > 0.0 && k < 40.0) {
			int i = int(floor(k));
			float demi = mix(FLOTTAISON[i], FLOTTAISON[i + 1], k - float(i));
			if (abs(l.x) < demi + 0.2) {                          // marge (même valeur que MARGE_COQUE de mer.gd) : roulis, tangage et vagues déplacent le bord de la flottaison
				discard;
			}
		}
	}
	ALBEDO = mix(couleur, couleur_crete, clamp(creux * 0.35 + 0.35, 0.0, 1.0));
	ROUGHNESS = 0.18;                                             // un peu brillante
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;                                         // vue d'en dessous (en plongée)
	}
}
