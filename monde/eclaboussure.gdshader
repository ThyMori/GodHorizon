// Impact d'une goutte au sol (1.74.0) : un petit anneau posé à plat qui s'élargit et s'efface vite.
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled;

uniform vec3 teinte : source_color = vec3(0.85, 0.9, 0.97);
uniform float lumiere : hint_range(0.0, 1.5) = 1.0;

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float d = length(p);
	float anneau = smoothstep(0.72, 0.9, d) * smoothstep(1.0, 0.9, d);   // (1.88.0) anneau très fin près du bord
	float centre = smoothstep(0.15, 0.0, d) * 0.12;                         // à peine un point au milieu
	ALBEDO = teinte * lumiere;
	ALPHA = (anneau * 0.45 + centre) * COLOR.a;                                    // COLOR.a : s'éteint avec l'âge
}
