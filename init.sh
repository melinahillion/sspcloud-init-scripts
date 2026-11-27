#!/bin/bash
# init.sh — orchestrateur d'initialisation SSPCloud
#
# C'est la SEULE URL à fournir à Onyxia (champ « script d'initialisation ») :
#   https://raw.githubusercontent.com/melinahillion/sspcloud-init-scripts/refs/heads/main/init.sh
#
# Choix des outils — premier argument du script (champ d'arguments de l'onglet
# Init), sinon variable AGENT_CODE, sinon « claude » :
#   claude           → Claude Code
#   opencode         → OpenCode + configuration opencode-onyxia (modèles llm.lab)
#   claude+opencode  → les deux outils, chacun avec sa propre configuration
#   skills4claude    → Claude Code + les skills d'opencode-onyxia (sans OpenCode)
#   aucun            → seulement la configuration Git
#
# Chaque brique est téléchargée puis exécutée avec bash. Deux précautions :
#   - le fichier est enregistré avant d'être lancé, ce qui permet de vérifier
#     qu'il a bien été téléchargé (un « curl | bash » sur un téléchargement
#     échoué ne fait rien, sans rien dire) ;
#   - l'échec d'une brique est signalé mais n'interrompt pas les suivantes.

BASE_URL="https://raw.githubusercontent.com/melinahillion/sspcloud-init-scripts/main"
TRAVAIL="$(mktemp -d)"
AGENT="${1:-${AGENT_CODE:-claude}}"

echo "############ INIT SSPCLOUD : DÉBUT ############"
echo "utilisateur : $(id -un) (uid $(id -u))"
echo "outils choisis : $AGENT"

executer_brique() {
  local nom="$1" fichier="$TRAVAIL/$1"
  echo ""
  echo "---- $nom ----"

  if ! curl -fsSL --max-time 60 "$BASE_URL/$nom" -o "$fichier"; then
    echo "[init] ÉCHEC du téléchargement de $nom depuis $BASE_URL"
    echo "       Vérifie l'URL du dépôt et que le fichier y est bien poussé."
    return 1
  fi
  if [ ! -s "$fichier" ]; then
    echo "[init] $nom téléchargé mais vide — brique ignorée."
    return 1
  fi

  bash "$fichier"
  local code=$?
  if [ "$code" -ne 0 ]; then
    echo "[init] $nom s'est terminé avec le code $code."
  fi
  return "$code"
}

case "$AGENT" in
  claude)
    executer_brique "install_claude.sh"
    ;;
  opencode)
    executer_brique "install_opencode.sh"
    ;;
  claude+opencode|claude-opencode|"claude&opencode")
    executer_brique "install_claude.sh"
    executer_brique "install_opencode.sh"
    ;;
  skills4claude)
    executer_brique "install_claude.sh"
    executer_brique "install_skills_claude.sh"
    ;;
  aucun)
    echo "[init] aucun assistant de code installé"
    ;;
  *)
    echo "[init] choix « $AGENT » inconnu (claude | opencode | claude+opencode | skills4claude | aucun)"
    echo "       → installation de Claude Code par défaut"
    executer_brique "install_claude.sh"
    ;;
esac

executer_brique "setup_git.sh"

rm -rf "$TRAVAIL"
echo ""
echo "############ INIT SSPCLOUD : FIN ############"
