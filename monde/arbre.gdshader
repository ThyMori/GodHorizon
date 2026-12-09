// Arbres en formes simples (1.22.0, monde/foret.gd) : couleur des sommets (tronc / couronne, déjà en
// couleurs linéaires) nuancée par arbre (données de l'instance : teinte r, g, b), mat comme du feuillage.
// 1.46.0 : saisons des feuillus. Les couronnes caduques sont marquées dans les sommets (alpha < 0,75) ;
// chaque arbre a son avance ou son retard (instance : a, de 0 à 1). Même calendrier que noyau/saisons.gd :
// jeunes feuilles vert tendre, puis jaune-roux, puis la couronne se vide par taches (feuilles qui tombent)
// jusqu'à ne laisser que la ramure (taches gris-brun, les branches nues).
shader_type spatial;
render_mode cull_disabled, specular_disabled;   // deux faces (on voit l'intérieur d'une couronne clairsemée) ; pas de reflet brillant

uniform float jour = 180.0;                 // jour de l'année du lieu (hémisphère nord : 0 = 1er janvier)
uniform vec2 debourre = vec2(95.0, 125.0);  // bourgeons [début, feuilles pleines] (jours)
uniform vec2 jaunit = vec2(268.0, 303.0);   // jaunissement [début, fin]
uniform vec2 chute = vec2(293.0, 335.0);    // chute des feuilles [début, fin]
uniform float ecart = 20.0;                 // jours d'écart entre l'arbre le plus précoce et le plus tardif
uniform float ramure = 0.38;                // part de la couronne gardée quand l'arbre est nu (branches)
uniform vec3 couleur_tendre : source_color = vec3(0.45, 0.58, 0.25);    // jeunes feuilles (charte)
uniform vec3 couleur_jaune : source_color = vec3(0.64, 0.56, 0.26);     // automne : jaune (charte)
uniform vec3 couleur_roux : source_color = vec3(0.54, 0.34, 0.19);      // automne : roux (charte)
uniform vec3 couleur_ramure : source_color = vec3(0.36, 0.32, 0.30);    // branches nues (charte)
uniform float neige_ligne = 99999.0;        // (1.50.0) altitude (m) au-dessus de laquelle il y a de la neige (climat)
uniform float neige_recente = 0.0;          // neige tombée ces dernières heures (0-1)
uniform vec3 neige_couleur : source_color = vec3(0.90, 0.92, 0.95);   // neige (charte)

varying vec3 teinte;                        // couleur de ce point de cet arbre (feuilles)
varying vec3 branches;                      // couleur des branches nues de cet arbre
varying float caduc;                        // 1 : couronne d'un feuillu (suit les saisons), 0 : le reste
varying float feuilles;                     // part des feuilles encore là (0 nu, 1 plein)
varying vec3 local;                         // position du point dans la forme (avant agrandissement)
varying float neige;                        // (1.50.0) neige posée sur ce point (dessus des branches, des cônes)

// Monte de 0 à 1 entre a et b.
float rampe(float a, float b, float x) {
	return clamp((x - a) / (b - a), 0.0, 1.0);
}

// Nombre au hasard (0-1) fixe pour une case de l'espace.
float hasard(vec3 c) {
	return fract(sin(dot(c, vec3(12.9898, 78.233, 37.719))) * 43758.5453);
}

void vertex() {
	vec3 base = COLOR.rgb * INSTANCE_CUSTOM.rgb;   // couleur de la pièce × nuance propre à l'arbre
	caduc = COLOR.a < 0.75 ? 1.0 : 0.0;     // couronne caduque (marquée dans foret.gd)
	local = VERTEX;                         // position dans la forme (les taches restent collées à l'arbre)
	float nuance = dot(INSTANCE_CUSTOM.rgb, vec3(0.333));   // clarté propre à l'arbre
	float j = jour + (INSTANCE_CUSTOM.a - 0.5) * ecart;      // jour vu par cet arbre (en avance ou en retard)
	if (j > 365.0) { j -= 365.0; }          // reste dans l'année
	if (j < 0.0) { j += 365.0; }
	feuilles = rampe(debourre.x, debourre.y, j) * (1.0 - rampe(chute.x, chute.y, j));
	float automne = rampe(jaunit.x, jaunit.y, j);
	float tendre = rampe(debourre.x, debourre.y, j) * (1.0 - rampe(debourre.y + 10.0, debourre.y + 45.0, j));
	vec3 couleur_automne = mix(couleur_jaune, couleur_roux, fract(INSTANCE_CUSTOM.a * 7.31));   // jaune ou roux selon l'arbre
	vec3 vert = mix(base, couleur_tendre * nuance, tendre * 0.7);   // jeunes feuilles : vert tendre
	teinte = mix(base, mix(vert, couleur_automne * nuance, automne), caduc);   // le reste (tronc, conifères) ne change pas
	branches = couleur_ramure * nuance;
	if (caduc < 0.5) { feuilles = 1.0; }    // conifères, troncs : toujours pleins
	float y = (MODEL_MATRIX * vec4(VERTEX, 1.0)).y;                       // altitude du point (m)
	float dessus = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz).y;  // 1 : face tournée vers le ciel
	neige = max(smoothstep(neige_ligne - 150.0, neige_ligne + 150.0, y), neige_recente) * smoothstep(0.1, 0.6, dessus);
}

void fragment() {
	vec3 c = teinte;                        // couleur des feuilles
	if (caduc > 0.5 && feuilles < 0.999) {
		float h = hasard(floor(local * 16.0));   // une tache (≈ 1/16 de la taille de l'arbre)
		if (h >= max(feuilles, ramure)) {
			discard;                        // ni feuille ni branche ici : on voit à travers
		}
		if (h >= feuilles) {
			c = branches;                   // branches nues
		}
	}
	c = mix(c, neige_couleur, neige * 0.85);   // (1.50.0) neige sur le dessus
	ALBEDO = c;                             // couleur
	ROUGHNESS = 0.95;                       // presque sans brillance
}
