#!/bin/sh
# Relie un hook d'agent (Claude Code, Codex, Gemini CLI) à Phare. Chaque appel envoie un signal à l'île.
# Le 2e argument nomme l'agent (codex, gemini) ; sans lui, c'est Claude Code.
#   scripts/agent-hook.sh done        # tâche terminée (hook Stop) : toast et son
#   scripts/agent-hook.sh attention   # décision attendue (hook Notification) : toast et son
#   scripts/agent-hook.sh activity    # activité en cours (PreToolUse, PostToolUse, UserPromptSubmit, Stop, Notification)
#   scripts/agent-hook.sh permission  # autorisation (PermissionRequest, 20 s max) question à choix (PreToolUse sur AskUserQuestion, 60 s) ou plan (PreToolUse sur ExitPlanMode, 120 s)
#   scripts/agent-hook.sh statusline  # ligne d'état (réglage statusLine) : relaie le quota 5 h / 7 jours à l'île
#   scripts/agent-hook.sh notice gemini  # Gemini demande une autorisation (hook Notification) : l'île prévient et ramène au terminal
# Pour `activity`, `permission` et `statusline`, le JSON du hook arrive sur l'entrée standard et est traité par scripts/*.pl.
# Voir docs/AGENT-HOOKS.md.
dir=$(dirname "$0")
case "$2" in
    codex|gemini) PHARE_AGENT=$2 ;;
    *) PHARE_AGENT=claude ;;
esac
export PHARE_AGENT
case "$1" in
    done|attention) exec /usr/bin/notifyutil -p "io.github.phhrt.phare.agent.$1" ;;
    activity)
        /usr/bin/perl "$dir/agent-activity.pl" || true
        exec /usr/bin/notifyutil -p "io.github.phhrt.phare.agent.activity" ;;
    permission|notice) exec /usr/bin/perl "$dir/agent-permission.pl" ;;
    statusline) exec /usr/bin/perl "$dir/agent-statusline.pl" ;;
    *) echo "usage: $0 done|attention|activity|permission|notice|statusline [codex|gemini]" >&2; exit 2 ;;
esac
