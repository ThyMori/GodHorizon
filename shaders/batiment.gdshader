// Murs et toits des bâtiments (scripts/batiments.gd). La couleur vient des sommets.
// Sur les murs, UV = (distance le long du mur, hauteur au-dessus du sol) en mètres, et
// UV2 = (hauteur du mur, longueur du mur) : le shader y dessine, étage par étage (3 m),
// des fenêtres à deux battants qui reflètent le ciel, des volets battants ou roulants,
// une porte ou une porte de garage au rez-de-chaussée, une descente de gouttière.
// Partout : grain du crépi, soubassement plus sombre, ombre sous le débord du toit.
// Toits en pente : rangées de tuiles ou d'ardoises, tuiles un peu différentes, coulures.
// L'alpha de la couleur est un tirage propre au bâtiment : couleur des volets, fenêtres absentes…
// CUSTOM0 (batiments._vieillir) : r = maison médiévale (colombages, petits carreaux, volets de bois),
// g = maison abandonnée post-apo (vitres cassées, fenêtres condamnées, suie, rouille, toit percé),
// b = usure (coulures, mousse, couleurs passées).
shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

uniform float part_roulants = 0.5;   // part des maisons à volets roulants (selon la région, batiments.gd)
uniform bool tuiles_canal = false;   // Sud : tuiles rondes ; ailleurs tuiles plates
uniform float neige_tombee = 0.0;    // neige tombée pendant la partie (ambiance.gd) : toits blancs
uniform float part_volets = 1.0;     // part des maisons à volets battants (peu hors d'Europe)
// Photos de détail (scripts/textures.gd) : 0 crépi, 1 tuiles canal, 2 tuiles plates, 3 ardoise.
uniform sampler2DArray textures_bati : filter_linear_mipmap_anisotropic, repeat_enable;
uniform bool textures_pretes = false;
uniform float nuit = 0.0;                // 0 le jour, 1 la nuit (eclairage.gd) : fenêtres allumées
uniform float fenetres_allumees = 0.0;   // part des fenêtres allumées selon l'heure locale

varying vec2 mur;      // position sur le mur (m), ou (-1, -1) sur un toit
varying vec2 dims;     // hauteur et longueur du mur (m)
varying vec4 teinte;   // couleur du mur ou du toit, et tirage du bâtiment
varying vec3 pos_monde;     // position dans le monde (grain, rangées de tuiles)
varying vec3 normale_monde; // orientation de la face dans le monde
varying vec3 vieux;         // médiéval, post-apo, usure (0 à 1)

// Couleurs de volets courantes en France : vert sapin, bleu gris, blanc, bois brun, gris clair.
const vec3 VOLETS[5] = vec3[5](vec3(0.18, 0.30, 0.22), vec3(0.36, 0.45, 0.52), vec3(0.85, 0.85, 0.82),
	vec3(0.35, 0.24, 0.16), vec3(0.62, 0.64, 0.64));

void vertex() {
	mur = UV;
	dims = UV2;
	teinte = COLOR;
	pos_monde = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	normale_monde = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	vieux = CUSTOM0.rgb;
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

// Bruit doux en 2D (grain du crépi, salissures).
float bruit(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hasard(i), hasard(i + vec2(1, 0)), f.x), mix(hasard(i + vec2(0, 1)), hasard(i + vec2(1, 1)), f.x), f.y);
}

void fragment() {
	vec3 c = teinte.rgb;                                   // couleur du mur ou du toit (sRGB, convertie à la fin)
	vec3 lueur = vec3(0.0);                                // lumière qui sort des fenêtres la nuit (linéaire)
	float rugosite = 0.9;                                  // crépi, pierre, tuiles : mats
	float brillance = 0.3;
	vec3 n = normale_monde;
	vec3 travers = normalize(cross(n, vec3(0.0, 1.0, 0.0)) + vec3(0.0001));   // horizontale le long de la face
	vec2 plan = vec2(dot(pos_monde, travers), pos_monde.y); // position sur la face (m), même pour les pignons
	bool ardoise = teinte.b > teinte.r;                    // l'ardoise est bleu-gris, les tuiles rouges ou brunes
	// Photos lues ici, hors de tout « if » (niveaux de flou justes) : crépi et couverture du toit.
	vec3 photo_mur = vec3(1.0);
	vec3 photo_toit = vec3(1.0);
	if (textures_pretes) {
		photo_mur = texture(textures_bati, vec3(plan / 1.6, 0.0)).rgb * 2.0;
		float couche_toit = ardoise ? 3.0 : (tuiles_canal ? 1.0 : 2.0);
		photo_toit = texture(textures_bati, vec3(plan.x / 2.0, -plan.y / 1.3, couche_toit)).rgb * 2.0;   // 2 m de toit par photo (1,3 m de haut à 40°)
	}

	if (abs(n.y) < 0.3) {
		// ---------- Murs ----------
		// Grain du crépi et taches d'humidité, partout (pignons compris).
		float grain = bruit(plan * 9.0) * 0.5 + bruit(plan * 31.0) * 0.5;
		float taches = bruit(plan * 0.6 + teinte.a * 13.0);
		c *= textures_pretes ? photo_mur : vec3(0.93 + 0.1 * grain);   // crépi photographié (ou grain calculé)
		c *= 1.0 - 0.08 * smoothstep(0.55, 0.85, taches);
		if (mur.x >= 0.0) {
			float soubassement = 1.0 - smoothstep(0.35, 0.45, mur.y);   // bande du bas (enduit plus sombre)
			c *= 1.0 - 0.18 * soubassement;
			// Ombre sous le débord du toit, et gouttière tout en haut.
			float sous_toit = smoothstep(abs(dims.x) - 0.6, abs(dims.x) - 0.05, mur.y);   // hauteur négative = église
			c *= 1.0 - 0.3 * sous_toit;
			// Descente de gouttière à un bout du mur (une maison sur deux).
			float descente = bande(mur.x, 0.18, 0.28) * step(0.5, fract(teinte.a * 11.0)) * step(4.0, dims.y);
			c = mix(c, vec3(0.55, 0.55, 0.53), descente);
		}
		// Usure (toutes les maisons) : coulures sombres depuis le haut, verdissement au pied, couleurs passées.
		float coulure = bruit(vec2(plan.x * 3.0, plan.y * 0.25 + teinte.a * 9.0));
		c *= 1.0 - 0.25 * vieux.b * smoothstep(0.45, 0.8, coulure);
		if (mur.x >= 0.0) {
			float pied_mur = 1.0 - smoothstep(0.0, 1.3, mur.y);
			c = mix(c, vec3(0.30, 0.34, 0.22), 0.45 * vieux.b * pied_mur * bruit(plan * 2.0));
		}
		c = mix(c, vec3(dot(c, vec3(0.3, 0.59, 0.11))), 0.3 * vieux.b);
		// Médiéval : rez-de-chaussée en pierre, étages à colombages (poutres brunes sur torchis clair).
		if (vieux.r > 0.5 && mur.x >= 0.0 && dims.x > 2.2) {
			float etage_bois = step(2.8, mur.y) * step(mur.y, dims.x - 0.15);
			float poteau = bande(fract(mur.x / 1.3), 0.0, 0.11);                  // poteaux tous les 1,30 m
			float sabliere = bande(fract((mur.y - 2.8) / 3.0), 0.0, 0.06);       // poutre à chaque étage
			float panneau = floor(mur.x / 1.3);
			float sens = mod(panneau, 2.0) < 0.5 ? 1.0 : -1.0;                   // croix de Saint-André alternées
			float diag = abs(fract(mur.x / 1.3) - fract((mur.y - 2.8) / 3.0 * sens + (sens < 0.0 ? 1.0 : 0.0)));
			float guette = bande(diag, -0.05, 0.05) * step(0.5, hasard(vec2(panneau, floor((mur.y - 2.8) / 3.0) + teinte.a)));
			float bois = clamp(poteau + sabliere + guette, 0.0, 1.0);
			vec3 torchis = vec3(0.86, 0.80, 0.66) * (0.92 + 0.1 * bruit(plan * 5.0));
			vec3 poutre = vec3(0.24, 0.16, 0.10) * (0.85 + 0.2 * bruit(plan * vec2(1.0, 12.0)));
			c = mix(c, mix(torchis, poutre, bois), etage_bois);
			c = mix(c, c * vec3(0.92, 0.90, 0.86), (1.0 - etage_bois) * step(mur.y, 2.8));   // pierre grise en bas
		}
		if (mur.x >= 0.0 && dims.x < -2.2) {
			// Église (hauteur de mur négative, monuments.gd) : grands vitraux en ogive tous les 4 m,
			// verre sombre aux petits carreaux colorés, encadrement de pierre plus claire.
			float h = -dims.x;
			float pas = 4.0;
			float nb = floor((dims.y - 1.0) / pas);
			float x = mur.x - (dims.y - nb * pas) * 0.5;
			float col = floor(x / pas);
			float dx = x - (col + 0.5) * pas;
			float ici = step(0.0, col) * step(col, nb - 1.0) * step(1.0, nb);
			float bas = 2.2;
			float haut_v = max(bas + 1.5, h - 1.2);             // haut du vitrail
			float demi = 0.55;
			float arc_y = haut_v - demi;                         // l'ogive commence une demi-largeur sous le haut
			float dans_arc = (mur.y > arc_y) ? (1.0 - step(demi * sqrt(max(0.0, 1.0 - pow((mur.y - arc_y) / demi, 2.0))), abs(dx))) : 1.0;
			float vitre = bande(dx, -demi, demi) * bande(mur.y, bas, haut_v) * dans_arc * ici;
			float cadre = bande(dx, -demi - 0.15, demi + 0.15) * bande(mur.y, bas - 0.15, haut_v + 0.15) * ici;
			c = mix(c, c * 1.15, cadre);
			vec2 carreau = floor(vec2(dx, mur.y) / 0.18);
			float t = hasard(carreau + col * 7.0);
			vec3 couleur_verre = t < 0.25 ? vec3(0.35, 0.08, 0.08) : (t < 0.5 ? vec3(0.08, 0.12, 0.35) : (t < 0.65 ? vec3(0.30, 0.25, 0.06) : vec3(0.10, 0.11, 0.12)));
			float plomb = max(bande(fract(dx / 0.18), 0.0, 0.08), bande(fract(mur.y / 0.18), 0.0, 0.08));
			c = mix(c, mix(couleur_verre, vec3(0.05), plomb), vitre);
			lueur += couleur_verre * (1.0 - plomb) * vitre * nuit * step(0.2, fenetres_allumees) * 1.2;   // office du soir : vitraux éclairés
			rugosite = mix(rugosite, 0.3, vitre);
		}
		if (mur.x >= 0.0 && dims.x > 2.2) {                // un mur assez haut pour des fenêtres
			float etage = floor(mur.y / 3.0);              // numéro de l'étage (0 = rez-de-chaussée)
			float y = mur.y - etage * 3.0;                 // hauteur dans l'étage (0 à 3 m)
			float pas = 2.6 + 0.8 * fract(teinte.a * 7.0); // écart entre fenêtres, propre au bâtiment
			float nb = floor((dims.y - 0.8) / pas);        // fenêtres qui tiennent sur ce mur
			float sous_corniche = step((etage + 1.0) * 3.0 - 0.4, dims.x + 0.01);   // étage entier sous le toit
			if (nb >= 1.0 && mur.y > 0.0 && sous_corniche > 0.5) {
				float x = mur.x - (dims.y - nb * pas) * 0.5;   // fenêtres centrées sur le mur
				float col = floor(x / pas);                // numéro de la fenêtre
				float dx = x - (col + 0.5) * pas;          // écart au milieu de la fenêtre (m)
				float ici = step(0.0, col) * step(col, nb - 1.0);
				float tirage = hasard(vec2(col + dims.y * 3.1, etage + teinte.a * 17.0));
				ici *= step(0.12, tirage);                 // quelques fenêtres absentes (pas de grille parfaite)
				bool rdc = etage < 0.5;
				bool garage = rdc && tirage > 0.82 && tirage <= 0.9 && dims.x < 8.0 && pas > 2.7;   // maison : porte de garage
				bool porte = rdc && tirage > 0.9 && dims.y > 4.0;   // une porte de temps en temps en bas
				float bas = (porte || garage) ? 0.0 : 0.95;    // les portes partent du sol
				float haut = porte ? 2.15 : (garage ? 2.05 : 2.3);
				float demi = porte ? 0.5 : (garage ? 1.2 : 0.55);
				float ouverture = bande(dx, -demi, demi) * bande(y, bas, haut) * ici;
				float cadre = bande(dx, -demi - 0.08, demi + 0.08) * bande(y, bas - 0.08, haut + 0.08) * ici;
				bool roulants = fract(teinte.a * 5.3) < part_roulants && vieux.r < 0.5 && vieux.g < 0.5;   // volets roulants (pas sur les vieilles maisons)
				float numero_volet = floor(fract(teinte.a * 3.7) * 6.0);   // 5 = pas de volets
				float battants = (bande(dx, -demi - 0.48, -demi - 0.1) + bande(dx, demi + 0.1, demi + 0.48))
					* bande(y, bas, haut) * ici * ((porte || garage || roulants) ? 0.0 : 1.0) * step(numero_volet, 4.5)
					* step(fract(teinte.a * 2.9), part_volets);   // hors d'Europe, peu de maisons à volets
				vec3 couleur_volet = VOLETS[int(clamp(numero_volet, 0.0, 4.0))];
				if (vieux.r > 0.5) {
					couleur_volet = vec3(0.30, 0.20, 0.12);  // médiéval : volets de bois brut
				}
				c = mix(c, vec3(0.92, 0.92, 0.90), cadre);  // encadrement clair
				c = mix(c, couleur_volet, battants);        // volets ouverts de chaque côté
				// Vitre : reflet du ciel plus clair en haut, petit bois au milieu (deux battants), parfois un rideau.
				vec3 verre = mix(vec3(0.05, 0.06, 0.07), vec3(0.30, 0.33, 0.37), smoothstep(bas, haut, y) * 0.7);
				float rideau = step(0.55, hasard(vec2(col * 1.7, etage + teinte.a * 5.0))) * (1.0 - smoothstep(bas + 0.9, bas + 1.0, y));
				verre = mix(verre, vec3(0.62, 0.60, 0.55), rideau * 0.7);
				float petit_bois = bande(dx, -0.03, 0.03);
				if (vieux.r > 0.5) {                         // médiéval : petits carreaux sertis de plomb
					petit_bois = max(petit_bois, max(bande(fract(dx / 0.22), 0.0, 0.12), bande(fract(y / 0.22), 0.0, 0.12)));
				}
				verre = mix(verre, vieux.r > 0.5 ? vec3(0.12, 0.11, 0.10) : vec3(0.92, 0.92, 0.90), petit_bois);
				vec3 remplissage = verre;
				float sort_vitre = 1.0;                      // 0 : vitre cassée ou condamnée (pas de lumière derrière)
				float visible_vitre = 1.0;                   // part de la vitre non cachée par un volet roulant
				float lisse = 0.22;                          // vitre : reflet du soleil étalé (un point minuscule et éblouissant coûtait cher)
				if (porte) {
					remplissage = vec3(0.22, 0.15, 0.10);   // porte en bois
					lisse = 0.7;
				} else if (garage) {
					// Porte de garage sectionnelle : blanc cassé, rainures tous les 50 cm.
					float rainure = 1.0 - 0.25 * bande(fract(y / 0.5), 0.0, 0.06);
					remplissage = vec3(0.86, 0.85, 0.80) * rainure;
					lisse = 0.6;
				} else if (roulants) {
					// Volet roulant : coffre au-dessus, tablier plus ou moins descendu, lames horizontales.
					float descendu = pow(hasard(vec2(col + 3.3, etage * 2.1 + teinte.a)), 1.5) * 0.9;
					float tablier = step(haut - descendu * (haut - bas), y);
					float lames = 0.88 + 0.12 * step(0.5, fract(y / 0.055));
					vec3 couleur_roulant = mix(vec3(0.88, 0.87, 0.84), vec3(0.62, 0.60, 0.56), step(0.7, fract(teinte.a * 9.1)));
					remplissage = mix(verre, couleur_roulant * lames, tablier);
					visible_vitre = 1.0 - tablier;
					lisse = mix(0.22, 0.6, tablier);
					float coffre = bande(dx, -demi - 0.05, demi + 0.05) * bande(y, haut + 0.08, haut + 0.3) * ici;
					c = mix(c, couleur_roulant, coffre);
				}
				// Post-apo : vitres cassées (trou noir, éclats) ou fenêtres condamnées par des planches,
				// suie au-dessus des ouvertures, coulures de rouille sous l'appui.
				if (vieux.g > 0.5) {
					float sort = hasard(vec2(col * 3.7 + 1.0, etage * 5.1 + teinte.a * 23.0));
					float abime = (vieux.g - 0.5) * 2.0;     // 0 à 1 : maison plus ou moins abandonnée
					if (sort < 0.45 * abime + 0.15) {
						float eclat = step(0.55, hasard(floor(vec2(dx, y) / 0.12) + col));
						remplissage = mix(vec3(0.015), verre, eclat * smoothstep(bas + 0.5, bas, y));   // éclats restés en bas
						lisse = 0.9;
						sort_vitre = 0.0;
					} else if (sort < 0.8 * abime + 0.2) {
						float planche = bande(fract(y / 0.22), 0.03, 0.97);
						float teinte_planche = 0.75 + 0.35 * hasard(vec2(floor(y / 0.22), col));
						remplissage = mix(vec3(0.03), vec3(0.36, 0.30, 0.24) * teinte_planche, planche);
						ouverture = max(ouverture, cadre * planche);   // les planches débordent sur l'encadrement
						lisse = 0.9;
						sort_vitre = 0.0;
					}
					float suie = bande(dx, -demi, demi) * smoothstep(haut + 1.2, haut, y) * step(haut, y) * step(0.5, sort) * ici;
					c *= 1.0 - 0.6 * suie;
					float rouille = (bande(dx, -demi, -demi + 0.12) + bande(dx, demi - 0.12, demi)) * smoothstep(bas - 1.2, bas, y) * step(y, bas) * ici;
					c = mix(c, vec3(0.42, 0.22, 0.10), 0.6 * rouille * bruit(vec2(dx * 10.0, y * 3.0)));
				}
				c = mix(c, remplissage, ouverture);
				// La nuit, une part des fenêtres est allumée (lampe chaude, parfois la lueur bleue d'un écran).
				// Pas les portes, ni les vitres cassées ou condamnées, ni derrière un volet roulant baissé.
				if (!porte && !garage && sort_vitre > 0.5) {
					float tire = hasard(vec2(col * 5.3 + etage * 1.7, teinte.a * 31.0 + dims.y));
					float allumee = step(tire, fenetres_allumees) * nuit;
					vec3 lampe = vieux.r > 0.5 ? vec3(1.0, 0.45, 0.15) : (fract(tire * 13.7) < 0.12 ? vec3(0.45, 0.6, 1.0) : vec3(1.0, 0.62, 0.32));
					float voile = mix(1.0, 1.6, rideau);         // un rideau tiré diffuse la lumière
					lueur += lampe * allumee * ouverture * (1.0 - petit_bois) * visible_vitre * voile * 0.9;
				}
				rugosite = mix(rugosite, lisse, ouverture);   // la vitre brille (reflète le ciel)
				brillance = mix(brillance, 0.6, ouverture);
			}
		}
	} else if (n.y < -0.3) {
		// ---------- Sous-face du débord de toit : lames (bois ou PVC), couleur venue des sommets ----------
		vec2 sens = normalize(dims + vec2(0.0001));                 // direction des lames (UV2), dans le plan
		float travers_lames = dot(pos_monde.xz, vec2(-sens.y, sens.x));   // position en travers des lames (m)
		float lame = travers_lames / 0.1;                           // lames de 10 cm
		c *= 1.0 - 0.3 * bande(fract(lame), 0.0, 0.07);             // rainure entre deux lames
		c *= 0.9 + 0.12 * hasard(vec2(floor(lame), 3.0));           // chaque lame un peu différente
		c *= 0.9 + 0.1 * bruit(pos_monde.xz * vec2(4.0, 4.0) + sens * 20.0);   // veinage, salissures
		rugosite = 0.8;
	} else if (n.y < 0.97) {
		// ---------- Toit en pente : tuiles ou ardoises ----------
		float hauteur_rang = ardoise ? 0.13 : 0.22;        // écart vertical entre deux rangées
		float largeur_tuile = ardoise ? 0.3 : 0.24;
		float rang = plan.y / hauteur_rang;
		float decale = mod(floor(rang), 2.0) * 0.5;        // joints décalés d'une rangée à l'autre
		float le_long = plan.x / largeur_tuile + decale;
		float f = fract(rang);
		if (textures_pretes) {
			c *= photo_toit;                               // tuiles ou ardoises photographiées
		} else {
			c *= 0.72 + 0.28 * smoothstep(0.0, 0.3, f);    // ombre du bas de chaque rangée (recouvrement)
			if (ardoise) {
				c *= 1.0 - 0.15 * bande(fract(le_long), 0.0, 0.04);   // joints entre ardoises
			} else {
				c *= 0.86 + 0.14 * sin(fract(le_long) * 3.1416);     // tuile bombée
			}
			c *= 0.88 + 0.24 * hasard(vec2(floor(le_long), floor(rang)));   // chaque tuile un peu différente
		}
		float coulures = bruit(vec2(plan.x * 2.0, plan.y * 0.15) + teinte.a * 7.0);   // mousse et salissures en coulures
		c *= 1.0 - 0.18 * smoothstep(0.5, 0.85, coulures);
		rugosite = ardoise ? 0.55 : 0.8;                   // l'ardoise brille un peu sous la pluie
		// Mousse sur les vieux toits, et trous dans les toits des maisons abandonnées (charpente noire).
		c = mix(c, vec3(0.22, 0.27, 0.16), 0.5 * vieux.b * smoothstep(0.6, 0.8, bruit(plan * 1.3 + teinte.a * 4.0)));
		float trou = step(0.5, vieux.g) * smoothstep(0.80, 0.83, bruit(plan * 0.45 + teinte.a * 17.0));
		c = mix(c, vec3(0.02), trou);
		rugosite = mix(rugosite, 1.0, trou);
	} else {
		// ---------- Toit plat : gravillons ou membrane ----------
		c *= 0.85 + 0.2 * bruit(pos_monde.xz * 6.0);
	}
	// Neige sur les toits (pas sur les murs ni dessous) : par plaques d'abord, puis partout.
	if (n.y > 0.3 && neige_tombee > 0.0) {
		float plaques = bruit(pos_monde.xz * 0.7) * 0.6 + 0.2;
		float couvert = smoothstep(plaques - 0.15, plaques + 0.05, neige_tombee * 1.2) * smoothstep(0.3, 0.6, n.y);
		c = mix(c, vec3(0.88, 0.90, 0.94), couvert);
		rugosite = mix(rugosite, 0.6, couvert);
	}
	ALBEDO = pow(clamp(c, 0.0, 1.0), vec3(2.2));            // couleurs choisies « à l'œil » (sRGB) → linéaires
	ROUGHNESS = rugosite;
	SPECULAR = brillance;
	EMISSION = lueur;
}
