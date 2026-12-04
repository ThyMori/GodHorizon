// Océan : surface animée par des vagues de Gerstner (les vagues « réalistes » où l'eau monte,
// avance et redescend en formant des crêtes pointues), réglées sur la mer réelle (ambiance.gd) :
// - A : houle principale, B : deuxième houle (ou houle croisée), C, D, E : mer du vent ;
// - près des côtes (carte des hauteurs du terrain) : les vagues grandissent un peu puis meurent sur
//   la plage, et déferlent là où l'eau devient trop peu profonde pour elles (écume des brisants) ;
// - au large : moutons d'écume sur les crêtes qui se resserrent, selon la force du vent ;
// - l'écume est une dentelle (filaments qui s'épaississent en nappe trouée quand elle est forte) ;
// - tempête : traînées d'écume dans le sens du vent, crêtes blanches, et de temps en temps
//   une vague scélérate (un groupe de vagues bien plus hautes qui traverse la mer) ;
// - l'écume et les rides dérivent avec le courant réel ; la mer monte et descend avec la marée
//   (le nœud est posé à la hauteur de la marée par monde.gd).
shader_type spatial;
// Mélange transparent, écrit la profondeur, éclairage réaliste (reflets du ciel).
render_mode blend_mix, depth_draw_always, cull_back, diffuse_burley, specular_schlick_ggx;

// Couleur de l'eau profonde (loin du fond).
uniform vec3 couleur_profonde : source_color = vec3(0.02, 0.10, 0.18);
// Couleur de l'eau peu profonde (près de la plage).
uniform vec3 couleur_claire : source_color = vec3(0.06, 0.38, 0.40);
// Couleur des crêtes, plus claire (la lumière traverse le haut des vagues).
uniform vec3 couleur_crete : source_color = vec3(0.10, 0.32, 0.38);
// Couleur de l'écume.
uniform vec3 couleur_ecume : source_color = vec3(0.92, 0.96, 0.96);
// Épaisseur d'eau (en mètres) au-delà de laquelle on ne voit plus le fond.
uniform float profondeur_transparence = 7.0;
// Épaisseur d'eau (en mètres) sur laquelle l'écume apparaît au rivage.
uniform float largeur_ecume = 0.9;
// Chaque vague : direction où elle va (x, z), raideur (0 à 1), longueur d'onde en mètres (ambiance.gd).
uniform vec4 vague_a = vec4(1.0, 0.3, 0.13, 63.0);
uniform vec4 vague_b = vec4(0.55, 1.0, 0.11, 37.3);
uniform vec4 vague_c = vec4(-0.6, 0.75, 0.09, 23.7);
uniform vec4 vague_d = vec4(-0.95, 0.15, 0.06, 29.1);
uniform vec4 vague_e = vec4(0.9, -0.45, 0.07, 17.9);
// Hauteur significative de toutes les vagues ensemble (m) : profondeur où elles déferlent.
uniform float hauteur_vagues = 1.0;
// Moutons d'écume au large (0 = vent faible, 1 = vent fort), réglé par ambiance.gd.
uniform float ecume_vent = 0.0;
// Traînées d'écume dans le sens du vent (0 = aucune, 1 = tempête), et direction où va le vent (x, z).
uniform float trainees = 0.0;
uniform vec2 direction_vent = vec2(1.0, 0.0);
// Vague scélérate : direction où elle va (x, z), raideur (0 = aucune), longueur d'onde (m),
// et centre du groupe de vagues dans le monde (x, z), déplacé par ambiance.gd.
uniform vec4 scelerate = vec4(1.0, 0.0, 0.0, 200.0);
uniform vec2 centre_scelerate = vec2(0.0, 0.0);
// Chemin parcouru par le courant depuis le début (m) : l'écume et les rides dérivent avec lui.
uniform vec2 derive_courant = vec2(0.0);
// Taille des « trains de vagues » : zones où la houle est plus forte, d'autres plus calmes.
uniform float taille_trains = 180.0;
// Force des petites rides de surface (0 = eau lisse).
uniform float force_rides = 0.35;
// Taille des rides : 0,08 = le motif se répète tous les 12,5 m.
uniform float echelle_rides = 0.08;
// Image de rides (bruit converti en relief), fabriquée par Godot dans la scène.
uniform sampler2D carte_rides : filter_linear_mipmap, repeat_enable;
// Image de bruit pour dessiner l'écume (taches, filaments), fabriquée par Godot dans la scène.
uniform sampler2D texture_ecume : filter_linear_mipmap, repeat_enable;
// Image de cellules (bruit cellulaire, bords des cellules clairs) : la dentelle de l'écume.
uniform sampler2D texture_dentelle : filter_linear_mipmap, repeat_enable;
// Distance (en mètres) à laquelle la houle s'est complètement aplatie.
uniform float distance_fondu_vagues = 470.0;
// Rayon (en mètres) du trou au centre : sert à la mer lointaine, qui ne
// doit pas se dessiner sous la mer proche. 0 = pas de trou.
uniform float rayon_trou = 0.0;
// Carte des hauteurs du sol autour du joueur (la même que l'herbe, fournie par terrain.gd) :
// sert à connaître la profondeur d'eau sous chaque point de la mer proche.
uniform sampler2D carte_hauteur : filter_nearest, repeat_disable;
uniform vec2 origine_carte = vec2(0.0);    // coin nord-ouest de la carte, en mètres (x, z)
uniform float pas_carte = 4.0;             // mètres entre deux points de la carte
uniform int cote_carte = 193;              // points par côté de la carte
uniform bool carte_prete = false;          // faux tant que le terrain n'a pas fourni sa carte
// Image de profondeur de la scène : sert à savoir quelle épaisseur d'eau on traverse.
uniform sampler2D texture_profondeur : hint_depth_texture, filter_linear_mipmap;

// Carte d'occupation du sol (rivières et lacs, trait de côte), fournie par scripts/occupation.gd.
#include "res://shaders/occupation.gdshaderinc"

// Position du point dans le monde, transmise du calcul des sommets au calcul des pixels.
varying vec3 position_monde;
// Orientation de la surface (normale) dans le monde, transmise de même.
varying vec3 normale_monde;
// Hauteur de la vague à cet endroit (pour éclaircir les crêtes).
varying float hauteur_vague;
// 1 au-dessus d'une rivière ou d'un lac (et de leurs berges), 0 en pleine mer.
varying float calme;
// Resserrement de la surface (1 = à plat, moins de 1 = crête qui se referme : moutons d'écume).
varying float pli;
// Déferlement (0 à 1) : eau trop peu profonde pour la hauteur des vagues.
varying float deferle;
// Position dans la houle principale : (cosinus, sinus) de sa phase (sinus = 1 sur la crête).
varying vec2 phase_houle;
// 1 là où la mer a le droit de se montrer (côté mer du trait de côte), 0 côté terre, en fondu.
varying float permise;

// Part d'eau douce autour d'un point (de 0 à 1) : le point et 8 voisins jusqu'à 12 m.
// Au-dessus des rivières et des lacs, la mer devient plate, juste sous l'eau douce dessinée
// par terrain.gd : plus de houle dans le Léguer ni de marche avec la mer au loin.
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

// Vrai si un sol laisse voir la mer : la mer, les plages, rochers et marais du bord,
// l'eau douce (mer calme cachée dessous), ou un sol inconnu.
bool sol_marin(int c) {
	return c == SOL_MER || c == SOL_INCONNU || c == SOL_EAU || c == SOL_SABLE || c == SOL_ROCHE || c == SOL_ZONE_HUMIDE;
}

// Part de mer autorisée en un point (0 à 1), en fondu : 1 sur un sol marin, puis diminue
// jusqu'à 16 m de lui (8 directions). Calculée aux sommets : le bord est lisse, sans escalier.
float part_permise(vec2 p) {
	if (sol_marin(classe_sol(p))) {
		return 1.0;
	}
	float meilleur = 0.0;
	for (int r = 1; r <= 2; r++) {
		for (int i = 0; i < 8; i++) {
			float a = float(i) * 0.785398;
			vec2 q = p + vec2(cos(a), sin(a)) * float(r) * 8.0;
			if (classe_sol(q) == SOL_MER) {
				meilleur = max(meilleur, 1.0 - float(r - 1) * 0.5);   // 1 à 8 m, 0,5 à 16 m
			}
		}
	}
	return meilleur;
}

// Hauteur du sol (m) en un point, lue dans la carte des hauteurs (bilinéaire), ou -1000 hors de la carte.
float sol_ici(vec2 p) {
	if (!carte_prete) {
		return -1000.0;
	}
	vec2 q = (p - origine_carte) / pas_carte;            // position en points de carte
	if (q.x < 0.0 || q.y < 0.0 || q.x > float(cote_carte - 2) || q.y > float(cote_carte - 2)) {
		return -1000.0;                                  // hors de la carte : on suppose l'eau profonde
	}
	ivec2 i = ivec2(floor(q));
	vec2 f = fract(q);
	float a = texelFetch(carte_hauteur, i, 0).r;
	float b = texelFetch(carte_hauteur, i + ivec2(1, 0), 0).r;
	float c = texelFetch(carte_hauteur, i + ivec2(0, 1), 0).r;
	float d = texelFetch(carte_hauteur, i + ivec2(1, 1), 0).r;
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

// Variation lente de la force d'une vague selon l'endroit et le temps (entre 0,5 et 1,3).
float train(vec2 p, vec2 dir, float decalage) {
	vec2 travers = vec2(-dir.y, dir.x);                  // les trains s'étirent en travers de la vague
	float f = dot(p, normalize(travers + dir * 0.3)) / taille_trains + TIME * 0.04 + decalage;   // phase lente du train
	return 0.9 + 0.4 * sin(f) * sin(f * 0.61 + decalage * 2.3);                // deux ondes lentes mêlées
}

// Calcule le déplacement d'un point par une vague de Gerstner, et cumule les deux directions
// de la pente pour en déduire la normale. « m » affaiblit la vague (loin, eau douce, plage).
// « q » : part du mouvement en avant (1 = crêtes pointues de Gerstner, moins = vague plus ronde).
vec3 gerstner(vec4 vague, float m, float q, vec2 p, inout vec3 tangente, inout vec3 binormale) {
	float k = 2.0 * PI / vague.w;              // nombre d'onde : combien de vagues par mètre
	float c = sqrt(9.8 / k);                   // vitesse de la vague en eau profonde (physique réelle)
	vec2 d = normalize(vague.xy);              // direction de la vague, ramenée à une longueur de 1
	float f = k * (dot(d, p) - c * TIME);      // phase : où en est la vague à cet endroit et à cet instant
	float s = vague.z * m;                     // raideur de la vague
	float a = s / k;                           // hauteur (amplitude) déduite de la raideur
	// Pente le long de l'axe x (dérivée du déplacement).
	tangente += vec3(-d.x * d.x * q * s * sin(f), d.x * s * cos(f), -d.x * d.y * q * s * sin(f));
	// Pente le long de l'axe z.
	binormale += vec3(-d.x * d.y * q * s * sin(f), d.y * s * cos(f), -d.y * d.y * q * s * sin(f));
	// Déplacement : l'eau avance vers la crête et monte, ce qui pointe les crêtes.
	return vec3(d.x * q * a * cos(f), a * sin(f), d.y * q * a * cos(f));
}

void vertex() {
	vec3 p = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; // position du sommet dans le monde (y = niveau de la marée)
	vec3 t = vec3(1.0, 0.0, 0.0);                    // pente le long de x, au départ à plat
	vec3 b = vec3(0.0, 0.0, 1.0);                    // pente le long de z, au départ à plat
	float d = distance(p.xz, CAMERA_POSITION_WORLD.xz); // distance horizontale à la caméra
	// 1 près de la caméra, 0 au loin : la houle s'aplatit avec la distance (bord invisible).
	float att = 1.0 - smoothstep(distance_fondu_vagues * 0.6, distance_fondu_vagues, d);
	calme = part_eau_douce(p.xz);                    // rivière ou lac ici : pas de vagues
	att *= 1.0 - calme;                              // la houle disparaît au-dessus de l'eau douce
	permise = part_permise(p.xz);
	// Profondeur d'eau sous ce point : les vagues grandissent un peu en arrivant sur le fond
	// (moins de 12 m), puis meurent sur la plage ; elles déferlent quand l'eau devient trop mince.
	float profondeur = p.y - sol_ici(p.xz);
	float fond = smoothstep(0.0, 2.5, profondeur) * (1.0 + 0.35 * (1.0 - smoothstep(3.0, 12.0, profondeur)));
	float h = max(hauteur_vagues, 0.2);
	deferle = (1.0 - smoothstep(0.9 * h, 1.8 * h, profondeur)) * smoothstep(0.05, 0.4, profondeur) * (1.0 - calme);
	float m = att * fond;
	// Chaque vague est affaiblie (m) et varie d'un endroit à l'autre (train).
	vec3 dep = gerstner(vague_a, m * train(p.xz, vague_a.xy, 0.0), 1.0, p.xz, t, b);    // houle principale
	dep += gerstner(vague_b, m * train(p.xz, vague_b.xy, 1.7), 1.0, p.xz, t, b);        // deuxième houle
	dep += gerstner(vague_c, m * train(p.xz, vague_c.xy, 3.1), 1.0, p.xz, t, b);        // mer du vent
	dep += gerstner(vague_d, m * train(p.xz, vague_d.xy, 4.4), 1.0, p.xz, t, b);        // vagues de travers
	dep += gerstner(vague_e, m * train(p.xz, vague_e.xy, 5.9), 1.0, p.xz, t, b);        // clapot
	// Vague scélérate : un groupe de deux ou trois vagues énormes, limité dans l'espace (forme en cloche,
	// plus large que long), qui avance avec la houle. Moins pointue (q = 0,5) pour ne pas se retourner.
	if (scelerate.z > 0.0) {
		vec2 ds = normalize(scelerate.xy);
		vec2 r = p.xz - centre_scelerate;                       // position par rapport au centre du groupe
		float long_ = dot(r, ds) / scelerate.w;                 // en longueurs d'onde, dans le sens de la marche
		float large = dot(r, vec2(-ds.y, ds.x)) / (3.0 * scelerate.w);   // en travers (trois fois plus large)
		float enveloppe = exp(-long_ * long_ - large * large);
		dep += gerstner(scelerate, m * enveloppe, 0.5, p.xz, t, b);
	}
	hauteur_vague = dep.y;                           // hauteur au-dessus du niveau moyen (crêtes plus claires)
	// Au-dessus de l'eau douce, la mer reste au plus au niveau 0, cachée sous la rivière
	// (à marée haute, c'est la rivière qui monte, eau_douce.gdshader).
	dep.y -= calme * max(p.y, 0.0);
	VERTEX += dep;                                   // déplace le sommet (l'océan n'est jamais tourné)
	normale_monde = normalize(cross(b, t));          // normale = perpendiculaire aux deux pentes
	NORMAL = normale_monde;                          // normale utilisée par l'éclairage
	position_monde = p + dep;                        // position finale, pour le calcul des pixels
	pli = t.x * b.z - t.z * b.x;                     // surface resserrée (< 1) ou étirée (> 1)
	// Position dans la houle principale : sert à faire courir l'écume des brisants avec les vagues.
	float ka = 2.0 * PI / vague_a.w;
	float fa = ka * (dot(normalize(vague_a.xy), p.xz) - sqrt(9.8 / ka) * TIME);
	phase_houle = vec2(cos(fa), sin(fa));
}

void fragment() {
	vec2 p = position_monde.xz;                         // position horizontale du pixel dans le monde
	// Mer lointaine : on n'y dessine rien là où la mer proche est déjà présente.
	if (rayon_trou > 0.0 && distance(p, CAMERA_POSITION_WORLD.xz) < rayon_trou) {
		discard;                                        // abandonne ce pixel
	}
	// Trait de côte : la mer n'apparaît que du côté mer (fondu sur 16 m, pas d'escalier).
	// La mer lointaine n'a que quatre sommets : elle fait le test à chaque pixel (à 10 m près).
	float part_mer = permise;
	if (rayon_trou > 0.0) {
		part_mer = (sol_marin(classe_sol(p)) || classe_sol(p + vec2(10.0, 0.0)) == SOL_MER || classe_sol(p - vec2(10.0, 0.0)) == SOL_MER
			|| classe_sol(p + vec2(0.0, 10.0)) == SOL_MER || classe_sol(p - vec2(0.0, 10.0)) == SOL_MER) ? 1.0 : 0.0;
	}
	if (part_mer < 0.02) {
		discard;
	}
	// Deux couches de rides qui dérivent dans des sens différents, emportées par le courant.
	vec2 ici = p - derive_courant;
	vec2 uv1 = ici * echelle_rides + TIME * vec2(0.012, 0.007);
	vec2 uv2 = ici * echelle_rides * 1.7 + TIME * vec2(-0.009, 0.011);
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

	// ---------- Écume ----------
	// Dentelle : deux couches de cellules (filaments clairs sur leurs bords) qui dérivent avec le courant,
	// et des taches de bruit pour les nappes. Au loin, une teinte moyenne suffit (sinon ça scintille).
	float proche = 1.0 - smoothstep(150.0, 700.0, distance_vue);
	float dent = max(texture(texture_dentelle, ici * 0.045 + TIME * vec2(0.004, -0.003)).r,
		texture(texture_dentelle, ici * 0.11 - TIME * vec2(0.006, 0.002)).r * 0.92);
	float taches = texture(texture_ecume, ici * 0.05).r * 0.6 + texture(texture_ecume, ici * 0.17 + TIME * vec2(0.006, -0.004)).r * 0.4;
	// Moutons au large : là où la surface se resserre sur les crêtes, et sur le haut des crêtes par vent fort.
	float moutons = (1.0 - smoothstep(0.2, 0.7, pli)) * ecume_vent;
	moutons = max(moutons, ecume_vent * ecume_vent * smoothstep(0.35, 1.0, hauteur_vague / max(hauteur_vagues * 0.5, 0.3)) * 0.8);
	// Brisants : l'écume naît sur la crête qui déferle et s'efface derrière elle (la vague avance, l'écume reste).
	float derriere = mod(1.5707963 - atan(phase_houle.y, phase_houle.x), 6.2831853) / 6.2831853;   // 0 sur la crête, puis grandit
	float brisants = deferle * (0.2 + 0.8 * exp(-derriere * 5.0));
	// Rivage : une frange d'écume qui monte et redescend avec chaque vague (le jet de rive).
	float jet = largeur_ecume * (0.35 + 0.8 * (0.5 + 0.5 * phase_houle.y));
	float rivage = (1.0 - smoothstep(jet * 0.4, jet, epaisseur)) * (1.0 - calme) * 0.85;
	// Tempête : longues traînées d'écume couchées par le vent.
	vec2 sens = normalize(direction_vent + vec2(0.0001));
	vec2 stries_uv = vec2(dot(ici, sens) * 0.004 - TIME * 0.02, dot(ici, vec2(-sens.y, sens.x)) * 0.05);
	float stries = trainees * smoothstep(0.55, 0.78, texture(texture_ecume, stries_uv).r);
	float force = clamp(max(max(moutons, brisants), max(rivage, stries)), 0.0, 1.0);
	// Faible : seulement les filaments. Forte : nappe blanche percée de trous.
	float fils = smoothstep(1.0 - 0.45 * force, 1.07 - 0.45 * force, dent) * min(force * 2.5, 1.0);
	float nappe = smoothstep(1.0 - force, 1.2 - force, taches * 0.65 + dent * 0.35);
	float ecume = clamp(max(fils, nappe), 0.0, 1.0);
	ecume = mix(force * 0.45, ecume, proche) * 0.95;            // au loin : teinte moyenne
	vec3 blanc = couleur_ecume * (0.82 + 0.18 * taches);         // écume un peu inégale (épaisseur, ombre)

	ALBEDO = mix(couleur, blanc, ecume);               // couleur finale de l'eau
	// Rivage adouci : la mer s'efface quand il reste moins de 60 cm d'eau à la verticale. Sans cela, au loin,
	// la mer plate coupait le sol en grands zigzags (les triangles du terrain lointain font 8 à 16 m).
	vec3 fond_monde = (INV_VIEW_MATRIX * vec4(fond.xyz, 1.0)).xyz;      // fond dans le monde
	float bord = smoothstep(0.0, 0.6, position_monde.y - fond_monde.y); // 0 au rivage, 1 dès 60 cm d'eau
	ALPHA = max(mix(0.45, 1.0, t), ecume) * bord * smoothstep(0.02, 0.6, part_mer);   // transparente au bord, opaque au large
	ROUGHNESS = mix(0.06, 0.6, ecume);                         // eau brillante, écume mate
	METALLIC = 0.0;                                            // l'eau n'est pas un métal
	SPECULAR = 0.5;                                            // force des reflets (soleil, ciel)
}
