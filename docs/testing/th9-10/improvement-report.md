# TH9-10 – Đánh giá và cải tiến (Nhiệm vụ 6)

Bài thực hành yêu cầu chọn tối thiểu 1 vấn đề phát hiện trong quá trình kiểm thử, cải tiến, rồi kiểm thử lại trước và sau. Nhóm thực hiện 3 cải tiến.

| Mã | Vấn đề | Loại cải tiến | Kiểm thử trước | Kiểm thử sau |
|---|---|---|---|---|
| C1 | Đăng ký phòng cho thời gian đã qua vẫn được chấp nhận | Bổ sung validation | Baseline, mục `pastStartTime` | TC-NEG-03 |
| C2 | Không theo dõi được một request qua nhiều dịch vụ; log không có thời gian xử lý | Bổ sung Correlation ID và log | Baseline, mục `correlationId` | TC-TRACE-01 đến 03, TC-PERF-01 |
| C3 | Liveness và readiness không gọi được và không phân biệt với nhau | Bổ sung cấu hình giám sát | Baseline, mục `probes` | TC-MON-01, TC-MON-03 |

## Cách lấy kết quả trước và sau

Kết quả **trước** được ghi trên bản đang chạy của TH8, trước khi build image mới:

```powershell
.\tests\th9-10\Invoke-TH910Evidence.ps1 -Baseline
```

Lệnh này ghi `results/th910-baseline-before-<thời điểm>.json`. Sau đó build bản TH9-10 và chạy bộ kiểm thử đầy đủ để có kết quả **sau**:

```powershell
docker compose up -d --build
.\tests\th9-10\Invoke-TH910Evidence.ps1
```

Lệnh baseline tự nhận biết bản đang chạy: Nếu container đã là bản TH9-10 thì file được đánh dấu là không phải trạng thái trước cải tiến.

## C1. Đăng ký phòng cho thời gian đã qua

**Mô tả vấn đề.** Khi xây dựng TC-NEG-03 theo kịch bản "đặt lịch vào thời gian không hợp lệ", request có `startTime` là hôm qua được hệ thống chấp nhận với HTTP 201 và tạo một đăng ký `CONFIRMED` ở quá khứ.

**Nguyên nhân.** `ReservationService.validateTimeRange` chỉ kiểm tra thời gian bắt đầu phải trước thời gian kết thúc:

```java
private void validateTimeRange(ReservationRequest request) {
    if (!request.startTime().isBefore(request.endTime())) {
        throw new InvalidReservationTimeException();
    }
}
```

Các bài trước chỉ kiểm thử trường hợp thời gian kết thúc trước thời gian bắt đầu, nên thiếu sót này không lộ ra.

**Ảnh hưởng.** Dữ liệu đăng ký sai nghiệp vụ; một khung giờ đã qua vẫn tính vào kiểm tra trùng lịch và xuất hiện trong danh sách của người dùng.

**Giải pháp.** Từ chối khi thời gian bắt đầu không ở tương lai. "Hiện tại" được tính theo múi giờ của trường (`Asia/Ho_Chi_Minh`), vì container chạy theo giờ UTC còn thời gian đăng ký là giờ địa phương không kèm múi giờ. Việc kiểm tra diễn ra trước khi gọi Room và trước khi ghi database.

**Code thay đổi.**

| File | Thay đổi |
|---|---|
| `reservation-service/.../reservation/ReservationService.java` | Thêm hằng `CAMPUS_ZONE` và điều kiện `startTime` phải sau thời điểm hiện tại |
| `reservation-service/.../reservation/InvalidReservationTimeException.java` | Thêm constructor nhận thông báo lỗi |
| `reservation-service/src/test/.../ReservationServiceCreateTest.java` | Thêm test `startInThePast_isRejectedBeforeCallingRoomService`; đổi ngày cố định thành ngày tương đối |
| `postman/TH5_Security.postman_collection.json`, `security-design/postman-collection.json` | Đổi ngày cố định `2026-12-01` (đã qua) thành `2027-12-01` |

```java
if (!request.startTime().isAfter(LocalDateTime.now(CAMPUS_ZONE))) {
    throw new InvalidReservationTimeException("Thời gian bắt đầu phải ở tương lai");
}
```

**Kết quả kiểm thử trước và sau.**

| | Trước (bản TH8) | Sau (bản TH9-10) |
|---|---|---|
| Request | `POST /api/v1/reservations`, `startTime` = hôm qua 09:00 | Như trước |
| Kết quả mong đợi | 400, không lưu | 400, không lưu |
| Nơi ghi kết quả thực tế | `th910-baseline-before-*.json`, mục `pastStartTime` | TC-NEG-03 trong `test-execution-report-*.md` |
| Kết quả theo mã nguồn | 201, tổng số đăng ký tăng 1 (FAIL) | 400 `INVALID_RESERVATION_TIME`, tổng số đăng ký không đổi (PASS) |

**Ảnh hưởng tới chức năng cũ (Regression).** Cải tiến này làm lộ ra hai chỗ dùng ngày cố định: Unit test dùng ngày 20/12/2026 và hai Postman Collection của TH5 dùng ngày 01/12/2026. Chúng chạy được trước đây chỉ vì ngày đó còn ở tương lai. Cả hai đã được sửa trong cùng lần thay đổi.

## C2. Không theo dõi được một request qua nhiều dịch vụ

**Mô tả vấn đề.** Khi kiểm thử kịch bản Provider dừng ở TH8, muốn biết một request đăng ký đã đi qua những đâu thì phải đối chiếu log của Reservation và Room theo thời gian. Khi có nhiều request cùng lúc, cách này không còn dùng được. Log cũng không cho biết mỗi request mất bao lâu và mỗi lần gọi Provider mất bao lâu.

**Nguyên nhân.** Hệ thống chưa có mã định danh chung cho một request; mỗi service ghi log độc lập.

**Ảnh hưởng.** Tìm nguyên nhân sự cố chậm; không tách được thời gian của Provider khỏi thời gian của Consumer; không nhận diện được request chậm.

**Giải pháp.** Correlation ID truyền qua header `X-Correlation-Id` ở cả REST và RabbitMQ, có trong mọi dòng log; mỗi request có một dòng log kết thúc kèm `durationMs`; mỗi lần gọi Provider có log thời gian. Mô tả cơ chế ở [monitoring.md](monitoring.md), mục 4 và 5.

**Code thay đổi.**

| File | Thay đổi |
|---|---|
| `reservation-service`, `room-service`, `auth-service`: `observability/CorrelationIdFilter.java` | Mới: Nhận hoặc sinh ID, đưa vào log, trả lại ở response, ghi dòng log kết thúc request |
| `reservation-service/.../observability/CorrelationIdPropagationInterceptor.java` | Mới: Gắn ID vào lời gọi tới Room và Auth |
| `reservation-service/.../config/RestClientConfig.java` | Đăng ký interceptor cho hai RestClient |
| `reservation-service/.../client/RoomClient.java` | Ghi thời gian của mỗi lần gọi Room, kể cả lần thất bại |
| `reservation-service/.../messaging/ReservationEventPublisher.java` | Gắn ID vào header của message |
| `audit-service/.../messaging/ReservationAuditConsumer.java` | Đọc ID từ message và ghi log kèm ID |
| `application.properties` của 4 service | `logging.pattern.level=%5p [cid=%X{correlationId:-}]` |
| `reservation-service/src/test/.../CorrelationIdFilterTest.java` | Mới: 4 unit test |

**Kết quả kiểm thử trước và sau.**

| | Trước (bản TH8) | Sau (bản TH9-10) |
|---|---|---|
| Request | Đăng ký hợp lệ kèm `X-Correlation-Id` | Như trước |
| Header trả về | Không có | Đúng ID đã gửi |
| Dòng log mang ID ở Reservation, Room | 0 và 0 | Ít nhất 1 ở mỗi service; Audit cũng ghi cùng ID |
| Thời gian xử lý trong log | Không có | `durationMs` ở dòng kết thúc request |
| Nơi ghi kết quả thực tế | `th910-baseline-before-*.json`, mục `correlationId` | TC-TRACE-01 và `th910-trace-*.json` |

## C3. Liveness và readiness

**Mô tả vấn đề.** Khi lập danh sách endpoint giám sát, hai endpoint `/actuator/health/liveness` và `/actuator/health/readiness` không gọi được trên Room, Reservation và Auth. Hệ thống cũng chưa xác định hai trạng thái này khác nhau thế nào.

**Nguyên nhân.** `SecurityConfig` của ba service chỉ cho phép đúng đường dẫn `/actuator/health`; mọi đường dẫn con rơi vào `denyAll()`. Nhóm readiness chưa được cấu hình thành phần kiểm tra.

**Ảnh hưởng.** Không có cách hỏi riêng "tiến trình còn sống không" và "có sẵn sàng phục vụ không". Khi database dừng, không endpoint nào phản ánh đúng rằng service còn sống nhưng chưa phục vụ được.

**Giải pháp.** Cho phép `/actuator/health/**` (vẫn không hiện chi tiết); bật probes; readiness kiểm tra thêm database của chính service; liveness thì không. Lý do thiết kế ở [monitoring.md](monitoring.md), mục 2.

**Code thay đổi.**

| File | Thay đổi |
|---|---|
| `SecurityConfig.java` của Room, Reservation, Auth | Thêm `/actuator/health/**` vào danh sách công khai |
| `SecurityConfig.java` của Reservation | `/actuator/metrics/**` chỉ cho vai trò ADMIN |
| `application.properties` của Room, Reservation, Auth, Audit, Service Registry và `application.yml` của Gateway | Bật probes; với service có database: `readiness.include=readinessState,db` |

**Kết quả kiểm thử trước và sau.**

| | Trước (bản TH8) | Sau (bản TH9-10) |
|---|---|---|
| Gọi liveness, readiness của Reservation | Bị từ chối | 200 `UP` |
| Khi `reservation-db` dừng | Không quan sát được | Liveness 200, readiness 503 |
| Nơi ghi kết quả thực tế | `th910-baseline-before-*.json`, mục `probes` | TC-MON-01, TC-MON-03 |

## Vấn đề phát hiện nhưng chưa cải tiến

Các vấn đề sau được ghi nhận trong quá trình kiểm thử và phân tích, có hướng xử lý nhưng chưa triển khai. Chi tiết ở [communication-management.md](communication-management.md), mục 9.

1. Lỗi lấy service token từ Auth được báo với mã của Room.
2. Retry khi read timeout làm thời gian chờ tăng gấp ba.
3. Chưa có `Idempotency-Key` để lần gửi lại nhận đúng kết quả cũ.
4. API Gateway chưa có timeout riêng và chưa ghi log theo Correlation ID.
5. Chưa có Outbox cho sự kiện gửi Audit.
