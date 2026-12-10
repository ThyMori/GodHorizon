// Flocon de neige (1.74.0) : disque doux au cœur plus blanc, qui scintille un peu ; les gros flocons proches
// sont plus transparents (comme une photo : flou devant). Remplace le carré blanc de 1.4.0.
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled;

uniform float force : hint_range(0.0, 1.0) = 0.8;
uniform vec3 teinte : source_color = vec3(0.94, 0.96, 1.0);
uniform float lumiere : hint_range(0.0, 1.5) = 1.0;

varying float v_proche;

void vertex() {
	vec3 centre = MODEL_MATRIX[3].xyz;
	float echelle = length(MODEL_MATRIX[0].xyz);
	vec3 vers_camera = normalize(CAMERA_POSITION_WORLD - centre);
	vec3 droite = normalize(cross(vec3(0.0, 1.0, 0.0), vers_camera));
	vec3 haut = cross(vers_camera, droite);
	vec3 monde = centre + (droite * (UV.x - 0.5) + haut * (0.5 - UV.y)) * 0.06 * echelle;   // 6 cm pour une échelle de 1
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(monde, 1.0);
	v_proche = smoothstep(0.5, 2.5, length(CAMERA_POSITION_WORLD - centre));
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float d = length(p);
	float disque = smoothstep(1.0, 0.25, d);                 // bord doux
	float coeur = smoothstep(0.55, 0.0, d);                  // cœur plus blanc
	float scintille = 0.85 + 0.15 * sin(TIME * 5.0 + COLOR.r * 40.0);
	ALBEDO = teinte * lumiere * (0.8 + 0.2 * coeur) * scintille;
	ALPHA = force * disque * (0.55 + 0.45 * coeur) * v_proche * COLOR.a;
}
