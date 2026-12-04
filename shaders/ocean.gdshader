// Océan : surface animée par des vagues de Gerstner (les vagues "réalistes"
// où l'eau monte, avance et redescend en formant des crêtes pointues).
shader_type spatial;
// Mélange transparent, écrit la profondeur, éclairage réaliste (reflets du ciel).
render_mode blend_mix, depth_draw_always, cull_back, diffuse_burley, specular_schlick_ggx;

// Couleur de l'eau profonde (loin du fond).
uniform vec3 couleur_profonde : source_color = vec3(0.02, 0.10, 0.18);
// Couleur de l'eau peu profonde (près de la plage).
uniform vec3 couleur_claire : source_color = vec3(0.06, 0.38, 0.40);
// Couleur des crêtes, plus claire (la lumière traverse le haut des vagues).
uniform vec3 couleur_crete : source_color = vec3(0.10, 0.32, 0.38);
// Couleur de l'écume au bord du rivage.
uniform vec3 couleur_ecume : source_color = vec3(0.92, 0.96, 0.96);
// Épaisseur d'eau (en mètres) au-delà de laquelle on ne voit plus le fond.
uniform float profondeur_transparence = 7.0;
// Épaisseur d'eau (en mètres) sur laquelle l'écume apparaît au rivage.
uniform float largeur_ecume = 0.9;
// Chaque vague : direction x, direction z, raideur (0 à 1), longueur d'onde en mètres.
// Longueurs choisies sans rapport simple entre elles, pour que le motif ne se répète pas.
uniform vec4 vague_a = vec4(1.0, 0.3, 0.13, 63.0);
uniform vec4 vague_b = vec4(0.55, 1.0, 0.11, 37.3);
uniform vec4 vague_c = vec4(-0.6, 0.75, 0.09, 23.7);
uniform vec4 vague_d = vec4(-0.95, 0.15, 0.06, 29.1);
uniform vec4 vague_e = vec4(0.9, -0.45, 0.07, 17.9);
// Houle réelle (envoyée par ambiance.gd) : direction où elle va (radians), facteurs de longueur et de raideur.
uniform float angle_houle = 0.2915;
uniform float longueur_houle = 1.0;
uniform float raideur_houle = 1.0;
// Mer du vent (vagues C, D, E) : direction où va le vent (radians) et facteur de raideur.
uniform float angle_vent = 2.245;
uniform float raideur_vent = 1.0;
// Taille des « trains de vagues » : zones où la houle est plus forte, d'autres plus calmes.
uniform float taille_trains = 180.0;
// Force des petites rides de surface (0 = eau lisse).
uniform float force_rides = 0.35;
// Taille des rides : 0,08 = le motif se répète tous les 12,5 m.
uniform float echelle_rides = 0.08;
// Image de rides (bruit converti en relief), fabriquée par Godot dans la scène.
uniform sampler2D carte_rides : filter_linear_mipmap, repeat_enable;
// Distance (en mètres) à laquelle la houle s'est complètement aplatie.
uniform float distance_fondu_vagues = 400.0;
// Rayon (en mètres) du trou au centre : sert à la mer lointaine, qui ne
// doit pas se dessiner sous la mer proche. 0 = pas de trou.
uniform float rayon_trou = 0.0;
// Image de profondeur de la scène : sert à savoir quelle épaisseur d'eau on traverse.
uniform sampler2D texture_profondeur : hint_depth_texture, filter_linear_mipmap;

// Position du point dans le monde, transmise du calcul des sommets au calcul des pixels.
// Carte d'occupation du sol (rivières et lacs), fournie par scripts/occupation.gd.
#include "res://shaders/occupation.gdshaderinc"

varying vec3 position_monde;
// Orientation de la surface (normale) dans le monde, transmise de même.
varying vec3 normale_monde;
// Hauteur de la vague à cet endroit (pour éclaircir les crêtes).
varying float hauteur_vague;
// 1 au-dessus d'une rivière ou d'un lac (et de leurs berges), 0 en pleine mer.
varying float calme;

// Part d'eau douce autour d'un point (de 0 à 1) : le point et 8 voisins jusqu'à 12 m.
// Au-dessus des rivières et des lacs, la mer devient plate au niveau 0, juste sous l'eau douce
// dessinée par terrain.gd : plus de houle dans le Léguer ni de marche avec la mer au loin.
float part_eau_douce(vec2 p) {
	float n = 0.0;                                       // nombre de points d'eau douce trouvés
	for (int j = -1; j <= 1; j++) {
		for (int i = -1; i <= 1; i++) {
			if (classe_sol(p + vec2(float(i), float(j)) * 12.0) == SOL_EAU) {
				n += 1.0;                                // un point de plus dans l'eau douce
			}
		}
	}
	return smoothstep(0.0, 3.0, n);                      // calme complet dès 3 points sur 9
}

// Variation lente de la force d'une vague selon l'endroit et le temps (entre 0,5 et 1,3).
float train(vec2 p, vec2 dir, float decalage) {
	float f = dot(p, normalize(dir)) / taille_trains + TIME * 0.04 + decalage; // phase lente du train
	return 0.9 + 0.4 * sin(f) * sin(f * 0.61 + decalage * 2.3);                // deux ondes lentes mêlées
}

// Tourne une direction (x, z) d'un angle donné (radians).
vec2 tourner(vec2 v, float a) {
	return mat2(vec2(cos(a), sin(a)), vec2(-sin(a), cos(a))) * normalize(v);
}

// Grande houle (vagues A et B) : orientée, allongée et dimensionnée comme la houle réelle.
vec4 houle(vec4 vague, float m) {
	float a = angle_houle - atan(vague_a.y, vague_a.x);   // rotation qui aligne la vague A sur la houle réelle
	return vec4(tourner(vague.xy, a), vague.z * m * raideur_houle, vague.w * longueur_houle);
}

// Mer du vent (vagues C, D et E) : orientée et creusée selon le vent réel.
vec4 mer_vent(vec4 vague, float m) {
	float a = angle_vent - atan(vague_c.y, vague_c.x);    // rotation qui aligne la vague C sur le vent
	return vec4(tourner(vague.xy, a), vague.z * m * raideur_vent, vague.w);
}

// Calcule le déplacement d'un point par une vague de Gerstner,
// et cumule les deux directions de la pente pour en déduire la normale.
vec3 gerstner(vec4 vague, vec2 p, inout vec3 tangente, inout vec3 binormale) {
	float k = 2.0 * PI / vague.w;              // nombre d'onde : combien de vagues par mètre
	float c = sqrt(9.8 / k);                   // vitesse de la vague en eau profonde (physique réelle)
	vec2 d = normalize(vague.xy);              // direction de la vague, ramenée à une longueur de 1
	float f = k * (dot(d, p) - c * TIME);      // phase : où en est la vague à cet endroit et à cet instant
	float s = vague.z;                         // raideur de la vague
	float a = s / k;                           // hauteur (amplitude) déduite de la raideur
	// Pente le long de l'axe x (dérivée du déplacement).
	tangente += vec3(-d.x * d.x * s * sin(f), d.x * s * cos(f), -d.x * d.y * s * sin(f));
	// Pente le long de l'axe z.
	binormale += vec3(-d.x * d.y * s * sin(f), d.y * s * cos(f), -d.y * d.y * s * sin(f));
	// Déplacement : l'eau avance vers la crête et monte, ce qui pointe les crêtes.
	return vec3(d.x * a * cos(f), a * sin(f), d.y * a * cos(f));
}

// Vrai si la mer peut se montrer ici : côté mer du trait de côte (ou à moins de 10 m), sur les plages,
// rochers et marais du bord, sur l'eau douce (mer calme cachée dessous), ou là où le sol n'est pas connu.
bool mer_permise(vec2 p) {
	int c = classe_sol(p);
	if (c == SOL_MER || c == SOL_INCONNU || c == SOL_EAU || c == SOL_SABLE || c == SOL_ROCHE || c == SOL_ZONE_HUMIDE) {
		return true;
	}
	return classe_sol(p + vec2(10.0, 0.0)) == SOL_MER || classe_sol(p - vec2(10.0, 0.0)) == SOL_MER
		|| classe_sol(p + vec2(0.0, 10.0)) == SOL_MER || classe_sol(p - vec2(0.0, 10.0)) == SOL_MER;
}

void vertex() {
	vec3 p = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; // position du sommet dans le monde
	vec3 t = vec3(1.0, 0.0, 0.0);                    // pente le long de x, au départ à plat
	vec3 b = vec3(0.0, 0.0, 1.0);                    // pente le long de z, au départ à plat
	float d = distance(p.xz, CAMERA_POSITION_WORLD.xz); // distance horizontale à la caméra
	// 1 près de la caméra, 0 au loin : la houle s'aplatit avec la distance (bord invisible).
	float att = 1.0 - smoothstep(distance_fondu_vagues * 0.4, distance_fondu_vagues, d);
	calme = part_eau_douce(p.xz);                    // rivière ou lac ici : pas de vagues
	att *= 1.0 - calme;                              // la houle disparaît au-dessus de l'eau douce
	// Chaque vague est affaiblie au loin (att) et varie d'un endroit à l'autre (train).
	vec3 dep = gerstner(houle(vague_a, att * train(p.xz, vec2(0.3, -1.0), 0.0)), p.xz, t, b);    // grande houle
	dep += gerstner(houle(vague_b, att * train(p.xz, vec2(1.0, 0.2), 1.7)), p.xz, t, b);         // houle croisée
	dep += gerstner(mer_vent(vague_c, att * train(p.xz, vec2(-0.7, 0.7), 3.1)), p.xz, t, b);     // vagues du vent
	dep += gerstner(mer_vent(vague_d, att * train(p.xz, vec2(0.6, 0.8), 4.4)), p.xz, t, b);      // vagues de travers
	dep += gerstner(mer_vent(vague_e, att * train(p.xz, vec2(-0.2, 1.0), 5.9)), p.xz, t, b);     // clapot
	VERTEX += dep;                                   // déplace le sommet (l'océan n'est jamais tourné)
	normale_monde = normalize(cross(b, t));          // normale = perpendiculaire aux deux pentes
	NORMAL = normale_monde;                          // normale utilisée par l'éclairage
	position_monde = p + dep;                        // position finale, pour le calcul des pixels
	hauteur_vague = dep.y;                           // hauteur au-dessus du niveau moyen
}

void fragment() {
	vec2 p = position_monde.xz;                         // position horizontale du pixel dans le monde
	// Mer lointaine : on n'y dessine rien là où la mer proche est déjà présente.
	if (rayon_trou > 0.0 && distance(p, CAMERA_POSITION_WORLD.xz) < rayon_trou) {
		discard;                                        // abandonne ce pixel
	}
	// Trait de côte : la mer n'apparaît que là où OpenStreetMap la place (plus de mer dans un polder
	// ni dans un creux sous le niveau 0 à l'intérieur des terres).
	if (!mer_permise(p)) {
		discard;
	}
	// Deux couches de rides qui dérivent dans des sens différents : jamais le même motif.
	vec2 uv1 = p * echelle_rides + TIME * vec2(0.012, 0.007);
	vec2 uv2 = p * echelle_rides * 1.7 + TIME * vec2(-0.009, 0.011);
	vec2 r1 = texture(carte_rides, uv1).rg * 2.0 - 1.0; // pente des rides, couche 1 (de -1 à 1)
	vec2 r2 = texture(carte_rides, uv2).rg * 2.0 - 1.0; // pente des rides, couche 2
	float distance_vue = -VERTEX.z;                     // distance entre la caméra et ce pixel
	// Les rides s'effacent au loin pour éviter le scintillement.
	vec2 g = (r1 + r2) * force_rides * (1.0 - smoothstep(60.0, 400.0, distance_vue)) * (1.0 - 0.7 * calme);  // rides plus douces sur l'eau douce
	vec3 n = normalize(normale_monde + vec3(g.x, 0.0, g.y));   // normale avec rides, dans le monde
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);      // convertie dans le repère de la caméra

	float prof = texture(texture_profondeur, SCREEN_UV).r;     // profondeur de ce qu'il y a derrière l'eau
	// Reconstruit la position du fond dans le repère de la caméra.
	vec4 fond = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, prof, 1.0);
	fond.xyz /= fond.w;                                        // passage en coordonnées réelles
	float epaisseur = max(-fond.z - distance_vue, 0.0);        // épaisseur d'eau traversée par le regard
	float t = clamp(epaisseur / profondeur_transparence, 0.0, 1.0); // 0 = très peu d'eau, 1 = eau profonde
	vec3 couleur = mix(couleur_claire, couleur_profonde, t);   // turquoise près du bord, bleu sombre au large
	couleur = mix(couleur, couleur_crete, smoothstep(0.3, 2.0, hauteur_vague) * t); // crêtes plus claires au large
	float ecume = (1.0 - smoothstep(0.0, largeur_ecume, epaisseur)) * (1.0 - calme);  // écume là où l'eau est mince, pas sur l'eau douce
	ecume *= 0.6 + 0.4 * sin(TIME * 1.5 + p.x * 0.7 + p.y * 0.5);        // l'écume respire doucement
	ecume = clamp(ecume, 0.0, 1.0);                            // reste entre 0 et 1
	ALBEDO = mix(couleur, couleur_ecume, ecume);               // couleur finale de l'eau
	// Rivage adouci : la mer s'efface quand il reste moins de 60 cm d'eau à la verticale. Sans cela, au loin,
	// la mer plate coupait le sol en grands zigzags (les triangles du terrain lointain font 8 à 16 m).
	vec3 fond_monde = (INV_VIEW_MATRIX * vec4(fond.xyz, 1.0)).xyz;      // fond dans le monde
	float bord = smoothstep(0.0, 0.6, position_monde.y - fond_monde.y); // 0 au rivage, 1 dès 60 cm d'eau
	ALPHA = max(mix(0.45, 1.0, t), ecume) * bord;              // transparente au bord, opaque au large
	ROUGHNESS = mix(0.06, 0.6, ecume);                         // eau brillante, écume mate
	METALLIC = 0.0;                                            // l'eau n'est pas un métal
	SPECULAR = 0.5;                                            // force des reflets (soleil, ciel)
}
