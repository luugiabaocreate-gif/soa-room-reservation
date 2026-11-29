# TH8 — Hướng dẫn vận hành cho người mới bắt đầu

## 0. Bạn sẽ làm được gì sau hướng dẫn này?

Bạn có thể tự khởi động cả hệ thống, biết service nào chưa sẵn sàng, xem log, dừng/restart đúng một container, kiểm tra dữ liệu không mất sau restart và thu evidence TH8. Không cần chạy `mvn spring-boot:run` cho quy trình bình thường.

## 1. Chuẩn bị

1. Cài Docker Desktop, mở lên và chờ **Engine running**.
2. Clone source, mở PowerShell ở thư mục root.
3. Kiểm tra Docker:

   ```powershell
   docker version
   docker compose version
   ```

4. Tạo `.env`:

   ```powershell
   Copy-Item .env.example .env
   notepad .env
   ```

5. Thay đúng hai placeholder secret. Có thể tạo local JWT secret bằng PowerShell:

   ```powershell
   [Convert]::ToBase64String((1..32 | ForEach-Object { Get-Random -Maximum 256 }))
   ```

   Dán output vào `JWT_SECRET`. Với service secret, dùng chuỗi random dài; không đăng lên GitHub.

## 2. Khởi động toàn bộ hệ thống

Cách khuyến nghị:

```powershell
.\Start-Project.cmd
```

Lần đầu có thể mất vài phút vì Docker tải base image và Maven build JAR bên trong image. Không tắt terminal chỉ vì một service chưa trả health ngay; Spring Boot/JPA/Eureka cần thời gian khởi động.

Khi thành công, xuất hiện:

```text
PROJECT READY
```

Sau đó mở:

- Web UI: `http://localhost:5173`
- Eureka: `http://localhost:8761`
- RabbitMQ UI: `http://localhost:15672`
- Gateway health: `http://localhost:8088/actuator/health`

Đăng nhập demo bằng account trong README. Browser chỉ gọi Gateway, không gọi port nội bộ từng service.

### Chạy Compose trực tiếp

```powershell
docker compose up -d --build
docker compose ps
```

Cách này đúng nhưng không tự chờ Actuator/Eureka như launcher. Sau đó dùng script evidence hoặc kiểm tra thủ công theo mục 3.

### Khi UI đã deploy ở Render

Backend local vẫn chạy Docker, nhưng không chạy UI Docker local:

```powershell
.\Start-Project.cmd -NoWebUi
```

Khi browser chạy từ Render, `VITE_API_GATEWAY_BASE_URL` phải là URL Gateway public thật (Quick Tunnel/Named Tunnel) và `WEB_UI_ORIGIN` phải là URL Render thực tế. Discovery giữa backend vẫn dùng Eureka trong network Docker; đó là hai việc khác nhau.

## 3. Kiểm tra hệ thống đang khỏe

### 3.1 Container status

```powershell
docker compose ps
```

Mong đợi mọi container trạng thái `running` và các component có healthcheck là `healthy`. `running` chưa đủ để kết luận nghiệp vụ chạy tốt.

### 3.2 Actuator health

```powershell
curl.exe http://localhost:8761/actuator/health
curl.exe http://localhost:8088/actuator/health
curl.exe http://localhost:8083/actuator/health
curl.exe http://localhost:8080/actuator/health
curl.exe http://localhost:8084/actuator/health
curl.exe http://localhost:8081/actuator/health
curl.exe http://localhost:8082/actuator/health
```

Mỗi endpoint healthy trả tối thiểu:

```json
{"status":"UP"}
```

Không bật `show-details=always` trên public endpoint vì health detail có thể lộ hạ tầng.

### 3.3 Eureka registration

Mở Dashboard hoặc dùng:

```powershell
Invoke-WebRequest http://localhost:8761/eureka/apps -Headers @{ Accept = 'application/json' }
```

Eureka phải có:

```text
API-GATEWAY
AUTH-SERVICE
AUDIT-SERVICE
RESERVATION-SERVICE
ROOM-SERVICE (2 instances)
```

## 4. Đọc log đúng cách

```powershell
# Log toàn hệ thống, 150 dòng gần nhất
docker compose logs --tail 150

# Bám log một service
docker compose logs -f reservation-service

# Khi Auth không lên
docker compose logs --tail 150 auth-service auth-db

# Khi Room discovery/balance có vấn đề
docker compose logs --tail 150 room-service-1 room-service-2 reservation-service service-registry
```

Không gửi/chụp full `.env`, JWT, Authorization header hoặc password trong evidence. Chỉ chụp đoạn log cần thiết và che secret nếu có.

## 5. Dừng, start, restart: khác nhau thế nào?

| Lệnh | Tác động | Data volume |
|---|---|---|
| `docker compose stop room-service-2` | Dừng một container, container còn tồn tại | Giữ nguyên |
| `docker compose start room-service-2` | Khởi động container đã stop | Giữ nguyên |
| `docker compose restart reservation-service` | Restart cùng container | Giữ nguyên |
| `docker compose down` | Xóa container/network, không xóa named volumes | Giữ nguyên |
| `docker compose down -v` | Xóa cả named volumes | **Mất data local** |

Dừng một instance Room để test:

```powershell
docker compose stop room-service-2
# chờ Eureka cập nhật; quan sát dashboard/log
# chạy test Reservation/discovery đã chuẩn bị
docker compose start room-service-2
```

Không coi `restart policy` là bằng chứng business recovery. Sau restart vẫn phải kiểm tra health, Eureka, dữ liệu và flow nghiệp vụ.

## 6. Kiểm tra data persistence an toàn

1. Ghi lại một Room/Reservation đã tồn tại hoặc tạo dữ liệu demo bằng UI/API hợp lệ.
2. Restart service/database, **không dùng `-v`**:

   ```powershell
   docker compose restart room-db
   docker compose restart room-service-1 room-service-2
   ```

3. Chờ `/actuator/health` UP và Room instances đăng ký lại Eureka.
4. Đăng nhập/xem lại record. Nếu còn, evidence chứng minh named volume hoạt động.

## 7. Thu evidence TH8

Từ root:

```powershell
.\tests\deployment\scripts\Invoke-TH8ReadinessEvidence.ps1
```

Script chỉ ghi **sự thật runtime**: `docker compose ps`, Actuator health, service ID/instance Eureka. Nó ghi JSON và text vào `docs/test/results/`. Sau đó thực hiện lần lượt 7 case trong [`../test/deployment-test-cases.md`](../test/deployment-test-cases.md), đính kèm screenshot/log/response thật.

## 8. Dừng toàn bộ sau demo

```powershell
.\Stop-Project.cmd
```

Lần sau khởi động lại:

```powershell
.\Start-Project.cmd -SkipBuild
```

Dùng `-SkipBuild` chỉ khi source/Dockerfile/.env build-time không thay đổi. Nếu sửa `VITE_API_GATEWAY_BASE_URL`, Dockerfile hoặc source frontend, chạy lại không có `-SkipBuild` để build image mới.
