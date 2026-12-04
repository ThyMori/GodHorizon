# CLAUDE.md : règles propres à GodHorizon

## But
Essai de Godot 4 pour comparer avec ThyHorizon (Three.js) : monde réel autour de Lannion (relief, météo, soleil), mer, marcheur à la première personne. Thierry le trouve plus convaincant que ThyHorizon. Jeu perso, sur ordinateur Windows (portable Intel Iris Xe : rester raisonnable sur le coût du rendu).

## Conventions
- Godot 4 (standard), GDScript, moteur de rendu Forward+.
- Tout en texte, sans modèle importé pour l'instant : scènes `.tscn` écrites à la main, géométrie générée par script.
- Noms de nœuds, variables et fonctions en français ; chaque ligne commentée en français.
- Une fonction par script (`terrain.gd`, `joueur.gd`, `interface.gd`…), pas de fichier géant.
- Touches définies par position physique (`physical_keycode`) pour marcher en ZQSD sur AZERTY.
- Niveau de la mer = y 0. Un mètre = une unité.

## Version
- La version est `config/version` dans `project.godot`, affichée en bas à gauche.
- Incrément avec `node scripts/bump-version.mjs patch|minor|major "message"`, vérification avec `--check`. Jamais à la main.

## Particularités
- Pas de Godot dans l'environnement de Claude : rien n'est exécuté avant livraison, Thierry teste en appuyant sur F5.
- L'océan suit le joueur par pas de 4 m (taille d'une case de sa grille) pour que les vagues ne glissent pas.
- Deux mers avec le même shader : `Ocean` (1 km, vagues, réduite de 1,6 km en 0.8.4 pour la vitesse) et `OceanLointain` (40 km, plate, avec un trou de 490 m sous la mer proche via `rayon_trou`). La houle s'aplatit avant le bord de la mer proche (`distance_fondu_vagues`).
- `project.godot` doit rester au format exact que Godot réécrit (en-tête anglais d'origine, clés dans l'ordre de Godot, pas de valeur par défaut comme `vsync_mode=1` ou `rendering_method="forward_plus"`). Sinon Godot le modifie à l'ouverture et `git pull` est bloqué chez Thierry.
- Ciel : shader de ciel maison (`ciel.gdshader`) piloté par `ambiance.gd` (le ciel physique de Godot restait gris chez Thierry, cause non trouvée). La lune est une 2e lumière directionnelle avec `sky_mode = 1` (lumière seulement) pour que LIGHT0 reste le soleil.
- Temps réel permanent (choix de Thierry), à Lannion (48,73 N ; 3,46 O). Touche H / Maj+H = décalage de test d'une heure, à garder tant qu'il le veut.
- Météo : Open-Meteo (forecast + marine au large de Trébeurden), toutes les 15 min, sans clé ; jamais de plantage réseau, valeurs simulées par défaut. Formules soleil et couleurs reprises de ThyHorizon (`src/core/geo.ts`, `src/core/sun.ts`).
- Repère : +x = est, +z = sud (nord vers -z), comme ThyHorizon.
- Terrain réel (depuis 0.6.0, l'île inventée a disparu) : `tuiles.gd` télécharge les Terrain Tiles AWS (Terrarium, zoom 13 près, 10 au loin) et les garde dans user://tuiles ; `terrain_reel.gd` donne l'altitude (tuiles, sinon secours `relief.gd` ETOPO 18 km + détail inventé façon ThyHorizon) ; `terrain.gd` gère les morceaux de 256 m (65/33/17 points selon la distance, jupe de 20 m, collision seulement à 65) et la nappe lointaine (97 × 97, 250 m, trou de 2 km dans `terrain.gdshader`). Origine du monde = `terrain_reel.origine` (static var, Lannion au départ). La téléportation (carte, touche M, `carte.gd`) change cette origine et reconstruit tout (`terrain.vider`, `herbe.oublier_carte`, météo et soleil suivent l'origine). Pas de décalage d'origine en marchant : rester à moins de ~10 km du point d'arrivée.
- Occupation du sol réelle (0.10.0) : `occupation.gd` (nœud Occupation) télécharge OpenStreetMap via Overpass par cases de 0,03° × 0,045°, analyse dans un fil à part, cache `user://occupation/v1_i_j.bin` (store_var). Carte d'occupation 2048 × 2048 à 2 m (4 km) recentrée par sauts de 1 km, dessinée par la carte graphique (SubViewport + Polygon2D/Line2D, numéro du sol dans le rouge, z_index = priorité), relue en Image R8 pour les arbres (`classe(x, z)`) et envoyée aux shaders. Numéros des sols identiques dans `occupation.gd` et `shaders/occupation.gdshaderinc` (inclus par terrain et herbe). 255 = inconnu → ancien comportement. Le sol lit les 4 points voisins et mélange leurs couleurs (`lire_quatre`, `couleur_surface`) pour des bords lisses. Arbres attendus par `zone_prete`.
- Rivières et lacs (0.11.0) : `terrain._construire` lit l'occupation (EAU) à chaque point de grille (`_etat_eau` : 2 eau, 1 berge, 0 sec), creuse 2 m / 0,8 m, et ajoute une surface d'eau (`_surface_eau`, shader `eau_douce.gdshader`, opaque) au niveau min du relief brut voisin − 0,3 m, ramenée au sol sur les berges. Un morceau construit sans données (`"eau": false`) est reconstruit par `_reprendre_eau` (morceaux à ≤ 4 du joueur). Même marge de 16 m dans les deux appels à `zone_prete`, sinon reconstruction en boucle.
- 0.12.0 : surface d'eau = niveau min 5 × 5 du relief brut − 0,3 m, cases touchant l'eau toutes couvertes (le sol cache le surplus), rien sous 0,5 m (mer). Sens du courant : rivières en ligne dessinées segment par segment (classe `Rivieres` dans occupation.gd, vert/bleu = sens), image CPU en RGB8, `occupation.flux(x, z)`, couleur des sommets → `eau_douce.gdshader` (flow map). Chaussées aplanies (moyenne 3 × 3). Cache OSM `v2` (service/footway/steps/cycleway/pedestrian ignorés, chemins < 80 m ignorés).
- 0.12.1 : niveau d'eau = min 3 × 3 (même niveau sur les bords de morceaux), coins secs toujours 0,3 m sous le sol creusé (l'eau ne flotte jamais), plancher -0,2 m. Courant étendu à toute la largeur (8 passes). Les deux mers s'effacent à moins de 900 m au-dessus de l'eau douce (± 8 m, `ocean.gdshader` inclut `occupation.gdshaderinc`, matières ajoutées dans `occupation._materiaux`).
- 0.13.0 : la discard de la mer au-dessus de l'eau douce (0.12.1) est remplacée par une mer plate et calme à 0 (`calme`, 9 points à 12 m, dans le sommet) ; eau douce jamais sous 0,05 m. Niveau d'eau douce = `terrain.niveau_eau_douce(x, z)` (min du relief au point et à ±6 m, − 0,3 m), qui ne dépend que de la position (même niveau sur tous les morceaux, fins ou grossiers). Nage : `joueur.gd` lit `terrain.niveau_eau` ; nage si l'eau dépasse les pieds de 1,3 m, flotte les yeux à 0,3 m au-dessus, 1,4 m/s (Maj ×2), Espace = se hisser.
- Carte : communes depuis `donnees/communes.txt` (`communes.gd`, cases de 0,5°, seuil de population selon le zoom, anti-chevauchement), lieux remarquables `villes.gd`, position réelle `geolocalisation.gd` (ipwho.is, touche P).
- Les couleurs du sol viennent de `terrain.gdshader` (classe d'occupation, puis altitude + pente + textures de bruit déclarées dans la scène).
- Arbres : un MultiMesh par espèce et par morceau (tronc = surface 0, feuillage = surface 1), plantés par `terrain.gd` jusqu'à 3 morceaux via `arbres.planter_morceau`. Pas de collision.
- Herbe : grille de touffes (MultiMesh) recentrée sur le joueur par pas de `espacement`. Le shader (`world_vertex_coords`) calcule la position réelle à partir du numéro de case dans le monde (pas de l'instance), lit le sol dans une carte des hauteurs de 3 × 3 morceaux fournie par `terrain.gd` (`regler_carte`, image FORMAT_RF, `texelFetch`) et cache les touffes hors des zones vertes. Les règles sable/roche doivent rester alignées avec `terrain.gdshader`.
- Ombres du soleil : 2 cascades, 150 m, seuls les morceaux de terrain proches (65 points) projettent des ombres. Mesure de Thierry à Étretat (0.8.3) : ombres = le plus gros coût (+12 i/s si coupées), puis la mer (+7), SSAO (+3).
- Touches de test : F3 = mesures, 1 à 7 = couper un effet (`essais_rendu.gd`), T = météo de test (réelle/pluie/neige/tempête, `meteo.mode_test`, prioritaire sur les réponses réseau).
- Gouttes/flocons sur l'écran : `ecran_meteo.gd` (ColorRect dans l'interface, créé en premier pour rester sous les textes) + `ecran_meteo.gdshader` (lit l'écran, caché par temps sec). Réglé par `ambiance.gd` (section 9). Éclairs = 2e lumière (Lune) + ciel éclairci.
- Budget de performance accepté par Thierry : moyenne 50-55 i/s, creux à 35-40 i/s sur son portable.
- Cible visuelle : Road to Vostok (réaliste, désaturé, brumeux). Effets actifs : AgX, SSAO, brume volumétrique, ombres douces (`light_angular_distance`).
- Le dossier `.godot/` est un cache : jamais dans le dépôt.
