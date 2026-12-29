# GodHorizon

Un monde parallèle au monde réel (même relief, même heure, même météo, mêmes saisons) où s'évader et se bâtir son monde à soi, fait avec **Godot 4**. Depuis la 1.0.0, le jeu repart d'une base propre **en greybox** : formes simples et grises, fonctionnel avant joli. L'ancien jeu (mer à vagues, voilier, maisons détaillées…) est gardé sur la branche `archive-0.45`.

Version actuelle : voir `config/version` dans `project.godot` et le [CHANGELOG](CHANGELOG.md). Elle s'affiche en bas à gauche du jeu.

## Lore (idée de Thierry, 2026-12-07, à affiner)
GodHorizon est un monde parallèle au nôtre : même planète, même relief, même météo, mêmes jours et nuits, mêmes saisons. Mais le temps y est devenu erratique, comme dans « Les Langoliers » de Stephen King.
- **La nature va plus vite** : la végétation pousse, vieillit et se renouvelle plus vite que chez nous (forêt : un an par semaine, fruitiers : un an par mois, façon Wurm).
- **Un monde vidé de ses habitants** (ou presque) : les constructions humaines vieillissent elles aussi plus vite, tombent en ruine et sont mangées par la végétation.
- **Des îlots d'autres époques** : par endroits le temps se télescope. Des zones entières venues d'autres époques ont glissé dans ce monde (Seconde Guerre mondiale, Moyen Âge, futur post-apocalyptique), comme Paris plongé dans le Moyen Âge dans la nouvelle d'AlterHis. Le monde reste vide et sauvage, avec çà et là des îlots qui ont leurs personnages, leurs histoires, leurs aventures et leur thème historique.
- **Ce qui est convenu** : c'est un cadre, il ne change pas le plan en cours. Un premier îlot d'époque « pilote » viendra après le jalon « survivre une nuit » ; les bâtiments en ruine viendront avec la passe de beauté.

## Mise en route (Windows)

1. **Installer Godot** : sur <https://godotengine.org/download/windows/>, télécharge la version **standard** la plus récente (pas « .NET » : on code en GDScript). C'est un fichier zip, sans installation : décompresse-le par exemple dans `C:\Godot\`.
2. **Récupérer le projet** : dans PowerShell, va dans ton dossier de projets puis :
   ```powershell
   git clone https://github.com/ThyMori/GodHorizon.git
   ```
3. **Ouvrir le projet** : lance `Godot_v4.x-stable_win64.exe`, clique sur **Importer**, choisis le fichier `project.godot` du dossier `GodHorizon`, puis **Importer et éditer**. La première ouverture prend un moment (Godot prépare son cache dans `.godot/`).
4. **Jouer** : appuie sur **F5** (ou le bouton ▶ en haut à droite).
5. **Mettre à jour après une livraison** : dans le dossier `GodHorizon`, `git pull`, puis reviens dans Godot (il recharge tout seul).
6. **Revoir l'ancien jeu (0.1 à 0.45.1)** : `git checkout archive-0.45` ; pour revenir au nouveau : `git checkout main`.

## Commandes

| Touche | Action |
|---|---|
| Z Q S D | se déplacer (par position : W A S D sur un clavier anglais) |
| (rien) | **courir** (3,5 m/s), allure par défaut comme Skyrim |
| Maj (maintenir) | **marcher** (1,4 m/s) ; si la marche est verrouillée : courir |
| Verr. Maj | **verrouiller** la marche ou la course (gardé d'une partie à l'autre) |
| Alt (maintenir) | **sprinter** (9 m/s, vers l'avant) ; dans l'eau : crawl ; en vol : ×5 |
| Ctrl | **discrétion** : accroupi, moitié moins vite (rappuyer pour se relever) ; dans l'eau : plonger ; en vol : descendre |
| C | **avance automatique** (Z ou S l'arrête) |
| Espace | sauter ; dans l'eau : remonter plus vite ; en vol : monter |
| F | **vue** à la 1re ou à la 3e personne (la caméra derrière l'épaule s'avance devant les murs) |
| E | **cueillir** (près d'une ronce, d'un cep ou d'un arbre fruitier aux fruits mûrs) ; **ramasser du bois mort** au pied d'un arbre mort ; **ajouter une branche** au feu ; **se coucher** sous un toit ; **boire** au bord d'un lac ou d'une rivière (et remplir la gourde) : l'écran l'indique |
| I | **sac** : ce que tu portes, « Boire » pour la gourde, « Manger » sur chaque nourriture, « Faire un feu » (3 branches), « Cuire » près d'un feu (I ou Échap le ferme) |
| B | **repère personnel** : pose un repère juste devant toi (« mon hôtel », « le théâtre »…) ; près d'un repère (15 m), le renomme ou l'efface |
| J | **objectifs** : montrer ou cacher la liste « Survivre une nuit » en haut à gauche |
| R, A, T | réservées (dégainer, favoris, attendre : plus tard) |
| Souris ou flèches | regarder |
| Clic | reprendre la souris |
| Échap | menu (pause) : Reprendre, **Touches** (changer chaque touche), Quitter |
| ² | console de test (Échap ou ² la referme ; flèches haut/bas : commandes précédentes) |

## Console de test (touche ²)

| Commande | Effet |
|---|---|
| `aide` | liste des commandes |
| `tp 44,76 -0,64` | se téléporter à une latitude / longitude (virgule ou point) |
| `tp lannion` | se téléporter à un lieu connu (base, canejan, lannion, ploumanach, arcachon, bordeaux, chamonix) |
| `base` | retour à Canéjan |
| `carte` | ouvre la carte du monde : molette = zoom, glisser = déplacer, clic sur un lieu puis 2e clic ou Entrée = s'y téléporter, P = ta position réelle (localisation de Windows, sinon d'après ta connexion), Échap = fermer |
| `repere` | le repère personnel le plus proche ; `repere Mon hôtel` : en poser un ici (comme B) (1.44.0) |
| `reperes` | liste des repères (numéro, nom, date de pose, distance) ; `reperes aller 2` ou `reperes aller theatre` : s'y téléporter ; `reperes effacer 2` ; `reperes renommer 2 Le théâtre` ; `reperes non` / `oui` : les cacher / montrer dans le monde (toujours sur la carte) (1.44.0) |
| `adresse` | rue et numéro les plus proches, et ce que les tuiles OSM en savent autour (1.48.0) |
| `plaques` | plaques de numéro posées près des portes ; `plaques non` / `oui` : les cacher / les montrer (1.48.0) |
| `soleil` | hauteur et direction du soleil |
| `lune` | hauteur, direction et phase de la Lune |
| `position` | latitude, longitude et altitude du joueur |
| `sac` | contenu du sac ; `sac boire` : une gorgée de la gourde ; `sac gourde 4` : la remplir (essai, 1.42.0) ; `sac manger pomme` ; `sac donner pomme 5` (essai) ; `sac vider` (1.41.0) |
| `objectifs` | où tu en es ; `objectifs zero` : tout recommencer ; `objectifs tout` : tout cocher (essai, 1.47.0) |
| `dormir` | se coucher où que tu sois (essai) ; `dormir absence 7` : simule 7 h d'absence endormi (1.45.0) |
| `herbes` | ce qui pousse ici et maintenant ; `herbes jour 200` essaie un autre jour ; `herbes oublier` (1.83.0) |
| `soins` | maux en cours ; `soins brulure 50` (ou plaie, rhume) les règle ; `soins guerir` (1.81.0) |
| `feu` | feux autour et temps restant ; `feu allumer` : un feu devant toi sans branches (essai) ; `feu eteindre` (1.43.0) ; `textures` / `textures non` / `textures distance <m>` : textures de détail des bâtiments, du sol et des arbres (1.63.0 : `non` les coupe toutes ; la distance ne règle que les bâtiments), à comparer avec `saccades` (1.62.0) ; `feu suie` : traces de suie, `feu suie pleine` les noircit à fond (1.61.0) |
| `style` | style des bâtiments ici : région du monde, couleurs, part de toits en pente, pente (1.52.0) |
| `cultures` | ce qui pousse dans les champs de la région (parts) et où en est chaque culture aujourd'hui (1.51.0) |
| `neige` | neige au sol ici (climat et météo des dernières heures) ; `neige 10` : 10 cm pour essayer ; `neige reel` : la vraie (1.50.0) |
| `climat` | climat réel ici (Köppen) et ce qu'il change : conifères, palmiers, densité des arbres, limite des arbres, calendrier, sous-bois (1.49.0) |
| `saison` | où en est la végétation ici (feuillus, herbe) ; `saison octobre` ou `saison 290` : aperçu d'un autre moment de l'année (végétation seulement) ; `saison reel` : retour (1.46.0) |
| `cueillir` | fruits mûrs à cueillir à moins de 30 m, places cueillies en attente ; `cueillir oublier` : tout repousse (1.41.0) |
| `survie` | faim, soif, fatigue, froid et ce que le corps permet ; `survie manger` / `boire` / `dormir` / `rechauffer` : remettre une jauge à zéro ; `survie froid 80` : régler une jauge en % ; `survie vitesse 60` : rythme ×60 ; `survie non` / `oui` : figer / reprendre (1.40.0, froid 1.53.0) |
| `ressenti` | température ressentie et ce qui la fait (air, vent, soleil, feu, abri), isolation des habits, rythme du froid et de la soif (1.53.0) |
| `gouttes` | gouttes et flocons sur l'écran : état ; `gouttes non` / `oui` : couper / allumer (gardé dans la sauvegarde) ; `gouttes pluie 70` ou `gouttes neige 70` : forcer pour essayer, même à l'abri ; `gouttes auto` : retour à la météo ; `gouttes impacts non` / `oui` : anneaux d'impact au sol (1.81.0) |
| `mouille` | jauge Mouillé, ce qui mouille ou sèche, protection des habits contre la pluie ; `mouille 80` : régler (1.55.0) |
| `fouilles` | meubles à fouiller dans les bâtiments proches, leur pièce, leur époque et leur contenu ; `fouilles oublier` : tous se remplissent (1.56.0) |
| `fabriquer` | recettes (bâton, cordage, torche, abri) et ce qui manque ; `fabriquer torche` : fabrique (1.57.0) |
| `torche` | torche allumée et temps restant ; `torche allumer`, `torche eteindre` (1.57.0) |
| `refuge` | refuges souterrains ; `refuge creuser` (essai), `refuge oublier`, `refuge profondeur` (1.92.0) |
| `abris` | abris de fortune et leur âge ; `abris construire` : un abri devant toi sans matériaux (essai) ; `abris oublier` (1.57.0) |
| `couchage` | couchages posés ; `couchage poser <paillasse\|sac>` : en pose un devant toi sans matériaux (essai) ; `couchage oublier` (1.66.0) |
| `camp` | état du terrain autour de toi (bois, vivres, meubles : abondant / se raréfie / rare / épuisé) et camps où tu as dormi ; `camp prelever <bois\|vivres\|fouilles> <n>` : essai, pèse sur le terrain ; `camp usure <0 à 1>` : essai, fixe l'usure du camp le plus proche (1.65.0) ; `camp oublier` (1.64.0) |
| `sante` | santé, ce qui la fait baisser, dernier refuge, nombre de morts ; `sante 30` : régler ; `sante refuge` : le refuge est ici ; `sante mourir` : essai de la mort (1.53.0) |
| `camera` | passe de la 1re à la 3e personne et inversement (comme F) (1.39.0) |
| `habits` | habits portés, isolation, protection contre la pluie ; `habits porter cire` (objet du sac) ; `habits retirer manteau` (emplacement : tete, pull, veste, manteau, mains, pantalon, chaussures) ; `habits donner` : un exemplaire de chaque habit dans le sac (1.39.0, objets 1.54.0) |
| `foret` | où en est la forêt (blocs, arbres) ; `foret non` / `foret oui` : la cacher / la montrer (comparer les i/s) ; `foret distance <m>` ou `foret distance profil` : jusqu'où planter ; `foret vitesse <n>` : vitesse du vieillissement (52 = un an d'arbre par semaine, défaut ; gardée) ; le texte donne les arbres par stade et les collisions (1.30.0) |
| `herbe` | où en est l'herbe et le sous-bois (blocs, plantes) ; `herbe non` / `herbe oui` : les cacher / les montrer ; `herbe distance <m>` ou `herbe distance profil` |
| `ruines` | bâtiments en ruine autour de toi (brèches, bandes de toit manquantes) et état du quartier (1.59.0) |
| `batiments` | où en sont les bâtiments (carreaux, nombre, collisions, fenêtres percées en 1.36.0, types en 1.37.0, hauteurs inventées en 1.38.1) ; `batiments non` / `batiments oui` : les cacher / les montrer ; `batiments distance <m>` ou `batiments distance profil` : jusqu'où les construire (1.32.0) |
| `interieurs` | intérieurs construits autour de toi (bâtiments à porte, à étages, triangles, temps ; pièces par usage en 1.38.0) ; `interieurs non` / `interieurs oui` : les couper / les remettre (1.33.0) |
| `fruits` | fleurs et fruits de chaque espèce aujourd'hui, au lieu du personnage (vrai calendrier, hémisphère du lieu), et feuilles de la vigne |
| `legende` | montre ou cache la légende des couleurs du sol (en haut à droite) |
| `saccades` | images lentes de la dernière minute et quel système les a ralenties (relief, horizon, sol réel…, dessin), avec l'étape lente (1.49.2) ; `saccades zero` : repartir de zéro |
| `geoloc` | position réelle de l'ordinateur : redemande à Windows (GPS, Wi-Fi…) et montre ce qu'il répond ; retape-la 30 s plus tard |
| `vol` | vol libre (on traverse tout ; Espace monte, Ctrl descend, Maj ×5) ; retaper pour arrêter |
| `temps` | date, heure locale du lieu du personnage, fuseau horaire et heure universelle (UTC) |
| `temps +2` / `temps -1,5` | avancer / reculer l'heure (en heures) |
| `temps 18:30` | mettre cette heure, le même jour, au lieu du personnage (« TEMPS DE TEST » s'affiche en bas ; `reel` pour revenir) |
| `vitesse 60` | le temps passe 60 fois plus vite (1 = réel) |
| `reel` | retour à l'heure réelle |
| `vue 60` | distance de vue en km (3 à 200 ; 30 au départ) ; `vue` seule donne la distance actuelle |
| `courbure` | Terre ronde ou plate au loin (pour comparer) |
| `meteo` | temps qu'il fait, d'où vient la météo (réelle, gardée, simulée), âge de la dernière réponse |
| `meteo pluie` / `neige` / `orage` / `brouillard` / `clair` | météo de test ; `meteo reel` pour revenir ; `meteo maj` pour la redemander tout de suite |
| `mer` | état de la mer : houle, 2e houle, mer du vent, marée, température de l'eau, courant, d'où ça vient |
| `mer calme` / `forte` / `tempete` | mer de test ; `mer reel` pour revenir ; `mer maj` pour la redemander tout de suite |
| `reseau` | état de la connexion, source par source (relief, trait de côte, météo, mer) avec le dernier échec |
| `lacs` | où en sont les lacs autour de toi (cases, nombre de lacs, dernier échec) et niveau de l'eau du lac où tu es |
| `sol` | où en est le sol réel autour de toi (cases prêtes, sans données, en peinture, carte nette à 1 m et durée de sa peinture) ; ce qu'il y a sous tes pieds (forêt, champ, route…) ; `sol net 1536` / `sol net 0` / `sol net profil` : carte à 1 m autour de toi (1 024 m à pied depuis 1.20.3 ; 0 = carte à 5 m seule) |
| `rivieres` | où en sont les rivières autour de toi (cases, tracés, profils en calcul, dernier échec) ; ici : niveau de l'eau, distance au bord ou à l'eau, courant (vitesse, direction, part de la marée) |
| `cotes` (ou `cote`) | où en est la carte terre / mer autour de toi (cases prêtes, en chargement, téléchargement en cours) et si tu es sur terre ou en mer |
| `profil` | tailles des zones calculées autour de toi ; `profil a_pied` / `cheval` / `voiture` / `paquebot` pour essayer un autre profil de déplacement (non sauvegardé) |
| `hors_ligne` | fait comme s'il n'y avait pas d'Internet (retaper pour revenir) |
| `cache` | zones gardées sur le disque : taille, nombre de fichiers et de zones, dernière purge |
| `cache purger` | fait de la place tout de suite (zones les moins récemment visitées d'abord, jamais celle où tu es) |
| `cache max 5` | taille maximale du cache en Go (2 au départ, gardée) |
| `cache age 365` | oublie les zones pas visitées depuis 365 jours (0 = jamais, au départ) |
| `son` | état du son (volumes, ambiances entendues, revêtement sous les pas, musique) ; `son <general\|ambiances\|pas\|actions\|musique> <0-100>` règle un volume ; `son test <nom>` joue un son (`son test porte`) ; `son musique [piste\|stop]` lance ou coupe la musique ; `son manquants` liste les fichiers absents |
| `sauvegarde` | enregistre tout de suite (le jeu le fait seul toutes les 10 s et en quittant) |
| `sauvegarde oublier` | efface la sauvegarde : le prochain lancement repart de Canéjan |
| `effacer` | vide la console |
| `abattre` | arbre visé le plus proche (taille, durée) ; `abattre vite` : l'abat tout de suite, sans hache ni attente (1.82.0) |
| `troncs`, `troncs oublier` | troncs au sol près de toi (rondins, branches restants, pourriture) ; les retire tous |
| `outils`, `outils neufs`, `outils main <objet>` | outils du sac et usure du premier exemplaire ; donne hache, marteau et scie de fer (essai) ; prend un outil en main (1.93.0) |
| `voilier`, `voilier ici`, `voilier ou` | monte à bord du Joshua (téléportation au mouillage devant Saint-Guirec) ; le mouille là où tu es, en mer ; dit où il est (1.97.0) |
| `trafic`, `trafic non`, `trafic oui` | avions et bateaux : comptes, avion le plus proche ; cacher / montrer (1.95.0) |
| `pierres`, `pierres oublier` | pierres de la tuile d'ici ; toutes reviennent (1.93.0) |
| `sol`, `sol oublier` | objets lâchés par terre près de toi ; tout effacer (1.93.0) |
| `competences`, `competences <nom> <0-100>` | niveaux des métiers (bûcheronnage, menuiserie, taille de pierre) ; en fixe un |
| `poses`, `poses poser <type>`, `poses oublier` | établis, portes, volets posés ; en pose un sans matériaux (essai) ; tous retirés |
| `fabriquer <recette> vite` | fabrique tout de suite (les recettes en données : `fabriquer` les liste, `ramasser_pierres`, `planches_scie`…) |

## Organisation

Le code est rangé en couches qui ne se mélangent pas.

| Dossier / fichier | Rôle |
|---|---|
| `scenes/monde.tscn` | la scène : temps, tuiles, sol, mer, soleil, ciel, joueur, interface |
| `noyau/` | **le monde réel, sans affichage** |
| `noyau/geo.gd` | latitude / longitude ↔ mètres du monde, base, lieux connus |
| `noyau/temps.gd` | horloge du jeu en temps universel (UTC) : heure réelle, avancée ou accélérée pour tester ; heure locale du lieu du personnage |
| `noyau/fuseaux.gd` | vrais fuseaux horaires du monde, heure d'été comprise, sans Internet (`donnees/fuseaux.bin`) |
| `noyau/tuiles.gd` | téléchargement et cache des tuiles d'altitude réelles (marche hors ligne) |
| `noyau/altitude.gd` | altitude en tout point (tuiles réelles, sinon relief de secours) |
| `noyau/soleil.gd` | vraie position du soleil (instant UTC + lieu) et couleurs du ciel selon sa hauteur |
| `noyau/astro.gd` | vraie position de la Lune, sa phase, rotation du ciel étoilé (temps sidéral) |
| `noyau/etoiles.gd` | image des vraies étoiles (`donnees/etoiles.bin`) |
| `noyau/communes.gd`, `villes.gd`, `hydro.gd`, `geolocalisation.gd` | données de la carte : communes de France et grandes villes du monde, lieux remarquables, rivières et lacs, position réelle (localisation de Windows, sinon connexion) |
| `noyau/meteo.gd` | météo réelle au lieu du personnage (Open-Meteo), gardée pour le hors ligne, sinon simulée ; météos de test |
| `noyau/etat_mer.gd` | état réel de la mer au lieu du personnage (Open-Meteo Marine) : houles, mer du vent, marée, eau ; gardé hors ligne, sinon simulé d'après le vent |
| `noyau/serie_horaire.gd` | lecture d'une série heure par heure d'Open-Meteo, valeur à n'importe quel instant |
| `noyau/vagues.gd` | vagues de Gerstner fabriquées à partir des houles (hauteur, période, direction) ; hauteur de l'eau en un point |
| `noyau/cotes.gd` | carte terre / mer d'après le vrai trait de côte (OpenStreetMap, service Overpass), par cases de 0,05°, gardée sur le disque |
| `noyau/cache.gd` | taille du cache sur le disque, dates de visite des zones, purge (commande `cache`) |
| `noyau/trait_de_cote.gd` | du trait de côte à une carte terre / mer d'une case (recollage, découpe, îles, peinture) |
| `noyau/profil.gd` | profil de déplacement : tailles des zones calculées autour du joueur (sol fin, préchargement, mer à vagues), en un seul endroit |
| `noyau/climat.gd` | climat réel du lieu (carte de Köppen, `donnees/climat.bin`) et biome : conifères, palmiers, densité, limite des arbres, calendrier, herbe sèche, flore |
| `noyau/styles_batiments.gd` | styles des bâtiments par région du monde (France en trois, Europe, Amériques, Asie de l'Est, tropiques, déserts, pays froids, Océanie) et forme des toits |
| `noyau/cultures.gd` | cultures des champs : calendrier de chacune (blé, maïs, colza, tournesol, riz, canne, sorgho, coton, soja), parts par région du monde |
| `noyau/neige_sol.gd` | neige qui tient au sol : altitude de la neige selon le climat et l'hiver, neige tombée et fondue d'après la météo réelle |
| `noyau/saisons.gd` | calendrier de la végétation : feuillus, herbe, fougères, sol vu de loin (logique pure) |
| `noyau/relief.gd` | lecture du relief mondial de secours (`donnees/relief.bin`) |
| `monde/` | **ce qu'on voit** |
| `monde/monde.gd` | chef d'orchestre : pose le joueur, téléportation, commandes de console |
| `monde/sol.gd` | sol par morceaux de 256 m autour du joueur, collision près de lui |
| `monde/foret.gd` | arbres en formes simples dans les forêts du sol réel (blocs de 128 m, toujours au même endroit) |
| `monde/herbe.gd` | herbe en touffes simples dans les prairies et champs, sous-bois (herbes hautes, fougères, ronces) dans les forêts (blocs de 32 m, 60 m autour du joueur) |
| `monde/saisons.gd` | envoie chaque seconde la saison du lieu aux arbres, à l'herbe et au sol ; commande `saison` |
| `monde/herbe.gdshader` | couleur des touffes, vent, fondu avant la limite |
| `monde/arbre.gdshader` | couleur des arbres (pièce × nuance de chaque arbre) ; saisons des feuillus |
| `monde/horizon.gd` | horizon lointain : une nappe de relief jusqu'à la distance de vue |
| `monde/horizon.gdshader` | horizon gris, effacé sous le sol proche, abaissé par la courbure de la Terre |
| `monde/ciel.gd` | ciel réel : place le soleil, la Lune et les étoiles, couleurs, brume, clair de lune |
| `monde/ciel.gdshader` | dessin du ciel : dégradé, disque du soleil, Lune et sa phase, étoiles |
| `monde/precipitations.gd` | pluie et neige autour de la caméra, poussées par le vent ; anneaux d'impact au sol (1.81.0) |
| `monde/pluie.gdshader` | goutte de pluie : trait fin dont la queue s'efface, tourné vers où elle va (1.81.0) |
| `monde/neige.gdshader` | flocon : disque doux au cœur blanc qui scintille (1.81.0) |
| `monde/eclaboussure.gdshader` | anneau posé à plat qui s'élargit et s'efface (impact d'une goutte) (1.81.0) |
| `interface/gouttes_ecran.gd` | gouttes de pluie et flocons posés sur l'écran, séchage progressif (1.81.0) |
| `interface/gouttes_ecran.gdshader` | dessin des gouttes (3 couches), flocons qui fondent, buée légère sur les bords (1.81.0) |
| `monde/mer.gd` | mer proche à vagues (1,2 km autour du joueur) et mer lointaine plate, à la hauteur de la marée |
| `monde/mer.gdshader` | dessin de la mer : vagues, couleur des crêtes, vue d'en dessous, courbure de la Terre |
| `monde/grille.gdshader` | sol gris quadrillé (10 m et 100 m), pentes raides plus sombres |
| `joueur/joueur.gd` | déplacements, regard, mode vol, nage et plongée |
| `joueur/corps.gd`, `bras_vue.gd`, `personnage.gdshader` | corps visible et animé, mains en 1re personne, vue à la 3e personne (F), habits par emplacement |
| `modeles/personnage_neuf/personnage.glb`, `outils/personnage_mh/*.py` | (1.96.0) corps du joueur : humain MakeHuman (CC0) fabriqué dans Blender (`bpy`), même squelette et mêmes animations que l'ancien modèle `modeles/personnage/` (gardé pour retour arrière) |
| `jeu/` | **les systèmes de jeu** |
| `jeu/survie.gd` | besoins du corps : faim, soif, fatigue, froid (rythmes, seuils, effets sur l'allure, commande `survie`) |
| `jeu/chaleur.gd` | température ressentie (météo réelle, vent, soleil, abri, feu), isolation des habits, rythme du froid, soif quand il fait chaud, commande `ressenti` |
| `jeu/sante.gd` | santé rongée par les jauges à bout, mort, retour au dernier refuge (abri ou feu), commande `sante` |
| `jeu/sacs_perdus.gd` | sac laissé là où l'on est mort, repère « Mon sac », E pour le reprendre |
| `jeu/sac.gd` | le sac : objets (nourriture, bois, habits), 40 places, manger, commande `sac` |
| `jeu/voilier.gd`, `modeles/voilier/joshua.glb`, `outils/fabriquer_voilier.py` | le voilier Joshua : modèle Blender, flottaison, collision, lampes (1.97.0) |
| `monde/trafic.gd` + `noyau/trafic.gd`, `outils/preparer_trafic.py`, `donnees/trafic_*.txt` | avions et bateaux déduits des routes habituelles (1.95.0) |
| `jeu/pierres.gd` + `noyau/pierres.gd`, `jeu/au_sol.gd` | pierres par tuile (1.93.0) ; objets lâchés par terre (1.93.0) |
| `jeu/herboristerie.gd` + `noyau/herbes_medicinales.gd` | fouiller les herbes : plantes par habitat, saison, climat (1.83.0) ; commande `herbes` |
| `jeu/soins.gd` | maux (brûlure, plaie, rhume) et remèdes du sac (1.81.0) ; commande `soins` |
| `jeu/humidite.gd` | jauge Mouillé : pluie, neige, nage ; séchage à l'air, à l'abri, au feu ; effet sur l'isolation ; commande `mouille` |
| `jeu/fouilles.gd` | meubles à fouiller dans les intérieurs (un ou deux par pièce, selon la pièce et l'époque du bâtiment), contenu déterministe, E pour tout prendre, ravitaillement seulement après plusieurs jours d'absence ; commande `fouilles` |
| `jeu/fabrication.gd` | recettes du sac (bâton, corde, torche, abri), ce qui manque ; commande `fabriquer` |
| `jeu/torche.gd` | torche allumée tenue à droite : flamme, lumière sans ombre, 45 min, éteinte par l'eau ou une averse ; commande `torche` |
| `jeu/camps.gd` | camps (nuits dormies) et terroir qui s'épuise (bois, vivres, meubles) autour de ce qu'on prélève ; commande `camp` (1.64.0) |
| `interface/icones.gd`, `interface/apercu_personnage.gd` | dessin des objets (cases du sac) ; personnage 3D de la fenêtre du sac (1.68.0) |
| `noyau/visage.gd`, `joueur/coiffure.gd`, `joueur/apparence.gd`, `joueur/oeil.gdshader`, `jeu/miroirs.gd`, `interface/ecran_visage.gd` | visage du personnage (1.79.0) : choix (rangs), cheveux et barbe dessinés par le code sur la tête du modèle, iris recoloré, teint et carrure ; miroirs et écran du miroir |
| `jeu/terrassement.gd`, `noyau/terrassement.gd` | terrassement à la pelle (1.76.0) : creuser, remblayer, niveler le relief par cases de 2 m ; commande `terrasser` |
| `monde/tunnels_plan.gd` | tunnels réels d'OpenStreetMap (1.86.0) : plancher, tube, façades, tranchée, trappes dans le sol ; posés par `ponts.gd` |
| `monde/ponts.gd`, `monde/ponts_plan.gd` | ponts réels d'OpenStreetMap (1.75.0) : tablier qui suit le relief, garde-corps, piles, collision, ruines ; logique pure dans `ponts_plan.gd` ; commande `ponts` |
| `jeu/sons.gd`, `noyau/sons_mix.gd`, `interface/ecran_sons.gd` | sons (1.81.0) : ambiances, pas, tonnerre, cris de nuit, outils, musique lointaine ; le mélange est en fonctions pures dans `sons_mix.gd` ; écran « Sons » du menu Échap ; commande `son` |
| `sons/`, `outils/importer_sons.py` | 77 enregistrements CC0 en Ogg Vorbis (`sons/PROVENANCE.md` : auteur, lien et licence de chacun) et l'outil qui les télécharge, vérifie la licence, découpe et reboucle |
| `jeu/barricades.gd` | barricades (1.72.0) : panneaux de planches ou de tôle sur une porte ou une ouverture, abîmés par les rôdeurs ; commande `barricade` |
| `noyau/artisanat.gd` | artisanat en données (1.82.0), logique pure : lit `donnees/artisanat/*.json`, durées, gain de compétence, rondins d'un arbre, meilleur outil |
| `noyau/abattus.gd` | arbres abattus : place notée, souche 3 j puis repousse en 21 j (temps réel) |
| `jeu/competences.gd`, `jeu/outils.gd` | niveaux des métiers (0-100, travail plus rapide) ; outils du sac qui s'usent (efficacité, usages, casse) |
| `jeu/abattage.gd`, `jeu/troncs.gd` | E abat un arbre (hache, travail chronométré, chute animée, souche) ; troncs couchés : élaguer, débiter en rondins |
| `jeu/poses.gd` | établi, porte, volet posés dans le monde (E ouvre, Maj + E démonte, les rôdeurs cognent) ; `donnees/artisanat/poses.json` |
| `donnees/artisanat/` | objets, recettes, compétences, objets posables : ajouter une ligne = ajouter un objet ou une recette |
| `jeu/rodeurs.gd` | danger de la nuit (1.71.0) : silhouettes qui apparaissent la nuit, poursuivent, frappent ; feu et torche les repoussent ; commande `rodeurs` |
| `jeu/travail.gd` | travail chronométré (barre, animation d'ouvrage, interruption) : la fabrication passe par lui ; commande `travail` |
| `interface/fenetre_contenant.gd` | fenêtre de contenu d'un meuble (1.74.0) |
| `joueur/accessoires.gd` | bonnet, gants, jupe du manteau posés sur le squelette (jeu et aperçu du sac, 1.73.0) |
| `jeu/couchages.gd` | paillasses (chambres des bâtiments, ou construites) et sacs de couchage posés : on ne dort que dessus ; commande `couchage` |
| `jeu/refuges.gd` | refuges souterrains (1.92.0) : trappe, pièce sous le sol, échelle, obscurité par la profondeur ; commande `refuge` |
| `jeu/abris.gd` | abris de fortune construits devant soi (appentis de branches, toit avec collision), tiennent 14 jours ; commande `abris` |
| `jeu/vetements.gd` | habits portés par emplacement, isolation (clo) et protection contre la pluie, porter / retirer, habits du départ, commande `habits` |
| `jeu/objectifs.gd` | objectifs « Survivre une nuit », cochés par les autres systèmes, commande `objectifs` |
| `interface/objectifs.gd` | la liste des objectifs en haut à gauche (J) |
| `jeu/sommeil.gd` | dormir à l'abri : se coucher (E), fatigue qui s'en va en temps réel, sommeil pendant l'absence, commande `dormir` |
| `jeu/feux.gd` | feux de camp : allumer, entretenir, s'éteindre en temps réel, dessin greybox, commande `feu` |
| `noyau/adresses.gd` | noms des rues et numéros des maisons lus dans les tuiles OSM, adresse la plus proche, commande `adresse` |
| `monde/batiment.gdshader` | (1.62.0 : textures de détail de près) (1.61.0 : suie des plafonds) (1.60.0) matière des bâtiments : couleur des sommets ; sur les ruines, pierres, enduit écaillé, coulures, suie, mousse, lierre, bois (choisis par l'alpha des sommets) |
| `monde/ruines.gd` | (1.59.0) ruines : qui est en ruine (époque, quartier), brèches des murs, bandes de toit manquantes (logique pure, parties numérotées pour une réparation future) |
| `monde/monuments.gd` | (1.58.0) clocher des églises, clocheton des mairies, tours d'angle et créneaux des châteaux (logique pure, triangles ajoutés au maillage des bâtiments) |
| `monde/plaques.gd` | plaques bleues de numéro à côté des portes, commande `plaques` |
| `jeu/reperes.gd` | repères personnels : liste, fichier `user://reperes.cfg`, piquets et noms dans le monde, commandes `repere` et `reperes` |
| `jeu/boire.gd` | boire avec E au bord d'un lac ou d'une rivière, remplir la gourde, eau de mer refusée |
| `jeu/cueillette.gd` | cueillir avec E les fruits mûrs proches, indice à l'écran, repousse, commande `cueillir` |
| `noyau/cueillies.gd` | places déjà cueillies et délais de repousse (logique pure, gardé dans la sauvegarde) |
| `interface/ecran_sac.gd` | fenêtre du sac (touche I) |
| `interface/fenetre_repere.gd` | fenêtre des repères personnels (touche B) |
| `persistance/sauvegarde.gd` | sauvegarde de la partie (`sauvegarde.cfg`) : lieu, regard, vol, distance de vue, faim / soif / fatigue |
| `interface/` | **ce qui s'affiche par-dessus** |
| `interface/ecran.gd` | ligne du bas (date, heure, lieu, altitude, version, i/s) et message de chargement |
| `interface/jauges.gd` | jauges faim, soif, fatigue en bas à droite |
| `interface/voyant.gd` | voyant de connexion en bas à gauche (vert, orange, rouge ; bleu = mer simulée, blanc = météo simulée) et commande `reseau` |
| `interface/console.gd` | console ² ; chaque partie du jeu y ajoute ses commandes (`ajouter`) |
| `jeu/rendu.gd`, `noyau/affichage.gd`, `interface/ecran_affichage.gd` | réglages d'affichage (1.87.0), F11, écran « Affichage » du menu Échap |
| `interface/menu.gd` | menu Échap (pause) ; les étapes suivantes y ajoutent leurs boutons (`ajouter_bouton`) |
| `interface/carte.gd`, `carte.gdshader`, `carte_nuit.gdshader` | carte du monde (commande `carte`), zone de nuit et téléportation |
| `interface/charte.gd` | charte « Brume » : couleurs et polices |
| `scripts/bump-version.mjs` | change le numéro de version |
| `CLAUDE.md` | règles du projet et état du jeu pour Claude (court, à jour à chaque version) |
| `docs/notes-versions.md`, `docs/ancien-jeu.md`, `docs/batiments.md` | notes techniques détaillées par version, description de l'ancien jeu, résumé des bâtiments |

### Dormir sur une paillasse ou dans un sac de couchage (1.66.0)
On ne dort plus n'importe où sous un toit : il faut un **couchage** à moins de 1,5 m, E dessus te couche (même dehors). Trois sources : la **paillasse de chambre** (certaines chambres de bâtiments en ont une le long du mur, posée par `fouilles.gd`) ; la **paillasse** que tu construis devant toi (4 branches + 2 chiffons, 14 jours, ne se reprend pas) ; le **sac de couchage** (5 chiffons + 1 corde, objet du sac : « Poser » dans I, 30 jours, **Maj + E** le replie). L'**abri de fortune** contient maintenant sa paillasse au fond (le camp naît toujours quand on dort : `camps.nuit`). Dehors, la pluie et le froid s'occupent du reste (humidité, chaleur). Sauvegardé dans `[monde] couchages`. Commande `couchage`.

## Fonctions

### Nouveau corps du joueur (1.96.0, cheveux 1.96.1)
Demande de Thierry (« fais-moi rêver ») : le corps du joueur est maintenant un humain masculin réaliste **MakeHuman** (CC0), fabriqué dans Blender par script (`outils/personnage_mh/`), au lieu du mannequin Quaternius. Même squelette (65 os) et mêmes 42 animations : marche, course, sprint, accroupi, nage, pistolet, etc. jouent telles quelles. Habits peints (veste, pantalon, chaussures), cheveux, barbe, yeux, bonnet, gants, miroirs : inchangés pour le joueur. 26 756 triangles (≈ 14 000 avant). Ancien modèle gardé dans `modeles/personnage/` (retour arrière : voir `docs/notes-versions.md`, 1.96.0). Refaire le modèle : `MH_DIR=<dossier> python3 outils/personnage_mh/modeliser.py -- --out modeles/personnage_neuf`.

### Le voilier Joshua (1.97.0)
Demande de Thierry : un voilier « de type Joshua de Moitessier » (ketch en acier, coque ronde, quille longue), **habitable**, dans le jeu. Le voilier de l'ancien jeu (0.43 à 0.45) n'a pas été repris : celui-ci est un **modèle Blender**.
- **Modèle** : `modeles/voilier/joshua.glb` (≈ 25 000 triangles, 0,86 Mo), fabriqué par `outils/fabriquer_voilier.py` (`pip install bpy`, puis `python outils/fabriquer_voilier.py -- <dossier>` ; `--sans-rendus` saute les images de contrôle). Le Joshua réel mesure 12 m (3,35 m de large) ; le modèle était **agrandi de 25 %** en 1.97.1 (15 m) ; **1.99.0 : retour à la taille réelle** (`ECHELLE` = 1, fiche : coque 12,07 m, 3,68 m de large, flottaison 10,43 m, acier, 14 t, lest 4 t, quillard) pour que le pont et le carré paraissent spacieux à pied. Pont percé sous le rouf et la descente, rouf creux, cinq marches, carré (banquettes, table), cuisine à bâbord, table à cartes à tribord, toilettes, deux cabines (une couchette à l'arrière, deux en V à l'avant), trois cloisons à porte. Le `.import` n'est pas versionné : Godot l'importe au premier lancement.
- **Dans le jeu** (`jeu/voilier.gd`, nœud `Voilier`, un corps animé) : mouillé devant Saint-Guirec (48,8405 N ; 3,4925 O), il flotte sur la vraie surface de la mer (marée, vagues : hauteur lue en 4 points, tangage et roulis lissés). Le joueur posé dessus est emmené. La mer n'est pas dessinée dans la coque (`mer.gdshader`, `mer.regler_voilier`). Au-delà de 3 km, il disparaît, sa collision aussi. Collision de marche = maillage `Collision-colonly` du modèle. Cinq lampes (`Lampe_*`) : lumières sans ombre, plus fortes la nuit.
- **À bord** : descente raide (≈ 50°) : pente marchable portée à 54° tant qu'on est à bord. Sous le rouf on marche debout ; **dans les toilettes et les cabines (plafond ≈ 1,3 m) il faut s'accroupir (Ctrl)**. Portes de cloison : 1,25 m.
- **Essai (conteneur, Godot sous lavapipe)** : on se pose sur le pont, on descend debout dans le carré, on passe accroupi par les toilettes jusqu'au fond de la cabine avant, sans blocage. Pas essayé : Iris Xe (images par seconde), grosses vagues, la mer près de l'étrave (le trou dans l'eau est un contour approché), la pluie dans le rouf.
- **Plus tard** : monter depuis l'eau, dormir sur les couchettes, voiles et navigation, textures et détails, vitres ouvertes, cap face au vent, lumières avec ombre.

**1.99.0** : (1) **Table à cartes** : E près du tabouret (`Point_siege` du modèle) assoit le joueur (`Voilier.assis`, yeux bas, regard vers la table) et ouvre `interface/table_a_cartes.gd` : position et cap, météo du moment, prévisions toutes les 3 h (`Meteo.previsions`, heure du lieu), mer (vagues, houle, marée, eau), bouton « Déplier la carte du monde » ; Échap ou E : se lever. (2) **Mer masquée dans la coque** d'après la vraie largeur de flottaison (table `FLOTTAISON` de `mer.gdshader`, calculée par `fabriquer_voilier.py`) : plus de filet d'eau le long des parois. (3) **Le joueur est emporté par le bateau** : sa place dans le repère du bateau est gardée à chaque image (avance, tangage, roulis), le regard tourne avec le cap ; `platform_floor_layers = 0` évite le double déplacement. (4) Retour à la taille réelle.

**1.99.2** (Earth Modded, étape 1 « chargement par priorité » + retour de Thierry) : (1) **Intérieurs construits par priorité** (`interieurs.priorite` / `trier_par_priorite`) : avant, l'ordre des plans lancés (4 en même temps) et construits (1 par image) était celui du hasard des carreaux ; maintenant le bâtiment dont **la porte est la plus proche** passe en premier (0 si on est dedans), avec **30 % d'avance** pour celui vers lequel on marche ; 3 intérieurs par image (au lieu de 1) pendant l'écran d'attente. Le relief, les carreaux de bâtiments et la forêt étaient déjà servis du plus proche au plus loin, et les lumières ont déjà une portée et une ombre qui s'éteint avec la distance. (2) **Plus d'indice « Eau de mer : elle ne se boit pas » à bord du Joshua** (`Voilier.a_bord`) : le pont est à hauteur de l'eau et la cabine sous la flottaison.

**1.99.4 (retour de Thierry : bôme, « flac flac », regard)** : (1) bômes à 2,3 m au-dessus du pont (grand-voile et artimon, dont celle au-dessus du poste de barre) : on passe debout dessous. (2) Le « flac flac » venait de `sons._dans_l_eau` : « pieds dans l'eau » = altitude < 0,35 m et case de mer, donc toujours vrai à bord ; à bord (`Voilier.a_bord`), plus d'eau et revêtement « bois ». (3) `Voilier._process` : la caméra reprend le tangage et le roulis du bateau (inclinaison en axes du monde, recomposée avec le regard libre, entrée et sortie en 0,5 s) ; le corps du personnage ne s'incline pas, seulement le regard.

**1.99.3 (retour de Thierry : « de l'eau à l'intérieur »)** : cause trouvée en jeu : le plancher de la cabine est **sous** le niveau de la mer et `Mer.surface()` ne connaissait pas la coque, donc le jeu croyait qu'on **nageait** dans la cabine (animation de nage : corps penché, jauge Mouillé, voile bleu-vert, « Eau de mer » avec E). `Mer.dans_coque(x, z)` (même table `FLOTTAISON` que le shader, marge 0,2 m) : `surface()` y rend −INF ; `surface_libre()` garde la vraie hauteur (voilier, trafic) ; `boire.chercher` ne cherche plus d'eau dans la coque. Table `FLOTTAISON` élargie aux deux bouts (les cabines avant et arrière avaient un filet de mer au sol).

**1.97.1 (retour de Thierry)** : modèle agrandi de 25 % (`ECHELLE` dans `outils/fabriquer_voilier.py`, `jeu/voilier.gd` et `mer.gdshader`) ; bômes relevées (≈ 2,1 m au-dessus du pont : elle était à hauteur de visage) ; roue de barre remise de face (elle était vue de côté), reculée dans le cockpit, le barreur se tient derrière ; **couleur des bateaux du trafic** : elle était tirée de la position du bateau, donc changeait à chaque image ; elle est maintenant tirée du tronçon et du numéro du bateau.

### Avions et bateaux du monde entier (1.95.0)
Demande de Thierry : voir des avions dans le ciel et croiser des bateaux, partout. **Pas de temps réel** (les sites de suivi sont bloqués ou payants) : les **routes habituelles** sont préparées une fois (`outils/preparer_trafic.py`) et le trafic en est **déduit de l'heure**, de façon déterministe : au même instant, tout le monde voit les mêmes avions et bateaux, rien n'est sauvegardé ni téléchargé.
- **Avions** : 3 175 aéroports et 18 701 paires reliées (OpenFlights, ≈ 103 000 vols par jour, comme dans la réalité), chaque vol part à une heure tirée au hasard entre 5 h et 23 h **heure locale** du départ, vole à 830 km/h en moyenne, monte et descend en douceur (croisière 1,5 à 11,8 km selon la distance), cap = direction de la route. Dessinés jusqu'à la distance de vue, les **48 plus proches** au plus, grossis au loin pour rester visibles. La nuit : **feux à éclats** (rouge, éclat blanc). **Un ciel couvert cache** les avions de haute altitude. Comme dans la réalité, les avions ne volent pas sur des routes tracées au crayon mais sur le grand cercle entre les deux aéroports : la Manche est très fréquentée, l'Atlantique Nord et le Pacifique sont presque vides.
- **Bateaux** : routes maritimes mondiales (CIA, via « Global Shipping Lanes ») : un bateau tous les 90 km sur les routes majeures, 180 km sur les moyennes, 350 km sur les mineures (3 800 bateaux en tout), vitesses de 5,5 à 12,5 m/s. Ces routes ignorent les côtes : j'ai ajouté **à la main** le rail de la Manche (Ouessant - Douvres), des ferries (Roscoff - Plymouth, Saint-Malo - Jersey, Douvres - Calais, Portsmouth - Le Havre) et une ligne de pêche et plaisance du Trégor (Ploumanac'h - Bréhat) ; les positions sont de mémoire, à corriger. Dessinés à moins de 25 km (40 au plus), posés sur la vraie surface de la mer (marée, vagues), **cachés si le trait de côte dit « terre »**. **(1.98.0) Cinq formes** construites par script (`monde/formes_bateaux.gd`, 230 à 550 triangles chacune, matière `monde/bateau.gdshader`) : **cargo porte-conteneurs** (coque affinée à l'avant, château et cheminée à l'arrière, piles de conteneurs colorés), **pétrolier** (pont bas rouille, tuyauteries, château haut), **ferry** (trois ponts blancs à bandes de vitres, deux cheminées), **voilier** (12 m, grand-voile et foc) et **chalutier** (timonerie à l'avant). Le type dépend de la route : routes du monde = cargos et pétroliers, lignes de ferry = ferries, pêche du Trégor = voiliers et chalutiers. La **couleur de la coque** (bleu nuit, rouge brique, vert sapin, noir, gris, bleu) est fixée par le bateau (avant 1.98.0 elle était tirée de sa position et clignotait). `trafic` donne le détail par type.
- Fichiers : `donnees/trafic_aeroports.txt`, `trafic_routes.txt`, `trafic_mer.txt` (lus dans un fil au lancement), licences dans `donnees/TRAFIC-LICENCE.txt`. Code : `noyau/trafic.gd` (pur), `monde/trafic.gd` (nœud `Trafic`, deux MultiMesh + un pour les feux, un fil qui cherche les vols toutes les 30 s ; étapes « Trafic vols » et « Trafic bateaux » dans `saccades`).
- **Essai** : `tp ploumanach` ou `tp 50.3 -1.0` (rail de la Manche), `vue 100`, lever les yeux ; `trafic` donne les comptes, `trafic non` / `trafic oui` le cache ou le montre.
- **Plus tard** : traînées de condensation, bruit d'un avion qui passe, avion à l'atterrissage dans les vrais aéroports (piste, relief), vrais ports et couloirs d'entrée (OpenStreetMap, bloqué depuis le conteneur), plus de ferries, bateaux de pêche autour des ports, un mode « en direct » facultatif (adsb.lol, AISStream : clés et réseau, à décider), modèles Blender d'un avion et d'un cargo.

### Outil en main, établi, pierres, objets au sol (1.93.0)
Demande de Thierry (rapport sur la 1.87.0), « à la Wurm / Minecraft ». **Outil en main** : pour travailler dans le monde (abattre un arbre, débiter un tronc, creuser), l'outil doit être **en main** : dans le sac, « Prendre en main » (ou glisser l'outil sur la case « En main », « Ranger » pour le reposer) ; la main se sauvegarde (`[metiers] main`). Le **clic gauche** est le bouton d'attaque : avec une hache en main, l'indice « Clic : abattre l'arbre » apparaît près d'un arbre et le clic commence le travail (`jeu/outils.gd` émet `attaque`, `jeu/abattage.gd` l'écoute ; E ne sert plus à abattre). La pelle reste sur X mais doit aussi être en main. Les recettes (marteau, scie…) se contentent d'un outil dans le sac. **Établi** : E sur un établi posé ouvre le sac sur l'onglet « Fabriquer » ; les grosses fabrications (porte, volet, barricade de planches, barricade de tôle) demandent d'être à moins de 4 m d'un établi (« il manque un atelier : etabli » sinon) ; les petites choses (bâton, corde, torche, bandage…) n'en demandent pas. Si tu t'installes ailleurs, il faut en refaire un (Maj + E démonte et rend 4 planches et un rondin). **Pierres** (`noyau/pierres.gd`, `jeu/pierres.gd`) : sur un sol de nature, « E : ramasser une pierre (n ici) » ; chaque tuile de 8 m a un nombre fixe de pierres (de 0 à 8 selon l'habitat : en moyenne 3,5 sur la roche, 0,5 en prairie ou en forêt, 0 en ville ou dans l'eau) ; les pierres ramassées reviennent 10 jours réels plus tard ; plus de pierres dans les meubles (il n'y en avait pas). **Lâcher** (`jeu/au_sol.gd`) : « Lâcher » (une) et « Lâcher tout » dans le sac posent l'objet devant toi (petite boîte de la couleur de son icône), E le ramasse ; la gourde et la torche entamée ne se lâchent pas.

### Sensations, toux, mal de ventre, cuisine à la casserole (1.90.0)
Demande de Thierry (rapport sur la 1.87.0). **Sensations** : sous la météo, la ligne « Tu te sens : … » dit en mots comment va le personnage (`noyau/sensations.gd`, logique pure) : j'ai froid / très froid / je gèle, j'ai trop chaud, j'ai soif / très soif / je meurs de soif, j'ai un petit creux / faim / je meurs de faim, j'ai besoin de repos / je n'en peux plus / je tombe de sommeil, je suis mouillé / trempé, je tousse, j'ai mal au ventre, ça me brûle, ma plaie me fait mal ; « je me sens bien » si rien ne cloche. **Toux** : avec un rhume (gravité ≥ 15 %), une quinte de toux de temps en temps (80 s entre deux au début, 18 s à gravité maximale), son `sons/toux_1..4.ogg` (CC0, Freesound 650914, `outils/importer_sons.py toux`). **Mal de ventre** : nouveau mal (`ventre`, guérit seul en 14 h, plus vite en dormant) ; boire de l'eau non traitée (à la source avec E, ou à la gourde remplie à la source) donne 30 % de risque d'en attraper un (+35 % de gravité). Les tisanes de menthe (−50 %), camomille (−35 %) et reine-des-prés (−15 %) le soignent. **Cuisine** : la **casserole** (2 métal brut, ou trouvée dans les cuisines) est le contenant ; dans le sac, sélectionner la gourde puis « Faire bouillir » (casserole + feu allumé à portée, 20 s de travail) rend son eau sans risque jusqu'à la prochaine remplissage à la source. Les **tisanes** et le sirop de thym demandent maintenant la casserole (gardée, non consommée), un feu allumé et une gorgée de la gourde. `sac.gourde_propre` est sauvegardée ; commande `soins ventre <0-100>` pour essayer.

### Affichage, version et plein écran (1.87.0)
- **Version** : le menu Échap affiche « Version x.y.z » en bas (pour les rapports par version).
- **Plein écran** : touche **F11** (marche aussi dans le menu, réservée aux commandes) ou bouton « Plein écran (F11) » du menu ; revient en fenêtre agrandie.
- **Reflet des miroirs (1.89.0)** : la glace des miroirs muraux montre un vrai reflet (`jeu/reflet.gd` : caméra miroir dans un SubViewport, placée à l'image de tes yeux, plan proche = la glace). Un seul reflet à la fois, à moins de 6 m, dans la direction du regard ; coupé et sans coût en dehors. Réglage « Reflet des miroirs » du menu Affichage : Non / Basse 320 (défaut) / Moyenne 480 / Haute 640 / Très haute 960 (« Économe » = Non, « Élevé » = Haute, « Ultra » = Très haute). En 1re personne la tête et le visage s'affichent dans le reflet (`corps.regler_reflet`). Le miroir de poche garde l'écran du visage.
- **Menu Échap › Affichage** : préréglages (« Iris Xe (défaut) » = le jeu d'avant, « Économe », « Élevé », « Ultra ») et un menu déroulant par détail : ombres du soleil (taille, distance, douceur), MSAA, FXAA, résolution du rendu (50 à 150 %), SSAO, halo, distance des arbres / de l'herbe / des bâtiments et intérieurs / des textures (× 0,5 à × 3 : multiplie les distances du profil, la forêt, l'herbe et les bâtiments sont replantés), part de particules, synchro verticale, limite d'images, plein écran. Appliqué tout de suite, gardé dans `user://affichage.cfg`.
- Code : `noyau/affichage.gd` (liste des réglages, préréglages, lecture/écriture ; pur), `jeu/rendu.gd` (nœud Rendu : applique au moteur, F11), `interface/ecran_affichage.gd`. `noyau/profil.gd` multiplie ses distances par le réglage.

### Outils, abattage, planches, menuiserie (1.82.0, phase 1 « bois » de l'artisanat à la Wurm)
**Chaîne** : pierres → outils de pierre → abattre → élaguer → rondins → planches → établi → porte, volet, barricade.
- **Pierres** : onglet Fabriquer, « Ramasser des pierres » (12 s, 2 pierres, partout). **Hache de pierre**, **marteau de pierre** (bâton + pierre + corde), **scie de pierre** (2 pierres + 2 branches + corde, demande un marteau). Les vrais outils (hache en fer, marteau, scie) se trouvent dans les **ateliers** (fouille) ou se **forgent** (métal brut du recyclage 1.76.0 : 2 à 3 métal brut + bâton). Un outil **s'use** à chaque travail, le premier exemplaire entamé est suivi, il casse à zéro ; il suffit de l'avoir dans le sac.
- **Abattre** : une hache EN MAIN (1.93.0), face au pied d'un arbre de plus de 3 m, « Clic : abattre l'arbre » (clic gauche ; E cueille sur un fruitier). **À la Wurm (1.91.0)** : plusieurs **sessions de hache** de ≈ 7 s (geste de hache, coups sur le tronc, barre), leur nombre selon le rayon et la hauteur (2 pour un jeune arbre, jusqu'à 10 pour un géant ; commande `abattre` pour le voir) ; **le clic pendant une session** met la suivante en file (3 actions au plus) ; un pas interrompt, les sessions faites restent comptées (jusqu'à la fermeture du jeu). Hache et compétence jouent sur la durée d'une session. L'arbre **tombe en 2 s à l'opposé de toi** (son d'arbre qui tombe), couché le long de la pente, sa couronne suivant la saison ; à sa place une **souche** (3 jours), puis une **pousse** qui regrandit en 21 jours (temps réel), puis la forêt reprend sa vie normale. Le bloc de forêt est replanté, pas le monde. Chaque arbre pèse sur le **bois du terroir** du camp (1.64.0) : de plus en plus rare autour d'un camp.
- **Tronc au sol** (collision ; pourrit en 8 jours) : E **élague** (branches dans le sac, même sans outil mais plus lentement) puis **débite** (un rondin de 2 m par travail, 3 places du sac ; si le sac est plein le tronc attend).
- **Rondin** → bois de chauffe (8 branches, hache) ou **planches** (scie : 4, hache : 2). **Établi** (6 planches + 1 rondin + 2 cordes, marteau) : « Poser » dans le sac ; **porte** (4 planches + 2 clous) et **volet** (2 planches + 1 clou) se fabriquent **à moins de 4 m d'un établi** et se posent (« Poser ») dans une ouverture, E les ouvre et les ferme, Maj + E les démonte ; les rôdeurs coincés contre eux les abîment. **Barricade de planches clouées** (4 planches + 1 corde) : le système de 1.72.0.
- **Compétences** (Bûcheronnage, Menuiserie, Taille de pierre, 0-100) : montent à l'usage, vite au début ; à 100 un travail dure moitié moins. Gardées dans la sauvegarde (`[metiers]`).
- **Extensible** : tout est dans `donnees/artisanat/` (`objets.json`, `recettes.json`, `competences.json`, `poses.json`) : ajouter l'argile, la poterie ou le chariot = ajouter des lignes. Un modèle Blender `res://modeles/artisanat/<type>.glb` remplace automatiquement les boîtes d'un objet posé (Blender n'était pas joignable : formes simples pour l'instant).
- **Feuille de route Wurm (phases, au choix de Thierry)** : 1 bois (fait) ; 2 pierre, argile, briques, poterie, four ; 3 métal : minerai, charbon de bois, forge, enclume, outils et armes de fer ; 4 cuisine et conservation : farine, pain, salaison, fumage, séchage ; 5 conteneurs : tonneaux, caisses, jarres, paniers ; 6 textile et cuir ; 7 agriculture : labour, semis, moulin ; 8 animaux et transport : cheval, selle, charrette, chariot, barque ; 9 construction libre case par case.

### Se regarder dans un miroir et changer de visage (1.79.0)
Demande de Thierry (références Fallout 3, Skyrim, GTA). Le personnage garde son corps Quaternius ; le **visage** se règle devant un miroir : **coiffure** (chauve, rasée, courte, mi-longue, longue, queue de cheval, crête, frisée), **couleur des cheveux** (12 teintes, sourcils assortis), **barbe** (rasé, trois jours, moustache, bouc, bouc et moustache, courte, pleine, longue), **yeux** (8 couleurs d'iris), **teint** (7 nuances) et **carrure** (largeur et épaisseur du corps, pas la taille). Départ : cheveux courts châtain, pas de barbe.
- **Miroir de bâtiment** : salles de bains et sanitaires (toujours), chambres (6 fois sur 10). Un meuble bas a son miroir accroché au mur au-dessus ; une armoire ou un casier a sa glace sur la porte. Regarde-le de près (moins de 1,6 m, de face) : « **E : te regarder dans le miroir** » (le regard sur le miroir passe avant la fouille du meuble dessous).
- **Miroir de poche** (objet du sac) : bouton **Se regarder** dans I. Il se **fabrique** (1 éclat de verre + 1 chiffon, 15 s) ; l'**éclat de verre** se trouve en fouillant (salles de bains, chambres, séjours, cuisines ; plus souvent dans les ruines post-apo) et un miroir de poche tout fait s'y trouve parfois.
- **L'écran** : le visage en gros plan à gauche (glisser pour le tourner), ‹ › par réglage, « Au hasard », **Valider** (Entrée) ou **Annuler** (Échap). Le choix se voit en 3e personne, dans l'aperçu du sac, et est **sauvegardé** (`[visage]`). Un **bonnet** cache la calotte de cheveux (la barbe, la queue et les cheveux longs restent).
- Pas de vrai reflet : une seconde caméra coûterait cher sur Iris Xe ; la « vue de face » est le gros plan de l'écran.
- Commandes : `visage` (ton visage), `visage ouvrir`, `visage hasard`, `visage <coiffure|cheveux|barbe|yeux|peau|carrure> <rang>`, `miroir` (donne un miroir de poche).
### Refuges souterrains (1.92.0, ponts et souterrains, suite)
Avec une **pelle**, 10 branches, 3 cordes et 2 chiffons, l'onglet Fabriquer propose **Refuge souterrain** (3 min de travail) : une **trappe** de bois au ras du sol, 1 m devant toi, et sous elle une **pièce de 3 m × 4 m** (2,3 m sous plafond, murs et dalle de béton de terre) à 4 m de profondeur, avec une échelle et une **paillasse** (on y dort). **E sur la trappe** descend, **E près de l'échelle** remonte. La pièce est une boîte fermée posée sous le relief (la collision du sol est à une face, comme pour les tunnels) ; sa dalle est sur la couche 1 donc on est « à l'abri ». Refusé : dans l'eau, sol à moins de 3 m d'altitude (nappe), pente de plus de 0,8 m sur l'emprise, autre refuge à moins de 8 m. **Obscurité par la profondeur** (`refuges.sous_terre`, aussi dans les **tunnels OSM**) : plus les yeux sont sous le relief (0,8 m → 2,4 m), plus la lumière ambiante baisse (jusqu'à 8 %, `ciel._energie_ambiante`) ; il faut une torche. Pluie et neige coupées sous terre. Sauvegarde : [monde] refuges. Commande `refuge` (liste, `creuser` : sans matériaux, `oublier`, `profondeur`). Pas encore : plusieurs pièces, étayage, ventilation, tunnel creusé à la pelle.

### Tunnels (1.86.0, ponts et souterrains, étape 3 sur 3)
Les **tunnels d'OpenStreetMap** (routes, métro, chemins marqués « tunnel ») sont refaits dans le relief : un **plancher** suit la droite entre le sol des deux bouts, un **tube** (murs, toit, façades d'entrée) passe sous la colline et on le traverse à pied. Là où le sol est à moins de 3 m au-dessus du plancher, le relief est **creusé en tranchée** (même mécanisme que la pelle, `TERRASSEMENT.creuser_jusqu_a`) ; là où il passe au-dessus du tube (3 à 6 m), le sol est **percé** (trappes : `TERRASSEMENT.trappes`, maillage et collision du sol retirés, `sol._trous_du_morceau`) pour que sa pente ne barre pas l'entrée. **Là où c'est logique** : seulement si le sol passe 4,8 m au moins et 14 m au plus au-dessus du plancher quelque part (relief plat : la route reste au sol ; trop profond : ignoré) et jamais plus bas que 1,5 m sous lui (sinon c'est un viaduc). Fichiers : `monde/tunnels_plan.gd` (logique pure), construit et rangé par `monde/ponts.gd` (commande `ponts` : le décompte dit combien de tunnels). Pas encore : obscurité selon la profondeur, pièces creusées sous le sol (refuges).

### Terrassement à la pelle (1.85.0, ponts et souterrains, étape 2 sur 3)
Avec une **pelle** dans le sac (pelle de pierre : 1 bâton + 2 pierres + 1 corde, lente ; pelle de fer : 2 métal brut + 1 bâton + 1 corde, deux fois plus vite), **X** travaille le sol **2 m devant toi** : **creuser** (−0,5 m au centre, on ramasse de la **terre**), **remblayer** (+0,5 m, on rend de la terre), **niveler** (le sol de la zone est tiré vers la hauteur où tu te tiens : de quoi poser une cabane). **Maj + X** change de geste ; l'écran l'indique quand tu es à l'arrêt. Chaque geste est un travail chronométré (12 s avec une pelle neuve de fer ; la compétence **terrassement** l'accélère, la pelle s'use). Limites : 3 m de creusé et 2,5 m de remblai au plus ; pas à moins de 3 m de l'eau (le trou se remplirait), ni près du niveau de la mer. Une **terre** vaut 2,5 m³ ; niveler une pente demande de la terre que tu as déjà. Le relief travaillé est **sauvegardé** ([monde] terrassement), la forêt et l'herbe replantent à la nouvelle hauteur. Commande `terrasser` (info, `creuser|remblayer|niveler`, `vite` : un geste sans pelle ni attente, `oublier` : tout remettre). Pour la suite : cabane de rondins, de terre sèche, de briques d'argile cuite (`terrain_plat`), tranchées d'accès des tunnels, pièces sous le sol.

### Ponts (1.75.0, ponts et souterrains, étape 1 sur 3)
Les **vrais ponts d'OpenStreetMap** (routes, voies ferrées, chemins et passerelles marqués « pont » dans les tuiles) sont posés au-dessus du relief : **tablier** qui rejoint le sol aux deux bouts (rampe cachée sous terre : pas de marche), **garde-corps** (muret) des deux côtés, **piles** tous les 14 m quand le tablier est à plus de 2,5 m du sol, rails sur les ponts de voie ferrée. On **marche dessus** (collision comme les bâtiments, à moins de 150 m). **Là où c'est logique** : un pont n'est construit que si le relief passe au moins 1,2 m sous lui (rivière, vallon) ; sinon la route reste sur le sol. **Certains sont ruinés**, selon le quartier comme les bâtiments (≈ 7 % des ponts, 30 % ou 60 % dans les quartiers abîmés, plus pour les voies ferrées) : tablier cassé au milieu ou à moitié emporté (tranches visibles, on tombe dans le vide), blocs de garde-corps tombés, piles réduites à des moignons. Commandes : `ponts` (état), `ponts aller [n]` (au premier bout du n-ième pont le plus proche), `ponts non|oui`, `ponts ruine oui|non|auto` (essai : tous / aucun / selon le quartier).

### Recyclage et métal (1.76.0)
Dans le sac, « Recycler » rend une part de la matière (travail chronométré et interruptible, comme la fabrication) : habits → chiffons, corde → chiffons, bâton → branche, pièces de métal (« ferraille », trouvée en fouillant ateliers, réserves, halles, cuisines) → métal brut. Nouvelles recettes : clous, couteau, barricade de tôle (4 métal brut + 2 cordes). Table `RECYCLAGE` dans `jeu/fabrication.gd`. Console : `recycler`, `recycler <objet> vite`.

### Contenants à la Fallout 3 (1.74.0)
E devant un meuble ouvre une fenêtre (`interface/fenetre_contenant.gd`) : on prend objet par objet ou « Tout prendre ». Ce qu'on laisse reste (`fouilles.partiel`). Ravitaillement seulement après plusieurs jours d'absence, sans délai affiché.

### Remèdes : bandages, onguents, pommades, tisanes (1.84.0)
Demande de Thierry : fabriquer bandage, onguent, pommade, tisane et remèdes. 15 remèdes dans l'onglet Fabriquer (`SOINS.RECETTES`, données ; compétence « herboristerie » qui raccourcit le travail) : **bandage de fortune** (2 chiffons), **bandage aux herbes** (chiffon + 2 plantain : plaie −35 %, protégée 10 h), **cataplasme** (2 achillée + sphaigne : plaie ou brûlure), **onguent cicatrisant** (2 consoude + résine de pin : plaie −50 %, 12 h), **onguent de millepertuis** (2 millepertuis + résine : brûlure −35 %, plaie −25 %), **pommade pour brûlures** (2 joubarbe + miel : brûlure −60 %, 8 h), **sirop de thym** (3 thym + miel, près d'un feu : rhume −50 %), et neuf **tisanes** (camomille, tilleul, sureau, écorce de saule, églantier, menthe, ortie, aiguilles de pin, reine-des-prés) : il faut **un feu allumé à portée** et **une gorgée de la gourde** ; chaude, elle calme la soif (−10 %) et le froid (−12 %), plus un effet propre (rhume, fatigue, un peu de santé). Les herbes viennent de la fouille (1.83.0), le miel des maisons. Dans le sac : « Appliquer » ou « Boire » ; un remède dont on n'a pas besoin est refusé sans rien perdre. Nouvelles clés d'une recette : `feu` (vrai : un feu à portée) et `eau` (gorgées de gourde).

### Herboristerie : fouiller les herbes (1.83.0)
Demande de Thierry : récolter des herbes en fouillant, comme dans Wurm. Debout et immobile sur un sol qui porte de la végétation, l'écran propose **E : fouiller les herbes** (dernier recours de E : fruit, meuble, feu, eau, lit passent avant ; rien sous un toit). Le personnage s'accroupit 6 s (un pas interrompt), puis trouve 0 à 2 plantes. Ce qu'on trouve dépend de l'**habitat** (classe du sol réel : prairie, champ, forêt, lande, zone humide, rive d'une eau douce, roche, verger, friche), du **jour de l'année du lieu** (hémisphère sud décalé) et du **climat de Köppen** (conifères selon la part du biome). 17 plantes (`noyau/herbes_medicinales.gd`, données) : plantain, achillée, consoude, millepertuis, joubarbe, camomille, tilleul, sureau, thym, ortie, menthe, reine-des-prés, écorce de saule, sphaigne, églantier, résine et aiguilles de pin ; l'hiver ne laisse que la joubarbe (toits et rochers), la sphaigne, l'écorce de saule, l'églantier et les pins. La même place donne la même chose le même jour ; une place fouillée est vide 3 jours réels (sauvegarde [monde] herbes). Chaque plante a une icône et une phrase dans le sac. Commande `herbes` (ce qui pousse ici, `herbes jour <n>` essaie un autre jour, `herbes oublier`).

### Brûlures, plaies, rhume : les maux (1.81.0)
Demande de Thierry : marcher dans un feu de camp brûle. `jeu/soins.gd` suit trois **maux** (gravité 0 à 1) qui rongent la santé commune et l'empêchent de remonter dès 25 % : **brûlure** (marcher dans le foyer, 0,42 m de rayon, le cercle de pierres se longe sans risque ; en pleines flammes : brûlure +45 %/s et santé −5 %/s ; sur des braises vives : le tiers ; guérit seule en ~10 h ; nager ou verser une gorgée de gourde (« Rafraîchir la brûlure » dans le sac) la calme), **plaie** (chaque coup d'un rôdeur en ouvre une ; ne guérit pas seule au-dessus de 30 %, s'infecte de 3 %/h sans pansement ; un bandage la protège 6 h et la fait guérir deux fois plus vite), **rhume** (pris après 3 h de froid fort, double mouillé ; reste stable frissonnant, empire transi, guérit en ~30 h au chaud). Annonces à chaque palier, « Maux : … » dans la fenêtre du sac, mort « brûlé dans un feu » / « d'une plaie infectée » possible, maux effacés à la mort. Premier remède : **bandage de fortune** (2 chiffons, onglet Fabriquer, bouton « Appliquer » dans le sac). Les herbes et les autres remèdes arrivent aux versions suivantes (table `SOINS.REMEDES` : données). Sauvegarde [soins] ; commande `soins` (`soins brulure 50`, `soins guerir`).

### Feu réaliste : flammes, braises, fumée, étincelles (1.77.0)
Demande de Thierry : le feu doit ressembler à un vrai feu. Chaque feu est maintenant dessiné par trois nuages de particules (`jeu/feux.gd`, `_particules`) : des **flammes** (taches lumineuses jaune clair → orange → rouge qui montent et rétrécissent), une **fumée** grise qui grossit en montant et que **le vent penche** (vitesse et direction de la météo réelle), des **étincelles** qui montent puis retombent. Dessous, un **tas de braises** qui pulse. La **lumière** vacille (trois ondes + un creux de temps en temps, `vacillement`), vire au rouge et baisse quand le feu tombe. **Cycle de vie** : flammes pleines tant qu'il reste 40 min de bois, elles baissent, et dans les 8 dernières minutes elles meurent (il ne reste que des braises) ; éteint, les braises refroidissent en 30 min (elles éclairent encore faiblement) et un filet de fumée dure 10 min. À découvert sous la pluie, les flammes sont plus basses. Coût : au plus ~64 particules par feu, rien au-delà de 70 m (`PORTEE_PARTICULES`), l'ombre en cube seulement pour un vrai feu. Les nouveaux effets sont préchauffés avec le feu d'essai de l'écran d'attente. Non fait : bûches et pierres modélisées dans Blender (Blender non joignable pendant cette version).

### Sons réalistes et musique lointaine (1.81.0)
- **Quoi** : le jeu avait jusqu'ici un monde muet. Il a maintenant des sons **enregistrés** (aucun n'est synthétisé), tous sous licence **CC0** (domaine public), pris sur Freesound : auteur, titre, lien et licence de chacun sont dans `sons/PROVENANCE.md` (la licence est lue sur la page du son par `outils/importer_sons.py`, qui refuse tout son non CC0). 77 fichiers, 8 Mo, Ogg Vorbis mono 32 kHz (musiques en stéréo), lus en flux (peu de mémoire).
- **Ambiances** (fondus de 2,5 s, elles suivent ce qui t'entoure, relevé deux fois par seconde) : vent et vent fort (vitesse et rafales réelles), pluie dehors, pluie sur un toit, mer (jusqu'à 350 m), rivière (jusqu'à 70 m), forêt de jour avec ses oiseaux, oiseaux de la campagne (plus fournis à l'aube et au crépuscule, rares par grand froid, pluie ou vent), grillons de nuit (nuit douce, ni pluie ni gros vent, tus quand un rôdeur approche), ton de pièce dans un bâtiment, feu qui crépite (lecteur 3D posé sur le feu allumé le plus proche, jusqu'à 60 m).
- **Ponctuels** : tonnerre après chaque éclair du ciel (retard de 0,4 à 7 s selon l'éloignement), chouettes (25 à 70 m) et loups (120 à 220 m) la nuit, en 3D ; **pas** selon le sol sous les pieds (herbe, gravier des chemins, bitume et pierre, sable, boue des zones humides, neige dès 2 cm, plancher dans un bâtiment, eau peu profonde), rythme et force selon l'allure (discrétion feutrée, sprint appuyé), atterrissage, brasses ; porte qui grince quand on franchit le seuil d'un bâtiment ; fouille d'un meuble ; manger ; boire ; coups de marteau pour les barricades et les abris, scie pour les torches, hache pour le bâton, froissements pour la corde et les couchages.
- **Dans un bâtiment** : les bruits du dehors sont étouffés (filtre passe-bas) et pas, portes et outils résonnent (réverbération).
- **Musique lointaine** (demande de Thierry, 2026-12-10) : une pièce à la fois, très discrète (bus à part, sans aigus), après de **longs silences** irréguliers (2 à 5 minutes, plus courts en danger), avec fondus lents. Choix selon le contexte : danger (rôdeur proche) ou santé basse → cordes tendues ; feu allumé à moins de 12 m → flûte apaisée ; neige ou ressenti sous 0 °C → ambiance glacée ; nuit → cordes sombres ; pluie ou crépuscule → piano calme ; jour → piano ouvert. Un danger qui arrive coupe la pièce en cours.
- **Réglages** : menu Échap › **Sons** (5 curseurs : général, ambiances, pas, actions, musique), gardés dans `user://sons.cfg` ; commande `son`.
- **Fichiers absents** : un son sans fichier reste muet sans rien casser (`son manquants`). Pour remplacer un son : garder le nom, ou relancer `python3 outils/importer_sons.py <nom>` après avoir changé son numéro Freesound dans la liste `SONS`.

### Habits visibles et torche qu'on éteint (1.73.0)
- **Le personnage de base est en sous-vêtements** (slip gris, peau nue). Chaque habit porté se voit dans l'aperçu du sac **et** à la 3e personne : haut peint (pull, veste, manteau : le plus extérieur), pantalon et chaussures peints, et maintenant **bonnet** (avec pompon), **gants** et **jupe du manteau** (ciré, manteau, cape) posés sur le squelette (`joueur/accessoires.gd`, formes simples).
- **Torche** : **L** (ou le sac, ou la case « En main ») l'éteint et la rallume. Éteinte, elle se range dans le sac en « torche entamée » avec sa durée restante ; rien ne se consume éteinte. Une averse ou l'eau l'éteignent de même (elle n'est plus perdue).

### Glisser-déposer dans le sac (1.70.0)
Dans la fenêtre I, **glisse un habit de la grille vers sa case sur le personnage** pour le porter, et **un habit porté vers la grille** pour le retirer. Une **torche** glissée sur la case « En main » (en haut à droite du personnage) s'allume ; la torche allumée glissée vers la grille s'éteint. Le clic sur la case et les boutons marchent toujours.

### Fabriquer prend du temps (1.69.0)
Fabriquer n'est plus instantané : le personnage **s'accroupit et travaille** (animation d'ouvrage, la vue passe derrière lui), une **barre de progression** se remplit (bâton 8 s, torche 10 s, corde 12 s, sac de couchage 25 s, paillasse 30 s, abri 60 s, temps réel). **Un pas, un saut, Ctrl ou Échap interrompt** sans rien perdre : les matériaux ne sont pris qu'à la fin. Nager, voler ou dormir interrompent aussi ; une fenêtre ouverte met le travail en pause. Commandes : `travail` (avancement), `travail stop`, `fabriquer <recette> vite` (essai sans attendre).

### Danger la nuit : les rôdeurs (1.71.0)
Quand le soleil est couché, des **silhouettes sombres aux yeux pâles** (les « rôdeurs ») apparaissent à 30-70 m, rôdent en dérivant vers toi, te repèrent (portée 26 m ; moitié en **discrétion**, une fois et demie au **sprint**, très peu quand tu es sous un toit) puis te poursuivent à 3,6 m/s : un sprint les distance. Au contact : un coup toutes les 1,8 s (5 % de santé), qui te réveille ; la santé ne remonte pas 30 s après un coup ; mort possible (« sous les coups d'une créature de la nuit »). Jusqu'à 4 à la fois, **moins les nuits de pleine lune**, **rares près d'un camp entretenu** (150 m, usure < 50 %), **plus nombreux loin de tout camp** (600 m). **Un feu allumé les repousse** (15 m) ; **une torche** en effraie trois sur quatre (6,5 m) ; ils ne passent pas les murs. À l'aube ils s'éloignent et disparaissent. Rien n'est sauvegardé. Menace changeable dans la table `TYPES`. Commandes : `rodeurs`, `rodeurs non|oui`, `rodeurs <n>` (en fait venir n), `rodeurs nuit <0-1|auto>`, `rodeurs oublier`.

### Se barricader (1.72.0)
Onglet **Fabriquer** : « Barricade de planches » (6 branches + 2 cordes, 40 s). Elle se **cale sur la porte du bâtiment la plus proche** (à moins de 3 m, depuis dedans ou dehors, en te mettant à plus de 1 m) ; sinon elle se pose **devant toi, en travers de ton regard** (1,8 × 2,1 m) : à toi de l'aligner sur une fenêtre ou une brèche de ruine. Ni toi ni les créatures ne passent. Les rôdeurs coincés contre elle l'**abîment** (150 points pour les planches, 400 pour la tôle ; elle s'assombrit et finit par céder). Les planches pourrissent en 10 jours, la tôle rouille en 40. **E** près d'un panneau abîmé : le renforcer (1 branche, +45 points) ; **E** sur un panneau intact : le défaire (+3 branches, pour ne jamais rester enfermé) ; **Maj + E** : le défaire même abîmé. La porte reste un trou (pas encore de porte à battants). La tôle n'a pas de recette (pas encore d'objet « tôle ») : essai par la console. Commandes : `barricade`, `barricade poser <planches|tole>`, `barricade casser <pv>`, `barricade oublier`.

### Sac à la Skyrim / Wurm (1.68.0)
La fenêtre **I** change de forme. À gauche, **ton personnage en 3D** (même modèle que dans le monde, on le tourne en glissant la souris) avec ses 7 emplacements d'habits autour : un clic sur une case retire l'habit, l'isolation est dessous. À droite, une **grille de cases** avec **un dessin par objet** (formes simples dessinées en code, `interface/icones.gd`, couleurs dans la charte) et le nombre en bas à droite ; la gourde est la première case. Un clic sur une case montre son nom, ce qu'elle fait et ses boutons (Manger, Boire, Porter, Cuire, Allumer, Poser). Sous la grille : « Faire un feu » et la torche allumée. L'onglet **Fabriquer** garde les recettes, avec leur icône. I ou Échap ferment comme avant.

### Textures des plantes (1.67.0)
Les arbres avaient déjà leur écorce et leur feuillage (1.63.0, jusqu'à 70 m). Maintenant l'**herbe, les fougères, les ronces, la vigne, les roseaux et les haies** ont aussi une texture de feuillage (veinures, taches) **jusqu'à 16 m** (fondue dès 8 m ; profil `textures_herbe`). Même texture que les arbres, une seule lecture par pixel et seulement de près : coût maîtrisé. La commande `textures non` / `oui` coupe aussi celles-ci ; à comparer avec `saccades` sur ton portable.

### Le camp se dégrade, on l'entretient (1.65.0, camps de base et nomadisme, étape 2)
Deuxième ressort : **le lieu s'use**. Chaque camp (lieu où tu as dormi) a une usure de 0 % (remis à neuf) à 100 % (il ne protège plus), en temps réel, même jeu fermé. Par temps doux (15 °C et plus) un abri de fortune tient environ 8 jours ; par grand froid (−10 °C) ou sous la pluie forte, 1 à 2 jours ; un bâtiment s'use 2,5 fois moins vite qu'un abri de branchages. Un camp loin de toi (plus de 5 km, météo inconnue) s'use à un rythme moyen (0,1 par jour). Effet : sous le toit du camp (à moins de 40 m), un camp neuf donne **+4 °C ressentis** (douillet), un camp à 50 % rien, un camp usé **−4 °C** (courant d'air) : `ressenti` montre « camp ». **E** sous le toit, près du centre du camp, l'entretient : 2 branches de bois mort pour −50 % d'usure (indice « E : entretenir le camp », seulement si tu as les 2 branches et que l'usure dépasse 20 %). Des messages te préviennent à 50 % et 80 %. Le bois mort proche s'épuisant (étape 1), l'entretien coûte de plus en plus : rester a un prix.

### Camps et terrain qui s'épuise (1.64.0, camps de base et nomadisme, étape 1)
Idée de Thierry : un dilemme permanent entre rester dans un camp devenu sûr et douillet, ou repartir plus loin. Premier ressort : **rester coûte de plus en plus**. Chaque fois qu'on ramasse du bois mort, cueille des fruits ou fouille un meuble, on pèse sur la case de terrain autour (400 m, les 8 voisines comptent pour moitié). Plus la pression monte, moins on trouve : le bois et les fruits donnent de moins en moins (3 branches, puis 2, puis 1, puis « il n'y a plus de bois mort par ici, il faut aller plus loin »), et un meuble fouillé met jusqu'à 6 fois plus longtemps à se remplir (3 jours normalement). La pression retombe en temps réel, même jeu fermé (bois 3 par jour, fruits 4, meubles 1) : s'éloigner d'un kilomètre redonne du neuf, revenir plus tard aussi. Un **camp** est un lieu où on a dormi (E sous un toit) : il garde le nombre de nuits et la date (`camp`). Pas de gibier encore (pas de faune dans le jeu). `jeu/camps.gd`, sauvegarde `[monde] camps`.

### Textures de près sur les bâtiments (1.62.0)
Demande de Thierry : plus de couleurs unies de près. Quatre textures de détail 512 × 512 (plâtre, façade en crépi, tuiles, plancher en lames), rangées dans UNE texture à couches compressée (BC1, ≈ 700 Ko de mémoire graphique), multipliées sur la couleur de chaque face : la charte et les styles de bâtiments gardent la teinte. Murs de dehors : crépi ; toits en pente : tuiles, rangées dans le sens de la pente ; toits plats : crépi ; dedans : plâtre aux murs et plafonds, plancher en lames. Seulement à moins de 45 m (profil « textures »), fondue dès 25 m, aucune lecture de texture au-delà : couleur unie comme avant. Les ruines gardent leur aspect dessiné (1.60.0). Deux matières partagées (dehors, dedans) pour tous les bâtiments. Commande `textures non` / `oui` / `distance <m>` pour comparer avec `saccades`. **(1.62.1) Les textures sont de vraies photos CC0 d'ambientCG**, passées par `outils/importer_textures.py` (512 × 512, niveaux de gris centrés sur 67 %) : plâtre = PaintedPlaster017, façade = Plaster007, tuiles = roof_09 de Poly Haven (tuiles canal, CC0), ardoise = RoofingTiles003, plancher = WoodFloor043 (1K, cartes de couleur). Pour en changer : télécharger une autre carte CC0 et relancer le script (voir son en-tête). `outils/fabriquer_textures.py` reste comme secours.

### Suie au plafond (1.61.0)
Demande de Thierry : un feu allumé dans une pièce noircit le plafond juste au-dessus (et un peu le haut des murs). Un détecteur cherche un plafond à moins de 6 m au-dessus du feu ; le noir monte en temps de jeu (plein au bout de 2 h de feu) et ne part plus, même feu éteint, même après avoir quitté le jeu (sauvegarde [monde] suie, 64 traces, les plus anciennes s'effacent). Un feu en plein air ne noircit rien. Coût : aucun objet de plus ; le shader des bâtiments lit au plus 8 traces proches du personnage. Les intérieurs utilisent désormais la même matière que les murs de dehors.

### Ruines qui font vraiment ruines (1.60.0)
Ta remarque : les ruines faisaient « bâtiment pas fini ».
- **Murs des ruines** : l'enduit s'écaille par plaques et laisse voir les moellons et leurs joints, coulures sombres d'humidité, traces de suie d'un vieil incendie, mousse, grappes de lierre. Toit sali et moussu. Dedans aussi (murs, plafond, plancher). Les bords des brèches et le dessus des murs sont en pierre nue.
- **Brèches irrégulières** : 3 ou 4 marches de cassure de hauteurs et de largeurs inégales, décentrées (au lieu de 2 marches régulières).
- **Poutres brisées** qui dépassent au bord des trous du toit, penchées ; **éboulis** au pied de chaque brèche, dehors ; dedans, des tas de gravats bosselés avec des pierres éboulées autour et des planches tombées.
- Tout est dessiné par la carte graphique d'après la position (aucune image à charger) et seulement sur les ruines : les bâtiments intacts ne changent pas. Les brèches et bandes de toit restent numérotées pour la réparation future.

### Ruines (1.59.0, bâtiments remarquables et ruines, étape 2 sur 2)
- **Pluie et neige plus belles (1.81.0)** : les gouttes sont de fins traits à la queue qui s'efface, tournés vers où elles vont (le vent les penche), de longueurs et d'opacités variées, et plus pâles la nuit ; les flocons sont des disques doux au cœur blanc qui scintillent, de tailles variées. Chaque goutte qui tombe sur le sol, un toit ou l'eau fait un petit **anneau** qui s'élargit (jusqu'à 11 m autour de toi, seulement par temps de pluie). **Sur l'écran** (comme une caméra) : dehors, à la 1re personne, des gouttes se posent sur l'objectif, grossissent, certaines coulent en laissant une traînée, avec un léger flou sur les bords (buée) ; sous la neige ce sont des flocons blancs qui se posent puis fondent en gouttes. Tout s'arrête dans un bâtiment, sous un toit, sous l'eau, en vue 3e personne : l'objectif sèche alors en une douzaine de secondes, les gouttes rétrécissent une à une ; dehors après la pluie, une quarantaine de secondes. `gouttes non` coupe l'effet d'écran, `gouttes impacts non` les anneaux (réglages gardés). Pas de son : le jeu n'a pas encore de son.
- **Certains bâtiments sont en ruine** : des brèches dans les murs (le haut du mur s'est effondré en escalier, étroit en bas, large en haut, jamais à moins de 0,8 m du plancher ni à côté de la porte d'entrée), des bandes de toit de 3 m manquantes (le ciel se voit d'en dessous, la pluie entre, on n'y est plus à l'abri pour dormir), des murs salis et verdis, plus de vitres (cassées), des tas de gravats par terre sous les trous du toit (bâtiments de plain-pied). Le pignon d'un mur éventré est tombé avec lui ; un château en ruine perd ses créneaux au-dessus des brèches. Au-delà de 90 %, il ne reste que les murs (plus de toit du tout).
- **Qui est en ruine** (toujours le même pour un même bâtiment) : selon son époque (1.56.0 : post-apo souvent, médiéval parfois, château médiéval souvent, réel rarement) et le **quartier** (cases d'environ 450 m) : environ 4 bâtiments sur 10 dans un quartier dévasté (12 % des quartiers), 2 sur 10 dans un quartier abîmé (23 %), moins d'1 sur 10 ailleurs.
- **Réparer plus tard** (ton idée façon 7 Days to Die, pas encore codée) : chaque brèche (« m0 », « m1 »…) et chaque bande de toit (« t0 »…) est numérotée et décrite (mur, rectangles du trou ; bande en travers du bâtiment) : il suffira de garder la liste des parties réparées et de les dessiner en planches ou en tôle.
- Console : `ruines` (bâtiments en ruine autour de toi, état du quartier).

### Église, château, école, mairie (1.58.0, bâtiments remarquables et ruines, étape 1 sur 2)
- **Église** (lieu de culte OSM) : une nef dans la longueur et un chœur au bout opposé à la porte, séparés par un mur percé d'un grand arc ; des rangées de bancs de part et d'autre d'une allée centrale, tournés vers le chœur ; un autel de pierre au fond du chœur. Dehors : toujours un toit à deux pans, et un **clocher carré** au bout de la nef côté porte, avec des baies sombres en haut et une flèche d'ardoise (de 9 à 24 m au-dessus du toit selon l'église) : on le voit de loin. Une petite chapelle (moins de 11 m) reste un seul volume, sans clocher si elle est trop étroite.
- **Château** (château, fort, palais, manoir OSM) : grandes salles découpées selon la forme (grande salle avec sa grande table et cuisine en bas, salles et chambres aux étages). Dehors : **tours rondes aux angles** (jusqu'à 4, toits pointus en poivrière) et **créneaux** sur tout le haut des murs, toit en terrasse derrière.
- **École** : classes le long du couloir, chacune avec un tableau noir sur un mur sans porte (une cloison plutôt que la façade), le bureau du maître et des pupitres en rangées avec des allées ; cantine au rez-de-chaussée (tables en rangées), sanitaires.
- **Mairie** (nouveau type, auparavant « bureaux ») : bureaux et salle du conseil avec sa grande table ; un petit **clocheton** au milieu du toit.
- Le mobilier fixe (bancs, autel, pupitres, tables) a une collision ; les rangées gardent toujours des allées d'au moins 0,8 m et rien n'est posé devant une porte ou un escalier. Les meubles à fouiller (1.56.0) évitent ce mobilier ; nouveaux contenus : chœur (cierges, linge), grande salle (bois, pain, miel), cantine (conserves, biscuits, eau), sanitaires (chiffons), salle du conseil.
- Console : `batiments` compte aussi les mairies ; `interieurs` nomme les nouvelles pièces (nef, chœur, grande salle, classe, cantine, sanitaires, salle du conseil).

### Fabriquer : bâton, corde, torche, abri (1.57.0, survie, étape 2 sur 2)
- **Dans le sac (I), en bas : « Fabriquer »**. Une ligne par recette, avec ce qu'il faut ; le bouton est grisé et la ligne dit ce qui manque tant que tu n'as pas tout.
- **Bâton de marche** (1 branche) : tant qu'il est dans le sac, la marche et la course fatiguent 15 % moins.
- **Corde tressée** (3 chiffons, trouvés dans les maisons).
- **Torche** (1 bâton + 1 chiffon) : « Allumer » dans le sac. Tu la tiens à droite, elle éclaire autour de toi pendant 45 min (temps réel). Elle s'éteint dans l'eau, sous une averse à découvert, ou avec « Éteindre » dans le sac (elle est alors perdue).
- **Abri de fortune** (8 branches + 2 cordes) : « Construire » le pose devant toi, ouvert vers toi : deux poteaux, une perche, un toit de branchages en pente jusqu'au sol. Debout sous l'avant (ou accroupi, C, plus au fond), tu es à l'abri : la pluie ne te mouille plus, E pour dormir, il compte comme refuge, et un feu dessous ne s'éteint pas sous l'averse. Il tient 14 jours puis tombe. Refusé sur une forte pente.

### Fouiller les maisons (1.56.0, survie, étape 1 sur 2)
- **Dans chaque bâtiment visitable**, chaque pièce a un ou deux meubles dans un coin (formes simples) : buffet, commode, armoire, étagère, casier, panier, coffre, caisse. Un petit paquet posé dessus (ou au pied d'un meuble haut) montre qu'il reste quelque chose dedans ; sa couleur dit quoi : écru = à manger ou à boire, prune = un habit, brun = du bois, gris = chiffons.
- **E : fouiller** prend tout le contenu (s'il y a la place dans le sac). Cuisine : conserves, biscuits, pain dur, miel, fruits secs, bouteilles d'eau. Chambre et placard : pull, bonnet, gants, manteau ou cape de laine, ciré, chaussures. Séjour et grandes salles : bois de chauffage (branches pour le feu). Salle de bains, WC, chambres d'hôtel ou d'hôpital : chiffons (pour la fabrication, prochaine étape). Bureaux, classes, réserves des grandes surfaces, hangars : un peu de tout.
- **Époque du bâtiment** (au hasard fixe) : 50 % réel, 25 % post-apo (caisses rouillées, conserves), 25 % médiéval (coffres, pain, miel, capes) ; châteaux et lieux de culte surtout médiévaux, grandes surfaces et hangars surtout post-apo. Un meuble sur trois environ est déjà vide : le monde a été fouillé avant toi.
- **Un meuble vidé n'est ravitaillé que si tu quittes le coin pendant 4 jours** (à plus de 80 m, en temps réel, même jeu fermé), comme si un autre survivant était repassé ; ce qu'on y trouve change. Le jeu ne dit jamais quand : un meuble vidé affiche seulement « X est vide » (1.67.0).
- **Nouveaux objets** dans le sac : la bouteille d'eau se boit (bouton « Boire », soif −30 %), le manteau et la cape de laine se portent (« Par-dessus »).
- Console : `fouilles` (meubles proches et leur contenu), `fouilles oublier`.

### Humidité, la pluie éteint le feu (1.55.0, vêtements-froid-humidité, étape 3 sur 3)
- **Jauge « Mouillé »** (bleue, ambre quand tu es trempé), sous les autres. Elle monte sous la pluie quand tu es dehors : une pluie de 4 mm/h te trempe en une heure sans protection ; la veste de toile protège à 20 %, le ciré à 90 % (il passe toujours un peu d'eau). La neige mouille moins (40 %). Dans l'eau, tu es trempé d'un coup.
- **Séchage** : à l'air quand il ne pleut plus (environ 8 h, plus vite s'il fait chaud, venté ou au soleil), une fois et demie plus vite sous un toit, en une petite heure près d'un feu. Un feu tout près sèche même sous la pluie.
- **Effet** : trempé, tes habits isolent 60 % de moins et l'eau qui s'évapore te refroidit de 3 °C : la jauge du froid monte bien plus vite. `ressenti` montre la part de la mouille.
- **La pluie et le feu** : un feu à découvert brûle plus vite sous la pluie (deux fois plus vite à 1,5 mm/h) et une averse (4 mm/h ou plus) l'éteint en quelques minutes (« La pluie a éteint le feu. »). Un feu sous un toit ne craint rien. Seuls les feux à moins de 2 km de toi comptent (la météo est celle de ton lieu).

### Vêtements (1.54.0, vêtements-froid-humidité, étape 2 sur 3)
- Les habits sont des objets. Ceux que tu portes sont « sur toi » (ils ne prennent pas de place dans le sac) ; les autres sont dans le sac.
- Fenêtre du sac (I) : en tête, « Sur toi » avec l'isolation totale et la protection contre la pluie, et un bouton « Retirer » par habit (rangé dans le sac). Dans la liste du sac, chaque habit a un bouton « Porter » (celui qui était au même endroit retourne dans le sac). La liste défile si elle est longue.
- Sept emplacements : tête, sous la veste, veste, par-dessus, mains, jambes, pieds. Au départ tu portes veste, pantalon et chaussures de toile (0,9 clo avec les dessous : supportable jusqu'à 13 °C au repos), et ton sac contient un pull de laine (0,5), un ciré (0,15, protège de la pluie à 90 %), un bonnet (0,15) et des gants (0,15). Tout mis : 1,85 clo, supportable jusqu'à 3,5 °C au repos, vers 0 °C en marchant.
- Sur le personnage (vue F) se voient le haut (ciré jaune, sinon veste, sinon pull), le pantalon et les chaussures ; le bonnet et les gants pas encore.
- Une ancienne sauvegarde reçoit une fois les habits du départ.

### Froid, santé et mort (1.53.0, vêtements-froid-humidité, étape 1 sur 3)
- **Température ressentie** : d'après la vraie météo du lieu (air, vent qui refroidit sous 10 °C, soleil franc qui réchauffe), affichée dans la 2e ligne du bas (« ressenti 4 °C »). À l'abri sous un toit, plus de vent ni de soleil. Près d'un feu allumé : jusqu'à +20 °C à 1,5 m, plus rien à 5 m. Dans l'eau, on perd sa chaleur bien plus vite.
- **Jauge du froid** : elle monte quand le ressenti est sous ce que tes habits supportent (veste, pantalon, chaussures : jusqu'à 13 °C au repos), d'autant plus vite qu'il fait froid. Marcher réchauffe (+3 °C), courir plus (+7), sprinter (+10), dormir refroidit (−2). Elle redescend dès qu'on a assez chaud, vite près d'un feu (vide en une vingtaine de minutes). Grelotter (75 %) : plus de sprint, faim et fatigue 1,5 fois plus vite ; transi (90 %) : marche seule. Trop chaud (été, plein soleil, en courant) : la soif vient plus vite.
- **Santé** (choix de Thierry : santé et mort, pour toutes les jauges) : barre verte au-dessus des jauges. Elle baisse quand une jauge est à bout (90 %) : toute la santé part en 2 h de froid, 6 h de soif, 12 h de faim ou de fatigue (elles s'additionnent). Elle remonte toute seule en 12 h (6 h en dormant) quand aucune jauge n'est forte. Messages à 50 % et 25 %.
- **Mort** : tu reviens au dernier refuge (dernier endroit où tu étais à l'abri sous un toit ou près d'un feu allumé ; la base au tout début), la santé à moitié, les jauges à bout ramenées à 55 %. Ton sac (et la gourde) reste là où tu es mort (choix de Thierry), avec un repère « Mon sac » visible de loin ; E tout près le reprend. Les habits portés restent sur toi.
- Comme les autres jauges, rien ne bouge quand le jeu est fermé.

### Plus jamais sous la carte après une téléportation (1.52.1)
Retour de Thierry : téléporté en Laponie (`tp 66,5 25,7`), il s'est retrouvé sous le sol.
- **Cause** : quand le relief réel met plus de 15 s à arriver, le sol est d'abord construit avec le relief de secours (moins précis) et tu es posé dessus. Quand le vrai relief arrive, le sol est refait : en Laponie il était 6 m plus haut, et tu te retrouvais dessous, à tomber sans fin. À Chamonix c'était l'inverse : le secours était 2 km trop haut, d'où une chute de 2 km.
- **Correction** : quand le sol est refait sous toi, tu restes posé dessus (remonté s'il a monté, descendu s'il a baissé). Filet de sécurité en plus : tombé à plus de 20 m sous le sol pour une raison quelconque, tu es remis dessus avec le message « Tombé sous le sol : remis dessus ».
- **Saccade « Bâtiments »** (ta mesure : 33 ms, dont 27 ms pour un seul bâtiment) : la construction des murs, fenêtres et toits d'un carreau se fait maintenant entièrement dans un fil, plus sur l'image du jeu.

### Styles des bâtiments par région du monde (1.52.0, saisons et biomes, étape 5 sur 5)
- **Quoi** : les bâtiments ne sont plus tous gris à toit plat. Chaque région du monde a ses couleurs de murs et de toits, et la plupart des maisons ont un toit en pente : deux pans avec pignons, ou quatre pans. Le toit suit la forme réelle du bâtiment (coupé par son contour) ; les maisons collées à leurs voisines ont le faîte parallèle à la rue. Hangars, grandes surfaces, grands immeubles et formes trop découpées gardent un toit plat. Lieux de culte : toit plus raide.
- **13 styles** : Bretagne (granit et chaux, ardoise), nord de la France (crépi, brique, tuiles plates brunes, un peu d'ardoise), Sud-Ouest et Midi (enduit ocre et pierre blonde, tuiles canal, pente douce : Canéjan), Europe du Nord et de l'Ouest (brique, tuiles rouges), méditerranéen (blanc et ocre, tuiles canal, moitié de terrasses), pays froids (bois rouge de Falun, jaune, blanc ; tôle sombre), nord-américain (bardage clair, bardeaux), latino-américain, tropical (pastels, tôle), désert (terre crue, toit-terrasse), steppe, Asie de l'Est (tuiles grises, quatre pans), Australie et Pacifique (brique, tôle).
- **Choix** : d'après le pays (contour grossier de la France), la grande région et le climat réel du lieu (commande `climat`). Un même carreau de 256 m garde un seul style.
- **Pour voir** : `style`. Pas encore : neige sur les toits, cheminées, débords de toit, matériaux (greybox).

### Cultures des champs par région du monde (1.51.0, saisons et biomes, étape 4 sur 5)
Choix de Thierry pour « culture mondiale réelle » : les deux (cultures agricoles, puis styles des bâtiments).
- **Quoi** : les champs OSM portent maintenant des cultures, par parcelles d'environ 110 m : blé, maïs, colza, tournesol, riz, canne à sucre, sorgho, coton, soja. Une parcelle sur cinq est retournée aux herbes folles (monde vidé).
- **Où** (parts vraisemblables, pas de carte réelle) : Sud-Ouest de la France surtout maïs et blé ; Beauce et Europe de l'Ouest blé, colza, maïs ; Méditerranée blé et tournesol ; Ukraine et Russie blé et tournesol ; Corn Belt maïs et soja ; Asie riz ; tropiques riz, canne, maïs ; Sahel maïs, sorgho, coton ; Australie blé ; rien en toundra.
- **Quand** : personne ne récolte, les cultures se ressèment seules. Le blé lève à l'automne (vert ras l'hiver), monte au printemps, dore en juillet, sèche sur pied puis se couche ; le maïs monte de mai à juillet en rangs et sèche à l'automne ; le colza fleurit jaune en avril ; le tournesol en juillet ; le coton porte ses capsules blanches en septembre-octobre ; le riz des tropiques fait trois cycles par an, décalés d'une parcelle à l'autre. Hémisphère sud : six mois de décalage.
- **Pour voir** : `cultures` dans un champ. Formes greybox : touffes de tiges (céréales), hautes tiges à feuilles (maïs, tournesol, sorgho, canne), buissons (colza, soja, coton), points de couleur pour les fleurs.

### Neige qui tient au sol (1.50.0, saisons et biomes, étape 3 sur 5)
- **D'après le climat** : neiges éternelles au-dessus d'une altitude qui dépend de la latitude (≈ 3 000 m dans les Alpes), et l'hiver la neige descend : en décembre, au-dessus de ≈ 1 000 m vers Canéjan et dans les Alpes, jusqu'en plaine en Russie ou en Laponie (de fin octobre à avril selon le climat). Rien sous les tropiques ni au désert, sauf les très hauts sommets.
- **D'après la météo réelle** : la neige tombée ces dernières heures s'entasse (sol tout blanc dès 3 cm, partout autour de toi) et fond quand il fait plus de 0 °C.
- **Où** : sol proche et horizon (les pentes raides restent sombres : les sommets se dessinent), dessus des arbres et des rochers, herbe enfouie et poudrée.
- **Pour voir** : `neige`, `neige 10` (essai), `neige reel` ; `saison janvier` en montagne. Les toits des bâtiments ne blanchissent pas encore.

### Moins de saccades (1.49.2)
D'après ta mesure `saccades` (pires images 337, 101, 79 ms ; Bâtiments 74 ms, Intérieurs 38, Rivières 35, Feux 32) :
- **Bâtiments** : les murs proches étaient donnés au moteur physique en un seul bloc (jusqu'à 40 ms dans le conteneur). Ils le sont maintenant par morceaux, un par image, le carreau le plus proche d'abord. Le maillage des carreaux est préparé dans un fil.
- **Premier feu** : l'allumer gelait l'image (Godot préparait les shaders de l'ombre de sa lumière). Un feu d'essai est montré derrière l'écran d'attente : tout est prêt avant que tu joues.
- **Intérieurs, relief proche, rivières** : les intérieurs et le maillage du relief sont préparés dans des fils, les rivières gardées sur le disque sont relues dans un fil.
- **`saccades`** dit maintenant quelle étape d'un système a été lente (ex. « Batiments collision 5 ms ») ; l'image d'une téléportation n'est plus comptée comme une saccade.

### Biomes d'après le climat réel (1.49.0, saisons et biomes, étape 2 sur 4)
Demande de Thierry : brancher les biomes sur le climat réel. La carte mondiale des climats (Köppen-Geiger, 3 km, `donnees/climat.bin`) choisit la végétation de chaque lieu.
- **Arbres** : part de conifères (taïga presque que des sapins, tropiques presque aucun), palmiers (tropiques, oasis, un peu sur la côte méditerranéenne), densité (steppes et déserts très clairsemés, toundra quasi nue, forêts tropicales plus serrées), limite des arbres en altitude selon la latitude (sapins en approchant, plus rien au-dessus : environ 2 100 m dans les Alpes, 400 m en Laponie). Feuillage vert profond sous les tropiques, vert-gris en Méditerranée. Pas de pommiers sauvages sous les tropiques ni au désert.
- **Calendrier** : printemps plus tardif et automne plus précoce vers le nord (Moscou : 3 semaines, Laponie : 5 semaines) ; feuillus toujours verts en Méditerranée et sous les tropiques ; herbe jaune de juin à octobre en Méditerranée, saison sèche de novembre à avril sous les tropiques à saison sèche, herbe sèche toute l'année au désert.
- **Sous-bois** : tempéré (fougères, ronces), boréal (herbes, peu de ronces), méditerranéen (maquis : buissons, pas de fougères), tropical (fougères partout), aride (touffes sèches). Herbe clairsemée au désert, en steppe et en toundra.
- **Pour voir** : `climat` (ici), puis `tp` ailleurs : `tp 43,3 5,4` (Marseille), `tp 66,5 25,7` (Rovaniemi), `tp -3,1 -60` (Manaus), `tp 24,7 46,7` (Riyad). `saison <mois>` marche avec le climat du lieu.
- **Plus tard** (choix de Thierry « les deux ») : cultures agricoles réelles par région à l'étape cultures, puis styles des bâtiments par région dans une étape à part.

### Adresse et numéros des maisons (1.48.0)
La ligne du bas commence par l'adresse la plus proche : « 16, rue Victor-Hugo » devant une maison numérotée, sinon le nom de la rue où tu es (à moins de 40 m). À côté de la porte de chaque bâtiment numéroté dans OpenStreetMap, une plaque bleue à chiffres blancs, comme en France (jusqu'à 60 m autour de toi).
Tout vient des tuiles OpenStreetMap déjà gardées pour le sol et les bâtiments : rien de plus à télécharger, et ça marche hors ligne dans une zone déjà visitée. Là où OSM n'a pas de numéros (beaucoup de villages), seule la rue s'affiche.

### Saisons des feuillus et de l'herbe (1.46.0, saisons et biomes, étape 1 sur 4)
Demande de Thierry : « les saisons me manquent cruellement ». Calendrier d'un climat tempéré (Canéjan) ; hémisphère sud : six mois de décalage. Le calendrier suivra le climat réel à l'étape des biomes.
- **Feuillus** (y compris saules, aulnes, fruitiers, rejets) : bourgeons début avril, jeunes feuilles vert tendre jusqu'à mi-mai, vert l'été, jaune d'or ou roux selon l'arbre fin septembre à fin octobre, chute jusqu'à début décembre, puis ramure nue (taches gris-brun) tout l'hiver. Chaque arbre a jusqu'à 20 jours d'avance ou de retard. Conifères : toujours verts.
- **Herbe** : vert vif au printemps, jaunie par plaques en juillet-août, reverdit à l'automne, vert éteint l'hiver. **Fougères** : vertes de mai à septembre, rousses le reste de l'année.
- **De loin** : les forêts sur le sol (au-delà des arbres dessinés) tirent vers le roux en automne et le brun gris l'hiver, les prés suivent l'herbe.
- **Pour voir** : `saison` (état ici), `saison octobre`, `saison avril`, `saison 300` (jour de l'année), `saison reel`. Rien n'est replanté : la couleur change d'un coup.
- **Étapes suivantes** : (2) biomes d'après le climat réel (`donnees/climat.bin`) ; (3) neige qui tient au sol ; (4) cultures des champs selon la saison.

### Repères personnels (1.44.0)
Pour laisser une trace là où tu es passé en vrai. B ouvre une petite fenêtre : tu tapes un nom (« Mon hôtel », « Le théâtre »), Entrée, et un piquet à fanion ambre se plante juste devant toi. Au-dessus, son nom et sa distance restent lisibles à travers les murs et le relief jusqu'à 5 km : de quoi retrouver l'hôtel depuis le théâtre.
Près d'un repère (15 m), B le modifie : nouveau nom, ou « Effacer ce repère ». Sur la carte (`carte`), chaque repère est un point ambre avec son nom ; un clic dessus puis Entrée t'y emmène. La console liste tout (`reperes` : numéro, nom, date de pose, distance) et `reperes aller hotel` t'y téléporte (nom sans accents ni majuscules, ou numéro).
Les repères sont gardés à part dans `user://reperes.cfg`, écrits dès que tu en poses un : `sauvegarde oublier` ne les efface pas.

### Foyers éteints : cendres, et on les rallume (1.48.2)
Demande de Thierry : un feu éteint laisse un foyer, avec le sol noirci, les bûches carbonisées et un tas de cendres grises qui se tasse peu à peu. Le foyer reste trois jours réels, puis disparaît. Près d'un foyer éteint, E le rallume avec 2 branches (40 min de feu). Les foyers sont gardés dans la sauvegarde.

### La lumière du feu s'arrête aux murs (1.48.1)
Retour de Thierry : le feu éclairait le sol de l'autre côté d'un mur. Cause : sa lumière n'avait pas d'ombre. Elle en a maintenant une, calculée en cube : le mode moins cher, en deux demi-sphères, laissait encore passer la lumière sous les grands murs plats. Pour ménager la carte graphique, l'ombre d'un feu s'arrête à 36 m du joueur et sa lumière s'efface vers 60 m.

### Objectifs « Survivre une nuit » (1.47.0, jalon J3, étape 7, fin du jalon)
En haut à gauche, une courte liste : manger, boire, ramasser du bois mort, allumer un feu, cuire, dormir à l'abri. Chaque ligne se coche (✓ ambre) quand tu le fais pour la première fois. J montre ou cache la liste. Quand tout est coché : « Tu sais survivre une nuit » et la liste se replie. Gardée dans la sauvegarde.

### Dormir à l'abri (1.45.0, jalon J3, étape 6)
Choix de Thierry : on dort en quittant le jeu, l'heure reste l'heure réelle.
Sous un toit (dans un bâtiment), l'écran propose « E : te coucher pour dormir ». Le personnage s'assoit, l'écran s'assombrit. Pendant le sommeil, la fatigue s'en va en temps réel (8 h pour une nuit complète), la faim et la soif montent doucement (environ +10 % et +20 % par nuit).
Le plus simple : se coucher puis quitter le jeu (Échap → Quitter). Au retour, le jeu compte le temps réel passé, dit « Tu as dormi 7 h 20 » et le personnage est réveillé. Quitter sans être couché ne repose pas (le corps reste figé, comme avant).
Bouger (Z Q S D, Espace) ou E réveille.

### Pluie arrêtée par les toits (1.43.1, revue en 1.49.1 et 1.53.1)
La pluie et la neige tombent dans le monde autour de toi et s'arrêtent sur ce qui est au-dessus du sol : toits, auvents, couronnes des arbres. De l'intérieur d'un bâtiment, tu vois donc la pluie dehors par les fenêtres et les portes ; de l'extérieur, rien ne tombe dans la maison. (Une carte des hauteurs vue du ciel, 72 m autour de toi, de 40 m sous tes pieds à 120 m au-dessus, refaite tous les 4 m de marche et, depuis 1.53.1, dès que des bâtiments apparaissent autour de toi pendant qu'il pleut : avant, un bâtiment chargé pendant que tu ne bougeais pas (au lancement, après un voyage, au réveil) laissait passer la pluie jusqu'à ton premier pas.)

### Bois mort, feu, cuisson (1.43.0, jalon J3, étape 5)
Au pied d'un arbre mort ou mourant, l'écran affiche « E : ramasser du bois mort » : 3 branches. D'autres branches retombent un jour plus tard.
Dans le sac (I), avec 3 branches : « Faire un feu ». Le feu se pose devant toi (un cercle de pierres, des bûches, une flamme qui danse et une lumière orangée). Il brûle 20 min par branche en temps réel, même jeu fermé, 4 h au plus, et baisse dans ses 40 dernières minutes. Près du feu, E y ajoute une branche ; l'écran dit combien de temps il reste. Éteint, il laisse des cendres un jour.
Près d'un feu allumé, le sac propose « Cuire » sur les châtaignes (grillées : faim −12 % au lieu de −6 %) et les pommes (cuites : −10 % au lieu de −8 %).

### Boire, gourde (1.42.0, jalon J3, étape 4)
Au bord d'un lac ou d'une rivière (à moins de 2,4 m de l'eau, pas sur une berge haute), ou les pieds dedans, l'écran affiche « E : boire et remplir la gourde ». Chaque appui sur E calme 25 % de soif et remplit la gourde. Près de la mer, l'écran dit « Eau de mer : elle ne se boit pas ».
Tu pars avec une gourde vide de 4 gorgées. Dans le sac (I), la ligne « Gourde » a un bouton « Boire » : une gorgée = −12 % de soif. Le jeu refuse quand tu n'as plus soif (rien n'est perdu). La gourde est gardée dans la sauvegarde.
Si un fruit mûr est aussi à portée, E cueille d'abord.

### Cueillir, sac, manger (1.41.0, jalon J3, étape 3)
Près d'une ronce aux mûres mûres, d'un cep au raisin mûr ou d'un pommier, poirier, merisier ou châtaignier aux fruits mûrs, l'écran affiche « E : cueillir des pommes ». E met les fruits dans le sac : une ronce donne 2 poignées de mûres, une vigne 2 grappes, un pommier 4 pommes, un poirier 3 poires, un merisier 3 poignées de cerises, un châtaignier 3 poignées de châtaignes. Les fruits disparaissent de la plante et repoussent quelques jours plus tard en temps réel, même jeu fermé (ronce 2 j, vigne et merisier 4 j, pommier, poirier et châtaignier 6 j).
Le sac a 40 places. I ouvre sa fenêtre : une ligne par objet, un bouton « Manger » qui calme la faim (pomme −8 %, poignée de mûres −3 %…) et un peu la soif pour les fruits juteux. Quand tu n'as plus faim, le jeu refuse (rien n'est perdu). Le sac et les places cueillies sont gardés dans la sauvegarde.
Les fruits ne sont là qu'à leur vraie saison (rien en décembre dans l'hémisphère nord) : pour essayer, `temps -2200` ramène à début septembre.

### Faim, soif, fatigue (1.40.0, jalon J3, étape 2)
Trois jauges en bas à droite. Chaque barre se remplit quand le besoin monte : grise tant que ça va, ambre quand il devient fort, rouge quand tu es à bout.
- **Rythme** (temps du jeu pendant que tu joues) : en marchant, la soif se remplit en 6 h, la faim en 12 h, la fatigue en 16 h. À l'arrêt c'est 0,6 fois moins vite ; en courant ×1,3 ; en sprint ×2,5 ; à la nage ×2. En vol libre (essai), rien ne bouge.
- **Effets** : à 50 % un message (« Tu as soif. ») ; dès 75 % de soif ou de fatigue, plus de sprint ; dès 75 % de faim ou de soif, la fatigue vient 1,5 fois plus vite ; à 90 % (« à bout »), tu ne peux plus que marcher. Un message au centre de l'écran prévient à chaque seuil franchi.
- **Temps compté** : le temps qui passe en jouant, accéléré si tu changes la vitesse du temps (`vitesse 60`). Un saut d'heure (`temps +2`) ne compte pas, et rien ne bouge quand le jeu est fermé.
- **Sauvegarde** : les trois valeurs sont gardées (section `[corps]` de `sauvegarde.cfg`).
- Manger, boire et dormir arrivent aux étapes suivantes ; en attendant, `survie manger`, `survie boire`, `survie dormir` remettent une jauge à zéro. Santé et mort : 1.53.0.

### Personnage visible, vue à la 3e personne (1.39.0, jalon J3, étape 1)
Le personnage de l'ancien jeu revient : corps humain texturé de Quaternius (CC0), habillé (veste olive, pantalon sombre, chaussures de marche) et animé selon ce que tu fais : immobile, marche, course, sprint, accroupi (discrétion), saut, nage. En reculant, l'animation passe à l'envers.
- **1re personne** (au départ) : en baissant les yeux tu vois tes mains, ton torse et tes jambes. La tête est effacée pour la caméra seulement : ton ombre au sol garde sa tête.
- **3e personne** : touche **F** (comme Skyrim, modifiable dans Échap > Touches) ou commande `camera`. Caméra 3 m derrière et un peu à droite de la tête. Une boule de 20 cm est lancée de la tête vers sa place : la caméra s'arrête avant le premier obstacle (mur, plafond, cloison, tronc), donc elle reste dans la pièce quand tu es à l'intérieur ; elle avance d'un coup et recule en douceur. En pas de côté, le corps se tourne vers où il va.
- **Habits par emplacement** (veste, pantalon, chaussures) : chaque emplacement est une zone peinte sur le corps ; un emplacement vide montre la peau (commande `habits`). C'est la base des vêtements du jalon : plus tard chaque habit aura sa chaleur et sa résistance à la pluie, et le corps un état (faim, soif, fatigue, chaleur, humidité) géré par un système à part (`jeu/`).
- Première ouverture dans l'éditeur : Godot importe le modèle (quelques secondes) et crée des fichiers `.import` à côté ; ils ne sont pas dans le dépôt, c'est normal.

### Hauteurs inventées quand OSM ne les donne pas (1.38.1)
Ton doute était fondé : autour de Canéjan, sur 48 881 bâtiments OSM, seuls 24 ont une hauteur et 539 un nombre d'étages (environ 1 %). Les tuiles OpenMapTiles mettent alors 5 m, donc un seul niveau partout. Maintenant, quand la hauteur manque (5 m pile sans autre indication) :
- maison : à étage (6 à 7,2 m, deux niveaux) avec une chance qui dépend de l'emprise : 65 % sous 60 m², 50 % sous 100 m², 40 % sous 150 m², 30 % sous 250 m², 25 % jusqu'à 400 m² ; 20 % de plus si elle est collée à une voisine (maisons de ville). Sinon plain-pied (3,6 à 4,6 m) ;
- établissements reconnus : bureaux 9,5-10,5 m, hôtel 9,5-12,5, hôpital 12-13, école 6,5-7,5, château 10-12, hangar 6-9, grande surface 5-7, lieu de culte 10-15 ;
- grands bâtiments inconnus (plus de 400 m²) : 5 m comme avant.
Le tirage dépend du numéro OSM du bâtiment : il reste le même d'une partie à l'autre. Une maison de 250 à 400 m² tirée à étage devient un petit immeuble. Commande `batiments` : nombre de hauteurs inventées.

### Fenêtres selon la pièce (1.38.0)
- Chaque pièce a un usage : maison = séjour (la plus grande pièce du rez-de-chaussée), cuisine, WC ; à l'étage chambres et salle de bains (la plus petite) ; plain-pied : séjour, cuisine, chambres, salle de bains. Immeuble = logements, bureaux, chambres d'hôtel ou d'hôpital, classes, salles de château ; hangar = bureaux au fond ; grande surface = réserves (sans fenêtre). Moins de 6 m² : débarras sans fenêtre.
- Les fenêtres sont posées pièce par pièce, au milieu des morceaux de mur extérieur de la pièce : séjour jusqu'à 3 grandes baies (1,4 m), cuisine une fenêtre, chambre une, salle de bains une petite haute (0,6 m, appui à 1,5 m), WC une lucarne, bureaux et classes en rangée. Rien dans la cage d'escalier ni au bout des couloirs. Une cloison n'aboutit donc jamais dans une fenêtre.
- Bâtiments collectifs : mêmes pièces à chaque étage, façade alignée. Maisons : pièces différentes en bas et en haut, fenêtres différentes aussi, comme en vrai.
- Les balcons vont aux séjours, logements et chambres d'hôtel (un par pièce).
- Calcul : le plan des bâtiments à moins de 200 m (profil `fenetres`) est fait dans des fils, puis repris tel quel pour l'intérieur. Au-delà, les fenêtres restent des aplats réguliers : en passant sous 200 m, leurs places changent.
- Commande `interieurs` : nombre de pièces par usage.

### Plans par type de bâtiment (1.37.0)
Ta demande : des plans « classiques » (maison, bureaux, hôpital, hôtel, usine…) adaptés à chaque bâtiment. Les tuiles OSM ne disent pas ce qu'est un bâtiment (la couche des bâtiments n'a que la forme et la hauteur) : le jeu le devine.
- Type deviné (`monde/types_batiments.gd`), dans cet ordre : un point d'intérêt OSM posé dans le contour (hôpital, clinique ; hôtel, auberge ; école, université ; lieu de culte ; château, manoir ; mairie, poste, bureaux ; grande surface), puis la zone dessous (enceinte d'hôpital ou d'école ; zone industrielle → hangar si bas, bureaux sinon ; zone commerciale), puis la taille (bas et ≥ 1 500 m² → hangar ; 3 niveaux ou plus → immeuble ; ≥ 400 m² sur un seul niveau → hangar ; sinon maison). Une boutique au pied d'un immeuble ne change pas l'immeuble.
- Maison : comme avant (pièces découpées selon la forme, grandes en bas, chambres en haut), jamais de couloir.
- Immeuble, hôtel, bureaux, hôpital, école, château : un couloir de 1,2 m dans la longueur, des pièces de largeur fixe de chaque côté (chambres d'hôtel 3,6 m, hôpital 4 m, bureaux 4,5 m, logements et château 6 m, classes 7 m), une porte par pièce sur le couloir. Porte sur le pignon : couloir de la porte au fond. Porte sur le long côté : couloir au milieu, parallèle à la façade, et un hall de 2 m de la porte au couloir. Si la forme ne s'y prête pas (trop étroite, couloir coupé par un angle), pièces découpées comme une maison.
- Hangar et grande surface : un seul grand volume (un seul niveau, quelle que soit la hauteur), avec au fond une bande de bureaux (hangar, 4 m) ou de réserves (grande surface, 5 m) qui ouvrent sur la halle ; fenêtres en bandeau haut, 2 m de large.
- Lieu de culte : un seul volume, hautes fenêtres étroites.
- Commande `batiments` : nombre de bâtiments à porte par type.
- Limites : bâtiments en L ou en T traités d'un seul tenant (le couloir suit la boîte englobante ; les ailes sont découpées en pièces) ; les cloisons des bureaux d'un hangar montent jusqu'au toit.

### Pas de fenêtre sur un mur mitoyen (1.36.1)
Retour sur la 1.36.0 : des fenêtres donnaient dans la maison voisine (maisons de ville collées, bâtiment dessiné en plusieurs parties dans OSM). Chaque mur est maintenant sondé tous les 50 cm : s'il y a un autre bâtiment à moins de 80 cm devant lui, pas de fenêtre en face, et pas de porte si le milieu du mur est collé. Les fenêtres ne donnent donc que dehors. Limite : un voisin rangé dans une autre tuile OSM (environ 2,4 km de côté) n'est pas vu.

### Fenêtres et balcons (1.36.0)
- Bâtiments concernés : ceux qui ont une porte (donc un intérieur). Les cabanes, les bâtiments sur pilotis et les murs coupés au bord d'une tuile OSM n'en ont pas.
- Fenêtres : 1 m de large, appui à 90 cm du plancher, haut à 2,2 m (moins si l'étage est bas), réparties régulièrement sur chaque mur (une tous les 2,8 m environ, 60 cm de mur gardés aux angles, 50 cm à côté de la porte). Mêmes places à chaque étage : la façade est alignée, et elle suit les étages de l'intérieur.
- Balcons : immeubles de 3 niveaux et plus, un sur deux (au hasard fixe par bâtiment) ; dès le 1er étage, une fenêtre sur deux de chaque mur de 4 m et plus devient porte-fenêtre ouverte avec un balcon d'1 m de profondeur (dalle en béton, garde-corps plein d'1 m sur trois côtés). On sort dessus depuis l'intérieur.
- De près (jusqu'à 200 m, 300 m en voiture : profil `fenetres`), les murs sont percés : embrasures de 20 cm, vitre transparente un peu en retrait (sans ombre : le soleil entre et éclaire les pièces). On ne passe pas à travers une vitre. Au-delà, une fenêtre n'est qu'un aplat sombre sur le mur (moins de triangles). Un carreau de 256 m est refait quand il passe d'un côté à l'autre (avec une marge d'un demi-carreau).
- Dedans : les murs intérieurs sont percés aux mêmes places, et aucune cloison ne finit devant une fenêtre (20 cm de mur au moins entre les deux). Pas de fenêtre là où le mur d'un couloir rejoint la façade.
- Commande `batiments` : carreaux aux fenêtres percées et nombre de vitres en plus.

### Étages, escalier et pièces plus grandes (1.35.0, étape 3 sur 3)
Retour sur la 1.34.0 : jonctions ratées, trop de petites pièces, et un bâtiment de 7 m n'avait qu'un niveau.
- Jonctions : une cloison ne s'appuie plus jamais dans un passage (avant : bout de mur suspendu au milieu d'une porte), chaque passage garde au moins 45 cm de mur de chaque côté, et un passage n'est jamais posé là où il buterait contre un mur extérieur (angle rentrant) ou contre l'escalier.
- Pièces : on vise un nombre de pièces d'après la surface au lieu de couper jusqu'à 18 m² : environ 32 m² par pièce au rez-de-chaussée d'une maison à étage (séjour, cuisine), 18 m² à l'étage (chambres), 22 m² pour une maison de plain-pied, 24 m² le long d'un couloir. Chaque coupe partage la pièce au prorata du nombre de pièces de chaque côté : tailles plus régulières. Couloir seulement dans les grands bâtiments (12 m de profondeur et 10 m de largeur au moins).
- Étages : un par tranche de 2,7 m de hauteur libre sous le toit (6 au plus), hauteur partagée également. Un bâtiment de 7 m a donc deux niveaux, un de 5 m (hauteur par défaut sans donnée OSM) un seul.
- Escalier droit d'1 m de large (marches de 19 cm au plus, 25 cm de profondeur), posé près de l'entrée et contre un mur si possible, jamais devant la porte ; 1 m libre en bas et en haut, et aucune cloison à moins d'1 m. Au-delà de deux niveaux, la cage est double : on fait demi-tour sur le palier à chaque étage. Trémie dans le plancher au-dessus, garde-corps d'1 m sur trois côtés. S'il n'y a pas la place d'un escalier, le bâtiment garde un seul niveau.
- On monte sur une pente lisse cachée sous les marches (une marche de 19 cm arrêterait le joueur, comme le seuil en 1.33.1).
- Le plan est calculé dans un fil (jusqu'à 10 ms pour un grand bâtiment) ; seul le maillage se fait dans l'image.
- Chaque étage a ses propres pièces. Même bâtiment = même plan.
- Commande `interieurs` : nombre de bâtiments à étages en plus.

### Pièces et couloirs dans les bâtiments (1.34.0, étape 2 sur 3)
L'intérieur est découpé en pièces d'après la forme du bâtiment (règles revues en 1.35.0, voir plus haut).
- Coupes successives en deux le long du plus grand côté, un passage de 1 m dans chaque cloison : toutes les pièces sont reliées. Une seule pièce sous 25 m² ; pas de cloisons au-dessus de 600 m² (hall, entrepôt, magasin).
- Cloisons de 10 cm, un peu plus sombres que les murs, passages de 2,05 m de haut. Elles bloquent.
### Relief sans bosses inventées (1.33.2)
Le sol paraissait bosselé là où le vrai terrain est presque plat (allée de Rouillac à Canéjan).
- Cause : depuis la 1.0.0, des bosses inventées de 1,5 m tous les 25 m environ s'ajoutaient au relief réel à terre, pour « donner du détail » sous la finesse des tuiles (12 m). Autour de Canéjan, le vrai relief ne varie que de 20 cm environ d'un point à l'autre : les bosses inventées étaient 4 à 5 fois plus fortes.
- Maintenant : à terre, le sol suit les tuiles réelles telles quelles (lissées entre leurs points). Les bosses inventées ne servent plus qu'au relief de secours, quand une tuile manque.
- Reste : les tuiles (12 m) mêlent parfois le haut des arbres ou des maisons au sol (petites bosses en ville ou en lisière), et les routes ne sont pas encore aplanies.

### Entrer dans les bâtiments (1.33.0, étape 1 sur 3)
Les bâtiments ont maintenant une porte et un intérieur inventé d'après leur forme.
- Porte : un trou de 1,1 × 2,1 m sur le mur tourné vers la route ou le chemin le plus proche (jusqu'à 40 m, devant le mur), sinon sur le plus long mur. Pas de porte sur les petits abris (moins de 9 m²), les bâtiments sur pilotis ou ceux trop bas sous le toit.
- Intérieur : plancher au niveau du sol devant la porte, plafond sous le toit, murs intérieurs épais de 20 cm, embrasure de la porte. Un seul grand volume pour l'instant.
- Construit seulement à moins de 40 m de toi (profil `interieurs`), un bâtiment par image, retiré quand tu t'éloignes. Le même bâtiment a toujours le même intérieur : rien n'est sauvegardé.
- Le plancher et les murs intérieurs bloquent.
- Rampe devant la porte (1.33.1) : le seuil est calculé sur le relief exact, mais le sol où l'on marche est simplifié (un point tous les 4 m), avec jusqu'à 30 cm d'écart. Une marche de plus de 9 cm suffisait à bloquer le joueur. Une petite rampe en béton (1,8 m, 18°) rattrape l'écart ; si le sol est plus haut, elle disparaît dessous.
- Étapes suivantes : pièces, couloirs et passages (étape 2, faite en 1.34.0), puis étages et escalier (étape 3, faite en 1.35.0).
- Commande `interieurs` (combien, triangles, temps de construction) ; `interieurs non` / `interieurs oui`.

### Bâtiments en boîtes greybox (1.32.0)
5e zone du sol réel : chaque bâtiment d'OpenStreetMap devient une boîte grise.
- Murs droits sur le vrai contour du bâtiment, toit plat, à sa hauteur OSM (hauteur fournie par la carte, sinon nombre d'étages × 3 m, sinon 5 m).
- Posés sur le relief : le pied descend sous le point le plus bas (pente), le toit est à la hauteur du bâtiment au-dessus du sol moyen.
- Construits jusqu'à 1,2 km autour de toi (profil `batiments`), par carreaux de 256 m, peu à peu (2 ms par image).
- Les murs bloquent (jusqu'à 150 m, comme les arbres). Depuis la 1.33.0, on entre par la porte.
- Pas encore : cours intérieures (couvertes par le toit), toits en pente, portes et fenêtres, ruines (passe de beauté).
- Les données viennent des tuiles OSM déjà gardées pour le sol réel : rien de plus à télécharger, marche hors ligne là où tu es déjà passé.

### Ville, zones d'activité, équipements, bords de routes (1.31.0)
4e zone du sol réel (monde vidé de ses habitants, la nature reprend) :
- Ville : jardins en friche, herbes hautes, massifs de ronces et de buissons, arbres épars (un quart de fruitiers, peu de conifères).
- Équipements (écoles, stades, cimetières…) : pelouses montées en herbes hautes, quelques arbres.
- Zones d'activité : herbes dans les fissures du goudron, plus nombreuses là où il a cédé, quelques ronces, rares arbres pionniers.
- Routes : touffes rares dans les fissures ; chemins : herbe drue ; voies ferrées : herbes sèches.
- Bords de routes : 2 m d'herbes hautes jamais fauchées, avec des ronces.
- Bocage : entre deux parcelles ouvertes (champ, prairie, jardin…) une haie basse de buissons, de ronces et d'herbes hautes, et une haie d'arbres (6 à 14 m) le long des champs et des routes ; quelques arbres isolés au milieu des champs.
- Les arbres bloquent (collisions de la 1.30.0), les haies basses et les buissons se traversent encore.
- Couleurs dans la charte : `HAIE`, `BUISSON`, `HERBE_FISSURE`.

### Collisions des arbres et des rochers (1.30.0)
Demande de Thierry : on ne traverse plus les arbres ni les gros rochers, sauf ce qu'on enjambe naturellement.
- Hauteur choisie : 0,5 m. Plus bas (jeune pousse, petit caillou, éboulis, bois flotté, herbe, buissons), on passe ; plus haut, ça bloque.
- Un arbre bloque par son tronc (cylindre de la largeur du pied du tronc, sur toute la hauteur) : on passe sous les branches et contre le feuillage des conifères. Les souches à rejets (0,7 m) bloquent. Un rocher bloque par un cylindre un peu plus étroit que lui (on peut se glisser contre).
- Seulement autour du joueur (`collisions` du profil : 150 m à pied, 250 m en voiture), créées peu à peu (80 par image) ; en vol, on traverse tout comme avant.
- `foret` dit combien de troncs et rochers bloquent.

### Sable : moins d'herbe, laisse de mer (1.29.1)
Retour de Thierry sur 1.29.0 : un peu trop d'herbe sur le sable, et une laisse de mer discrète sur les plages.
- Dunes : deux fois et demie moins d'oyats, en bouquets plus épars (sable nu entre eux).
- Laisse de mer : en haut de plage, entre 0,6 et 2,4 m au-dessus de la mer, par tronçons (plage propre entre eux) : paquets d'algues sèches (galettes sombres), coquillages (points blancs), parfois une branche de bois flotté. Très peu (5 % des places d'un tronçon).
- Couleurs dans la charte : `ALGUES`, `COQUILLAGE`, `BOIS_FLOTTE`.

### Sable et roche (1.29.0)
Suite de la génération du monde zone par zone (choix de Thierry), après les zones humides.
- **Roche** (falaises, éboulis, carrières) : rochers de 0,4 à 3,5 m, surtout des petits, plus gros par endroits (chaos de blocs), à moitié enterrés, avec un peu de lichen ; ils se voient de loin comme les arbres (jusqu'à 400 m) et font de l'ombre de près. Entre eux, des éboulis en coulées (cailloux de 10 à 50 cm) et quelques touffes sèches dans les fentes.
- **Sable** : touffes d'oyats éparses sur les dunes, au-dessus de 3 m d'altitude ; plus bas, la plage que la mer recouvre reste nue.
- **Glacier** : nu, avec quelques blocs (moraines).
- **Pas encore** : collision des rochers (on les traverse, comme les arbres), galets de plage, laisse de mer.

### Zones humides (1.28.0)
Suite de la génération du monde zone par zone (choix de Thierry), après les vignes.
- **Trois classes du sol** au lieu d'une, d'après la sous-classe OpenMapTiles : **roselière, marais** (`marsh`, `reedbed`), **marécage boisé** (`swamp`, `mangrove`), et **zone humide** pour le reste (prairie humide, tourbière, pré salé, vasière…). Les cartes du sol gardées sont refaites (`sol/v4_…`) ; la légende montre les deux nouvelles couleurs.
- **Roseaux** : touffes de tiges de 1,5 à 2,8 m avec leur plumeau, en massifs serrés. Vrai calendrier : pousses vertes d'avril à juin, vert l'été, paille à partir d'octobre ; les tiges sèches restent debout tout l'hiver.
- **Joncs** (touffes droites vert sombre toute l'année) et **laîches** (touffes glauques, jaunies par endroits), avec des trous (eau libre, vase).
- **Arbres** : marécage boisé = saules (petits, larges, argentés) et aulnes (plus hauts, plus sombres), avec des mares ; un saule de loin en loin dans les prairies humides et les roselières. Ils vieillissent comme la forêt. Pas de conifère ni de fruitier les pieds dans l'eau.
- Répartition : roselière ≈ 85 % de roseaux ; zone humide surtout joncs et laîches ; marécage joncs et laîches sous les arbres.
- **Pas encore** : eau libre visible entre les plantes (le sol reste sec, l'eau vient des lacs et rivières OSM), saules pleureurs.

### Vignes en haie, saisons des ceps, saccades (1.27.1)
Retour de Thierry sur 1.27.0 : les ceps ressemblaient à des parasols verts, même en décembre.
- **Forme** : le cep est un tronc court (0,55 m) avec son cordon taillé le long du rang et le fil de palissage à 0,95 m ; les feuilles (pampres) forment une haie palissée continue, étroite (40 cm) et haute (de 0,4 à 1,55 m), plus longue que l'écart des ceps : le rang se lit comme une haie.
- **Saisons** (vrai calendrier, hémisphère du lieu) : ceps nus de mi-novembre à mars, débourrement en avril (la haie pousse depuis le cordon jusqu'à mi-mai), vert tout l'été, jaune-roux en octobre, feuilles tombées fin novembre. Raisin seulement quand il y a des feuilles. `fruits` dit où en est la vigne.
- **Saccades** : les cases du sol réel sont compressées et gardées sur le disque par le fil qui les peint (plus sur l'image en cours) ; quand une case arrive sans que la fenêtre bouge, ses deux images partent à la carte graphique en deux images d'écran ; l'eau des rivières d'un morceau lit le courant et la mer pendant le relevé (dans le budget), et son maillage attend l'image suivante.

### Vergers, vignes et landes (1.27.0)
Demande de Thierry : finir de peupler le monde zone par zone (légende du sol) avant le jalon 1.
- **Nouvelles classes du sol** : verger, vigne, lande (bruyère, broussailles), lues dans la sous-classe des tuiles OpenMapTiles (`orchard`, `vineyard`, `heath`, `scrub`, `shrubbery`, `fell`). Avant, elles étaient comptées comme champ ou prairie. Les cartes du sol déjà gardées sont refaites (`sol/v3_…`). La légende (`legende`) les montre.
- **Vergers** : fruitiers en rangs droits tous les 6 m (surtout des pommiers, quelques poiriers et cerisiers), 4 à 6,5 m, 15 % disparus ; ils vieillissent d'un an par mois et fleurissent / portent leurs fruits au vrai calendrier, comme les fruitiers sauvages. Herbe dessous.
- **Vignes** : rangs de ceps est-ouest (un rang tous les 2,25 m, un cep tous les 1,5 m), qui forment une haie ; 12 % de ceps morts (vigne abandonnée) ; herbe rare entre les rangs ; fleurs en juin, raisin vert puis noir de fin août à début octobre. Jusqu'à 60 m (comme l'herbe) : plus loin, la couleur du sol.
- **Landes** : bruyère rase (fleurs mauves fin juillet-septembre), genêts (jaunes d'avril à début juin), ajoncs (jaunes de février à mi-mai), herbes sèches entre eux.
- **Pas encore** : vignes alignées sur le vrai sens des rangs (OSM ne le donne pas), vergers vus de loin.

### Fleurs, fruits et baies au vrai calendrier (1.26.0)
Plan validé par Thierry : fruits et baies selon la vraie saison, par espèce et par hémisphère, rien en hiver.
- **Fruitiers sauvages** : 8 % des places de feuillus (moins chez les conifères) sont des pommiers, poiriers (5-9 m), merisiers (10-18 m) ou châtaigniers (12-22 m). Ils vieillissent plus vite que la forêt : un an par mois réel (vie de 50 à 100 ans). Ils fleurissent et portent leurs fruits seulement adultes (mature, vieux, très vieux).
- **Calendrier** (France, vers Canéjan) : pommier en fleurs mi-avril à mi-mai, pommes rouges en septembre-octobre ; poirier en fleurs en avril, poires fin août-septembre ; merisier en fleurs en avril, cerises mi-juin à mi-juillet ; châtaignier en chatons crème en juin-juillet, bogues vertes puis châtaignes brunes en octobre ; ronces en fleurs rose pâle en juin-juillet, mûres rouges puis noires en août-septembre. Les fruits apparaissent verts et changent de couleur en mûrissant. Hémisphère sud : six mois de décalage. Rien de novembre à mars.
- **Forme greybox** : des petits points de couleur sur la couronne des fruitiers (jusqu'à 150 m) et sur les ronces. Ils ne se cueillent pas encore.
- **Pour voir** : `fruits` donne l'état de chaque espèce ici aujourd'hui ; `temps +3240` (heures, depuis début décembre) = fin avril, en fleurs ; `foret` compte les fruitiers. Couleurs dans la charte (`FRUITS_COULEURS`).

### Vieillissement des arbres (1.25.0)
Plan validé par Thierry : les arbres vieillissent avec le temps réel, façon Wurm.
- **Stades** (repris de Wurm) : rejets (pousses sur la souche), jeune (vert tendre, petit), mature (pousse puis ralentit), vieux, très vieux (couronne plus large, plus sombre), suranné (couronne clairsemée qui jaunit, conifère dégarni en bas), flétri (mort debout, qui penche et casse peu à peu). Puis la souche donne des rejets et une nouvelle génération commence ; l'espèce (conifère ou feuillu) peut changer d'une génération à l'autre.
- **Rien à sauvegarder** : l'âge de chaque arbre se calcule d'après l'heure du jeu (temps réel, UTC) et sa place. La forêt continue de vieillir quand tu ne joues pas, même hors ligne, et deux visites au même instant donnent la même forêt.
- **Vitesse** (choix de Thierry, « façon Wurm ») : un an d'arbre par semaine réelle (×52). Un arbre vit 100 à 250 ans, soit 2 à 5 ans réels. `foret vitesse <n>` la change (gardée dans la sauvegarde) ; toute la forêt prend alors l'âge de cette vitesse. Fruitiers et buissons à baies : un an par mois (×12), quand ils arriveront.
- **Pour voir** : `foret` donne le nombre d'arbres par stade et le prochain changement ; `temps +2000` (heures) fait avancer la forêt d'une douzaine d'années, `temps reel` la ramène.
- Un bloc de 128 m est replanté quand un de ses arbres change de stade (au plus tard toutes les 10 min, pour la croissance).

### Sous-bois des forêts (1.24.0)
Demandé par Thierry (forêt trop vide), avant le vieillissement des arbres.
- **Quoi** : herbes hautes, fougères (frondes en arc) et ronces (buissons bas et bosselés) sous les arbres, jusqu'à 60 m autour de toi, toujours au même endroit, qui ploient au vent comme l'herbe.
- **Où et combien** : l'ombre suit la forêt elle-même (mêmes clairières et mêmes bosquets que les arbres) : à l'ombre surtout des fougères, en clairière des herbes hautes et des ronces ; sous les conifères, beaucoup moins de plantes (aiguilles au sol, peu de lumière).
- **Biomes plus tard** : la flore est choisie par lieu (`flore(lat, lon)`, « tempérée » partout pour l'instant, comme à Canéjan) ; les biomes du climat réel en ajouteront d'autres (boréale, méditerranéenne…).
- **Couleur du sol dessous** : elle reste la base sous les plantes et pour la vue de loin ; elle choisira plus tard les vraies textures de sol.
- **Mesuré dans le conteneur** (forêt de Canéjan) : 15 000 plantes, +112 000 triangles, +31 appels de dessin, ≤ 4 ms par image. `herbe non` / `herbe oui` coupe ou remet herbe et sous-bois ensemble.

### Herbe des prairies et champs (1.23.0)
Deuxième classe du sol réel peuplée (plan validé par Thierry : herbe, puis vieillissement des arbres, puis fruits et baies de saison).
- **Où** : prairies et champs de la carte du sol réel, jusqu'à 60 m autour de toi (profil `herbe`), rétrécie avant la limite (pas de bord net).
- **Toujours la même touffe au même endroit** : même grille fixe que la forêt (une place tous les 0,75 m).
- **Laissée à elle-même** : herbe haute et inégale, plaques plus rases ou plus hautes, touffes jaunies par endroits ; champs passés en herbes folles couleur paille verdie.
- **Vent** : les brins ploient selon le vent réel de la météo.
- **Léger** : touffes de 6 brins (6 triangles), blocs de 32 m, un dessin par bloc, sans ombres ; hauteur du pied lue sur la grille de 4 m du relief fin (81 altitudes par bloc). Mesuré dans le conteneur dans une prairie de Canéjan : 15 000 touffes, +38 000 triangles, +8 appels de dessin, plantation ≤ 3 ms par image.
- **Pas encore** : saisons (herbe sèche l'été, neige), herbe sous les arbres, fleurs.

### Forêt en formes simples (1.22.0)
Première classe du sol réel peuplée (choix de Thierry : une classe de la légende à la fois, formes simples greybox).
- **Où** : seulement là où la carte du sol réel (OpenStreetMap) dit « forêt ». Les chemins et routes qui traversent la forêt restent dégagés.
- **Toujours le même arbre au même endroit** : les arbres sont tirés sur une grille fixe en latitude / longitude (une place tous les 6 m environ, décalée au hasard) ; le hasard ne dépend que de la place. Téléportation ou retour : la même forêt.
- **Forêt laissée à elle-même** : clairières, bosquets de conifères (cônes) ou de feuillus (boules), jeunes pousses (18 %) et arbres morts (6 %), légèrement penchés, pas d'alignement.
- **Léger** : blocs de 128 m, un dessin par forme et par bloc (instancing). Formes à 8 côtés avec ombres jusqu'à 150 m, simplifiées (3-4 côtés, sans ombre) jusqu'à 400 m, rien au-delà (distances dans le profil : `arbres`, `arbres_detail`). Plantation étalée : 2 ms par image au plus.
- **Mesuré dans le conteneur** (forêt de Canéjan) : +100 000 triangles, +56 appels de dessin, plantation ≤ 3 ms par image en filant à 4 m/s. Les i/s réels se mesurent sur ton portable (`saccades`, puis `foret non` / `foret oui` pour comparer).
- **Pas encore** : collision (on traverse les arbres), saisons, vent, arbres au-delà de 400 m (l'horizon garde la couleur forêt).

### Images subliminales (1.21.2)
D'après ta mesure `saccades` en 1.21.1 et les « sautes d'images » :
- **Cause trouvée** : quand la carte du sol (1 m ou 5 m) était remplacée, l'image arrivait à la carte graphique une image AVANT sa position : pendant une image, le sol était peint avec la carte décalée (jusqu'à plusieurs centaines de mètres), d'où un flash. Maintenant la position et l'image changent dans la même image (signal `carte_changee` du sol réel).
- **Relief proche** : les altitudes et l'eau d'un morceau sont relevées 8 points à la fois (avant : une rangée entière d'un coup), le temps permis n'est plus dépassé.
- **`saccades`** : les images lentes de l'écran d'attente (téléportation) sont comptées à part (tes 31 ms d'« altitudes » venaient de là : 30 ms permis pendant le chargement) ; chaque saccade dit combien de shaders Godot a compilés pendant l'image et si la carte du sol a été envoyée. Les images de 67-71 ms à l'arrêt : si elles montrent « shaders compilés », c'est Godot qui prépare un effet vu pour la première fois (une seule fois par partie).

### Saccades restantes (1.21.1)

D'après ta mesure `saccades` en 1.21.0 (relief proche jusqu'à 46 ms, sol réel 32 ms, horizon 25 ms en filant à 100 m/s) :
- **Relief proche** : l'eau des lacs et des rivières d'un morceau est maintenant relevée rangée par rangée elle aussi (c'était la dernière étape d'un bloc). `saccades` ajoute une ligne « Relief proche, étapes > 8 ms » qui dit quelle étape a été lente.
- **Horizon** : son calcul se fait par paquets de 16 points (une rangée entière pouvait dépasser le temps permis) et ses sommets, puis sa pose, se font sur des images séparées. Mesuré : 25 → 4 ms.
- **Sol réel** : la carte des couleurs de loin est à 10 m au lieu de 5 (de près, c'est la carte des classes qui sert) : 4 fois moins à envoyer à la carte graphique au changement de case ; et jamais deux grands envois dans la même image. Mesuré : 31 → 13 ms au pire.
- Reste connu : à la téléportation ou au lancement, côtes, lacs et rivières font un gros travail d'un coup (jusqu'à 90 ms, ta 1re ligne à « 8293 m/s ») ; c'est pendant l'écran d'attente, pas en marchant.

### Légende des couleurs du sol (1.21.0)

- Commande `legende` : un panneau en haut à droite montre chaque couleur du sol réel et ce qu'elle veut dire (champ, prairie, forêt, ville, bâtiment, route…). Les couleurs sont lues dans la charte (`interface/charte.gd`, celles que le sol utilise vraiment) et les noms dans `noyau/sol_reel.gd` : rien n'est recopié. Retape `legende` pour la cacher.
- L'eau (lacs, rivières, mer) n'en fait pas partie : c'est sa propre surface, pas une couleur du sol.

### Bâtiments à leur vraie forme (1.20.3)

- La carte du sol à 5 m changeait les petits bâtiments (2 ou 3 points de large) en ronds et faisait onduler les routes étroites : la carte à 1 m revient par défaut. Mesures (1.20.2, commande `saccades`) : ce n'était pas elle qui causait les saccades.
- Elle couvre maintenant 2 km autour de toi au lieu de 3 (`sol_net` 1 024 m à pied, 1 536 m en voiture) : 8 Mo envoyés à la carte graphique au lieu de 19, peinte en ≈ 2 s dans un fil, tous les 340 m. Au-delà de 1 km, la carte à 5 m prend le relais (bâtiments trop petits à l'écran pour qu'on voie la différence).

### Saccades en se déplaçant : cause trouvée (1.20.2)

- **Cause mesurée** : chaque fois que tu passes d'un morceau de sol de 256 m à l'autre, les 3 morceaux fins (65 × 65 points, avec collision) qui entrent autour de toi étaient construits chacun d'un seul bloc : 40 à 65 ms pour les altitudes (4 500 points, avec lacs, rivières et côtes), 7 à 10 ms pour l'eau, 10 à 13 ms pour la collision. Soit 3 images de 60 à 100 ms à la suite, tous les 256 m, et autant quand une carte de côtes, de lacs ou de rivières arrive (tout le sol est refait). Le reste (horizon, sol réel, côtes, lacs, rivières, mer) restait sous 7 ms.
- **Correctif** : un morceau se construit maintenant en petites étapes sur plusieurs images (altitudes une rangée à la fois, puis maillage, eau des lacs, eau des rivières, collision), dans les 6 ms permises par image ; l'ancien morceau reste affiché jusqu'à ce que le nouveau soit prêt. La collision est une carte de hauteurs (25 fois plus rapide à créer, mêmes triangles au millimètre près). Mesuré dans le conteneur en filant tout droit : pire image du sol 98 ms → 15 ms.
- **Commande `saccades`** : garde la dernière minute d'images et montre les plus lentes, avec le système qui les a ralenties (relief, horizon, sol réel, côtes…), la physique, et le reste (dessin par la carte graphique, envois de textures). `saccades zero` repart de zéro.

### Sol plus léger, position par GPS (1.20.1)

- **Sol** : la carte à 1 m autour de toi est coupée par défaut (elle se repeignait tous les 500 m de marche : 3 s de calcul et 19 Mo envoyés à la carte graphique, d'où les chutes d'i/s). Le sol revient à la carte à 5 m, en gardant les distances exactes aux tracés (1.20.0) : bords droits et vraies courbes, un peu moins fins de tout près (routes étroites légèrement bosselées à quelques mètres). `sol net 1536` la remet pour comparer, `sol net 0` la coupe, `sol net profil` revient au réglage du profil.
- **Position réelle** : Windows est interrogé par sa localisation moderne (Windows.Devices.Geolocation, précision haute) qui prend lui-même la meilleure source : **GPS** s'il y en a un, sinon Wi-Fi, antennes mobiles, adresse IP. La carte dit laquelle a servi (« Toi (Windows, GPS, ± 8 m) »). Attente portée à 30 s (un GPS à froid est lent). Si l'API moderne manque, l'ancienne (1.19.0), puis ipwho.is.
- **Commande `geoloc`** : redemande la position tout de suite et affiche ce que Windows a répondu (état, code de PowerShell, réponse brute, source, précision) et ce qu'a dit ipwho.is. Retape-la 30 s plus tard pour voir la réponse.
- **Si la position est fausse** : Paramètres Windows > Confidentialité et sécurité > Localisation : « Services de localisation » activé, « Autoriser les applications à accéder à votre position » activé, « Autoriser les applications de bureau à accéder à votre position » activé. Si `geoloc` dit « adresse IP » ou « refus », c'est là que ça se règle.

### Sol réel : bords droits d'après les vrais tracés (1.20.0)
- Retour de Thierry sur 1.18.1 : les bords « tremblent » encore, les lignes doivent être droites. Vraie cause : une carte de points ne connaît qu'un escalier ; un bord presque droit y fait une marche tous les N points (une « vague » longue), qu'aucun lissage de pixels n'efface.
- Maintenant chaque point de la carte garde aussi sa **distance exacte au vrai bord** (côtés des surfaces et bords des routes d'OpenStreetMap, `noyau/peinture_sol.gd`). Le shader place le bord là où cette distance s'annule : un tracé droit reste droit, les coins restent nets. Vaut pour la carte à 1 m et pour la carte à 5 m (au loin).
- Coût mesuré dans le conteneur : peinture de la carte nette 3,3 s au lieu de 1,2 s (hors jeu, dans un fil) ; deux octets par point au lieu d'un : +19 Mo sur la carte graphique en tout (cartes à 1 m et à 5 m), fichiers `sol/` deux fois plus gros (format v2 : les cases déjà gardées sont repeintes une fois). Carte graphique : 4 lectures par point proche au lieu de 16 en 1.18.1.

### Ta vraie position sur la carte : localisation de Windows (1.19.0)
- Choix de Thierry : la carte montre ta position réelle, demandée d'abord à **Windows** (Wi-Fi, parfois GPS : quelques dizaines de mètres), sans service extérieur. Le point bleu « Toi (Windows, ± 35 m) » a un halo à la taille de l'incertitude. P centre la carte dessus.
- Redemandée à chaque ouverture de la carte (au plus une fois par minute) : un portable qui se déplace est suivi.
- **Pour que ça marche** : Paramètres Windows > Confidentialité et sécurité > Localisation : « Services de localisation » activé, et « Autoriser les applications de bureau à accéder à votre position » activé. Le jeu passe par PowerShell (fourni avec Windows).
- **Sans localisation de Windows** (désactivée, refusée, pas trouvée en 15 s) : la position d'après la connexion Internet (ipwho.is, à la ville près), comme avant ; l'étiquette dit pourquoi Windows n'a pas servi.

### Sol réel : bords qui ne dansent plus (1.18.1)
- Retour de Thierry : bords des routes et des zones « dansants » (festons réguliers). Cause : le lissage ne regardait que les 2 × 2 points voisins ; un bord en biais suivait alors l'escalier des points de la carte (une bosse par point, qui glisse quand on bouge). Maintenant 4 × 4 points pesés par une B-spline cubique (qui efface justement les marches d'un point) : bords droits, coins arrondis d'environ 1 m.
- La carte nette (1 m) est gardée jusqu'à 1,5-3 points de carte par pixel au lieu de 0,8-2 : en vue rasante, elle sert plus loin avant de passer à la carte à 5 m.
- Coût : 16 lectures par point de sol proche au lieu de 4 (seulement là où la carte est lisible ; les i/s sont à vérifier chez toi).

### Sol réel net à 1 m autour du joueur (1.18.0)
- Retour de Thierry sur 1.17.1 : routes encore en escalier. Autour du joueur, une 2e carte des classes du sol à **1 m par point** (au lieu d'environ 5 m) est peinte depuis les mêmes tuiles OSM : maisons rectangulaires, routes et ronds-points nets, chemins fins. Elle couvre 3 km × 3 km (profil à pied ; 4 km en profil voiture, réglage `sol_net` dans `noyau/profil.gd`) et se repeint, dans un fil, quand on s'est éloigné de 500 m de son centre ; au-delà, la carte à 5 m reprend, avec un fondu sur 64 m.
- Coût mesuré dans le conteneur : peinture 1,6 s hors jeu (bien plus quand le rendu logiciel occupe le processeur) ; mémoire de la carte graphique +9 Mo (3072 × 3072, un octet par point, sans mipmaps), rien de plus en mémoire vive une fois envoyée. Carte graphique : les mêmes 4 lectures qu'en 1.17.1 près du joueur (les deux cartes ne sont lues ensemble que dans la bande de fondu).
- Commande `sol` : taille de la carte nette et durée de sa dernière peinture. Pas gardée sur le disque (repeinte au lancement).
- Limite : de très près (yeux à moins de ~20 m du sol), les bords gardent une petite ondulation au mètre.

### Sol réel : bords lissés (1.17.1)
- Retour de Thierry : « un peu pixelisé ». De près, chaque point du sol prend maintenant la couleur qui pèse le plus parmi les 4 points de carte voisins : les bords des maisons, routes, forêts et champs deviennent des courbes nettes au lieu de marches floues, avec un fondu d'un pixel d'écran (pas de dents de scie). De loin, rien ne change (couleurs moyennes, sans scintillement).
- Coût : une image de plus pour la carte graphique (les classes, 9 Mo), 4 lectures et quelques comparaisons par point ; pas de nouveau calcul au chargement.
- Limite : la carte reste à environ 5 m par point ; les routes fines ondulent un peu et les petites maisons sont des formes arrondies.

### Sol réel en aplats de couleur (1.17.0, jalon J1)
- Le sol n'est plus tout gris : forêts, champs (et vignes, vergers), prairies et parcs, zones humides, sable, roche, glace, quartiers d'habitation, zones d'activité (commerces, industrie, gares), équipements (écoles, hôpitaux, stades, cimetières), bâtiments, routes, chemins et voies ferrées, chacun dans sa couleur, d'après OpenStreetMap.
- **Source** : les mêmes tuiles vectorielles OpenFreeMap que l'eau (couches landuse, landcover, building, transportation), déjà gardées sur le disque : rien de plus à télécharger. Les tunnels ne marquent pas le sol.
- **Couleurs** : déclarées une seule fois, dans la charte (`interface/charte.gd`, `SOL_*`) ; désaturées, façon Road to Vostok. Là où rien n'est connu, le gris d'avant. Le quadrillage et l'assombrissement des pentes restent par-dessus.
- **Fonctionnement** : par cases de 0,05° (≈ 5,5 × 4 km, comme les côtes) autour du personnage ; chaque case devient une carte de 1024 × 1024 points (≈ 5 m × 4 m), peinte dans un fil (quelques secondes), gardée dans `sol/` (purgée avec le reste du cache) : elle revient tout de suite, aussi hors ligne. Les 9 cases autour du personnage sont assemblées en une seule image (dans un fil aussi), lue par le sol proche et par l'horizon (même couleur au loin, sans scintillement).
- **Limites (greybox)** : de près, les routes et les maisons sont des taches floues de 4-5 m (marches visibles en vol bas) ; pas encore de relief des routes, d'arbres ni de maisons en volume. Biomes plus tard.
- Commande `sol` ; le voyant compte aussi le sol réel dans le chargement.

### Rides de l'eau moins coûteuses (1.16.1)
- Retour de Thierry : 38 i/s en regardant la Garonne. Les rides de 1.16.0 étaient recalculées (6 bruits) en chaque point de l'écran couvert d'eau. Elles sont maintenant lues dans un motif tout fait au lancement (`monde/rides.gd`, 32 m qui se répètent sans couture, avec sa pente pour les reflets) : deux lectures par point au lieu de 6 bruits, même aspect, et plus de scintillement au loin (le motif s'efface avec la distance).

### Courant des rivières (1.16.0, jalon J1)
- **Sens** : l'eau coule vers où son niveau descend (relief réel le long du tracé), sinon dans le sens du tracé OSM (qui est par convention celui du courant). Vérifié sur la Garonne et la Dordogne au Bec d'Ambès : les deux coulent vers la Gironde.
- **Vitesse** au milieu du lit : ruisseau 0,5 m/s, rivière 0,6 à 1,2 m/s selon sa largeur (≈ 0,7 m/s pour la Garonne), canal 0,15 m/s ; plus lent près des berges. Dans une grande rivière dessinée en surface, chaque point prend le courant du tracé le plus proche.
- **Marée** dans les estuaires (là où la rivière rejoint la mer, sur 600 m) : quand la mer monte, le courant remonte la rivière ; quand elle baisse, il la descend plus vite (environ 1 m/s pour une marée moyenne, 2,5 m/s au plus) ; il ne reste que 30 % du courant de la rivière au contact de la mer. Même calcul pour ce qu'on voit et pour le nageur.
- **On le voit** : des rides défilent à la surface dans le sens et à la vitesse du courant (deux motifs qui se relaient, technique des cartes de flux), les reflets bougent avec. Les lacs restent immobiles.
- **Le nageur est emporté** par le courant (il nage plus vite que la Garonne, pas qu'un estuaire en pleine marée).
- La commande `rivieres` donne le courant là où tu es. Les cartes des rivières déjà gardées sont refaites une fois (v3).

### Estuaires : rivière et mer qui se rejoignent (1.15.1, jalon J1)
Retour de Thierry sur l'estuaire de la Gironde (Bec d'Ambès). Scène reproduite dans le conteneur avec les vraies données OSM de l'endroit (Overture Maps, même source OSM) et le vrai relief ; les quatre défauts avaient chacun leur cause :
- **Bandes grises en quadrillage dans l'eau** : ce n'étaient pas les bords des tuiles, mais les **tracés des rivières qui continuent dans la mer** (OSM dessine la Garonne et la Gironde jusqu'au large) et le bord des surfaces de rivière contre la mer : leurs « berges » relevaient le fond de la mer au-dessus de l'eau. Maintenant, **en mer, ni lit ni berge** de lac ou de rivière : le fond de la mer seul.
- **Marche entre les deux eaux** : la rivière était à son niveau (relief − 30 cm), la mer à la marée. Maintenant chaque rivière connaît sa **part de mer** (1 là où son eau touche la mer, 0 à 600 m en remontant l'eau ; 0 pour un canal derrière une digue) : l'eau y **suit la marée** (montante comme descendante), prend la teinte de la mer, et son lit descend plus bas près de l'embouchure (vasières à marée basse). On nage à ce niveau-là.
- **Dents de scie** : les cases d'eau de rivière étaient retirées en bloc dès que leur centre était en mer (marches de 4 à 16 m, avec le fond visible dans les trous). Maintenant l'eau de la rivière continue un peu sous la mer (50 cm plus bas) : plus de trou ni de marche au raccord. Et le bord d'une surface de rivière ou de lac contre la terre ne suit plus l'escalier des points de la carte (≈ 10 m) : la distance au bord est **mesurée jusqu'au vrai contour**. Le bord d'une rivière contre la mer, ou contre une autre surface d'eau, n'est plus une berge.
- **Filets d'eau dans les terres** : bras de mer et chenaux qu'OSM met en mer mais que le relief à 12 m voit à sec : l'eau n'y apparaissait que par endroits. Maintenant, là où le trait de côte dit « mer », le sol descend sous l'eau (en douceur près du bord). Au loin, les petits lacs et chenaux restent dessinés en marches de 16 m (morceaux grossiers).
- Les cartes des rivières (v2) et des lacs (v3) déjà gardées sont refaites une fois.
- Reste : la côte elle-même garde des marches de 10 m (carte terre / mer point par point), visibles de près sur une pointe basse.

### Côte, lacs et rivières depuis les tuiles vectorielles OSM (1.15.0, jalon J1)
- **Nouvelle source** : les tuiles vectorielles d'OpenStreetMap toutes prêtes d'**OpenFreeMap** (schéma OpenMapTiles, gratuites, sans compte), au zoom 14 (≈ 1,7 km, précision ≈ 0,4 m). Elles donnent la mer en polygones déjà fermés, les lacs et étangs avec leur numéro OSM, les rivières (tracés) et les grandes rivières (surfaces). Overpass, souvent occupé ou en panne, ne sert plus que de **secours** si les tuiles échouent (panne d'OpenFreeMap, 4 échecs de suite).
- **Gardées sur le disque** (`osm/`, telles quelles, toutes les couches : elles serviront aussi au sol réel, forêts, champs, routes, bâtiments) ; purgées avec le reste du cache. Une zone visitée remarche hors ligne.
- **Rivières des tuiles** : pas de largeur dans les tuiles, donc largeur type (rivière 12 m, canal 10 m, ruisseau 3 m) ; l'eau ne remonte jamais par rapport aux 500 m d'amont (les tracés arrivent coupés par tuile : même résultat d'une case à l'autre).
- 4 téléchargements à la fois au plus, User-Agent du jeu (règles d'OpenFreeMap). La commande `reseau` montre l'état des tuiles OSM.
- Testé dans le conteneur avec des tuiles fabriquées au même format (OpenFreeMap y est bloqué) : pas encore avec les vraies.

### Rivières réelles, bords des lacs lisses (1.14.0, jalon J1)
- **Rivières, ruisseaux et canaux** d'OpenStreetMap (Overpass, mêmes cases, mêmes demandes regroupées, serveurs et reprises que les lacs) : vrai tracé, vraie largeur (étiquette `width`, sinon 12 m pour une rivière, 10 m pour un canal, 3 m pour un ruisseau) ; les grandes rivières dessinées en surface (Garonne, Loire…) prennent leur vraie forme.
- **L'eau suit la pente** : relief réel relevé tous les 25 m le long du tracé, lissé, puis toujours en descendant dans le sens du courant, 30 cm sous le relief ; un canal reste plat. Ce profil est retenu par tracé (`rivieres/niveaux.cfg`). **Lit creusé** (jusqu'à 3 m), **berges en pente**, on y **nage**.
- **Bords des lacs** : avant, le bord de l'eau suivait la grille de 4 m (grosses marches). Maintenant chaque lac connaît la distance au bord en chaque point ; le fond descend depuis le bord (jusqu'à 4 m), la berge remonte doucement et ne descend jamais sous l'eau : le bord visible suit le vrai contour. Les lacs déjà gardés sont retéléchargés une fois (format v2).
- **Overpass en panne** (« runtime error: open64 … osm3s_osm_base », serveur dont la base ne répond pas) : message clair, on passe tout de suite à un autre serveur sans réduire la demande (avant, la demande était coupée en deux pour rien).
- Gardées sur le disque (`rivieres/`, purgé avec le reste du cache). Commande `rivieres`. Courant : voir 1.16.0. Pas encore de rivière sur l'horizon lointain.

### Lacs réels (1.13.0, jalon J1)
- **Lacs, étangs et réservoirs** d'OpenStreetMap (Overpass), avec leurs vrais contours et leurs îles, par cases de 0,05° autour de toi, comme le trait de côte : une seule demande pour toutes les cases manquantes, 3 serveurs essayés tour à tour, demandes plus petites après un refus, nouvel essai 10 s à 2 min plus tard.
- **Eau plate** au niveau du lac : la médiane du relief réel sur sa surface (les données de relief sont plates sur les lacs), retenue une fois pour toutes par lac (`lacs/niveaux.cfg`) pour qu'un grand lac ait le même niveau partout. Le fond est creusé sous l'eau (voir 1.14.0) ; on y **nage** comme en mer.
- **Gardés sur le disque** (`lacs/`, purgés avec le reste du cache) : une zone visitée garde ses lacs hors ligne.
- Les rivières et canaux : voir 1.14.0. Au-delà de 1,8 km (horizon lointain), les lacs ne sont pas encore dessinés.

### Côte déduite du relief quand Overpass ne répond pas (1.12.1)
- Une case de trait de côte qui échoue **3 fois de suite** (502, 504, serveur occupé, pas de réseau) n'est plus laissée « inconnue » (la mer partout, chargement bloqué) : sa carte terre / mer est **déduite du relief** (mer là où les tuiles valent 0 pile, mailles de 43 m), en ne gardant que la mer reliée au bord de la case ou assez grande. Les creux des terres à 0 ne deviennent donc plus des flaques de mer.
- Cette carte n'est **pas gardée** sur le disque : Overpass reste redemandé (3 serveurs essayés tour à tour) et la vraie côte la remplace dès qu'il répond. `reseau` dit combien de cases sont déduites.
- Aussi hors ligne : une case jamais téléchargée mais dont le relief est gardé est déduite de la même façon.

### Carte : les villes selon leur taille, partout dans le monde (1.12.0)
- **Plus une ville est grande, plus on la voit de loin** : la population minimale affichée est divisée par 2,4 à chaque cran de zoom (5 millions sur le monde entier, 240 000 sur un pays, 42 000 sur une région, 7 500 de plus près…, puis tout). Le nom et le point grossissent avec la population ; les plus grandes gagnent la place quand deux noms se chevauchent.
- **Villes du monde** : les 7 340 lieux de Natural Earth (avant : seulement les 2 063 de plus de 200 000 habitants), donc aussi les petites villes hors de France. En France, les 35 000 communes prennent le relais de près.
- **Vue du monde entier** : les noms sont écrits sur chaque copie du monde visible (avant, seulement sur une partie).

### Touches de Skyrim, écran « Touches », chargement sans à-coups (1.11.0)
- **Allures** comme Skyrim : on court par défaut, Maj maintenue = marcher, Verr. Maj = verrouiller l'une ou l'autre, Alt = sprint, Ctrl = discrétion (accroupi : yeux à 1,05 m, capsule de 1,2 m), C = avance automatique. La ligne du bas dit ce que tu fais (« tu cours », « discrétion »…) et l'allure verrouillée.
- **Menu Échap → Touches** : clic sur une touche puis appui sur la nouvelle (Échap annule). Une touche déjà prise est **échangée** avec l'autre commande. ², Échap et F3 restent réservées. « Touches de Skyrim » remet tout. Gardé dans `touches.cfg` (dossier de données de Godot). Les touches sont retenues par **position** : l'écran affiche la lettre de ton clavier (Z sur AZERTY).
- **Chargement sans à-coups** : relire une tuile du disque (≈ 8 ms) ou décoder une tuile reçue se fait maintenant **dans un fil à part**, plus dans l'image ; une zone déjà visitée se recharge sans saccade. En marchant, le sol est déjà préparé jusqu'à ≈ 1,8 km autour de toi : rien n'est retéléchargé s'il est gardé.
- **Trait de côte** : quand Overpass refuse une demande groupée (temps ou mémoire dépassés, serveur occupé), la suivante est **deux fois plus petite** (jusqu'à une case), puis on regroupe à nouveau après une réussite. Le message d'erreur dit la cause en clair (`reseau`).

### Zones visitées gardées, chargement plus rapide, mur invisible hors ligne (1.10.0)
- **Ce qui est gardé sur le disque** (dans le dossier de données de Godot) : le **relief** (`tuiles/`, chaque tuile téléchargée, pour toujours) et la **carte terre / mer** (`cotes/`, chaque case). Une zone visitée remarche donc hors ligne, sans rien retélécharger. La **météo** et la **mer** ne gardent que la dernière série reçue (7 jours de prévisions, au dernier lieu) : ailleurs ou plus tard, hors ligne, elles sont simulées.
- **Taille du cache** : 2 Go au plus (commande `cache max`), purgé au lancement en effaçant d'abord les zones (cases de 1°) visitées il y a le plus longtemps, jamais celle où tu es. Option : oublier les zones pas visitées depuis N jours (`cache age`).
- **Téléportation plus rapide** : le trait de côte était demandé à Overpass une case à la fois (9 cases, 1 s entre deux, chacune 2 à 20 s, et des reprises jusqu'à 2 minutes quand le serveur était occupé) : d'où plusieurs minutes. Maintenant, toutes les cases manquantes partent en **une seule demande**, et une case loin de toute mer d'après le relief (aucun point sous 2 m) est de la terre **sans rien demander** (même hors ligne). Les tuiles du relief proche passent avant celles de l'horizon ; une tuile échouée est redemandée 30 s plus tard ; la mémoire est vidée à chaque téléportation (les tuiles restent sur le disque).
- **Mur invisible** : hors ligne, au bord du relief déjà téléchargé, le personnage est ramené en arrière avec le message « Zone jamais visitée : connexion nécessaire pour aller plus loin. » La téléportation vers une zone jamais visitée est refusée de la même façon.

### Carte du monde : grandes villes, jour et nuit ; voyant en deux couleurs (1.8.0)
- **Carte** : on peut dézoomer jusqu'au monde entier. Les grandes villes du monde (environ 2 000, Natural Earth, noms en français) s'affichent selon le zoom, les plus peuplées d'abord ; capitales en teinte dorée. De près, en France, les communes prennent le relais.
- **Zone de nuit** sur la carte à l'heure du jeu (temps de test compris) : dégradé du crépuscule puis nuit noire ; un petit soleil jaune marque l'endroit où il est au zénith.
- **Voyant coupé en deux à 45°** : moitié haut-gauche = réseau (vert, orange, rouge comme avant) ; moitié bas-droite **bleue** si la **mer** est simulée, **blanche** si la **météo** est simulée, un quart de chaque si les deux le sont (rond vert, blanc et bleu) (1.8.1). Vert/bleu = tout est en ligne et chargé, mais la mer est inventée faute de vraie réponse. Loin de la mer, Open-Meteo Marine répond « pas de vagues ici » : c'est une vraie réponse, la mer est « aucune ici » et le rond reste tout vert (1.8.2). Hors ligne, le rond est tout rouge, sans bleu ni blanc : tout est forcément simulé ou gardé (1.8.3).
- **Pourcentage de chargement** (1.9.0) : « chargement… 63 % » en bas, moyenne de quatre parts égales : relief (tuiles arrivées sur le plus grand nombre attendu), trait de côte (cases prêtes autour de toi), météo, mer. 100 % seulement quand tout est là.

### Voyant de connexion (1.7.0)
- Un petit rond en bas à gauche : **vert** = en ligne, tout est chargé (relief, trait de côte, météo, mer) ; **orange** = en ligne, quelque chose charge encore (ou va être redemandé) ; **rouge** = hors ligne (pas de réseau, ou commande `hors_ligne`). La commande `reseau` donne le détail, source par source. Depuis 1.8.0, moitié bleue = mer simulée, blanche = météo simulée (voir plus haut).
- Trait de côte : quand Overpass refuse une demande (serveur trop occupé), le jeu réessaie tout seul 10 s plus tard, puis 20, 40, 80 s, 2 minutes au plus, en alternant les deux serveurs, avec 1 s de pause entre deux demandes. Le début de la réponse refusée est affiché dans `cotes`.

### Terre et mer d'après le vrai trait de côte (1.6.0)
- La mer ne s'étend plus sur la terre : le jeu lit le **vrai trait de côte** d'OpenStreetMap (service Overpass, gratuit, sans compte) par cases de 0,05° (environ 5,5 × 4 km en France) autour de toi, et en fait une carte terre / mer d'environ 10 m de finesse. Les **polders** et les terres sous le niveau de la mer (Pays-Bas, Camargue, marais) restent **au sec**, à leur vraie altitude. On ne nage plus à terre.
- Îles entières, presqu'îles, baies : tout vient du tracé réel. Une case sans aucun trait de côte est en pleine mer ou en pleine terre selon le relief réel (en mer, les tuiles fines valent 0 m pile ; un polder, lui, a une vraie altitude négative).
- **Hors ligne** : chaque case est gardée sur le disque (`cotes/`). Sans données (jamais visité et pas d'Internet), le jeu fait comme avant : la mer est partout à la hauteur de la marée.
- Le sol attend la carte terre / mer comme il attend les tuiles (15 s au plus), puis se refait quand elle arrive.
- Limite : au-delà des cases chargées (environ 5 km autour de toi), la mer lointaine reste partout à la hauteur de la marée (on peut voir de l'eau sur un polder très loin à l'horizon).

### Zones calculées et profils de déplacement (1.5.1)
Le monde n'est calculé finement qu'autour de toi. À pied (profil par défaut) :

| Zone | Taille | Finesse |
|---|---|---|
| Sol proche (collision, ombres) | 3 × 3 morceaux de 256 m (≈ 770 m) | un point tous les 4 m |
| Sol moyen | jusqu'à 7 morceaux (≈ 1,8 km) | un point tous les 16 m |
| Horizon | jusqu'à la distance de vue (30 km, commande `vue`) | 256 m à 1 km |
| Mer à vagues | 1,2 km de côté, vagues effacées de 350 à 560 m | un point tous les 4 m |

**Règle pour la suite** : ces tailles ne sont écrites qu'à un seul endroit, `noyau/profil.gd`. Chaque futur moyen de transport aura son profil, selon sa vitesse et la hauteur des yeux : sol fin plus large, préchargement dans le sens du déplacement, vagues qui portent plus loin. Ça va à pied, en courant et en voilier. C'est juste à cheval ou en jetski (profil `cheval` : 5 × 5 morceaux fins, 3 s préchargées devant). Ça ne suffit pas en voiture de course, qui sort de la zone fine en 3 s (profil `voiture` : 5 s préchargées, sol jusqu'à 10 morceaux), ni sur un paquebot, avec les yeux à 30 m (profil `paquebot` : mer à vagues de 3 km, vagues jusqu'à 1,4 km). Ces profils d'essai se choisissent dans la console. Aucun véhicule n'existe encore : leurs valeurs seront à régler le jour où on les fera.

### Mer réelle (1.5.0, début du jalon J1)
- La mer est celle **du lieu de ton personnage**, partout dans le monde : la houle du large (hauteur, période, direction), une 2e houle s'il y en a une, la mer levée par le vent local, la **marée** (la mer monte et descend pour de vrai), la température de l'eau et le courant. Source : Open-Meteo Marine (gratuit, sans compte ni clé), heure par heure, redemandée toutes les 15 minutes ou quand tu changes de lieu.
- Les vagues sont dessinées autour de toi (1,2 km), elles s'effacent au loin. Les changements d'une heure à l'autre se font en douceur.
- **Hors ligne** : la dernière série reçue est gardée (`mer.json`) ; sinon une mer **simulée** d'après le vent de la météo (sans marée, qui serait fausse).
- **Nager** : quand l'eau te dépasse la poitrine, tu nages (« tu nages » sur la ligne du bas) et tu suis les vagues. Ctrl = plonger, Espace = remonter vite, Maj = nager plus vite. Sous l'eau, l'écran devient bleu-vert.
- **Vrai fond de la mer** : les tuiles fines mettent la mer à 0 m ; le fond vient maintenant des tuiles du zoom 10, qui ont la bathymétrie (par exemple 44 m de fond au large d'Arcachon).
- Limite connue : la mer est partout à la hauteur de la marée, même derrière une digue (polders, Pays-Bas, Camargue) ; un masque terre/mer viendra à l'étape suivante, avec les lacs et les rivières.

### Météo réelle partout dans le monde (1.4.0)
- La météo est celle **du lieu de ton personnage**, partout dans le monde, à l'heure du jeu : température, nuages, pluie ou neige, vent et rafales, visibilité, pression. Source : Open-Meteo (gratuit, sans compte ni clé). Le jeu demande la météo heure par heure d'hier à dans 7 jours, toutes les 15 minutes, et dès que tu changes de lieu (plus de 10 km, ou téléportation).
- **Hors ligne** : la dernière météo reçue est gardée sur le disque (`meteo.json`) et sert tant que le lieu et l'heure y entrent (jusqu'à une semaine). Ailleurs, une météo **simulée** vraisemblable (latitude, saison, heure). La ligne du bas dit toujours d'où vient la météo : réelle, gardée, simulée ou test.
- À l'écran (greybox) : nuages poussés par le vent, ciel gris et lumière tamisée quand c'est couvert, brume selon la visibilité (vrai brouillard), pluie et neige qui tombent autour de toi, éclairs d'orage. Étoiles et Lune cachées par les nuages.
- Pas encore : neige au sol, flaques, sons, mer agitée (avec les biomes, les saisons et la mer).

### Ciel réel et carte (1.3.0, début du jalon J2)
- **Soleil à sa vraie place** selon la date, la saison, l'heure (UTC) et le lieu du personnage (formules de la NOAA, précision ≈ 0,01°). Le jour se lève et se couche pour de vrai ; la nuit est vraiment noire (le relief reste juste lisible).
- **Vraies étoiles** (≈ 9 000 visibles à l'œil nu, catalogue de Yale) à leur vraie place : elles tournent avec la Terre, l'étoile polaire reste au nord. Elles apparaissent quand le soleil est à plus de 4° sous l'horizon.
- **Vraie Lune** à sa vraie place, avec sa **vraie phase** (éclairée par le soleil : le croissant est dans le bon sens) et un clair de lune qui suit la phase. Elle est dessinée 1,65 fois plus grosse qu'en vrai pour qu'on la voie bien.
- **Carte** (commande `carte`, comme dans l'ancien jeu) : relief en couleurs, communes de France selon le zoom, rivières et lacs, ta position réelle (P), ton personnage en flèche rouge. Clic sur un lieu, puis 2e clic ou Entrée : téléportation. Pas de téléportation en pleine mer.
- Commandes `soleil` et `lune` ; `temps 23:00` pour voir la nuit, `reel` pour revenir.

### Sauvegarde et heure réelle du lieu (1.2.0, fin du jalon J0)
- **Le monde vit sans toi**, comme dans Sailaway : le jeu suit toujours le temps réel, compté en temps universel (UTC). Quand tu reviens, le temps s'est écoulé comme dans la réalité. Un temps de test (`temps`, `vitesse`) s'efface en quittant.
- **L'heure affichée est celle du lieu où se trouve ton personnage**, pas celle de ton PC : personnage à New York = heure de New York. Vrais fuseaux horaires du monde (terre et mer), heure d'été et d'hiver comprises jusqu'en 2050, **sans Internet** (fichier `donnees/fuseaux.bin`, 480 Ko). En bas à gauche : heure locale, fuseau (« Europe/Paris (UTC+1) ») et heure UTC.
- **Tu reprends là où tu étais** : lieu, direction du regard, vol et distance de vue sont enregistrés toutes les 10 s et en quittant (fichier `sauvegarde.cfg` dans `%APPDATA%\Godot\app_userdata\GodHorizon`). `base` te ramène toujours à Canéjan.
- Le fichier a déjà une place réservée pour garder plus tard les changements du monde (constructions, objets posés).
- La météo réelle viendra au jalon J2.

### Raccords sans fente (1.1.1)
- Les fentes où l'on voyait le ciel entre le sol proche et l'horizon (surtout en montagne) sont bouchées : la grille de l'horizon (un point tous les 256, 512 ou 1024 m selon la distance de vue) est calée sur celle du sol proche, et les bords de la zone proche suivent exactement les lignes de l'horizon (« couture »).
- L'horizon ne s'efface que là où un morceau proche est déjà construit : plus de trou pendant le chargement.
- La courbure de la Terre s'applique aussi au sol proche (même chute partout).
- À 200 km de vue, l'horizon passe à 393 × 393 points (au lieu de 129) pour garder un point par kilomètre.

### Voir loin (1.1.0)
- Au-delà du sol proche (1,8 km), un **horizon lointain** : une seule nappe de points jusqu'à la distance de vue (30 km au départ, commande `vue` de 3 à 200 km). Plus on voit loin, plus ses points sont espacés et ses tuiles grossières (zoom 10 à 30 km, 8 à 100 km) : le coût ne change pas (33 000 triangles, sans ombre).
- La **courbure de la Terre** abaisse l'horizon et la mer au loin (280 m à 60 km) : du Mont Blanc, les sommets lointains passent sous l'horizon comme en vrai. Commande `courbure` pour comparer.
- La brume commence à 30 % de la distance de vue et cache le bord.
- Enregistrée depuis la 1.2.0.

### Base propre en greybox (1.0.0, jalon J0, étape 1)
- Départ à Canéjan (Gironde) sur le relief réel (tuiles Terrarium au zoom 13, environ 12 m ; secours ETOPO 18 km + détail inventé hors ligne), en gris quadrillé jusqu'à environ 1,8 km.
- Mer plate grise au niveau 0 (on passe dessous : la nage reviendra plus tard).
- Joueur en capsule : marche 1,4 m/s, course 9 m/s, saut ; mode vol par la console.
- Menu Échap avec pause, console ² avec téléportation, temps de test et mode hors ligne.
- Heure locale estimée par la longitude (≈) : vrais fuseaux depuis la 1.2.0.
- Sauvegarde : depuis la 1.2.0.

### Feuille de personnage et jets de dés (1.94.0)
Touche **K** : feuille de personnage (compétences avec barre, niveau, jets lancés et réussis, derniers jets) et case « Montrer les jets de dés ». Système choisi par Thierry : **BRP simplifié**, un d100 sous la chance d'agir (`noyau/jets.gd`, logique pure) : chance = base de l'action au niveau 0, 95 % au niveau 100 ; 1 à 5 réussit toujours, 96 à 100 rate ; critique = dé ≤ chance/5 ; maladresse = 96+ (sous 50 % de chance). `jeu/jets.gd` (nœud Jets) lance le dé, fait progresser la compétence (plein gain si réussi, moitié si raté), garde les stats ([metiers] jets) et l'option ([reglages] jets_visibles, cachés par défaut). Première action : la fouille des herbes (`herboristerie.gd`, 25 % de base) : raté = rien, la place n'est pas marquée et on réessaie ; maladresse = piqûre sans effet ; critique = récolte doublée. Console : `jets`. Étapes suivantes : cueillette, fouille des meubles, soins, abattage.

## Sources des données et des modèles
- Personnage : Quaternius, Universal Base Characters et Universal Animation Library (CC0), voir `modeles/personnage/PROVENANCE.md`.
- Textures de détail des bâtiments : Poly Haven roof_09 (https://polyhaven.com, CC0) ; ambientCG (https://ambientcg.com, CC0 1.0) : PaintedPlaster017, Plaster007, RoofingTiles003, WoodFloor043.
- Textures du sol et des arbres : ambientCG (CC0) Grass004, Ground112, Gravel043, Rock058, Ground080, Bark001, Moss002 (1.63.0).
- Météo : Open-Meteo (https://open-meteo.com, CC BY 4.0), données des services météo nationaux.
- Fuseaux horaires : carte « timezone-boundary-builder » d'Evan Siroky (ODbL, d'après OpenStreetMap) et base tz de l'IANA (domaine public), voir `donnees/FUSEAUX-LICENCE.txt` ; préparés par `outils/preparer_fuseaux.py`.
- Rivières et lacs de la carte : Natural Earth (domaine public), préparés par `outils/preparer_hydro.py`.
- Grandes villes du monde (carte) : Natural Earth « populated places » (domaine public), préparées par `outils/preparer_villes_monde.py`.
- Climats : carte de Köppen-Geiger (Rubel et al. 2016) via le paquet kgcpy (BSD), voir `donnees/CLIMAT-LICENCE.txt` ; recodée par `outils/preparer_climat.py`.
- `donnees/relief.bin` : relief mondial de secours (ETOPO, NOAA, domaine public), voir `donnees/RELIEF-LICENCE.txt`.
- Tuiles d'altitude : Terrain Tiles sur AWS (SRTM, GMTED, ETOPO1, EU-DEM…), téléchargées pendant le jeu.
- Météo : Open-Meteo (CC BY 4.0).
- Côte, lacs, rivières : © les contributeurs d'OpenStreetMap (ODbL, https://www.openstreetmap.org/copyright), tuiles vectorielles © OpenMapTiles servies par OpenFreeMap (https://openfreemap.org) ; secours : le service Overpass.
- Mer : Open-Meteo Marine (CC BY 4.0), modèles de vagues MeteoFrance MFWAM, ECMWF WAM, DWD GWAM/EWAM, et Copernicus Marine pour les marées, la température de l'eau et les courants.
- Étoiles : Yale Bright Star Catalog, 5e édition (Hoffleit et Warren, NASA ADC, domaine public), via le dépôt GitHub brettonw/YaleBrightStarCatalog ; converti par `outils/preparer_etoiles.py`.
- Communes : `donnees/communes.txt` (nom, centre, population), préparé par `outils/preparer_communes.py` à partir des contours IGN Admin Express (dépôt gregoiredavid/france-geojson) et des populations INSEE (@etalab/decoupage-administratif), Licence ouverte.
- Polices de l'interface : Barlow et Barlow Condensed (Jeremy Tribby), JetBrains Mono (JetBrains), licence SIL Open Font License, voir `polices/OFL-*.txt`.


Le climat (`donnees/climat.bin`) ne sert pas encore dans la nouvelle base : il reviendra avec les biomes (J2).

## Dépannage

- **`git pull` refuse car des fichiers sont modifiés** : Godot réécrit parfois des fichiers à l'ouverture (`.tscn`, fichiers `.uid`). Si tu n'as rien modifié toi-même : `git stash` puis `git pull`.
- **Le chargement reste bloqué sur « Chargement du relief réel »** : les tuiles n'arrivent pas (pas d'Internet ?). Le relief de secours prend le relais après 15 secondes ; sinon, lance le jeu avec la version `_console.exe` de Godot et envoie-moi les messages.
- **Repartir de zéro (à Canéjan)** : console ², `sauvegarde oublier`, puis quitte et relance le jeu. Ou supprime `sauvegarde.cfg` dans `%APPDATA%\Godot\app_userdata\GodHorizon`.
- **Ta position réelle est fausse sur la carte** : console ², `geoloc`, attends 30 s, retape `geoloc` et envoie-moi ce qui s'affiche. Vérifie aussi Paramètres > Confidentialité et sécurité > Localisation (les trois interrupteurs, dont « applications de bureau »).
- **Le jeu rame** : note les images par seconde affichées en bas à gauche et envoie-les-moi.

## Feuille de route : refonte en greybox (décidée le 2026-12-05)

**But du jeu** : un monde parallèle au monde réel (même relief, même heure, même météo, mêmes saisons) où s'évader et se bâtir son monde à soi. Références : Wurm, Oblivion, Skyrim, Minecraft, Medieval Dynasty.

**Méthode** : greybox (formes simples et grises, fonctionnel avant joli), une passe de beauté après chaque jalon, toute nouvelle idée notée dans « Plus tard » au lieu d'être codée tout de suite.

**L'ancien jeu (0.1 à 0.45.1)** est gardé tel quel sur la branche `archive-0.45`. Pour y revenir : `git checkout archive-0.45` ; pour revenir au nouveau : `git checkout main`. On y reprend les morceaux utiles au fur et à mesure.

**Choix de base**
- Monde entier, téléportation par la carte ; départ et base à Canéjan (Gironde, 44,76 N ; 0,64 O).
- Temps réel et météo réelle, avec repli simulé ou extrapolé hors ligne : le jeu doit marcher sans internet.
- Console de test sur la touche ² (avancer ou accélérer le temps, changer la météo, couper le réseau, se téléporter).
- Menu sur Échap (reprendre, carte, réglages, sauvegarder, quitter).
- Sauvegarde des seules modifications du monde (ce qu'on coupe, bâtit, plante), par case ; le relief réel reste calculé.
- Le monde vit pendant l'absence : au chargement, le jeu rattrape le temps écoulé (cultures, repousse).

**Organisation du code en couches** : noyau sans affichage (temps, astres, météo, climat, relief, sol) ; monde greybox (affiche le noyau) ; joueur ; persistance ; interface (menu, console, écran, inventaire) ; jeu (un fichier par système : survie, récolte…).

**Jalons**
- [x] J0 Base propre (1.0.0 à 1.2.0) : squelette en couches, menu Échap, console ², sauvegarde, heure réelle du lieu (UTC + vrais fuseaux).
- [ ] J1 Monde greybox : relief réel (tuiles Terrarium zoom 13, secours ETOPO), mer réelle à vagues, marée et nage (1.5.0), terre et mer d'après le vrai trait de côte (1.6.0), lacs (1.13.0), rivières (1.14.0) ; sol en aplats de couleur (1.17.0) ; forêt en formes simples (1.22.0), herbe des prairies et champs (1.23.0), sous-bois (1.24.0), vieillissement des arbres (1.25.0), fleurs, fruits et baies de saison (1.26.0) ; reste puis les autres classes du sol une à une, maisons en boîtes, hors ligne vérifié.
- [ ] J2 Temps et ciel : soleil, Lune et étoiles réels et carte (1.3.0), météo réelle ou simulée (1.4.0), feuillus et herbe au fil des saisons (1.46.0), biomes du climat réel (1.49.0), neige au sol (1.50.0), cultures par région (1.51.0), styles des bâtiments par région (1.52.0).
- [x] J3 Survivre une nuit (fini en 1.47.0, en attente des essais de Thierry), une version par étape : (1) personnage visible et vue à la 3e personne (1.39.0) ; (2) jauges faim / soif / fatigue (1.40.0) ; (3) ramasser et sac (baies, fruits) (1.41.0) ; (4) boire, remplir la gourde (1.42.0) ; (5) bois mort, feu et cuisson (1.43.0) ; (6) dormir dans un abri, en quittant le jeu (1.48.0) ; (7) objectifs à l'écran (1.47.0). Ensuite : vêtements, chaleur, froid, humidité (demande de Thierry, sur la base des emplacements d'habits).
- [ ] J4 Récolte et artisanat.
- [ ] J5 Construction.
- [ ] J6 Agriculture.
- [ ] Ensuite : faune, PNJ, couche JdR.

**Plus tard** : toutes les villes du monde de plus de 1 000 habitants sur la carte (GeoNames, script à lancer chez Thierry : bloqué depuis le conteneur) ; lacs et rivières dessinés sur l'horizon lointain ; profils de déplacement réglés pour chaque véhicule (cheval, voiture, paquebot), avec relief préparé dans un fil à part si la voiture va trop vite pour le budget par image ; relief IGN RGE ALTI 1 m autour du joueur (France), voilier et navigation, annexe, froid et vêtements mouillés, blessures et soins, pêche et chasse, multijoueur en petit cercle, plaques de rue aux carrefours et noms des rues sur la carte (après 1.48.0), passes de beauté (mer à vagues, maisons détaillées, herbe, textures photo, personnage animé : voir la branche d'archive).


### Cheveux modelés (1.96.1)
Six coiffures (courte, mi-longue, longue, queue, crête, frisée) = mèches à brins dans `modeles/cheveux/`, fabriquées par `outils/personnage_mh/cheveux.py`. La barbe est recalée sur le visage MakeHuman.
