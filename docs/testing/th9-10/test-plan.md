# TH9-10 – Kế hoạch kiểm thử hệ thống (Nhiệm vụ 1)

Đề tài: Hệ thống quản lý phòng học và đăng ký sử dụng phòng theo kiến trúc hướng dịch vụ.

Tài liệu này xác định phạm vi, đối tượng và cách kiểm thử cho bài thực hành 9-10. Hệ thống không tạo project mới: Toàn bộ kiểm thử chạy trên chính hệ thống đã xây dựng ở các bài 1–8.

## 1. Mục tiêu

Chứng minh hệ thống đạt bốn điều mà bài thực hành yêu cầu:

1. **Kiểm thử được** ở cấp API, nghiệp vụ và tích hợp dịch vụ.
2. **Quan sát được** qua health check, log và chỉ số vận hành cơ bản.
3. **Quản lý được giao tiếp** khi dịch vụ phụ thuộc bị chậm, lỗi hoặc không khả dụng, và khi request bị gửi lặp.
4. **Vận hành được trong tình huống lỗi** mà không tạo ra dữ liệu nghiệp vụ sai.

## 2. Bảng danh mục dịch vụ

| Dịch vụ (Service ID) | Trách nhiệm | Database | Vai trò | Phụ thuộc |
|---|---|---|---|---|
| API Gateway (`API-GATEWAY`, 8088) | Cổng vào duy nhất của client, định tuyến theo đường dẫn | Không có | Consumer của mọi service nghiệp vụ | Eureka |
| Service Registry (Eureka, 8761) | Danh bạ các instance đang hoạt động | Không có | Hạ tầng | Không |
| Auth Service (`AUTH-SERVICE`, 8083) | Đăng nhập, cấp JWT cho người dùng và service token cho Reservation | `auth_db` | Provider | `auth_db`, Eureka |
| Room Service (`ROOM-SERVICE`, 2 instance: 8080, 8084) | Quản lý phòng: Mã, loại, sức chứa, trạng thái | `room_db` (dùng chung giữa 2 instance) | Provider | `room_db`, Eureka |
| Reservation Service (`RESERVATION-SERVICE`, 8081) | Đăng ký, hủy, tra cứu đăng ký; kiểm tra trùng lịch | `reservation_db` | **Consumer** của Room và Auth; Provider đối với Gateway | `reservation_db`, Eureka, Auth, Room, RabbitMQ |
| Audit Service (`AUDIT-SERVICE`, 8082) | Ghi nhận sự kiện đăng ký và hủy | Không có (ghi log) | Consumer bất đồng bộ qua RabbitMQ | RabbitMQ, Eureka |

Mỗi service chỉ đọc và ghi database của chính nó. Reservation chỉ lưu `roomId` và `roomCode`, không có khóa ngoại sang `room_db`.

## 3. Consumer và Provider

| # | Consumer | Provider | Giao tiếp | Kiểu | API contract |
|---|---|---|---|---|---|
| G1 | Reservation Service | Room Service | `GET /api/v1/rooms/{id}` qua `http://ROOM-SERVICE` | Đồng bộ, REST | `integration/api-contract.md` |
| G2 | Reservation Service | Room Service | `GET /api/v2/rooms` (tra cứu phòng trống) | Đồng bộ, REST | `docs/th3-api-ui.md` |
| G3 | Reservation Service | Auth Service | `POST /api/v1/auth/service-token` qua `http://AUTH-SERVICE` | Đồng bộ, REST | `docs/th5-security-design.md` |
| G4 | Audit Service | Reservation Service | Sự kiện `reservation.confirmed`, `reservation.cancelled` qua RabbitMQ | Bất đồng bộ | `README.md` mục 5 |
| G5 | Client (Web UI, Postman) | Auth, Room, Reservation | Mọi API `/api/**` qua API Gateway | Đồng bộ, REST | Swagger của từng service |

Giao tiếp trọng tâm của bài này là **G1**: Reservation phải xác minh phòng với Room trước khi ghi đăng ký.

## 4. Luồng nghiệp vụ quan trọng

| Mã | Luồng | Dịch vụ tham gia | Mức ưu tiên |
|---|---|---|---|
| W1 | Đăng ký phòng | Gateway → Reservation → Auth, Room → `reservation_db` → RabbitMQ → Audit | Cao nhất |
| W2 | Hủy đăng ký | Gateway → Reservation → `reservation_db` → RabbitMQ → Audit | Cao |
| W3 | Tra cứu đăng ký | Gateway → Reservation → `reservation_db` | Trung bình |
| W4 | Đăng nhập | Gateway → Auth → `auth_db` | Cao (điều kiện của mọi luồng khác) |
| W5 | Tra cứu phòng | Gateway → Room → `room_db` | Trung bình |

Sơ đồ workflow của W1, gồm cả các nhánh lỗi:

![Workflow đăng ký phòng](diagrams/reservation-workflow.png)

Sơ đồ trình tự giao tiếp giữa các dịch vụ nằm ở [communication-management.md](communication-management.md).

## 5. API cần kiểm thử

| API | Dịch vụ | Dùng trong test case |
|---|---|---|
| `POST /api/v1/auth/login` | Auth | TC-API-01 |
| `GET /api/v2/rooms` | Room | TC-API-02 |
| `GET /api/v1/rooms/{id}` | Room | TC-API-03, và gián tiếp ở mọi test case tạo đăng ký |
| `POST /api/v1/reservations` | Reservation | TC-BUS, TC-INT, TC-NEG, TC-DUP, TC-FAIL, TC-REC |
| `GET /api/v1/reservations`, `GET /api/v2/reservations` | Reservation | TC-API-04, TC-API-05, TC-BUS-02 |
| `PATCH /api/v1/reservations/{id}/cancel` | Reservation | TC-BUS-05 đến TC-BUS-07 |
| `/actuator/health`, `/liveness`, `/readiness` | 7 tiến trình Spring Boot | TC-MON-01, TC-MON-03 |
| `/actuator/metrics` | Reservation | TC-MON-02 |

## 6. Các nhóm trường hợp cần kiểm thử

| Nhóm (theo Nhiệm vụ 1) | Nội dung trong hệ thống này | Test case |
|---|---|---|
| Thành công (Happy Path) | Đăng ký hợp lệ, truy vấn, hủy, đặt lại khung giờ đã giải phóng | TC-API-01 đến 04, TC-BUS-01, 02, 06, 08, TC-INT-01 |
| Dữ liệu không hợp lệ | Thiếu trường, thời gian sai, thời gian đã qua, JSON hỏng, số người bằng 0 | TC-NEG-01 đến 05 |
| Lỗi tích hợp (Provider trả lỗi nghiệp vụ) | Phòng không tồn tại (404), phòng bảo trì, vượt sức chứa | TC-INT-02, TC-INT-03, TC-BUS-04 |
| Dịch vụ không khả dụng | Cả hai Room dừng; Room chậm hơn timeout; Audit dừng; database của Reservation dừng | TC-FAIL-01, 02, 03, TC-MON-03 |
| Request lặp | Gửi lại cùng request; 10 request đồng thời; hủy hai lần | TC-DUP-01, TC-DUP-02, TC-BUS-07 |
| Khả năng phục hồi | Room chạy lại; Room hết chậm; Audit xử lý sự kiện tồn; database chạy lại | TC-REC-01, 02, 03, TC-MON-03 |
| Phân quyền | Không có JWT, sai vai trò, hủy đăng ký của người khác | TC-API-05, TC-API-06, TC-BUS-05 |
| Giám sát và truy vết | Health, endpoint bị giới hạn, Correlation ID, thời gian phản hồi | TC-MON-01, 02, TC-TRACE-01 đến 03, TC-PERF-01 |

## 7. Loại kiểm thử và số lượng

| Loại | Yêu cầu tối thiểu | Thực hiện | Công cụ |
|---|---|---|---|
| API Testing | 5 | 13 | Postman, script PowerShell |
| Business Testing | 5 | 13 | Postman, script PowerShell, JUnit |
| Integration Testing | 5 | 11 | Script PowerShell, Postman |
| Negative Testing | 3 | 17 | Postman, script PowerShell, JUnit |
| Failure Testing | 2 | 4 | Docker Compose + script PowerShell |
| Recovery Testing | 1 | 4 | Docker Compose + script PowerShell |

Một test case có thể thuộc nhiều loại; tổng cộng có 37 test case, mô tả đầy đủ ở [test-cases.md](test-cases.md).

Kiểm thử tự động bằng JUnit (Unit và Regression) đã có từ các bài trước và được bổ sung ở bài này:

| Lớp test | Nội dung | Ghi chú |
|---|---|---|
| `ReservationServiceCreateTest` | Quy tắc nghiệp vụ của luồng đăng ký, cô lập khỏi HTTP, database, RabbitMQ | Bổ sung test thời gian đã qua; đổi ngày cố định thành ngày tương đối |
| `CorrelationIdFilterTest` | Correlation ID: Giữ ID hợp lệ, tự sinh, thay ID không an toàn, dọn MDC | Mới |
| `ReservationPersistenceServiceLockTest`, `AvailabilityServiceTest`, `ReservationAccessPolicyTest`, `JwtTokenVerifierTest`, `JwtTokenServiceTest`, `RoomServicePatchTest` | Khóa chống trùng lịch, tra cứu phòng trống, quyền sở hữu, JWT, cập nhật phòng | Có từ bài 4–8, dùng làm Regression |

## 8. Bảy kịch bản bắt buộc (mục 8.2)

| Kịch bản | Test case | Nhóm trong script |
|---|---|---|
| 1. Luồng nghiệp vụ thành công | TC-BUS-01, TC-BUS-02, TC-INT-01 | FUNCTIONAL, TRACE |
| 2. Lỗi nghiệp vụ từ Provider | TC-INT-02, TC-INT-03, TC-BUS-04 | FUNCTIONAL |
| 3. Provider không khả dụng | TC-FAIL-01, TC-FAIL-03 | FAILURE, ASYNC |
| 4. Provider phản hồi chậm | TC-FAIL-02 | SLOW |
| 5. Request lặp | TC-DUP-01, TC-DUP-02, TC-BUS-07 | DUPLICATE, FUNCTIONAL |
| 6. Khả năng phục hồi | TC-REC-01, TC-REC-02, TC-REC-03 | FAILURE, SLOW, ASYNC |
| 7. Theo dõi một luồng giao tiếp | TC-TRACE-01, TC-TRACE-02, TC-TRACE-03 | TRACE |

## 9. Môi trường và dữ liệu kiểm thử

- **Môi trường:** Docker Compose trên máy cục bộ, 12 container, mọi request nghiệp vụ đi qua API Gateway `http://localhost:8088`.
- **Tài khoản demo:** `student01`, `student02` (STUDENT), `roommanager01` (ROOM_MANAGER), `admin01` (ADMIN). Mật khẩu demo dùng chung, chỉ có giá trị trong môi trường cục bộ.
- **Dữ liệu phòng:** Dữ liệu khởi tạo của Room Service, có phòng `AVAILABLE` và phòng `MAINTENANCE`.
- **Khung giờ đăng ký:** Mỗi request dùng một khung giờ ngẫu nhiên ở tương lai xa, nên chạy lại nhiều lần không bị trùng nhau.
- **Dọn dẹp:** Đăng ký do kiểm thử tạo ra được hủy ở cuối mỗi nhóm. Bản ghi vẫn còn ở trạng thái `CANCELLED` vì hệ thống không xóa dữ liệu.
- **Độ trễ thử nghiệm:** Chỉ tồn tại khi chạy kèm file `docker-compose.th9-slow-provider.yml`; mặc định tắt.

## 10. Cách thực hiện

| Cách | Lệnh | Phạm vi |
|---|---|---|
| Script tự động | `.\tests\th9-10\Invoke-TH910Evidence.ps1` | Cả 37 test case, sinh minh chứng và Test Execution Report |
| Chỉ một số nhóm | `.\tests\th9-10\Invoke-TH910Evidence.ps1 -Groups FUNCTIONAL,TRACE` | Các nhóm không đổi trạng thái container |
| Postman | `postman/TH9_10_Service_Testing.postman_collection.json` | 48 request; thư mục 0–6 chạy được bằng Runner, thư mục 7 chạy tay |
| JUnit | `cd reservation-service` rồi `.\mvnw.cmd test` | Unit và Regression |

Các nhóm `ASYNC`, `FAILURE`, `SLOW`, `READINESS` dừng và khởi động lại container. Script không bao giờ chạy `docker compose down -v`.

## 11. Tiêu chí đánh giá

- **PASS:** HTTP status, mã lỗi và trạng thái dữ liệu sau khi chạy đều đúng kết quả mong đợi.
- **FAIL:** Bất kỳ điều kiện nào ở trên không đạt. Test case FAIL được phân tích theo bốn nhóm nguyên nhân: Lỗi hệ thống, lỗi cấu hình, lỗi dữ liệu, lỗi test setup.
- **Nguyên tắc với dữ liệu:** Sau mọi test case lỗi, tổng số đăng ký của người dùng phải không đổi.
- **Nguyên tắc với minh chứng:** Không file minh chứng nào chứa JWT, mật khẩu hay giá trị trong `.env`.

## 12. Rủi ro khi kiểm thử

| Rủi ro | Cách xử lý |
|---|---|
| Ngay sau khi khởi động lại service, Eureka và LoadBalancer chưa cập nhật nên nghiệp vụ có thể trả 503 | Script chờ đến khi luồng nghiệp vụ thật chạy được, không chỉ chờ container healthy |
| Script dừng giữa chừng khi Provider đang bị làm chậm hoặc đang dừng | Mọi bước làm thay đổi container đều có khối `finally` để khôi phục; script in sẵn lệnh khôi phục bằng tay |
| JWT hết hạn sau 15 phút | Mỗi nhóm đăng nhập lại |
