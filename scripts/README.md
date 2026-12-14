# Plane Dev Scripts

Bộ script cài đặt, deploy và dọn dẹp môi trường `plane-dev` chạy native (không Docker), tách biệt hoàn toàn với `gtms` trên cùng server (dùng Nginx riêng `plane-dev-nginx.service` và Redis DB `2`).

## 1. Chạy & test trực tiếp trên máy local

Cài đặt toàn bộ hạ tầng (PostgreSQL, Redis, RabbitMQ, MinIO, Nginx riêng) và các service (`api`, `worker`, `beat`, `web`, `admin`, `space`, `live`):

```bash
sudo bash scripts/plane-dev-setup.sh
```

Chỉ cài hoặc cập nhật lại 1 thành phần cụ thể (`infra | api | web | admin | space | live | nginx`):

```bash
sudo bash scripts/plane-dev-setup.sh --only api
sudo bash scripts/plane-dev-setup.sh --only web
sudo bash scripts/plane-dev-setup.sh --only nginx
```

Kiểm tra nhanh các service và endpoint sau khi chạy:

```bash
# Kiểm tra trạng thái systemd services
sudo systemctl status plane-dev-api plane-dev-web plane-dev-nginx --no-pager

# Xem log realtime của 1 service
sudo journalctl -u plane-dev-api -f

# Test endpoint qua Nginx (port mặc định 8081)
curl -I http://localhost:8081/
curl -s http://localhost:8081/api/instances/ | head -c 200
```

## 2. Deploy từ máy local lên server dev (SSH)

Test trước bằng `--dry-run` (không thực thi thật):

```bash
bash scripts/plane-dev-deploy.sh all --host 127.0.0.1 --dry-run
```

Deploy lần đầu lên server dev (cài full hạ tầng + app):

```bash
bash scripts/plane-dev-deploy.sh all --host <IP_SERVER> --user <USER> --init
```

Các lần sau chỉ đồng bộ code và cập nhật service cần thiết:

```bash
bash scripts/plane-dev-deploy.sh api --host <IP_SERVER> --user <USER>
bash scripts/plane-dev-deploy.sh web --host <IP_SERVER> --user <USER>
```

Restart nhanh toàn bộ service `plane-dev-*`:

```bash
bash scripts/plane-dev-deploy.sh restart --host <IP_SERVER> --user <USER>
```

## 3. Dọn dẹp / Reset

Dừng và gỡ toàn bộ `plane-dev-*.service` cùng cấu hình Nginx riêng (giữ nguyên dữ liệu DB & MinIO):

```bash
sudo bash scripts/plane-dev-clean.sh
```

Gỡ sạch và xóa luôn dữ liệu MinIO (`/var/lib/plane-dev-minio`):

```bash
sudo bash scripts/plane-dev-clean.sh --purge-data
```

