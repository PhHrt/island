# Phare

**L'encoche de ton Mac, enfin utile.** Phare fait de l'encoche du MacBook une île vivante : musique et paroles,
prochaine réunion et rappels, sessions Claude Code, Codex et Gemini CLI (questions, plans, autorisations), étagère de fichiers, volume
et luminosité, presse-papiers, roue de conversion… Elle s'ouvre quand tu en as besoin, puis s'efface.

**[Télécharger Phare](https://github.com/PhHrt/phare/releases/latest/download/Phare.dmg)** ·
[page de Phare](https://phhrt.github.io/phare/) · gratuit, open source (MIT), sans compte, sans publicité, sans télémétrie.

*English: Phare turns your MacBook's notch into a living island — music and lyrics, your next meeting and
reminders, Claude Code, Codex and Gemini CLI sessions (questions, plans, permissions), a file shelf, volume and brightness, clipboard
history, a file conversion wheel. Free and open source, in English and French.
[Download](https://github.com/PhHrt/phare/releases/latest/download/Phare.dmg) ·
[website](https://phhrt.github.io/phare/).*

## Fonctions

| Fonction | Ce qu'elle fait |
| --- | --- |
| Île large en pages | Page Général en colonnes, réglée dans l'île (crayon) : contenu, largeur, page ; pages qui n'apparaissent que quand il se passe quelque chose |
| Lecture en cours | Pochette, titre, commandes, paroles synchronisées ([LRCLib](https://lrclib.net)) ; deux doigts sur l'île pour changer de morceau |
| Agenda et Rappels | Réunion en cours ou suivante avec compte à rebours et « Rejoindre » ; rappels du jour à cocher ; ⌥⌘I pour ajouter une tâche |
| Agents de code | Claude Code : sessions, questions à choix, plans, autorisations, quota. Codex : sessions et autorisations. Gemini CLI : sessions et alerte qui ramène au terminal. Chaque agent se branche d'un clic, avec sa pastille de couleur ([guide](docs/AGENT-HOOKS.md)) |
| Fichiers | Étagère sur l'encoche, AirDrop ; glisser un fichier puis ⇧ : roue de conversion (PDF, JPEG, Word, MP4…) |
| Volume et luminosité | Barre fluide sous l'encoche à la place de celle de macOS |
| Presse-papiers | ⌥⌘V : les 20 dernières copies, jamais les mots de passe |
| Et aussi | Égaliseur par app, Mac gardé éveillé, processeur et mémoire, prompteur sous la caméra, micro coupé d'un clic, météo, écran verrouillé |
| Langues et mises à jour | Français et anglais ; mises à jour automatiques ([Sparkle](https://sparkle-project.org)) |

## Configuration requise

- macOS 26 ou plus récent, Mac Apple Silicon ou Intel. Pensé pour les MacBook à encoche, marche aussi sans.

## Installation

1. Télécharge [Phare.dmg](https://github.com/PhHrt/phare/releases/latest/download/Phare.dmg) et glisse Phare dans Applications.
2. Phare n'est pas notarisé par Apple : au premier lancement, macOS le bloque. Réglages Système →
   Confidentialité et sécurité → « Ouvrir quand même ». Si macOS dit que l'app est « endommagée » :
   `xattr -dr com.apple.quarantine /Applications/Phare.app`.
3. L'île sort de l'encoche et te guide (fonctions, autorisations). Les mises à jour arrivent ensuite toutes seules.

**Construire depuis le code** : Xcode 27, puis `scripts/make-app.sh --install`
([guide de développement](docs/DEVELOPMENT.md), [publier une version](docs/PUBLIER.md)).

## Limites à connaître

- **API privées de macOS.** La lecture en cours (MediaRemote, via un petit helper chargé dans `/usr/bin/perl`),
  la carte d'écran verrouillé (SkyLight) et la batterie des écouteurs (propriétés non documentées d'IOBluetooth)
  ne passent pas par des API publiques. Une mise à jour de macOS peut les casser ; chacune est isolée et
  disparaît simplement sans faire planter le reste de l'app.
- **Égaliseur.** Il capte le son de l'app choisie avec les « process taps » de Core Audio et demande
  l'autorisation « Enregistrement audio système ». Sans elle, le son de l'app n'est pas modifié.
- **Interface en français uniquement** pour l'instant.
- Testé principalement sur un MacBook Apple Silicon avec encoche, macOS 27.2. Mac Intel et usage sans encoche :
  pas encore testés.

## Confidentialité

Phare ne collecte rien et n'a pas de serveur. Les seules connexions réseau :

| Vers | Quoi | Quand |
| --- | --- | --- |
| LRCLib | Titre, artiste, album et durée du morceau | Pour les paroles ; désactivable |
| Open-Meteo | Coordonnées de la ville choisie | Toutes les 15 min pour la météo ; désactivable |
| Ton iPhone (réseau local) | Fichiers que tu envoies avec Portal | Chiffré (TLS, clé échangée par QR code) |

Les paroles sont mises en cache sur le Mac. Les clés d'appairage Portal restent dans le trousseau du Mac et de
l'iPhone. L'onglet Diagnostics affiche un rapport que l'on peut copier ; il n'est envoyé nulle part.

## Développement

Construction, tests (`scripts/check.sh`), structure du code, outils de debug et prototypes de faisabilité :
[docs/DEVELOPMENT.md](docs/DEVELOPMENT.md).

## Crédits et mentions

- Paroles : [LRCLib](https://lrclib.net). Météo : [Open-Meteo](https://open-meteo.com).
- Projet indépendant, sans lien avec Apple. Mac, MacBook, iPhone, AirPods et AirPlay sont des marques d'Apple Inc.

## Licence

[MIT](LICENSE)
