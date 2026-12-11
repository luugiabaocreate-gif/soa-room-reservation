# TH9-10 – Danh sách test case

Tài liệu này mô tả 37 test case theo đúng mẫu ở mục 8.3 của bài thực hành. Nội dung được sinh từ `tests/th9-10/test-cases.json`, cũng là nguồn mà script kiểm thử đọc, nên mô tả ở đây và kết quả trong báo cáo luôn khớp nhau.

Ba trường **Actual Result**, **HTTP Status** và **Execution Status** phụ thuộc vào từng lần chạy. Chúng được script ghi vào `results/test-execution-report-<thời điểm>.md`, trong đó mỗi test case được in lại đủ 14 trường kèm kết quả thực tế và file minh chứng.

## Bảng tổng hợp

| Test Case ID | Tên | Loại | Kịch bản bắt buộc |
|---|---|---|---|
| [TC-API-01](#tc-api-01) | Đăng nhập hợp lệ qua API Gateway | API | - |
| [TC-API-02](#tc-api-02) | Lấy danh sách phòng đang trống (có phân trang) | API | - |
| [TC-API-03](#tc-api-03) | Lấy chi tiết một phòng theo id | API | - |
| [TC-API-04](#tc-api-04) | Truy vấn đăng ký có phân trang | API | - |
| [TC-API-05](#tc-api-05) | Gọi API không có JWT | API / Negative | - |
| [TC-API-06](#tc-api-06) | Tài khoản sai vai trò tạo đăng ký | API / Negative | - |
| [TC-BUS-01](#tc-bus-01) | Đăng ký phòng hợp lệ | Business / Integration | Kịch bản 1 |
| [TC-BUS-02](#tc-bus-02) | Truy vấn đăng ký vừa tạo và kiểm tra quyền xem | Business | Kịch bản 1 |
| [TC-BUS-03](#tc-bus-03) | Đăng ký trùng khung giờ với người khác | Business / Negative | - |
| [TC-BUS-04](#tc-bus-04) | Số người vượt sức chứa của phòng | Business / Negative | Kịch bản 2 |
| [TC-BUS-05](#tc-bus-05) | Sinh viên khác hủy đăng ký không phải của mình | Business / Negative | - |
| [TC-BUS-06](#tc-bus-06) | Chủ đăng ký hủy đăng ký | Business | - |
| [TC-BUS-07](#tc-bus-07) | Hủy lần thứ hai một đăng ký đã hủy | Business / Negative | Kịch bản 5 |
| [TC-BUS-08](#tc-bus-08) | Đặt lại khung giờ vừa được giải phóng | Business | - |
| [TC-INT-01](#tc-int-01) | Provider trả phòng hợp lệ, Consumer hoàn tất nghiệp vụ | Integration | Kịch bản 1 |
| [TC-INT-02](#tc-int-02) | Provider trả 404: Phòng không tồn tại | Integration / Negative | Kịch bản 2 |
| [TC-INT-03](#tc-int-03) | Provider trả phòng đang bảo trì | Integration / Negative | Kịch bản 2 |
| [TC-NEG-01](#tc-neg-01) | Thiếu trường bắt buộc | Negative / API | - |
| [TC-NEG-02](#tc-neg-02) | Thời gian kết thúc trước thời gian bắt đầu | Negative / Business | - |
| [TC-NEG-03](#tc-neg-03) | Đăng ký cho thời gian đã qua | Negative / Business | - |
| [TC-NEG-04](#tc-neg-04) | Body JSON sai định dạng | Negative / API | - |
| [TC-NEG-05](#tc-neg-05) | Số người tham gia bằng 0 | Negative / API | - |
| [TC-DUP-01](#tc-dup-01) | Gửi lặp cùng một request đăng ký | Business / Negative | Kịch bản 5 |
| [TC-DUP-02](#tc-dup-02) | Nhiều request đồng thời cho cùng một khung giờ | Business / Negative | Kịch bản 5 |
| [TC-MON-01](#tc-mon-01) | Health, liveness và readiness của các dịch vụ | API | - |
| [TC-MON-02](#tc-mon-02) | Endpoint giám sát nhạy cảm bị giới hạn truy cập | API / Negative | - |
| [TC-MON-03](#tc-mon-03) | Liveness và readiness khác nhau khi database dừng | Failure / Recovery | - |
| [TC-TRACE-01](#tc-trace-01) | Theo dõi một request qua nhiều dịch vụ bằng Correlation ID | Integration | Kịch bản 7 |
| [TC-TRACE-02](#tc-trace-02) | Hệ thống tự sinh Correlation ID | API | Kịch bản 7 |
| [TC-TRACE-03](#tc-trace-03) | Correlation ID không hợp lệ bị thay thế | Negative | Kịch bản 7 |
| [TC-PERF-01](#tc-perf-01) | Đo thời gian phản hồi của 20 request | API / Business | - |
| [TC-FAIL-01](#tc-fail-01) | Provider không khả dụng: Dừng cả hai Room instance | Integration / Failure | Kịch bản 3 |
| [TC-REC-01](#tc-rec-01) | Phục hồi sau khi Room Service khởi động lại | Recovery / Integration | Kịch bản 6 |
| [TC-FAIL-02](#tc-fail-02) | Provider phản hồi chậm hơn timeout của Consumer | Integration / Failure | Kịch bản 4 |
| [TC-REC-02](#tc-rec-02) | Phục hồi sau khi Provider hết chậm | Recovery / Integration | Kịch bản 6 |
| [TC-FAIL-03](#tc-fail-03) | Dịch vụ nhận sự kiện (Audit) dừng | Integration / Failure | Kịch bản 3 |
| [TC-REC-03](#tc-rec-03) | Audit Service xử lý sự kiện tồn sau khi khởi động lại | Recovery / Integration | Kịch bản 6 |

Số test case theo loại (một test case có thể thuộc nhiều loại):

| Loại | Yêu cầu tối thiểu | Số test case |
|---|---|---|
| API Testing | 5 | 13 |
| Business Testing | 5 | 13 |
| Integration Testing | 5 | 11 |
| Negative Testing | 3 | 17 |
| Failure Testing | 2 | 4 |
| Recovery Testing | 1 | 4 |

## Chi tiết

<a id="tc-api-01"></a>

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
| Actual Result | Ghi theo từng lần chạy trong `results/test-execution-report-*.md` |
| HTTP Status | Ghi theo từng lần chạy |
| Execution Status | Ghi theo từng lần chạy (PASS/FAIL) |
| Evidence | File JSON `results/th910-<nhóm>-*.json`: Request, response, thời gian, dòng log, trạng thái dữ liệu |
| Analysis | Minh chứng chỉ ghi status và việc có token, không lưu nội dung JWT |
| Improvement | Không cần: Kết quả đúng thiết kế |

<a id="tc-api-02"></a>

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
| Actual Result | Ghi theo từng lần chạy trong `results/test-execution-report-*.md` |
| HTTP Status | Ghi theo từng lần chạy |
| Execution Status | Ghi theo từng lần chạy (PASS/FAIL) |
| Evidence | File JSON `results/th910-<nhóm>-*.json`: Request, response, thời gian, dòng log, trạng thái dữ liệu |
| Analysis | Không có lưu ý riêng khi kết quả đúng mong đợi |
| Improvement | Không cần: Kết quả đúng thiết kế |

<a id="tc-api-03"></a>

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
| Actual Result | Ghi theo từng lần chạy trong `results/test-execution-report-*.md` |
| HTTP Status | Ghi theo từng lần chạy |
| Execution Status | Ghi theo từng lần chạy (PASS/FAIL) |
| Evidence | File JSON `results/th910-<nhóm>-*.json`: Request, response, thời gian, dòng log, trạng thái dữ liệu |
| Analysis | Không có lưu ý riêng khi kết quả đúng mong đợi |
| Improvement | Không cần: Kết quả đúng thiết kế |

<a id="tc-api-04"></a>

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
| Actual Result | Ghi theo từng lần chạy trong `results/test-execution-report-*.md` |
| HTTP Status | Ghi theo từng lần chạy |
| Execution Status | Ghi theo từng lần chạy (PASS/FAIL) |
| Evidence | File JSON `results/th910-<nhóm>-*.json`: Request, response, thời gian, dòng log, trạng thái dữ liệu |
| Analysis | Không có lưu ý riêng khi kết quả đúng mong đợi |
| Improvement | Không cần: Kết quả đúng thiết kế |

<a id="tc-api-05"></a>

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
| Actual Result | Ghi theo từng lần chạy trong `results/test-execution-report-*.md` |
| HTTP Status | Ghi theo từng lần chạy |
| Execution Status | Ghi theo từng lần chạy (PASS/FAIL) |
| Evidence | File JSON `results/th910-<nhóm>-*.json`: Request, response, thời gian, dòng log, trạng thái dữ liệu |
| Analysis | Không có lưu ý riêng khi kết quả đúng mong đợi |
| Improvement | Không cần: Kết quả đúng thiết kế |

<a id="tc-api-06"></a>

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
| Actual Result | Ghi theo từng lần chạy trong `results/test-execution-report-*.md` |
| HTTP Status | Ghi theo từng lần chạy |
| Execution Status | Ghi theo từng lần chạy (PASS/FAIL) |
| Evidence | File JSON `results/th910-<nhóm>-*.json`: Request, response, thời gian, dòng log, trạng thái dữ liệu |
| Analysis | Không có lưu ý riêng khi kết quả đúng mong đợi |
| Improvement | Không cần: Kết quả đúng thiết kế |

<a id="tc-bus-01"></a>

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
| Actual Result | Ghi theo từng lần chạy trong `results/test-execution-report-*.md` |
| HTTP Status | Ghi theo từng lần chạy |
| Execution Status | Ghi theo từng lần chạy (PASS/FAIL) |
| Evidence | File JSON `results/th910-<nhóm>-*.json`: Request, response, thời gian, dòng log, trạng thái dữ liệu |
| Analysis | Hệ thống không tin requesterId do client gửi mà lấy từ JWT |
| Improvement | Không cần: Kết quả đúng thiết kế |

<a id="tc-bus-02"></a>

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
| Actual Result | Ghi theo từng lần chạy trong `results/test-execution-report-*.md` |
| HTTP Status | Ghi theo từng lần chạy |
| Execution Status | Ghi theo từng lần chạy (PASS/FAIL) |
| Evidence | File JSON `results/th910-<nhóm>-*.json`: Request, response, thời gian, dòng log, trạng thái dữ liệu |
| Analysis | Không có lưu ý riêng khi kết quả đúng mong đợi |
| Improvement | Không cần: Kết quả đúng thiết kế |

<a id="tc-bus-03"></a>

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
| Actual Result | Ghi theo từng lần chạy trong `results/test-execution-report-*.md` |
| HTTP Status | Ghi theo từng lần chạy |
| Execution Status | Ghi theo từng lần chạy (PASS/FAIL) |
| Evidence | File JSON `results/th910-<nhóm>-*.json`: Request, response, thời gian, dòng log, trạng thái dữ liệu |
| Analysis | Không có lưu ý riêng khi kết quả đúng mong đợi |
| Improvement | Không cần: Kết quả đúng thiết kế |

<a id="tc-bus-04"></a>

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
| Actual Result | Ghi theo từng lần chạy trong `results/test-execution-report-*.md` |
| HTTP Status | Ghi theo từng lần chạy |
| Execution Status | Ghi theo từng lần chạy (PASS/FAIL) |
| Evidence | File JSON `results/th910-<nhóm>-*.json`: Request, response, thời gian, dòng log, trạng thái dữ liệu |
| Analysis | Provider trả HTTP 200 nhưng dữ liệu không đáp ứng điều kiện; Consumer phải tự phát hiện |
| Improvement | Không cần: Kết quả đúng thiết kế |

<a id="tc-bus-05"></a>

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
| Actual Result | Ghi theo từng lần chạy trong `results/test-execution-report-*.md` |
| HTTP Status | Ghi theo từng lần chạy |
| Execution Status | Ghi theo từng lần chạy (PASS/FAIL) |
| Evidence | File JSON `results/th910-<nhóm>-*.json`: Request, response, thời gian, dòng log, trạng thái dữ liệu |
| Analysis | Không có lưu ý riêng khi kết quả đúng mong đợi |
| Improvement | Không cần: Kết quả đúng thiết kế |

<a id="tc-bus-06"></a>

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
| Actual Result | Ghi theo từng lần chạy trong `results/test-execution-report-*.md` |
| HTTP Status | Ghi theo từng lần chạy |
| Execution Status | Ghi theo từng lần chạy (PASS/FAIL) |
| Evidence | File JSON `results/th910-<nhóm>-*.json`: Request, response, thời gian, dòng log, trạng thái dữ liệu |
| Analysis | Không có lưu ý riêng khi kết quả đúng mong đợi |
| Improvement | Không cần: Kết quả đúng thiết kế |

<a id="tc-bus-07"></a>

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
| Actual Result | Ghi theo từng lần chạy trong `results/test-execution-report-*.md` |
| HTTP Status | Ghi theo từng lần chạy |
| Execution Status | Ghi theo từng lần chạy (PASS/FAIL) |
| Evidence | File JSON `results/th910-<nhóm>-*.json`: Request, response, thời gian, dòng log, trạng thái dữ liệu |
| Analysis | Không có lưu ý riêng khi kết quả đúng mong đợi |
| Improvement | Không cần: Kết quả đúng thiết kế |

<a id="tc-bus-08"></a>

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
| Actual Result | Ghi theo từng lần chạy trong `results/test-execution-report-*.md` |
| HTTP Status | Ghi theo từng lần chạy |
| Execution Status | Ghi theo từng lần chạy (PASS/FAIL) |
| Evidence | File JSON `results/th910-<nhóm>-*.json`: Request, response, thời gian, dòng log, trạng thái dữ liệu |
| Analysis | Quy tắc trùng lịch chỉ xét các đăng ký CONFIRMED |
| Improvement | Không cần: Kết quả đúng thiết kế |

<a id="tc-int-01"></a>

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
| Actual Result | Ghi theo từng lần chạy trong `results/test-execution-report-*.md` |
| HTTP Status | Ghi theo từng lần chạy |
| Execution Status | Ghi theo từng lần chạy (PASS/FAIL) |
| Evidence | File JSON `results/th910-<nhóm>-*.json`: Request, response, thời gian, dòng log, trạng thái dữ liệu |
| Analysis | Không có lưu ý riêng khi kết quả đúng mong đợi |
| Improvement | Không cần: Kết quả đúng thiết kế |

<a id="tc-int-02"></a>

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
| Actual Result | Ghi theo từng lần chạy trong `results/test-execution-report-*.md` |
| HTTP Status | Ghi theo từng lần chạy |
| Execution Status | Ghi theo từng lần chạy (PASS/FAIL) |
| Evidence | File JSON `results/th910-<nhóm>-*.json`: Request, response, thời gian, dòng log, trạng thái dữ liệu |
| Analysis | 404 là lỗi nghiệp vụ, gọi lại cũng cho cùng kết quả nên không retry. Lần chạy 20261211-202029 trả 500 INTERNAL_ERROR: Lỗi hồi quy từ TH8 (xem improvement-report.md, mục C4) |
| Improvement | Đã triển khai: RoomClient có phương thức @Recover trả nguyên ngoại lệ nghiệp vụ về cho tầng xử lý lỗi |

<a id="tc-int-03"></a>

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
| Actual Result | Ghi theo từng lần chạy trong `results/test-execution-report-*.md` |
| HTTP Status | Ghi theo từng lần chạy |
| Execution Status | Ghi theo từng lần chạy (PASS/FAIL) |
| Evidence | File JSON `results/th910-<nhóm>-*.json`: Request, response, thời gian, dòng log, trạng thái dữ liệu |
| Analysis | Không có lưu ý riêng khi kết quả đúng mong đợi |
| Improvement | Không cần: Kết quả đúng thiết kế |

<a id="tc-neg-01"></a>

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
| Actual Result | Ghi theo từng lần chạy trong `results/test-execution-report-*.md` |
| HTTP Status | Ghi theo từng lần chạy |
| Execution Status | Ghi theo từng lần chạy (PASS/FAIL) |
| Evidence | File JSON `results/th910-<nhóm>-*.json`: Request, response, thời gian, dòng log, trạng thái dữ liệu |
| Analysis | Không có lưu ý riêng khi kết quả đúng mong đợi |
| Improvement | Không cần: Kết quả đúng thiết kế |

<a id="tc-neg-02"></a>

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
| Actual Result | Ghi theo từng lần chạy trong `results/test-execution-report-*.md` |
| HTTP Status | Ghi theo từng lần chạy |
| Execution Status | Ghi theo từng lần chạy (PASS/FAIL) |
| Evidence | File JSON `results/th910-<nhóm>-*.json`: Request, response, thời gian, dòng log, trạng thái dữ liệu |
| Analysis | Không có lưu ý riêng khi kết quả đúng mong đợi |
| Improvement | Không cần: Kết quả đúng thiết kế |

<a id="tc-neg-03"></a>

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
| Actual Result | Ghi theo từng lần chạy trong `results/test-execution-report-*.md` |
| HTTP Status | Ghi theo từng lần chạy |
| Execution Status | Ghi theo từng lần chạy (PASS/FAIL) |
| Evidence | File JSON `results/th910-<nhóm>-*.json`: Request, response, thời gian, dòng log, trạng thái dữ liệu |
| Analysis | Trước cải tiến (bản TH8), request này được chấp nhận với HTTP 201: Xem improvement-report.md |
| Improvement | Đã triển khai: Kiểm tra startTime phải ở tương lai trong ReservationService.validateTimeRange |

<a id="tc-neg-04"></a>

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
| Actual Result | Ghi theo từng lần chạy trong `results/test-execution-report-*.md` |
| HTTP Status | Ghi theo từng lần chạy |
| Execution Status | Ghi theo từng lần chạy (PASS/FAIL) |
| Evidence | File JSON `results/th910-<nhóm>-*.json`: Request, response, thời gian, dòng log, trạng thái dữ liệu |
| Analysis | Không có lưu ý riêng khi kết quả đúng mong đợi |
| Improvement | Không cần: Kết quả đúng thiết kế |

<a id="tc-neg-05"></a>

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
| Actual Result | Ghi theo từng lần chạy trong `results/test-execution-report-*.md` |
| HTTP Status | Ghi theo từng lần chạy |
| Execution Status | Ghi theo từng lần chạy (PASS/FAIL) |
| Evidence | File JSON `results/th910-<nhóm>-*.json`: Request, response, thời gian, dòng log, trạng thái dữ liệu |
| Analysis | Không có lưu ý riêng khi kết quả đúng mong đợi |
| Improvement | Không cần: Kết quả đúng thiết kế |

<a id="tc-dup-01"></a>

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
| Actual Result | Ghi theo từng lần chạy trong `results/test-execution-report-*.md` |
| HTTP Status | Ghi theo từng lần chạy |
| Execution Status | Ghi theo từng lần chạy (PASS/FAIL) |
| Evidence | File JSON `results/th910-<nhóm>-*.json`: Request, response, thời gian, dòng log, trạng thái dữ liệu |
| Analysis | Không tạo dữ liệu trùng. Giới hạn: Lần gửi lại nhận 409 chứ không nhận lại kết quả 201 ban đầu |
| Improvement | Hướng mở rộng: Idempotency-Key để lần gửi lại nhận đúng kết quả của lần đầu |

<a id="tc-dup-02"></a>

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
| Actual Result | Ghi theo từng lần chạy trong `results/test-execution-report-*.md` |
| HTTP Status | Ghi theo từng lần chạy |
| Execution Status | Ghi theo từng lần chạy (PASS/FAIL) |
| Evidence | File JSON `results/th910-<nhóm>-*.json`: Request, response, thời gian, dòng log, trạng thái dữ liệu |
| Analysis | Nhờ khóa pg_advisory_xact_lock theo phòng bao quanh bước kiểm tra trùng và ghi |
| Improvement | Không cần: Kết quả đúng thiết kế |

<a id="tc-mon-01"></a>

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
| Actual Result | Ghi theo từng lần chạy trong `results/test-execution-report-*.md` |
| HTTP Status | Ghi theo từng lần chạy |
| Execution Status | Ghi theo từng lần chạy (PASS/FAIL) |
| Evidence | File JSON `results/th910-<nhóm>-*.json`: Request, response, thời gian, dòng log, trạng thái dữ liệu |
| Analysis | Không có lưu ý riêng khi kết quả đúng mong đợi |
| Improvement | Không cần: Kết quả đúng thiết kế |

<a id="tc-mon-02"></a>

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
| Actual Result | Ghi theo từng lần chạy trong `results/test-execution-report-*.md` |
| HTTP Status | Ghi theo từng lần chạy |
| Execution Status | Ghi theo từng lần chạy (PASS/FAIL) |
| Evidence | File JSON `results/th910-<nhóm>-*.json`: Request, response, thời gian, dòng log, trạng thái dữ liệu |
| Analysis | Không có lưu ý riêng khi kết quả đúng mong đợi |
| Improvement | Không cần: Kết quả đúng thiết kế |

<a id="tc-mon-03"></a>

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
| Actual Result | Ghi theo từng lần chạy trong `results/test-execution-report-*.md` |
| HTTP Status | Ghi theo từng lần chạy |
| Execution Status | Ghi theo từng lần chạy (PASS/FAIL) |
| Evidence | File JSON `results/th910-<nhóm>-*.json`: Request, response, thời gian, dòng log, trạng thái dữ liệu |
| Analysis | Tiến trình vẫn sống nên không cần khởi động lại; nó chỉ chưa sẵn sàng phục vụ vì mất database |
| Improvement | Không cần: Kết quả đúng thiết kế |

<a id="tc-trace-01"></a>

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
| Actual Result | Ghi theo từng lần chạy trong `results/test-execution-report-*.md` |
| HTTP Status | Ghi theo từng lần chạy |
| Execution Status | Ghi theo từng lần chạy (PASS/FAIL) |
| Evidence | File JSON `results/th910-<nhóm>-*.json`: Request, response, thời gian, dòng log, trạng thái dữ liệu |
| Analysis | Không có lưu ý riêng khi kết quả đúng mong đợi |
| Improvement | Không cần: Kết quả đúng thiết kế |

<a id="tc-trace-02"></a>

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
| Actual Result | Ghi theo từng lần chạy trong `results/test-execution-report-*.md` |
| HTTP Status | Ghi theo từng lần chạy |
| Execution Status | Ghi theo từng lần chạy (PASS/FAIL) |
| Evidence | File JSON `results/th910-<nhóm>-*.json`: Request, response, thời gian, dòng log, trạng thái dữ liệu |
| Analysis | Không có lưu ý riêng khi kết quả đúng mong đợi |
| Improvement | Không cần: Kết quả đúng thiết kế |

<a id="tc-trace-03"></a>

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
| Actual Result | Ghi theo từng lần chạy trong `results/test-execution-report-*.md` |
| HTTP Status | Ghi theo từng lần chạy |
| Execution Status | Ghi theo từng lần chạy (PASS/FAIL) |
| Evidence | File JSON `results/th910-<nhóm>-*.json`: Request, response, thời gian, dòng log, trạng thái dữ liệu |
| Analysis | Không có lưu ý riêng khi kết quả đúng mong đợi |
| Improvement | Không cần: Kết quả đúng thiết kế |

<a id="tc-perf-01"></a>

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
| Actual Result | Ghi theo từng lần chạy trong `results/test-execution-report-*.md` |
| HTTP Status | Ghi theo từng lần chạy |
| Execution Status | Ghi theo từng lần chạy (PASS/FAIL) |
| Evidence | File JSON `results/th910-<nhóm>-*.json`: Request, response, thời gian, dòng log, trạng thái dữ liệu |
| Analysis | Đây là đo chức năng và vận hành cơ bản với 20 request tuần tự, không phải kiểm thử tải |
| Improvement | Không cần: Kết quả đúng thiết kế |

<a id="tc-fail-01"></a>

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
| Actual Result | Ghi theo từng lần chạy trong `results/test-execution-report-*.md` |
| HTTP Status | Ghi theo từng lần chạy |
| Execution Status | Ghi theo từng lần chạy (PASS/FAIL) |
| Evidence | File JSON `results/th910-<nhóm>-*.json`: Request, response, thời gian, dòng log, trạng thái dữ liệu |
| Analysis | Container Reservation chạy và health UP nhưng nghiệp vụ đăng ký không thực hiện được: Ba mức trạng thái khác nhau |
| Improvement | Hướng mở rộng: Circuit Breaker để trả lỗi ngay khi Provider đã được biết là đang dừng |

<a id="tc-rec-01"></a>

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
| Actual Result | Ghi theo từng lần chạy trong `results/test-execution-report-*.md` |
| HTTP Status | Ghi theo từng lần chạy |
| Execution Status | Ghi theo từng lần chạy (PASS/FAIL) |
| Evidence | File JSON `results/th910-<nhóm>-*.json`: Request, response, thời gian, dòng log, trạng thái dữ liệu |
| Analysis | Container healthy chưa có nghĩa nghiệp vụ đã phục hồi. Lần chạy 20261211-202029: Gateway vẫn trả 500 cho API của Room hơn 8 phút sau khi container healthy (xem improvement-report.md, mục C5). Lần chạy 20261211-211716 sau khi sửa: Nghiệp vụ sẵn sàng 34 giây sau khi container healthy |
| Improvement | Đã triển khai: Các dịch vụ đăng ký vào Eureka bằng địa chỉ IP (eureka.instance.prefer-ip-address=true) |

<a id="tc-fail-02"></a>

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
| Expected Result | HTTP 504 ROOM_SERVICE_TIMEOUT; thời gian từ 3 đến dưới 30 giây (Consumer không chờ vô hạn); tổng số đăng ký không đổi |
| Actual Result | Ghi theo từng lần chạy trong `results/test-execution-report-*.md` |
| HTTP Status | Ghi theo từng lần chạy |
| Execution Status | Ghi theo từng lần chạy (PASS/FAIL) |
| Evidence | File JSON `results/th910-<nhóm>-*.json`: Request, response, thời gian, dòng log, trạng thái dữ liệu |
| Analysis | Ước tính ban đầu là khoảng 10 giây (3 lần gọi, mỗi lần 3 giây). Lần chạy 20261211-211716 đo được 19 giây: Trong mỗi lần thử, LoadBalancer gọi thêm instance còn lại nên Room nhận 6 request thay vì 3. Provider vẫn xử lý xong cả 6 request sau khi Consumer đã bỏ cuộc; vì đây là GET nên không gây trùng dữ liệu |
| Improvement | Hướng mở rộng: Chỉ giữ một lớp retry (tắt retry của LoadBalancer hoặc không retry khi lỗi là read timeout), hoặc Circuit Breaker |

<a id="tc-rec-02"></a>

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
| Actual Result | Ghi theo từng lần chạy trong `results/test-execution-report-*.md` |
| HTTP Status | Ghi theo từng lần chạy |
| Execution Status | Ghi theo từng lần chạy (PASS/FAIL) |
| Evidence | File JSON `results/th910-<nhóm>-*.json`: Request, response, thời gian, dòng log, trạng thái dữ liệu |
| Analysis | Không có lưu ý riêng khi kết quả đúng mong đợi |
| Improvement | Không cần: Kết quả đúng thiết kế |

<a id="tc-fail-03"></a>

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
| Actual Result | Ghi theo từng lần chạy trong `results/test-execution-report-*.md` |
| HTTP Status | Ghi theo từng lần chạy |
| Execution Status | Ghi theo từng lần chạy (PASS/FAIL) |
| Evidence | File JSON `results/th910-<nhóm>-*.json`: Request, response, thời gian, dòng log, trạng thái dữ liệu |
| Analysis | Sự kiện nằm chờ trong hàng đợi bền vững reservation.audit.queue |
| Improvement | Không cần: Kết quả đúng thiết kế |

<a id="tc-rec-03"></a>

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
| Actual Result | Ghi theo từng lần chạy trong `results/test-execution-report-*.md` |
| HTTP Status | Ghi theo từng lần chạy |
| Execution Status | Ghi theo từng lần chạy (PASS/FAIL) |
| Evidence | File JSON `results/th910-<nhóm>-*.json`: Request, response, thời gian, dòng log, trạng thái dữ liệu |
| Analysis | Không có lưu ý riêng khi kết quả đúng mong đợi |
| Improvement | Không cần: Kết quả đúng thiết kế |
