// Touffes d'herbe en formes simples (1.23.0, monde/herbe.gd) : couleur de la touffe (données de l'instance,
// déjà linéaire) × clarté du point (couleur des sommets : sombre au pied, clair à la pointe) ; balancement
// au vent (plus fort en haut) ; touffes rétrécies avant la limite de l'herbe (pas de bord net).
// 1.46.0 : saisons. La matière des touffes et celle des fougères tirent leur couleur vers celle de la saison
// (saison_vers, saison_part, envoyés par monde/herbe.gd) ; par plaques : chaque plante plus ou moins.
// Les autres plantes (fleurs, fruits, vigne, roseaux…) gardent saison_part = 0.
shader_type spatial;
render_mode cull_disabled, specular_disabled;   // brins vus des deux côtés ; pas de reflet

uniform float fin = 60.0;                   // distance (m) où l'herbe s'arrête
uniform float vent = 0.5;                   // force du vent (0 calme à 1 tempête)
uniform vec3 saison_vers : source_color = vec3(0.6, 0.55, 0.34);   // couleur de la saison (herbe sèche, d'hiver, fougère rousse…)
uniform float neige_ligne = 99999.0;        // (1.50.0) altitude (m) au-dessus de laquelle l'herbe est sous la neige
uniform float neige_recente = 0.0;          // neige tombée ces dernières heures (0-1)
uniform vec3 neige_couleur : source_color = vec3(0.90, 0.92, 0.95);   // neige (charte)
uniform float saison_part = 0.0;            // part de cette couleur (0 : couleur de la plante)
uniform sampler2DArray detail_plante : filter_linear_mipmap, repeat_enable;   // (1.67.0) couche 0 : feuillage (monde/textures, niveaux de gris)
uniform float detail_force = 1.0;           // (1.67.0) 0 : sans texture (commande textures non)
uniform float detail_fin = 16.0;            // (1.67.0) distance (m) où la texture a disparu (profil « textures_herbe »)

varying vec3 teinte;                        // couleur de ce point
varying vec3 local;                         // (1.67.0) position du point dans la plante (avant rapetissement)
varying float distance_vue;                 // (1.67.0) distance de la plante au regard (m)

void vertex() {
	vec3 pied = MODEL_MATRIX[3].xyz;        // pied de la touffe dans le monde
	float d = distance(pied.xz, CAMERA_POSITION_WORLD.xz);   // distance au regard
	local = VERTEX;
	distance_vue = d;
	VERTEX *= 1.0 - smoothstep(fin - 15.0, fin, d);           // rapetisse puis disparaît au loin
	float sous_neige = max(smoothstep(neige_ligne - 150.0, neige_ligne + 150.0, pied.y), neige_recente);   // (1.50.0) neige ici
	VERTEX *= 1.0 - 0.8 * sous_neige;        // plantes enfouies : on n'en voit que le bout
	float phase = INSTANCE_CUSTOM.a * 6.2832 + pied.x * 0.15 + pied.z * 0.11;   // chaque touffe à son rythme
	float h = VERTEX.y;                     // hauteur du point dans la touffe (0 au pied)
	VERTEX.x += sin(TIME * 1.6 + phase) * 0.12 * vent * h * h;   // la pointe ploie, le pied reste
	VERTEX.z += cos(TIME * 1.3 + phase) * 0.06 * vent * h * h;
	teinte = INSTANCE_CUSTOM.rgb * COLOR.rgb; // couleur de la plante × couleur du point (clarté en gris ; cep : bois et feuilles)
	float plaque = 0.55 + 0.9 * fract(INSTANCE_CUSTOM.a * 5.71 + pied.x * 0.013 + pied.z * 0.017);   // chaque plante plus ou moins avancée
	teinte = mix(teinte, saison_vers * COLOR.rgb, clamp(saison_part * plaque, 0.0, 1.0));   // couleur de la saison
	teinte = mix(teinte, neige_couleur, sous_neige * 0.5);   // (1.50.0) poudrées de neige
}

void fragment() {
	// (1.67.0) texture de feuillage de près : veinures et taches sur les brins, les frondes, les feuilles. Les dérivées
	// sont prises avant le « if ».
	vec2 uv = vec2(local.x + local.z * 0.6, local.y) * 4.0;
	vec2 duv_x = dFdx(uv);
	vec2 duv_y = dFdy(uv);
	vec3 c = teinte;
	if (distance_vue < detail_fin && detail_force > 0.0) {
		float fondu = (1.0 - smoothstep(0.5 * detail_fin, detail_fin, distance_vue)) * detail_force;
		vec3 t = textureGrad(detail_plante, vec3(uv, 0.0), duv_x, duv_y).rgb;
		c *= mix(vec3(1.0), t * 1.5, fondu);
	}
	ALBEDO = c;                             // couleur
	ROUGHNESS = 0.9;                        // mat
}
