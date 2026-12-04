// Gouttes de pluie et flocons collés sur « l'objectif » de la caméra, dessinés par-dessus l'image.
// Chaque goutte apparaît, grossit un peu, parfois glisse vers le bas, puis sèche. Une goutte agit
// comme une petite loupe : elle montre l'image décalée et un peu floue. Les flocons sont de petites
// taches blanches qui fondent. Tout est calculé ici, sans image : rien à télécharger.
shader_type canvas_item;

uniform sampler2D ecran : hint_screen_texture, filter_linear_mipmap;  // l'image du jeu déjà dessinée
uniform float pluie = 0.0;   // quantité d'eau sur l'écran (0 à 1)
uniform float neige = 0.0;   // quantité de flocons sur l'écran (0 à 1)

// Nombre pseudo-aléatoire entre 0 et 1, toujours le même pour une même case.
float hasard(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

// Une couche de gouttes : renvoie (décalage x, décalage y, présence 0 à 1).
// echelle = nombre de cases sur la hauteur de l'écran, densite = part des cases qui ont une goutte.
vec3 gouttes(vec2 p, float echelle, float t, float densite, float glisse) {
	vec2 g = p * echelle;
	vec2 id = floor(g);                                   // numéro de la case
	vec2 f = fract(g) - 0.5;                              // position dans la case (-0,5 à 0,5)
	float vitesse = 0.08 + 0.12 * hasard(id + 1.7);       // durée de vie propre à chaque case
	float avance = t * vitesse + hasard(id + 4.2);
	float n = floor(avance);                              // numéro de la goutte (une nouvelle à chaque cycle)
	float vie = fract(avance);                            // âge de la goutte (0 = naissance, 1 = séchée)
	vec2 r = vec2(hasard(id + n * 7.13), hasard(id + n * 3.91 + 11.0));
	float presente = step(r.x, densite);                  // cette case a-t-elle une goutte ce cycle-ci ?
	vec2 centre = (r - 0.5) * 0.6;                        // position au hasard dans la case
	centre.y += glisse * step(0.75, r.y) * vie * vie * 0.9;   // un quart des gouttes glissent vers le bas
	float rayon = 0.10 + 0.14 * hasard(id + n * 5.3 + 2.0);
	vec2 d = (f - centre) * vec2(1.0, 0.8);               // gouttes un peu allongées verticalement
	float dist = length(d) / rayon;                       // 0 au centre, 1 au bord
	float forme = 1.0 - smoothstep(0.75, 1.0, dist);      // bord net mais doux
	float age = smoothstep(0.0, 0.04, vie) * (1.0 - smoothstep(0.55, 1.0, vie));  // apparaît vite, sèche lentement
	float m = forme * age * presente;
	return vec3(d / rayon * m, m);
}

// Une couche de flocons : renvoie leur blancheur (0 à 1).
float flocons(vec2 p, float echelle, float t, float densite) {
	vec2 g = p * echelle;
	vec2 id = floor(g);
	vec2 f = fract(g) - 0.5;
	float avance = t * (0.05 + 0.08 * hasard(id + 9.1)) + hasard(id + 2.3);
	float n = floor(avance);
	float vie = fract(avance);                            // le flocon fond pendant sa vie
	vec2 r = vec2(hasard(id + n * 6.7 + 1.0), hasard(id + n * 2.9 + 5.0));
	float present = step(r.x, densite);
	vec2 centre = (r - 0.5) * 0.6;
	float rayon = (0.05 + 0.08 * hasard(id + n * 4.1)) * (1.0 - 0.6 * vie);   // rétrécit en fondant
	float angle = atan(f.y - centre.y, f.x - centre.x);
	float bord = rayon * (0.8 + 0.25 * sin(angle * 6.0 + r.y * 6.28));        // contour un peu étoilé
	float dist = length(f - centre);
	float forme = 1.0 - smoothstep(bord * 0.5, bord, dist);
	float age = smoothstep(0.0, 0.03, vie) * (1.0 - smoothstep(0.4, 1.0, vie));
	return forme * age * present;
}

void fragment() {
	vec2 uv = SCREEN_UV;
	vec2 p = uv * vec2(SCREEN_PIXEL_SIZE.y / SCREEN_PIXEL_SIZE.x, 1.0);   // cases rondes quelle que soit la fenêtre
	vec3 a = gouttes(p, 7.0, TIME, pluie * 0.55, 1.0);                    // grosses gouttes
	vec3 b = gouttes(p + 3.7, 14.0, TIME * 1.3, pluie * 0.7, 0.6);       // petites gouttes
	vec3 c = gouttes(p + 8.1, 26.0, TIME * 1.7, pluie * 0.8, 0.0);       // gouttelettes
	float eau = max(max(a.z, b.z), c.z);                                  // y a-t-il de l'eau ici ?
	vec2 decalage = a.xy * 0.035 + b.xy * 0.02 + c.xy * 0.01;             // effet de loupe
	vec3 couleur = textureLod(ecran, uv - decalage, 1.5 * eau).rgb;       // image vue à travers la goutte
	couleur *= 1.0 - 0.25 * smoothstep(0.6, 1.0, length(a.xy + b.xy)) * eau;   // bord de goutte plus sombre
	couleur += 0.12 * smoothstep(0.5, 0.0, length(a.xy + vec2(0.3, 0.4))) * a.z;  // petit reflet
	float blanc = max(flocons(p, 9.0, TIME, neige * 0.45), flocons(p + 5.3, 18.0, TIME * 1.2, neige * 0.6));
	couleur = mix(couleur, vec3(0.92, 0.94, 0.97), blanc * 0.9);          // flocons blancs
	COLOR = vec4(couleur, max(eau, blanc * 0.9));                         // transparent là où il n'y a rien
}
