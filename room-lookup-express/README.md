# room-lookup-express — TH2: cùng bài toán, framework khác

Consumer viết bằng **Node.js + Express**, gọi **Room Provider viết bằng Spring Boot**. Mục tiêu không phải tìm framework "tốt nhất", mà chứng minh *kiến trúc dịch vụ và giao thức (HTTP/REST + JSON + JWT) độc lập với framework triển khai*.

| Endpoint | Mô tả |
|---|---|
| `GET /health` | `{"status":"UP"}` |
| `GET /api/express/info` | Thông tin service |
| `GET /api/express/rooms/{id}` | Cần `Authorization: Bearer <JWT>`; tìm `ROOM-SERVICE` qua Eureka REST API, round-robin, gọi `GET /api/v1/rooms/{id}` |

Ánh xạ lỗi giữ cùng ý nghĩa với Reservation Service (Spring): `404 ROOM_NOT_FOUND`, `401/403` giữ nguyên, không còn instance / connection refused / 5xx → `503 ROOM_SERVICE_UNAVAILABLE`, quá 3 giây → `504 ROOM_SERVICE_TIMEOUT`.

## Chạy

```powershell
# Cùng stack TH8, bật thêm profile th2-compare
docker compose --profile th2-compare up -d --build room-lookup-express

# Lấy JWT qua Gateway rồi gọi Express Consumer
$token = (Invoke-RestMethod -Method Post -Uri http://localhost:8088/api/v1/auth/login `
  -ContentType 'application/json' -Body '{"username":"student01","password":"DemoPassword123!"}').accessToken
Invoke-RestMethod -Uri http://localhost:8090/api/express/rooms/1 -Headers @{ Authorization = "Bearer $token" }
```

Kết quả có `servedBy` = instance Room đã phục vụ (gọi nhiều lần sẽ luân phiên `room-1`/`room-2`).

Unit test (không cần Docker): `npm install` rồi `npm test`.

So sánh chi tiết với Spring Boot: [`docs/th2-framework-comparison.md`](../docs/th2-framework-comparison.md).
