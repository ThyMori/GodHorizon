// Murs et toits des bâtiments (scripts/batiments.gd). La couleur vient des sommets.
// Sur les murs, UV = (distance le long du mur, hauteur au-dessus du sol) en mètres, et
// UV2 = (hauteur du mur, longueur du mur) : le shader y dessine, étage par étage (3 m),
// des fenêtres à encadrement clair et des volets, et une porte au rez-de-chaussée.
// L'alpha de la couleur est un tirage propre au bâtiment : couleur des volets, fenêtres absentes…
shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

varying vec2 mur;      // position sur le mur (m), ou (-1, -1) sur un toit
varying vec2 dims;     // hauteur et longueur du mur (m)
varying vec4 teinte;   // couleur du mur ou du toit, et tirage du bâtiment

// Couleurs de volets courantes en France : vert sapin, bleu gris, blanc, bois brun, gris clair.
const vec3 VOLETS[5] = vec3[5](vec3(0.18, 0.30, 0.22), vec3(0.36, 0.45, 0.52), vec3(0.85, 0.85, 0.82),
	vec3(0.35, 0.24, 0.16), vec3(0.62, 0.64, 0.64));

void vertex() {
	mur = UV;
	dims = UV2;
	teinte = COLOR;
}

// 1 entre a et b, 0 ailleurs, avec un bord adouci d'environ un pixel (pas de scintillement au loin).
float bande(float v, float a, float b) {
	float w = fwidth(v) * 0.75 + 0.0001;
	return smoothstep(a - w, a + w, v) - smoothstep(b - w, b + w, v);
}

// Nombre pseudo-aléatoire entre 0 et 1 à partir de deux nombres.
float hasard(vec2 p) {
	return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453);
}

void fragment() {
	vec3 c = teinte.rgb;                                   // couleur du mur ou du toit (sRGB, convertie à la fin)
	float rugosite = 0.9;                                  // crépi, pierre, tuiles : mats
	float brillance = 0.3;
	if (mur.x >= 0.0 && dims.x > 2.2) {                    // un mur assez haut pour des fenêtres
		float etage = floor(mur.y / 3.0);                  // numéro de l'étage (0 = rez-de-chaussée)
		float y = mur.y - etage * 3.0;                     // hauteur dans l'étage (0 à 3 m)
		float pas = 2.6 + 0.8 * fract(teinte.a * 7.0);     // écart entre fenêtres, propre au bâtiment
		float nb = floor((dims.y - 0.8) / pas);            // fenêtres qui tiennent sur ce mur
		float sous_corniche = step((etage + 1.0) * 3.0 - 0.4, dims.x + 0.01);   // étage entier sous le toit
		if (nb >= 1.0 && mur.y > 0.0 && sous_corniche > 0.5) {
			float x = mur.x - (dims.y - nb * pas) * 0.5;   // fenêtres centrées sur le mur
			float col = floor(x / pas);                    // numéro de la fenêtre
			float dx = x - (col + 0.5) * pas;              // écart au milieu de la fenêtre (m)
			float ici = step(0.0, col) * step(col, nb - 1.0);
			float tirage = hasard(vec2(col + dims.y * 3.1, etage + teinte.a * 17.0));
			ici *= step(0.12, tirage);                     // quelques fenêtres absentes (pas de grille parfaite)
			bool porte = etage < 0.5 && tirage > 0.9 && dims.y > 4.0;   // une porte de temps en temps en bas
			float bas = porte ? 0.0 : 0.95;                // la porte part du sol
			float haut = porte ? 2.15 : 2.3;
			float demi = porte ? 0.5 : 0.55;
			float vitre = bande(dx, -demi, demi) * bande(y, bas, haut) * ici;
			float cadre = bande(dx, -demi - 0.08, demi + 0.08) * bande(y, bas - 0.08, haut + 0.08) * ici;
			float numero_volet = floor(fract(teinte.a * 3.7) * 6.0);   // 5 = pas de volets
			float volet = (bande(dx, -demi - 0.48, -demi - 0.1) + bande(dx, demi + 0.1, demi + 0.48))
				* bande(y, bas, haut) * ici * (porte ? 0.0 : 1.0) * step(numero_volet, 4.5);
			vec3 couleur_volet = VOLETS[int(clamp(numero_volet, 0.0, 4.0))];
			c = mix(c, vec3(0.92, 0.92, 0.90), cadre);    // encadrement clair
			c = mix(c, couleur_volet, volet);              // volets ouverts de chaque côté
			vec3 verre = porte ? vec3(0.22, 0.15, 0.10) : vec3(0.06, 0.08, 0.10);   // porte en bois ou vitre sombre
			c = mix(c, verre, vitre);
			rugosite = mix(rugosite, porte ? 0.7 : 0.08, vitre);   // la vitre brille (reflète le ciel)
			brillance = mix(brillance, 0.6, vitre);
		}
		float soubassement = 1.0 - smoothstep(0.0, 0.5, mur.y);   // bas du mur un peu plus sombre
		c *= 1.0 - 0.15 * soubassement;
	}
	ALBEDO = pow(clamp(c, 0.0, 1.0), vec3(2.2));            // couleurs choisies « à l'œil » (sRGB) → linéaires
	ROUGHNESS = rugosite;
	SPECULAR = brillance;
}
