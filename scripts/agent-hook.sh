#!/bin/sh
# Relie un hook de Claude Code à Island. Chaque appel envoie un signal à l'île.
#   scripts/agent-hook.sh done       # tâche terminée (hook Stop) : toast et son
#   scripts/agent-hook.sh attention  # décision attendue (hook Notification) : toast et son
#   scripts/agent-hook.sh activity   # activité en cours (PreToolUse, PostToolUse, UserPromptSubmit, Stop, Notification)
# Pour `activity`, le JSON du hook arrive sur l'entrée standard et est résumé par scripts/agent-activity.pl.
# Voir docs/AGENT-HOOKS.md.
dir=$(dirname "$0")
case "$1" in
    done|attention) exec /usr/bin/notifyutil -p "dev.island.agent.$1" ;;
    activity)
        /usr/bin/perl "$dir/agent-activity.pl" || true
        exec /usr/bin/notifyutil -p "dev.island.agent.activity" ;;
    *) echo "usage: $0 done|attention|activity" >&2; exit 2 ;;
esac
