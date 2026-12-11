# TH9-10 – Failure Testing và Recovery Testing (Nhiệm vụ 5)

Bài thực hành yêu cầu ít nhất 2 kịch bản dịch vụ phụ thuộc không khả dụng. Nhóm thực hiện 4 kịch bản, mỗi kịch bản gồm một phần Failure và một phần Recovery. Tất cả được tự động hóa trong `tests/th9-10/Invoke-TH910Evidence.ps1`.

| Kịch bản | Dịch vụ bị tác động | Failure | Recovery | Nhóm script | File minh chứng |
|---|---|---|---|---|---|
| F1 | Room Service: Dừng cả 2 instance | TC-FAIL-01 | TC-REC-01 | `FAILURE` | `th910-failure-*.json` |
| F2 | Room Service: Phản hồi chậm 5 giây | TC-FAIL-02 | TC-REC-02 | `SLOW` | `th910-slow-provider-*.json` |
| F3 | Audit Service: Dừng | TC-FAIL-03 | TC-REC-03 | `ASYNC` | `th910-async-*.json` |
| F4 | `reservation-db`: Dừng | TC-MON-03 | TC-MON-03 | `READINESS` | `th910-readiness-*.json` |

Kết quả thực tế (HTTP status, thời gian, PASS/FAIL) của từng lần chạy nằm trong `results/test-execution-report-<thời điểm>.md`. Tài liệu này mô tả cách làm, điều được kiểm tra và ý nghĩa của kết quả.

## F1. Provider không khả dụng: Dừng cả hai Room instance

**Failure (TC-FAIL-01, Kịch bản 3)**

| Bước | Thao tác | Điều được kiểm tra | Trường trong file minh chứng |
|---|---|---|---|
| 1 | Xác nhận workflow đang chạy bình thường | Luồng đăng nhập → danh sách phòng → Reservation gọi Room đều 200 | (điều kiện đầu vào) |
| 2 | Ghi tổng số đăng ký của `student01` | Trạng thái dữ liệu **trước** lỗi | `reservationsBefore` |
| 3 | `docker compose stop room-service-1 room-service-2` | | `steps` |
| 4 | Gửi `POST /api/v1/reservations` hợp lệ, kèm Correlation ID | Response và thời gian xử lý | `response.status`, `response.durationMs`, `response.body` |
| 5 | Kiểm tra Reservation | Container vẫn `healthy`, `/actuator/health` vẫn 200 | `consumerContainerHealth`, `consumerActuatorHealthHttp` |
| 6 | Đọc log Reservation theo Correlation ID | Số lần gọi Provider, dòng báo hết lượt retry | `providerCallAttemptsLogged`, `reservationServiceLog` |
| 7 | Ghi lại tổng số đăng ký | Trạng thái dữ liệu **sau** lỗi | `reservationsWhileProviderDown` |

Điều kiện PASS: HTTP 503 hoặc 504 với mã `ROOM_SERVICE_*`; thời gian dưới 30 giây; response không có stack trace; tổng số đăng ký không đổi; health của Reservation vẫn 200.

Ý nghĩa: Bước 5 và bước 4 đặt cạnh nhau cho thấy container chạy và ứng dụng khỏe không đồng nghĩa nghiệp vụ thực hiện được.

**Recovery (TC-REC-01, Kịch bản 6)**

| Bước | Thao tác | Điều được kiểm tra | Trường trong file minh chứng |
|---|---|---|---|
| 1 | `docker compose start room-service-1 room-service-2` | | `steps` |
| 2 | Chờ healthcheck | Thời gian đến khi container `healthy` | `secondsUntilContainersHealthy` |
| 3 | Gọi `/actuator/health/readiness` của Room | Ứng dụng sẵn sàng | `roomReadinessHttp` |
| 4 | Chờ luồng nghiệp vụ thật chạy được (tối đa 660 giây) | Thời gian đến khi nghiệp vụ sẵn sàng | `secondsUntilBusinessReady`, `secondsFromHealthyToBusinessReady` |
| 5 | Gửi lại **đúng request đã thất bại** | Lần này phải thành công | `response` |
| 6 | Tìm đăng ký trong danh sách | Dữ liệu được ghi đúng | `reservationFoundInData`, `reservationsAfterRecovery` |
| 7 | Đọc log | Log có lần gọi Room thành công | `reservationServiceLog` |

Điều kiện PASS: Container healthy, readiness 200, nghiệp vụ sẵn sàng trong vòng 120 giây sau khi container healthy, request trả 201 và đăng ký có trong dữ liệu.

Nếu thời gian phục hồi vượt 120 giây, script vẫn chờ để đo con số thật, ghi thêm các dòng log từ chối kết nối của API Gateway (`gatewayLogWhenRecoveryWasSlow`) và đánh FAIL. Lần chạy 20261211-202029 đã FAIL ở bước này; nguyên nhân và cách sửa ở [improvement-report.md](improvement-report.md), mục C5. Sau khi sửa, lần chạy 20261211-211716 mất 34 giây ở bước 4 và PASS.

Ý nghĩa: Bước 2 và bước 4 là hai mốc thời gian khác nhau. Container healthy chỉ chứng minh dịch vụ đã khởi động lại. Hệ thống chỉ được coi là phục hồi khi request nghiệp vụ chạy được, và khoảng chênh giữa hai mốc là thời gian Eureka và LoadBalancer cập nhật danh sách instance.

## F2. Provider phản hồi chậm

**Failure (TC-FAIL-02, Kịch bản 4)**

Cách tạo độ trễ: Room Service có `SimulatedDelayFilter`, chỉ tồn tại khi thuộc tính `testing.simulated-delay.enabled=true`. Mặc định là `false`. File `docker-compose.th9-slow-provider.yml` bật nó với độ trễ 5000 ms cho riêng `GET /api/v1/rooms/{id}`. Cơ chế này chỉ dùng trong môi trường kiểm thử.

| Tham số | Giá trị |
|---|---|
| Độ trễ của Provider | 5000 ms |
| Read timeout của Consumer | 3000 ms |
| Số lần gọi tối đa | 3, cách nhau 500 ms |
| Thời gian chờ của client | Ước tính ban đầu khoảng 10 giây; đo được 19 giây (xem mục kết quả đo) |

| Bước | Thao tác | Trường trong file minh chứng |
|---|---|---|
| 1 | Khởi động lại hai Room kèm file override để bật độ trễ | `steps` |
| 2 | Ghi tổng số đăng ký | `reservationsBefore` |
| 3 | Gửi request đăng ký, đo thời gian | `response.durationMs` |
| 4 | Quan sát response | `response.status`, `response.body` |
| 5 | Đọc log Consumer: Số lần gọi thất bại và thời gian mỗi lần | `failedAttemptsLogged`, `reservationServiceLog` |
| 6 | Đọc log Provider: Các request bị làm chậm | `providerRequestsDelayed`, `roomServiceLog` |
| 7 | Ghi lại tổng số đăng ký | `reservationsAfter` |
| 8 | Khởi động lại hai Room không kèm file override (luôn thực hiện, kể cả khi bước trước lỗi) | `steps` |

Điều kiện PASS: HTTP 504 `ROOM_SERVICE_TIMEOUT`; thời gian từ 3 đến dưới 30 giây; tổng số đăng ký không đổi.

Ý nghĩa: Consumer không chờ vô hạn. Đánh giá về retry trong tình huống này nằm ở [communication-management.md](communication-management.md), mục 4.

**Recovery (TC-REC-02):** Sau khi bỏ độ trễ và nghiệp vụ sẵn sàng, gửi lại đúng request đó và nhận 201.

## F3. Dịch vụ nhận sự kiện dừng

**Failure (TC-FAIL-03):** Dừng `audit-service`, tạo một đăng ký. Điều kiện PASS: Container Audit không chạy, request vẫn trả 201 `CONFIRMED`, và log Audit chưa có sự kiện của đăng ký đó.

**Recovery (TC-REC-03):** Khởi động lại `audit-service`, chờ healthy, rồi tìm trong log Audit dòng `AUDIT EVENT RECEIVED` có đúng `reservationId` đã tạo lúc nó dừng. Điều kiện PASS: Tìm thấy.

Ý nghĩa: Lỗi của bước ghi nhận sự kiện tách biệt với nghiệp vụ đăng ký. Sự kiện không mất vì RabbitMQ giữ nó trong hàng đợi bền vững `reservation.audit.queue` cho đến khi Audit chạy lại.

## F4. Database của Consumer dừng

**TC-MON-03:** Dừng `reservation-db`, gọi liveness và readiness của Reservation; khởi động lại database rồi gọi readiness cho đến khi phục hồi. Điều kiện PASS: Lúc database dừng, liveness 200 và readiness 503; sau khi database chạy lại, readiness 200.

Ý nghĩa: Xem [monitoring.md](monitoring.md), mục 2.

## Kết quả đo của lần chạy 20261211-211716

| Test case | Response | Thời gian | Số đo chính |
|---|---|---|---|
| TC-FAIL-01 | 503 `ROOM_SERVICE_UNAVAILABLE` | 19048 ms | 3 lần gọi Room, mỗi lần khoảng 6 giây; tổng số đăng ký 38 → 38; health của Reservation vẫn 200; response không có stack trace |
| TC-REC-01 | 201 `CONFIRMED` | 43 ms | Container healthy sau 30 giây; nghiệp vụ sẵn sàng sau thêm 34 giây (giới hạn 120 giây) |
| TC-FAIL-02 | 504 `ROOM_SERVICE_TIMEOUT` | 19052 ms | 3 lần thử thất bại, mỗi lần khoảng 6 giây; log Room có 6 request bị làm chậm; tổng số đăng ký 39 → 39 |
| TC-REC-02 | 201 `CONFIRMED` | 62 ms | Gửi lại đúng request đã thất bại |
| TC-FAIL-03 | 201 `CONFIRMED` | 25 ms | Container Audit ở trạng thái `exited`; log Audit chưa có sự kiện |
| TC-REC-03 | (không có request) | Trong vòng 11 giây | Audit nhận sự kiện của đăng ký đã tạo lúc nó dừng |
| TC-MON-03 | Liveness 200, readiness 503, rồi readiness 200 | Readiness 503 trả sau 30022 ms | Readiness trở lại 200 ngay khi database chạy lại |

Hai điểm rút ra từ số đo:

- TC-FAIL-01 và TC-FAIL-02 đều mất khoảng 19 giây, gần gấp đôi ước tính 10 giây. Nguyên nhân là hai lớp retry chồng nhau, phân tích ở [communication-management.md](communication-management.md), mục 4.
- Khi database dừng, endpoint readiness mất 30 giây mới trả 503 vì nó chờ hết thời gian lấy kết nối database. Công cụ giám sát gọi endpoint này cần đặt timeout dài hơn 30 giây, hoặc coi việc không trả lời là "chưa sẵn sàng".

Số liệu của lần chạy đầu (20261211-202029) và so sánh trước, sau nằm ở [improvement-report.md](improvement-report.md).

## Trạng thái dữ liệu trước và sau lỗi

Script dùng `totalElements` của `GET /api/v2/reservations` làm số đo trạng thái dữ liệu. Một sinh viên chỉ thấy đăng ký của chính mình, nên con số này chỉ đổi khi chính các request kiểm thử tạo ra dữ liệu.

| Kịch bản | Trước lỗi | Trong lúc lỗi | Sau phục hồi |
|---|---|---|---|
| F1 | N | N (request thất bại không tạo bản ghi) | N + 1 (request gửi lại thành công) |
| F2 | N | N | N + 1 |
| F3 | N | N + 1 (đăng ký vẫn thành công) | N + 1, và Audit đã ghi nhận sự kiện |

Giá trị N của từng lần chạy được ghi trong file minh chứng. Sau khi lấy minh chứng, script hủy các đăng ký thử nghiệm; bản ghi chuyển sang `CANCELLED` chứ không bị xóa.

Việc dữ liệu được bảo toàn khi khởi động lại container database và khi `docker compose down` rồi `up` đã được kiểm thử ở TH8 (DEP06, DEP07 trong `docs/testing/operation-test.md`).
