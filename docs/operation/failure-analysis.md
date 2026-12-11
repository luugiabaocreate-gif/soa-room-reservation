# TH8 — Phân tích sự cố và cách xử lý an toàn

Tài liệu này không thay log bằng phỏng đoán. Khi có lỗi, luôn theo thứ tự: **quan sát → giới hạn phạm vi → xem log đúng service → sửa nguyên nhân → kiểm tra health/Eureka/business flow lại**.

| Mã | Dấu hiệu | Nguyên nhân thường gặp | Chẩn đoán | Cách xử lý an toàn |
|---|---|---|---|---|
| FA01 | `docker compose up` báo thiếu biến | Chưa có `.env` hoặc thiếu secret | `Test-Path .env`; xem message Compose | `Copy-Item .env.example .env`, thay hai placeholder; không commit `.env`. |
| FA02 | Bind port failed | Port host đã có process khác dùng | `netstat -ano \| findstr :8088` | Dừng process chiếm port hoặc đổi **host port** trong `.env`; không đổi Docker DNS nội bộ. |
| FA03 | Service `running` nhưng `unhealthy` | Spring/JPA chưa ready hoặc dependency chưa có | `docker compose logs --tail 150 <service>`; gọi `/actuator/health` | Đợi start period trước; kiểm tra DB/Rabbit/Registry. Không chỉ restart lặp vô hạn. |
| FA04 | Service không xuất hiện Eureka | Sai `EUREKA_DEFAULT_ZONE`, Registry chưa healthy, network lỗi | Log service + `service-registry`; xem dashboard | Trong Compose phải là `http://service-registry:8761/eureka/`, không phải `localhost`. Restart service sau khi Registry healthy. |
| FA05 | Reservation trả `ROOM_SERVICE_UNAVAILABLE` | Không còn Room Provider UP hoặc consumer không resolve | Eureka phải còn `ROOM-SERVICE`; xem Reservation/Room logs | Start `room-service-1`/`room-service-2`, chờ registration. Không tạo Reservation giả khi Room unavailable. |
| FA06 | UI báo `NETWORK_ERROR` | Gateway down, build UI dùng URL sai, hoặc CORS origin sai | Mở Gateway health; DevTools Network/Console; kiểm tra `.env` | Local: UI `5173` + Gateway `8088`. Public: set build-time `VITE_API_GATEWAY_BASE_URL` thành Gateway public thật, set `WEB_UI_ORIGIN` là actual UI origin, rồi rebuild/recreate. |
| FA07 | Auth/Room không kết nối PostgreSQL | DB chưa healthy, sai credentials/URL hoặc volume state lỗi | `docker compose ps`; log service + DB | Kiểm tra `*_DB_URL` nội bộ phải dùng `*-db:5432`; xác minh `.env`; không xóa volume trước khi backup/đánh giá data. |
| FA08 | Audit không nhận event | RabbitMQ chưa healthy, queue/credential/network lỗi | `docker compose logs audit-service rabbitmq reservation-service` | Khôi phục RabbitMQ, rồi test một Reservation mới. Nêu rõ event publish sau local commit; chưa có transactional outbox. |
| FA09 | Dữ liệu “mất” sau thao tác dọn Docker | Đã dùng `down -v` hoặc xóa named volume | `docker volume ls`; lịch sử command | Named volume đã xóa thì data local không tự quay lại. Dừng stack bằng `down` không `-v`; backup trước thao tác phá hủy. |
| FA10 | Một Room instance stop nhưng vẫn thấy trong Eureka một lúc | Eureka eviction/heartbeat có độ trễ | Dashboard, timestamp/log registration | Chờ registry cập nhật trước khi kết luận failover. Đây là đặc tính discovery, không phải bằng chứng Provider vẫn xử lý được. |

| FA11 | Tắt hết Room nhưng client nhận `401 AUTHENTICATION_REQUIRED` với `path=/error` | Exception chưa được bắt bị Spring Boot forward sang `/error`; `/error` không nằm trong `permitAll` nên `denyAll()` trả 401 | Body lỗi có `path: "/error"` thay vì path API thật (evidence DEP05 ngày 26/11) | **Đã sửa:** permit `/error` ở Room/Reservation/Auth; discovery probe dịch `ResourceAccessException` thành `RoomServiceUnavailableException`; `GlobalExceptionHandler` trả `503`/`504`/`500` có cấu trúc. |
| FA12 | Hai sinh viên cùng bấm đặt một phòng, một khung giờ → cả hai `CONFIRMED` | "Kiểm tra trùng rồi insert" chạy song song ở READ COMMITTED, không có khóa | CONC01 cho thấy nhiều hơn một `201` | **Đã sửa:** `pg_advisory_xact_lock(roomId)` trong transaction tạo Reservation; request cùng phòng xếp hàng, phòng khác không bị ảnh hưởng. Kiểm chứng bằng CONC01. |
| FA13 | Room Service chậm (chưa chết) | **Read** timeout 3 giây của RestClient | Body `ROOM_SERVICE_TIMEOUT` | Trả `504 Gateway Timeout`. Riêng **connect** timeout (instance đã `docker stop` nhưng Eureka/LoadBalancer còn giữ IP cũ) được coi là Provider không còn → `503 ROOM_SERVICE_UNAVAILABLE`. Lần chạy recovery 29/11 21:40 ghi nhận probe DEP05 là `504` do chưa tách hai loại timeout; đã sửa. |
| FA14 | Ngay sau `docker compose start`, container đã `healthy` nhưng API qua Gateway vẫn `503` | Eureka heartbeat (30 s) + registry fetch của Gateway/Reservation (30 s) + LoadBalancer cache (35 s): instance mới chưa được định tuyến tới | Lần chạy 29/11 21:40: DEP06 dừng với `No AVAILABLE room ... (HTTP 503)` ngay sau DEP05 | Đúng bài học TH8: *container healthy ≠ business available*. Script chờ `Wait-BusinessReady` (login → Room list → probe Reservation→Room) và ghi `businessRecoverySeconds`. Khi demo, chờ Eureka cập nhật thay vì restart lặp lại. |
| FA15 | Sau `docker compose stop` rồi `start` hai Room instance, mọi container `healthy`, Reservation gọi Room được nhưng API của Room qua Gateway trả `500` trong hơn 8 phút | Dịch vụ đăng ký vào Eureka bằng hostname của container. Khi khởi động lại, IP của container có thể thay đổi; DNS của Docker trả lời với TTL 600 s và API Gateway (Reactor Netty) giữ kết quả cũ, nên Gateway tiếp tục gọi IP cũ | TH9-10, lần chạy 20261211-202029: TC-REC-01 FAIL với `login=200 rooms=500 probe=200` sau 180 s; tổng cộng ít nhất 509 s. Log Gateway (`docs/testing/th9-10/results/gateway-connection-refused-20261211-202029.txt`) có 162 lần `Connection refused` tới `<hostname>/<IP>:<cổng>` của hai Room instance | `eureka.instance.prefer-ip-address=true` cho mọi Eureka client: Đăng ký bằng IP, Consumer không cần hỏi DNS. Sau khi sửa (lần chạy 20261211-211716): Nghiệp vụ sẵn sàng 34 s sau khi container healthy. Chi tiết: `docs/testing/th9-10/improvement-report.md`, mục C5. |
| FA16 | Đăng ký với `roomId` không tồn tại trả `500 INTERNAL_ERROR` thay vì `404 ROOM_NOT_FOUND` | Spring Retry không tìm thấy phương thức `@Recover` cho `RoomNotFoundException` nên bọc nó trong `ExhaustedRetryException`; handler bắt mọi `Exception` thêm ở TH8 xử lý lớp bọc này thành 500 | TH9-10, lần chạy 20261211-202029: TC-INT-02 FAIL, số Reservation không đổi (9 → 9) | Thêm `@Recover` nhận `RuntimeException` và ném lại nguyên ngoại lệ trong `RoomClient`. Sau khi sửa (lần chạy 20261211-211716): 404 `ROOM_NOT_FOUND`. Chi tiết: `docs/testing/th9-10/improvement-report.md`, mục C4. |
| FA17 | Khi Room dừng hoặc chậm, client chờ khoảng 19 s mới nhận `503`/`504`, dài hơn mức 10 s dự tính | Hai lớp retry chồng nhau: Spring Retry gọi 3 lần, trong mỗi lần LoadBalancer thử thêm instance còn lại; mỗi lời gọi chờ hết timeout 3 s | TH9-10, lần chạy 20261211-211716: TC-FAIL-01 mất 19048 ms, TC-FAIL-02 mất 19052 ms; ở TC-FAIL-02 log Room ghi 6 request cho một request đăng ký | Chưa sửa. Hướng xử lý: Chỉ giữ một lớp retry và giảm connect timeout. Chi tiết: `docs/testing/th9-10/communication-management.md`, mục 4 và mục 9. |

## Quy trình 5 phút khi demo lỗi

```powershell
# 1. Tình trạng containers
docker compose ps

# 2. Health rõ ràng
curl.exe http://localhost:8088/actuator/health

# 3. Tìm lỗi gần nhất
docker compose logs --tail 150

# 4. Chỉ nhìn service liên quan
docker compose logs --tail 150 reservation-service room-service-1 room-service-2

# 5. Khôi phục có chủ đích
docker compose restart <service-name>
```


## Điều không được làm để “chữa cháy”

- Không xóa volume (`down -v`) khi chưa hiểu nguyên nhân và chưa backup/test persistence.
- Không nhét secret vào Dockerfile, source code hoặc issue/screenshot.
- Không đổi `localhost` thành IP ngẫu nhiên giữa containers; dùng service name Docker hoặc Eureka Service ID đúng tầng.
- Không bật Actuator health details công khai để “dễ debug”. Đọc Docker log có kiểm soát thay vì làm lộ hạ tầng.
- Không kết luận “hệ thống ổn” chỉ vì container xanh; phải nhìn Actuator, Eureka và business flow.
