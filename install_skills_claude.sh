#!/bin/bash
# install_skills_claude.sh — v1 : les skills d'opencode-onyxia, pour Claude Code
#
# Ce que fait ce script :
#   1. télécharge la version figée d'opencode-onyxia (archive officielle) et
#      vérifie son intégrité ;
#   2. copie ses skills (S3, Vault, MLflow, Quarto, DuckDB…) dans
#      ~/.claude/skills, où Claude Code les trouve tout seul ;
#   3. regarde si une version plus récente est publiée et te prévient dans le
#      terminal le cas échéant.
#
# N'installe PAS OpenCode, ni ses agents, prompts ou permissions : seulement
# les skills. Claude Code lui-même est installé par install_claude.sh.
#
# Version : lue dans « opencode-onyxia.version » (même fichier que pour
# install_opencode.sh). Variable optionnelle : OPENCODE_ONYXIA_VERSION=<v>.

set -u

USER_HOME="/home/onyxia"
BASE_URL="https://raw.githubusercontent.com/melinahillion/sspcloud-init-scripts/main"
VERSION_SECOURS="v1.0.0"     # ne sert que si opencode-onyxia.version est injoignable
if [ -z "${OPENCODE_ONYXIA_VERSION:-}" ]; then
  OPENCODE_ONYXIA_VERSION=$(curl -fsSL --max-time 15 "$BASE_URL/opencode-onyxia.version" 2>/dev/null | tr -d '[:space:]')
fi
VERSION="${OPENCODE_ONYXIA_VERSION:-$VERSION_SECOURS}"

DEPOT="InseeFrLab/opencode-onyxia"
SKILLS_DIR="$USER_HOME/.claude/skills"
AVIS_MAJ="$USER_HOME/.cache/opencode-onyxia-mise-a-jour.txt"
BASHRC="$USER_HOME/.bashrc"

echo "=== [Skills Onyxia → Claude Code] Installation (v1) ==="

if [ "$VERSION" = "latest" ]; then
  URL="https://github.com/$DEPOT/releases/latest/download"
else
  URL="https://github.com/$DEPOT/releases/download/$VERSION"
fi

# ---------------------------------------------------------------------------
# 1. Téléchargement et vérification de l'archive
# ---------------------------------------------------------------------------
echo ""
echo "[1/3] Téléchargement d'opencode-onyxia $VERSION..."
TMP="$(mktemp -d)"
OK=non
if curl -fsSL --max-time 60 -o "$TMP/archive.tar.gz" "$URL/opencode-onyxia.tar.gz" \
   && curl -fsSL --max-time 30 -o "$TMP/archive.sha256" "$URL/opencode-onyxia.tar.gz.sha256"; then
  ATTENDU=$(awk '{print $1}' "$TMP/archive.sha256")
  OBTENU=$(sha256sum "$TMP/archive.tar.gz" | awk '{print $1}')
  if [ -n "$ATTENDU" ] && [ "$ATTENDU" = "$OBTENU" ]; then
    echo "  OK : archive intègre"
    OK=oui
  else
    echo "  ÉCHEC : l'archive ne correspond pas à son empreinte — rien n'est installé"
  fi
else
  echo "  ÉCHEC du téléchargement (la version $VERSION existe-t-elle ?)"
fi

# ---------------------------------------------------------------------------
# 2. Copie des skills pour Claude Code
# ---------------------------------------------------------------------------
echo ""
echo "[2/3] Copie des skills dans $SKILLS_DIR..."
if [ "$OK" = "oui" ]; then
  mkdir -p "$TMP/src" "$SKILLS_DIR"
  if tar -xzf "$TMP/archive.tar.gz" -C "$TMP/src" --strip-components=1 \
     && [ -d "$TMP/src/.opencode/skills" ]; then
    cp -rf "$TMP/src/.opencode/skills/." "$SKILLS_DIR/"
    find "$SKILLS_DIR" -type f \( -name "*.sh" -o -name "*.py" \) -path "*/scripts/*" \
      -exec chmod +x {} + 2>/dev/null || true
    NB=$(find "$TMP/src/.opencode/skills" -mindepth 1 -maxdepth 1 -type d | wc -l)
    echo "  OK : $NB skills copiées"
  else
    echo "  ÉCHEC : skills introuvables dans l'archive"
  fi
else
  echo "  ignoré"
fi
rm -rf "$TMP"

if ! [ -x "$USER_HOME/.local/bin/claude" ]; then
  echo "  (Claude Code n'est pas installé : les skills serviront dès qu'il le sera)"
fi

# ---------------------------------------------------------------------------
# 3. Une version plus récente est-elle publiée ?
# ---------------------------------------------------------------------------
echo ""
echo "[3/3] Recherche d'une nouvelle version d'opencode-onyxia..."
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

# Avis de mise à jour affiché à l'ouverture d'un terminal (bloc commun, posé une fois)
if ! grep -q '>>> avis opencode-onyxia >>>' "$BASHRC" 2>/dev/null; then
  cat >> "$BASHRC" <<'EOF'

# >>> avis opencode-onyxia >>>
[ -r "$HOME/.cache/opencode-onyxia-mise-a-jour.txt" ] && cat "$HOME/.cache/opencode-onyxia-mise-a-jour.txt"
# <<< avis opencode-onyxia <<<
EOF
fi

# Droits : tout doit appartenir à onyxia
if [ "$(id -u)" = "0" ]; then
  chown -R onyxia:onyxia "$USER_HOME/.claude" "$USER_HOME/.cache" "$BASHRC" 2>/dev/null || true
fi

echo ""
echo "=== [Skills Onyxia → Claude Code] Fin ==="
