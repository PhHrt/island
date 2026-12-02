#!/bin/zsh
# Commande de debug pour Phare : toggle (ouvre/ferme l'île), toast (simule un branchement), headphones (annonce la sortie audio courante).
# Nécessite `defaults write io.github.phhrt.phare debugCommands -bool YES` (désactivé par défaut pour la sécurité).
osascript -l JavaScript -e "ObjC.import('Foundation'); \$.NSDistributedNotificationCenter.defaultCenter.postNotificationNameObjectUserInfoDeliverImmediately('io.github.phhrt.phare.debug', '${1:-toggle}', \$(), true)"
