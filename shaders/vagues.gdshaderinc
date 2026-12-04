// Calcul des vagues, partagé par la mer (ocean.gdshader) et les embruns (embruns.gdshader).
// Au large : vagues de Gerstner (houles et mer du vent réelles, réglées par ambiance.gd).
// Près des côtes, là où l'eau devient peu profonde pour une vague (profondeur < sa longueur / 4 environ),
// la vague « sent le fond » :
// - réfraction : ses crêtes tournent pour devenir parallèles au rivage (elles suivent les lignes de même
//   distance à la côte, carte calculée par cote.gd) ;
// - elle ralentit et raccourcit (relation de dispersion, approximation de Fenton) ;
// - elle grandit (levée, conservation de l'énergie) puis déferle quand sa hauteur atteint ~0,8 × la profondeur ;
// - une côte tournée à l'opposé de la houle (abritée) ne reçoit presque rien ;
// - sur le point de déferler, la crête se creuse et se jette en avant : le rouleau.

// Chaque vague : direction où elle va (x, z), raideur (0 à 1), longueur d'onde au large en mètres (ambiance.gd).
uniform vec4 vague_a = vec4(1.0, 0.3, 0.13, 63.0);
uniform vec4 vague_b = vec4(0.55, 1.0, 0.11, 37.3);
uniform vec4 vague_c = vec4(-0.6, 0.75, 0.09, 23.7);
uniform vec4 vague_d = vec4(-0.95, 0.15, 0.06, 29.1);
uniform vec4 vague_e = vec4(0.9, -0.45, 0.07, 17.9);
// Horloge des vagues (s), avancée par ambiance.gd : la même que celle du voilier (houle.gd), qui monte
// et descend ainsi avec les vagues qu'on voit (le TIME de Godot n'est pas lisible depuis les scripts).
uniform float temps_vagues = 0.0;
// Hauteur significative de toutes les vagues ensemble (m) : sert quand la côte est inconnue.
uniform float hauteur_vagues = 1.0;
// Taille des « trains de vagues » : zones où la houle est plus forte, d'autres plus calmes.
uniform float taille_trains = 180.0;
// Vague scélérate : direction où elle va (x, z), raideur (0 = aucune), longueur d'onde (m),
// et centre du groupe de vagues dans le monde (x, z), déplacé par ambiance.gd.
uniform vec4 scelerate = vec4(1.0, 0.0, 0.0, 200.0);
uniform vec2 centre_scelerate = vec2(0.0, 0.0);
// Carte des hauteurs du sol autour du joueur (la même que l'herbe, fournie par terrain.gd) :
// sert à connaître la profondeur d'eau sous chaque point de la mer proche.
uniform sampler2D carte_hauteur : filter_nearest, repeat_disable;
uniform vec2 origine_carte = vec2(0.0);    // coin nord-ouest de la carte, en mètres (x, z)
uniform float pas_carte = 4.0;             // mètres entre deux points de la carte
uniform int cote_carte = 193;              // points par côté de la carte
uniform bool carte_prete = false;          // faux tant que le terrain n'a pas fourni sa carte
// Distance au trait de côte (rouge, m, positive à terre, négative en mer) et confiance (vert, 0 à 1),
// tous les 8 m sur 4 km (cote.gd, envoyée par occupation.gd).
uniform sampler2D carte_cote : filter_nearest, repeat_disable;
uniform vec2 origine_cote = vec2(0.0);     // centre du premier point de la carte (x, z en mètres)
uniform float pas_cote = 8.0;              // mètres entre deux points
uniform int cote_cote = 512;               // points par côté
uniform bool cote_prete = false;           // faux tant que la carte n'est pas calculée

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

// Distance au trait de côte (x) et confiance (y) en un point, lues en bilinéaire ; (1000, 0) hors de la carte.
vec2 cote_ici(vec2 p) {
	if (!cote_prete) {
		return vec2(1000.0, 0.0);
	}
	vec2 q = (p - origine_cote) / pas_cote;
	if (q.x < 0.0 || q.y < 0.0 || q.x > float(cote_cote - 2) || q.y > float(cote_cote - 2)) {
		return vec2(1000.0, 0.0);
	}
	ivec2 i = ivec2(floor(q));
	vec2 f = fract(q);
	vec2 a = texelFetch(carte_cote, i, 0).rg;
	vec2 b = texelFetch(carte_cote, i + ivec2(1, 0), 0).rg;
	vec2 c = texelFetch(carte_cote, i + ivec2(0, 1), 0).rg;
	vec2 d = texelFetch(carte_cote, i + ivec2(1, 1), 0).rg;
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

// Variation lente de la force d'une vague selon l'endroit et le temps (entre 0,5 et 1,3).
float train(vec2 p, vec2 dir, float decalage) {
	vec2 travers = vec2(-dir.y, dir.x);                  // les trains s'étirent en travers de la vague
	float f = dot(p, normalize(travers + dir * 0.3)) / taille_trains + temps_vagues * 0.04 + decalage;   // phase lente du train
	return 0.9 + 0.4 * sin(f) * sin(f * 0.61 + decalage * 2.3);                // deux ondes lentes mêlées
}

// Une onde de Gerstner de direction d, nombre d'onde k, amplitude a, à la phase f. Cumule les deux pentes
// (pour la normale). « q » : part du mouvement en avant (1 = crêtes pointues, plus = crête qui se replie).
vec3 onde(vec2 d, float k, float a, float q, float f, inout vec3 tangente, inout vec3 binormale) {
	float s = k * a;                           // raideur
	tangente += vec3(-d.x * d.x * q * s * sin(f), d.x * s * cos(f), -d.x * d.y * q * s * sin(f));   // pente le long de x
	binormale += vec3(-d.x * d.y * q * s * sin(f), d.y * s * cos(f), -d.y * d.y * q * s * sin(f));  // pente le long de z
	return vec3(d.x * q * a * cos(f), a * sin(f), d.y * q * a * cos(f));   // l'eau avance vers la crête et monte
}

// Vague du large (eau profonde) : direction, raideur et longueur dans « vague », affaiblie par m.
vec3 gerstner(vec4 vague, float m, float q, vec2 p, inout vec3 tangente, inout vec3 binormale) {
	float k = 2.0 * PI / vague.w;              // nombre d'onde : combien de vagues par mètre
	float c = sqrt(9.8 / k);                   // vitesse de la vague en eau profonde (physique réelle)
	vec2 d = normalize(vague.xy);              // direction de la vague, ramenée à une longueur de 1
	float f = k * (dot(d, p) - c * temps_vagues);      // phase : où en est la vague à cet endroit et à cet instant
	return onde(d, k, vague.z * m / k, q, f, tangente, binormale);
}

// Même vague arrivée près de la côte : profondeur h, distance au rivage e (m, en mer), direction vers
// le rivage n. Renvoie le déplacement ; « rapport » = hauteur / profondeur (déferle vers 0,8), « f » = phase.
vec3 vague_rive(vec4 vague, float m, float h, float e, vec2 n, float decalage, inout vec3 tangente, inout vec3 binormale,
		out float rapport, out float f) {
	float k0 = 2.0 * PI / vague.w;             // nombre d'onde au large
	float om = sqrt(9.8 * k0);                 // pulsation (la période ne change pas en approchant)
	float hh = max(h, 0.05);
	float k0h = k0 * hh;
	float kh = k0h * pow(tanh(pow(k0h, 0.75)), -0.6667);   // relation de dispersion (Fenton) : la vague raccourcit
	float k = kh / hh;
	float khc = min(kh, 8.0);
	float part_groupe = 0.5 * (1.0 + 2.0 * khc / sinh(2.0 * khc));
	float levee = min(sqrt((0.5 * om / k0) / (part_groupe * om / k)), 1.8);   // levée : l'énergie se resserre
	float expose = smoothstep(-0.3, 0.6, dot(normalize(vague.xy), n));       // côte tournée vers la houle ?
	float a = vague.z / k0 * m * levee * expose;
	rapport = 2.0 * a / hh;
	a = min(a, 0.42 * hh + 0.02);              // après le déferlement : la vague ne dépasse plus ~0,8 × la profondeur
	// Phase : les crêtes suivent les lignes de même distance au rivage et avancent vers lui.
	// 2 × e × k = chemin parcouru en nombre d'ondes sur une pente régulière (k grandit vers la plage).
	f = -2.0 * e * k - om * temps_vagues + decalage;
	// Rouleau : quand la vague va déferler, la crête se replie (q > 1) et se jette en avant.
	float casse = smoothstep(0.5, 0.85, rapport);
	vec3 dep = onde(n, k, a, 1.0 + 0.7 * casse, f, tangente, binormale);
	dep.xz += n * a * 0.9 * casse * pow(max(sin(f), 0.0), 4.0);   // la lèvre passe devant le creux
	return dep;
}

// Toute la mer en un point p (x, z) : niveau de l'eau « niveau » (marée), affaiblissement « att » (distance,
// eau douce). Renvoie le déplacement ; cumule les pentes ; donne le déferlement (0 à 1), la phase de la
// houle principale (cosinus, sinus ; sinus = 1 sur la crête) et le rouleau (0 à 1).
vec3 vagues_en(vec2 p, float niveau, float att, inout vec3 t, inout vec3 b,
		out float deferle, out vec2 phase, out float rouleau) {
	float sol = sol_ici(p);
	float h = max(niveau - sol, 0.0);                    // profondeur d'eau sous ce point
	vec2 cote = cote_ici(p);
	float e = max(-cote.x, 0.0);                         // distance au rivage, en mer
	// Direction vers le rivage : là où la distance à la côte augmente (vers la terre).
	vec2 pente = vec2(cote_ici(p + vec2(8.0, 0.0)).x - cote_ici(p - vec2(8.0, 0.0)).x,
		cote_ici(p + vec2(0.0, 8.0)).x - cote_ici(p - vec2(0.0, 8.0)).x) / 16.0;
	float sur = (sol > -999.0 ? 1.0 : 0.0) * cote.y * smoothstep(0.3, 0.7, length(pente)) * (1.0 - smoothstep(220.0, 290.0, e));
	vec2 n = normalize(pente + vec2(0.0001));
	// Part « près de la côte » de chaque vague : 1 quand l'eau est peu profonde pour elle.
	float wa = sur * (1.0 - smoothstep(0.5, 1.5, 2.0 * PI / vague_a.w * h));
	float wb = sur * (1.0 - smoothstep(0.5, 1.5, 2.0 * PI / vague_b.w * h));
	float wc = sur * (1.0 - smoothstep(0.5, 1.5, 2.0 * PI / vague_c.w * h));
	float fond = smoothstep(0.0, 2.5, h);                // sans carte des côtes : les vagues meurent au bord
	float ra;
	float rb;
	float rc;
	float fa;
	float fb;
	float fc;
	vec3 dep = gerstner(vague_a, att * fond * (1.0 - wa) * train(p, vague_a.xy, 0.0), 1.0, p, t, b);   // houle principale
	dep += gerstner(vague_b, att * fond * (1.0 - wb) * train(p, vague_b.xy, 1.7), 1.0, p, t, b);       // deuxième houle
	dep += gerstner(vague_c, att * fond * (1.0 - wc) * train(p, vague_c.xy, 3.1), 1.0, p, t, b);       // mer du vent
	dep += gerstner(vague_d, att * fond * (1.0 - wc), 1.0, p, t, b);                                   // vagues de travers
	dep += gerstner(vague_e, att * fond * (1.0 - wc), 1.0, p, t, b);                                   // clapot
	dep += vague_rive(vague_a, att * wa * train(p, n, 0.0), h, e, n, 0.0, t, b, ra, fa);
	dep += vague_rive(vague_b, att * wb * train(p, n, 1.7), h, e, n, 2.1, t, b, rb, fb);
	dep += vague_rive(vague_c, att * wc, h, e, n, 4.3, t, b, rc, fc);
	// Vague scélérate (au large) : un groupe de vagues énormes, en cloche, qui avance avec la houle.
	if (scelerate.z > 0.0) {
		vec2 ds = normalize(scelerate.xy);
		vec2 r = p - centre_scelerate;                   // position par rapport au centre du groupe
		float long_ = dot(r, ds) / scelerate.w;          // en longueurs d'onde, dans le sens de la marche
		float large = dot(r, vec2(-ds.y, ds.x)) / (3.0 * scelerate.w);   // en travers (trois fois plus large)
		dep += gerstner(scelerate, att * fond * (1.0 - wa) * exp(-long_ * long_ - large * large), 0.5, p, t, b);
	}
	// Déferlement : d'après la hauteur des vagues près de la côte, sinon d'après la hauteur moyenne.
	float sans_carte = (1.0 - smoothstep(0.9 * hauteur_vagues, 1.8 * hauteur_vagues, h)) * (1.0 - wa);
	deferle = max(max(smoothstep(0.6, 0.85, ra) * wa, smoothstep(0.6, 0.85, rb) * wb), sans_carte);
	deferle *= smoothstep(0.05, 0.4, h) * att;
	rouleau = smoothstep(0.5, 0.85, ra) * (1.0 - smoothstep(0.85, 1.4, ra)) * wa * att;   // juste avant de casser
	// Phase de la houle principale (pour l'écume des brisants) : celle du large, ou celle de la côte.
	float k0 = 2.0 * PI / vague_a.w;
	float fl = k0 * (dot(normalize(vague_a.xy), p) - sqrt(9.8 / k0) * temps_vagues);
	phase = normalize(mix(vec2(cos(fl), sin(fl)), vec2(cos(fa), sin(fa)), wa) + vec2(0.0001));
	return dep;
}
