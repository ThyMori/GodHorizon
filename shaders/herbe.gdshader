// Herbe : des milliers de touffes sur une grille qui suit le joueur.
// Le shader pose chaque touffe sur le sol (carte des hauteurs), la décale au hasard,
// la cache là où le sol n'est pas de l'herbe, et la fait onduler au vent.
shader_type spatial;
// Positions en coordonnées du monde, brins visibles des deux côtés, pas de reflet brillant.
render_mode world_vertex_coords, cull_disabled, diffuse_burley, specular_disabled;

uniform sampler2D carte_hauteur : filter_nearest, repeat_disable; // hauteurs du sol autour du joueur (terrain.gd)
uniform vec2 origine_carte = vec2(0.0);    // coin nord-ouest de la carte, en mètres (x, z)
uniform float pas_carte = 4.0;             // mètres entre deux points de la carte
uniform int cote_carte = 193;              // points par côté de la carte
uniform bool carte_prete = false;          // faux tant que le terrain n'a pas fourni sa carte
uniform float espacement = 0.5;            // écart entre deux touffes
uniform float rayon = 28.0;                // distance au-delà de laquelle l'herbe disparaît
uniform float hauteur_plage = 2.5;         // comme le shader du sol : pas d'herbe sur le sable
uniform float altitude_max = 900.0;        // pas d'herbe en haute montagne (limite des arbres + 300 m, ambiance.gd)
uniform float altitude_neige = 100000.0;   // sol enneigé au-dessus (même règle que le sol, ambiance.gd)
uniform float neige_tombee = 0.0;          // neige tombée pendant la partie (même règle que le sol)
uniform float densite_climat = 1.0;        // part des touffes gardées selon le climat (désert : très peu)
uniform vec3 couleur_base : source_color = vec3(0.17, 0.27, 0.08);   // pied des brins, proche du sol
uniform vec3 couleur_pointe : source_color = vec3(0.42, 0.55, 0.18); // pointe des brins
uniform vec3 couleur_seche : source_color = vec3(0.56, 0.53, 0.26);  // pointes sèches, par plaques
uniform sampler2D grain : filter_linear_mipmap, repeat_enable;       // même bruit que le sol
uniform float force_vent = 1.0;                  // 1 = vent moyen (6 m/s), envoyé par ambiance.gd
uniform vec2 direction_vent = vec2(1.0, 0.0);    // vers où souffle le vent (x, z)

#include "res://shaders/occupation.gdshaderinc"

varying float hauteur_brin;   // 0 au pied du brin, 1 à la pointe
varying float seche;          // 0 = herbe verte, 1 = herbe sèche

// Lit la hauteur d'un point de la grille de l'île.
float lire(ivec2 c) {
	c = clamp(c, ivec2(0), ivec2(cote_carte - 1)); // reste dans l'image
	return texelFetch(carte_hauteur, c, 0).r;
}

// Hauteur du sol à une position du monde, moyennée entre les 4 points voisins.
float hauteur_sol(vec2 p) {
	vec2 g = (p - origine_carte) / pas_carte;                     // position dans la carte
	vec2 i = floor(g);                                            // point en haut à gauche
	vec2 f = g - i;                                               // position entre les points (0 à 1)
	ivec2 c = ivec2(i);
	float a = lire(c);
	float b = lire(c + ivec2(1, 0));
	float d = lire(c + ivec2(0, 1));
	float e = lire(c + ivec2(1, 1));
	return mix(mix(a, b, f.x), mix(d, e, f.x), f.y);
}

// Nombre pseudo-aléatoire entre 0 et 1, toujours le même pour une même case.
float hasard(vec2 c) {
	return fract(sin(dot(c, vec2(127.1, 311.7))) * 43758.5453);
}

void vertex() {
	vec3 origine = MODEL_MATRIX[3].xyz;                          // case de la grille de cette touffe
	vec2 cellule = round(origine.xz / espacement);               // numéro de la case dans le monde
	float h1 = hasard(cellule);                                  // quatre tirages propres à la case
	float h2 = hasard(cellule + 17.3);
	float h3 = hasard(cellule + 41.7);
	float h4 = hasard(cellule + 73.1);
	vec2 base = (cellule + vec2(h1, h2) - 0.5) * espacement;     // pied de la touffe, décalé au hasard
	vec3 local = VERTEX - origine;                               // forme de la touffe autour de son pied
	float angle = h3 * 6.2831;                                   // rotation au hasard
	local.xz = mat2(vec2(cos(angle), sin(angle)), vec2(-sin(angle), cos(angle))) * local.xz;

	float sol = hauteur_sol(base);                               // altitude du sol sous la touffe
	float e = 0.5;                                               // pas pour mesurer la pente
	vec2 ecart = vec2(hauteur_sol(base + vec2(e, 0.0)) - hauteur_sol(base - vec2(e, 0.0)),
		hauteur_sol(base + vec2(0.0, e)) - hauteur_sol(base - vec2(0.0, e)));
	float pente = length(ecart) / (2.0 * e);                     // 1 = pente à 45°
	float g_moyen = textureLod(grain, base * 0.05, 0.0).r;       // même tache que le sol
	float g_large = textureLod(grain, base * 0.004, 0.0).r;      // grandes plaques
	float limite = hauteur_plage + (g_moyen - 0.5) * 3.0;        // limite sable/herbe, comme le sol

	float masque = smoothstep(limite, limite + 1.0, sol);                // pas sur le sable
	masque *= 1.0 - smoothstep(0.6, 0.8, pente);                         // pas sur la roche en pente
	masque *= 1.0 - smoothstep(altitude_max - 10.0, altitude_max, sol);  // pas sur les sommets
	// Pas d'herbe sous la neige (même limite irrégulière que le sol, voir terrain.gdshader).
	float neige = smoothstep(altitude_neige - 30.0, altitude_neige + 30.0, sol + (g_moyen - 0.5) * 60.0);
	neige = max(neige, smoothstep(g_moyen - 0.1, g_moyen + 0.05, neige_tombee * 1.2));   // neige tombée, mêmes plaques que le sol
	neige *= 1.0 - smoothstep(1.0, 1.4, pente);
	masque *= 1.0 - step(0.3, neige);
	masque *= 1.0 - smoothstep(rayon * 0.7, rayon, distance(base, CAMERA_POSITION_WORLD.xz)); // s'efface au loin
	masque *= carte_prete ? 1.0 : 0.0;                                   // cachée tant que le sol n'est pas connu

	// Occupation réelle : part des touffes gardées et leur taille selon le sol.
	int cl = classe_sol(base);
	float densite = 1.0;                                                 // prairie, haie ou sol inconnu : partout
	float grandeur = 1.0;
	if (cl == SOL_PARC) { densite = 0.8; grandeur = 0.45; }                       // pelouse tondue
	else if (cl == SOL_BROUSSAILLES) { grandeur = 1.4; }                          // lande haute
	else if (cl == SOL_ZONE_HUMIDE) { grandeur = 1.5; }                           // roseaux, joncs
	else if (cl == SOL_FORET || cl == SOL_FORET_RESINEUX) { densite = 0.3; grandeur = 0.8; }  // sous-bois clairsemé
	else if (cl == SOL_CHAMP) { densite = 0.35; grandeur = 0.5; }                 // culture basse ou chaume
	else if (cl == SOL_VILLE) { densite = 0.6; grandeur = 0.45; }                 // jardins : pelouse tondue                                 // quelques bords d'herbe
	else if (cl == SOL_ROUTE || cl == SOL_CHEMIN || cl == SOL_EAU || cl == SOL_SABLE || cl == SOL_ROCHE || cl == SOL_BATI || cl == SOL_TROTTOIR) { densite = 0.0; }
	masque *= step(hasard(cellule + 91.3), densite * densite_climat) * grandeur;          // touffe gardée ou non, puis taille

	float taille_touffe = masque * (0.6 + 0.8 * h4);              // hauteur variable, 0 = touffe cachée
	local *= taille_touffe;
	float vent = sin(TIME * 1.8 + base.x * 0.35 + base.y * 0.25) + 0.5 * sin(TIME * 3.1 + base.x * 0.9);
	float souplesse = UV.y * UV.y * taille_touffe;                // la pointe bouge, pas le pied
	// Couchée dans le sens du vent, avec des rafales qui ondulent.
	local.xz += normalize(direction_vent) * (0.6 + 0.4 * vent) * 0.12 * force_vent * souplesse;

	VERTEX = vec3(base.x, sol, base.y) + local;                   // position finale du sommet
	NORMAL = vec3(0.0, 1.0, 0.0);                                 // éclairée comme le sol : pas de brins noirs à contre-jour
	hauteur_brin = UV.y;
	seche = smoothstep(0.35, 0.7, g_large);
}

void fragment() {
	vec3 pointe = mix(couleur_pointe, couleur_seche, seche);      // pointes vertes ou sèches
	ALBEDO = mix(couleur_base, pointe, hauteur_brin);             // foncé au pied, clair en haut
	// Normale vers le ciel des deux côtés du brin : sinon Godot retourne la normale
	// de la face arrière, qui devient noire (cause des brins sombres de la 0.5.0).
	NORMAL = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
	ROUGHNESS = 0.9;
	BACKLIGHT = vec3(0.25, 0.3, 0.1);                             // le soleil traverse les brins
}
