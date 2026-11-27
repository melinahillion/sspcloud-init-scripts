#!/bin/bash
# install_opencode.sh — v3 : OpenCode + configuration opencode-onyxia, prêt à l'emploi
#
# Ce que fait ce script, au démarrage du service :
#   1. lance le script d'init officiel d'opencode-onyxia, à une version figée :
#      il installe OpenCode et la configuration (agents, skills, commandes),
#      après avoir vérifié l'intégrité du téléchargement ;
#   2. récupère la clé d'API llm.lab dans le Vault SSPCloud ;
#   3. rend tout cela actif dans chaque nouveau terminal (.bashrc) ;
#   4. vérifie que la passerelle llm.lab répond ;
#   5. regarde si une version plus récente d'opencode-onyxia est publiée,
#      et te prévient dans le terminal le cas échéant.
#
# ---------------------------------------------------------------------------
# PRÉREQUIS (une seule fois) : ranger la clé d'API llm.lab dans le Vault
# ---------------------------------------------------------------------------
#   1. Sur https://llm.lab.sspcloud.fr : Settings → Account → API Keys,
#      crée une clé (elle commence par « sk- »).
#   2. Sur https://datalab.sspcloud.fr, « Mes secrets » : crée un secret nommé
#      exactement « llmlab », à la racine de ton espace (ou adapte SECRET_NAME).
#   3. Ajoute-lui une variable :
#          clé    : LLM_LAB_API_KEY
#          valeur : la clé copiée à l'étape 1
#
# Le script ne contient aucun secret : il peut être publié sur GitHub sans risque.
#
# Version d'opencode-onyxia : lue dans le fichier « opencode-onyxia.version »
# de ce dépôt (un seul endroit à modifier pour toutes les briques).
# Variable optionnelle : OPENCODE_ONYXIA_VERSION=<v> pour forcer une autre version.

set -u

# ---------------------------------------------------------------------------
# 0. Réglages — à adapter si besoin
# ---------------------------------------------------------------------------
USER_HOME="/home/onyxia"
SECRET_NAME="llmlab"                               # nom du secret dans « Mes secrets »
LLM_BASE_URL="https://llm.lab.sspcloud.fr/api/v1"
BASE_URL="https://raw.githubusercontent.com/melinahillion/sspcloud-init-scripts/main"

# Version figée d'opencode-onyxia, lue dans opencode-onyxia.version.
# VERSION_SECOURS ne sert que si ce fichier est injoignable : inutile de la
# mettre à jour.
VERSION_SECOURS="v1.0.0"
if [ -z "${OPENCODE_ONYXIA_VERSION:-}" ]; then
  OPENCODE_ONYXIA_VERSION=$(curl -fsSL --max-time 15 "$BASE_URL/opencode-onyxia.version" 2>/dev/null | tr -d '[:space:]')
fi
VERSION="${OPENCODE_ONYXIA_VERSION:-$VERSION_SECOURS}"

DEPOT="InseeFrLab/opencode-onyxia"
OPENCODE_DIR="$USER_HOME/.config/opencode"
KEY_FILE="$OPENCODE_DIR/.llm_api_key"
AVIS_MAJ="$USER_HOME/.cache/opencode-onyxia-mise-a-jour.txt"
BASHRC="$USER_HOME/.bashrc"

echo "=== [OpenCode] Installation (v3) ==="
echo "[contexte] utilisateur : $(id -un) (uid $(id -u))"

# Exécute une commande sous l'identité onyxia, même si le script tourne en root.
en_onyxia() {
  if [ "$(id -u)" = "0" ]; then
    su onyxia -s /bin/bash -c "$1"
  else
    bash -c "$1"
  fi
}

# ---------------------------------------------------------------------------
# 1. OpenCode + configuration, via le script officiel (version figée)
# ---------------------------------------------------------------------------
echo ""
echo "[1/5] OpenCode + opencode-onyxia $VERSION (script officiel)..."
# Le script officiel est lui aussi pris à la version figée, pas sur « main ».
REF_SCRIPT="$VERSION"; [ "$VERSION" = "latest" ] && REF_SCRIPT="main"

TMP_INIT="$(mktemp)"
if curl -fsSL --max-time 60 \
     "https://raw.githubusercontent.com/$DEPOT/$REF_SCRIPT/onyxia-init.sh" -o "$TMP_INIT" \
   && [ -s "$TMP_INIT" ]; then
  chmod 644 "$TMP_INIT"
  en_onyxia "bash '$TMP_INIT' --version $VERSION"
  echo "  (détail : ~/.cache/opencode-onyxia-init.log)"
else
  echo "  ÉCHEC : script officiel introuvable pour la version $VERSION"
fi
rm -f "$TMP_INIT"

OPENCODE_BIN=""
for candidat in "$USER_HOME/.opencode/bin/opencode" "$USER_HOME/.local/bin/opencode"; do
  [ -x "$candidat" ] && OPENCODE_BIN="$candidat" && break
done

# ---------------------------------------------------------------------------
# 2. Clé d'API llm.lab depuis le Vault
# ---------------------------------------------------------------------------
echo ""
echo "[2/5] Récupération de la clé llm.lab dans le Vault..."
mkdir -p "$OPENCODE_DIR"
CLE=""

if [ -n "${LLM_LAB_API_KEY:-}" ]; then
  CLE="$LLM_LAB_API_KEY"
  echo "  clé déjà présente dans l'environnement"
elif [ -n "${VAULT_ADDR:-}" ] && [ -n "${VAULT_TOKEN:-}" ] && [ -n "${VAULT_TOP_DIR:-}" ]; then
  CLE=$(curl -fsS --max-time 15 -H "X-Vault-Token: $VAULT_TOKEN" \
      "$VAULT_ADDR/v1/${VAULT_MOUNT:-onyxia-kv}/data/$VAULT_TOP_DIR/$SECRET_NAME" \
      2>/dev/null \
    | python3 -c "
import json, sys
try:
    print(json.load(sys.stdin)['data']['data'].get('LLM_LAB_API_KEY', '').strip())
except Exception:
    pass
" 2>/dev/null)
  if [ -n "$CLE" ]; then
    echo "  clé lue dans le secret « $SECRET_NAME »"
  else
    echo "  clé introuvable : vérifier le secret « $SECRET_NAME » et la clé LLM_LAB_API_KEY"
  fi
else
  echo "  variables Vault absentes : la clé ne peut pas être lue"
fi

if [ -n "$CLE" ]; then
  printf '%s' "$CLE" > "$KEY_FILE"
  chmod 600 "$KEY_FILE"
fi

# ---------------------------------------------------------------------------
# 3. Terminal : adresse et clé dans chaque nouveau terminal (.bashrc)
#    OpenCode attend les noms OPENAI_* (llm.lab parle le même « langage »
#    que l'API OpenAI) : on y recopie donc LLM_LAB_API_KEY.
# ---------------------------------------------------------------------------
echo ""
echo "[3/5] Configuration du terminal..."
if ! grep -q '>>> opencode >>>' "$BASHRC" 2>/dev/null; then
  cat >> "$BASHRC" <<EOF

# >>> opencode >>>
export PATH="\$HOME/.opencode/bin:\$HOME/.local/bin:\$PATH"
export OPENAI_BASE_URL="$LLM_BASE_URL"
if [ -r "\$HOME/.config/opencode/.llm_api_key" ]; then
  export OPENAI_API_KEY="\$(cat "\$HOME/.config/opencode/.llm_api_key")"
fi
# <<< opencode <<<
EOF
  echo "  .bashrc complété"
else
  echo "  .bashrc déjà configuré"
fi
# Avis de mise à jour affiché à l'ouverture d'un terminal (bloc commun à
# install_opencode.sh et install_skills_claude.sh, posé une seule fois)
if ! grep -q '>>> avis opencode-onyxia >>>' "$BASHRC" 2>/dev/null; then
  cat >> "$BASHRC" <<'EOF'

# >>> avis opencode-onyxia >>>
[ -r "$HOME/.cache/opencode-onyxia-mise-a-jour.txt" ] && cat "$HOME/.cache/opencode-onyxia-mise-a-jour.txt"
# <<< avis opencode-onyxia <<<
EOF
fi

# ---------------------------------------------------------------------------
# 4. Vérification de la passerelle (informatif)
# ---------------------------------------------------------------------------
echo ""
echo "[4/5] Test de la passerelle llm.lab..."
if [ -n "$CLE" ]; then
  CODE=$(curl -s -o /dev/null -w "%{http_code}" --max-time 15 \
    -H "Authorization: Bearer $CLE" "$LLM_BASE_URL/models")
  case "$CODE" in
    200) echo "  OK : la passerelle répond et la clé est acceptée" ;;
    401|403) echo "  clé refusée (code $CODE) : la régénérer sur llm.lab" ;;
    *) echo "  réponse inattendue (code $CODE) : vérifier LLM_BASE_URL" ;;
  esac
else
  echo "  ignoré (pas de clé)"
fi

# ---------------------------------------------------------------------------
# 5. Une version plus récente est-elle publiée ?
# ---------------------------------------------------------------------------
echo ""
echo "[5/5] Recherche d'une nouvelle version d'opencode-onyxia..."
mkdir -p "$(dirname "$AVIS_MAJ")"
rm -f "$AVIS_MAJ"
DERNIERE=$(git ls-remote --tags --refs "https://github.com/$DEPOT.git" 'v*' 2>/dev/null \
  | sed 's#.*refs/tags/##' | sort -V | tail -n1)
if [ -z "$DERNIERE" ]; then
  echo "  impossible de vérifier (réseau ?)"
elif [ "$VERSION" = "latest" ] || [ "$DERNIERE" = "$VERSION" ]; then
  echo "  à jour ($DERNIERE)"
else
  {
    echo "[opencode-onyxia] Nouvelle version disponible : $DERNIERE (tu utilises $VERSION)."
    echo "  Nouveautés : https://github.com/$DEPOT/releases"
    echo "  Pour l'adopter : modifier opencode-onyxia.version dans sspcloud-init-scripts"
  } > "$AVIS_MAJ"
  echo "  $DERNIERE disponible (tu utilises $VERSION) — avis affiché dans le terminal"
fi

# Droits : tout doit appartenir à onyxia
if [ "$(id -u)" = "0" ]; then
  chown -R onyxia:onyxia "$USER_HOME/.config" "$USER_HOME/.cache" "$BASHRC" 2>/dev/null || true
  [ -d "$USER_HOME/.opencode" ] && chown -R onyxia:onyxia "$USER_HOME/.opencode"
fi

# ---------------------------------------------------------------------------
# Bilan
# ---------------------------------------------------------------------------
echo ""
if [ -n "$OPENCODE_BIN" ] && [ -s "$KEY_FILE" ]; then
  echo "[OpenCode] Prêt : ouvre un NOUVEAU terminal, va dans ton dépôt et tape « opencode »."
elif [ -n "$OPENCODE_BIN" ]; then
  echo "[OpenCode] Installé, mais sans clé : créer le secret « $SECRET_NAME » puis relancer."
else
  echo "[OpenCode] Installation incomplète : relire les messages ci-dessus."
fi
echo "=== [OpenCode] Fin ==="
