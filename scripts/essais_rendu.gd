# Essais de vitesse (avec F3 affiché) : Alt + touches 1 à 9 et 0 coupent ou remettent chaque effet coûteux,
# (Alt depuis 0.44.0 : les touches 1 à 5 seules servent à la ceinture de l'inventaire)
# pour voir lequel fait baisser les images par seconde. Outil de test, rien n'est enregistré.
extends Node

# Nom affiché de chaque essai, dans l'ordre des touches 1 à 9, puis 0.
const NOMS := ["SSAO", "brume volumétrique", "ombres", "mer", "herbe", "arbres", "lueur", "maisons", "3D à 75 %", "mobilier"]

var actifs := [true, true, true, true, true, true, true, true, true, true]   # état de chaque effet (vrai = allumé)

@onready var _monde = get_parent().get_parent()             # interface → monde


func _ready() -> void:
	_appliquer(8, true)                                      # 3D à 75 % dès le départ (mesure de Thierry : 33 → 43 i/s en ville)


func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed and not event.echo):
		return
	if not event.alt_pressed:
		return                                               # sans Alt : touches de la ceinture
	var i: int = event.physical_keycode - KEY_1             # touche 1 → 0, touche 2 → 1…
	if event.physical_keycode == KEY_0:
		i = 9                                                # touche 0 : dixième essai
	if i < 0 or i >= NOMS.size():
		return
	actifs[i] = not actifs[i]                                # on inverse l'effet
	_appliquer(i, actifs[i])


# Allume ou coupe l'effet numéro i.
func _appliquer(i: int, oui: bool) -> void:
	var env: Environment = _monde.get_node("Ambiance").environment   # réglages de rendu de la scène
	match i:
		0: env.ssao_enabled = oui                            # ombres de contact (SSAO)
		1: env.volumetric_fog_enabled = oui                  # brume en volume
		2: _monde.get_node("Ambiance_meteo").ombres_autorisees = oui   # ombres du soleil
		3:
			_monde.get_node("Ocean").visible = oui           # mer proche
			_monde.get_node("OceanLointain").visible = oui   # mer lointaine
		4: _monde.get_node("Herbe").visible = oui            # herbe
		5: _monde.get_node("Terrain").montrer_arbres(oui)    # arbres
		6: env.glow_enabled = oui                            # halo lumineux (lueur)
		7: _monde.get_node("Terrain").montrer_batiments(oui)   # maisons, murets, clôtures
		8:
			# Allumé (par défaut) : la 3D est calculée à 75 % de la taille de l'écran puis agrandie avec
			# netteté (AMD FSR 1, marche sur toutes les cartes graphiques). Moins de pixels = plus d'images.
			# Coupé : pleine résolution. Les textes de l'interface restent toujours nets.
			var vue := get_viewport()
			vue.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR if oui else Viewport.SCALING_3D_MODE_BILINEAR
			vue.scaling_3d_scale = 0.75 if oui else 1.0
		9: _monde.get_node("Terrain").montrer_mobilier(oui)   # voitures, bancs, poteaux, lampadaires


## Ligne pour l'écran F3 : « 1 SSAO oui · 2 brume volumétrique non · … ».
func texte() -> String:
	var morceaux: Array[String] = []
	for i in NOMS.size():
		morceaux.append("%d %s %s" % [i + 1, NOMS[i], "oui" if actifs[i] else "NON"])
	return "Essais (Alt + touches 1 à 9 et 0) : " + " · ".join(morceaux)
