# CLAUDE.md : règles propres à GodHorizon

## But
Essai de Godot 4 pour comparer avec ThyHorizon (Three.js) : mer, ciel, île, marcheur à la première personne. Jeu perso, sur ordinateur Windows (portable Intel Iris Xe : rester raisonnable sur le coût du rendu).

## Conventions
- Godot 4 (standard), GDScript, moteur de rendu Forward+.
- Tout en texte, sans modèle importé pour l'instant : scènes `.tscn` écrites à la main, géométrie générée par script.
- Noms de nœuds, variables et fonctions en français ; chaque ligne commentée en français.
- Une fonction par script (`ile.gd`, `joueur.gd`, `interface.gd`…), pas de fichier géant.
- Touches définies par position physique (`physical_keycode`) pour marcher en ZQSD sur AZERTY.
- Niveau de la mer = y 0. Un mètre = une unité.

## Version
- La version est `config/version` dans `project.godot`, affichée en bas à gauche.
- Incrément avec `node scripts/bump-version.mjs patch|minor|major "message"`, vérification avec `--check`. Jamais à la main.

## Particularités
- Pas de Godot dans l'environnement de Claude : rien n'est exécuté avant livraison, Thierry teste en appuyant sur F5.
- L'océan suit le joueur par pas de 4 m (taille d'une case de sa grille) pour que les vagues ne glissent pas.
- Deux mers avec le même shader : `Ocean` (1,6 km, vagues) et `OceanLointain` (40 km, plate, avec un trou de 790 m sous la mer proche via `rayon_trou`). La houle s'aplatit avant le bord de la mer proche (`distance_fondu_vagues`).
- `project.godot` doit rester au format exact que Godot réécrit (en-tête anglais d'origine, clés dans l'ordre de Godot, pas de valeur par défaut comme `vsync_mode=1` ou `rendering_method="forward_plus"`). Sinon Godot le modifie à l'ouverture et `git pull` est bloqué chez Thierry.
- Ciel : shader de ciel maison (`ciel.gdshader`) piloté par `ambiance.gd` (le ciel physique de Godot restait gris chez Thierry, cause non trouvée). La lune est une 2e lumière directionnelle avec `sky_mode = 1` (lumière seulement) pour que LIGHT0 reste le soleil.
- Temps réel permanent (choix de Thierry), à Lannion (48,73 N ; 3,46 O). Touche H / Maj+H = décalage de test d'une heure, à garder tant qu'il le veut.
- Météo : Open-Meteo (forecast + marine au large de Trébeurden), toutes les 15 min, sans clé ; jamais de plantage réseau, valeurs simulées par défaut. Formules soleil et couleurs reprises de ThyHorizon (`src/core/geo.ts`, `src/core/sun.ts`).
- Repère : +x = est, +z = sud (nord vers -z), comme ThyHorizon.
- Île : `ile.gd` ne fait que la forme (4 bruits : collines, côte, falaises, arêtes) ; les couleurs viennent de `terrain.gdshader` (altitude + pente + textures de bruit déclarées dans la scène).
- Arbres : un MultiMesh par espèce (tronc = surface 0, feuillage = surface 1), placés une fois au démarrage avec `ile.hauteur_grille` (rapide). Pas de collision.
- Herbe : grille de touffes (MultiMesh) recentrée sur le joueur par pas de `espacement`. Le shader (`world_vertex_coords`) calcule la position réelle à partir du numéro de case dans le monde (pas de l'instance), lit le sol dans `ile.carte_hauteur` (image FORMAT_RF, `texelFetch`) et cache les touffes hors des zones vertes. Les règles sable/roche doivent rester alignées avec `terrain.gdshader`.
- Budget de performance accepté par Thierry : moyenne 50-55 i/s, creux à 35-40 i/s sur son portable.
- Cible visuelle : Road to Vostok (réaliste, désaturé, brumeux). Effets actifs : AgX, SSAO, brume volumétrique, ombres douces (`light_angular_distance`).
- Le dossier `.godot/` est un cache : jamais dans le dépôt.
