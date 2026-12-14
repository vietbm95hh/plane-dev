#!/usr/bin/env bash
set -Eeuo pipefail

PROJECT_NAME="${PROJECT_NAME:-plane-dev}"
PURGE_DATA="${PURGE_DATA:-false}"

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
die()  { printf '%b[ERROR]%b %s\n' "$C_RED" "$C_NC" "$*" >&2; exit 1; }

usage() {
    cat <<EOF
Su dung:
  sudo bash scripts/plane-dev-clean.sh [OPTIONS]

Tuy chon:
  --name <NAME>   Ten dinh danh service (mac dinh: plane-dev)
  --purge-data    Xoa luon du lieu MinIO (/var/lib/<name>-minio)
  -h, --help      Hien thi huong dan
EOF
}

while [[ $# -gt 0 ]]; do
    case "$1" in
        --name)       PROJECT_NAME="$2"; shift 2 ;;
        --purge-data) PURGE_DATA=true; shift ;;
        -h|--help)    usage; exit 0 ;;
        *)            die "Tham so khong hop le: $1" ;;
    esac
done

[[ $EUID -eq 0 ]] || die "Vui long chay voi quyen root (sudo bash scripts/plane-dev-clean.sh)."

SERVICES=(api worker beat web admin space live minio nginx)

for svc in "${SERVICES[@]}"; do
    unit="${PROJECT_NAME}-${svc}.service"
    if systemctl list-unit-files | grep -q "^${unit}"; then
        log "Dung va go ${unit}..."
        systemctl disable --now "$unit" >/dev/null 2>&1 || true
        rm -f "/etc/systemd/system/${unit}"
    fi
done

systemctl daemon-reload

if [[ -d "/etc/${PROJECT_NAME}" || -d "/var/log/${PROJECT_NAME}-nginx" ]]; then
    log "Xoa cau hinh & log Nginx rieng..."
    rm -rf "/etc/${PROJECT_NAME}" "/var/log/${PROJECT_NAME}-nginx"
fi

if [[ "$PURGE_DATA" == "true" ]]; then
    log "Xoa du lieu MinIO /var/lib/${PROJECT_NAME}-minio..."
    rm -rf "/var/lib/${PROJECT_NAME}-minio"
fi

ok "Da don sach cac service ${PROJECT_NAME}."

