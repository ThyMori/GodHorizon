# GodHorizon

Essai du moteur **Godot 4** pour comparer avec ThyHorizon (Three.js) : un ciel, la mer, une île et un personnage qui marche à la première personne. Tout est fabriqué par le code (aucun modèle 3D importé).

Version actuelle : voir `config/version` dans `project.godot` et le [CHANGELOG](CHANGELOG.md). Elle s'affiche en bas à gauche du jeu.

## Mise en route (Windows)

1. **Installer Godot** : sur <https://godotengine.org/download/windows/>, télécharge la version **standard** la plus récente (pas « .NET » : on code en GDScript). C'est un fichier zip, sans installation : décompresse-le par exemple dans `C:\Godot\`.
2. **Récupérer le projet** : dans PowerShell, va dans ton dossier de projets puis :
   ```powershell
   git clone https://github.com/ThyMori/GodHorizon.git
   ```
3. **Ouvrir le projet** : lance `Godot_v4.x-stable_win64.exe`, clique sur **Importer**, choisis le fichier `project.godot` du dossier `GodHorizon`, puis **Importer et éditer**. La première ouverture prend un moment (Godot prépare son cache dans `.godot/`).
4. **Jouer** : appuie sur **F5** (ou le bouton ▶ en haut à droite).
5. **Mettre à jour après une livraison** : dans le dossier `GodHorizon`, `git pull`, puis reviens dans Godot (il recharge tout seul).

## Commandes

| Touche | Action |
|---|---|
| Z Q S D | marcher (par position : W A S D sur un clavier anglais) |
| Maj | courir |
| Espace | sauter (dans l'eau : se hisser) |
| Ctrl (maintenu) | s'accroupir (on reste accroupi tant qu'un plafond bas empêche de se relever) ; double appui : rester accroupi, un appui pour se relever |
| Souris ou flèches | regarder |
| F11 | plein écran ou fenêtre |
| F | agir sur ce qu'on regarde (le texte s'affiche sous le centre de l'écran) : ouvrir ou fermer la descente du voilier, allumer ou éteindre ses lampes |
| O | vue à la 1re ou à la 3e personne |
| B | retour à bord du voilier |
| V | couper ou remettre le son |
| Échap | libérer la souris (un clic la reprend) |
| H / Maj + H | avancer / reculer d'une heure (outil de test) |
| Tab | ouvrir ou fermer l'inventaire (le jeu continue, on peut marcher) |
| 1 à 5 | utiliser l'objet de la ceinture (boire, manger, se soigner) |
| Alt + 1 à 9, 0 | essais de rendu avec F3 (avant 0.44.0 : sans Alt) |

## Organisation

| Fichier | Rôle |
|---|---|
| `project.godot` | réglages du projet et numéro de version |
| `scenes/monde.tscn` | la scène : ciel, soleil, océan, île, joueur, interface |
| `scripts/monde.gd` | soleil, position de départ, océan qui suit le joueur, F11 |
| `scripts/joueur.gd` | déplacements et regard du joueur |
| `scripts/interface.gd` | aide des touches, version et images par seconde |
| `shaders/ocean.gdshader` | rendu de l'eau (vagues, transparence, écume) |
| `shaders/terrain.gdshader` | rendu du sol (sable, herbe, roche, grain) |
| `scripts/arbres.gd` | fabrication et placement des arbres |
| `shaders/feuillage.gdshader` | couleur et balancement du feuillage |
| `scripts/herbe.gd` | grille de touffes d'herbe qui suit le joueur |
| `shaders/herbe.gdshader` | pose de l'herbe sur le sol, au hasard, au vent |
| `scripts/astro.gd` | position du soleil, couleurs du ciel (logique pure) |
| `scripts/climat.gd` | climat du lieu (carte de Köppen) et réglages du paysage qui en découlent (logique pure) |
| `scripts/temps.gd` | heure réelle et décalage de test |
| `scripts/meteo.gd` | météo réelle (Open-Meteo) ou simulée |
| `scripts/ambiance.gd` | applique soleil et météo à toute la scène |
| `scripts/precipitations.gd` | pluie et neige autour du joueur |
| `shaders/ciel.gdshader` | ciel : dégradé, soleil, nuages, étoiles |
| `scripts/tuiles.gd` | téléchargement et cache des tuiles d'altitude réelles |
| `scripts/terrain_reel.gd` | altitude en un point (tuiles réelles, sinon relief de secours) |
| `scripts/relief.gd` | lecture du relief mondial de secours |
| `scripts/terrain.gd` | terrain par morceaux autour du joueur, horizon, arbres |
| `outils/convertir_relief.py` | conversion du relief de ThyHorizon pour Godot |
| `scripts/boussole.gd` | bandeau de boussole en haut de l'écran |
| `scripts/carte.gd` | carte (touche M) et téléportation |
| `scripts/villes.gd` | liste des villes et lieux de la carte |
| `shaders/carte.gdshader` | couleurs et ombrage du relief de la carte |
| `scripts/ecran_meteo.gd` | gouttes et flocons sur l'écran |
| `shaders/ecran_meteo.gdshader` | dessin des gouttes (effet loupe) et des flocons |
| `scripts/occupation.gd` | sol réel d'OpenStreetMap (téléchargement, cache, carte d'occupation) |
| `shaders/occupation.gdshaderinc` | lecture de la carte d'occupation, partagée par le sol et l'herbe |
| `shaders/eau_douce.gdshader` | surface des rivières et des lacs |
| `scripts/communes.gd` | lecture des communes pour la carte |
| `scripts/geolocalisation.gd` | position réelle approximative (adresse IP) |
| `outils/preparer_communes.py` | fabrication de `donnees/communes.txt` |
| `scripts/bump-version.mjs` | incrémente la version (project.godot + CHANGELOG) |
| `scripts/plan_voilier.gd` | plan de formes du voilier : coque, quille, emplacements (logique pure) |
| `scripts/fabrique_voilier.gd` | maillage du voilier : coque, pont, rouf, cockpit, mâts, gréement, filières |
| `scripts/interieur_voilier.gd` | aménagement intérieur du voilier : planchers, cloisons, cabines, carré, cuisine, table à cartes, échelle, lampes |
| `scripts/voilier.gd` | voilier au mouillage : évitage au vent, houle, collisions, joueur à bord, descente et lampes (touche F) |
| `scripts/houle.gd` | hauteur de la houle du large calculée par le processeur (logique pure) |
| `shaders/voilier.gdshader` | matières du voilier (acier peint, teck, bois verni, inox, verre) |
| `scripts/charte.gd` | charte de l'interface « Brume » : couleurs et polices |
| `scripts/objets.gd` | catalogue des objets (nom, taille, poids, pile, usage) |
| `scripts/rangement.gd` | une grille ou un emplacement de l'inventaire (logique pure) |
| `scripts/inventaire.gd` | ce que porte le joueur : sac, équipement, ceinture, sauvegarde |
| `scripts/ecran_inventaire.gd` | écran de l'inventaire (Tab) et ceinture en bas de l'écran |
| `polices/` | polices libres Barlow, Barlow Condensed, JetBrains Mono (OFL) |

## Fonctions

### 0.1.0 : premier essai
- Ciel physique (couleurs calculées selon la hauteur du soleil) et brume qui cache le bord de la mer.
- Océan : trois houles de Gerstner (crêtes pointues), petites rides pour les reflets, eau turquoise et transparente près du bord, écume au rivage. L'océan suit le joueur.
- Île de 700 m générée par un bruit : plage, herbe, roche selon la pente et l'altitude, collision exacte.
- Joueur à la première personne, plus lent dans l'eau.

### 0.1.1 : retouches visuelles
- Ciel plus clair et plus bleu, brume légère qui laisse voir l'horizon.
- Mer prolongée jusqu'à l'horizon (20 km), la houle s'aplatit au-delà de 400 m pour éviter un bord visible.
- Rides tirées d'un bruit animé (deux couches qui dérivent) : plus de motif répétitif.
- Crêtes des vagues plus claires au large.

### 0.1.2 : ciel et houle
- Ciel aux couleurs choisies : bleu en haut, clair à l'horizon.
- Houle de cinq vagues aux longueurs sans rapport simple, avec des « trains de vagues » : des zones plus fortes et d'autres plus calmes, qui se déplacent.
- `project.godot` au format de Godot : il ne bloque plus `git pull`.

### 0.2.0 : île plus belle
- Côte découpée (caps et baies), falaises par endroits, arêtes rocheuses sur les hauteurs.
- Sol dessiné par un shader (`shaders/terrain.gdshader`) : sable doré, sable mouillé qui brille, herbe avec plaques sèches, roche dans les pentes et aux sommets, grain et petites bosses.
- Départ sur la plage la plus douce de l'île, face à la mer.

### 0.3.0 : arbres et herbe
- Arbres en bosquets, avec quelques arbres isolés : feuillus en bas, sapins en altitude, mélangés entre 20 et 50 m. Tailles, orientations et teintes variées. Le feuillage se balance au vent.
- Herbe autour du joueur (environ 28 m), seulement sur les zones vertes, avec des plaques sèches et une ondulation au vent. Au-delà, le sol vert prend le relais.
- On traverse encore les arbres (pas de collision pour l'instant).

### 0.4.0 : ambiance (vers Road to Vostok)
- Lumière : soleil plus bas et plus chaud, ombres douces, occlusion ambiante (les creux et les pieds des arbres s'assombrissent).
- Atmosphère : brume volumétrique (le soleil éclaire l'air), brume lointaine plus présente, ciel moins saturé.
- Étalonnage : moins de saturation, un peu plus de contraste, rendu des tons « AgX » plus naturel.
- Objectif d'i/s accepté : moyenne 50-55, creux à 35-40.

### 0.5.0 : météo et soleil réels
- Le jeu vit à l'heure réelle, comme s'il était à Lannion : le soleil est à sa vraie place selon la date et l'heure (mêmes formules que ThyHorizon). La nuit, ciel étoilé et faible clair de lune.
- Touche **H** (test) : avance d'une heure ; **Maj + H** recule. Le décalage s'affiche en bas à gauche.
- Météo réelle d'Open-Meteo (gratuit, sans compte), relue toutes les 15 minutes : nuages dessinés dans le ciel selon la couverture, pluie ou neige autour du joueur, brouillard, vent dans l'herbe, les arbres et l'eau, houle réelle (hauteur, période, direction) mesurée au large de Trébeurden.
- Sans réseau, une météo simulée par défaut s'applique (signalée à l'écran).
- Ligne météo en bas à gauche : heure locale du lieu avec son fuseau (« 4 h 19 (UTC+1) », donné par Open-Meteo, heure d'été comprise ; « ≈ » estimé par la longitude en attendant), temps universel (TU), température, vent, nuages, pluie, houle (0.25.2).

### 0.5.1 : retouches météo et herbe
- Ciel couvert : plus d'étoiles ni de soleil visibles à travers, aube grise à peine teintée au lieu de brune.
- Nuit moins noire : clair de lune et ciel nocturne un peu plus lumineux.
- Lever et coucher du soleil plus justes (équation du temps : environ 10 minutes d'écart en décembre).
- Herbe plus claire et plus fournie (7 brins par touffe), sans brins noirs vus de dos.

### 0.6.0 : monde réel autour de Lannion
- Le terrain n'est plus une île inventée : c'est le vrai relief autour de Lannion, téléchargé pendant le jeu depuis les « Terrain Tiles » d'AWS (gratuites, sans compte). Environ 12 m entre deux points près du joueur, 100 m pour l'horizon. Seules de petites bosses de 1,5 m sont inventées.
- Les tuiles sont gardées sur le disque (`%APPDATA%\Godot\app_userdata\GodHorizon\tuiles`) : une zone déjà visitée remarche hors ligne.
- Sans réseau et sans tuile en cache : relief de secours (grille mondiale de 18 km, reprise de ThyHorizon) avec un détail inventé.
- Terrain chargé par morceaux de 256 m jusqu'à environ 2 km, plus fin près du joueur ; nappe lointaine de 24 km pour l'horizon.
- Départ au centre de Lannion, regard vers le nord. Position (latitude, longitude) affichée en bas à gauche.
- Arbres plantés morceau par morceau jusqu'à environ 900 m ; herbe posée sur le relief réel.

### 0.7.0 : boussole
- Bandeau de boussole en haut au centre : les directions (N en rouge, NE, E…) défilent quand tu tournes, le trait jaune montre où tu regardes, avec l'angle en degrés dessous (0° = nord, 90° = est).
- La ligne du bas dit si le sol vient du « relief réel » (tuiles téléchargées) ou du « relief de secours ».

### 0.8.0 : carte et téléportation (outil de test)
- Touche **M** : carte du relief réel (mer en bleu, terre du vert au blanc des sommets, ombrage), avec les grandes villes. Les villes moyennes apparaissent en zoomant, puis le Trégor et quelques lieux de test (Mont Blanc, Dune du Pilat, Étretat…).
- Molette : zoom (de l'Europe à environ 15 m par point). Glisser : déplacer. Une flèche rouge montre où tu es et où tu regardes.
- Clic sur une ville ou n'importe où à terre : téléportation. Le lieu devient le nouveau centre du monde : le relief, le soleil et la météo sont ceux du lieu. Un clic en pleine mer est refusé ; si la ville est au bord de l'eau, tu es posé sur la terre la plus proche.
- La carte utilise les mêmes tuiles que le terrain : la première ouverture d'une zone demande Internet, ensuite elle est gardée sur le disque.

### 0.9.0 : pluie, neige, tempête et gouttes sur l'écran
- Touche **T** : météo de test, dans l'ordre réelle → pluie → neige → tempête → réelle. Le ciel change en quelques secondes. La ligne du bas affiche « MÉTÉO DE TEST ».
- Gouttes sur l'objectif : elles apparaissent, font loupe, certaines glissent, puis sèchent en une douzaine de secondes. Plus nombreuses en regardant vers le ciel ou face au vent. Flocons qui fondent sur l'écran quand il neige.
- Tempête : vent d'ouest à 20 m/s avec rafales à 32 m/s (herbe et arbres secoués par à-coups), forte pluie inclinée, ciel sombre, houle de 5,5 m, éclairs toutes les 4 à 15 secondes.
- Météo réelle : les rafales et l'orage viennent aussi d'Open-Meteo (affichés sur la ligne du bas).
- Pas encore de son (ni pluie ni tonnerre).

### 0.10.0 : sol réel (OpenStreetMap)
- Forêts, champs, prés, landes, villes, routes, chemins, haies, rivières et lacs viennent d'OpenStreetMap, téléchargés pendant le jeu (service Overpass, gratuit, sans compte) par cases d'environ 3 km, puis gardés sur le disque (`%APPDATA%\Godot\app_userdata\GodHorizon\occupation`).
- Le sol prend la couleur du vrai terrain : litière en forêt, terre labourée ou culture dans les champs, bitume sur les routes, terre battue sur les chemins, eau sombre et brillante dans les rivières et lacs.
- Arbres : dans les vraies forêts (conifères si la forêt est notée « résineux »), le long des haies et du tour des champs (bocage), quelques-uns dans les prés, les parcs et en ville. Plus d'arbres sur les routes ni dans l'eau.
- Herbe : haute dans les prés et les landes, rase dans les parcs, clairsemée en forêt et dans les champs, absente des routes, chemins, plages et de l'eau.
- La ligne du bas indique « sol réel », « sol réel en chargement » ou « sol inventé (OpenStreetMap injoignable) ». Sans données, l'ancien sol inventé revient.
- Limites connues : les rivières et lacs sont peints sur le relief (pas encore de vraie surface d'eau ni de berges creusées) ; pas de bâtiments.

### 0.10.1 : bords plus doux
- Carte du sol deux fois plus fine (un point tous les 2 m) et couleurs fondues entre les points : routes, chemins, rivières et limites de champs ne font plus d'escaliers.

### 0.11.0 : rivières et lacs
- Là où OpenStreetMap place une rivière, un ruisseau, un canal ou un lac, le lit est creusé de 2 m et les berges de 0,8 m dans le relief, puis une surface d'eau plate et brillante, avec de petites rides, est posée dedans.
- Le niveau de l'eau suit le point le plus bas du relief autour : elle descend avec la vallée.
- Les morceaux de terrain construits avant l'arrivée des données d'OpenStreetMap sont reconstruits automatiquement (petit à-coup possible).
- Limites : pas encore de nage (on marche au fond), l'eau ne coule pas, les ruisseaux plus étroits que 4 m sont élargis.

### 0.12.0 : eau qui coule, vraies routes, toutes les communes, position réelle
- Carte : les 35 000 communes de France, de plus en plus nombreuses en zoomant (Lésigny, Canéjan, Le Castellet…), sans que les noms se chevauchent ; clic sur un nom pour y aller (au centre du territoire de la commune). Lieux remarquables en bleu clair.
- Carte : ta position réelle approximative (point bleu), d'après ta connexion Internet (service ipwho.is) ; touche **P** pour centrer la carte dessus, clic pour y aller. Précision : la ville de ton fournisseur d'accès, parfois à quelques dizaines de kilomètres.
- Eau : plus de plaques inclinées ni d'eau douce au bord de la mer ; le rivage est dessiné par le relief. Les rivières coulent vers l'aval (sens de tracé d'OpenStreetMap), avec des traînées claires ; les lacs restent calmes.
- Routes : la chaussée est aplanie ; les allées privées, trottoirs, escaliers et bouts de chemin de moins de 80 m sont ignorés. Les données d'OpenStreetMap sont retéléchargées une fois (nouveau format).

### 0.13.0 : nage, eau douce sans marches
- On nage dès que l'eau (mer, rivière, lac) dépasse les pieds de 1,3 m : on flotte les yeux hors de l'eau, ZQSD pour nager (Maj : plus vite), Espace pour se hisser sur la rive. « à la nage » s'affiche en bas.
- Le niveau des rivières et lacs ne dépend que de l'endroit : plus de marches entre morceaux de terrain ni de plaques qui flottent.
- Au-dessus des rivières et des lacs, la mer devient plate et calme sous l'eau douce : plus de « deuxième eau » dans la Garonne ou le Léguer.

### 0.14.0 : vraie côte
- La mer n'apparaît plus que du côté mer du trait de côte d'OpenStreetMap : un creux sous le niveau 0 à l'intérieur des terres (polder, carrière, lit de rivière) reste à sec. Valable dans les 2 km autour du joueur (la carte du sol) ; au-delà, comme avant.
- Les données OpenStreetMap sont téléchargées à nouveau une fois (nouveau format).

### 0.15.0 : le son
- Tous les sons sont fabriqués par calcul au démarrage (`synthese_sons.gd`), sans aucun fichier.
- Vent selon la force réelle et les rafales, pluie (la neige est silencieuse), tonnerre après chaque éclair avec un retard au hasard (éclair plus ou moins loin).
- Ressac quand la mer est à moins de 250 m, au rythme de la vraie houle (période et hauteur Open-Meteo).
- Rivière qui coule à moins de 60 m.
- Oiseaux le jour (plus nombreux près des forêts, haies et parcs, muets sous la pluie, le vent fort et au bord de la mer), chouette la nuit près des arbres.
- Pas selon le sol (herbe, route et ville, sable/chemin/roche, eau peu profonde) et brasse à la nage.
- Touche V : couper ou remettre le son.

### 0.16.0 : reprise au dernier endroit
- Le jeu garde ta position réelle (latitude, longitude), ta direction et le nom du lieu toutes les 10 secondes et à la fermeture (`user://sauvegarde.cfg`). Au lancement suivant, tu repars de là. Pour revenir à Lannion : carte (M).
- Dépannage : pour repartir de Lannion d'office, supprime `sauvegarde.cfg` dans `%APPDATA%\Godot\app_userdata\GodHorizon\`.

### 0.17.0 : vrais enregistrements
- Les fichiers rangés dans `sons/` (liste et sources libres dans `sons/LISEZMOI.md`) remplacent les sons calculés, un par un. Ce qui manque reste calculé.

### 0.18.0 : bâtiments réels
- Les bâtiments d'OpenStreetMap apparaissent jusqu'à environ 900 m : murs posés sur le relief réel, toit à deux pentes pour les maisons rectangulaires, plat pour les grands bâtiments et les formes compliquées.
- Hauteur notée dans OpenStreetMap, sinon 3 m par étage, sinon selon le genre (maison 7 m, garage 3 m, immeuble 13 m, église 14 m, hangar 8 m).
- Murs blanchis, granit ou crépi beige ; ardoise au nord de 46° N, tuiles rouges au sud.
- Collisions sur les bâtiments proches (moins de 400 m environ). Pas d'arbres ni d'herbe dans les maisons.
- Les données OpenStreetMap sont téléchargées à nouveau une fois (bâtiments en plus).

### 0.19.0 : vraie banque de sons, rivage adouci
- Le dossier `sons/` contient maintenant de vrais enregistrements libres (Ninja Adventure, CC0 ; Blip, Apache 2.0 ; détails dans `sons/PROVENANCE.md`) : vent, ressac, pluie, rivière, tonnerre, chouette, oiseaux, pas sur herbe, route, sable, gravier, eau, et brasse.
- Mer : le rivage s'efface en douceur dans les 60 derniers centimètres d'eau (plus de zigzags au loin, comme à Arcachon).

### 0.20.0 : villages plus vrais
- Toits en pente sur presque toutes les maisons : posés sur le rectangle qui enveloppe le contour, à deux pentes ou à quatre pentes (en croupe), avec un petit débord.
- Fenêtres à encadrement clair, volets (vert, bleu gris, blanc, bois, gris ou aucun selon la maison), portes au rez-de-chaussée, étage par étage (shader `batiment.gdshader`).
- Couleurs régionales : Bretagne (ardoise, chaux, granit), Bassin parisien et Nord (tuiles plates brunes, crépi clair, un peu d'ardoise), Sud (tuiles canal orangées, crépi ocre).
- Quartiers : le sol devient des jardins (pelouse, cours gravillonnées), avec plus d'arbres.

### 0.21.0 : eVTOL, saisons, arbres, trottoirs, murets
- **eVTOL monoplace** (`evtol.gd`), posé à côté du joueur à chaque arrivée. **E** pour monter ou descendre (à moins de 4,5 m). En vol : Z Q S D penchent l'engin (il avance du côté où il penche), Espace monte, C descend, la souris tourne, Maj penche plus. Physique simple : la poussée tient l'altitude, l'inclinaison donne l'accélération, l'air freine. Vitesses d'un vrai monoplace (Jetson One) : ~100 km/h, ~125 km/h avec Maj, montée 6 m/s. Sans pilote en l'air, il se pose seul. Bourdonnement des moteurs calculé.
- **Saisons** (`saisons.gd`, réglées par `ambiance.gd`) : feuilles jeunes au printemps, jaunes et rousses à l'automne (chaque arbre à son rythme), ramilles nues l'hiver, herbe plus terne l'hiver. Suivent la vraie date et la latitude (hémisphère sud inversé).
- **Arbres** : feuillage bosselé (plus de boules lisses), branches, deux formes de feuillus (rond, élancé), ombre sous le houppier.
- **Ciel moins voilé** : brume nettement allégée par temps sec, nuages en relief même par ciel couvert.
- **Pas** plus discrets et moins fréquents.
- **Trottoirs et bordures** le long des rues de quartier (`highway=residential|living_street`), dessinés au sol : aucun coût de géométrie.
- **Murets et clôtures** d'OpenStreetMap (`barrier=wall|retaining_wall|fence`), en 3D jusqu'à ~900 m, dans le même maillage que les bâtiments ; on s'y cogne près du joueur. Cache OSM `v5` (tout est retéléchargé une fois).

### 0.22.0 : vraie Lune, vraies étoiles
- **Étoiles** : les 9 096 étoiles du catalogue de Yale (toutes celles visibles à l'œil nu), à leur vraie place selon l'heure, la date et le lieu, avec leur éclat et leur couleur (Bételgeuse orangée, Rigel bleutée). L'étoile polaire est au nord, à la hauteur de la latitude. Elles scintillent un peu, pâlissent à l'horizon et se cachent derrière les nuages. Carte dessinée au lancement (`etoiles.gd`, `donnees/etoiles.bin`), tournée par le shader du ciel.
- **Lune** : vraie position (formules de Meeus, ~0,2°, parallaxe comprise), disque éclairé par le Soleil : la phase et le sens du croissant sont justes. Visible pâle en plein jour. Clair de lune selon la phase et la hauteur. Phase affichée en bas (« lune décroissante 30 % »).

### 0.23.0 : arbres variés, forêts denses, façades et toits
- **Arbres** : quatre formes de feuillus (rond, élancé, étalé, petit) faites de branches et de touffes, plus le sapin ; chaque arbre a sa hauteur (0,55 à 1,6 fois), sa largeur et une légère inclinaison. L'hiver, le feuillage des arbres proches se replie et laisse voir les branches (plus de taches découpées, moins coûteux) ; de loin, une forêt nue est une masse gris-brun.
- **Forêts plus denses** (environ un arbre pour 120 m² dans les bois OpenStreetMap). Au-delà de 300 m, chaque morceau montre des arbres simplifiés (quelques dizaines de triangles, sans ombre) : réglage `distance_detail` du nœud Arbres.
- **Façades** : volets roulants (coffre, tablier plus ou moins baissé ; majorité en Île-de-France), portes de garage sectionnelles, vitres qui reflètent le ciel avec un petit bois et parfois un rideau, grain du crépi, taches, soubassement, ombre sous le débord, descentes de gouttière.
- **Toits** : rangées de tuiles (bombées, décalées) ou d'ardoises, chaque tuile un peu différente, coulures de mousse ; débord de 50 cm avec dessous visible, planches de rive, cheminées (6 maisons sur 10).

### 0.24.0 : textures photographiques
- Sol, murs, toits et écorces prennent le **détail de vraies photos** (Poly Haven, CC0) : brins d'herbe, feuilles mortes, terre, grains de sable, roche, gravillons du bitume, dalles des trottoirs, crépi, tuiles canal ou plates, ardoises, écorces.
- Seul le détail de la photo est gardé (`outils/preparer_textures.py`) : les couleurs restent celles du jeu (saisons, régions), et la répétition se voit peu.
- Relief des photos (cartes de normales) sur le sol et les écorces. Les photos s'effacent entre 120 et 250 m (économie).
- Chargées au lancement dans un fil à part (environ 2 s), compressées en mémoire vidéo (~25 Mo). Dossier `textures/` (non importé par Godot : `.gdignore`), provenance dans `textures/PROVENANCE.md`.

### 0.24.1 : dessous des toits, trottoirs droits
- Sous les débords : caisson horizontal en lames (PVC clair, ou bois sur 3 maisons sur 10), rives de pignon avec leur planche ; les pignons sont à l'aplomb des murs.
- Rues et trottoirs suivent la carte au point exact : bords droits (les chemins de terre restent sinueux).

### 0.25.0 : biomes du monde
- Depuis 0.25.1, le climat **suit le joueur** : herbe, neige et feuillages changent en douceur (une trentaine de secondes) quand on passe d'un climat à l'autre ; chaque morceau de 256 m plante ses arbres et bâtit ses maisons selon son propre climat.
- Le climat du lieu vient de la **carte de Köppen-Geiger** (Rubel et al. 2016, 3 km, `donnees/climat.bin`). Il s'affiche dans la ligne du bas (« climat tempéré océanique (Cfb) »).
- **Arbres** : plus ou moins nombreux (désert, steppe, toundra, tropiques), part de sapins (taïga, montagne, Méditerranée), **palmiers** (tropiques, oasis, côtes chaudes), arbres toujours verts sous les tropiques et en Méditerranée, plus aucun arbre au-dessus de la **limite des arbres** (selon la latitude : ~1 800 m en Bretagne, ~4 000 m dans l'Himalaya).
- **Herbe** : couleur du climat (vert profond, vert-gris, paille…), jaunie l'été dans les climats à été sec, rare dans les déserts ; alpages jusqu'à 300 m au-dessus des arbres, roche au-dessus.
- **Neige au sol** : neiges éternelles selon la latitude, qui descendent l'hiver (vers 1 000 m dans les Alpes) ; partout en hiver dans les pays froids (Canada, Scandinavie, Russie).
- **Maisons** hors de France : tropiques (pastels, tôle ou tuiles, toits peu pentus), désert (terre crue, toits-terrasses), Amérique du Nord (bardage clair, bardeaux gris), pays froids (bois rouge ou jaune, toits sombres). Moins de volets hors d'Europe.

### 0.26.0 : la neige tient au sol
- Quand il neige, le sol, l'herbe et les toits blanchissent par plaques qui s'étendent : tout est blanc après une dizaine de minutes de neige moyenne (plus vite sous une forte chute). Au-dessus de 1 °C la neige fond lentement (plus vite sous la pluie).
- La neige réellement au sol (Open-Meteo, `snow_depth`) est prise en compte dès le lancement : 10 cm couvrent tout.
- L'heure du bas d'écran : heure locale du lieu avec son fuseau, et temps universel (0.25.2).

### 0.27.0 : le corps du personnage
- Le joueur a un corps : mannequin humain articulé (53 os, doigts compris) et ses animations (Quaternius, Universal Animation Library, CC0), dans `modeles/personnage/` (premier modèle importé du projet).
- Vêtements et peau coloriés par `scripts/corps.gd` selon les os : veste olive, pantalon sombre, chaussures, mains et visage.
- Animations choisies d'après ce que fait le joueur : immobile, marche, petite foulée (marche du jeu à 16 km/h), sprint, saut, nage, aux commandes de l'eVTOL (mains devant soi). Leur vitesse suit la vitesse réelle.
- 1re personne : on voit son corps en baissant les yeux (tête cachée par `scripts/cacher_tete.gd`). **F** : 3e personne, caméra derrière l'épaule qui s'avance devant les murs.

### 0.28.0 : rivières sur la carte, téléportation confirmée
- La carte (M) montre fleuves, rivières et lacs (Natural Earth), de plus en plus nombreux en zoomant.
- Un clic choisit le point (cible jaune) ; un 2e clic dessus ou Entrée téléporte ; Échap annule.
- Arrivée plus rapide : le terrain se construit plus vite tant que l'écran d'attente est affiché.

### 0.29.0 : personnage réaliste
- Corps humain texturé (peau, visage, mains à cinq doigts, barbe) habillé par un shader : veste olive, pantalon sombre, chaussures brunes. Mêmes animations, reciblées sur ce corps.

### 0.30.0 : mains en 1re personne, regard libre
- Bras et mains visibles en bas de l'écran, qui suivent le regard haut-bas et se balancent en marchant.
- **Alt** maintenu : la tête tourne seule (100° de chaque côté) sans changer la direction de marche.

### 0.31.0 : plus de morceaux de tête en courant
- En 1re personne, le corps suit la caméra quand il se penche en courant.

### 0.32.0 : marche réaliste, sprint d'Usain Bolt
- Par défaut on marche comme un vrai piéton (5 km/h) ; **Maj** = sprint (44,7 km/h en 0.32.0, ramené à 32 km/h en 0.34.2).

### 0.33.0 / 0.34.0 / 0.34.1 : fluidité en ville
- Avec F3, touche 8 = cacher les maisons, touche 9 = 3D à 75 % ou pleine résolution.
- 0.34.0 : 3D à 75 % par défaut, agrandie avec netteté (AMD FSR 1) : 33 → 43 i/s en ville.
- 0.34.1 : herbe à 5 brins au lieu de 7, ombres de contact (SSAO) en qualité basse (environ 5 i/s chacun d'après les mesures).

### 0.35.0 : monuments pour se repérer
- Églises (nef à vitraux, clocher et flèche, croix), mosquées (coupole, minaret), châteaux (créneaux, tours), phares, châteaux d'eau ont leur vraie silhouette.
- Écoles, mairies (avec drapeau en France), musées, gares, hôpitaux, grandes surfaces (bandeau de couleur) ont une enseigne avec leur nom.
- Les données OpenStreetMap sont retéléchargées une fois (nouveau cache v6) : les zones déjà visitées se rechargent.

### 0.36.0 : maisons vieillies
Les maisons ne font plus neuves. Chacune est un peu usée (coulures, mousse au pied des murs et sur les toits, couleurs passées). Environ une sur deux reste « réelle », les autres prennent un style :
- médiéval (colombages, rez-de-chaussée en pierre, petits carreaux, volets de bois), surtout à moins de 250 m d'une église, d'une mairie, d'un château ou d'un musée ;
- post-apocalyptique (vitres cassées, fenêtres condamnées par des planches, suie, rouille, toits percés), surtout près des grandes surfaces et des grands bâtiments.

### 0.37.0 : éclairage de nuit
- Lampadaires le long des rues en ville, d'après OpenStreetMap : modernes en général, lanternes à l'ancienne dans les vieux centres, mâts penchés et lampes éteintes ou qui clignotent près des zones commerciales. Ils s'allument au coucher du soleil et éclairent vraiment la rue autour de toi.
- Fenêtres allumées la nuit, plus nombreuses le soir qu'au milieu de la nuit (heure locale). Les vitraux des églises s'éclairent le soir.
- L : lampe torche.

### 0.38.0 : mobilier urbain
- Rues de quartier : voitures garées le long du trottoir, poubelles, bancs. Dans les vieux centres, moins de voitures et quelques charrettes et tonneaux. Près des zones commerciales, voitures abandonnées (rouillées, brûlées, sans roues, de travers), bancs cassés, poubelles renversées.
- Routes de campagne : poteaux électriques en bois et leurs fils.
- Panneaux routiers au bout des routes en ville.
- On ne traverse plus les voitures ni les bancs. Touche 0 (essai) : sans mobilier ni lampadaires.

### 0.39.0 : vie animale
- Oiseaux en vol selon le lieu, l'heure, la saison et la météo : mouettes au-dessus de la côte, corbeaux qui traversent la campagne, nuées d'étourneaux au crépuscule l'hiver, chauves-souris les nuits douces. Personne ne vole pendant une tempête.
- Troupeaux dans les prés : vaches (Pie Noir, Prim'Holstein, Normande), moutons (plutôt sur les pentes et en hauteur), chevaux.
- Cris d'animaux : ajoute `mouette_1.ogg`, `corbeau_1.ogg`, `vache_1.ogg`, `mouton_1.ogg`, `cheval_1.ogg`… dans `sons/` (voir `sons/LISEZMOI.md`) ; sans fichier, ils restent muets.

### 0.39.2 : voyant de connexion
Un rond en bas à gauche dit d'où vient la météo : vert = météo et mer réelles ; orange = mer simulée, connexion perdue (avec l'âge de la dernière météo reçue) ou météo de test ; rouge = météo simulée, avec la cause ; gris = en attente de la première réponse.

### 0.39.3 : rivages sans plaques en escalier
Près des côtes, le relief des tuiles passe parfois sous le niveau de la mer côté terre : la mer y était effacée et laissait des plaques brunes en escalier. La terre ferme ne descend plus sous 30 cm.

### 0.40.0 : mer réaliste
- Vraies houles (principale et secondaire) et mer du vent d'Open-Meteo Marine, chacune avec sa hauteur, sa période et sa direction : 5 vagues de Gerstner qui changent en douceur.
- Écume : moutons quand le vent dépasse 4 à 5 m/s, brisants là où le fond remonte (les vagues se cambrent et déferlent), écume au bord ; elle dérive avec le courant réel.
- Marée réelle (niveau horaire, suivi par la touche H) : la mer monte et descend, les estuaires suivent, le sable reste mouillé sous la dernière marée haute, l'estran découvert montre sable et rochers à algues.
- À la nage en mer, le courant emporte le joueur.
- Ligne météo : hauteur et période de la mer, température de l'eau, marée (↑ montante, ↓ descendante), courant en nœuds.
- Limite : la marée d'Open-Meteo est un modèle mondial, peu précis tout près de la côte (quelques dizaines de cm à 1 m d'écart possibles).

### 0.41.0 : côtes et tempêtes
- Plages en pente douce : le relief est refait près de la mer d'après la distance au trait de côte d'OpenStreetMap (limite des plus hautes mers, posée à la hauteur de la marée haute du lieu). Sable : estran à 2 %, haut de plage vers la dune. Rochers ou quais : pente plus forte, avec des blocs. Une falaise du relief réel reste une falaise. Plus de marches ni de trous au bord de l'eau.
- Les morceaux près du joueur attendent le sol réel et la marée avant d'être construits (25 s au plus) : la côte ne change plus de forme sous les yeux.
- Écume en dentelle : filaments qui s'épaississent en nappe trouée, brisants qui naissent sur la crête et s'effacent derrière, frange qui monte et descend avec chaque vague, traînées dans le sens du vent en tempête.
- Touche G : houle grossie ×1,5, ×2,5, ×4 (Maj + G pour revenir). Tempête de test (T) plus forte.
- Grosse mer (plus de 3 m) : vagues scélérates de temps en temps, un groupe de vagues deux fois plus hautes qui traverse la mer.

### 0.42.0 : vagues des côtes, rouleaux, embruns, couleur de l'eau
- Près des côtes, chaque houle « sent le fond » : ses crêtes tournent pour arriver parallèles au rivage (réfraction), elle raccourcit, ralentit et grandit, puis déferle quand elle atteint environ 0,8 fois la profondeur. Une côte abritée de la houle reste calme. Période et direction viennent toujours d'Open-Meteo (houles et mer du vent).
- Rouleaux : juste avant de casser, la crête se creuse et se jette en avant. La mer est plus finement découpée près du joueur pour les dessiner.
- Embruns : gouttes projetées par les vagues qui déferlent, et arrachées aux crêtes par vent fort, emportées par le vent.
- Couleur et transparence de l'eau selon la région et la température de l'eau (Bretagne bleu-vert, Méditerranée bleu limpide, mers chaudes turquoise, mer du Nord trouble), troublée par la tempête.

### 0.43.0 : voilier habitable, étape 1 (extérieur)
- Ketch de 13 m en acier, à la façon de Joshua (coque pointue aux deux bouts, quille longue, beaupré), avec des idées prises aux croiseurs récents : rouf bas à hublots ronds, timonerie vitrée, cockpit à bancs de teck et puits, barre franche, filières, grand mât de 15 m et artimon de 10,5 m, voiles ferlées sous taud, génois et trinquette enroulés. Modèle original, entièrement fabriqué par script.
- Textures photo : acier peint avec coulures de rouille, pont en lattes de teck grisé, bois verni ; antifouling et bande de flottaison selon la hauteur.
- Au mouillage devant la plage de Saint-Guirec (Ploumanac'h), par environ 17 m de fond : le bateau évite face au vent réel au bout de 30 m de chaîne, avec une lente embardée, et suit la houle réelle (monte, descend, tangue et roule avec les vagues qu'on voit).
- On part à bord à chaque lancement (essai). On marche partout sur le pont, on monte sur les bancs et le pont sans sauter (marches de 45 cm au plus), les filières retiennent. Touche B : retour à bord.
- Ctrl maintenu : s'accroupir. La vue 3e personne passe de F à O.

### 0.43.1 : roue de barre, accroupi bloqué
- Roue de barre de 90 cm sur piédestal avec compas, à l'arrière du cockpit, à la place de la barre franche.
- Double appui sur Ctrl : on reste accroupi sans tenir la touche ; un appui pour se relever.

### 0.44.0 : inventaire, étape 1
- Charte de l'interface « Brume » (choisie parmi 3 maquettes) : panneaux sombres semi-transparents, texte crème, ambre pour la sélection ; polices libres Barlow Condensed (titres), Barlow (texte), JetBrains Mono (chiffres).
- Tab ouvre l'inventaire sans mettre le jeu en pause (on peut marcher, la souris sert à ranger). Trois panneaux : équipement (tête, torse, jambes, pieds, dos, mains), sac à dos en grille de 8 × 6 cases où chaque objet prend sa place, détail de l'objet choisi. Poids porté affiché (25 kg sans gêne).
- Ceinture de 5 objets à portée de main, visible en bas de l'écran ; touches 1 à 5 pour s'en servir.
- Gestes : glisser-déposer (place libre en vert, prise en rouge), R tourne l'objet tenu, déposer sur un tas du même objet les réunit, Maj + clic range vite (sac ↔ ceinture ou équipement), double clic utilise, clic droit ouvre un menu (manger, boire, remplir, partager le tas, jeter).
- Affaires de départ : vêtements, sac de toile, couteau, gourde (0,6 L), lampe, pain, hachette, pommes, cèpes, corde, briquet, bûches, silex, bandages, carte. La gourde se remplit au bord d'une rivière ou d'un lac, pas à la mer.
- L'inventaire est gardé dans `user://inventaire.cfg` à chaque changement. Pour repartir des affaires de départ : supprimer ce fichier (dans `%APPDATA%\Godot\app_userdata\GodHorizon`).
- Les essais de rendu (F3) passent sur Alt + chiffre.
- Pas encore : faim et soif (manger et boire ne font qu'un message), lenteur quand on porte trop, objets laissés par terre, icônes dessinées.

### 0.45.0 : voilier habitable, étape 2 (intérieur)
- Descente à l'arrière de la timonerie : capot coulissant et panneaux de porte. Touche F en regardant la porte : ouvrir ou fermer (fermée au départ). On enjambe le seuil et on descend une échelle raide de quatre marches : en avançant vers le haut de l'échelle, on la monte.
- Timonerie : cuisine en L à bâbord (réchaud, évier, étagère), table à cartes à tribord (carte marine, siège, tableau électrique et radio).
- Carré : deux banquettes à coussins bleus, table à rebords sur pied, équipets, lampe à pétrole ; épontille du grand mât.
- Toilettes à tribord (cuvette, lavabo), porte basse vers la cabine avant (s'accroupir) : couchette en V, une marche plus haut.
- Sous le pont arrière : capot moteur à tribord, cabine arrière à bâbord (couchette de quart qui s'enfonce sous le banc du cockpit, rideau). On y va accroupi.
- Vue de dedans, la coque est doublée de lattes de bois clair et le dessous du pont fait un plafond crème. Le jour entre par les hublots et les vitres ; la lumière du ciel est réduite à l'intérieur.
- Trois lampes chaudes avec ombres (carré, timonerie, cabine avant), allumées seulement quand on est à moins de 25 m. Interrupteur au tableau électrique de la table à cartes (F).
- La mer n'est plus dessinée dans la coque.
- On se baisse tout seul quand la tête bute sur un linteau bas alors qu'accroupi on passerait (porte de la cabine avant, bord du capot, dessous du pont arrière), et on se relève dès qu'il y a la place. Une marche se monte aussi sous un plafond bas.
- Pour qu'on puisse passer : le mât d'artimon recule de 26 cm, la porte de descente s'élargit à 90 cm, la bôme du grand mât est plus courte (3,70 m) et plus haute, plancher à 38 cm sous la flottaison (1,94 m sous le rouf).

### 0.45.1 : fluidité (mesurée sur le portable de Thierry)
- Moteur physique Jolt (fourni avec Godot) à la place du moteur d'origine : un essai de déplacement contre la coque du voilier coûtait 1 ms (jusqu'à 45 ms par pas de physique, d'où des images de 0,2 à 0,4 s à bord) ; avec Jolt, 16 fois moins.
- Le relief n'est plus construit 30 ms d'un bloc quand on entre dans un nouveau morceau (seulement à l'écran d'attente) ; maillage, collision, eau, maisons et animaux commencent chacun sur une image neuve.
- « Se baisser tout seul » seulement à bord et contre un obstacle plus haut que la tête accroupie : en courant dehors, le personnage s'accroupissait tout seul.
- Lampes de la cabine (avec ombres, 4 ms par image) allumées seulement la nuit.

## Sources des données et des modèles
- Personnage : Quaternius, Universal Base Characters et Universal Animation Library (CC0), voir `modeles/personnage/PROVENANCE.md`.
- Rivières et lacs de la carte : Natural Earth (domaine public), préparés par `outils/preparer_hydro.py`.
- Climats : carte de Köppen-Geiger (Rubel et al. 2016) via le paquet kgcpy (BSD), voir `donnees/CLIMAT-LICENCE.txt` ; recodée par `outils/preparer_climat.py`.
- `donnees/relief.bin` : relief mondial de secours (ETOPO, NOAA, domaine public), voir `donnees/RELIEF-LICENCE.txt`.
- Tuiles d'altitude : Terrain Tiles sur AWS (SRTM, GMTED, ETOPO1, EU-DEM…), téléchargées pendant le jeu.
- Météo : Open-Meteo (CC BY 4.0).
- Textures : Poly Haven (CC0), voir `textures/PROVENANCE.md`.
- Étoiles : Yale Bright Star Catalog, 5e édition (Hoffleit et Warren, NASA ADC, domaine public), via le dépôt GitHub brettonw/YaleBrightStarCatalog ; converti par `outils/preparer_etoiles.py`.
- Communes : `donnees/communes.txt` (nom, centre, population), préparé par `outils/preparer_communes.py` à partir des contours IGN Admin Express (dépôt gregoiredavid/france-geojson) et des populations INSEE (@etalab/decoupage-administratif), Licence ouverte.
- Position réelle approximative : ipwho.is (adresse IP).
- Polices de l'interface : Barlow et Barlow Condensed (Jeremy Tribby), JetBrains Mono (JetBrains), licence SIL Open Font License, voir `polices/OFL-*.txt`.
- Occupation du sol : © contributeurs OpenStreetMap, licence ODbL (https://www.openstreetmap.org/copyright), lue par le service Overpass.

## Dépannage

- **`git pull` refuse car des fichiers sont modifiés** : Godot réécrit parfois des fichiers à l'ouverture (`.tscn`, fichiers `.uid`). Si tu n'as rien modifié toi-même : `git stash` puis `git pull`.
- **Écran noir ou erreur « Vulkan »** : dans Godot, menu **Projet > Paramètres du projet > Rendu > Moteur de rendu**, choisis **gl_compatibility**, redémarre l'éditeur, et dis-le-moi (l'eau devra alors être adaptée).
- **Le jeu rame depuis la 0.3.0** : dans l'éditeur, clique sur le nœud **Herbe**, puis dans l'inspecteur à droite baisse **Nombre Cote** de 120 à 80. Dis-moi si ça suffit.
- **Le jeu rame depuis la 0.4.0** : la brume volumétrique est l'effet le plus coûteux. Dans l'éditeur : nœud **Ambiance**, puis dans l'inspecteur **Environment > Volumetric Fog**, décoche **Enabled**, et dis-moi combien d'i/s tu gagnes.
- **La ligne météo dit « météo simulée » en permanence** : le jeu n'arrive pas à joindre Open-Meteo (pare-feu, pas d'Internet). Lance le jeu avec `Godot_v4.7.2-stable_win64_console.exe` et envoie-moi les messages de la fenêtre noire.
- **Le chargement reste bloqué sur « Chargement du relief réel »** : les tuiles n'arrivent pas (pas d'Internet ?). Le relief de secours doit prendre le relais après 20 secondes ; sinon, lance le jeu avec la version `_console.exe` de Godot et envoie-moi les messages.
- **Petits à-coups en marchant** : c'est la construction des morceaux de terrain (environ 50 ms chacun) et de l'horizon tous les 2 km. Connu, à améliorer.
- **Pas de forêts ni de routes (« sol inventé »)** : le service Overpass n'a pas répondu (il est parfois surchargé). Relance plus tard : chaque case est réessayée 3 fois puis abandonnée jusqu'au prochain lancement.
- **Le jeu rame** : note les images par seconde affichées en bas à gauche et envoie-les-moi.

## Feuille de route : refonte en greybox (décidée le 2026-12-05)

**But du jeu** : un monde parallèle au monde réel (même relief, même heure, même météo, mêmes saisons) où s'évader et se bâtir son monde à soi. Références : Wurm, Oblivion, Skyrim, Minecraft, Medieval Dynasty.

**Méthode** : greybox (formes simples et grises, fonctionnel avant joli), une passe de beauté après chaque jalon, toute nouvelle idée notée dans « Plus tard » au lieu d'être codée tout de suite.

**L'ancien jeu (0.1 à 0.45.1)** est gardé tel quel sur la branche `archive-0.45` (étiquette `v0.45.1`). Pour y revenir : `git checkout archive-0.45` ; pour revenir au nouveau : `git checkout main`. On y reprend les morceaux utiles au fur et à mesure.

**Choix de base**
- Monde entier, téléportation par la carte ; départ et base à Canéjan (Gironde, 44,76 N ; 0,64 O).
- Temps réel et météo réelle, avec repli simulé ou extrapolé hors ligne : le jeu doit marcher sans internet.
- Console de test sur la touche ² (avancer ou accélérer le temps, changer la météo, couper le réseau, se téléporter).
- Menu sur Échap (reprendre, carte, réglages, sauvegarder, quitter).
- Sauvegarde des seules modifications du monde (ce qu'on coupe, bâtit, plante), par case ; le relief réel reste calculé.
- Le monde vit pendant l'absence : au chargement, le jeu rattrape le temps écoulé (cultures, repousse).

**Organisation du code en couches** : noyau sans affichage (temps, astres, météo, climat, relief, sol) ; monde greybox (affiche le noyau) ; joueur ; persistance ; interface (menu, console, écran, inventaire) ; jeu (un fichier par système : survie, récolte…).

**Jalons**
- [ ] J0 Base propre (1.0.0) : squelette en couches, menu Échap, console ², sauvegarde.
- [ ] J1 Monde greybox : relief réel (tuiles Terrarium zoom 13, secours ETOPO), mer plate, sol en aplats de couleur, arbres et maisons en boîtes, hors ligne vérifié.
- [ ] J2 Temps et ciel : soleil et lune réels, météo réelle ou simulée, saisons et biomes, commandes de console.
- [ ] J3 Survivre une nuit : jauges faim/soif/fatigue, ramasser, remplir la gourde, feu et cuisson, dormir dans un abri (saut jusqu'au matin), objectifs à l'écran.
- [ ] J4 Récolte et artisanat.
- [ ] J5 Construction.
- [ ] J6 Agriculture.
- [ ] Ensuite : faune, PNJ, couche JdR.

**Plus tard** : relief IGN RGE ALTI 1 m autour du joueur (France), voilier et navigation, annexe, froid et vêtements mouillés, blessures et soins, pêche et chasse, multijoueur en petit cercle, passes de beauté (mer à vagues, maisons détaillées, herbe, textures photo, personnage animé : voir la branche d'archive).
