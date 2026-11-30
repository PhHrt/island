#!/bin/sh
# Relie un hook de Claude Code à Island. Chaque appel envoie un signal à l'île.
#   scripts/agent-hook.sh done        # tâche terminée (hook Stop) : toast et son
#   scripts/agent-hook.sh attention   # décision attendue (hook Notification) : toast et son
#   scripts/agent-hook.sh activity    # activité en cours (PreToolUse, PostToolUse, UserPromptSubmit, Stop, Notification)
#   scripts/agent-hook.sh permission  # autorisation (PermissionRequest, 20 s max) ou question à choix (PreToolUse sur AskUserQuestion, 60 s max)
# Pour `activity` et `permission`, le JSON du hook arrive sur l'entrée standard et est traité par scripts/*.pl.
# Voir docs/AGENT-HOOKS.md.
dir=$(dirname "$0")
case "$1" in
    done|attention) exec /usr/bin/notifyutil -p "dev.island.agent.$1" ;;
    activity)
        /usr/bin/perl "$dir/agent-activity.pl" || true
        exec /usr/bin/notifyutil -p "dev.island.agent.activity" ;;
    permission) exec /usr/bin/perl "$dir/agent-permission.pl" ;;
    *) echo "usage: $0 done|attention|activity|permission" >&2; exit 2 ;;
esac
