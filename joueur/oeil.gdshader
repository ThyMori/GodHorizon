// Œil du personnage (1.74.0) : la texture du modèle (iris marron dans un coin de peau rosée) dont l'iris prend
// la couleur choisie à l'écran du miroir. Le blanc, la pupille et le reflet restent ceux de la texture.
shader_type spatial;

uniform sampler2D texture_oeil : source_color, filter_linear_mipmap;   // texture d'origine (iris marron)
uniform vec3 couleur_iris : source_color = vec3(0.33, 0.18, 0.07);      // couleur voulue de l'iris

void fragment() {
	vec3 t = texture(texture_oeil, UV).rgb;                          // lecture hors de tout « if » (dérivées)
	float lum = dot(t, vec3(0.3, 0.59, 0.11));                      // clarté du point d'origine
	float d = length(UV - vec2(0.5));                                // distance au centre de l'œil
	float iris = smoothstep(0.105, 0.088, d);                        // 1 dans l'iris, 0 autour
	vec3 neuf = couleur_iris * clamp(lum / 0.17, 0.12, 2.2);         // même relief de clarté, autre couleur
	neuf = mix(neuf, vec3(1.0), smoothstep(0.55, 0.85, lum));        // le reflet de lumière reste blanc
	ALBEDO = mix(t, neuf, iris);
	ROUGHNESS = 0.12;                                                // œil brillant
	SPECULAR = 0.7;
}
