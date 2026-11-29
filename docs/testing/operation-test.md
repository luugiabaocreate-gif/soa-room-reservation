# Câu 2.5 – Vận hành, giám sát và kiểm thử sự cố

Toàn bộ kiểm thử vận hành chạy trên stack Docker Compose 12 container. Lần chạy chính thức từ 21:55 đến 22:03 ngày 29/11/2026 đạt 8/8 tình huống. Minh chứng gốc (JSON, log, kết quả `docker compose ps`) nằm trong [`docs/test/results/`](../test/results/).

## 1. Ba mức trạng thái

| Mức | Câu hỏi | Kiểm tra bằng |
|---|---|---|
| Container status | Tiến trình có đang chạy không? | `docker compose ps`, cột STATUS là `Up` |
| Application health | Ứng dụng đã khởi động xong, kết nối được database chưa? | `GET /actuator/health` trả `{"status":"UP"}`; Docker hiển thị `(healthy)` |
| Business availability | Người dùng có đăng ký được phòng không? | Đăng nhập → lấy danh sách phòng → Reservation gọi được Room |

Mức trên đạt chưa có nghĩa mức dưới đạt. Sự cố S2 ở mục 5 là ví dụ thực tế cho điều này.

## 2. Spring Boot Actuator

Cả 7 ứng dụng Spring dùng chung cấu hình:

```properties
management.endpoints.web.exposure.include=health,info
management.endpoint.health.show-details=never
```

Chỉ mở `health` và `info`, không hiển thị chi tiết, để không lộ tên database, phiên bản hay cấu hình nội bộ. Endpoint `/actuator/health` được `permitAll` trong Spring Security, vì Docker healthcheck gọi nó mà không có JWT.

Kết quả ngày 29/11/2026 lúc 21:40 ([th8-readiness-20261129-214058.json](../test/results/th8-readiness-20261129-214058.json)): 7/7 endpoint trả HTTP 200 với `status: UP`. Để lưu lại kết quả mới:

```powershell
.\tests\deployment\scripts\Save-OperationEvidence.ps1
```

Script này lưu `op-health-<thời điểm>.json` và log của 5 service vào `docs/test/results/`. Script chỉ đọc, không dừng hay khởi động lại container nào.

## 3. Theo dõi và đọc log

Container ghi log ra stdout. Docker giữ log bằng driver `local`, tối đa 10 MB × 3 file mỗi container.

```powershell
docker compose logs --tail 100 reservation-service            # 100 dòng gần nhất
docker compose logs -f reservation-service room-service-1     # theo dõi trực tiếp 2 service
docker compose logs reservation-service | findstr "Room Service"
```

Khi Room Service bị dừng, log của `reservation-service` lần lượt có các dòng:

- `Calling Room Service to verify roomId=...`: Consumer bắt đầu gọi Provider.
- `Room Service remains unavailable after all retry attempts. roomId=...`: đã thử 3 lần, cách nhau 500 ms, rồi chuyển sang trả `503`.

Từ hai dòng này xác định được lỗi nằm ở Provider (Room), không phải ở Reservation hay Auth. Log không ghi mật khẩu hay JWT; client chỉ nhận thông báo lỗi có cấu trúc, không nhận stack trace.

## 4. Test case và kết quả

DEP04–DEP07 và CONC01 chạy tự động bằng [`Invoke-TH8RecoveryEvidence.ps1`](../../tests/deployment/scripts/Invoke-TH8RecoveryEvidence.ps1). Script không bao giờ dùng `down -v`.

| Mã | Tình huống | Kết quả mong đợi | Kết quả thực tế | Đánh giá | Minh chứng |
|---|---|---|---|---|---|
| DEP01 | Khởi động toàn hệ thống | 12 container running + healthy | 12/12 healthy | PASS | [compose ps](../test/results/th8-compose-ps-20261129-214058.txt) |
| DEP02 | Health từng service | 7 endpoint `UP` | 7/7 `UP` | PASS | [readiness](../test/results/th8-readiness-20261129-214058.json) |
| DEP03 | Đăng ký Eureka | 5 Service ID, 2 Room instance | Đủ | PASS | [readiness](../test/results/th8-readiness-20261129-214058.json) |
| DEP04 | Dừng `room-service-2`, rồi bật lại | room-1 vẫn phục vụ; room-2 đăng ký lại | 10 probe liên tiếp do room-1 xử lý; room-2 quay lại | PASS | [dep04](../test/results/th8-dep04-20261129-215508.json) |
| DEP05 | Dừng cả hai Room | 503 có kiểm soát, không ghi đăng ký | 503 `ROOM_SERVICE_UNAVAILABLE`; đăng ký 3 → 3; phục hồi nghiệp vụ sau 35 s | PASS | [dep05](../test/results/th8-dep05-20261129-215508.json) |
| DEP06 | Restart `reservation-db` + `reservation-service` | Dữ liệu còn | Đăng ký `id=5` còn | PASS | [dep06](../test/results/th8-dep06-20261129-215508.json) |
| DEP07 | `docker compose down` rồi `up` (không `-v`) | Hệ thống phục hồi, dữ liệu còn | 12/12 healthy; `id=5` còn | PASS | [dep07](../test/results/th8-dep07-20261129-215508.json) |
| CONC01 | 10 request đặt cùng phòng, cùng giờ, gửi đồng thời | Đúng 1 thành công | 1 × 201, 9 × 409 | PASS | [conc01](../test/results/th8-conc01-20261129-215508.json) |

Kiểm tra dữ liệu sau restart (DEP06, DEP07) dựa vào volume `reservation_db_data`. Volume nằm ngoài vòng đời container nên vẫn còn sau `restart` và sau cả `down`/`up`.

## 5. Phân tích sự cố

### S1. Tắt hết Room Service nhưng người dùng nhận 401 thay vì 503

- **Hiện tượng:** Evidence DEP05 ngày 26/11 ghi `401 AUTHENTICATION_REQUIRED` với `path: "/error"`, dù request có JWT hợp lệ.
- **Nguyên nhân:** Lỗi kết nối tới Room không được bắt. Spring Boot chuyển request sang `/error`, mà `/error` lại bị Spring Security chặn bởi `denyAll()`, nên trả 401.
- **Ảnh hưởng:** Người dùng tưởng mình bị đăng xuất. Người vận hành đi tìm lỗi ở Auth thay vì ở Room, mất thời gian khắc phục.
- **Xử lý:** Mở `/error` trong cấu hình bảo mật, chuyển lỗi kết nối thành `RoomServiceUnavailableException`, và thêm handler trả 503/504/500 có cấu trúc.
- **Kết quả:** DEP05 ngày 29/11 trả đúng `503 ROOM_SERVICE_UNAVAILABLE`.

### S2. Container đã healthy nhưng API vẫn trả 503

- **Hiện tượng:** Lần chạy 21:40 ngày 29/11, ngay sau khi bật lại Room, bước lấy danh sách phòng qua Gateway trả 503 và test dừng lại.
- **Nguyên nhân:**
  - Instance mới gửi heartbeat tới Eureka theo chu kỳ 30 giây.
  - Gateway và Reservation làm mới danh sách từ Eureka theo chu kỳ 30 giây.
  - LoadBalancer giữ bộ nhớ đệm khoảng 35 giây.

  Trong khoảng thời gian đó, chưa có ai định tuyến được tới instance mới.
- **Ảnh hưởng:** Khoảng 35 giây sau khi phục hồi, người dùng chưa đăng ký được phòng. Dữ liệu không bị ảnh hưởng.
- **Xử lý:** Khi kiểm tra phục hồi, chờ đến khi nghiệp vụ chạy được, không chỉ chờ trạng thái container. Khi vận hành, không restart lặp lại mà chờ Eureka cập nhật.
- **Hướng cải tiến:** Rút ngắn chu kỳ heartbeat và chu kỳ làm mới danh sách.

Danh sách đầy đủ 14 tình huống sự cố nằm trong [`docs/operation/failure-analysis.md`](../operation/failure-analysis.md).
