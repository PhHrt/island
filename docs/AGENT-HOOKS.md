# Island et les agents IA : hooks Claude Code

Island affiche ce que fait Claude Code (fichier lu ou modifié, commande lancée, décision attendue) dans la vue
ouverte, signale par un toast et un son la fin d'une tâche ou une décision attendue, et permet d'autoriser ou de
refuser une action (Bash, écriture, édition, web) depuis l'île.
Tout passe par `scripts/agent-hook.sh`, branché sur les hooks de Claude Code.

## Installation

1. Repère le chemin absolu du dépôt, par exemple `/Users/toi/island`.
2. Ajoute ceci dans `~/.claude/settings.json` (remplace le chemin partout) :

```json
{
  "hooks": {
    "UserPromptSubmit": [
      { "hooks": [ { "type": "command", "command": "/Users/toi/island/scripts/agent-hook.sh activity" } ] }
    ],
    "PreToolUse": [
      { "hooks": [ { "type": "command", "command": "/Users/toi/island/scripts/agent-hook.sh activity" } ] }
    ],
    "PermissionRequest": [
      { "matcher": "Bash|Write|Edit|MultiEdit|NotebookEdit|WebFetch",
        "hooks": [ { "type": "command", "command": "/Users/toi/island/scripts/agent-hook.sh permission", "timeout": 25 } ] }
    ],
    "PostToolUse": [
      { "hooks": [ { "type": "command", "command": "/Users/toi/island/scripts/agent-hook.sh activity" } ] }
    ],
    "Stop": [
      { "hooks": [
        { "type": "command", "command": "/Users/toi/island/scripts/agent-hook.sh done" },
        { "type": "command", "command": "/Users/toi/island/scripts/agent-hook.sh activity" }
      ] }
    ],
    "Notification": [
      { "hooks": [
        { "type": "command", "command": "/Users/toi/island/scripts/agent-hook.sh attention" },
        { "type": "command", "command": "/Users/toi/island/scripts/agent-hook.sh activity" }
      ] }
    ]
  }
}
```

3. Lance Island (ou relance-la). Réglages → « Agents IA » : alertes, son, activité.

## Autorisations depuis l'île

Le hook `permission` est branché sur `PermissionRequest`, qui ne se déclenche que lorsque Claude Code
s'apprête à demander une autorisation, pour les outils listés dans `matcher`. Il écrit une demande, et l'île
affiche une carte « Autoriser » / « Refuser » en haut de la vue ouverte. La réponse part dans la sortie du hook
(`decision.behavior` de `PermissionRequest`, voir la [doc des hooks](https://code.claude.com/docs/en/hooks)).
Ne pas le brancher sur `PreToolUse` : ce hook passe avant chaque appel d'outil, même déjà autorisé, et chaque
commande attendrait alors l'île jusqu'à 20 secondes.

- Pas de réponse en 20 secondes, île fermée ou réglage désactivé : rien n'est décidé, et Claude Code demande
  dans le terminal comme avant.
- Une autorisation donnée dans l'île remplace la demande du terminal pour cet appel seulement.
- Les lectures ne passent pas par ce hook.
- Si un outil est déjà autorisé (règle `allow`, mode automatique), Claude Code ne demande rien : l'île non plus.

## Test sans Claude Code

```bash
scripts/agent-hook.sh done
scripts/agent-hook.sh attention
echo '{"hook_event_name":"PreToolUse","tool_name":"Read","tool_input":{"file_path":"/tmp/a.swift"},"cwd":"/tmp"}' \
  | scripts/agent-hook.sh activity
```

## Ce qui est gardé, et où

- Demandes de permission : `~/Library/Application Support/Island/agent/permissions/`, une demande et une réponse
  par appel, supprimées dès qu'elles sont traitées ou expirées.

- Signaux `done` et `attention` : seulement un nom de notification, rien d'autre.
- Activité : `~/Library/Application Support/Island/agent/last-activity.json`, le dernier événement seulement.
  Le script (`scripts/agent-activity.pl`) garde le chemin du fichier, la commande Bash ou le motif de recherche
  (tronqués à 300 caractères). Il ne garde jamais le contenu écrit par Write ou Edit.
  L'île n'affiche une activité que pendant 10 minutes.
- Comme n'importe quel programme local peut envoyer ces notifications, le pire cas est un toast ou une
  activité trompeurs.

## Limites

- `Notification` se déclenche aussi quand Claude Code attend depuis un moment (inactivité), pas seulement pour
  une permission.
- Seule la dernière activité est gardée : pas d'historique.
- Codex n'est pas encore branché.
- La carte de permission n'a pas de compte à rebours visible ; elle disparaît après 20 secondes.
- L'activité n'apparaît que dans la vue ouverte ; la vue compacte reste inchangée.
