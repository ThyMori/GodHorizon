// Gouttes sur l'objectif (1.74.0) : pluie ou neige qui se posent sur « la caméra ». Trois couches (petites gouttes
// fixes, grosses gouttes fixes, gouttes qui coulent en laissant une traînée), chacune dans une grille de cases
// (une seule case lue par pixel : peu coûteux). Chaque goutte a sa propre vie : elle grossit, reste, rétrécit.
// « mouille » (0 à 1) règle combien de gouttes existent ; quand il baisse, elles rétrécissent une à une (séchage).
// Neige : mêmes cases, mais ce sont des flocons blancs posés qui fondent en gouttes claires.
// « buee » : voile léger et flou sur les bords de l'écran, percé là où une goutte est posée.
shader_type canvas_item;

uniform sampler2D ecran : hint_screen_texture, filter_linear_mipmap, repeat_disable;
uniform float mouille : hint_range(0.0, 1.0) = 0.0;     // quantité d'eau sur l'objectif
uniform float neige : hint_range(0.0, 1.0) = 0.0;       // 1 : ce sont des flocons qui fondent
uniform float buee : hint_range(0.0, 1.0) = 0.0;        // voile de condensation (bords)
uniform float rapport = 1.7778;                         // largeur / hauteur de l'écran

vec3 hasard(vec2 id) {                                  // trois nombres au hasard (0 à 1) par case
	vec3 p = fract(vec3(id.xyx) * vec3(0.1031, 0.1030, 0.0973));
	p += dot(p, p.yzx + 33.33);
	return fract((p.xxy + p.yzz) * p.zyx);
}

// Une couche de gouttes fixes. Retourne : xy = pente de la goutte (réfraction), z = masque, w = reflet.
vec4 fixes(vec2 uv, float echelle, float graine, float duree) {
	vec2 p = vec2(uv.x * rapport, uv.y) * echelle + graine * 7.3;
	vec2 id = floor(p);
	vec2 f = fract(p) - 0.5;
	vec3 h = hasard(id + graine);
	float vie = fract(h.z + TIME * duree);               // 0 à 1 : naissance → mort de cette goutte
	float present = smoothstep(h.y * 0.75, h.y * 0.75 + 0.15, mouille) * step(h.x, 0.42 - 0.1 * neige);   // (1.88.0) une case sur ~2,4 seulement : bien moins de gouttes   // (neige : moins de flocons que de gouttes)   // la goutte existe si assez mouillé, sinon elle fond
	float taille = (0.06 + 0.1 * h.y * h.y) * (1.0 - 0.3 * neige);   // (1.88.0) gouttes plus petites   // beaucoup de petites, peu de grosses                      // rayon (en case)
	taille *= smoothstep(0.0, 0.15, vie) * (1.0 - smoothstep(0.75, 1.0, vie)) * present;
	vec2 c = (h.xy - 0.5) * 0.5;                          // position dans la case
	vec2 d = (f - c) / max(taille, 0.001);
	float r2 = dot(d, d);
	float masque = smoothstep(1.0, 0.82, r2);
	vec2 pente = d * masque * 0.6;
	float reflet = pow(max(0.0, dot(normalize(vec3(d, sqrt(max(1.0 - r2, 0.0)))), normalize(vec3(-0.5, 0.6, 0.6)))), 40.0) * masque;
	return vec4(pente, masque * step(0.002, taille), reflet);
}

// Gouttes qui coulent : une goutte par colonne, qui descend par à-coups en laissant une traînée.
vec4 coulantes(vec2 uv, float echelle, float graine) {
	vec2 p = vec2(uv.x * rapport * echelle, uv.y * echelle * 0.5 + graine * 3.1);
	vec2 id = floor(p);
	vec2 f = fract(p);
	vec3 h = hasard(id + graine * 5.0);
	float actif = smoothstep(0.35 + 0.5 * h.x, 0.4 + 0.5 * h.x, mouille) * (1.0 - neige) * step(h.y, 0.45);   // (1.88.0) une colonne sur ~2 seulement ; pas de gouttes qui coulent pour la neige   // seulement quand il y a assez d'eau
	float t = fract(TIME * (0.02 + 0.03 * h.y) + h.z);   // avancée de la goutte dans la case (0 haut → 1 bas)
	float yg = 0.1 + 0.8 * clamp(t + 0.04 * sin(t * 34.0 + h.x * 9.0), 0.0, 1.0);   // descend (uv.y croît vers le bas), par à-coups
	float xg = 0.5 + (h.x - 0.5) * 0.4 + sin(t * 18.0 + h.z * 6.0) * 0.06;
	vec2 d = vec2((f.x - xg) * 2.2, (f.y - yg) * 1.4) / (0.13 + 0.05 * h.y);   // goutte plus fine, un peu allongée
	float r2 = dot(d, d);
	float tete = smoothstep(1.0, 0.8, r2) * actif;
	float trainee = smoothstep(1.0, 0.2, abs(f.x - xg) / 0.03) * step(f.y, yg) * smoothstep(1.0, 0.0, (yg - f.y) * 1.6) * 0.35 * actif;   // sillage au-dessus (uv.y vers le bas)
	vec2 pente = d * tete * 0.9 + vec2((f.x - xg) * 4.0, 0.0) * trainee * 0.2;
	float reflet = pow(max(0.0, dot(normalize(vec3(d, sqrt(max(1.0 - r2, 0.0)))), normalize(vec3(-0.5, 0.6, 0.6)))), 24.0) * tete;
	return vec4(pente, max(tete, trainee * 0.6), reflet);
}

void fragment() {
	vec2 uv = SCREEN_UV;
	vec4 a = fixes(uv, 13.0, 0.0, 0.021);               // petites gouttes (≈ 20 cases en largeur)
	vec4 b = fixes(uv, 6.0, 1.0, 0.013);                // grosses gouttes
	vec4 c = coulantes(uv, 8.0, 2.0);
	// Les gouttes se cumulent : on garde la pente la plus forte (on les additionne, bornée).
	vec2 pente = a.xy * a.z + b.xy * b.z + c.xy * c.z;
	float masque = clamp(max(max(a.z, b.z), c.z), 0.0, 1.0);
	float reflet = clamp(a.w + b.w + c.w, 0.0, 1.0);
	// Vue à travers une goutte : image décalée (la goutte est une petite loupe) et un peu floue.
	vec2 decale = uv - pente * 0.03;
	vec3 net = textureLod(ecran, uv, 0.0).rgb;
	vec3 goutte = textureLod(ecran, decale, 1.2).rgb;
	// Voile de buée : flou léger qui monte du bord de l'écran, percé par les gouttes.
	vec2 q = uv * 2.0 - 1.0;
	float bord = smoothstep(0.35, 1.25, length(q * vec2(0.85, 1.0)));
	float voile = buee * bord;
	vec3 flou = textureLod(ecran, uv, 2.6).rgb;
	vec3 sol = mix(net, mix(flou, vec3(dot(flou, vec3(0.333))) + 0.06, 0.35), voile * (1.0 - masque));
	vec3 col = mix(sol, goutte, masque);
	// Pluie : bord un peu plus sombre (l'eau épaissit au bord de la goutte) et reflet blanc.
	float epaisseur = smoothstep(0.0, 1.0, length(pente));
	col *= 1.0 - 0.07 * epaisseur * (1.0 - neige);
	col += reflet * 0.18 * (1.0 - 0.5 * neige);
	// Neige : le flocon posé est blanc et opaque, et devient une goutte claire en fondant (l'âge est lu sur la taille).
	float etoile = 0.86 + 0.14 * cos(6.0 * atan(pente.y, pente.x + 0.0001));   // six branches : l'intérieur du flocon n'est pas uniforme
	float flocon = masque * neige * etoile;
	col = mix(col, vec3(0.93, 0.95, 1.0) * (0.78 + 0.22 * (1.0 - epaisseur)), flocon * 0.6);
	COLOR = vec4(col, 1.0);
}
