// Lampes des lampadaires et des lanternes (lampadaires.gd) : verre dépoli le jour, lumière la nuit.
// Couleur des points : rgb = couleur de la lumière ; alpha = 1 fixe, 0,66 ou 0,33 = clignote
// (deux groupes, réglés par eclairage.gd pour que la vraie lumière clignote en même temps), 0 = éteinte.
shader_type spatial;
render_mode diffuse_burley;

uniform float allumage = 0.0;      // 0 le jour, 1 la nuit (eclairage.gd)
uniform float groupe_1 = 1.0;      // 1 = les lampes du groupe 1 sont allumées à cet instant
uniform float groupe_2 = 1.0;      // pareil pour le groupe 2
uniform float eclat = 9.0;         // force de la lueur (la lampe paraît éblouissante dans la nuit)

varying vec4 lampe;                 // couleur et état de la lampe

void vertex() {
	lampe = COLOR;
}

void fragment() {
	float etat = lampe.a;
	float marche = etat > 0.83 ? 1.0 : (etat > 0.5 ? groupe_1 : (etat > 0.15 ? groupe_2 : 0.0));
	ALBEDO = mix(vec3(0.55), lampe.rgb, 0.4) * 0.6;    // verre laiteux, un peu teinté
	ROUGHNESS = 0.25;
	EMISSION = lampe.rgb * allumage * marche * eclat;
}
