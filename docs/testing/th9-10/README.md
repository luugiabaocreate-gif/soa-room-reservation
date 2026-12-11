# TH9-10 – Kiểm thử, giám sát dịch vụ và quản lý giao tiếp giữa các dịch vụ

Thư mục này chứa sản phẩm của bài thực hành 9-10, thực hiện trên chính hệ thống quản lý phòng học và đăng ký sử dụng phòng đã xây dựng ở các bài 1–8.

## Sản phẩm theo 6 nhiệm vụ (mục 8.1)

| Nhiệm vụ | Sản phẩm yêu cầu | Vị trí |
|---|---|---|
| 1. Kế hoạch kiểm thử | Bảng danh mục dịch vụ, sơ đồ workflow, Test Plan, danh sách test case | [test-plan.md](test-plan.md), [diagrams/reservation-workflow.png](diagrams/reservation-workflow.png), [test-cases.md](test-cases.md) |
| 2. Bộ kiểm thử | Postman Collection, mã nguồn automated test, Test Execution Report, bằng chứng | `postman/TH9_10_Service_Testing.postman_collection.json`, `tests/th9-10/`, `reservation-service/src/test/`, [results/](results/) |
| 3. Giám sát | Cấu hình Actuator, log, bằng chứng Health Check, bằng chứng Correlation ID, bảng phân tích lỗi | [monitoring.md](monitoring.md) |
| 4. Quản lý giao tiếp | Bảng phân tích communication issues, sơ đồ sequence, config/code, test evidence | [communication-management.md](communication-management.md), [diagrams/communication-sequence.png](diagrams/communication-sequence.png) |
| 5. Failure và Recovery | Failure test report, Recovery test report, trạng thái dữ liệu trước và sau lỗi | [failure-recovery-report.md](failure-recovery-report.md) |
| 6. Đánh giá và cải tiến | Mô tả vấn đề, nguyên nhân, giải pháp, code thay đổi, kết quả trước và sau | [improvement-report.md](improvement-report.md): 5 cải tiến và phân tích các test case FAIL |

## Bảy kịch bản bắt buộc (mục 8.2)

| Kịch bản | Test case |
|---|---|
| 1. Luồng nghiệp vụ thành công | TC-BUS-01, TC-BUS-02, TC-INT-01 |
| 2. Lỗi nghiệp vụ từ Provider | TC-INT-02, TC-INT-03, TC-BUS-04 |
| 3. Provider không khả dụng | TC-FAIL-01, TC-FAIL-03 |
| 4. Provider phản hồi chậm | TC-FAIL-02 |
| 5. Request lặp | TC-DUP-01, TC-DUP-02, TC-BUS-07 |
| 6. Khả năng phục hồi | TC-REC-01, TC-REC-02, TC-REC-03 |
| 7. Theo dõi một luồng giao tiếp | TC-TRACE-01, TC-TRACE-02, TC-TRACE-03 |

## Phần kế thừa và phần bổ sung

| Nội dung | Có từ bài trước | Bổ sung ở TH9-10 |
|---|---|---|
| Consumer gọi Provider qua Service ID, timeout, retry, error mapping | TH6, TH7, TH8 | Log thời gian từng lần gọi Provider |
| Chống trùng lịch khi request đồng thời | TH8 | Kiểm thử lại theo kịch bản request lặp |
| Actuator health, log | TH8 | Liveness, readiness, `metrics` cho ADMIN, định dạng log có Correlation ID |
| Correlation ID | Chưa có | Truyền qua REST và RabbitMQ, 4 service |
| Provider phản hồi chậm | Chưa kiểm thử | Cơ chế tạo độ trễ chỉ dùng khi kiểm thử, test case TC-FAIL-02 |
| Kiểm tra thời gian đã qua | Chưa có | Validation mới và unit test |
| Test case theo mẫu, Test Plan, Test Execution Report | Bảng DEP01–DEP07 của TH8 | 37 test case theo mẫu mục 8.3, báo cáo sinh tự động |

## Cách chạy

Điều kiện: Docker Desktop đang chạy, đứng ở thư mục gốc của dự án, có file `.env`.

```powershell
# 1. (Một lần) Ghi trạng thái TRƯỚC cải tiến, khi container còn là bản TH8
.\tests\th9-10\Invoke-TH910Evidence.ps1 -Baseline

# 2. Build và chạy bản TH9-10
docker compose up -d --build

# 3. Chạy toàn bộ kiểm thử (khoảng 15-20 phút, có dừng và khởi động lại container)
.\tests\th9-10\Invoke-TH910Evidence.ps1

# Chỉ chạy các nhóm không đổi trạng thái container (khoảng 1 phút)
.\tests\th9-10\Invoke-TH910Evidence.ps1 -Groups FUNCTIONAL,DUPLICATE,MONITORING,TRACE,PERFORMANCE
```

Script không chạy `docker compose down -v`. Không file minh chứng nào chứa JWT, mật khẩu hay giá trị trong `.env`.

Chạy unit test:

```powershell
cd reservation-service
.\mvnw.cmd test
```

## Kết quả

Lịch sử các lần chạy nằm ở [results/run-history.md](results/run-history.md); script tự thêm một dòng sau mỗi lần chạy.

Lần chạy đầu tiên (20261211-202029) đạt 32 PASS, 5 FAIL. Hai test case FAIL chỉ ra lỗi thật của hệ thống (trả 500 thay vì 404 cho phòng không tồn tại; API Gateway mất hơn 8 phút mới gọi lại được Room sau khi Room khởi động lại), ba test case còn lại là lỗi test setup. Phân tích và cách sửa ở [improvement-report.md](improvement-report.md), mục C4, C5 và bảng phân tích test case FAIL.

Lần chạy thứ hai (20261211-211716), sau khi sửa hai lỗi đó và sửa script đo, đạt 37 PASS, 0 FAIL.

File trong [results/](results/) được ghi bởi script, mỗi lần chạy một bộ có cùng dấu thời gian:

| File | Nội dung |
|---|---|
| `run-history.md` | Một dòng cho mỗi lần chạy: Số PASS, FAIL và các test case FAIL |
| `test-execution-report-<thời điểm>.md` | Bảng tổng hợp PASS/FAIL và 37 test case theo mẫu, kèm kết quả thực tế |
| `th910-<nhóm>-<thời điểm>.json` | Request, response, thời gian, dòng log, trạng thái dữ liệu của từng nhóm |
| `th910-baseline-before-<thời điểm>.json` | Trạng thái trước cải tiến |
| `gateway-connection-refused-20261211-202029.txt` | Log từ chối kết nối của API Gateway trong lần chạy đầu, minh chứng cho mục C5 |
