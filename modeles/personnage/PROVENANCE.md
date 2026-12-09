# Personnage

Tout est de Quaternius (https://quaternius.com), licence **CC0 1.0** (voir `LICENCE.txt`).

- Corps : « Superhero_Male » des **Universal Base Characters** (version gratuite), avec ses textures
  (`T_Superhero_Male_*`, yeux, barbe). Copie prise sur github.com/RTheoGH/Projet_VR
  (dossier « Universal Base Characters[Standard]/Godot »).
- Animations : 42 animations de la **Universal Animation Library** (version gratuite « Unreal-Godot »,
  fichier UAL1_Standard.glb, mêmes noms d'os que le corps), copie prise sur github.com/clintcan/3d-fighter.
- Assemblés par `outils/preparer_personnage.py` (animations reciblées sur le corps, zones des habits
  dans la couleur des points, textures secondaires réduites à 1024). Les habits sont peints par
  `shaders/personnage.gdshader`.
