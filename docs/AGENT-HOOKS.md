# Island et les agents IA : alertes des hooks Claude Code

Island peut afficher un toast et jouer un son quand Claude Code termine une tâche ou attend une décision.
Les signaux passent par `scripts/agent-hook.sh`, branché sur les hooks `Stop` et `Notification`.

## Installation

1. Repère le chemin absolu du dépôt, par exemple `/Users/toi/island`.
2. Ajoute ceci dans `~/.claude/settings.json` (remplace le chemin) :

```json
{
  "hooks": {
    "Stop": [
      { "hooks": [ { "type": "command", "command": "/Users/toi/island/scripts/agent-hook.sh done" } ] }
    ],
    "Notification": [
      { "hooks": [ { "type": "command", "command": "/Users/toi/island/scripts/agent-hook.sh attention" } ] }
    ]
  }
}
```

3. Lance Island (ou relance-la) et vérifie les réglages : section « Agents IA ».

## Test sans Claude Code

```bash
scripts/agent-hook.sh done
scripts/agent-hook.sh attention
```

## Ce qui est envoyé

Rien d'autre qu'un nom de notification (`dev.island.agent.done` ou `dev.island.agent.attention`).
Le contenu que Claude Code transmet au hook est ignoré. Comme n'importe quel programme local peut envoyer
ces notifications, le seul effet possible est un toast trompeur.

## Limites

- `Notification` se déclenche aussi quand Claude Code attend depuis un moment (inactivité). Pour ne garder
  que les demandes de permission, il faudrait un filtre sur le type de notification ; à voir selon l'usage.
- Codex n'est pas encore branché.
