# CLAUDE.md : règles propres à GodHorizon

Fichier volontairement court (demande de Thierry : sessions moins chères). À tenir à jour à CHAQUE livraison : section « État » et « Jalon en cours », plus une ligne dans `docs/notes-versions.md`. Le détail technique de chaque version est dans `docs/notes-versions.md` (chercher le nom du fichier ou de la fonction, ne pas tout lire) ; l'ancien jeu dans `docs/ancien-jeu.md`.

## But
Un monde parallèle au monde réel (relief, heure, météo, saisons réels) où Thierry s'évade et se bâtit son monde (références : Wurm, Oblivion, Skyrim, Minecraft, Medieval Dynasty). Jeu perso, Godot 4.7.2, Windows, portable Intel Iris Xe (budget accepté : 50-55 i/s, creux 35-40). Greybox d'abord (formes simples), passe de beauté après chaque jalon. Lore (README « Lore ») : temps erratique, nature rapide façon Wurm, monde vidé, ruines, îlots d'autres époques ; cadre seulement.

## Façon de travailler (choix de Thierry)
- Jalon par jalon, une étape testable = une version poussée sur `main` (+ la branche de travail). Idée hors jalon → README « Plus tard ». Plan et jalons : README « Feuille de route ».
- Version : `node scripts/bump-version.mjs patch|minor|major "message"` (project.godot + CHANGELOG), `--check`. Jamais à la main.
- À chaque livraison : README (section « Fonctions » avec la version, « Console de test », « Organisation »), CHANGELOG (par le script), ce fichier, `docs/notes-versions.md`.
- Compte rendu : version, Supabase non (jeu local), testé / pas testé, « Mes choix, à corriger si besoin », comment tester (`git pull`, F5).
- Thierry teste chez lui (F5) et copie les erreurs. Il accepte parfois plusieurs étapes d'un coup.

## Conventions
- GDScript, Forward+, moteur physique Jolt. Tout en texte : scènes `.tscn` à la main, géométrie par script. Exception : personnage glTF importé (`modeles/personnage/`, CC0 Quaternius ; `.import` non versionnés).
- Noms (nœuds, variables, fonctions) en français, chaque ligne commentée en français. Un système = un fichier. Logique pure en fonctions `static` sans accès au jeu.
- Couches : `noyau/` (réel sans affichage) → `monde/` (affichage ; `monde.gd` = chef d'orchestre) → `joueur/` → `jeu/` (systèmes de jeu) → `persistance/` → `interface/`. Une couche ne dépend que des précédentes (`monde.gd` et `sauvegarde.gd` lisent les nœuds voisins par `get_node`).
- Repère : 1 unité = 1 m, mer = y 0, +x est, +z sud. `GEO.origine` (static) = lat/lon du point x = z = 0, changé par `monde.teleporter`.
- Temps : tout en UTC, `temps.maintenant()` = temps réel (× `vitesse` de test), jamais sauvegardé (le monde vit pendant l'absence). Heure affichée = fuseau du lieu du PERSONNAGE.
- Toute taille de zone autour du joueur se lit dans `noyau/profil.gd` (`PROFIL.valeur("…")`), jamais en constante.
- Toutes les couleurs dans `interface/charte.gd` (charte « Brume »), y compris celles du sol, des arbres, des bâtiments, des jauges.
- Console ² : `console.ajouter(nom, aide, fonction(mots) -> String)`, noms sans accent. Menu Échap : `menu.ajouter_bouton`. Fenêtre ouverte → `joueur.commandes_actives` faux. Message au centre : `monde.avertir(texte, s)`.
- Touches : `joueur/touches.gd` (`ACTIONS` [nom, libellé, touche Skyrim physique, prête], `physical_keycode`, ZQSD sur AZERTY). Prêtes : déplacements, Maj, Verr. Maj, Alt sprint, Ctrl discrétion, C, Espace, F vue, E activer (cueillir, feu, boire, dormir), I sac, J objectifs, B repère personnel. Réservées « plus tard » : R, A, T attendre.
- `project.godot` : garder exactement le format que Godot réécrit (pas de valeurs par défaut ajoutées), sinon `git pull` bloqué chez Thierry. `.godot/` jamais dans le dépôt.
- Sauvegarde : `persistance/sauvegarde.gd` (PREMIER enfant de Monde) → `user://sauvegarde.cfg` toutes les 10 s : [joueur] lieu/regard/vol, [reglages], [corps] faim/soif/fatigue, [monde] réservé aux changements du monde.

## Pièges (toujours valables)
- Un type déduit d'un Variant (`:=` sur un élément de tableau/dictionnaire, un `call()`, une variable de boucle sur un tableau littéral) est une ERREUR dans ce projet : typer (`var v: float = d["x"]`, `for x: float in [...]`).
- Un PackedFloat32Array lu dans un Array est une COPIE ; ne pas le recopier dans une variable locale avant `append_array`.
- Shaders : lectures de texture hors de tout `if` (dérivées) ; ne pas nommer `couleur` une variable locale dans `sol_reel.gdshaderinc`.
- Hauteur posée d'après `altitude.hauteur` qu'on doit franchir à pied : la collision du sol (grille 4 m) en diffère jusqu'à 0,3 m → prévoir une rampe (une marche > 9 cm bloque la capsule).
- OSM : terre à gauche du trait de côte. Overpass, Open-Meteo, OpenFreeMap, GeoNames bloqués depuis le conteneur ; tuiles de relief AWS et Overture (S3) joignables.

## Carte du code (où est quoi)
- Scène `scenes/monde.tscn`, enfants de Monde dans l'ordre : Sauvegarde, Temps, Meteo, EtatMer, Tuiles, TuilesOsm, Adresses, Cotes, Lacs, Rivieres, SolReel, Cache, Sol, Mer, Horizon, Foret, Herbe, Batiments, Interieurs, Plaques, Soleil, Lune, Ambiance, Ciel, Precipitations, Joueur (Corps, Silhouette, Personnage, Tete/Camera3D), Survie, Sac, Cueillette, Boire, Feux, Sommeil, Objectifs, Reperes, Interface (Ecran, Console, Menu, Carte, FenetreSac, FenetreRepere). Chrono et Saisons créés par `monde._ready`.
- `noyau/` : geo, temps, fuseaux, tuiles (relief Terrarium AWS z13/z10), altitude (`hauteur`, `sol_eau`), relief (secours ETOPO), soleil, astro, etoiles, meteo, etat_mer, serie_horaire, vagues, tuiles_osm + mvt (OpenFreeMap z14), adresses (rues et numéros OSM), cotes + trait_de_cote, lacs, rivieres + cases_overpass (secours Overpass), sol_reel + peinture_sol (classes du sol OSM), age_arbres, fruits (calendrier), saisons (feuillus, herbe), climat (Köppen → biome), neige_sol, profil, cache, communes, villes, hydro, geolocalisation.
- `monde/` : monde (orchestre, téléportation, commandes), saisons (jour du lieu → shaders, créé par `monde._ready`), sol (morceaux 256 m), horizon, mer, ciel, precipitations, foret (arbres, rochers, collisions), herbe (herbe, sous-bois, vignes, landes, zones humides, laisse), batiments + plan_interieur + types_batiments (boîtes OSM, portes, fenêtres, plans par type), interieurs (pièces, escaliers à < 40 m), plaques (numéros près des portes), chrono (commande `saccades`), shaders.
- `joueur/` : joueur (déplacements, nage, vol, `peut_sprinter`/`peut_courir`), touches, corps (personnage animé, vue F, habits par emplacement), bras_vue (mains en 1re personne), personnage.gdshader.
- `jeu/` : survie (faim, soif, fatigue), sac (+ gourde, cuisson), cueillette (+ bois mort), boire, feux, sommeil, objectifs (J), reperes (repères personnels, B, `user://reperes.cfg` à part). Ordre de E : cueillette → feux → boire → sommeil. `noyau/cueillies.gd` : places cueillies. `interface/` : ecran (ligne du bas, message au centre), jauges, voyant, console, menu, ecran_touches, ecran_sac, objectifs, fenetre_repere, carte, legende_sol, charte.
- `outils/*.py` : préparation des données de `donnees/` (hors jeu). `docs/` : notes (ignoré par Godot).

## État (2026-12-09, version 1.50.0)
- Saisons faites : soleil, météo (neige qui tombe), âge des arbres, fruits, vigne, roseaux, feuillus et herbe et fougères et sol de loin (1.46.0, `noyau/saisons.gd`, `monde/saisons.gd`, commande `saison`). Biomes : 1.49.0, `noyau/climat.gd` (Köppen, `biome(lat, lon)` par case de 0,02°) lu par foret (par bloc), herbe (flore, densité) et saisons (calendrier du lieu du personnage), commande `climat`.
- Chantier « saisons et biomes » (fil à part du jalon J3, demande de Thierry 2026-12-09) : 1 ✓ 1.46.0 feuillus, herbe, sol de loin (en attente de l'essai) ; 2 ✓ 1.49.0 biomes (en attente de l'essai) ; 3 ✓ 1.50.0 neige au sol (`noyau/neige_sol.gd` : ligne du climat + cm de la série météo `meteo.neige_au_sol()`, uniforms `neige_ligne`/`neige_recente` dans sol, horizon, arbres, herbe ; commande `neige`) ; 4 ○ cultures agricoles réelles par région ; 5 ○ styles des bâtiments par région (Thierry a choisi « les deux » pour « culture mondiale réelle »).
- J0 base, J1 monde greybox (relief, mer, côte, lacs, rivières, sol OSM, forêt, herbe, zones OSM, bâtiments visitables à étages), J2 ciel et météo réels : faits. Restent de J1/J2 : cultures, styles des bâtiments par région.
- Hors jalon (demande de Thierry en tournée) : 1.44.0 repères personnels (B pose / renomme / efface, nom + distance visibles à 5 km, carte, `reperes aller`). En attente de l'essai. 1.48.0 adresse la plus proche dans la ligne du bas + plaques de numéro près des portes (choix de Thierry : options 1 et 2) ; plus tard : plaques de rue aux carrefours, noms des rues sur la carte.
- Saccades (1.49.2, d'après la mesure `saccades` de Thierry) : collision des bâtiments donnée au moteur physique par morceaux de `MORCEAU_COLLISION` triangles (un par image), maillages des bâtiments (`_preparer_pose`), du relief (`_tache_maillage`) et des intérieurs (`_geometrie`) faits dans des fils, rivières relues du disque dans un fil (`cases_overpass._lit_en_fil/_relire/_ranger`), feu d'essai à l'écran d'attente (`feux._prechauffer` : shaders de l'ombre en cube). Règle pour tous les systèmes : pas de gros calcul ni de lecture de fichier sur le fil principal ; noter une étape lente avec `CHRONO.etape("Nom etape", debut_us)` (montrée par `saccades`). Un nouvel effet vu pour la 1re fois en jeu (lumière avec ombre, matière nouvelle) gèle l'image : le montrer derrière l'écran d'attente.
- Bâtiments : résumé à lire avant d'y toucher dans `docs/batiments.md`. Intérieurs à pièces, escaliers, fenêtres selon la pièce, hauteurs inventées quand OSM n'en donne pas (1.38.1). Validés par Thierry le 2026-12-09 (« c'est nickel »).

## Jalon en cours : J3 « survivre une nuit »
1. ✓ 1.39.0 Personnage visible, vue 3e personne (F), caméra qui s'arrête aux murs, habits par emplacement (veste, pantalon, chaussures). Validé (« ok on continue »).
2. ✓ 1.40.0 Jauges faim (12 h), soif (6 h), fatigue (16 h) en marchant ; effort par allure ; ≥ 75 % plus de sprint, ≥ 90 % marche seule ; rien quand le jeu est fermé ; pas de santé ni de mort ; commande `survie`. Essayée (« on continue »).
3. ✓ 1.41.0 E cueille mûres, raisin, fruits mûrs (`jeu/cueillette.gd`, places dans `noyau/cueillies.gd`, repousse 2-6 j réels), sac 40 places (`jeu/sac.gd`, fenêtre I `interface/ecran_sac.gd`, Manger). En attente de l'essai. Ancien inventaire plus riche (sac 8 × 6) sur `archive-0.45` (`docs/ancien-jeu.md`) si besoin plus tard.
4. ✓ 1.42.0 E boit au bord d'un lac ou d'une rivière (`jeu/boire.gd`, soif −25 %) et remplit la gourde (`sac.gourde`, 4 gorgées de −12 %, « Boire » dans le sac) ; eau de mer refusée. En attente de l'essai.
5. ✓ 1.43.0 E ramasse du bois mort (arbres morts ou mourants, 3 branches), « Faire un feu » dans le sac (`jeu/feux.gd`, 20 min par branche, 4 h max, temps réel, E entretient), « Cuire » châtaignes et pommes près du feu. 1.48.1 : lumière avec ombre en cube (ne traverse plus les murs). 1.48.2 : foyer éteint (cendres) 3 j, E le rallume (2 branches).
6. ✓ 1.45.0 Dormir à l'abri (choix de Thierry : en quittant le jeu, pas de saut au matin) : E sous un toit (`precipitations.abrite`, 1.43.1 ; depuis 1.49.1 la pluie est arrêtée par les toits via une carte des hauteurs, `heightfield_mask` ≠ `cull_mask`) couche (`jeu/sommeil.gd`, `joueur.endormi`), fatigue −1/8 h en temps réel, aussi pendant l'absence si on quitte couché (`[corps] couche`). En attente de l'essai.
7. ✓ 1.47.0 Objectifs « Survivre une nuit » en haut à gauche (`jeu/objectifs.gd`, `interface/objectifs.gd`, J), cochés par les systèmes (`marquer`). J3 fini, en attente des essais de Thierry.
Ensuite (demande de Thierry) : vêtements, chaleur, froid, humidité sur la base de `corps.habits` et de `jeu/survie.gd`.

## Essais dans le conteneur
Godot 4.7.2 (github.com releases, `/opt/godot`), `apt-get install mesa-vulkan-drivers xvfb`, copie du projet hors dépôt (les `.import` y restent), `--headless --import` puis `VK_ICD_FILENAMES=/usr/share/vulkan/icd.d/lvp_icd.json xvfb-run -a -s "-screen 0 1600x900x24" godot --path <copie> -s res://diag.gd` (script SceneTree qui instancie `scenes/monde.tscn`, appelle des commandes, enregistre des captures). Sans tuiles OSM : bâtiments à injecter dans `batiments._tuiles` ou tuiles fabriquées depuis Overture (voir `docs/notes-versions.md`, 1.15.0, 1.17.0). Attendre ~30 s après la pose avant de marcher.
