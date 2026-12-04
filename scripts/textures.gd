# Photos de détail du sol, des bâtiments et des écorces (dossier textures/, préparé par
# outils/preparer_textures.py à partir de photos CC0 de Poly Haven).
# Les images sont lues, réduites en niveaux de flou (mipmaps) et compressées dans un fil à part
# (preparer), puis rassemblées en « tableaux de textures » dans le fil principal (tableau).
# Le dossier textures/ contient un fichier .gdignore : Godot ne les importe pas, on les lit telles quelles.
extends RefCounted

## Couches du sol, dans l'ordre attendu par terrain.gdshader (COUCHE_HERBE = 0…).
const SOL := ["herbe", "foret", "terre", "sable", "roche", "bitume", "gravier", "trottoir"]
## Couches des bâtiments, dans l'ordre attendu par batiment.gdshader.
const BATI := ["crepi", "tuiles_canal", "tuiles_plates", "ardoise"]
## Couches du voilier, dans l'ordre attendu par voilier.gdshader (acier peint, pont en teck, bois verni).
const BATEAU := ["coque", "pont", "bois"]


## Lit et prépare toutes les images (à appeler dans un fil à part : environ 2 secondes).
static func preparer() -> Dictionary:
	return {
		"sol": _images(SOL, "sol_", "", 1024),
		"sol_normales": _images(SOL, "sol_", "_normale", 512),
		"bati": _images(BATI, "bati_", "", 1024),
		"bateau": _images(BATEAU, "bateau_", "", 1024),
		"bateau_normales": _images(BATEAU, "bateau_", "_normale", 512),
		"ecorce_feuillu": _image("ecorce_feuillu", 512),
		"ecorce_feuillu_normale": _image("ecorce_feuillu_normale", 512),
		"ecorce_sapin": _image("ecorce_sapin", 512),
		"ecorce_sapin_normale": _image("ecorce_sapin_normale", 512),
	}


## Rassemble des images de même taille en un tableau de textures (null si une image manque).
static func tableau(images: Array) -> Texture2DArray:
	if images.is_empty() or images.has(null):
		return null
	var t := Texture2DArray.new()
	if t.create_from_images(images) != OK:
		return null
	return t


## Texture simple (écorce), ou null.
static func simple(image: Image) -> ImageTexture:
	return ImageTexture.create_from_image(image) if image != null else null


# Plusieurs images : préfixe + nom + suffixe, toutes à la même taille.
static func _images(noms: Array, prefixe: String, suffixe: String, taille: int) -> Array:
	var liste := []
	for nom in noms:
		liste.append(_image(prefixe + nom + suffixe, taille))
	return liste


# Une image : lue, mise en RGB, à la bonne taille, avec ses niveaux de flou, compressée (6 fois moins de mémoire).
static func _image(nom: String, taille: int) -> Image:
	var img := Image.load_from_file("res://textures/%s.jpg" % nom)
	if img == null or img.is_empty():
		push_warning("Texture absente : textures/%s.jpg" % nom)
		return null
	img.convert(Image.FORMAT_RGB8)
	if img.get_width() != taille or img.get_height() != taille:
		img.resize(taille, taille, Image.INTERPOLATE_LANCZOS)
	img.generate_mipmaps()                                     # versions de plus en plus petites, pour le lointain
	img.compress(Image.COMPRESS_S3TC)                          # format compris par toutes les cartes graphiques de PC
	return img
