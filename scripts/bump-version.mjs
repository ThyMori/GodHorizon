#!/usr/bin/env node
// Incrémente la version du jeu d'un coup dans project.godot et CHANGELOG.md.
// Utilisation (dans un terminal, à la racine du dépôt) :
//   node scripts/bump-version.mjs patch "Correction de ..."   -> 0.1.0 devient 0.1.1
//   node scripts/bump-version.mjs minor "Ajout de ..."        -> 0.1.1 devient 0.2.0
//   node scripts/bump-version.mjs major "Refonte ..."         -> 0.2.0 devient 1.0.0
//   node scripts/bump-version.mjs --check                     -> vérifie que tout concorde
import { readFileSync, writeFileSync } from 'node:fs'; // lecture et écriture de fichiers

const PROJET = 'project.godot';   // fichier où Godot lit la version
const JOURNAL = 'CHANGELOG.md';   // historique des versions
const MOTIF = /config\/version="(\d+)\.(\d+)\.(\d+)"/; // repère la ligne de version

const projet = readFileSync(PROJET, 'utf8');            // contenu de project.godot
const trouve = projet.match(MOTIF);                     // cherche la version
if (!trouve) throw new Error(`Version introuvable dans ${PROJET}`);
const actuelle = trouve.slice(1, 4).map(Number);        // [x, y, z] en nombres
const journal = readFileSync(JOURNAL, 'utf8');          // contenu du CHANGELOG
const derniere = (journal.match(/^## \[(\d+\.\d+\.\d+)\]/m) || [])[1]; // première version listée

const [, , niveau, ...mots] = process.argv;             // arguments de la commande
if (niveau === '--check') {                             // simple vérification
  const v = actuelle.join('.');
  if (v !== derniere) {                                 // incohérence : on le signale
    console.error(`Incohérent : ${PROJET} = ${v}, ${JOURNAL} = ${derniere}`);
    process.exit(1);
  }
  console.log(`OK : version ${v}`);
  process.exit(0);
}

let [x, y, z] = actuelle;                                // décompose la version
if (niveau === 'major') { x += 1; y = 0; z = 0; }        // changement majeur
else if (niveau === 'minor') { y += 1; z = 0; }          // nouvelle fonction
else if (niveau === 'patch') { z += 1; }                 // correction
else { console.error('Niveau attendu : patch, minor, major ou --check'); process.exit(1); }
const nouvelle = `${x}.${y}.${z}`;                        // nouvelle version en texte
const message = mots.join(' ') || 'À compléter';         // description du changement
const date = new Date().toISOString().slice(0, 10);      // date du jour, AAAA-MM-JJ

writeFileSync(PROJET, projet.replace(MOTIF, `config/version="${nouvelle}"`)); // met à jour Godot
const entree = `## [${nouvelle}] - ${date}\n\n- ${message}\n\n`;               // nouvelle entrée
const position = journal.search(/^## \[/m);                                   // avant la plus récente
const misAJour = position === -1 ? journal + '\n' + entree
  : journal.slice(0, position) + entree + journal.slice(position);
writeFileSync(JOURNAL, misAJour);                                             // enregistre le CHANGELOG
console.log(`Version ${actuelle.join('.')} -> ${nouvelle}`);
