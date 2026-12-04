// Occupation du sol réelle (OpenStreetMap), partagée par le sol (terrain.gdshader) et l'herbe (herbe.gdshader).
// La carte est fournie par scripts/occupation.gd : un octet par point de 4 m = numéro du sol.

uniform sampler2D carte_occupation : filter_nearest, repeat_disable;  // numéros des sols autour du joueur
uniform vec2 origine_occupation = vec2(0.0);   // coin nord-ouest de la carte (x, z en mètres)
uniform float pas_occupation = 4.0;            // mètres entre deux points
uniform int cote_occupation = 1024;            // points par côté
uniform bool occupation_prete = false;         // faux tant que la carte n'est pas arrivée

// Mêmes numéros que dans scripts/occupation.gd.
const int SOL_PRAIRIE = 0;
const int SOL_FORET = 1;
const int SOL_FORET_RESINEUX = 2;
const int SOL_BROUSSAILLES = 3;
const int SOL_CHAMP = 4;
const int SOL_VILLE = 5;
const int SOL_PARC = 6;
const int SOL_ZONE_HUMIDE = 7;
const int SOL_SABLE = 8;
const int SOL_ROCHE = 9;
const int SOL_EAU = 10;
const int SOL_HAIE = 11;
const int SOL_CHEMIN = 12;
const int SOL_ROUTE = 13;
const int SOL_MER = 14;
const int SOL_BATI = 15;
const int SOL_TROTTOIR = 16;
const int SOL_INCONNU = 255;

// Numéro du sol d'un point de la carte (colonne, ligne), ou SOL_INCONNU hors de la carte.
int classe_point(ivec2 c) {
	if (!occupation_prete || c.x < 0 || c.y < 0 || c.x >= cote_occupation || c.y >= cote_occupation) {
		return SOL_INCONNU;                                               // pas de carte, ou hors de la carte
	}
	return int(texelFetch(carte_occupation, c, 0).r * 255.0 + 0.5);
}

// Numéro du sol en un point du monde (x, z), ou SOL_INCONNU hors de la carte.
int classe_sol(vec2 p) {
	return classe_point(ivec2(floor((p - origine_occupation) / pas_occupation)));
}
