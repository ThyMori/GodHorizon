// Carte : assombrit la zone où il fait nuit à l'heure du jeu (crépuscule en dégradé).
// Chaque point de l'écran est ramené à sa latitude / longitude (projection de Mercator, comme carte.gd),
// puis on calcule la hauteur du soleil à cet endroit d'après le point où il est au zénith.
shader_type canvas_item;

uniform vec2 centre = vec2(0.5);          // centre de la vue, en coordonnées de carte (0 à 1)
uniform float largeur_monde = 1024.0;     // largeur du monde entier à l'écran (pixels)
uniform vec2 taille = vec2(1600.0, 900.0); // taille de la carte à l'écran (pixels)
uniform vec2 sous_soleil = vec2(0.0);     // latitude, longitude (degrés) où le soleil est au zénith

void fragment() {
	vec2 p = centre + (UV * taille - taille * 0.5) / largeur_monde;        // point de la carte sous ce pixel
	float lat = atan(sinh(PI * (1.0 - 2.0 * p.y)));                       // latitude (radians)
	float lon = (p.x * 360.0 - 180.0) * PI / 180.0;                       // longitude (radians)
	float dec = radians(sous_soleil.x);                                   // latitude du soleil au zénith
	float h = degrees(asin(sin(lat) * sin(dec) + cos(lat) * cos(dec) * cos(lon - radians(sous_soleil.y))));  // hauteur du soleil (°)
	float crepuscule = smoothstep(0.5, -6.0, h);                          // du coucher à la fin du crépuscule civil
	float nuit = smoothstep(-6.0, -18.0, h);                              // puis jusqu'à la nuit noire
	COLOR = vec4(0.02, 0.03, 0.10, 0.28 * crepuscule + 0.30 * nuit);      // voile bleu nuit, plus sombre au cœur de la nuit
}
