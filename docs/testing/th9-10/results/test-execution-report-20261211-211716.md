# TH9-10 - Test Execution Report (lần chạy 20261211-211716)

- Thời gian chạy: 2026-12-11 21:17:16 đến 2026-12-11 21:22:43
- Môi trường: Docker Compose trên máy cục bộ, gọi qua API Gateway http://localhost:8088
- Nhóm kiểm thử đã chạy: FUNCTIONAL, DUPLICATE, MONITORING, TRACE, PERFORMANCE, ASYNC, FAILURE, SLOW, READINESS
- Kết quả: **37 PASS**, **0 FAIL**, 0 SKIPPED trên 37 test case
- Sinh tự động bởi `tests/th9-10/Invoke-TH910Evidence.ps1`; file minh chứng nằm cùng thư mục với báo cáo này.

## 1. Bảng tổng hợp

| Test Case ID | Loại | Expected | Actual | HTTP | Status | Evidence |
|---|---|---|---|---|---|---|
| TC-API-01 | API | HTTP 200; response có accessToken không rỗng | accessToken present=True; 85 ms | 200 | PASS | [th910-functional-20261211-211716.json](th910-functional-20261211-211716.json) |
| TC-API-02 | API | HTTP 200; content có ít nhất 1 phòng, mọi phòng có status AVAILABLE | 5 rooms returned, all AVAILABLE=True | 200 | PASS | [th910-functional-20261211-211716.json](th910-functional-20261211-211716.json) |
| TC-API-03 | API | HTTP 200; response có đủ id, code, capacity, status | room id=1 code=A101 capacity=60 status=AVAILABLE | 200 | PASS | [th910-functional-20261211-211716.json](th910-functional-20261211-211716.json) |
| TC-API-04 | API | HTTP 200; response có content và totalElements | totalElements=23 | 200 | PASS | [th910-functional-20261211-211716.json](th910-functional-20261211-211716.json) |
| TC-API-05 | API / Negative | HTTP 401; code AUTHENTICATION_REQUIRED; không lộ dữ liệu | code=AUTHENTICATION_REQUIRED | 401 | PASS | [th910-functional-20261211-211716.json](th910-functional-20261211-211716.json) |
| TC-API-06 | API / Negative | HTTP 403; code ACCESS_DENIED; không tạo đăng ký | code=ACCESS_DENIED | 403 | PASS | [th910-functional-20261211-211716.json](th910-functional-20261211-211716.json) |
| TC-BUS-01 | Business / Integration | HTTP 201; status CONFIRMED; requesterId được chuẩn hóa thành STUDENT-001 theo JWT; tổng số đăng ký tăng 1 | id=26 status=CONFIRMED requesterId=STUDENT-001; reservations 23 -> 24 | 201 | PASS | [th910-functional-20261211-211716.json](th910-functional-20261211-211716.json) |
| TC-BUS-02 | Business | student01 thấy đăng ký với status CONFIRMED; student02 không thấy đăng ký đó | student01 sees id=26 (CONFIRMED); student02 sees it=False | 200 | PASS | [th910-functional-20261211-211716.json](th910-functional-20261211-211716.json) |
| TC-BUS-03 | Business / Negative | HTTP 409; code ROOM_SCHEDULE_CONFLICT; không tạo đăng ký thứ hai | code=ROOM_SCHEDULE_CONFLICT | 409 | PASS | [th910-functional-20261211-211716.json](th910-functional-20261211-211716.json) |
| TC-BUS-04 | Business / Negative | HTTP 409; code ROOM_NOT_AVAILABLE; không tạo đăng ký | code=ROOM_NOT_AVAILABLE; capacity=60, requested=61 | 409 | PASS | [th910-functional-20261211-211716.json](th910-functional-20261211-211716.json) |
| TC-BUS-05 | Business / Negative | HTTP 403; code ACCESS_DENIED; trạng thái đăng ký không đổi | code=ACCESS_DENIED; reservation still CONFIRMED | 403 | PASS | [th910-functional-20261211-211716.json](th910-functional-20261211-211716.json) |
| TC-BUS-06 | Business | HTTP 200; status CANCELLED; bản ghi vẫn tồn tại với status CANCELLED | status=CANCELLED; record still exists=True | 200 | PASS | [th910-functional-20261211-211716.json](th910-functional-20261211-211716.json) |
| TC-BUS-07 | Business / Negative | HTTP 409; code RESERVATION_NOT_CANCELLABLE; trạng thái vẫn CANCELLED | code=RESERVATION_NOT_CANCELLABLE | 409 | PASS | [th910-functional-20261211-211716.json](th910-functional-20261211-211716.json) |
| TC-BUS-08 | Business | HTTP 201; status CONFIRMED | status=CONFIRMED id=27 | 201 | PASS | [th910-functional-20261211-211716.json](th910-functional-20261211-211716.json) |
| TC-INT-01 | Integration | HTTP 201 CONFIRMED; đăng ký có trong dữ liệu; log Reservation có dòng gọi Room và log Room có request tương ứng | id=30 CONFIRMED, found in data=True; log lines: reservation=4, room=1; 31 ms | 201 | PASS | [th910-trace-20261211-211716.json](th910-trace-20261211-211716.json) |
| TC-INT-02 | Integration / Negative | HTTP 404; code ROOM_NOT_FOUND; không tạo đăng ký; Consumer không gọi lại (không retry) | code=ROOM_NOT_FOUND; reservations 24 -> 24; Provider called 1 time(s), no retry | 404 | PASS | [th910-functional-20261211-211716.json](th910-functional-20261211-211716.json) |
| TC-INT-03 | Integration / Negative | HTTP 409; code ROOM_NOT_AVAILABLE; không tạo đăng ký | room id=3; code=ROOM_NOT_AVAILABLE; reservations 24 -> 24 | 409 | PASS | [th910-functional-20261211-211716.json](th910-functional-20261211-211716.json) |
| TC-NEG-01 | Negative / API | HTTP 400; code VALIDATION_ERROR; không gọi Provider, không lưu dữ liệu | code=VALIDATION_ERROR | 400 | PASS | [th910-functional-20261211-211716.json](th910-functional-20261211-211716.json) |
| TC-NEG-02 | Negative / Business | HTTP 400; code INVALID_RESERVATION_TIME; không lưu dữ liệu | code=INVALID_RESERVATION_TIME | 400 | PASS | [th910-functional-20261211-211716.json](th910-functional-20261211-211716.json) |
| TC-NEG-03 | Negative / Business | HTTP 400; code INVALID_RESERVATION_TIME; không lưu dữ liệu | code=INVALID_RESERVATION_TIME; startTime=2026-12-10T09:00:00 | 400 | PASS | [th910-functional-20261211-211716.json](th910-functional-20261211-211716.json) |
| TC-NEG-04 | Negative / API | HTTP 400; code INVALID_REQUEST_FORMAT; không lộ stack trace | code=INVALID_REQUEST_FORMAT; stack trace in response=False | 400 | PASS | [th910-functional-20261211-211716.json](th910-functional-20261211-211716.json) |
| TC-NEG-05 | Negative / API | HTTP 400; code VALIDATION_ERROR; không lưu dữ liệu | code=VALIDATION_ERROR | 400 | PASS | [th910-functional-20261211-211716.json](th910-functional-20261211-211716.json) |
| TC-DUP-01 | Business / Negative | Lần 1 HTTP 201; lần 2 HTTP 409 ROOM_SCHEDULE_CONFLICT; chỉ có 1 đăng ký được tạo | first=201, second=409 ROOM_SCHEDULE_CONFLICT; reservations 24 -> 25 | 201, 409 | PASS | [th910-duplicate-20261211-211716.json](th910-duplicate-20261211-211716.json) |
| TC-DUP-02 | Business / Negative | Đúng 1 request HTTP 201; các request còn lại HTTP 409 ROOM_SCHEDULE_CONFLICT | 10 parallel POST same room/slot -> 1 x 201, 9 x 409; reservations 25 -> 26 | 201 x1, 409 | PASS | [th910-duplicate-20261211-211716.json](th910-duplicate-20261211-211716.json) |
| TC-MON-01 | API | Tất cả HTTP 200 với status UP; response không chứa components hay details | 21 checks on 7 processes (health, liveness, readiness); not OK=0 | 200 | PASS | [th910-monitoring-20261211-211716.json](th910-monitoring-20261211-211716.json) |
| TC-MON-02 | API / Negative | Không JWT: 401; student01: 403; admin01: 200 và có chỉ số http.server.requests; /actuator/env không trả 200 | metrics: anonymous=401, student=403, admin=200 (http.server.requests listed=True); env as admin=403 | 401, 403, 200, 403 | PASS | [th910-monitoring-20261211-211716.json](th910-monitoring-20261211-211716.json) |
| TC-MON-03 | Failure / Recovery | Khi database dừng: Liveness vẫn HTTP 200 UP, readiness HTTP 503; sau khi database chạy lại: Readiness HTTP 200 | database stopped: liveness=200, readiness=503 (answered in 30022 ms); database started: readiness=200 after 0 s | 200, 503, 200 | PASS | [th910-readiness-20261211-211716.json](th910-readiness-20261211-211716.json) |
| TC-TRACE-01 | Integration | Response trả lại đúng ID; log của ít nhất 2 dịch vụ (Reservation, Room) có cùng ID; Audit Service cũng ghi cùng ID qua RabbitMQ | response header echoes id=True; same id in 3 services (reservation=4, room=1, audit=1 lines) | 201 | PASS | [th910-trace-20261211-211716.json](th910-trace-20261211-211716.json) |
| TC-TRACE-02 | API | HTTP 200; response có X-Correlation-Id dạng UUID | generated X-Correlation-Id=609b6544-6c81-460a-ac49-cd72c040da8e | 200 | PASS | [th910-trace-20261211-211716.json](th910-trace-20261211-211716.json) |
| TC-TRACE-03 | Negative | ID trả về là UUID mới; chuỗi do client gửi không xuất hiện trong log | sent an unsafe id; returned a new UUID=True; log lines containing the sent text=0 | 200 | PASS | [th910-trace-20261211-211716.json](th910-trace-20261211-211716.json) |
| TC-PERF-01 | API / Business | Mọi request trả đúng status (201 và 200); p95 dưới 3000 ms | POST x10: ok=10 min/avg/p95/max=23/29/40/40 ms; GET x10: ok=10 min/avg/p95/max=15/22/32/32 ms; server-side avg=19 ms over 20 log lines; requests >= 1000 ms: 0 | 201, 200 | PASS | [th910-performance-20261211-211716.json](th910-performance-20261211-211716.json) |
| TC-FAIL-01 | Integration / Failure | HTTP 503 ROOM_SERVICE_UNAVAILABLE (hoặc 504 ROOM_SERVICE_TIMEOUT) trong dưới 30 giây; response không có stack trace; tổng số đăng ký không đổi; container Reservation vẫn healthy | code=ROOM_SERVICE_UNAVAILABLE after 19048 ms (3 Provider call attempts logged); reservations 38 -> 38; Reservation container=healthy, /actuator/health=200 while the business flow fails | 503 | PASS | [th910-failure-20261211-211716.json](th910-failure-20261211-211716.json) |
| TC-REC-01 | Recovery / Integration | HTTP 201 CONFIRMED; đăng ký có trong dữ liệu; nghiệp vụ sẵn sàng trong vòng 120 giây sau khi container healthy | containers healthy after 30 s, business ready 34 s later (limit 120 s); same request now id=42 CONFIRMED, found in data=True; reservations 38 -> 39 | 201 | PASS | [th910-failure-20261211-211716.json](th910-failure-20261211-211716.json) |
| TC-FAIL-02 | Integration / Failure | HTTP 504 ROOM_SERVICE_TIMEOUT; tổng thời gian khoảng 10 giây (3 lần gọi, mỗi lần tối đa 3 giây); tổng số đăng ký không đổi | code=ROOM_SERVICE_TIMEOUT after 19052 ms; 3 timed-out attempts logged by the Consumer; Provider delayed 6 request(s); reservations 39 -> 39 | 504 | PASS | [th910-slow-provider-20261211-211716.json](th910-slow-provider-20261211-211716.json) |
| TC-REC-02 | Recovery / Integration | HTTP 201 CONFIRMED | delay removed; same request now id=43 CONFIRMED in 62 ms | 201 | PASS | [th910-slow-provider-20261211-211716.json](th910-slow-provider-20261211-211716.json) |
| TC-FAIL-03 | Integration / Failure | HTTP 201 CONFIRMED: Đăng ký không bị chặn vì giao tiếp với Audit là bất đồng bộ qua RabbitMQ | audit-service container=exited; reservation id=41 CONFIRMED; audit log lines for it while stopped=0 | 201 | PASS | [th910-async-20261211-211716.json](th910-async-20261211-211716.json) |
| TC-REC-03 | Recovery / Integration | Log Audit Service có dòng AUDIT EVENT RECEIVED với đúng reservationId | audit-service healthy=True; queued event for reservation id=41 consumed after restart=True (within 11 s) | - | PASS | [th910-async-20261211-211716.json](th910-async-20261211-211716.json) |

## 2. Chi tiết từng test case theo mẫu

### TC-API-01: Đăng nhập hợp lệ qua API Gateway

| Trường | Nội dung |
|---|---|
| Test Case ID | TC-API-01 |
| Test Case Name | Đăng nhập hợp lệ qua API Gateway |
| Test Type | API |
| Kịch bản bắt buộc (mục 8.2) | - |
| Objective | Kiểm tra API đăng nhập của Auth Service trả JWT khi tài khoản đúng |
| Preconditions | 12 container healthy |
| Input Data | POST /api/v1/auth/login; username=student01, mật khẩu demo |
| Steps | 1. Gửi request đăng nhập qua Gateway. 2. Kiểm tra HTTP status. 3. Kiểm tra response có accessToken. |
| Expected Result | HTTP 200; response có accessToken không rỗng |
| Actual Result | accessToken present=True; 85 ms |
| HTTP Status | 200 |
| Execution Status | PASS (2026-12-11 21:17:21) |
| Evidence | [th910-functional-20261211-211716.json](th910-functional-20261211-211716.json) |
| Analysis | Minh chứng chỉ ghi status và việc có token, không lưu nội dung JWT |
| Improvement | Không cần: Kết quả đúng thiết kế |

### TC-API-02: Lấy danh sách phòng đang trống (có phân trang)

| Trường | Nội dung |
|---|---|
| Test Case ID | TC-API-02 |
| Test Case Name | Lấy danh sách phòng đang trống (có phân trang) |
| Test Type | API |
| Kịch bản bắt buộc (mục 8.2) | - |
| Objective | Kiểm tra API truy vấn của Room Service qua Gateway: Lọc, phân trang, cấu trúc response |
| Preconditions | 12 container healthy; đã đăng nhập student01 qua API Gateway (http://localhost:8088) |
| Input Data | GET /api/v2/rooms?status=AVAILABLE&page=0&size=5 |
| Steps | 1. Gửi request kèm JWT. 2. Kiểm tra HTTP status. 3. Kiểm tra mảng content có ít nhất 1 phòng. |
| Expected Result | HTTP 200; content có ít nhất 1 phòng, mọi phòng có status AVAILABLE |
| Actual Result | 5 rooms returned, all AVAILABLE=True |
| HTTP Status | 200 |
| Execution Status | PASS (2026-12-11 21:17:21) |
| Evidence | [th910-functional-20261211-211716.json](th910-functional-20261211-211716.json) |
| Analysis | Kết quả đúng mong đợi |
| Improvement | Không cần: Kết quả đúng thiết kế |

### TC-API-03: Lấy chi tiết một phòng theo id

| Trường | Nội dung |
|---|---|
| Test Case ID | TC-API-03 |
| Test Case Name | Lấy chi tiết một phòng theo id |
| Test Type | API |
| Kịch bản bắt buộc (mục 8.2) | - |
| Objective | Kiểm tra đúng API mà Reservation Service (Consumer) dùng để xác minh phòng |
| Preconditions | 12 container healthy; đã đăng nhập student01 qua API Gateway (http://localhost:8088) |
| Input Data | GET /api/v1/rooms/{id} với id của một phòng AVAILABLE |
| Steps | 1. Gửi request kèm JWT. 2. Kiểm tra HTTP status. 3. Kiểm tra các trường id, code, capacity, status. |
| Expected Result | HTTP 200; response có đủ id, code, capacity, status |
| Actual Result | room id=1 code=A101 capacity=60 status=AVAILABLE |
| HTTP Status | 200 |
| Execution Status | PASS (2026-12-11 21:17:21) |
| Evidence | [th910-functional-20261211-211716.json](th910-functional-20261211-211716.json) |
| Analysis | Kết quả đúng mong đợi |
| Improvement | Không cần: Kết quả đúng thiết kế |

### TC-API-04: Truy vấn đăng ký có phân trang

| Trường | Nội dung |
|---|---|
| Test Case ID | TC-API-04 |
| Test Case Name | Truy vấn đăng ký có phân trang |
| Test Type | API |
| Kịch bản bắt buộc (mục 8.2) | - |
| Objective | Kiểm tra API truy vấn của Reservation Service: Phân trang và siêu dữ liệu |
| Preconditions | 12 container healthy; đã đăng nhập student01 qua API Gateway (http://localhost:8088) |
| Input Data | GET /api/v2/reservations?page=0&size=5 |
| Steps | 1. Gửi request kèm JWT. 2. Kiểm tra HTTP status. 3. Kiểm tra trường totalElements. |
| Expected Result | HTTP 200; response có content và totalElements |
| Actual Result | totalElements=23 |
| HTTP Status | 200 |
| Execution Status | PASS (2026-12-11 21:17:21) |
| Evidence | [th910-functional-20261211-211716.json](th910-functional-20261211-211716.json) |
| Analysis | Kết quả đúng mong đợi |
| Improvement | Không cần: Kết quả đúng thiết kế |

### TC-API-05: Gọi API không có JWT

| Trường | Nội dung |
|---|---|
| Test Case ID | TC-API-05 |
| Test Case Name | Gọi API không có JWT |
| Test Type | API / Negative |
| Kịch bản bắt buộc (mục 8.2) | - |
| Objective | Kiểm tra API từ chối request chưa xác thực bằng lỗi có cấu trúc |
| Preconditions | 12 container healthy |
| Input Data | GET /api/v1/reservations, không gửi header Authorization |
| Steps | 1. Gửi request không kèm JWT. 2. Kiểm tra HTTP status và mã lỗi. |
| Expected Result | HTTP 401; code AUTHENTICATION_REQUIRED; không lộ dữ liệu |
| Actual Result | code=AUTHENTICATION_REQUIRED |
| HTTP Status | 401 |
| Execution Status | PASS (2026-12-11 21:17:21) |
| Evidence | [th910-functional-20261211-211716.json](th910-functional-20261211-211716.json) |
| Analysis | Kết quả đúng mong đợi |
| Improvement | Không cần: Kết quả đúng thiết kế |

### TC-API-06: Tài khoản sai vai trò tạo đăng ký

| Trường | Nội dung |
|---|---|
| Test Case ID | TC-API-06 |
| Test Case Name | Tài khoản sai vai trò tạo đăng ký |
| Test Type | API / Negative |
| Kịch bản bắt buộc (mục 8.2) | - |
| Objective | Kiểm tra phân quyền theo vai trò: ROOM_MANAGER không được tạo đăng ký |
| Preconditions | Đã đăng nhập roommanager01 |
| Input Data | POST /api/v1/reservations với JWT của roommanager01 |
| Steps | 1. Gửi request tạo đăng ký hợp lệ bằng JWT của ROOM_MANAGER. 2. Kiểm tra HTTP status và mã lỗi. |
| Expected Result | HTTP 403; code ACCESS_DENIED; không tạo đăng ký |
| Actual Result | code=ACCESS_DENIED |
| HTTP Status | 403 |
| Execution Status | PASS (2026-12-11 21:17:21) |
| Evidence | [th910-functional-20261211-211716.json](th910-functional-20261211-211716.json) |
| Analysis | Kết quả đúng mong đợi |
| Improvement | Không cần: Kết quả đúng thiết kế |

### TC-BUS-01: Đăng ký phòng hợp lệ

| Trường | Nội dung |
|---|---|
| Test Case ID | TC-BUS-01 |
| Test Case Name | Đăng ký phòng hợp lệ |
| Test Type | Business / Integration |
| Kịch bản bắt buộc (mục 8.2) | Kịch bản 1 |
| Objective | Chứng minh luồng nghiệp vụ chính hoạt động: Reservation (Consumer) xác minh phòng với Room (Provider) rồi mới lưu |
| Preconditions | 12 container healthy; đã đăng nhập student01 qua API Gateway (http://localhost:8088) |
| Input Data | POST /api/v1/reservations; phòng AVAILABLE, khung giờ tương lai chưa ai đặt, 10 người; body cố ý gửi requesterId giả |
| Steps | 1. Ghi tổng số đăng ký của student01. 2. Gửi request tạo đăng ký. 3. Kiểm tra response. 4. Kiểm tra tổng số đăng ký tăng đúng 1. |
| Expected Result | HTTP 201; status CONFIRMED; requesterId được chuẩn hóa thành STUDENT-001 theo JWT; tổng số đăng ký tăng 1 |
| Actual Result | id=26 status=CONFIRMED requesterId=STUDENT-001; reservations 23 -> 24 |
| HTTP Status | 201 |
| Execution Status | PASS (2026-12-11 21:17:22) |
| Evidence | [th910-functional-20261211-211716.json](th910-functional-20261211-211716.json) |
| Analysis | Hệ thống không tin requesterId do client gửi mà lấy từ JWT |
| Improvement | Không cần: Kết quả đúng thiết kế |

### TC-BUS-02: Truy vấn đăng ký vừa tạo và kiểm tra quyền xem

| Trường | Nội dung |
|---|---|
| Test Case ID | TC-BUS-02 |
| Test Case Name | Truy vấn đăng ký vừa tạo và kiểm tra quyền xem |
| Test Type | Business |
| Kịch bản bắt buộc (mục 8.2) | Kịch bản 1 |
| Objective | Chứng minh dữ liệu được lưu đúng và sinh viên chỉ thấy đăng ký của chính mình |
| Preconditions | Đã chạy TC-BUS-01 |
| Input Data | GET /api/v1/reservations bằng JWT của student01, sau đó của student02 |
| Steps | 1. Truy vấn bằng student01, tìm id vừa tạo. 2. Truy vấn bằng student02, tìm cùng id. |
| Expected Result | student01 thấy đăng ký với status CONFIRMED; student02 không thấy đăng ký đó |
| Actual Result | student01 sees id=26 (CONFIRMED); student02 sees it=False |
| HTTP Status | 200 |
| Execution Status | PASS (2026-12-11 21:17:22) |
| Evidence | [th910-functional-20261211-211716.json](th910-functional-20261211-211716.json) |
| Analysis | Kết quả đúng mong đợi |
| Improvement | Không cần: Kết quả đúng thiết kế |

### TC-BUS-03: Đăng ký trùng khung giờ với người khác

| Trường | Nội dung |
|---|---|
| Test Case ID | TC-BUS-03 |
| Test Case Name | Đăng ký trùng khung giờ với người khác |
| Test Type | Business / Negative |
| Kịch bản bắt buộc (mục 8.2) | - |
| Objective | Kiểm tra quy tắc chống trùng lịch: Hai khoảng thời gian giao nhau trên cùng một phòng |
| Preconditions | Đã chạy TC-BUS-01 |
| Input Data | student02 đặt cùng phòng, bắt đầu muộn hơn 30 phút so với đăng ký ở TC-BUS-01 |
| Steps | 1. Gửi request bằng JWT của student02. 2. Kiểm tra HTTP status và mã lỗi. |
| Expected Result | HTTP 409; code ROOM_SCHEDULE_CONFLICT; không tạo đăng ký thứ hai |
| Actual Result | code=ROOM_SCHEDULE_CONFLICT |
| HTTP Status | 409 |
| Execution Status | PASS (2026-12-11 21:17:22) |
| Evidence | [th910-functional-20261211-211716.json](th910-functional-20261211-211716.json) |
| Analysis | Kết quả đúng mong đợi |
| Improvement | Không cần: Kết quả đúng thiết kế |

### TC-BUS-04: Số người vượt sức chứa của phòng

| Trường | Nội dung |
|---|---|
| Test Case ID | TC-BUS-04 |
| Test Case Name | Số người vượt sức chứa của phòng |
| Test Type | Business / Negative |
| Kịch bản bắt buộc (mục 8.2) | Kịch bản 2 |
| Objective | Kiểm tra Consumer đối chiếu dữ liệu Provider trả về với yêu cầu nghiệp vụ |
| Preconditions | 12 container healthy; đã đăng nhập student01 qua API Gateway (http://localhost:8088) |
| Input Data | POST /api/v1/reservations với attendeeCount = sức chứa của phòng + 1 |
| Steps | 1. Gửi request. 2. Kiểm tra HTTP status và mã lỗi. |
| Expected Result | HTTP 409; code ROOM_NOT_AVAILABLE; không tạo đăng ký |
| Actual Result | code=ROOM_NOT_AVAILABLE; capacity=60, requested=61 |
| HTTP Status | 409 |
| Execution Status | PASS (2026-12-11 21:17:22) |
| Evidence | [th910-functional-20261211-211716.json](th910-functional-20261211-211716.json) |
| Analysis | Provider trả HTTP 200 nhưng dữ liệu không đáp ứng điều kiện; Consumer phải tự phát hiện |
| Improvement | Không cần: Kết quả đúng thiết kế |

### TC-BUS-05: Sinh viên khác hủy đăng ký không phải của mình

| Trường | Nội dung |
|---|---|
| Test Case ID | TC-BUS-05 |
| Test Case Name | Sinh viên khác hủy đăng ký không phải của mình |
| Test Type | Business / Negative |
| Kịch bản bắt buộc (mục 8.2) | - |
| Objective | Kiểm tra quyền sở hữu khi hủy đăng ký |
| Preconditions | Đã chạy TC-BUS-01 |
| Input Data | PATCH /api/v1/reservations/{id}/cancel bằng JWT của student02 |
| Steps | 1. Gửi request hủy bằng student02. 2. Kiểm tra HTTP status. 3. Kiểm tra đăng ký vẫn CONFIRMED. |
| Expected Result | HTTP 403; code ACCESS_DENIED; trạng thái đăng ký không đổi |
| Actual Result | code=ACCESS_DENIED; reservation still CONFIRMED |
| HTTP Status | 403 |
| Execution Status | PASS (2026-12-11 21:17:22) |
| Evidence | [th910-functional-20261211-211716.json](th910-functional-20261211-211716.json) |
| Analysis | Kết quả đúng mong đợi |
| Improvement | Không cần: Kết quả đúng thiết kế |

### TC-BUS-06: Chủ đăng ký hủy đăng ký

| Trường | Nội dung |
|---|---|
| Test Case ID | TC-BUS-06 |
| Test Case Name | Chủ đăng ký hủy đăng ký |
| Test Type | Business |
| Kịch bản bắt buộc (mục 8.2) | - |
| Objective | Kiểm tra chuyển trạng thái CONFIRMED sang CANCELLED, không xóa dữ liệu |
| Preconditions | Đã chạy TC-BUS-01 |
| Input Data | PATCH /api/v1/reservations/{id}/cancel bằng JWT của student01 |
| Steps | 1. Gửi request hủy. 2. Kiểm tra response. 3. Truy vấn lại danh sách. |
| Expected Result | HTTP 200; status CANCELLED; bản ghi vẫn tồn tại với status CANCELLED |
| Actual Result | status=CANCELLED; record still exists=True |
| HTTP Status | 200 |
| Execution Status | PASS (2026-12-11 21:17:22) |
| Evidence | [th910-functional-20261211-211716.json](th910-functional-20261211-211716.json) |
| Analysis | Kết quả đúng mong đợi |
| Improvement | Không cần: Kết quả đúng thiết kế |

### TC-BUS-07: Hủy lần thứ hai một đăng ký đã hủy

| Trường | Nội dung |
|---|---|
| Test Case ID | TC-BUS-07 |
| Test Case Name | Hủy lần thứ hai một đăng ký đã hủy |
| Test Type | Business / Negative |
| Kịch bản bắt buộc (mục 8.2) | Kịch bản 5 |
| Objective | Kiểm tra request hủy bị gửi lặp không làm sai trạng thái |
| Preconditions | Đã chạy TC-BUS-06 |
| Input Data | PATCH /api/v1/reservations/{id}/cancel lần thứ hai |
| Steps | 1. Gửi lại request hủy. 2. Kiểm tra HTTP status và mã lỗi. |
| Expected Result | HTTP 409; code RESERVATION_NOT_CANCELLABLE; trạng thái vẫn CANCELLED |
| Actual Result | code=RESERVATION_NOT_CANCELLABLE |
| HTTP Status | 409 |
| Execution Status | PASS (2026-12-11 21:17:22) |
| Evidence | [th910-functional-20261211-211716.json](th910-functional-20261211-211716.json) |
| Analysis | Kết quả đúng mong đợi |
| Improvement | Không cần: Kết quả đúng thiết kế |

### TC-BUS-08: Đặt lại khung giờ vừa được giải phóng

| Trường | Nội dung |
|---|---|
| Test Case ID | TC-BUS-08 |
| Test Case Name | Đặt lại khung giờ vừa được giải phóng |
| Test Type | Business |
| Kịch bản bắt buộc (mục 8.2) | - |
| Objective | Kiểm tra đăng ký đã hủy không còn chiếm lịch của phòng |
| Preconditions | Đã chạy TC-BUS-06 |
| Input Data | student02 đặt đúng phòng và khung giờ của đăng ký đã hủy |
| Steps | 1. Gửi request tạo đăng ký. 2. Kiểm tra response. |
| Expected Result | HTTP 201; status CONFIRMED |
| Actual Result | status=CONFIRMED id=27 |
| HTTP Status | 201 |
| Execution Status | PASS (2026-12-11 21:17:22) |
| Evidence | [th910-functional-20261211-211716.json](th910-functional-20261211-211716.json) |
| Analysis | Quy tắc trùng lịch chỉ xét các đăng ký CONFIRMED |
| Improvement | Không cần: Kết quả đúng thiết kế |

### TC-INT-01: Provider trả phòng hợp lệ, Consumer hoàn tất nghiệp vụ

| Trường | Nội dung |
|---|---|
| Test Case ID | TC-INT-01 |
| Test Case Name | Provider trả phòng hợp lệ, Consumer hoàn tất nghiệp vụ |
| Test Type | Integration |
| Kịch bản bắt buộc (mục 8.2) | Kịch bản 1 |
| Objective | Chứng minh một workflow dùng 2 dịch vụ hoạt động đúng, có đủ response, dữ liệu và log của cả hai phía |
| Preconditions | 12 container healthy; đã đăng nhập student01 qua API Gateway (http://localhost:8088) |
| Input Data | POST /api/v1/reservations hợp lệ, kèm header X-Correlation-Id do người kiểm thử đặt |
| Steps | 1. Gửi request từ client tới Consumer. 2. Consumer gọi Provider GET /api/v1/rooms/{id}. 3. Kiểm tra response. 4. Kiểm tra đăng ký có trong danh sách. 5. Kiểm tra log Reservation Service và Room Service theo Correlation ID. |
| Expected Result | HTTP 201 CONFIRMED; đăng ký có trong dữ liệu; log Reservation có dòng gọi Room và log Room có request tương ứng |
| Actual Result | id=30 CONFIRMED, found in data=True; log lines: reservation=4, room=1; 31 ms |
| HTTP Status | 201 |
| Execution Status | PASS (2026-12-11 21:17:27) |
| Evidence | [th910-trace-20261211-211716.json](th910-trace-20261211-211716.json) |
| Analysis | Kết quả đúng mong đợi |
| Improvement | Không cần: Kết quả đúng thiết kế |

### TC-INT-02: Provider trả 404: Phòng không tồn tại

| Trường | Nội dung |
|---|---|
| Test Case ID | TC-INT-02 |
| Test Case Name | Provider trả 404: Phòng không tồn tại |
| Test Type | Integration / Negative |
| Kịch bản bắt buộc (mục 8.2) | Kịch bản 2 |
| Objective | Chứng minh Consumer chuyển lỗi nghiệp vụ của Provider thành phản hồi phù hợp và không ghi dữ liệu |
| Preconditions | 12 container healthy; đã đăng nhập student01 qua API Gateway (http://localhost:8088) |
| Input Data | POST /api/v1/reservations với roomId=999999 |
| Steps | 1. Ghi tổng số đăng ký. 2. Gửi request. 3. Kiểm tra response. 4. Kiểm tra tổng số đăng ký không đổi. 5. Kiểm tra log. |
| Expected Result | HTTP 404; code ROOM_NOT_FOUND; không tạo đăng ký; Consumer không gọi lại (không retry) |
| Actual Result | code=ROOM_NOT_FOUND; reservations 24 -> 24; Provider called 1 time(s), no retry |
| HTTP Status | 404 |
| Execution Status | PASS (2026-12-11 21:17:24) |
| Evidence | [th910-functional-20261211-211716.json](th910-functional-20261211-211716.json) |
| Analysis | 404 là lỗi nghiệp vụ, gọi lại cũng cho cùng kết quả nên không retry. Lần chạy 20261211-202029 trả 500 INTERNAL_ERROR: Lỗi hồi quy từ TH8 (xem improvement-report.md, mục C4) |
| Improvement | Đã triển khai: RoomClient có phương thức @Recover trả nguyên ngoại lệ nghiệp vụ về cho tầng xử lý lỗi |

### TC-INT-03: Provider trả phòng đang bảo trì

| Trường | Nội dung |
|---|---|
| Test Case ID | TC-INT-03 |
| Test Case Name | Provider trả phòng đang bảo trì |
| Test Type | Integration / Negative |
| Kịch bản bắt buộc (mục 8.2) | Kịch bản 2 |
| Objective | Chứng minh Consumer xử lý thông tin nghiệp vụ không đáp ứng điều kiện |
| Preconditions | Có ít nhất một phòng ở trạng thái MAINTENANCE |
| Input Data | POST /api/v1/reservations với id của phòng MAINTENANCE |
| Steps | 1. Tìm một phòng MAINTENANCE. 2. Gửi request. 3. Kiểm tra response. 4. Kiểm tra tổng số đăng ký không đổi. |
| Expected Result | HTTP 409; code ROOM_NOT_AVAILABLE; không tạo đăng ký |
| Actual Result | room id=3; code=ROOM_NOT_AVAILABLE; reservations 24 -> 24 |
| HTTP Status | 409 |
| Execution Status | PASS (2026-12-11 21:17:25) |
| Evidence | [th910-functional-20261211-211716.json](th910-functional-20261211-211716.json) |
| Analysis | Kết quả đúng mong đợi |
| Improvement | Không cần: Kết quả đúng thiết kế |

### TC-NEG-01: Thiếu trường bắt buộc

| Trường | Nội dung |
|---|---|
| Test Case ID | TC-NEG-01 |
| Test Case Name | Thiếu trường bắt buộc |
| Test Type | Negative / API |
| Kịch bản bắt buộc (mục 8.2) | - |
| Objective | Kiểm tra validation dữ liệu đầu vào |
| Preconditions | 12 container healthy; đã đăng nhập student01 qua API Gateway (http://localhost:8088) |
| Input Data | POST /api/v1/reservations, body không có startTime |
| Steps | 1. Gửi request. 2. Kiểm tra HTTP status và mã lỗi. |
| Expected Result | HTTP 400; code VALIDATION_ERROR; không gọi Provider, không lưu dữ liệu |
| Actual Result | code=VALIDATION_ERROR |
| HTTP Status | 400 |
| Execution Status | PASS (2026-12-11 21:17:25) |
| Evidence | [th910-functional-20261211-211716.json](th910-functional-20261211-211716.json) |
| Analysis | Kết quả đúng mong đợi |
| Improvement | Không cần: Kết quả đúng thiết kế |

### TC-NEG-02: Thời gian kết thúc trước thời gian bắt đầu

| Trường | Nội dung |
|---|---|
| Test Case ID | TC-NEG-02 |
| Test Case Name | Thời gian kết thúc trước thời gian bắt đầu |
| Test Type | Negative / Business |
| Kịch bản bắt buộc (mục 8.2) | - |
| Objective | Kiểm tra quy tắc về khoảng thời gian |
| Preconditions | 12 container healthy; đã đăng nhập student01 qua API Gateway (http://localhost:8088) |
| Input Data | POST /api/v1/reservations với endTime sớm hơn startTime |
| Steps | 1. Gửi request. 2. Kiểm tra HTTP status và mã lỗi. |
| Expected Result | HTTP 400; code INVALID_RESERVATION_TIME; không lưu dữ liệu |
| Actual Result | code=INVALID_RESERVATION_TIME |
| HTTP Status | 400 |
| Execution Status | PASS (2026-12-11 21:17:25) |
| Evidence | [th910-functional-20261211-211716.json](th910-functional-20261211-211716.json) |
| Analysis | Kết quả đúng mong đợi |
| Improvement | Không cần: Kết quả đúng thiết kế |

### TC-NEG-03: Đăng ký cho thời gian đã qua

| Trường | Nội dung |
|---|---|
| Test Case ID | TC-NEG-03 |
| Test Case Name | Đăng ký cho thời gian đã qua |
| Test Type | Negative / Business |
| Kịch bản bắt buộc (mục 8.2) | - |
| Objective | Kiểm tra hệ thống từ chối đăng ký phòng ở quá khứ |
| Preconditions | 12 container healthy; đã đăng nhập student01 qua API Gateway (http://localhost:8088) |
| Input Data | POST /api/v1/reservations với startTime là hôm qua |
| Steps | 1. Ghi tổng số đăng ký. 2. Gửi request. 3. Kiểm tra response. 4. Kiểm tra tổng số đăng ký không đổi. |
| Expected Result | HTTP 400; code INVALID_RESERVATION_TIME; không lưu dữ liệu |
| Actual Result | code=INVALID_RESERVATION_TIME; startTime=2026-12-10T09:00:00 |
| HTTP Status | 400 |
| Execution Status | PASS (2026-12-11 21:17:25) |
| Evidence | [th910-functional-20261211-211716.json](th910-functional-20261211-211716.json) |
| Analysis | Trước cải tiến (bản TH8), request này được chấp nhận với HTTP 201: Xem improvement-report.md |
| Improvement | Đã triển khai: Kiểm tra startTime phải ở tương lai trong ReservationService.validateTimeRange |

### TC-NEG-04: Body JSON sai định dạng

| Trường | Nội dung |
|---|---|
| Test Case ID | TC-NEG-04 |
| Test Case Name | Body JSON sai định dạng |
| Test Type | Negative / API |
| Kịch bản bắt buộc (mục 8.2) | - |
| Objective | Kiểm tra request không đọc được không gây lỗi 500 |
| Preconditions | 12 container healthy; đã đăng nhập student01 qua API Gateway (http://localhost:8088) |
| Input Data | POST /api/v1/reservations với JSON bị cắt dở |
| Steps | 1. Gửi request. 2. Kiểm tra HTTP status và mã lỗi. |
| Expected Result | HTTP 400; code INVALID_REQUEST_FORMAT; không lộ stack trace |
| Actual Result | code=INVALID_REQUEST_FORMAT; stack trace in response=False |
| HTTP Status | 400 |
| Execution Status | PASS (2026-12-11 21:17:25) |
| Evidence | [th910-functional-20261211-211716.json](th910-functional-20261211-211716.json) |
| Analysis | Kết quả đúng mong đợi |
| Improvement | Không cần: Kết quả đúng thiết kế |

### TC-NEG-05: Số người tham gia bằng 0

| Trường | Nội dung |
|---|---|
| Test Case ID | TC-NEG-05 |
| Test Case Name | Số người tham gia bằng 0 |
| Test Type | Negative / API |
| Kịch bản bắt buộc (mục 8.2) | - |
| Objective | Kiểm tra validation giá trị biên |
| Preconditions | 12 container healthy; đã đăng nhập student01 qua API Gateway (http://localhost:8088) |
| Input Data | POST /api/v1/reservations với attendeeCount=0 |
| Steps | 1. Gửi request. 2. Kiểm tra HTTP status và mã lỗi. |
| Expected Result | HTTP 400; code VALIDATION_ERROR; không lưu dữ liệu |
| Actual Result | code=VALIDATION_ERROR |
| HTTP Status | 400 |
| Execution Status | PASS (2026-12-11 21:17:25) |
| Evidence | [th910-functional-20261211-211716.json](th910-functional-20261211-211716.json) |
| Analysis | Kết quả đúng mong đợi |
| Improvement | Không cần: Kết quả đúng thiết kế |

### TC-DUP-01: Gửi lặp cùng một request đăng ký

| Trường | Nội dung |
|---|---|
| Test Case ID | TC-DUP-01 |
| Test Case Name | Gửi lặp cùng một request đăng ký |
| Test Type | Business / Negative |
| Kịch bản bắt buộc (mục 8.2) | Kịch bản 5 |
| Objective | Đánh giá khả năng kiểm soát khi client gửi lại đúng request tạo đăng ký |
| Preconditions | 12 container healthy; đã đăng nhập student01 qua API Gateway (http://localhost:8088) |
| Input Data | Hai request POST /api/v1/reservations giống hệt nhau, gửi lần lượt |
| Steps | 1. Ghi tổng số đăng ký. 2. Gửi request lần 1. 3. Gửi lại đúng request lần 2. 4. Kiểm tra tổng số đăng ký chỉ tăng 1. |
| Expected Result | Lần 1 HTTP 201; lần 2 HTTP 409 ROOM_SCHEDULE_CONFLICT; chỉ có 1 đăng ký được tạo |
| Actual Result | first=201, second=409 ROOM_SCHEDULE_CONFLICT; reservations 24 -> 25 |
| HTTP Status | 201, 409 |
| Execution Status | PASS (2026-12-11 21:17:25) |
| Evidence | [th910-duplicate-20261211-211716.json](th910-duplicate-20261211-211716.json) |
| Analysis | Không tạo dữ liệu trùng. Giới hạn: Lần gửi lại nhận 409 chứ không nhận lại kết quả 201 ban đầu |
| Improvement | Hướng mở rộng: Idempotency-Key để lần gửi lại nhận đúng kết quả của lần đầu |

### TC-DUP-02: Nhiều request đồng thời cho cùng một khung giờ

| Trường | Nội dung |
|---|---|
| Test Case ID | TC-DUP-02 |
| Test Case Name | Nhiều request đồng thời cho cùng một khung giờ |
| Test Type | Business / Negative |
| Kịch bản bắt buộc (mục 8.2) | Kịch bản 5 |
| Objective | Kiểm tra không xảy ra đăng ký trùng khi các request đến cùng lúc |
| Preconditions | 12 container healthy; đã đăng nhập student01 qua API Gateway (http://localhost:8088) |
| Input Data | 10 request POST /api/v1/reservations cùng phòng, cùng khung giờ, gửi song song |
| Steps | 1. Gửi 10 request song song. 2. Đếm số response 201 và 409. 3. Kiểm tra dữ liệu. |
| Expected Result | Đúng 1 request HTTP 201; các request còn lại HTTP 409 ROOM_SCHEDULE_CONFLICT |
| Actual Result | 10 parallel POST same room/slot -> 1 x 201, 9 x 409; reservations 25 -> 26 |
| HTTP Status | 201 x1, 409 |
| Execution Status | PASS (2026-12-11 21:17:25) |
| Evidence | [th910-duplicate-20261211-211716.json](th910-duplicate-20261211-211716.json) |
| Analysis | Nhờ khóa pg_advisory_xact_lock theo phòng bao quanh bước kiểm tra trùng và ghi |
| Improvement | Không cần: Kết quả đúng thiết kế |

### TC-MON-01: Health, liveness và readiness của các dịch vụ

| Trường | Nội dung |
|---|---|
| Test Case ID | TC-MON-01 |
| Test Case Name | Health, liveness và readiness của các dịch vụ |
| Test Type | API |
| Kịch bản bắt buộc (mục 8.2) | - |
| Objective | Kiểm tra các endpoint giám sát được phép truy cập hoạt động trên mọi tiến trình |
| Preconditions | 12 container healthy |
| Input Data | GET /actuator/health, /actuator/health/liveness, /actuator/health/readiness trên 7 tiến trình Spring Boot |
| Steps | 1. Gọi lần lượt 3 endpoint trên từng dịch vụ. 2. Kiểm tra HTTP status và trường status. 3. Kiểm tra response không có chi tiết nội bộ. |
| Expected Result | Tất cả HTTP 200 với status UP; response không chứa components hay details |
| Actual Result | 21 checks on 7 processes (health, liveness, readiness); not OK=0 |
| HTTP Status | 200 |
| Execution Status | PASS (2026-12-11 21:17:25) |
| Evidence | [th910-monitoring-20261211-211716.json](th910-monitoring-20261211-211716.json) |
| Analysis | Kết quả đúng mong đợi |
| Improvement | Không cần: Kết quả đúng thiết kế |

### TC-MON-02: Endpoint giám sát nhạy cảm bị giới hạn truy cập

| Trường | Nội dung |
|---|---|
| Test Case ID | TC-MON-02 |
| Test Case Name | Endpoint giám sát nhạy cảm bị giới hạn truy cập |
| Test Type | API / Negative |
| Kịch bản bắt buộc (mục 8.2) | - |
| Objective | Kiểm tra không mở Actuator tùy tiện: metrics chỉ cho ADMIN, env không được phơi ra |
| Preconditions | Đã đăng nhập student01 và admin01 |
| Input Data | GET /actuator/metrics và /actuator/env trên Reservation Service (cổng 8081) |
| Steps | 1. Gọi /actuator/metrics không có JWT. 2. Gọi bằng JWT của student01. 3. Gọi bằng JWT của admin01. 4. Gọi /actuator/env bằng JWT của admin01. |
| Expected Result | Không JWT: 401; student01: 403; admin01: 200 và có chỉ số http.server.requests; /actuator/env không trả 200 |
| Actual Result | metrics: anonymous=401, student=403, admin=200 (http.server.requests listed=True); env as admin=403 |
| HTTP Status | 401, 403, 200, 403 |
| Execution Status | PASS (2026-12-11 21:17:25) |
| Evidence | [th910-monitoring-20261211-211716.json](th910-monitoring-20261211-211716.json) |
| Analysis | Kết quả đúng mong đợi |
| Improvement | Không cần: Kết quả đúng thiết kế |

### TC-MON-03: Liveness và readiness khác nhau khi database dừng

| Trường | Nội dung |
|---|---|
| Test Case ID | TC-MON-03 |
| Test Case Name | Liveness và readiness khác nhau khi database dừng |
| Test Type | Failure / Recovery |
| Kịch bản bắt buộc (mục 8.2) | - |
| Objective | Chứng minh liveness và readiness không được cấu hình giống nhau một cách máy móc |
| Preconditions | 12 container healthy |
| Input Data | Dừng container reservation-db rồi gọi hai endpoint trên Reservation Service |
| Steps | 1. Dừng reservation-db. 2. Gọi /actuator/health/liveness. 3. Gọi /actuator/health/readiness. 4. Khởi động lại reservation-db. 5. Gọi lại readiness cho đến khi phục hồi. |
| Expected Result | Khi database dừng: Liveness vẫn HTTP 200 UP, readiness HTTP 503; sau khi database chạy lại: Readiness HTTP 200 |
| Actual Result | database stopped: liveness=200, readiness=503 (answered in 30022 ms); database started: readiness=200 after 0 s |
| HTTP Status | 200, 503, 200 |
| Execution Status | PASS (2026-12-11 21:22:43) |
| Evidence | [th910-readiness-20261211-211716.json](th910-readiness-20261211-211716.json) |
| Analysis | Tiến trình vẫn sống nên không cần khởi động lại; nó chỉ chưa sẵn sàng phục vụ vì mất database |
| Improvement | Không cần: Kết quả đúng thiết kế |

### TC-TRACE-01: Theo dõi một request qua nhiều dịch vụ bằng Correlation ID

| Trường | Nội dung |
|---|---|
| Test Case ID | TC-TRACE-01 |
| Test Case Name | Theo dõi một request qua nhiều dịch vụ bằng Correlation ID |
| Test Type | Integration |
| Kịch bản bắt buộc (mục 8.2) | Kịch bản 7 |
| Objective | Chứng minh có thể theo dõi một luồng đăng ký qua Reservation Service, Room Service và Audit Service |
| Preconditions | 12 container healthy; đã đăng nhập student01 qua API Gateway (http://localhost:8088) |
| Input Data | POST /api/v1/reservations kèm header X-Correlation-Id |
| Steps | 1. Gửi request có Correlation ID. 2. Consumer ghi log và truyền ID sang Provider. 3. Provider ghi log. 4. Đối chiếu log của các dịch vụ theo cùng ID. |
| Expected Result | Response trả lại đúng ID; log của ít nhất 2 dịch vụ (Reservation, Room) có cùng ID; Audit Service cũng ghi cùng ID qua RabbitMQ |
| Actual Result | response header echoes id=True; same id in 3 services (reservation=4, room=1, audit=1 lines) |
| HTTP Status | 201 |
| Execution Status | PASS (2026-12-11 21:17:27) |
| Evidence | [th910-trace-20261211-211716.json](th910-trace-20261211-211716.json) |
| Analysis | Kết quả đúng mong đợi |
| Improvement | Không cần: Kết quả đúng thiết kế |

### TC-TRACE-02: Hệ thống tự sinh Correlation ID

| Trường | Nội dung |
|---|---|
| Test Case ID | TC-TRACE-02 |
| Test Case Name | Hệ thống tự sinh Correlation ID |
| Test Type | API |
| Kịch bản bắt buộc (mục 8.2) | Kịch bản 7 |
| Objective | Kiểm tra request không kèm ID vẫn được gán ID để theo dõi |
| Preconditions | 12 container healthy; đã đăng nhập student01 qua API Gateway (http://localhost:8088) |
| Input Data | GET /api/v2/reservations không có header X-Correlation-Id |
| Steps | 1. Gửi request. 2. Kiểm tra header X-Correlation-Id của response. |
| Expected Result | HTTP 200; response có X-Correlation-Id dạng UUID |
| Actual Result | generated X-Correlation-Id=609b6544-6c81-460a-ac49-cd72c040da8e |
| HTTP Status | 200 |
| Execution Status | PASS (2026-12-11 21:17:27) |
| Evidence | [th910-trace-20261211-211716.json](th910-trace-20261211-211716.json) |
| Analysis | Kết quả đúng mong đợi |
| Improvement | Không cần: Kết quả đúng thiết kế |

### TC-TRACE-03: Correlation ID không hợp lệ bị thay thế

| Trường | Nội dung |
|---|---|
| Test Case ID | TC-TRACE-03 |
| Test Case Name | Correlation ID không hợp lệ bị thay thế |
| Test Type | Negative |
| Kịch bản bắt buộc (mục 8.2) | Kịch bản 7 |
| Objective | Kiểm tra giá trị do client gửi không thể chèn nội dung giả vào log |
| Preconditions | 12 container healthy; đã đăng nhập student01 qua API Gateway (http://localhost:8088) |
| Input Data | GET /api/v2/reservations với X-Correlation-Id chứa khoảng trắng và chữ giả dạng dòng log |
| Steps | 1. Gửi request. 2. Kiểm tra ID trả về khác giá trị đã gửi. 3. Tìm chuỗi giả trong log. |
| Expected Result | ID trả về là UUID mới; chuỗi do client gửi không xuất hiện trong log |
| Actual Result | sent an unsafe id; returned a new UUID=True; log lines containing the sent text=0 |
| HTTP Status | 200 |
| Execution Status | PASS (2026-12-11 21:17:29) |
| Evidence | [th910-trace-20261211-211716.json](th910-trace-20261211-211716.json) |
| Analysis | Kết quả đúng mong đợi |
| Improvement | Không cần: Kết quả đúng thiết kế |

### TC-PERF-01: Đo thời gian phản hồi của 20 request

| Trường | Nội dung |
|---|---|
| Test Case ID | TC-PERF-01 |
| Test Case Name | Đo thời gian phản hồi của 20 request |
| Test Type | API / Business |
| Kịch bản bắt buộc (mục 8.2) | - |
| Objective | Ghi nhận thời gian xử lý trong điều kiện thử nghiệm và nhận diện request chậm |
| Preconditions | 12 container healthy; đã đăng nhập student01 qua API Gateway (http://localhost:8088) |
| Input Data | 10 request POST /api/v1/reservations (mỗi request một khung giờ riêng) và 10 request GET /api/v2/reservations, gửi tuần tự |
| Steps | 1. Gửi 10 request tạo đăng ký, đo thời gian từng request. 2. Gửi 10 request truy vấn. 3. Tính min, trung bình, p95, max. 4. Đối chiếu durationMs trong log của Reservation Service. 5. Hủy các đăng ký thử nghiệm. |
| Expected Result | Mọi request trả đúng status (201 và 200); p95 dưới 3000 ms |
| Actual Result | POST x10: ok=10 min/avg/p95/max=23/29/40/40 ms; GET x10: ok=10 min/avg/p95/max=15/22/32/32 ms; server-side avg=19 ms over 20 log lines; requests >= 1000 ms: 0 |
| HTTP Status | 201, 200 |
| Execution Status | PASS (2026-12-11 21:17:32) |
| Evidence | [th910-performance-20261211-211716.json](th910-performance-20261211-211716.json) |
| Analysis | Đây là đo chức năng và vận hành cơ bản với 20 request tuần tự, không phải kiểm thử tải |
| Improvement | Không cần: Kết quả đúng thiết kế |

### TC-FAIL-01: Provider không khả dụng: Dừng cả hai Room instance

| Trường | Nội dung |
|---|---|
| Test Case ID | TC-FAIL-01 |
| Test Case Name | Provider không khả dụng: Dừng cả hai Room instance |
| Test Type | Integration / Failure |
| Kịch bản bắt buộc (mục 8.2) | Kịch bản 3 |
| Objective | Kiểm tra Consumer khi Provider dừng: Không chờ vô hạn, trả lỗi phù hợp, không ghi dữ liệu sai |
| Preconditions | Workflow đăng ký đang hoạt động bình thường |
| Input Data | POST /api/v1/reservations hợp lệ trong lúc room-service-1 và room-service-2 đã dừng |
| Steps | 1. Ghi tổng số đăng ký. 2. Dừng room-service-1 và room-service-2. 3. Gửi request từ client. 4. Đo thời gian và quan sát response. 5. Kiểm tra container và health của Reservation Service. 6. Kiểm tra log Reservation Service. 7. Kiểm tra tổng số đăng ký. |
| Expected Result | HTTP 503 ROOM_SERVICE_UNAVAILABLE (hoặc 504 ROOM_SERVICE_TIMEOUT) trong dưới 30 giây; response không có stack trace; tổng số đăng ký không đổi; container Reservation vẫn healthy |
| Actual Result | code=ROOM_SERVICE_UNAVAILABLE after 19048 ms (3 Provider call attempts logged); reservations 38 -> 38; Reservation container=healthy, /actuator/health=200 while the business flow fails |
| HTTP Status | 503 |
| Execution Status | PASS (2026-12-11 21:18:20) |
| Evidence | [th910-failure-20261211-211716.json](th910-failure-20261211-211716.json) |
| Analysis | Container Reservation chạy và health UP nhưng nghiệp vụ đăng ký không thực hiện được: Ba mức trạng thái khác nhau |
| Improvement | Hướng mở rộng: Circuit Breaker để trả lỗi ngay khi Provider đã được biết là đang dừng |

### TC-REC-01: Phục hồi sau khi Room Service khởi động lại

| Trường | Nội dung |
|---|---|
| Test Case ID | TC-REC-01 |
| Test Case Name | Phục hồi sau khi Room Service khởi động lại |
| Test Type | Recovery / Integration |
| Kịch bản bắt buộc (mục 8.2) | Kịch bản 6 |
| Objective | Chứng minh hệ thống phục hồi về mặt nghiệp vụ, không chỉ là container đã chạy lại |
| Preconditions | Đã chạy TC-FAIL-01 |
| Input Data | Gửi lại đúng request đã thất bại ở TC-FAIL-01 |
| Steps | 1. Khởi động lại hai Room instance. 2. Chờ health check healthy. 3. Chờ nghiệp vụ sẵn sàng và đo thời gian. 4. Gửi lại request. 5. Kiểm tra dữ liệu và log. |
| Expected Result | HTTP 201 CONFIRMED; đăng ký có trong dữ liệu; nghiệp vụ sẵn sàng trong vòng 120 giây sau khi container healthy |
| Actual Result | containers healthy after 30 s, business ready 34 s later (limit 120 s); same request now id=42 CONFIRMED, found in data=True; reservations 38 -> 39 |
| HTTP Status | 201 |
| Execution Status | PASS (2026-12-11 21:19:26) |
| Evidence | [th910-failure-20261211-211716.json](th910-failure-20261211-211716.json) |
| Analysis | Container healthy chưa có nghĩa nghiệp vụ đã phục hồi. Lần chạy 20261211-202029: Gateway vẫn trả 500 cho API của Room hơn 8 phút sau khi container healthy (xem improvement-report.md, mục C5) |
| Improvement | Đã triển khai: Các dịch vụ đăng ký vào Eureka bằng địa chỉ IP (eureka.instance.prefer-ip-address=true) |

### TC-FAIL-02: Provider phản hồi chậm hơn timeout của Consumer

| Trường | Nội dung |
|---|---|
| Test Case ID | TC-FAIL-02 |
| Test Case Name | Provider phản hồi chậm hơn timeout của Consumer |
| Test Type | Integration / Failure |
| Kịch bản bắt buộc (mục 8.2) | Kịch bản 4 |
| Objective | Chứng minh Consumer không chờ vô hạn và đánh giá tác động của retry |
| Preconditions | Room Service chạy với độ trễ thử nghiệm 5 giây (docker-compose.th9-slow-provider.yml); timeout đọc của Consumer là 3 giây |
| Input Data | POST /api/v1/reservations hợp lệ |
| Steps | 1. Bật độ trễ thử nghiệm trên Provider. 2. Ghi tổng số đăng ký. 3. Gửi request và đo thời gian. 4. Quan sát response. 5. Kiểm tra log Consumer (số lần gọi và thời gian mỗi lần). 6. Kiểm tra log Provider. 7. Tắt độ trễ thử nghiệm. |
| Expected Result | HTTP 504 ROOM_SERVICE_TIMEOUT; tổng thời gian khoảng 10 giây (3 lần gọi, mỗi lần tối đa 3 giây); tổng số đăng ký không đổi |
| Actual Result | code=ROOM_SERVICE_TIMEOUT after 19052 ms; 3 timed-out attempts logged by the Consumer; Provider delayed 6 request(s); reservations 39 -> 39 |
| HTTP Status | 504 |
| Execution Status | PASS (2026-12-11 21:20:54) |
| Evidence | [th910-slow-provider-20261211-211716.json](th910-slow-provider-20261211-211716.json) |
| Analysis | Retry làm thời gian chờ của người dùng tăng gấp ba. Provider vẫn xử lý xong cả ba request sau khi Consumer đã bỏ cuộc; vì đây là GET nên không gây trùng dữ liệu |
| Improvement | Hướng mở rộng: Circuit Breaker, hoặc không retry khi lỗi là read timeout |

### TC-REC-02: Phục hồi sau khi Provider hết chậm

| Trường | Nội dung |
|---|---|
| Test Case ID | TC-REC-02 |
| Test Case Name | Phục hồi sau khi Provider hết chậm |
| Test Type | Recovery / Integration |
| Kịch bản bắt buộc (mục 8.2) | Kịch bản 6 |
| Objective | Kiểm tra workflow trở lại bình thường khi Provider phản hồi nhanh trở lại |
| Preconditions | Đã chạy TC-FAIL-02 và đã tắt độ trễ thử nghiệm |
| Input Data | Gửi lại đúng request đã thất bại ở TC-FAIL-02 |
| Steps | 1. Khởi động lại Provider không có độ trễ. 2. Chờ nghiệp vụ sẵn sàng. 3. Gửi lại request. 4. Kiểm tra response. |
| Expected Result | HTTP 201 CONFIRMED |
| Actual Result | delay removed; same request now id=43 CONFIRMED in 62 ms |
| HTTP Status | 201 |
| Execution Status | PASS (2026-12-11 21:21:57) |
| Evidence | [th910-slow-provider-20261211-211716.json](th910-slow-provider-20261211-211716.json) |
| Analysis | Kết quả đúng mong đợi |
| Improvement | Không cần: Kết quả đúng thiết kế |

### TC-FAIL-03: Dịch vụ nhận sự kiện (Audit) dừng

| Trường | Nội dung |
|---|---|
| Test Case ID | TC-FAIL-03 |
| Test Case Name | Dịch vụ nhận sự kiện (Audit) dừng |
| Test Type | Integration / Failure |
| Kịch bản bắt buộc (mục 8.2) | Kịch bản 3 |
| Objective | Phân biệt lỗi của bước ghi nhận sự kiện với lỗi của nghiệp vụ đăng ký |
| Preconditions | Workflow đăng ký đang hoạt động bình thường |
| Input Data | POST /api/v1/reservations hợp lệ trong lúc audit-service đã dừng |
| Steps | 1. Dừng audit-service. 2. Gửi request tạo đăng ký. 3. Kiểm tra response. 4. Kiểm tra log Audit Service chưa có sự kiện. |
| Expected Result | HTTP 201 CONFIRMED: Đăng ký không bị chặn vì giao tiếp với Audit là bất đồng bộ qua RabbitMQ |
| Actual Result | audit-service container=exited; reservation id=41 CONFIRMED; audit log lines for it while stopped=0 |
| HTTP Status | 201 |
| Execution Status | PASS (2026-12-11 21:17:40) |
| Evidence | [th910-async-20261211-211716.json](th910-async-20261211-211716.json) |
| Analysis | Sự kiện nằm chờ trong hàng đợi bền vững reservation.audit.queue |
| Improvement | Không cần: Kết quả đúng thiết kế |

### TC-REC-03: Audit Service xử lý sự kiện tồn sau khi khởi động lại

| Trường | Nội dung |
|---|---|
| Test Case ID | TC-REC-03 |
| Test Case Name | Audit Service xử lý sự kiện tồn sau khi khởi động lại |
| Test Type | Recovery / Integration |
| Kịch bản bắt buộc (mục 8.2) | Kịch bản 6 |
| Objective | Chứng minh sự kiện phát sinh trong lúc Audit dừng không bị mất |
| Preconditions | Đã chạy TC-FAIL-03 |
| Input Data | Khởi động lại audit-service |
| Steps | 1. Khởi động lại audit-service. 2. Chờ health check healthy. 3. Tìm trong log Audit sự kiện của đăng ký đã tạo ở TC-FAIL-03. |
| Expected Result | Log Audit Service có dòng AUDIT EVENT RECEIVED với đúng reservationId |
| Actual Result | audit-service healthy=True; queued event for reservation id=41 consumed after restart=True (within 11 s) |
| HTTP Status | - |
| Execution Status | PASS (2026-12-11 21:17:52) |
| Evidence | [th910-async-20261211-211716.json](th910-async-20261211-211716.json) |
| Analysis | Kết quả đúng mong đợi |
| Improvement | Không cần: Kết quả đúng thiết kế |

