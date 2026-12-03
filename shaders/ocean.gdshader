// Océan : surface animée par des vagues de Gerstner (les vagues "réalistes"
// où l'eau monte, avance et redescend en formant des crêtes pointues).
shader_type spatial;
// Mélange transparent, écrit la profondeur, éclairage réaliste (reflets du ciel).
render_mode blend_mix, depth_draw_always, cull_back, diffuse_burley, specular_schlick_ggx;

// Couleur de l'eau profonde (loin du fond).
uniform vec3 couleur_profonde : source_color = vec3(0.01, 0.07, 0.13);
// Couleur de l'eau peu profonde (près de la plage).
uniform vec3 couleur_claire : source_color = vec3(0.06, 0.38, 0.40);
// Couleur de l'écume au bord du rivage.
uniform vec3 couleur_ecume : source_color = vec3(0.92, 0.96, 0.96);
// Épaisseur d'eau (en mètres) au-delà de laquelle on ne voit plus le fond.
uniform float profondeur_transparence = 7.0;
// Épaisseur d'eau (en mètres) sur laquelle l'écume apparaît au rivage.
uniform float largeur_ecume = 0.9;
// Chaque vague : direction x, direction z, raideur (0 à 1), longueur d'onde en mètres.
uniform vec4 vague_a = vec4(1.0, 0.3, 0.18, 70.0);
uniform vec4 vague_b = vec4(0.5, 1.0, 0.15, 38.0);
uniform vec4 vague_c = vec4(-0.6, 0.7, 0.12, 21.0);
// Force des petites rides de surface (0 = eau lisse).
uniform float force_rides = 1.0;
// Image de profondeur de la scène : sert à savoir quelle épaisseur d'eau on traverse.
uniform sampler2D texture_profondeur : hint_depth_texture, filter_linear_mipmap;

// Position du point dans le monde, transmise du calcul des sommets au calcul des pixels.
varying vec3 position_monde;
// Orientation de la surface (normale) dans le monde, transmise de même.
varying vec3 normale_monde;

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

// Pente d'une petite ride sinusoïdale : ne déplace pas l'eau, change seulement les reflets.
vec2 ride(vec2 p, vec2 dir, float longueur, float amplitude) {
	float k = 2.0 * PI / longueur;                   // nombre d'onde de la ride
	vec2 d = normalize(dir);                         // direction de la ride
	float f = k * dot(d, p) - sqrt(9.8 * k) * TIME;  // phase, avec la vitesse réelle d'une ride
	return d * (amplitude * k * cos(f));             // pente de la ride dans sa direction
}

void vertex() {
	vec3 p = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; // position du sommet dans le monde
	vec3 t = vec3(1.0, 0.0, 0.0);                    // pente le long de x, au départ à plat
	vec3 b = vec3(0.0, 0.0, 1.0);                    // pente le long de z, au départ à plat
	vec3 dep = gerstner(vague_a, p.xz, t, b);        // grande houle
	dep += gerstner(vague_b, p.xz, t, b);            // houle moyenne croisée
	dep += gerstner(vague_c, p.xz, t, b);            // petites vagues
	VERTEX += dep;                                   // déplace le sommet (l'océan n'est jamais tourné)
	normale_monde = normalize(cross(b, t));          // normale = perpendiculaire aux deux pentes
	NORMAL = normale_monde;                          // normale utilisée par l'éclairage
	position_monde = p + dep;                        // position finale, pour le calcul des pixels
}

void fragment() {
	vec2 p = position_monde.xz;                         // position horizontale du pixel dans le monde
	vec2 g = ride(p, vec2(0.9, 0.4), 4.3, 0.06);        // ride 1
	g += ride(p, vec2(-0.3, 1.0), 2.7, 0.04);           // ride 2
	g += ride(p, vec2(0.6, -0.8), 1.6, 0.025);          // ride 3
	g += ride(p, vec2(-0.9, -0.2), 0.9, 0.012);         // ride 4, la plus fine
	float distance_vue = -VERTEX.z;                     // distance entre la caméra et ce pixel
	// Les rides s'effacent au loin pour éviter le scintillement.
	g *= force_rides * (1.0 - smoothstep(40.0, 250.0, distance_vue));
	vec3 n = normalize(normale_monde + vec3(-g.x, 0.0, -g.y)); // normale avec rides, dans le monde
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);      // convertie dans le repère de la caméra

	float prof = texture(texture_profondeur, SCREEN_UV).r;     // profondeur de ce qu'il y a derrière l'eau
	// Reconstruit la position du fond dans le repère de la caméra.
	vec4 fond = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, prof, 1.0);
	fond.xyz /= fond.w;                                        // passage en coordonnées réelles
	float epaisseur = max(-fond.z - distance_vue, 0.0);        // épaisseur d'eau traversée par le regard
	float t = clamp(epaisseur / profondeur_transparence, 0.0, 1.0); // 0 = très peu d'eau, 1 = eau profonde
	vec3 couleur = mix(couleur_claire, couleur_profonde, t);   // turquoise près du bord, bleu sombre au large
	float ecume = 1.0 - smoothstep(0.0, largeur_ecume, epaisseur);       // écume là où l'eau est mince
	ecume *= 0.6 + 0.4 * sin(TIME * 1.5 + p.x * 0.7 + p.y * 0.5);        // l'écume respire doucement
	ecume = clamp(ecume, 0.0, 1.0);                            // reste entre 0 et 1
	ALBEDO = mix(couleur, couleur_ecume, ecume);               // couleur finale de l'eau
	ALPHA = max(mix(0.45, 1.0, t), ecume);                     // transparente au bord, opaque au large
	ROUGHNESS = mix(0.06, 0.6, ecume);                         // eau brillante, écume mate
	METALLIC = 0.0;                                            // l'eau n'est pas un métal
	SPECULAR = 0.5;                                            // force des reflets (soleil, ciel)
}
