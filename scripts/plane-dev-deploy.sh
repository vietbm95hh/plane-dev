#!/usr/bin/env bash
set -Eeuo pipefail

# Cau hinh mac dinh (co the sua tai day hoac truyen qua env / tham so CLI)
PROJECT_NAME="${PROJECT_NAME:-plane-dev}"
REMOTE_DIR="${REMOTE_DIR:-/opt/${PROJECT_NAME}}"

SSH_HOST="${SSH_HOST:-}"
SSH_PORT="${SSH_PORT:-22}"
SSH_USER="${SSH_USER:-root}"
SSH_KEY="${SSH_KEY:-}"

APP_PORT="${APP_PORT:-8081}"
TARGET_SERVICE="${TARGET_SERVICE:-all}"
INIT_MODE="${INIT_MODE:-false}"
DRY_RUN="${DRY_RUN:-false}"

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"

if [[ -t 1 ]]; then
    C_BLUE='\033[0;34m'
    C_GREEN='\033[0;32m'
    C_YELLOW='\033[1;33m'
    C_RED='\033[0;31m'
    C_NC='\033[0m'
else
    C_BLUE='' C_GREEN='' C_YELLOW='' C_RED='' C_NC=''
fi

log()  { printf '%b[%s]%b %s\n' "$C_BLUE" "$PROJECT_NAME" "$C_NC" "$*"; }
ok()   { printf '%b[OK]%b %s\n' "$C_GREEN" "$C_NC" "$*"; }
warn() { printf '%b[WARN]%b %s\n' "$C_YELLOW" "$C_NC" "$*" >&2; }
die()  { printf '%b[ERROR]%b %s\n' "$C_RED" "$C_NC" "$*" >&2; exit 1; }

usage() {
    cat <<EOF
Su dung:
  bash scripts/plane-dev-deploy.sh [all|api|web|admin|space|live|nginx|restart] --host <IP_OR_DOMAIN> [OPTIONS]

Tuy chon:
  --host <HOST>       IP hoac domain server dev (bat buoc)
  --ssh-port <PORT>   Cong SSH (mac dinh: 22)
  --user <USER>       SSH user (mac dinh: root)
  --key <PATH>        Duong dan SSH private key
  --name <NAME>       Ten project/service (mac dinh: plane-dev)
  --dir <PATH>        Thu muc tren server (mac dinh: /opt/<name>)
  --port <PORT>       Cong Nginx public (mac dinh: 8081)
  --init              Chay full setup lan dau (bao gom cai infra)
  --dry-run           Chi in lenh, khong thuc thi
  -h, --help          Hien thi huong dan
EOF
}

if [[ $# -gt 0 && "$1" != -* ]]; then
    TARGET_SERVICE="$1"
    shift
fi

while [[ $# -gt 0 ]]; do
    case "$1" in
        --host)     SSH_HOST="$2"; shift 2 ;;
        --ssh-port) SSH_PORT="$2"; shift 2 ;;
        --user)     SSH_USER="$2"; shift 2 ;;
        --key)      SSH_KEY="$2"; shift 2 ;;
        --name)     PROJECT_NAME="$2"; shift 2 ;;
        --dir)      REMOTE_DIR="$2"; shift 2 ;;
        --port)     APP_PORT="$2"; shift 2 ;;
        --init)     INIT_MODE=true; shift ;;
        --dry-run)  DRY_RUN=true; shift ;;
        -h|--help)  usage; exit 0 ;;
        *)          die "Tham so khong hop le: $1" ;;
    esac
done

[[ -n "$SSH_HOST" ]] || die "Thieu --host <IP_OR_DOMAIN>."

SSH_OPTS=(-p "$SSH_PORT" -o StrictHostKeyChecking=accept-new)
[[ -n "$SSH_KEY" ]] && SSH_OPTS+=(-i "$SSH_KEY")
REMOTE="${SSH_USER}@${SSH_HOST}"

run_ssh() {
    if [[ "$DRY_RUN" == "true" ]]; then
        log "[DRY-RUN] ssh $REMOTE $*"
    else
        ssh "${SSH_OPTS[@]}" "$REMOTE" "$@"
    fi
}

sync_code() {
    log "Dong bo code len ${REMOTE}:${REMOTE_DIR}..."
    local rsync_opts=(
        -az --delete
        --exclude '.git'
        --exclude 'node_modules'
        --exclude '.venv'
        --exclude '.next'
        --exclude '__pycache__'
        --exclude '*.pyc'
        --exclude 'apps/api/.env'
        -e "ssh ${SSH_OPTS[*]}"
    )
    if [[ "$DRY_RUN" == "true" ]]; then
        log "[DRY-RUN] rsync ${rsync_opts[*]} ${REPO_ROOT}/ ${REMOTE}:${REMOTE_DIR}/"
    else
        run_ssh "mkdir -p '$REMOTE_DIR'"
        rsync "${rsync_opts[@]}" "${REPO_ROOT}/" "${REMOTE}:${REMOTE_DIR}/"
    fi
    ok "Dong bo code xong."
}

if [[ "$TARGET_SERVICE" == "restart" ]]; then
    log "Khoi dong lai tat ca service ${PROJECT_NAME}-* tren ${SSH_HOST}..."
    run_ssh "sudo systemctl restart ${PROJECT_NAME}-api ${PROJECT_NAME}-worker ${PROJECT_NAME}-beat ${PROJECT_NAME}-web ${PROJECT_NAME}-admin ${PROJECT_NAME}-space ${PROJECT_NAME}-live ${PROJECT_NAME}-nginx"
    ok "Da restart xong."
    exit 0
fi

sync_code

if [[ "$INIT_MODE" == "true" ]]; then
    log "Chay full setup (--init) tren ${SSH_HOST}..."
    run_ssh "cd '$REMOTE_DIR' && sudo bash scripts/plane-dev-setup.sh --name '$PROJECT_NAME' --dir '$REMOTE_DIR' --port '$APP_PORT' --only all"
else
    log "Chay setup cho '${TARGET_SERVICE}' tren ${SSH_HOST}..."
    run_ssh "cd '$REMOTE_DIR' && sudo bash scripts/plane-dev-setup.sh --name '$PROJECT_NAME' --dir '$REMOTE_DIR' --port '$APP_PORT' --only '$TARGET_SERVICE'"
fi

ok "Deploy '${TARGET_SERVICE}' hoan tat! Truy cap: http://${SSH_HOST}:${APP_PORT}"

