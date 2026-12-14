#!/usr/bin/env bash
set -Eeuo pipefail
umask 022

# Cau hinh mac dinh (co the sua truc tiep tai day hoac truyen qua bien moi truong / tham so CLI)
PROJECT_NAME="${PROJECT_NAME:-plane-dev}"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
APP_DIR="${APP_DIR:-$REPO_ROOT}"
SERVICE_USER="${SERVICE_USER:-${SUDO_USER:-$USER}}"

APP_PORT="${APP_PORT:-8081}"
API_PORT="${API_PORT:-8000}"
WEB_PORT="${WEB_PORT:-3000}"
ADMIN_PORT="${ADMIN_PORT:-3001}"
SPACE_PORT="${SPACE_PORT:-3002}"
LIVE_PORT="${LIVE_PORT:-3003}"
MINIO_PORT="${MINIO_PORT:-9000}"
MINIO_CONSOLE_PORT="${MINIO_CONSOLE_PORT:-9090}"

DB_HOST="${DB_HOST:-127.0.0.1}"
DB_PORT="${DB_PORT:-5432}"
DB_NAME="${DB_NAME:-plane}"
DB_USER="${DB_USER:-plane}"
DB_PASSWORD="${DB_PASSWORD:-plane123}"

REDIS_HOST="${REDIS_HOST:-127.0.0.1}"
REDIS_PORT="${REDIS_PORT:-6379}"
REDIS_DB="${REDIS_DB:-2}"

RABBITMQ_HOST="${RABBITMQ_HOST:-127.0.0.1}"
RABBITMQ_PORT="${RABBITMQ_PORT:-5672}"
RABBITMQ_USER="${RABBITMQ_USER:-plane}"
RABBITMQ_PASSWORD="${RABBITMQ_PASSWORD:-plane123}"
RABBITMQ_VHOST="${RABBITMQ_VHOST:-plane}"

MINIO_USER="${MINIO_USER:-access-key}"
MINIO_PASSWORD="${MINIO_PASSWORD:-secret-key}"
MINIO_BUCKET="${MINIO_BUCKET:-uploads}"
MINIO_DATA_DIR="${MINIO_DATA_DIR:-/var/lib/${PROJECT_NAME}-minio}"

ONLY_SERVICE="${ONLY_SERVICE:-all}"
SKIP_MIGRATE="${SKIP_MIGRATE:-false}"
REGEN_ENV="${REGEN_ENV:-false}"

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
  sudo bash scripts/plane-dev-setup.sh [OPTIONS]

Tuy chon:
  --name <NAME>           Ten dinh danh service (mac dinh: plane-dev)
  --dir <PATH>            Thu muc repo (mac dinh: $REPO_ROOT)
  --user <USER>           User chay systemd service (mac dinh: $SERVICE_USER)
  --port <PORT>           Cong Nginx public (mac dinh: 8081)
  --api-port <PORT>       Cong Django API (mac dinh: 8000)
  --web-port <PORT>       Cong Next.js Web (mac dinh: 3000)
  --admin-port <PORT>     Cong Next.js Admin (mac dinh: 3001)
  --space-port <PORT>     Cong Next.js Space (mac dinh: 3002)
  --live-port <PORT>      Cong Live service (mac dinh: 3003)
  --only <SERVICE>        Chi setup: all|infra|api|web|admin|space|live|nginx
  --skip-migrate          Bo qua buoc migrate DB
  --regen-env             Tao lai apps/api/.env tu .env.example
  -h, --help              Hien thi huong dan
EOF
}

while [[ $# -gt 0 ]]; do
    case "$1" in
        --name)         PROJECT_NAME="$2"; shift 2 ;;
        --dir)          APP_DIR="$2"; shift 2 ;;
        --user)         SERVICE_USER="$2"; shift 2 ;;
        --port)         APP_PORT="$2"; shift 2 ;;
        --api-port)     API_PORT="$2"; shift 2 ;;
        --web-port)     WEB_PORT="$2"; shift 2 ;;
        --admin-port)   ADMIN_PORT="$2"; shift 2 ;;
        --space-port)   SPACE_PORT="$2"; shift 2 ;;
        --live-port)    LIVE_PORT="$2"; shift 2 ;;
        --only)         ONLY_SERVICE="$2"; shift 2 ;;
        --skip-migrate) SKIP_MIGRATE=true; shift ;;
        --regen-env)    REGEN_ENV=true; shift ;;
        -h|--help)      usage; exit 0 ;;
        *)              die "Tham so khong hop le: $1" ;;
    esac
done

[[ $EUID -eq 0 ]] || die "Vui long chay script voi quyen root (sudo bash scripts/plane-dev-setup.sh)."
id "$SERVICE_USER" >/dev/null 2>&1 || die "User '$SERVICE_USER' khong ton tai."

should_run() {
    [[ "$ONLY_SERVICE" == "all" || "$ONLY_SERVICE" == "$1" ]]
}

install_infra() {
    log "Cai dat ha tang native (PostgreSQL, Redis, RabbitMQ, Nginx, curl, git)..."
    export DEBIAN_FRONTEND=noninteractive
    apt-get update -qq
    apt-get install -y -qq postgresql postgresql-contrib redis-server rabbitmq-server nginx curl git ca-certificates openssl

    systemctl enable --now postgresql redis-server rabbitmq-server

    log "Cau hinh PostgreSQL database '$DB_NAME'..."
    sudo -u postgres psql -tc "SELECT 1 FROM pg_roles WHERE rolname='$DB_USER'" | grep -q 1 || \
        sudo -u postgres psql -c "CREATE USER $DB_USER WITH PASSWORD '$DB_PASSWORD';"
    sudo -u postgres psql -tc "SELECT 1 FROM pg_database WHERE datname='$DB_NAME'" | grep -q 1 || \
        sudo -u postgres psql -c "CREATE DATABASE $DB_NAME OWNER $DB_USER;"
    sudo -u postgres psql -c "ALTER USER $DB_USER WITH SUPERUSER;" >/dev/null

    log "Cau hinh RabbitMQ vhost '$RABBITMQ_VHOST'..."
    rabbitmqctl list_vhosts | grep -q "^${RABBITMQ_VHOST}$" || rabbitmqctl add_vhost "$RABBITMQ_VHOST"
    rabbitmqctl list_users | grep -q "^${RABBITMQ_USER}\b" || rabbitmqctl add_user "$RABBITMQ_USER" "$RABBITMQ_PASSWORD"
    rabbitmqctl set_permissions -p "$RABBITMQ_VHOST" "$RABBITMQ_USER" ".*" ".*" ".*"

    if ! command -v minio >/dev/null 2>&1; then
        log "Cai dat MinIO binary..."
        if ! curl -fsSL https://dl.min.io/server/minio/release/linux-amd64/minio -o /usr/local/bin/minio 2>/dev/null; then
            rm -f /usr/local/bin/minio
            warn "Khong tai duoc MinIO tu dl.min.io (URL da ngung ho tro). Bo qua cai dat MinIO binary."
        else
            chmod +x /usr/local/bin/minio
        fi
    fi

    if command -v minio >/dev/null 2>&1; then
        mkdir -p "$MINIO_DATA_DIR"
        chown -R "$SERVICE_USER:$SERVICE_USER" "$MINIO_DATA_DIR"

        cat > "/etc/systemd/system/${PROJECT_NAME}-minio.service" <<EOF
[Unit]
Description=${PROJECT_NAME} MinIO Object Storage
After=network.target

[Service]
User=${SERVICE_USER}
Group=${SERVICE_USER}
Environment="MINIO_ROOT_USER=${MINIO_USER}"
Environment="MINIO_ROOT_PASSWORD=${MINIO_PASSWORD}"
ExecStart=/usr/local/bin/minio server ${MINIO_DATA_DIR} --address :${MINIO_PORT} --console-address :${MINIO_CONSOLE_PORT}
Restart=always
RestartSec=3

[Install]
WantedBy=multi-user.target
EOF
        systemctl daemon-reload
        systemctl enable --now "${PROJECT_NAME}-minio.service"
    fi
    ok "Da cai dat & khoi dong ha tang native."
}

ensure_uv_and_node() {
    if ! command -v uv >/dev/null 2>&1; then
        log "Cai dat uv 0.12.21 (Python package manager)..."
        curl -LsSf https://astral.sh/uv/0.12.21/install.sh | env UV_INSTALL_DIR=/usr/local/bin sh
    elif [[ "$(uv --version | awk '{print $2}')" != "0.12.21" ]]; then
        log "Cap nhat uv ve phien ban 0.12.21..."
        uv self update 0.12.21
    fi
    if ! command -v node >/dev/null 2>&1; then
        log "Cai dat Node.js 22..."
        curl -fsSL https://deb.nodesource.com/setup_22.x | bash -
        apt-get install -y -qq nodejs
    fi
    if ! command -v pnpm >/dev/null 2>&1; then
        npm install -g pnpm >/dev/null 2>&1
    fi
}

setup_api() {
    ensure_uv_and_node
    local api_dir="$APP_DIR/apps/api"
    local env_file="$api_dir/.env"

    if [[ ! -f "$env_file" || "$REGEN_ENV" == "true" ]]; then
        log "Tao $env_file..."
        cp "$api_dir/.env.example" "$env_file"
    fi

    local secret_key
    secret_key="$(openssl rand -hex 32)"

    upsert_env() {
        local key="$1" val="$2" file="$3"
        if grep -q "^${key}=" "$file"; then
            sed -i "s|^${key}=.*|${key}=${val}|" "$file"
        else
            printf '\n%s=%s\n' "$key" "$val" >> "$file"
        fi
    }

    grep -q "^SECRET_KEY=.\+" "$env_file" || upsert_env "SECRET_KEY" "$secret_key" "$env_file"
    upsert_env "DATABASE_URL" "postgresql://${DB_USER}:${DB_PASSWORD}@${DB_HOST}:${DB_PORT}/${DB_NAME}" "$env_file"
    upsert_env "REDIS_URL" "redis://${REDIS_HOST}:${REDIS_PORT}/${REDIS_DB}" "$env_file"
    upsert_env "AMQP_URL" "amqp://${RABBITMQ_USER}:${RABBITMQ_PASSWORD}@${RABBITMQ_HOST}:${RABBITMQ_PORT}/${RABBITMQ_VHOST}" "$env_file"
    upsert_env "AWS_S3_ENDPOINT_URL" "http://127.0.0.1:${MINIO_PORT}" "$env_file"
    upsert_env "AWS_ACCESS_KEY_ID" "$MINIO_USER" "$env_file"
    upsert_env "AWS_SECRET_ACCESS_KEY" "$MINIO_PASSWORD" "$env_file"
    upsert_env "AWS_S3_BUCKET_NAME" "$MINIO_BUCKET" "$env_file"
    upsert_env "WEB_URL" "http://localhost:${APP_PORT}" "$env_file"
    upsert_env "CORS_ALLOWED_ORIGINS" "http://localhost:${APP_PORT}" "$env_file"

    chown "$SERVICE_USER:$SERVICE_USER" "$env_file"

    log "Cai dat Python dependencies cho api (uv sync)..."
    sudo -u "$SERVICE_USER" bash -c "cd '$api_dir' && uv sync"

    if [[ "$SKIP_MIGRATE" != "true" ]]; then
        log "Chay Django migrate & collectstatic..."
        sudo -u "$SERVICE_USER" bash -c "cd '$api_dir' && set -a && source .env && set +a && uv run python manage.py migrate --noinput && uv run python manage.py collectstatic --noinput"
    fi

    cat > "/etc/systemd/system/${PROJECT_NAME}-api.service" <<EOF
[Unit]
Description=${PROJECT_NAME} Django API
After=network.target postgresql.service redis-server.service

[Service]
User=${SERVICE_USER}
Group=${SERVICE_USER}
WorkingDirectory=${api_dir}
EnvironmentFile=${env_file}
ExecStart=${api_dir}/.venv/bin/uvicorn gtinx_plane.asgi:application --host 127.0.0.1 --port ${API_PORT} --reload
Restart=always
RestartSec=3

[Install]
WantedBy=multi-user.target
EOF

    cat > "/etc/systemd/system/${PROJECT_NAME}-worker.service" <<EOF
[Unit]
Description=${PROJECT_NAME} Celery Worker
After=network.target rabbitmq-server.service redis-server.service

[Service]
User=${SERVICE_USER}
Group=${SERVICE_USER}
WorkingDirectory=${api_dir}
EnvironmentFile=${env_file}
ExecStart=${api_dir}/.venv/bin/celery -A gtinx_plane worker -l info
Restart=always
RestartSec=3

[Install]
WantedBy=multi-user.target
EOF

    cat > "/etc/systemd/system/${PROJECT_NAME}-beat.service" <<EOF
[Unit]
Description=${PROJECT_NAME} Celery Beat
After=network.target rabbitmq-server.service redis-server.service

[Service]
User=${SERVICE_USER}
Group=${SERVICE_USER}
WorkingDirectory=${api_dir}
EnvironmentFile=${env_file}
ExecStart=${api_dir}/.venv/bin/celery -A gtinx_plane beat -l info
Restart=always
RestartSec=3

[Install]
WantedBy=multi-user.target
EOF

    systemctl daemon-reload
    systemctl enable --now "${PROJECT_NAME}-api.service" "${PROJECT_NAME}-worker.service" "${PROJECT_NAME}-beat.service"
    ok "Da setup & khoi dong api, worker, beat."
}

setup_node_app() {
    local name="$1" port="$2" app_subdir="$3"
    ensure_uv_and_node
    local dir="$APP_DIR/$app_subdir"
    [[ -d "$dir" ]] || { warn "Khong thay $dir, bo qua $name."; return 0; }

    log "Cai dat dependencies cho $name ($dir)..."
    sudo -u "$SERVICE_USER" bash -c "cd '$APP_DIR' && pnpm install && pnpm --filter './packages/*' build"

    cat > "/etc/systemd/system/${PROJECT_NAME}-${name}.service" <<EOF
[Unit]
Description=${PROJECT_NAME} ${name}
After=network.target

[Service]
User=${SERVICE_USER}
Group=${SERVICE_USER}
WorkingDirectory=${dir}
Environment="PORT=${port}"
Environment="NEXT_PUBLIC_API_BASE_URL=http://localhost:${APP_PORT}"
ExecStart=/usr/bin/env pnpm dev -p ${port}
Restart=always
RestartSec=3

[Install]
WantedBy=multi-user.target
EOF

    systemctl daemon-reload
    systemctl enable --now "${PROJECT_NAME}-${name}.service"
    ok "Da setup & khoi dong ${PROJECT_NAME}-${name} tren port ${port}."
}

setup_nginx() {
    log "Cau hinh Nginx rieng cho ${PROJECT_NAME} tren port ${APP_PORT}..."
    local conf_dir="/etc/${PROJECT_NAME}"
    local log_dir="/var/log/${PROJECT_NAME}-nginx"
    local conf_file="${conf_dir}/nginx.conf"
    local pid_file="/run/${PROJECT_NAME}-nginx.pid"

    mkdir -p "$conf_dir" "$log_dir"

    cat > "$conf_file" <<EOF
worker_processes auto;
pid ${pid_file};
error_log ${log_dir}/error.log warn;

events {
    worker_connections 1024;
}

http {
    include /etc/nginx/mime.types;
    default_type application/octet-stream;
    access_log ${log_dir}/access.log;
    sendfile on;
    client_max_body_size 50M;
    client_body_temp_path /tmp/${PROJECT_NAME}-nginx-body;
    proxy_temp_path /tmp/${PROJECT_NAME}-nginx-proxy;
    proxy_buffering off;

    server {
        listen ${APP_PORT};
        server_name localhost _;

        location /api/ {
            proxy_pass http://127.0.0.1:${API_PORT};
            proxy_set_header Host \$host;
            proxy_set_header X-Real-IP \$remote_addr;
            proxy_set_header X-Forwarded-For \$proxy_add_x_forwarded_for;
            proxy_set_header X-Forwarded-Proto \$scheme;
        }

        location /auth/ {
            proxy_pass http://127.0.0.1:${API_PORT};
            proxy_set_header Host \$host;
            proxy_set_header X-Real-IP \$remote_addr;
        }

        location /god-mode/ {
            proxy_pass http://127.0.0.1:${ADMIN_PORT};
            proxy_http_version 1.1;
            proxy_set_header Upgrade \$http_upgrade;
            proxy_set_header Connection "upgrade";
            proxy_set_header Host \$host;
        }

        location /spaces/ {
            proxy_pass http://127.0.0.1:${SPACE_PORT};
            proxy_http_version 1.1;
            proxy_set_header Upgrade \$http_upgrade;
            proxy_set_header Connection "upgrade";
            proxy_set_header Host \$host;
        }

        location /live/ {
            proxy_pass http://127.0.0.1:${LIVE_PORT};
            proxy_http_version 1.1;
            proxy_set_header Upgrade \$http_upgrade;
            proxy_set_header Connection "upgrade";
            proxy_set_header Host \$host;
        }

        location / {
            proxy_pass http://127.0.0.1:${WEB_PORT};
            proxy_http_version 1.1;
            proxy_set_header Upgrade \$http_upgrade;
            proxy_set_header Connection "upgrade";
            proxy_set_header Host \$host;
        }
    }
}
EOF

    nginx -t -c "$conf_file"

    cat > "/etc/systemd/system/${PROJECT_NAME}-nginx.service" <<EOF
[Unit]
Description=${PROJECT_NAME} Isolated Nginx Proxy
After=network.target

[Service]
Type=forking
PIDFile=${pid_file}
ExecStartPre=/usr/sbin/nginx -t -c ${conf_file}
ExecStart=/usr/sbin/nginx -c ${conf_file}
ExecReload=/usr/sbin/nginx -s reload -c ${conf_file}
ExecStop=/bin/kill -s QUIT \$MAINPID
Restart=always
RestartSec=3

[Install]
WantedBy=multi-user.target
EOF

    systemctl daemon-reload
    systemctl enable --now "${PROJECT_NAME}-nginx.service"
    systemctl reload "${PROJECT_NAME}-nginx.service" >/dev/null 2>&1 || true
    ok "Nginx rieng da san sang tai http://localhost:${APP_PORT}"
}

should_run infra && install_infra
should_run api   && setup_api
should_run web   && setup_node_app web   "$WEB_PORT"   "apps/web"
should_run admin && setup_node_app admin "$ADMIN_PORT" "apps/admin"
should_run space && setup_node_app space "$SPACE_PORT" "apps/space"
should_run live  && setup_node_app live  "$LIVE_PORT"  "apps/live"
should_run nginx && setup_nginx

ok "Hoan tat setup ${PROJECT_NAME}! Truy cap: http://localhost:${APP_PORT}"

