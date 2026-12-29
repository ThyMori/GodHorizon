// Peau et habits du personnage (corps Quaternius, CC0). La peau vient des textures du modèle
// (couleur, relief, rugosité). Les habits sont dessinés par-dessus : la couleur des points
// (préparée par outils/preparer_personnage.py) dit quelle part de chaque point est couverte
// par la veste (rouge), le pantalon (vert) ou les chaussures (bleu).
shader_type spatial;
render_mode diffuse_burley;

uniform sampler2D peau : source_color, filter_linear_mipmap_anisotropic;      // couleur de la peau
uniform sampler2D relief_peau : hint_normal, filter_linear_mipmap_anisotropic; // relief (muscles, pores)
uniform sampler2D rugosite : hint_roughness_g, filter_linear_mipmap;          // rugosité (canal vert)
uniform vec3 couleur_veste : source_color = vec3(0.24, 0.27, 0.22);           // veste de toile vert olive
uniform vec3 couleur_pantalon : source_color = vec3(0.17, 0.18, 0.21);        // pantalon sombre
uniform vec3 couleur_chaussures : source_color = vec3(0.13, 0.11, 0.10);      // chaussures de marche brunes
uniform bool porte_veste = true;        // faux : pas de veste, on voit la peau (joueur/corps.gd)
uniform bool porte_pantalon = true;     // faux : pas de pantalon
uniform bool porte_chaussures = true;   // faux : pieds nus
uniform vec3 teint = vec3(1.0);         // (1.79.0) teint choisi : facteur sur la couleur de la peau (1 = celle du modèle)
uniform bool cacher_tete = false;   // 1re personne : efface la tête (alpha de la couleur des points = 1 - part de la tête)

// Bruit doux (0 à 1) sur une grille, pour les plis et l'usure du tissu.
float bruit(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);                                    // passage arrondi d'une case à l'autre
	float a = fract(sin(dot(i, vec2(12.9898, 78.233))) * 43758.5453);
	float b = fract(sin(dot(i + vec2(1.0, 0.0), vec2(12.9898, 78.233))) * 43758.5453);
	float c = fract(sin(dot(i + vec2(0.0, 1.0), vec2(12.9898, 78.233))) * 43758.5453);
	float d = fract(sin(dot(i + vec2(1.0, 1.0), vec2(12.9898, 78.233))) * 43758.5453);
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

void fragment() {
	// Tête effacée seulement tout près de la caméra (elle est dedans) : dans le calcul des ombres,
	// la « caméra » est la lumière, loin d'ici, et l'ombre garde donc sa tête.
	if (cacher_tete && COLOR.a < 0.7 && length(VERTEX) < 1.0 && (CAMERA_VISIBLE_LAYERS & 262144u) == 0u) {   // (1.99.1) le reflet (couche 19) garde la tête
		discard;
	}
	vec3 peau_brute = texture(peau, UV).rgb;                        // couleur d'origine de la peau à cet endroit
	vec3 peau_ici = peau_brute * teint;                             // couleur de la peau, selon le teint choisi
	// Part de chaque habit, avec un bord net (poignets, ceinture, chevilles).
	float veste = porte_veste ? smoothstep(0.4, 0.6, COLOR.r) : 0.0;
	float pantalon = porte_pantalon ? smoothstep(0.4, 0.6, COLOR.g) : 0.0;
	float chaussures = porte_chaussures ? smoothstep(0.4, 0.6, COLOR.b) : 0.0;
	float habit = clamp(veste + pantalon + chaussures, 0.0, 1.0);  // 1 = tissu ou cuir, 0 = peau
	vec3 tissu = couleur_veste * veste + couleur_pantalon * pantalon + couleur_chaussures * chaussures;
	tissu /= max(veste + pantalon + chaussures, 0.001);             // couleur de l'habit seul
	// Ombres de la texture (creux, plis du corps) gardées sur le tissu, sans la couleur de la peau.
	float ombre = clamp(dot(peau_brute, vec3(0.3, 0.59, 0.11)) / 0.42, 0.75, 1.15);
	// Tissage fin et usure irrégulière (taches plus claires ou plus sombres).
	float trame = 0.93 + 0.07 * sin(UV.x * 2600.0) * sin(UV.y * 2600.0);
	float usure = 0.85 + 0.3 * bruit(UV * 60.0);
	ALBEDO = mix(peau_ici, tissu * ombre * trame * usure, habit);
	// Relief : complet sur la peau, très adouci sur les habits (le tissu cache les muscles).
	NORMAL_MAP = mix(texture(relief_peau, UV).rgb, vec3(0.5, 0.5, 1.0), habit * 0.7);
	// Rugosité : celle de la peau, tissu mat, cuir un peu plus brillant.
	float r_habit = mix(0.92, 0.55, chaussures);
	ROUGHNESS = mix(texture(rugosite, UV).g, r_habit, habit);
	SPECULAR = mix(0.5, 0.25, habit);                               // le tissu renvoie peu de reflets
}
