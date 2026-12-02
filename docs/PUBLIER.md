# Publier une version de Phare

Phare se télécharge sur GitHub (DMG) et se met à jour avec [Sparkle](https://sparkle-project.org) 2.10.1 :
chaque jour, l'app lit `appcast.xml`, joint à la dernière release
(`https://github.com/PhHrt/phare/releases/latest/download/appcast.xml`), et propose la nouvelle version.
Une mise à jour n'est installée que si elle est signée avec la clé privée EdDSA du projet.

## Une seule fois : la clé de signature

1. Télécharger les outils de Sparkle 2.10.1 (`Sparkle-2.10.1.tar.xz` sur la page des releases de
   sparkle-project/Sparkle) et les décompresser hors du dépôt.
2. `bin/generate_keys` : crée la clé dans le trousseau de session et affiche la clé **publique**.
3. Mettre cette clé publique dans `Resources/Info.plist` :
   `<key>SUPublicEDKey</key><string>…</string>`. Sans elle, Sparkle reste éteint (pas de menu, pas d'erreur).
4. Faire une copie de secours de la clé **privée** (`bin/generate_keys -x cle-privee-phare.txt`) et la ranger à
   l'abri (gestionnaire de mots de passe). Perdue, plus aucune mise à jour ne pourra être proposée aux
   installations existantes. Ne jamais la mettre dans le dépôt.

## À chaque version

```bash
SPARKLE_BIN=/chemin/vers/Sparkle-2.10.1/bin scripts/publish-release.sh 1.0.0
```

Construit `build/release/1.0.0/` : le DMG universel signé (version et numéro de build fixés) et `appcast.xml`.
Rien ne part tant qu'on n'ajoute pas `--publish` (avec `PHARE_NOTES=notes.md` pour les notes de version),
qui crée la release GitHub `v1.0.0` avec le DMG et l'appcast.

## Tester une mise à jour sans rien publier

Avec une clé jetable dans un fichier (`SPARKLE_KEY_FILE`), un petit serveur local et `PHARE_FEED_URL`,
`PHARE_ED_PUBLIC_KEY`, `PHARE_DOWNLOAD_PREFIX` : construire une version de départ et une version suivante, lancer
la première, puis `scripts/island-debug.sh check-updates`. Le journal (`~/Library/Logs/Phare.log`) suit chaque
étape (« liste lue », « trouvée », « installation »). Fait le 2 décembre 2026 : 0.9.0 → 0.9.1 installée en quittant.
