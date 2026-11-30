#!/bin/sh
# Relie un hook de Claude Code à Island : envoie un signal à l'île, qui affiche un toast et joue un son.
#   scripts/agent-hook.sh done       # tâche terminée (hook Stop)
#   scripts/agent-hook.sh attention  # décision attendue (hook Notification)
# Le JSON que Claude Code envoie sur l'entrée standard est ignoré. Voir docs/AGENT-HOOKS.md.
case "$1" in
    done|attention) exec /usr/bin/notifyutil -p "dev.island.agent.$1" ;;
    *) echo "usage: $0 done|attention" >&2; exit 2 ;;
esac
