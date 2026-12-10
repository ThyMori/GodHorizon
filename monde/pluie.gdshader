// Goutte de pluie (1.74.0) : un trait fin dont la tête est devant et la queue s'efface, tourné vers le côté
// où la goutte va (vent compris) et toujours face à la caméra. Remplace le rectangle gris plat de 1.4.0.
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled;

uniform vec3 axe = vec3(0.0, -1.0, 0.0);   // sens du déplacement des gouttes (unitaire, repère du monde)
uniform float force : hint_range(0.0, 1.0) = 0.5;     // opacité générale (selon l'averse)
uniform vec3 teinte : source_color = vec3(0.82, 0.88, 0.96);   // couleur de l'eau éclairée par le ciel
uniform float lumiere : hint_range(0.0, 1.5) = 1.0;   // clarté du ciel : la nuit, les gouttes se voient à peine
uniform float longueur = 0.5;              // (m) longueur du trait pour une échelle de 1

varying float v_proche;                    // (0 à 1) fondu devant la caméra

void vertex() {
	vec3 centre = MODEL_MATRIX[3].xyz;                       // où est la goutte
	float echelle = length(MODEL_MATRIX[0].xyz);             // sa taille (variation par goutte)
	vec3 vers_camera = normalize(CAMERA_POSITION_WORLD - centre);
	vec3 droite = normalize(cross(axe, vers_camera));        // perpendiculaire au trait, face à la caméra
	float t = 1.0 - UV.y;                                    // 0 à la tête (bas), 1 au bout de la queue
	float large = (UV.x - 0.5) * 0.014 * echelle;            // (m) 1,4 cm de large au plus
	vec3 monde = centre - axe * (t * longueur * echelle) + droite * large;
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(monde, 1.0);
	v_proche = smoothstep(0.7, 3.5, length(CAMERA_POSITION_WORLD - centre));   // pas de grand trait collé à l'œil
}

void fragment() {
	float t = 1.0 - UV.y;
	float travers = 1.0 - abs(UV.x * 2.0 - 1.0);            // 1 au milieu, 0 sur les bords
	travers = travers * travers;
	float queue = pow(1.0 - t, 1.6) * smoothstep(0.0, 0.06, t);   // la tête est nette, la queue s'efface
	ALBEDO = teinte * lumiere;
	ALPHA = force * travers * queue * v_proche * COLOR.a;
}
