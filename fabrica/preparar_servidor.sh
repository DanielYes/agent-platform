#!/usr/bin/env bash
# Prepara el equipo servidor de la fábrica (Fase 0, paso 1).
#
# Verifica Python 3.10+, git y gh, revisa el hardware, configura las credenciales de
# GitHub (un token fine-grained por dueño) y clona los repos de una lista privada.
# No instala AWS CLI ni guarda credenciales de AWS.
# Es idempotente: se puede ejecutar varias veces; los repos ya clonados solo se actualizan.
#
# Uso:
#   ./preparar_servidor.sh <lista-de-repos.txt> [carpeta-destino]   # solo verifica y clona
#   ./preparar_servidor.sh --instalar <lista> [destino]             # además instala lo que falte (apt)
#
# Formato de la lista (una línea por repo; # para comentarios). La lista vive fuera de
# este repositorio, porque nombra proyectos concretos:
#   <carpeta-relativa-al-destino>  <owner/repo>
#   agent-platform                 DanielYes/agent-platform
#   miproyecto/backend             mi-org/miproyecto-backend
#
# Credenciales: archivo con permisos 600, una línea por dueño (usuario u organización):
#   <owner> <token-fine-grained>
# Ruta por defecto: ~/.config/fabrica/github-tokens (cámbiala con FABRICA_GITHUB_TOKENS).
# git elige el token según el dueño del repo; a un dueño sin token no se puede acceder,
# salvo a sus repos públicos en solo lectura. La fábrica usará el mismo archivo para
# pasarle a cada agente el GH_TOKEN del proyecto en que trabaja.

set -euo pipefail

INSTALAR=0
if [[ "${1:-}" == "--instalar" ]]; then INSTALAR=1; shift; fi
LISTA="${1:-}"
DESTINO="${2:-$HOME/proyectos}"
TOKENS="${FABRICA_GITHUB_TOKENS:-$HOME/.config/fabrica/github-tokens}"
AYUDANTE="$HOME/.local/bin/fabrica-git-credencial"

ok()    { printf '  \033[32m✔\033[0m %s\n' "$*"; }
aviso() { printf '  \033[33m!\033[0m %s\n' "$*"; }
falla() { printf '  \033[31m✘\033[0m %s\n' "$*"; FALLAS=$((FALLAS + 1)); }
FALLAS=0

if [[ -z "$LISTA" || ! -f "$LISTA" ]]; then
  echo "Uso: $0 [--instalar] <lista-de-repos.txt> [carpeta-destino]" >&2
  exit 2
fi

instalar_apt() {
  if [[ $INSTALAR -eq 1 ]] && command -v apt-get >/dev/null; then
    sudo apt-get update -qq && sudo apt-get install -y -qq "$@"
  else
    return 1
  fi
}

instalar_gh() {
  # Repositorio oficial de GitHub CLI: https://github.com/cli/cli/blob/trunk/docs/install_linux.md
  [[ $INSTALAR -eq 1 ]] && command -v apt-get >/dev/null || return 1
  sudo mkdir -p -m 755 /etc/apt/keyrings
  curl -fsSL https://cli.github.com/packages/githubcli-archive-keyring.gpg \
    | sudo tee /etc/apt/keyrings/githubcli-archive-keyring.gpg >/dev/null
  sudo chmod go+r /etc/apt/keyrings/githubcli-archive-keyring.gpg
  echo "deb [arch=$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/githubcli-archive-keyring.gpg] https://cli.github.com/packages stable main" \
    | sudo tee /etc/apt/sources.list.d/github-cli.list >/dev/null
  sudo apt-get update -qq && sudo apt-get install -y -qq gh
}

echo "1. Hardware (mínimo recomendado: 4 núcleos, 16 GB de RAM, SSD)"
NUCLEOS=$(nproc)
RAM_GB=$(awk '/MemTotal/ {printf "%d", $2/1024/1024 + 0.5}' /proc/meminfo)
DISCO_GB=$(df -BG --output=avail "$HOME" | tail -1 | tr -dc '0-9')
[[ $NUCLEOS -ge 4 ]] && ok "$NUCLEOS núcleos" || aviso "$NUCLEOS núcleos (recomendado 4 o más)"
[[ $RAM_GB -ge 15 ]] && ok "$RAM_GB GB de RAM" || aviso "$RAM_GB GB de RAM (recomendado 16 o más)"
[[ $DISCO_GB -ge 30 ]] && ok "$DISCO_GB GB libres en \$HOME" || aviso "$DISCO_GB GB libres en \$HOME (recomendado 30 o más)"
command -v systemctl >/dev/null && ok "systemd disponible (para dejar la fábrica como servicio)" \
  || aviso "sin systemd: habrá que dejar la fábrica corriendo de otra forma"

echo "2. Herramientas"
if command -v curl >/dev/null || instalar_apt curl; then ok "curl"; else falla "curl no está instalado"; fi

if command -v git >/dev/null || instalar_apt git; then ok "git $(git --version | awk '{print $3}')"
else falla "git no está instalado"; fi

PY_OK=0
if command -v python3 >/dev/null && python3 -c 'import sys; sys.exit(sys.version_info < (3, 10))'; then
  PY_OK=1
elif instalar_apt python3 python3-venv python3-pip; then
  python3 -c 'import sys; sys.exit(sys.version_info < (3, 10))' && PY_OK=1
fi
if [[ $PY_OK -eq 1 ]]; then
  ok "Python $(python3 -c 'import platform; print(platform.python_version())')"
  python3 -c 'import venv' 2>/dev/null && ok "módulo venv" \
    || { instalar_apt python3-venv && ok "módulo venv" || falla "falta python3-venv (lo necesita el Agent SDK)"; }
else
  falla "se necesita Python 3.10 o superior"
fi

if command -v gh >/dev/null || instalar_gh; then ok "gh $(gh --version | head -1 | awk '{print $3}')"
else falla "gh no está instalado (usa --instalar o https://cli.github.com)"; fi

if command -v aws >/dev/null; then
  aviso "AWS CLI está instalada. La fábrica no la usa; revisa que no haya perfiles *-prod configurados."
else
  ok "sin AWS CLI (decisión del proyecto: el servidor no guarda credenciales de AWS)"
fi

echo "3. Credenciales de GitHub ($TOKENS)"
if command -v gh >/dev/null && gh auth status >/dev/null 2>&1 && [[ -z "${GH_TOKEN:-}" ]]; then
  aviso "gh tiene una sesión iniciada: suele dar acceso a todas las organizaciones de esa cuenta."
  aviso "Si no la necesitas, ciérrala con: gh auth logout"
fi
if [[ ! -f "$TOKENS" ]]; then
  aviso "no existe el archivo de tokens: solo se podrán clonar repos públicos"
else
  if [[ "$(stat -c %a "$TOKENS")" != "600" ]]; then
    chmod 600 "$TOKENS" && aviso "permisos del archivo de tokens corregidos a 600"
  fi
  while read -r dueno token _; do
    [[ -z "${dueno:-}" || "$dueno" == \#* ]] && continue
    if [[ -z "${token:-}" ]]; then falla "$dueno: falta el token"; continue; fi
    if ! login=$(GH_TOKEN="$token" gh api user -q .login 2>/dev/null); then
      falla "$dueno: token inválido o vencido"; continue
    fi
    # `gh api user` responde aunque la organización no haya aprobado el token: se prueba
    # además el acceso al primer repo de la lista que pertenece a este dueño.
    repo=$(awk -v o="$dueno" '$1 !~ /^#/ && NF >= 2 && tolower(substr($2, 1, index($2, "/") - 1)) == tolower(o) {print $2; exit}' "$LISTA")
    if [[ -z "$repo" ]]; then
      aviso "$dueno: token válido (de $login), pero ningún repo de la lista es de este dueño"
    elif GH_TOKEN="$token" gh api "repos/$repo" --silent 2>/dev/null; then
      ok "$dueno: token válido (de $login) con acceso a $repo"
    else
      falla "$dueno: el token no ve $repo (¿pendiente de aprobación de la organización o sin ese repo?)"
    fi
  done < "$TOKENS"
  # Ayudante de credenciales de git: entrega el token del dueño del repo (primer tramo de la ruta).
  mkdir -p "$(dirname "$AYUDANTE")"
  cat > "$AYUDANTE" <<AYUDA
#!/usr/bin/env bash
# Generado por preparar_servidor.sh. Ayudante de credenciales de git para github.com.
[[ "\${1:-}" == get ]] || exit 0
host="" ruta=""
while IFS='=' read -r k v; do
  [[ -z "\$k" ]] && break
  case "\$k" in host) host="\$v" ;; path) ruta="\$v" ;; esac
done
[[ "\$host" == github.com && -n "\$ruta" ]] || exit 0
token=\$(awk -v o="\${ruta%%/*}" '\$1 !~ /^#/ && tolower(\$1) == tolower(o) {print \$2; exit}' "$TOKENS")
[[ -n "\$token" ]] || exit 0
printf 'username=x-access-token\npassword=%s\n' "\$token"
AYUDA
  chmod 700 "$AYUDANTE"
  git config --global --unset-all credential.https://github.com.helper >/dev/null 2>&1 || true
  git config --global --add credential.https://github.com.helper ""
  git config --global --add credential.https://github.com.helper "!$AYUDANTE"
  git config --global credential.https://github.com.useHttpPath true
  ok "git usa el token de cada dueño ($AYUDANTE)"
fi

echo "4. Repositorios en $DESTINO"
if [[ $FALLAS -gt 0 ]]; then
  aviso "se omite la clonación hasta resolver lo anterior"
else
  mkdir -p "$DESTINO"
  while read -r carpeta repo _; do
    [[ -z "${carpeta:-}" || "$carpeta" == \#* ]] && continue
    ruta="$DESTINO/$carpeta"
    if [[ -d "$ruta/.git" ]]; then
      GIT_TERMINAL_PROMPT=0 git -C "$ruta" fetch --quiet --all --prune && ok "$carpeta (ya existía; actualizado)" \
        || falla "$carpeta: no se pudo actualizar"
    elif [[ -e "$ruta" && -n "$(ls -A "$ruta" 2>/dev/null)" ]]; then
      falla "$carpeta: la carpeta existe y no es un repo git; revísala a mano"
    else
      mkdir -p "$(dirname "$ruta")"
      if error=$(GIT_TERMINAL_PROMPT=0 git clone --quiet "https://github.com/$repo.git" "$ruta" 2>&1); then
        ok "$carpeta ← $repo"
      else
        falla "$carpeta: no se pudo clonar $repo (¿el token de ${repo%%/*} incluye este repo?)"
        printf '      git: %s\n' "$(grep -m1 -E 'fatal|error|remote:' <<<"$error" || echo "$error" | head -1)"
      fi
    fi
  done < "$LISTA"
fi

echo
if [[ $FALLAS -eq 0 ]]; then
  echo "Listo: el servidor cumple el paso 1. Los avisos (!) no bloquean."
else
  echo "Quedan $FALLAS problemas por resolver (✘)."
  exit 1
fi
