// Matière des bateaux du trafic (1.98.0). La couleur vient des sommets (interface/charte.gd) ; là où l'alpha du sommet vaut 1,
// la couleur du sommet est multipliée par la teinte du bateau (données par instance : coque rouge, bleue, verte, noire…),
// là où il vaut 0, elle reste telle quelle (château blanc, conteneurs, vitres). La teinte ne dépend que du bateau :
// elle ne change plus quand il bouge (avant 1.98.0 elle était tirée de sa position, donc elle clignotait).
shader_type spatial;
render_mode cull_disabled;          // voiles, drapeaux et coques minces : visibles des deux côtés

varying vec4 couleur_sommet;        // couleur du sommet (alpha = part teintée)
varying vec3 teinte;                // teinte du bateau

void vertex() {
	couleur_sommet = COLOR;
	teinte = INSTANCE_CUSTOM.rgb;
}

void fragment() {
	vec3 base = pow(couleur_sommet.rgb, vec3(2.2));              // couleurs de la charte (sRGB) → linéaire
	vec3 coque = pow(teinte, vec3(2.2)) * base;                  // même passage pour la teinte
	ALBEDO = mix(base, coque, couleur_sommet.a);
	ROUGHNESS = 0.8;
	SPECULAR = 0.25;                // peu de reflets : la couleur reste lisible sous le soleil comme sous la brume
}
