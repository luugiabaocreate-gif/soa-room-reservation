# TH9-10 – Quản lý giao tiếp giữa các dịch vụ (Nhiệm vụ 4)

## 1. Các giao tiếp và API contract

| # | Consumer → Provider | Lời gọi | Kiểu | Contract |
|---|---|---|---|---|
| G1 | Reservation → Room | `GET /api/v1/rooms/{id}` | Đồng bộ, REST, qua Service ID `ROOM-SERVICE` | `integration/api-contract.md` |
| G2 | Reservation → Room | `GET /api/v2/rooms` | Đồng bộ, REST | `docs/th3-api-ui.md` |
| G3 | Reservation → Auth | `POST /api/v1/auth/service-token` | Đồng bộ, REST, qua Service ID `AUTH-SERVICE` | `docs/th5-security-design.md` |
| G4 | Reservation → RabbitMQ → Audit | `reservation.confirmed`, `reservation.cancelled` | Bất đồng bộ | `README.md` mục 5 |
| G5 | Client → Gateway → các service | `/api/**` | Đồng bộ, REST | Swagger của từng service |

Contract của G1, giao tiếp trọng tâm:

| Tình huống | Provider (Room) trả | Consumer (Reservation) trả cho client |
|---|---|---|
| Phòng tồn tại | 200 với `id`, `code`, `capacity`, `status` | Tiếp tục nghiệp vụ |
| Phòng không tồn tại | 404 | 404 `ROOM_NOT_FOUND` |
| Phòng tồn tại nhưng không `AVAILABLE` hoặc không đủ chỗ | 200 | 409 `ROOM_NOT_AVAILABLE` |
| Không kết nối được, hoặc Room trả 5xx | Không có response, hoặc 5xx | 503 `ROOM_SERVICE_UNAVAILABLE` |
| Room trả lời chậm hơn 3 giây | Response đến quá muộn | 504 `ROOM_SERVICE_TIMEOUT` |

Consumer và Provider tương thích với nhau qua bốn trường của response. `RoomResponse` phía Reservation chỉ khai báo đúng bốn trường này, nên Room thêm trường mới không làm hỏng Reservation.

## 2. Sơ đồ trình tự

![Trình tự giao tiếp khi đăng ký phòng](diagrams/communication-sequence.png)

Sơ đồ workflow kèm các nhánh lỗi nằm ở [test-plan.md](test-plan.md).

## 3. Bảng phân tích các vấn đề giao tiếp

| Vấn đề | Tình huống trong hệ thống | Giải pháp | Trạng thái | Minh chứng |
|---|---|---|---|---|
| Timeout | Room không trả lời hoặc trả lời chậm, Reservation có thể treo theo | Connect timeout 3 s, read timeout 3 s cho cả Room và Auth | Đã triển khai (TH6), kiểm thử lại | TC-FAIL-02 |
| Error Handling | Phải xử lý ít nhất hai loại lỗi tích hợp | Bốn loại: 404, dữ liệu không đạt điều kiện, không kết nối được, timeout | Đã triển khai | TC-INT-02, TC-INT-03, TC-FAIL-01, TC-FAIL-02 |
| Error Mapping | Lỗi của Provider phải thành phản hồi có nghĩa với client | `GlobalExceptionHandler` đổi thành 404, 409, 503, 504 kèm `code` | Đã triển khai (TH6, TH8) | Như trên |
| Retry | Lỗi tạm thời có thể tự hết | Tối đa 3 lần, cách 500 ms, chỉ cho lỗi kết nối và 5xx; **không** retry với 404 | Đã triển khai, phân tích lại ở mục 4 | TC-INT-02, TC-FAIL-01, TC-FAIL-02 |
| Fallback | Khi Provider không đáp ứng được | Fallback an toàn: Trả lỗi có kiểm soát, không ghi dữ liệu. Không dùng dữ liệu thay thế | Đã triển khai, giải thích ở mục 5 | TC-FAIL-01 |
| Idempotency | Request tạo đăng ký bị gửi lặp | Quy tắc trùng lịch + khóa theo phòng: Request lặp nhận 409, không tạo dữ liệu trùng | Đã triển khai (TH8), phân tích ở mục 6 | TC-DUP-01, TC-DUP-02 |
| Correlation ID | Không theo dõi được một request qua nhiều dịch vụ | Header `X-Correlation-Id` truyền qua REST và RabbitMQ, có trong mọi dòng log | **Bổ sung ở TH9-10** | TC-TRACE-01 đến 03 |
| Circuit Breaker | Liên tục gọi một Provider đang lỗi | Phân tích ở mục 7; chưa triển khai, để ở phần mở rộng | Phân tích | - |
| Consistency | Nhiều dịch vụ phối hợp, một bước thất bại | Xác minh trước, ghi sau; sự kiện gửi sau khi ghi | Đã triển khai, phân tích ở mục 8 | TC-FAIL-01, TC-FAIL-03 |

## 4. Timeout và Retry

Cấu hình trong `reservation-service/src/main/resources/application.properties`:

```properties
room.service.connect-timeout-ms=3000
room.service.read-timeout-ms=3000
room.service.retry.max-attempts=3
room.service.retry.backoff-delay-ms=500
```

Chính sách retry trong `RoomClient`:

```java
@Retryable(
        retryFor = { ResourceAccessException.class, HttpServerErrorException.class },
        maxAttemptsExpression = "${room.service.retry.max-attempts}",
        backoff = @Backoff(delayExpression = "${room.service.retry.backoff-delay-ms}")
)
public RoomResponse getRoomById(Long roomId) { ... }
```

| Loại lỗi | Có retry không | Lý do |
|---|---|---|
| 404 từ Room | Không | Lỗi nghiệp vụ; gọi lại cho cùng kết quả |
| Phòng không `AVAILABLE`, không đủ chỗ | Không | Provider đã trả lời đúng; đây là quyết định nghiệp vụ |
| Không kết nối được | Có, tối đa 3 lần | Có thể là gián đoạn ngắn, hoặc LoadBalancer chọn trúng instance vừa dừng trong khi instance kia còn sống |
| Room trả 5xx | Có, tối đa 3 lần | Lỗi tạm thời phía Provider |
| Read timeout | Có, tối đa 3 lần | Xem đánh giá bên dưới |

**Vì sao retry ở đây an toàn:** Lời gọi được retry là `GET`, không thay đổi dữ liệu của Room. Gọi ba lần cũng không tạo ra gì trùng.

**Retry không phải giải pháp cho mọi lỗi.** Kịch bản Provider chậm (TC-FAIL-02) cho thấy mặt trái:

- Thời gian người dùng phải chờ dài hơn dự tính. Nhóm ước tính 3 × 3 s + 2 × 0,5 s = 10 giây, nhưng lần chạy 20261211-211716 đo được 19 giây trước khi nhận 504.
- Log của Room giải thích khoảng chênh: Với mỗi lần thử của `RoomClient`, Room nhận 2 request cách nhau 3 giây, mỗi instance một request (tổng cộng 6 request cho 3 lần thử). Tức là ngoài Spring Retry còn một lớp gọi lại nữa: Khi instance đầu lỗi, lời gọi được chuyển sang instance còn lại. Hệ thống không cấu hình gì cho lớp này; hành vi quan sát được khớp với mặc định của Spring Cloud LoadBalancer khi dự án có thư viện Spring Retry. Thời gian thực tế là 3 × (2 × 3 s) + 2 × 0,5 s = 19 giây.
- Provider vẫn xử lý xong cả sáu request sau khi Consumer đã bỏ cuộc, tức là một Provider đang quá tải lại nhận thêm việc.
- Nếu lời gọi là thao tác ghi thì mỗi lần retry có thể tạo một bản ghi. Hệ thống tránh được vì chỉ retry lời gọi đọc.

Vì vậy hệ thống giới hạn chặt số lần và khoảng cách, và không retry lời gọi nào có tác dụng ghi. Việc tạo đăng ký (`POST`) không bao giờ được Reservation tự gửi lại.

## 5. Fallback

Fallback đang dùng là **fail-safe**: Khi không xác minh được phòng, Reservation dừng nghiệp vụ, trả 503 hoặc 504 có cấu trúc và không ghi gì vào `reservation_db`. Hàm `@Recover` trong `RoomClient` thực hiện việc này sau khi hết lượt retry.

Hệ thống cố ý **không** dùng fallback kiểu "trả dữ liệu thay thế", ví dụ thông tin phòng lưu sẵn từ lần gọi trước, vì:

- Trạng thái phòng có thể đã đổi sang `MAINTENANCE`. Xác nhận đăng ký dựa trên dữ liệu cũ là tạo ra một đăng ký sai.
- Với nghiệp vụ đăng ký phòng, từ chối tạm thời ít gây hại hơn nhiều so với xác nhận nhầm.

Ở giao tiếp bất đồng bộ G4 thì khác: Nếu không gửi được sự kiện cho Audit, Reservation ghi log lỗi và vẫn trả 201. Lỗi của bước ghi nhận sự kiện không được làm hỏng nghiệp vụ đăng ký (TC-FAIL-03).

## 6. Request lặp và Idempotency

Nghiệp vụ có nguy cơ tạo dữ liệu trùng là `POST /api/v1/reservations`. Request có thể bị lặp khi người dùng bấm hai lần, khi mạng chập chờn khiến client gửi lại, hoặc khi nhiều người cùng đặt một khung giờ.

| API | Có nguy cơ trùng không | Cơ chế kiểm soát |
|---|---|---|
| `POST /api/v1/reservations` | Có | Quy tắc nghiệp vụ: Một phòng không có hai đăng ký `CONFIRMED` giao nhau về thời gian. Trước khi kiểm tra và ghi, giao dịch lấy khóa `pg_advisory_xact_lock(roomId)` nên các request đồng thời cho cùng một phòng được xử lý lần lượt |
| `PATCH .../cancel` | Thấp | Chỉ hủy được đăng ký đang `CONFIRMED`; lần thứ hai nhận 409 `RESERVATION_NOT_CANCELLABLE` |
| `GET` các loại | Không | Chỉ đọc |
| `POST /api/v1/auth/login` | Không | Mỗi lần cấp một token mới, không tạo dữ liệu nghiệp vụ |

Kết quả mong đợi: Gửi lặp tuần tự cho 201 rồi 409 (TC-DUP-01); 10 request đồng thời cho đúng một 201 và chín 409 (TC-DUP-02). Trong cả hai trường hợp chỉ có một đăng ký được tạo.

**Giới hạn hiện tại:** Khi client gửi lại vì không nhận được response của lần đầu, nó nhận 409 chứ không nhận lại kết quả 201 ban đầu. Client không phân biệt được "request trước của tôi đã thành công" với "người khác đã đặt khung giờ này"; nó phải truy vấn danh sách đăng ký để biết. Hướng mở rộng là header `Idempotency-Key`: Reservation lưu khóa cùng đăng ký và trả lại đúng kết quả cũ khi gặp lại khóa đó. Nhóm chưa triển khai vì dữ liệu đã được bảo vệ khỏi trùng, và phần còn thiếu chỉ là sự tiện lợi cho client.

Không phải API nào cũng cần Idempotency Key: Các API đọc và API hủy đã an toàn khi gửi lặp theo bảng trên.

## 7. Circuit Breaker

Circuit Breaker ngắt hẳn việc gọi một Provider trong một khoảng thời gian sau khi nó lỗi liên tục, để trả lỗi ngay thay vì bắt mỗi request chờ hết timeout.

Trong hệ thống này:

- **Lợi ích nếu có:** Khi Room chậm kéo dài, mỗi request đăng ký hiện chờ khoảng 19 giây rồi mới nhận 504 (số đo của TC-FAIL-02). Với Circuit Breaker, sau vài lần thất bại các request tiếp theo nhận lỗi ngay, và Room không bị gọi dồn.
- **Vì sao chưa triển khai:** Room chạy hai instance và LoadBalancer đã né được instance dừng; timeout cùng retry có giới hạn đã bảo đảm không request nào chờ vô hạn; quy mô thử nghiệm chưa có lưu lượng đủ lớn để việc chờ 19 giây gây cạn luồng xử lý. Thêm Resilience4j lúc này làm tăng cấu hình cần hiểu và cần kiểm thử mà chưa đổi được kết quả của test case nào.
- **Khi nào nên thêm:** Khi có nhiều người dùng đồng thời, hoặc khi Reservation phụ thuộc thêm Provider khác. Vị trí hợp lý là bọc `RoomClient.getRoomById`, mở mạch theo tỷ lệ lỗi và timeout.

## 8. Tính nhất quán khi nhiều dịch vụ phối hợp

Thứ tự các bước của luồng đăng ký được chọn để một bước thất bại không để lại trạng thái sai:

| Bước | Nếu thất bại | Trạng thái dữ liệu |
|---|---|---|
| 1. Kiểm tra JWT, dữ liệu, thời gian | 401, 403 hoặc 400 | Chưa gọi Provider, chưa ghi gì |
| 2. Xin service token từ Auth | 503 | Chưa ghi gì |
| 3. Gọi Room xác minh phòng | 404, 409, 503 hoặc 504 | Chưa ghi gì |
| 4. Khóa theo phòng, kiểm tra trùng, ghi `reservation_db` | 409 hoặc lỗi database, giao dịch được rollback | Không có bản ghi dở dang |
| 5. Gửi sự kiện cho Audit | Ghi log lỗi, vẫn trả 201 | Đăng ký đã `CONFIRMED`; Audit có thể thiếu sự kiện |

Nguyên tắc: **Xác minh trước, ghi sau.** Lời gọi sang Room nằm ngoài giao dịch database, nên không có giao dịch nào bị giữ mở trong lúc chờ một dịch vụ khác. Không có bước nào cần hoàn tác ở dịch vụ khác.

Điểm còn yếu là bước 5: Nếu RabbitMQ không nhận được sự kiện ngay sau khi database đã commit thì sự kiện đó mất, vì hệ thống chưa có Outbox. Với Audit Service dừng thì không mất, vì RabbitMQ giữ sự kiện trong hàng đợi bền vững (TC-FAIL-03, TC-REC-03).

## 9. Vấn đề còn tồn tại

| Vấn đề | Ảnh hưởng | Hướng xử lý |
|---|---|---|
| Khi Auth không khả dụng và service token trong bộ nhớ đã hết hạn, lỗi được báo là `ROOM_SERVICE_UNAVAILABLE` | Người vận hành có thể tìm nhầm ở Room; `cid` và dòng log lỗi vẫn chỉ ra lời gọi tới Auth | Tách ngoại lệ riêng cho lỗi lấy token và trả mã `AUTH_SERVICE_UNAVAILABLE` |
| Hai lớp retry chồng nhau: Spring Retry (3 lần) và LoadBalancer (thử thêm instance còn lại) | Request thất bại chờ khoảng 19 giây thay vì 10 giây như ước tính; Reservation gọi Room tới 6 lần cho một request (TC-FAIL-01, TC-FAIL-02; log Room ở TC-FAIL-02 ghi đủ 6 request) | Chỉ giữ một lớp: Tắt retry của LoadBalancer (`spring.cloud.loadbalancer.retry.enabled=false`) hoặc không retry khi lỗi là read timeout; giảm connect timeout; xa hơn là Circuit Breaker |
| Chưa có `Idempotency-Key` | Client gửi lại nhận 409 thay vì kết quả cũ | Như mục 6 |
| API Gateway chưa đặt timeout riêng và chưa ghi log theo Correlation ID | Gateway chờ theo service phía sau | Cấu hình response timeout và thêm filter ghi log ở Gateway |
| Chưa có Outbox cho sự kiện gửi Audit | Có thể mất sự kiện nếu RabbitMQ lỗi đúng lúc | Bảng Outbox trong `reservation_db` và tiến trình gửi lại |

## 10. Cấu hình, mã nguồn và minh chứng

| Nội dung | Vị trí |
|---|---|
| Timeout, retry | `reservation-service/src/main/resources/application.properties`, `config/RestClientConfig.java` |
| Gọi Provider, retry, fallback | `reservation-service/.../client/RoomClient.java` |
| Error mapping | `reservation-service/.../common/GlobalExceptionHandler.java` |
| Chống trùng lịch | `reservation-service/.../reservation/persistence/ReservationPersistenceService.java`, `RoomScheduleLock.java` |
| Correlation ID | `*/observability/CorrelationIdFilter.java`, `reservation-service/.../observability/CorrelationIdPropagationInterceptor.java`, `messaging/ReservationEventPublisher.java`, `audit-service/.../ReservationAuditConsumer.java` |
| Provider chậm (chỉ dùng khi kiểm thử) | `room-service/.../observability/SimulatedDelayFilter.java`, `docker-compose.th9-slow-provider.yml` |
| Minh chứng kiểm thử | `docs/testing/th9-10/results/` |
