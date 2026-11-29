# TH8 — Deployment, operation and recovery test cases

> **Nguyên tắc evidence:** Không đánh dấu PASS trước khi chạy trên Docker Desktop của nhóm. Mỗi case lưu timestamp, command, screenshot/response/log thật vào `docs/test/results/`. Không lưu `.env`, full JWT hoặc password.

| Mã | Mục tiêu | Thao tác | Kết quả đạt | Evidence cần lưu |
|---|---|---|---|---|
| DEP01 | Khởi động repeatable | `.\Start-Project.cmd` | `PROJECT READY`; `docker compose ps` thấy toàn stack running/healthy | ảnh terminal + `ps` + Eureka dashboard |
| DEP02 | Application health | Gọi 7 endpoint `/actuator/health` | Mỗi endpoint trả `{"status":"UP"}` | JSON/terminal output |
| DEP03 | Registry/discovery | Mở Eureka; chạy TH7 20-request probe | Có 5 Service ID và 2 `ROOM-SERVICE`; probe quan sát cả room-1/room-2 | Dashboard + TH7 CSV/JSON |
| DEP04 | Một Room instance failure/recovery | `stop room-service-2`; chờ registry; gọi probe/Reservation; `start room-service-2` | room-1 tiếp tục xử lý; room-2 đăng ký lại sau start | command, response, Eureka trước/sau, log liên quan |
| DEP05 | All Room provider failure controlled | Stop cả 2 Room; gọi discovery probe hoặc Reservation flow; start lại một Room | 503 `ROOM_SERVICE_UNAVAILABLE`, không treo/không ghi Reservation sai; provider quay lại sau start | response/error body + Reservation/Room logs |
| DEP06 | Persistence | Ghi lại Room/Reservation hợp lệ; restart DB/service hoặc `down` rồi `up` **không `-v`** | Record còn sau recovery | trước/sau screenshot/API response + `docker compose ps` |
| DEP07 | Whole stack recovery | `docker compose down`; sau đó `.\Start-Project.cmd -SkipBuild` | Health/Eureka/UI phục hồi; data case DEP06 vẫn tồn tại | terminal + health + Eureka + business check |
| CONC01 | Không đặt trùng khi request đồng thời | Gửi song song N `POST /api/v1/reservations` cùng phòng, cùng khung giờ | Đúng **1** × `201`, còn lại `409 ROOM_SCHEDULE_CONFLICT` | JSON toàn bộ response |

---

## Lệnh chi tiết cho DEP01–DEP02

```powershell
.\Start-Project.cmd
docker compose ps

curl.exe http://localhost:8761/actuator/health
curl.exe http://localhost:8088/actuator/health
curl.exe http://localhost:8083/actuator/health
curl.exe http://localhost:8080/actuator/health
curl.exe http://localhost:8084/actuator/health
curl.exe http://localhost:8081/actuator/health
curl.exe http://localhost:8082/actuator/health
```

## DEP03: evidence discovery đã có từ TH7

```powershell
.\tests\service-discovery\scripts\Invoke-TH7DiscoveryEvidence.ps1 -RequestCount 20
```

Điều kiện: cả hai Room instance phải `UP` trong Eureka trước khi chạy. Script login qua Gateway và gọi chain Gateway → Reservation → LoadBalanced `ROOM-SERVICE`; không bypass kiến trúc.

## DEP04–DEP05: dừng Provider có chủ đích

```powershell
# DEP04
docker compose stop room-service-2
# Chờ dashboard Eureka cập nhật hoặc xem log; sau đó chạy discovery/Reservation probe.
docker compose start room-service-2

# DEP05
docker compose stop room-service-1 room-service-2
# Gọi probe/Reservation qua Gateway, quan sát controlled 503.
docker compose start room-service-1
```

Khi kiểm tra ngay sau `stop`, Eureka có thể chưa eviction instance chết. Chờ trạng thái registry/log phù hợp trước khi đánh giá kết quả. Sau test luôn start lại provider để các case sau không bị nhiễu.

## DEP06: không nhầm restart với xóa data

```powershell
# Sau khi ghi một data hợp lệ và chụp kết quả trước restart:
docker compose restart room-db
docker compose restart room-service-1 room-service-2

# Hoặc kiểm tra persistence qua whole-stack stop/start:
docker compose down
docker compose up -d --build
```

**Không chạy `docker compose down -v`.** `-v` xóa named PostgreSQL volumes, biến test persistence thành test phá hủy data.

## Chạy tự động DEP04–DEP07 và CONC01

```powershell
# 1. Stack phải đang healthy
.\tests\deployment\scripts\Invoke-TH8ReadinessEvidence.ps1

# 2. Chạy các case phục hồi (script tự stop/start/restart/down/up, KHÔNG bao giờ dùng -v)
.\tests\deployment\scripts\Invoke-TH8RecoveryEvidence.ps1

# Chỉ chạy một vài case:
.\tests\deployment\scripts\Invoke-TH8RecoveryEvidence.ps1 -Cases DEP05,CONC01
```

Script ghi mỗi case thành `docs/test/results/th8-<case>-<timestamp>.json` (từng bước, HTTP status, body) và in bảng `th8-recovery-summary-<timestamp>.md`. Dán bảng đó vào mục dưới. DEP04 ghi lại cả các probe lỗi trong lúc Eureka/LoadBalancer cập nhật (`transitionErrors`), không che giấu giai đoạn chuyển tiếp.

> **Ghi chú DEP05 (đã sửa):** Các evidence `th8-dep05-all-room-down-20261126-*.txt` cho thấy `401 AUTHENTICATION_REQUIRED` tại `path=/error`, tức là lỗi 5xx bị che thành 401. Nguyên nhân và cách sửa ở FA11 trong [`failure-analysis.md`](../operation/failure-analysis.md). Sau bản sửa, kết quả đúng là `503 ROOM_SERVICE_UNAVAILABLE`.

## Mẫu ghi kết quả

| Mã | Thời gian | Kết quả thực tế | PASS/FAIL | Link evidence | Ghi chú nguyên nhân nếu FAIL |
|---|---|---|---|---|---|
| DEP01 |  |  |  |  |  |
| DEP02 |  |  |  |  |  |
| DEP03 |  |  |  |  |  |
| DEP04 |  |  |  |  |  |
| DEP05 |  |  |  |  |  |
| DEP06 |  |  |  |  |  |
| DEP07 |  |  |  |  |  |
| CONC01 |  |  |  |  |  |
