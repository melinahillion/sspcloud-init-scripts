# sspcloud-init-scripts

Scripts d'initialisation pour mes services [SSP Cloud](https://datalab.sspcloud.fr)
(Onyxia) : installation d'un assistant de code au choix (**Claude Code** et/ou
**OpenCode** avec la configuration
[opencode-onyxia](https://github.com/InseeFrLab/opencode-onyxia)), configuration
Git multi-forges, et clonage automatique du dépôt de travail.

---

## Principe

Onyxia n'accepte qu'**une** URL de script d'initialisation par service. Ce dépôt
fournit donc un **orchestrateur** (`init.sh`) qui télécharge et exécute les
briques, ce qui permet de garder des morceaux séparés et réutilisables. Un
argument indique à `init.sh` quels outils installer.

```
Champ « script d'initialisation » d'Onyxia  (+ argument : claude, opencode…)
        │  (curl au démarrage)
        ▼
    init.sh
        ├──► install_claude.sh         Claude Code (abonnement Anthropic)
        ├──► install_opencode.sh       OpenCode + opencode-onyxia (modèles llm.lab)
        ├──► install_skills_claude.sh  skills d'opencode-onyxia → Claude Code
        └──► setup_git.sh              config Git + clonage du dépôt (toujours)
                    └──► git-credential-vault   (helper installé dans ~/.local/bin)
```

## Contenu

| Fichier | Rôle |
|---|---|
| `init.sh` | Orchestrateur : **la seule URL à fournir à Onyxia** |
| `install_claude.sh` | Installe Claude Code et le connecte à l'abonnement (token lu dans Vault) |
| `install_opencode.sh` | Installe OpenCode et la configuration opencode-onyxia, branche les modèles llm.lab |
| `install_skills_claude.sh` | Copie les skills d'opencode-onyxia dans `~/.claude/skills` pour Claude Code |
| `opencode-onyxia.version` | Version d'opencode-onyxia utilisée par les deux briques précédentes |
| `setup_git.sh` | Configure Git, installe le helper, clone le dépôt du service |
| `git-credential-vault` | Helper d'identifiants : trouve le bon token selon la forge |

---

## Installation

### 1. Préparer les secrets dans Vault

SSP Cloud → **Mon compte → Mes secrets**.

**Pour Git**, crée les clés dont tu as besoin :

| Clé | Nécessaire pour | Portée recommandée du token |
|---|---|---|
| `GITHUB_TOKEN` | pousser / cloner sur GitHub | `repo` uniquement |
| `GITLAB_TOKEN` | pousser / cloner sur GitLab.com | `write_repository` |
| `GITLAB_INSEE_TOKEN` | instance GitLab interne | `write_repository` |
| `GITLAB_SSPCLOUD_TOKEN` | GitLab du SSP Cloud (`git.lab.sspcloud.fr`) | `write_repository` |
| `GIT_NAME` | *(optionnel)* surcharger le nom d'auteur | — |
| `GIT_EMAIL` | *(optionnel)* surcharger l'email d'auteur | — |

**Pour les assistants de code**, deux secrets dédiés, à la racine de ton espace :

| Secret | Clé | Nécessaire pour | Comment l'obtenir |
|---|---|---|---|
| `claude` | `CLAUDE_CODE_OAUTH_TOKEN` | Claude Code | `claude setup-token` (détail en tête de `install_claude.sh`) |
| `llmlab` | `LLM_LAB_API_KEY` | OpenCode | [llm.lab.sspcloud.fr](https://llm.lab.sspcloud.fr) → Settings → Account → API Keys |

Tu n'as besoin que du secret correspondant aux outils que tu utilises.

### 2. Configurer le service Onyxia

Au lancement d'un service (VSCode, Jupyter…) :

| Onglet | Champ | Valeur |
|---|---|---|
| Init | script d'initialisation | `https://raw.githubusercontent.com/melinahillion/sspcloud-init-scripts/refs/heads/main/init.sh` |
| Init | arguments | l'outil voulu : `claude`, `opencode`… (voir ci-dessous) |
| Vault | chemin du secret | le chemin copié depuis « Mes secrets » |
| Git | URL du dépôt | ex. `https://github.com/melinahillion/Assistant.git` |
| Git | token | **laisser vide** (le helper s'en charge) |

Puis **enregistre la configuration** (favoris Onyxia) : tout sera pré-rempli aux
prochains lancements, il n'y aura plus rien à ressaisir.

> Le champ Vault est le plus souvent oublié. S'il est vide, la variable
> `VAULT_RELATIVE_PATH` reste vide et aucun secret n'est injecté.

### 3. Choisir ses outils

L'argument du script décide de ce qui est installé :

| Argument | Ce qui est installé |
|---|---|
| *(vide)* ou `claude` | Claude Code — **choix par défaut** |
| `opencode` | OpenCode + configuration opencode-onyxia (agents, skills, commandes, modèles llm.lab) |
| `claude+opencode` | Les deux outils, chacun avec sa propre configuration |
| `skills4claude` | Claude Code + les skills d'opencode-onyxia (S3, Vault, MLflow, Quarto…), **sans** OpenCode |
| `aucun` | Aucun assistant de code |

La configuration Git (`setup_git.sh`) est faite dans tous les cas.

**Le plus pratique** : enregistrer un favori Onyxia par usage, chacun avec son
argument (par exemple « VSCode + Claude », « VSCode + OpenCode »,
« VSCode + Claude et OpenCode »). Au lancement, on clique sur le bon favori.

Bon à savoir :

- `claude+opencode` s'écrit avec un `+` et non un `&` : dans un terminal, `&`
  a un sens particulier (lancer une commande en arrière-plan). Les variantes
  `claude-opencode` et `claude&opencode` sont tout de même acceptées.
- `skills4claude` ne copie que les **skills** : pas les agents, prompts ni
  permissions d'OpenCode, que Claude Code ne sait pas lire.
- **Si le champ « arguments » n'existe pas** sur ton service, deux replis :
  - créer dans Vault une clé `AGENT_CODE` (valeur : `opencode`, par exemple).
    Elle sert de choix par défaut à **tous** les services qui utilisent ce
    secret ;
  - ou changer la valeur par défaut directement dans `init.sh`, ligne
    `AGENT="${1:-${AGENT_CODE:-claude}}"`.

### 4. Vérifier après démarrage

Attendre la fin de l'initialisation (ligne `INIT SSPCLOUD : FIN` dans l'onglet
**Logs**), puis ouvrir un **nouveau** terminal : un terminal ouvert avant la
fin n'a pas lu le `.bashrc` complété (sinon : `source ~/.bashrc`).

```bash
# Assistants de code (selon ce que tu as choisi)
claude --version
opencode --version
ls ~/.claude/skills                # skills4claude : les skills sont-elles là ?

# Git : le helper est-il installé et actif ?
ls -l ~/.local/bin/git-credential-vault
git config --get credential.helper

# Le dépôt a-t-il été cloné automatiquement ?
ls ~/work/

# Test réel : doit passer sans rien demander
cd ~/work/<mon-depot> && git pull
```

Pour vérifier une variable sans jamais afficher sa valeur :

```bash
echo ${#GITHUB_TOKEN}      # affiche la longueur, pas le contenu
echo ${#OPENAI_API_KEY}    # clé llm.lab, telle que l'utilise OpenCode
```

### 5. Utiliser l'assistant

Depuis un nouveau terminal, se placer dans son dépôt et lancer l'outil :

```bash
cd ~/work/<mon-depot>
claude          # ou : opencode
```

Avec OpenCode, la session démarre sur l'agent `plan` ; la touche **Tab** passe à
`build`.

---

## Ajouter un outil en cours de route

Le script d'init ne s'exécute **qu'au démarrage** du service. Pour ajouter un
outil à un service déjà lancé (par exemple OpenCode dans un service lancé avec
`claude`), on relance **seulement la brique voulue** depuis un terminal :

```bash
BRIQUE=install_opencode.sh        # ou install_claude.sh, install_skills_claude.sh
curl -fsSL "https://raw.githubusercontent.com/melinahillion/sspcloud-init-scripts/main/$BRIQUE" -o "/tmp/$BRIQUE"
bash "/tmp/$BRIQUE"
source ~/.bashrc
```

| Pour ajouter… | Brique à relancer |
|---|---|
| OpenCode | `install_opencode.sh` |
| Claude Code | `install_claude.sh` |
| les skills Onyxia dans Claude Code | `install_skills_claude.sh` |

Précautions :

- **Ne pas relancer `init.sh` en entier** : il referait aussi la configuration
  Git et tenterait de recloner le dépôt.
- Les briques fonctionnent aussi sans droits root : elles détectent qu'elles
  tournent déjà sous l'identité `onyxia`.
- La clé llm.lab ou le token Claude sont lus dans Vault depuis le terminal. Si la
  brique affiche « clé introuvable », exporter la valeur pour la session puis
  relancer la brique :
  `export LLM_LAB_API_KEY=...` (ou `export CLAUDE_CODE_OAUTH_TOKEN=...`).
- Ajouter un outil ne retire pas l'autre : rien n'est désinstallé, on passe de
  l'un à l'autre en tapant `claude` ou `opencode`.

---

## Version d'opencode-onyxia

`install_opencode.sh` et `install_skills_claude.sh` n'installent pas la dernière
version d'opencode-onyxia, mais celle écrite dans le fichier
**`opencode-onyxia.version`** (par exemple `v1.0.0`).

Pourquoi figer la version : les scripts d'init tournent en root à chaque
démarrage et récupèrent du contenu d'un dépôt qui n'est pas le mien. Avec une
version figée, rien ne change sans que je l'aie décidé, deux services lancés à
quelques jours d'écart ont la même configuration, et une éventuelle modification
défectueuse ou malveillante du dépôt n'arrive pas automatiquement chez moi.

**Pour ne pas oublier de mettre à jour** : à chaque démarrage, les briques
vérifient s'il existe une version plus récente. Si oui, un avis s'affiche à
chaque ouverture de terminal :

```
[opencode-onyxia] Nouvelle version disponible : v1.1.0 (tu utilises v1.0.0).
  Nouveautés : https://github.com/InseeFrLab/opencode-onyxia/releases
```

Pour l'adopter : lire les nouveautés, puis remplacer la version dans
`opencode-onyxia.version` et pousser. Les services lancés ensuite l'utiliseront.

Variantes :

- `latest` dans `opencode-onyxia.version` : toujours la dernière version publiée
  (plus de contrôle, plus d'avis) ;
- `OPENCODE_ONYXIA_VERSION=v1.0.0` (variable d'environnement, ou clé Vault) :
  forcer une version pour un service sans toucher au fichier.

---

## Comment fonctionne `git-credential-vault`

Git dispose d'un mécanisme d'extension pour l'authentification : quand il a
besoin d'identifiants, il lance le programme désigné par `credential.helper`,
lui écrit `host=github.com` sur l'entrée standard, et attend `username=…` et
`password=…` sur la sortie standard.

Notre helper exploite ce mécanisme :

1. il lit le **domaine** demandé par Git ;
2. il en déduit quelle clé chercher (`github.com` → `GITHUB_TOKEN`, etc.) ;
3. il cherche la valeur d'abord dans les **variables d'environnement**, puis, si
   elle est absente, **directement dans Vault** via `VAULT_ADDR` / `VAULT_TOKEN` ;
4. il la renvoie à Git, qui l'utilise et l'oublie.

Deux conséquences utiles :

- **un seul helper pour toutes les forges** : rien à reconfigurer selon que le
  dépôt est sur GitHub ou GitLab, le routage est automatique ;
- **ça fonctionne même si les secrets Vault ne sont pas propagés au terminal** —
  cas courant sur SSP Cloud, où les variables sont visibles par le script d'init
  (lancé en root) mais pas par les shells interactifs.

Le token n'est **jamais écrit sur disque** : il vit dans Vault et ne transite
qu'en mémoire, le temps d'une opération Git.

### Vérifier que les tokens ne sont pas expirés

```bash
git-credential-vault check                    # toutes les forges connues
git-credential-vault check git.lab.sspcloud.fr  # une seule
```

Le helper interroge l'API de chaque forge et affiche `OK`, `BIENTOT` (expire dans
moins de 14 jours), `EXPIRE` ou `INCONNU` (forge injoignable), sans jamais
afficher le token. Le code de sortie vaut 1 si un token est expiré. La
vérification est aussi lancée au démarrage par `setup_git.sh` (informatif). Un
token GitHub classique sans expiration est signalé « sans date d'expiration
connue ».

### Ajouter une forge

Dans `git-credential-vault`, complète le dictionnaire `FORGES` :

```python
FORGES = {
    "github.com":      ("x-access-token", "GITHUB_TOKEN"),
    "gitlab.com":      ("oauth2",         "GITLAB_TOKEN"),
    "ma-forge.fr":     ("oauth2",         "MA_FORGE_TOKEN"),
}
```

Puis crée la clé correspondante dans Vault. Rien d'autre à modifier.

*(Le nom d'utilisateur `x-access-token` / `oauth2` est une convention technique :
avec un token d'accès personnel, la forge ignore ce champ. Aucune donnée
personnelle n'apparaît donc dans le fichier.)*

---

## Identité Git (nom et email)

Git refuse de créer un commit sans `user.name` ni `user.email`. Le script les
récupère dans cet ordre, sans jamais les écrire en dur :

1. `GIT_USER_NAME` / `GIT_USER_MAIL` — **fournis automatiquement par Onyxia** ;
2. les clés `GIT_NAME` / `GIT_EMAIL` dans Vault, si tu veux les surcharger.

---

## Dépannage

| Symptôme | Cause probable | Correction |
|---|---|---|
| `echo ${#GITHUB_TOKEN}` → `0` mais Git fonctionne | secret non propagé au terminal | normal : le helper lit Vault directement |
| `[git-credential-vault] Aucun token trouve` | clé absente de Vault, ou nom incorrect | vérifier l'orthographe exacte de la clé |
| `Authentication failed` malgré un token valide | l'askpass de VSCode intercepte l'authentification | ouvrir un **nouveau** terminal (le `.bashrc` neutralise l'askpass) |
| `ECONNREFUSED /tmp/vscode-git-*.sock` | même cause | idem |
| Dépôt non cloné au démarrage | `GIT_REPOSITORY` non renseigné, ou token absent | remplir l'URL dans l'onglet Git ; vérifier Vault |
| `claude: command not found` ou `opencode: command not found` | terminal ouvert avant la fin de l'init, ou installation échouée | `source ~/.bashrc` ou nouveau terminal ; sinon consulter les logs |
| Claude Code redemande de se connecter | token d'abonnement expiré (≈ 1 an) | refaire `claude setup-token`, mettre à jour le secret `claude` |
| `[OpenCode] Installé, mais sans clé` | secret `llmlab` ou clé `LLM_LAB_API_KEY` absents | créer le secret, puis relancer `install_opencode.sh` |
| `clé refusée (code 401/403)` | clé llm.lab révoquée ou erronée | régénérer la clé sur llm.lab, mettre à jour Vault |
| `réponse inattendue (code …)` au test de la passerelle | adresse llm.lab incorrecte | vérifier `LLM_BASE_URL` dans `install_opencode.sh` |
| OpenCode installé sans agents ni skills | échec du script officiel opencode-onyxia | lire `~/.cache/opencode-onyxia-init.log` |
| Mauvais outil installé | argument absent ou mal orthographié | vérifier la ligne `outils choisis :` dans les logs |

### Lire les logs d'initialisation

Onglet **Logs** du service. Les briques sont balisées par leur nom :

```
############ INIT SSPCLOUD : DÉBUT ############
outils choisis : claude+opencode
---- install_claude.sh ----
---- install_opencode.sh ----
---- setup_git.sh ----
############ INIT SSPCLOUD : FIN ############
```

Le script officiel d'opencode-onyxia écrit en plus son propre journal dans
`~/.cache/opencode-onyxia-init.log`.

Les scripts n'écrasent volontairement pas les messages d'erreur : un `> /dev/null`
mal placé masque précisément l'information dont on a besoin pour diagnostiquer.

---

## Notes techniques

- **Le shebang d'un script est ignoré quand on le pipe.** `curl … | sh` exécute
  avec `sh` quoi qu'il arrive ; c'est pourquoi `init.sh` enregistre chaque brique
  puis la lance explicitement avec `bash`.
- **Les scripts d'init tournent en root.** `git config --global` écrirait alors
  dans `/root/.gitconfig` ; on cible donc explicitement le fichier de
  l'utilisateur avec `--file`, puis on rétablit les droits avec `chown`.
- **Les pods sont jetables** : la configuration est reposée à chaque démarrage,
  c'est voulu. Rien n'a besoin de persister.
- **OpenCode attend des variables nommées `OPENAI_*`** (`OPENAI_BASE_URL`,
  `OPENAI_API_KEY`), car llm.lab parle le même « langage » que l'API OpenAI.
  `install_opencode.sh` recopie donc `LLM_LAB_API_KEY` sous ce nom dans le
  `.bashrc`.
- **La confidentialité diffère selon l'outil** : OpenCode envoie le contexte aux
  modèles hébergés sur llm.lab, Claude Code aux serveurs d'Anthropic. À garder en
  tête selon la sensibilité des données manipulées.
