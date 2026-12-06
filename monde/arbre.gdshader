// Arbres en formes simples (1.22.0, monde/foret.gd) : couleur des sommets (tronc / couronne, déjà en
// couleurs linéaires) nuancée par arbre (données de l'instance : teinte r, g, b), mat comme du feuillage.
shader_type spatial;
render_mode cull_back, specular_disabled;   // faces arrière cachées ; pas de reflet brillant (feuilles, écorce)

varying vec3 teinte;                        // couleur de ce point de cet arbre

void vertex() {
	teinte = COLOR.rgb * INSTANCE_CUSTOM.rgb;   // couleur de la pièce × nuance propre à l'arbre
}

void fragment() {
	ALBEDO = teinte;                        // couleur
	ROUGHNESS = 0.95;                       // presque sans brillance
}
