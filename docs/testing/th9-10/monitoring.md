# TH9-10 – Giám sát các dịch vụ (Nhiệm vụ 3)

## 1. Tổng quan

| Thành phần giám sát | Cách hệ thống đáp ứng | Bổ sung ở TH9-10 |
|---|---|---|
| Health Check | Spring Boot Actuator trên 7 tiến trình; Docker Compose dùng `/actuator/health` làm healthcheck | Tách liveness và readiness; readiness kiểm tra database của chính service |
| Logging | SLF4J + Logback, log ra stdout, Docker giữ tối đa 3 file × 10 MB mỗi container | Mỗi request có một dòng log kết thúc kèm thời gian xử lý |
| Request Trace / Correlation | Chưa có ở TH8 | Correlation ID xuyên Reservation → Auth, Room → Audit |
| Performance Monitoring | Chưa có ở TH8 | `durationMs` trong log, cảnh báo request từ 1000 ms, thời gian từng lần gọi Provider, endpoint `metrics` cho ADMIN |
| Failure Monitoring | Log lỗi kết nối và lỗi sau khi hết lượt retry | Thêm một dòng log cho mỗi lần gọi Provider thất bại |
| Service Availability | Kiểm thử DEP04–DEP07 ở TH8 | Kiểm thử lại theo mẫu test case, có đối chiếu health, response, dữ liệu và log |

## 2. Cấu hình Actuator

Cấu hình trong `application.properties` của Reservation Service (Room và Auth tương tự, không có `metrics`):

```properties
management.endpoints.web.exposure.include=health,info,metrics
management.endpoint.health.show-details=never
management.endpoint.health.probes.enabled=true
management.endpoint.health.group.liveness.include=livenessState
management.endpoint.health.group.readiness.include=readinessState,db
```

### Các endpoint giám sát được phép truy cập

| Endpoint | Ý nghĩa | Ai được gọi | Lý do |
|---|---|---|---|
| `/actuator/health` | Sức khỏe tổng thể | Công khai | Docker healthcheck gọi không có JWT; chỉ trả `UP` hoặc `DOWN` |
| `/actuator/health/liveness` | Tiến trình còn sống không | Công khai | Dùng cho công cụ điều phối |
| `/actuator/health/readiness` | Có sẵn sàng nhận request không | Công khai | Dùng cho công cụ điều phối |
| `/actuator/info` | Tên service và instance | Công khai | Không chứa thông tin nhạy cảm |
| `/actuator/metrics` | Chỉ số hoạt động | Chỉ vai trò ADMIN, chỉ trên Reservation Service | Chỉ số cho biết lưu lượng và hành vi của hệ thống |
| `env`, `beans`, `configprops`, `heapdump`, `loggers`... | Cấu hình và trạng thái nội bộ | Không ai: Không được phơi ra | Có thể lộ biến môi trường, cấu hình, dữ liệu trong bộ nhớ |

`show-details=never` khiến response của health chỉ có trường `status`, không có tên database hay chi tiết kết nối. Việc giới hạn `metrics` nằm ở `SecurityConfig` của Reservation Service:

```java
.requestMatchers("/actuator/metrics", "/actuator/metrics/**").hasRole("ADMIN")
.anyRequest().denyAll()
```

Kiểm chứng: TC-MON-01 (21 lần gọi health trên 7 tiến trình) và TC-MON-02 (không JWT nhận 401, sinh viên nhận 403, ADMIN nhận 200, `env` không trả 200).

### Liveness khác readiness ở điểm nào

| | Liveness | Readiness |
|---|---|---|
| Câu hỏi | Tiến trình có còn sống không? | Có phục vụ được request không? |
| Thành phần kiểm tra | Chỉ trạng thái của ứng dụng | Trạng thái của ứng dụng **và** kết nối database của chính service |
| Khi database dừng | Vẫn `UP` (HTTP 200) | `DOWN` (HTTP 503) |
| Hành động phù hợp khi thất bại | Khởi động lại tiến trình | Tạm ngừng chuyển request tới, không khởi động lại |

Hai nhóm được cấu hình khác nhau có chủ đích. Nếu liveness cũng kiểm tra database thì khi database gặp sự cố, công cụ điều phối sẽ khởi động lại một tiến trình đang hoàn toàn bình thường, và việc đó không giải quyết được gì. RabbitMQ không nằm trong readiness của Reservation vì giao tiếp với Audit là bất đồng bộ: Audit hay RabbitMQ gặp sự cố không được phép chặn việc đăng ký phòng.

Kiểm chứng: TC-MON-03 dừng `reservation-db` rồi so sánh hai endpoint.

## 3. Logging

### Định dạng

```properties
logging.pattern.level=%5p [cid=%X{correlationId:-}]
```

Mỗi dòng log có thời gian, mức log, Correlation ID, tên service, luồng xử lý, lớp ghi log và nội dung. Ví dụ dạng dòng log khi một request đăng ký thành công:

```text
INFO [cid=th910-...-trace01] ... [RESERVATION-SERVICE] ... RoomClient : Calling Room Service to verify roomId=1
INFO [cid=th910-...-trace01] ... [RESERVATION-SERVICE] ... RoomClient : Room Service answered for roomId=1 in 35 ms
INFO [cid=th910-...-trace01] ... [RESERVATION-SERVICE] ... ReservationEventPublisher : Published reservation lifecycle event: action=confirmed, reservationId=42
INFO [cid=th910-...-trace01] ... [RESERVATION-SERVICE] ... CorrelationIdFilter : Request completed: method=POST path=/api/v1/reservations status=201 durationMs=58
```

Các con số trong ví dụ chỉ để minh họa định dạng. Dòng log thật của từng lần chạy nằm trong file minh chứng `results/th910-trace-*.json`.

### Nội dung được ghi và không được ghi

| Được ghi | Không được ghi |
|---|---|
| Correlation ID, tên service, thao tác (method + path), HTTP status, thời gian xử lý | JWT, mật khẩu, service token, client secret |
| Sự kiện nghiệp vụ: Gọi Room để xác minh phòng nào, đã phát sự kiện cho đăng ký nào | Body của request và response |
| Lỗi tích hợp: Loại lỗi, lần gọi thất bại sau bao nhiêu ms, hết lượt retry | Query string (có thể chứa dữ liệu tìm kiếm của người dùng) |
| Mã phòng, mã đăng ký, mã người đăng ký (định danh nội bộ) | Họ tên, mục đích sử dụng phòng |

Dòng log kết thúc request chỉ ghi `request.getRequestURI()`, tức là đường dẫn không kèm query string. Người dùng cuối không bao giờ nhận stack trace: Chi tiết kỹ thuật chỉ nằm trong log, còn response là JSON có `status`, `code`, `message`, `path`.

### Log của ít nhất hai dịch vụ

Cả Reservation, Room và Auth đều có `CorrelationIdFilter`; Audit ghi log khi nhận sự kiện. Xem log:

```powershell
docker compose logs --tail 50 reservation-service
docker compose logs --tail 50 room-service-1 room-service-2
docker compose logs -f reservation-service room-service-1 audit-service
```

## 4. Correlation ID

Cơ chế:

1. `CorrelationIdFilter` chạy trước chuỗi filter bảo mật, nên cả request bị từ chối 401 hay 403 cũng có ID. Nó lấy header `X-Correlation-Id` của request nếu hợp lệ, nếu không thì sinh một UUID mới.
2. ID được đặt vào MDC của Logback, nên mọi dòng log ghi trong lúc xử lý request đều mang `cid=<ID>`.
3. ID được trả lại ở header `X-Correlation-Id` của response để client có thể báo lại khi cần hỗ trợ.
4. Khi Reservation gọi Room hoặc Auth, `CorrelationIdPropagationInterceptor` gắn ID vào request gửi đi. Provider nhận và ghi log với cùng ID.
5. Khi Reservation phát sự kiện, ID được gắn vào header của message RabbitMQ. Audit Service đọc header này và ghi log với cùng ID.

ID do client gửi chỉ được chấp nhận khi khớp `[A-Za-z0-9._-]{8,64}`. Lý do là giá trị này được in vào log: Nếu chấp nhận ký tự tùy ý, client có thể chèn nội dung trông như một dòng log khác. Giá trị không hợp lệ bị bỏ qua và thay bằng UUID mới (TC-TRACE-03).

Tìm một request trong log của tất cả dịch vụ:

```powershell
docker compose logs reservation-service room-service-1 room-service-2 audit-service | findstr "cid=<ID>"
```

Kiểm chứng: TC-TRACE-01 gửi một request có ID rồi đếm số dòng log mang ID đó ở Reservation, Room và Audit.

Giới hạn hiện tại: API Gateway chuyển tiếp header nhưng tự nó chưa ghi log theo Correlation ID.

## 5. Thời gian xử lý

| Nguồn | Cho biết | Ví dụ |
|---|---|---|
| Dòng `Request completed ... durationMs=` của mỗi service | Thời gian service đó xử lý một request | Reservation: Toàn bộ luồng đăng ký; Room: Riêng việc trả thông tin phòng |
| Dòng `Slow request completed` (mức WARN) | Request từ 1000 ms trở lên | Dễ lọc bằng `findstr "Slow request"` |
| Dòng `Room Service answered ... in N ms` | Thời gian Consumer chờ Provider cho mỗi lần gọi | Tách được thời gian của Provider khỏi thời gian của Consumer |
| Dòng `Room Service call failed ... after N ms` (WARN) | Mỗi lần gọi Provider thất bại mất bao lâu | Thấy rõ chi phí của từng lần retry |
| `/actuator/metrics/http.server.requests` (ADMIN) | Số request, tổng thời gian, thời gian lớn nhất | Lọc được theo `uri`, `status` |
| Script kiểm thử | Thời gian phía client của từng request | TC-PERF-01: min, trung bình, p95, max |

TC-PERF-01 gửi tuần tự 10 request đăng ký và 10 request truy vấn, rồi đối chiếu thời gian đo ở client với `durationMs` trong log của Reservation. Đây là phép đo chức năng và vận hành cơ bản với 20 request, không phải kiểm thử tải.

Kết quả của lần chạy 20261211-211716:

| Phép đo | Số request | Thành công | Nhỏ nhất | Trung bình | p95 | Lớn nhất |
|---|---|---|---|---|---|---|
| Tạo đăng ký, đo ở client | 10 | 10 (HTTP 201) | 23 ms | 29 ms | 40 ms | 40 ms |
| Truy vấn đăng ký, đo ở client | 10 | 10 (HTTP 200) | 15 ms | 22 ms | 32 ms | 32 ms |
| `durationMs` trong log của Reservation | 20 dòng | | 9 ms | 19 ms | 26 ms | 35 ms |

Không có request nào từ 1000 ms trở lên. Thời gian đo ở client lớn hơn thời gian trong log của Reservation vài mili giây, phần chênh là đoạn đi qua API Gateway và mạng.

## 6. Tình trạng dịch vụ khi dừng và khi khởi động lại

| Thao tác | Quan sát được | Test case |
|---|---|---|
| Dừng cả hai Room | Container Reservation vẫn `healthy`, `/actuator/health` của Reservation vẫn 200, nhưng đăng ký trả 503 | TC-FAIL-01 |
| Khởi động lại Room | Container `healthy` trước (30 giây), nghiệp vụ sẵn sàng sau đó một khoảng do Eureka cập nhật theo chu kỳ (thêm 34 giây ở lần chạy 20261211-211716) | TC-REC-01 |
| Dừng Audit | Đăng ký vẫn 201; sự kiện chờ trong hàng đợi | TC-FAIL-03 |
| Khởi động lại Audit | Log Audit xuất hiện sự kiện của đăng ký đã tạo lúc nó dừng | TC-REC-03 |
| Dừng `reservation-db` | Liveness 200, readiness 503 | TC-MON-03 |
| Khởi động lại `reservation-db` | Readiness trở lại 200 | TC-MON-03 |

Ba mức trạng thái cần phân biệt khi đọc các kết quả trên: Container đang chạy, ứng dụng khỏe, và nghiệp vụ thực hiện được. Mức trước đạt không có nghĩa mức sau đạt.

## 7. Bảng phân tích log của các kịch bản lỗi

| Kịch bản | Dấu hiệu ở response | Dấu hiệu trong log Consumer (Reservation) | Dấu hiệu trong log Provider | Kết luận về nguyên nhân | Cách xử lý |
|---|---|---|---|---|---|
| L1. Cả hai Room dừng (TC-FAIL-01) | 503 `ROOM_SERVICE_UNAVAILABLE` sau 8 đến 19 giây (hai lần đo) | `Calling Room Service to verify roomId=` lặp lại, mỗi lần kèm `Room Service call failed ... ResourceAccessException`, cuối cùng `Room Service remains unavailable after all retry attempts` | Log Room dừng ở các dòng tắt ứng dụng, không có request nào mang cùng `cid` | Lỗi ở Provider (không kết nối được), không phải ở Reservation hay Auth | Khởi động lại Room; Consumer đã tự bảo vệ: Không treo, không ghi dữ liệu |
| L2. Room chậm 5 giây (TC-FAIL-02) | 504 `ROOM_SERVICE_TIMEOUT` sau 19 giây | Ba dòng `Room Service call failed ... after ~6000 ms` (mỗi lần thử gồm hai lời gọi 3 giây tới hai instance), rồi `remains unavailable` | Sáu dòng `TEST-ONLY: delaying ...`, ba dòng ở mỗi instance, và `Slow request completed ... status=200 durationMs≈5000` với cùng `cid` | Provider vẫn hoạt động nhưng chậm hơn timeout 3 giây của Consumer | Consumer cắt request theo timeout; hướng mở rộng là bỏ một lớp retry, hoặc Circuit Breaker |
| L3. Phòng không tồn tại (TC-INT-02) | 404 `ROOM_NOT_FOUND` ngay lập tức | Một dòng `Calling Room Service`, một dòng `Room Service answered 404`; không có lần gọi lại | `Request completed ... status=404` với cùng `cid` | Lỗi nghiệp vụ, không phải sự cố hệ thống | Không cần xử lý; client sửa dữ liệu |
| L4. Audit dừng (TC-FAIL-03) | 201 bình thường | `Published reservation lifecycle event` | Log Audit không có sự kiện cho đến khi nó chạy lại, sau đó có `AUDIT EVENT RECEIVED` | Bước ghi nhận sự kiện bị trễ, nghiệp vụ không bị ảnh hưởng | Khởi động lại Audit; RabbitMQ giữ sự kiện |

Khi L1 xảy ra sau một khoảng đủ lâu để Eureka đã gỡ hết instance Room, Reservation biết ngay là không còn Provider nào và trả 503 mà không cần thử lại. Khi đó log không có dòng `remains unavailable`. Kết quả với người dùng vẫn là 503 có kiểm soát.

Phân tích sâu hơn về nguyên nhân và giải pháp của từng vấn đề giao tiếp nằm ở [communication-management.md](communication-management.md).
