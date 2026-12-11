# Minh chứng TH9-10

Các file trong thư mục này do `tests/th9-10/Invoke-TH910Evidence.ps1` ghi ra. Mỗi lần chạy tạo một bộ file có cùng dấu thời gian `yyyyMMdd-HHmmss`.

| File | Nội dung |
|---|---|
| `run-history.md` | Một dòng cho mỗi lần chạy |
| `test-execution-report-<thời điểm>.md` | Bảng tổng hợp và 37 test case theo mẫu, kèm kết quả thực tế |
| `th910-functional-*.json` | API, Business, Integration (lỗi nghiệp vụ), Negative |
| `th910-duplicate-*.json` | Request lặp tuần tự và đồng thời |
| `th910-monitoring-*.json` | Health, liveness, readiness, endpoint bị giới hạn |
| `th910-trace-*.json` | Correlation ID và dòng log của Reservation, Room, Audit |
| `th910-performance-*.json` | Thời gian phản hồi của 20 request |
| `th910-async-*.json` | Audit dừng và phục hồi |
| `th910-failure-*.json` | Cả hai Room dừng và phục hồi |
| `th910-slow-provider-*.json` | Room phản hồi chậm hơn timeout |
| `th910-readiness-*.json` | Database dừng: Liveness và readiness |
| `th910-baseline-before-*.json` | Trạng thái trước cải tiến (chạy với `-Baseline`) |

Không file nào chứa JWT, mật khẩu hay giá trị trong `.env`: Response đăng nhập không được lưu, chỉ ghi HTTP status và việc có token hay không.
