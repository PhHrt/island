# Phare et les agents IA : hooks Claude Code, Codex et Gemini CLI

Phare affiche ce que fait Claude Code (fichier lu ou modifié, commande lancée, décision attendue) dans la vue
ouverte, signale par un toast et un son la fin d'une tâche ou une décision attendue, et permet d'autoriser ou de
refuser une action (Bash, écriture, édition, web) ou répondre à ses questions à choix depuis l'île.
Tout passe par `scripts/agent-hook.sh`, branché sur les hooks de Claude Code.

Codex et Gemini CLI se branchent de la même façon (voir « Codex » et « Gemini CLI » plus bas). Le plus simple :
Réglages › Agents IA, une ligne par agent avec son bouton Connecter. Chaque session porte dans l'île une pastille
de couleur et le nom de son agent.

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
      { "hooks": [ { "type": "command", "command": "/Users/toi/island/scripts/agent-hook.sh activity" } ] },
      { "matcher": "AskUserQuestion|ExitPlanMode",
        "hooks": [ { "type": "command", "command": "/Users/toi/island/scripts/agent-hook.sh permission", "timeout": 130 } ] }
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
    "SessionEnd": [
      { "hooks": [ { "type": "command", "command": "/Users/toi/island/scripts/agent-hook.sh activity" } ] }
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

3. Lance Phare (ou relance-la). Réglages → « Agents IA » : alertes, son, activité.

## Plusieurs sessions

L'île ouverte montre jusqu'à 4 sessions Claude Code, une ligne chacune : décisions attendues d'abord, puis
travail en cours, puis tâches terminées. Une session disparaît 10 minutes après son dernier signal (1 heure si
elle attend une décision), ou tout de suite à `SessionEnd`.

Un clic sur une ligne ramène à la session :
- **app Claude** (onglet Code) : ouvre la session elle-même (`claude://claude.ai/epitaxy/<session>`) ;
- **Terminal** et **iTerm2** : sélectionne l'onglet qui porte la session (via son tty) et met sa fenêtre devant.
  macOS demande une fois l'autorisation « Automatisation » pour Phare ;
- **autres apps** (VS Code, Ghostty, Warp…) : met l'app au premier plan.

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

## Questions à choix depuis l'île

Quand Claude Code pose une question à choix (outil `AskUserQuestion`), le même hook `permission`, branché sur
`PreToolUse` avec le matcher `AskUserQuestion` (et seulement lui), montre la question et ses choix en haut de
l'île ouverte. Un clic sur un choix répond ; plusieurs questions défilent l'une après l'autre ; un choix multiple
se valide avec « Valider ». La réponse part dans la sortie du hook : `permissionDecision: "allow"` et
`updatedInput` avec les questions telles quelles et `answers` (texte de la question → libellé choisi, libellés
séparés par « , » pour un choix multiple), comme le décrit la
[doc des hooks](https://code.claude.com/docs/en/hooks) (« Tools that require user interaction »).

- « Terminal » rend la main tout de suite : Claude Code pose la question dans le terminal.
- Sans réponse en 60 secondes (compte à rebours sur la carte), île fermée ou réglage désactivé : rien n'est
  répondu et la question passe dans le terminal. Pendant ce délai, le terminal n'affiche pas la question.
- `AskUserQuestion` n'existe pas dans les sous-agents de Claude Code.

## Quota Claude (5 heures et 7 jours)

Claude Code ne transmet le quota d'abonnement (Pro, Max) qu'au script de sa ligne d'état, dans `rate_limits`
(voir la [doc de la ligne d'état](https://code.claude.com/docs/en/statusline)). Pour l'afficher dans l'île, ajoute
dans `~/.claude/settings.json`, au même niveau que `"hooks"` :

```json
"statusLine": { "type": "command", "command": "/Users/toi/island/scripts/agent-hook.sh statusline" }
```

Le script (`scripts/agent-statusline.pl`) écrit les pourcentages et les heures de remise à zéro dans
`~/Library/Application Support/Phare/agent/usage.json`, prévient l'île, et affiche dans Claude Code une ligne
courte : modèle, dossier, `5 h 23 % · 7 j 41 %`.

- Les chiffres n'arrivent qu'après la première réponse d'une session, et seulement pour un abonnement Pro / Max.
- Seul `claude` dans un terminal lance la ligne d'état : les sessions de l'app Claude (onglet Code) ne la lancent
  pas, elles ne mettent donc pas le quota à jour.
- L'île garde le dernier relevé ; une fenêtre dont l'heure de remise à zéro est passée disparaît.
- Alerte sous l'encoche à 80 % et 95 % de la fenêtre de 5 heures (réglable).
- Si tu as déjà une ligne d'état, garde-la et appelle aussi le script : seule une ligne d'état est possible.

## Relire le plan avant de l'accepter

En mode plan, quand Claude Code propose son plan (outil `ExitPlanMode`), le même hook `permission`, sur `PreToolUse`
avec le matcher `ExitPlanMode`, montre le plan dans l'île : titres, listes, code, à faire défiler.

- « Accepter » renvoie `permissionDecision: "allow"` avec l'entrée de l'outil telle quelle (`plan`, `planFilePath`),
  comme le demande la [doc des hooks](https://code.claude.com/docs/en/hooks) (« Tools that require user interaction »).
- « Continuer à planifier » ouvre un champ pour une remarque (facultative) ; le hook répond
  `permissionDecision: "deny"` et la remarque part dans `permissionDecisionReason`, que Claude reçoit.
- « Terminal », ou 120 secondes sans réponse : Claude Code demande lui-même, comme avant.
- La doc ne dit pas dans quel mode d'autorisation la session continue après une acceptation par un hook.

## Codex

Phare écrit ses hooks dans `~/.codex/hooks.json` (les hooks de Codex sont actifs par défaut ;
`[features] hooks = false` dans `~/.codex/config.toml` les coupe). Chaque commande se termine par `codex` :

| Événement Codex | Action |
| --- | --- |
| `UserPromptSubmit`, `PreToolUse`, `PostToolUse`, `SessionEnd` | `activity codex` |
| `PermissionRequest` | `permission codex` (25 s) : Autoriser ou Refuser dans l'île, même réponse que Claude Code |
| `Stop` | `done codex` puis `activity codex` |

Codex n'a ni questions à choix, ni plan, ni ligne d'état : pas de quota dans l'île.

## Gemini CLI

Phare écrit ses hooks dans `~/.gemini/settings.json` (délais en millisecondes, chaque hook nommé `phare-…`) :

| Événement Gemini | Action |
| --- | --- |
| `BeforeAgent`, `BeforeTool`, `AfterTool`, `SessionEnd` | `activity gemini` |
| `AfterAgent` | `done gemini` puis `activity gemini` |
| `Notification` | `notice gemini` puis `activity gemini` |

Le hook `Notification` de Gemini ne permet pas de répondre. Pour une demande d'autorisation
(`notification_type` = `ToolPermission`), l'île s'ouvre sur « Gemini attend ton accord », avec « Ouvrir le
terminal » (retour à la session) ou « Ignorer ». L'alerte disparaît dès que Gemini reprend (outil suivant, fin
du tour) et au plus tard après deux minutes.

## Test sans Claude Code

```bash
scripts/agent-hook.sh done
scripts/agent-hook.sh attention
echo '{"session_id":"essai","hook_event_name":"PreToolUse","tool_name":"Read","tool_input":{"file_path":"/tmp/a.swift"},"cwd":"/tmp"}' \
  | scripts/agent-hook.sh activity
echo '{"session_id":"g1","hook_event_name":"Notification","notification_type":"ToolPermission","details":{"type":"exec","command":"npm test"},"cwd":"/tmp"}' \
  | scripts/agent-hook.sh notice gemini
```

## Ce qui est gardé, et où

- Demandes de permission : `~/Library/Application Support/Phare/agent/permissions/`, une demande et une réponse
  par appel, supprimées dès qu'elles sont traitées ou expirées.

- Signaux `done` et `attention` : seulement un nom de notification, rien d'autre.
- Activité : `~/Library/Application Support/Phare/agent/sessions/<session>.json`, le dernier événement de
  chaque session. Le script (`scripts/agent-activity.pl`) garde le chemin du fichier, la commande Bash ou le motif
  de recherche (tronqués à 300 caractères), et de quoi revenir à la session : identifiant de la session dans l'app
  Claude, app hôte, terminal (tty). Il ne garde jamais le contenu écrit par Write ou Edit. Le fichier est supprimé
  à `SessionEnd`, sinon au bout d'un jour.
- Comme n'importe quel programme local peut envoyer ces notifications, le pire cas est un toast ou une
  activité trompeurs.

## Limites

- `Notification` se déclenche aussi quand Claude Code attend depuis un moment (inactivité), pas seulement pour
  une permission.
- Seul le dernier événement de chaque session est gardé : pas d'historique.
- Gemini CLI : on ne peut pas répondre depuis l'île, seulement y revenir.
- La carte d'autorisation n'a pas de compte à rebours visible ; elle disparaît après 20 secondes.
- La réponse libre (« Autre ») d'une question n'est pas proposée dans l'île : utiliser « Terminal ».
- L'activité n'apparaît que dans la vue ouverte ; la vue compacte reste inchangée.
