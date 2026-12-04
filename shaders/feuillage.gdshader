// Feuillage des arbres : couleur de l'espèce, teinte propre à chaque arbre, balancement au vent,
// silhouette bosselée (plus de boules lisses) et saisons (feuilles jeunes, automne, arbres nus l'hiver).
// Arbres proches : en hiver le feuillage se replie sur le tronc et disparaît (on voit les branches).
// Arbres lointains (version simplifiée) : en hiver le houppier devient une masse de ramilles gris-brun,
// comme une forêt nue vue de loin. Aucun « discard » : rien de coûteux pour la carte graphique.
shader_type spatial;
// Positions en coordonnées du monde : le vent souffle dans le même sens pour tous les arbres, quelle que soit leur rotation.
render_mode diffuse_burley, world_vertex_coords;

uniform vec3 couleur : source_color = vec3(0.16, 0.30, 0.10); // couleur de base des feuilles
uniform float force_vent = 0.004;                              // amplitude du balancement
uniform vec2 direction_vent = vec2(1.0, 0.6);                  // vers où souffle le vent (x, z)
uniform bool caduc = true;                                     // perd ses feuilles l'hiver (faux pour les sapins)
uniform bool lointain = false;                                 // version simplifiée des arbres lointains
uniform float feuilles = 1.0;                                  // 0 = arbre nu, 1 = feuillage complet (saisons.gd)
uniform float automne = 0.0;                                   // part de feuilles jaunies ou rousses
uniform float printemps = 0.0;                                 // feuilles jeunes, vert clair
uniform float bosses = 1.1;                                    // relief des touffes (m)
uniform vec3 teinte_climat = vec3(1.0);                        // teinte du climat (arbres.regler_climat) : tropiques, Méditerranée…

varying float hasard_arbre;   // nombre propre à chaque arbre (0 à 1)
varying vec3 position_arbre;  // position du point par rapport au pied de l'arbre
varying float lumiere_haut;   // 1 sur le dessus du feuillage, plus sombre dessous
varying float feuilles_arbre; // feuillage de cet arbre (chacun à son rythme)

// Nombre pseudo-aléatoire entre 0 et 1 pour un point de l'espace.
float hasard(vec3 p) {
	return fract(sin(dot(p, vec3(12.9898, 78.233, 37.719))) * 43758.5453);
}

// Bruit doux en 3D : mélange des nombres au hasard des 8 coins d'un petit cube.
float bruit(vec3 p) {
	vec3 i = floor(p);                         // coin du cube
	vec3 f = fract(p);                         // position dans le cube
	f = f * f * (3.0 - 2.0 * f);               // transition douce
	float a = mix(hasard(i), hasard(i + vec3(1, 0, 0)), f.x);
	float b = mix(hasard(i + vec3(0, 1, 0)), hasard(i + vec3(1, 1, 0)), f.x);
	float c = mix(hasard(i + vec3(0, 0, 1)), hasard(i + vec3(1, 0, 1)), f.x);
	float d = mix(hasard(i + vec3(0, 1, 1)), hasard(i + vec3(1, 1, 1)), f.x);
	return mix(mix(a, b, f.y), mix(c, d, f.y), f.z);
}

void vertex() {
	vec3 origine = MODEL_MATRIX[3].xyz;                                     // pied de cet arbre dans le monde
	hasard_arbre = hasard(floor(origine * 0.5));                            // même valeur pour tout l'arbre
	feuilles_arbre = caduc ? clamp(feuilles * 1.3 - hasard_arbre * 0.3, 0.0, 1.0) : 1.0;
	vec3 local = VERTEX - origine;                                          // point par rapport au pied
	// Silhouette bosselée : chaque point du feuillage sort ou rentre selon un bruit (touffes de feuilles).
	float bosse = bruit(local * 0.8 + hasard_arbre * 31.0) * 0.7 + bruit(local * 2.1) * 0.3;
	VERTEX += NORMAL * (bosse - 0.45) * bosses;
	if (caduc && !lointain) {
		// Arbre proche en hiver : le feuillage se resserre vers le tronc jusqu'à disparaître (triangles plats).
		float garde = smoothstep(0.0, 0.5, feuilles_arbre);
		vec3 l = VERTEX - origine;
		VERTEX = origine + vec3(l.x * garde, l.y, l.z * garde);
	}
	lumiere_haut = 0.62 + 0.38 * clamp(NORMAL.y * 0.5 + 0.5, 0.0, 1.0);     // dessous du feuillage à l'ombre
	position_arbre = VERTEX - origine;
	float v = sin(TIME * 1.3 + origine.x * 0.21 + origine.z * 0.17);        // chaque arbre a son propre rythme
	float hauteur = VERTEX.y - origine.y;                                   // hauteur du point au-dessus du pied
	float souplesse = hauteur * hauteur;                                    // le haut bouge plus que le bas
	vec2 sens = normalize(direction_vent) * (0.5 + 0.5 * v);                // penche avec le vent, avec des à-coups
	VERTEX.x += sens.x * force_vent * souplesse;
	VERTEX.z += sens.y * force_vent * souplesse;
}

void fragment() {
	vec3 c = couleur * teinte_climat;                                       // couleur de l'espèce, teintée par le climat
	if (caduc) {
		c = mix(c, vec3(0.34, 0.50, 0.13), printemps * 0.7);                // feuilles jeunes, vert tendre
		// Automne : chaque arbre tourne à son rythme, du jaune au roux.
		float a = clamp(automne * 1.5 - hasard_arbre * 0.5, 0.0, 1.0);
		vec3 roux = mix(vec3(0.58, 0.45, 0.10), vec3(0.52, 0.22, 0.06), hasard(vec3(hasard_arbre)));
		c = mix(c, roux, a);
		// Hiver : de loin, un arbre nu est une masse de ramilles gris-brun un peu violacée.
		c = mix(vec3(0.30, 0.27, 0.26), c, feuilles_arbre);
	}
	float grain = bruit(position_arbre * 2.5) * 0.5 + bruit(position_arbre * 7.0) * 0.5;   // touffes plus ou moins claires
	ALBEDO = c * COLOR.rgb * lumiere_haut * (0.78 + 0.4 * grain);         // COLOR : teinte propre à l'arbre
	ROUGHNESS = 0.85;                 // feuilles assez mates
	BACKLIGHT = c * 0.5 * feuilles_arbre;   // la lumière traverse un peu les feuilles (pas les ramilles)
}
