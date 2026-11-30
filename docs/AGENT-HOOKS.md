# Island et les agents IA : hooks Claude Code

Island affiche ce que fait Claude Code (fichier lu ou modifié, commande lancée, décision attendue) dans la vue
ouverte, et signale par un toast et un son la fin d'une tâche ou une décision attendue.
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

## Test sans Claude Code

```bash
scripts/agent-hook.sh done
scripts/agent-hook.sh attention
echo '{"hook_event_name":"PreToolUse","tool_name":"Read","tool_input":{"file_path":"/tmp/a.swift"},"cwd":"/tmp"}' \
  | scripts/agent-hook.sh activity
```

## Ce qui est gardé, et où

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
- L'activité n'apparaît que dans la vue ouverte ; la vue compacte reste inchangée.
