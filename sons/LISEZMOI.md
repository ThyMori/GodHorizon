# Vrais sons de GodHorizon

Le dossier contient déjà une banque complète (voir `PROVENANCE.md`). Pour remplacer un son, garde le même nom.

Chaque fichier rangé ici remplace le son fabriqué par calcul. Ce qui manque reste calculé, sauf les cris d'animaux (mouette, corbeau, vache, mouton, cheval) : sans fichier, ils restent muets.
Format conseillé : **.ogg** (.wav et .mp3 marchent aussi). Godot importe les fichiers tout seul à l'ouverture.

## Où les trouver (gratuits, sans attribution obligatoire)
- **BigSoundBank** (anciennement La Sonothèque, français, sans compte) : https://bigsoundbank.com — sons libres (CC0, voir la page « Droits »).
- **Freesound** (compte gratuit) : https://freesound.org — dans la recherche, filtre « Licence : Creative Commons 0 ».

Prends des enregistrements **sans voix ni musique**, et pour les bruits de fond, **sans événement marquant** (une boucle de 30 s à 2 min).

## Noms à donner
| Fichier | Contenu | Recherche conseillée |
|---|---|---|
| `vent.ogg` | vent continu, en campagne | wind field, vent campagne |
| `ressac.ogg` | vagues sur une plage ou des galets | waves beach, ressac |
| `pluie.ogg` | pluie régulière, dehors | rain outdoor, pluie |
| `riviere.ogg` | ruisseau ou rivière qui coule | stream, ruisseau |
| `tonnerre_1.ogg`, `tonnerre_2.ogg`… | un coup de tonnerre chacun | thunder |
| `oiseau_1.ogg`, `oiseau_2.ogg`… | un chant court chacun (merle, mésange, rouge-gorge) | blackbird, robin, bird song |
| `chouette_1.ogg`… | hulotte, la nuit | tawny owl, hulotte |
| `pas_herbe_1.ogg`… | un seul pas chacun, dans l'herbe | footstep grass |
| `pas_dur_1.ogg`… | un pas sur bitume ou pavé | footstep concrete |
| `pas_sable_1.ogg`… | un pas sur le sable | footstep sand |
| `pas_gravier_1.ogg`… | un pas sur un chemin de terre ou des cailloux | footstep gravel |
| `pas_eau_1.ogg`… | un pas dans l'eau peu profonde | footstep water, splash |
| `nage_1.ogg`… | un mouvement de brasse | swim stroke |
| `mouette_1.ogg`… | cri de goéland ou de mouette | seagull, herring gull |
| `corbeau_1.ogg`… | croassement | crow caw, rook |
| `vache_1.ogg`… | meuglement | cow moo |
| `mouton_1.ogg`… | bêlement | sheep bleat |
| `cheval_1.ogg`… | hennissement ou ébrouement | horse neigh, horse snort |

Jusqu'à 8 variantes par son court (`_1` à `_8`) : plus il y en a, moins on entend la répétition.
Un son court trop long (un fichier de 30 pas, par exemple) doit d'abord être découpé (Audacity, gratuit).
