// Embruns : gouttes et paquets d'écume projetés par les vagues qui déferlent (lèvre des rouleaux,
// brisants) et, par vent fort, arrachés aux crêtes. Chaque particule naît en un point tiré au hasard
// autour du joueur ; elle ne s'allume que si la mer y déferle (ou si une crête s'y brise au vent),
// avec la même formule que la mer (vagues.gdshaderinc) : sinon elle reste éteinte jusqu'à son tour suivant.
// Le nœud Embruns est posé par ambiance.gd sous la caméra, à la hauteur de la marée.
shader_type particles;
// La position est avancée par la vitesse (VELOCITY) à chaque image ; pas de forces de Godot.
render_mode disable_force;

#include "res://shaders/vagues.gdshaderinc"

// Rayon (m) autour du joueur où naissent les embruns.
uniform float rayon = 110.0;
// Moutons et crêtes brisées par le vent (0 à 1), comme la mer.
uniform float ecume_vent = 0.0;
// Vent (m/s), vers où il va (x, z) : il emporte les gouttes.
uniform vec2 vent = vec2(0.0);
// Densité générale (0 = aucun embrun).
uniform float force_embruns = 1.0;

// Nombre au hasard entre 0 et 1, tiré d'un entier.
float hasard(uint graine) {
	uint n = (graine << 13u) ^ graine;
	n = n * (n * n * 15731u + 789221u) + 1376312589u;   // mélange les bits
	return float(n & 2147483647u) / 2147483647.0;
}

void start() {
	uint graine = NUMBER * 7919u + INDEX * 104729u + RANDOM_SEED;   // différent pour chaque particule et chaque tour
	float r1 = hasard(graine);
	float r2 = hasard(graine + 1u);
	float r3 = hasard(graine + 2u);
	float r4 = hasard(graine + 3u);
	float r5 = hasard(graine + 4u);
	vec3 centre = EMISSION_TRANSFORM[3].xyz;                 // sous la caméra, à la hauteur de la marée
	float angle = r1 * 6.2831853;
	vec2 p = centre.xz + vec2(cos(angle), sin(angle)) * rayon * sqrt(r2);   // réparti sur tout le disque
	vec3 t = vec3(1.0, 0.0, 0.0);
	vec3 b = vec3(0.0, 0.0, 1.0);
	float casse;
	vec2 phase;
	float lip;
	vec3 dep = vagues_en(p, centre.y, 1.0, t, b, casse, phase, lip);
	float crete = smoothstep(0.55, 0.95, phase.y);           // sur la crête de la houle
	vec3 normale = normalize(cross(b, t));
	float raide = 1.0 - smoothstep(0.55, 0.9, normale.y);    // crête qui se dresse (vent fort)
	float force = max(casse * (0.25 + 0.75 * crete) + lip * 0.8, ecume_vent * ecume_vent * max(crete, raide) * 0.35);
	if (r3 > force * force_embruns) {
		ACTIVE = false;                                      // pas d'embrun ici à ce tour
	} else {
		vec3 position = vec3(p.x, centre.y, p.y) + dep;
		TRANSFORM = mat4(vec4(1.0, 0.0, 0.0, 0.0), vec4(0.0, 1.0, 0.0, 0.0), vec4(0.0, 0.0, 1.0, 0.0), vec4(position, 1.0));
		// Jet : vers le haut et en avant de la vague (vers le rivage pour les brisants), plus le vent.
		vec2 avant = normalize(vec2(normale.x, normale.z) + vec2(0.0001));
		float elan = 1.5 + 4.0 * r4 * (0.4 + casse + lip);
		VELOCITY = vec3(avant.x * elan * 0.5, elan, avant.y * elan * 0.5) + vec3(vent.x, 0.0, vent.y) * 0.3;
		CUSTOM = vec4(0.0, 0.25 + 0.6 * r5 * (0.5 + force), 0.0, 0.0);   // âge, taille
		COLOR = vec4(1.0, 1.0, 1.0, 0.0);
	}
}

void process() {
	CUSTOM.x += DELTA;                                       // âge (s)
	VELOCITY.y -= 9.8 * DELTA;                               // les gouttes retombent
	VELOCITY.xz += (vent - VELOCITY.xz) * min(DELTA * 1.2, 1.0);   // le vent les emporte
	float vie = clamp(CUSTOM.x / LIFETIME, 0.0, 1.0);
	COLOR.a = smoothstep(0.0, 0.08, vie) * (1.0 - smoothstep(0.35, 1.0, vie)) * 0.55;   // apparaît, puis se dissipe
	float taille = CUSTOM.y * (1.0 + vie * 2.5);             // le nuage de gouttes s'étale
	TRANSFORM[0].xyz = vec3(taille, 0.0, 0.0);
	TRANSFORM[1].xyz = vec3(0.0, taille, 0.0);
	TRANSFORM[2].xyz = vec3(0.0, 0.0, taille);
}
