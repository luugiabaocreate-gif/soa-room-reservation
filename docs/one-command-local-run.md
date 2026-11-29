# One-command Local Run — TH8

## Mục tiêu

TH8 đóng gói **toàn bộ stack chạy local** vào một Docker Compose topology: static Web UI, API Gateway, Eureka, Auth, hai Room instance, Reservation, Audit, RabbitMQ và ba PostgreSQL database. Không còn cần chạy Vite hoặc từng Spring Boot service bằng nhiều terminal trong quy trình bình thường.

```powershell
.\Start-Project.cmd
```

Lệnh này tương đương với quy trình Docker Compose chuẩn nhưng có thêm kiểm tra secret, Actuator health và Eureka registration. Lệnh Compose thuần vẫn là:

```powershell
docker compose up -d --build
```

## Chuẩn bị một lần

1. Cài Docker Desktop và chờ trạng thái **Engine running**.
2. Tại root repository, tạo file `.env` local:

   ```powershell
   Copy-Item .env.example .env
   notepad .env
   ```

3. Thay hai placeholder bắt buộc, không commit file `.env`:
   - `JWT_SECRET`: Base64 secret dài 32 byte cho local demo.
   - `RESERVATION_SERVICE_CLIENT_SECRET`: chuỗi random dài cho Reservation → Auth.

`WEB_UI_ORIGIN=http://localhost:5173` và `VITE_API_GATEWAY_BASE_URL=http://localhost:8088` là profile Docker local. Khi public UI/Gateway, phải đổi thành **URL thật**; không dùng `localhost` trong browser build public.

## Launcher làm gì?

`Start-Project.cmd` gọi `scripts/Start-Project.ps1`. Nó:

1. xác minh Docker Engine;
2. load và kiểm tra `.env`;
3. chạy `docker compose up -d --build`;
4. chờ `/actuator/health` của Registry, Gateway, Auth, Room 1, Room 2, Reservation, Audit;
5. chờ Eureka có 5 Service ID và ít nhất 2 `ROOM-SERVICE` instance;
6. chờ static Web UI HTTP trả 2xx;
7. chỉ in `PROJECT READY` khi các điều kiện trên đạt.

| Thành phần | URL local mặc định |
|---|---|
| Web UI | `http://localhost:5173` |
| API Gateway health | `http://localhost:8088/actuator/health` |
| Eureka Dashboard | `http://localhost:8761` |
| RabbitMQ Management | `http://localhost:15672` |

## Tham số

```powershell
# Không build lại image nếu source không đổi.
.\Start-Project.cmd -SkipBuild

# Chỉ chạy hạ tầng/backend: dùng khi UI đang deploy ở Render.
.\Start-Project.cmd -NoWebUi

# Cho máy chậm thêm thời gian Spring Boot/JPA/Eureka khởi động.
.\Start-Project.cmd -TimeoutSeconds 600
```

## Dừng stack đúng cách

```powershell
.\Stop-Project.cmd
```

Hoặc:

```powershell
docker compose down --remove-orphans
```

Hai lệnh **không dùng `-v`**, vì vậy named volumes của PostgreSQL/RabbitMQ vẫn còn. Không dùng `docker compose down -v` khi đang cần chứng minh dữ liệu tồn tại sau restart.

## Lệnh vận hành cần nhớ

```powershell
# Trạng thái và health của container
docker compose ps

# Log toàn stack
docker compose logs --tail 150

# Bám log một service
docker compose logs -f reservation-service

# Dừng rồi khôi phục riêng một Room instance
docker compose stop room-service-2
docker compose start room-service-2

# Restart một service (không xóa volume)
docker compose restart reservation-service
```

Xem hướng dẫn vận hành đầy đủ tại [`operation/operation-guide.md`](operation/operation-guide.md).
