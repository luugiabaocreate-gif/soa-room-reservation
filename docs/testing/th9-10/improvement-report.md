# TH9-10 – Đánh giá và cải tiến (Nhiệm vụ 6)

Bài thực hành yêu cầu chọn tối thiểu 1 vấn đề phát hiện trong quá trình kiểm thử, cải tiến, rồi kiểm thử lại trước và sau. Nhóm thực hiện 5 cải tiến. Ba cải tiến đầu xuất phát từ việc xây dựng test case; hai cải tiến sau xuất phát từ các test case FAIL ở lần chạy đầu tiên.

| Mã | Vấn đề | Loại cải tiến | Kiểm thử trước | Kiểm thử sau |
|---|---|---|---|---|
| C1 | Đăng ký phòng cho thời gian đã qua vẫn được chấp nhận | Bổ sung validation | Baseline, mục `pastStartTime` | TC-NEG-03 |
| C2 | Không theo dõi được một request qua nhiều dịch vụ; log không có thời gian xử lý | Bổ sung Correlation ID và log | Baseline, mục `correlationId` | TC-TRACE-01 đến 03, TC-PERF-01 |
| C3 | Liveness và readiness không gọi được và không phân biệt với nhau | Bổ sung cấu hình giám sát | Baseline, mục `probes` | TC-MON-01, TC-MON-03 |
| C4 | Phòng không tồn tại trả 500 thay vì 404 | Sửa error mapping | TC-INT-02, lần chạy 20261211-202029 (FAIL) | TC-INT-02, lần chạy 20261211-211716 (PASS) |
| C5 | Sau khi Room khởi động lại, API Gateway không gọi được Room trong hơn 8 phút | Sửa cấu hình Service Discovery | TC-REC-01, lần chạy 20261211-202029 (FAIL) | TC-REC-01, lần chạy 20261211-211716 (PASS) |

Kết quả của từng lần chạy được ghi ở [results/run-history.md](results/run-history.md).

| Lần chạy | Trạng thái hệ thống | PASS | FAIL |
|---|---|---|---|
| 20261211-202029 | Đã có C1, C2, C3 | 32 | 5 |
| 20261211-211716 | Thêm C4, C5 và bản sửa script đo | 37 | 0 |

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
| Kết quả lần chạy 20261211-202029 | | TC-NEG-03 PASS: 400 `INVALID_RESERVATION_TIME` với `startTime=2026-12-10T09:00:00`; tổng số đăng ký 9 → 9 |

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
| Kết quả lần chạy 20261211-202029 | | TC-TRACE-01 PASS: Response trả lại đúng ID; cùng ID có trong log của 3 dịch vụ (Reservation 4 dòng, Room 1 dòng, Audit 1 dòng) |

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
| Kết quả lần chạy 20261211-202029 | | TC-MON-01 PASS: 21 lần gọi trên 7 tiến trình đều 200 `UP`. TC-MON-03 PASS: Database dừng thì liveness 200, readiness 503; database chạy lại thì readiness 200 |

## C4. Phòng không tồn tại trả 500 thay vì 404

**Mô tả vấn đề.** Ở lần chạy 20261211-202029, TC-INT-02 gửi yêu cầu đăng ký với `roomId=999999`. Kết quả mong đợi là 404 `ROOM_NOT_FOUND`. Kết quả thực tế là **500 `INTERNAL_ERROR`**. Tổng số đăng ký không đổi (9 → 9) và Reservation chỉ gọi Room 1 lần, nên dữ liệu không sai; cái sai là mã lỗi trả cho client.

**Phân loại.** Lỗi hệ thống, cụ thể là lỗi hồi quy (regression): Chức năng này chạy đúng ở TH6 (test I02 trong `integration/test-results.md`) và hỏng từ TH8.

**Nguyên nhân.** Hai thay đổi đúng khi đứng riêng nhưng sai khi kết hợp:

1. `RoomClient.getRoomById` có `@Retryable`. Khi Room trả 404, phương thức ném `RoomNotFoundException`. Spring Retry tìm một phương thức `@Recover` cho **mọi** ngoại lệ thoát ra khỏi phương thức `@Retryable`, kể cả ngoại lệ không thuộc diện retry. Phương thức `@Recover` duy nhất chỉ nhận `RestClientException`, nên Spring Retry không tìm thấy và bọc ngoại lệ gốc trong `ExhaustedRetryException("Cannot locate recovery method")`.
2. Trước TH8, `GlobalExceptionHandler` không có handler cho `ExhaustedRetryException`, nên Spring MVC lần theo nguyên nhân gốc, gặp `RoomNotFoundException` và trả 404. Ở TH8, để lỗi 5xx không còn bị che thành 401, một handler bắt mọi `Exception` được thêm vào. Handler này khớp ngay với `ExhaustedRetryException`, nên Spring MVC không còn lần theo nguyên nhân gốc và trả 500.

Kiểm thử của TH8 chỉ gồm các kịch bản dừng và khởi động lại dịch vụ, không chạy lại trường hợp 404, nên lỗi không lộ ra. Đây đúng là tình huống mà Regression Testing nhắm tới.

**Ảnh hưởng.** Client nhận "lỗi hệ thống" cho một lỗi do chính dữ liệu của mình và không biết cần sửa `roomId`. Người vận hành thấy lỗi 500 trong log cho một tình huống hoàn toàn bình thường. Trường hợp không tìm được instance Room nào (ngoại lệ đã được chuyển thành `RoomServiceUnavailableException`) cũng đi cùng đường này và trả 500 thay vì 503.

**Giải pháp.** Thêm vào `RoomClient` phương thức `@Recover` nhận `RuntimeException` và ném lại nguyên ngoại lệ. Spring Retry chọn phương thức có kiểu ngoại lệ gần nhất, nên mọi `RestClientException` vẫn vào phương thức cũ (trả 503 hoặc 504), còn ngoại lệ nghiệp vụ được trả nguyên vẹn cho `GlobalExceptionHandler`.

```java
@Recover
public RoomResponse rethrowNonRetryableRoomFailure(RuntimeException exception, Long roomId) {
    throw exception;
}
```

**Code thay đổi.** `reservation-service/.../client/RoomClient.java`: Thêm hai phương thức `@Recover`, một cho `getRoomById` và một cho `findAvailableRooms`.

**Kết quả kiểm thử trước và sau.**

| | Trước (lần chạy 20261211-202029) | Sau |
|---|---|---|
| Request | `POST /api/v1/reservations`, `roomId=999999` | Như trước |
| Kết quả mong đợi | 404 `ROOM_NOT_FOUND`, không lưu, không retry | Như trước |
| Kết quả thực tế | 500 `INTERNAL_ERROR`; tổng số đăng ký 9 → 9; gọi Room 1 lần | 404 `ROOM_NOT_FOUND` sau 43 ms; tổng số đăng ký 24 → 24; gọi Room 1 lần, log ghi `Room Service answered 404 for roomId=999999 in 30 ms` |
| Trạng thái | FAIL | PASS (lần chạy 20261211-211716) |

## C5. API Gateway không gọi được Room trong hơn 8 phút sau khi Room khởi động lại

**Mô tả vấn đề.** Ở lần chạy 20261211-202029, sau khi TC-FAIL-01 dừng cả hai Room instance và khởi động lại, script chờ luồng nghiệp vụ sẵn sàng. Trong suốt thời gian chờ:

| Lời gọi | Đường đi | Kết quả |
|---|---|---|
| Đăng nhập | Client → Gateway → Auth | 200 |
| Danh sách phòng | Client → Gateway → **Room** | **500** |
| Probe | Client → Gateway → Reservation → **Room** | 200 |

Sau 180 giây script dừng TC-REC-01. Nhóm SLOW chờ thêm 180 giây vẫn nhận 500 nên không chạy được (TC-FAIL-02, TC-REC-02). Nhóm READINESS chờ thêm 149 giây thì luồng nghiệp vụ mới sẵn sàng. Như vậy API Gateway không gọi được Room trong ít nhất 509 giây kể từ khi hai container Room đã `healthy`, trong khi Reservation gọi Room bình thường ngay từ đầu.

**Phân loại.** Lỗi cấu hình (Service Discovery), không phải lỗi mã nguồn và không phải lỗi dữ liệu.

**Nguyên nhân.** Cùng một Provider nhưng hai Consumer cho kết quả khác nhau, nên vấn đề nằm ở cách Gateway tìm địa chỉ của Room:

1. Các dịch vụ đăng ký vào Eureka bằng **hostname của container** vì chưa cấu hình `eureka.instance.prefer-ip-address`. Consumer phải hỏi DNS của Docker để đổi hostname thành IP.
2. `docker compose stop` trả lại IP của container; `docker compose start` cấp lại IP. Khi hai Room instance được khởi động cùng lúc, IP của chúng có thể đổi chỗ cho nhau. Hai instance lắng nghe ở hai cổng khác nhau (8080 và 8084), nên gọi đúng hostname nhưng sai IP sẽ bị từ chối kết nối.
3. DNS của Docker trả lời với thời gian sống (TTL) 600 giây. API Gateway dùng Reactor Netty, thư viện này giữ kết quả DNS theo TTL, nên Gateway tiếp tục gọi IP cũ. Reservation dùng bộ phân giải của JDK, chỉ giữ kết quả khoảng 30 giây, nên không bị ảnh hưởng.

Điểm 1 được xác nhận từ cấu hình. Điểm 2 và 3 là cơ chế phù hợp với toàn bộ quan sát ở trên: Thời gian bị lỗi (509 giây) nằm trong TTL 600 giây, chỉ Gateway bị ảnh hưởng, và hiện tượng tự hết mà không cần khởi động lại gì.

**Minh chứng từ log của API Gateway.** Log của Gateway trong lần chạy 20261211-202029 được lưu ở [results/gateway-connection-refused-20261211-202029.txt](results/gateway-connection-refused-20261211-202029.txt). File có 162 lần `Connection refused`, tất cả tới đúng hai địa chỉ:

| Địa chỉ Gateway đã gọi (hostname/IP:cổng) | Số lần bị từ chối |
|---|---|
| `6c6573bbb3b8/172.20.0.8:8080` | 74 |
| `9d94552a7242/172.20.0.10:8084` | 88 |

Log này cho biết ba điều:

- Gateway gọi Room bằng hostname của container (phần trước dấu `/`), đúng như điểm 1.
- Lỗi là "từ chối kết nối" chứ không phải hết thời gian chờ: Ở IP đó có một máy đang chạy nhưng không có gì lắng nghe ở cổng được gọi.
- Cùng lúc đó hai Room instance đều `healthy` ở cổng 8080 và 8084, và Reservation gọi được chúng. Vậy cặp IP và cổng mà Gateway đang giữ không còn khớp với container thật.

Ba điều trên khớp với điểm 2 và 3. Phần chưa được đo trực tiếp: Script không ghi lại IP thật của hai container tại thời điểm đó, nên việc "hai IP đổi chỗ cho nhau" là suy ra từ log chứ chưa được đối chiếu bằng `docker inspect`; con số TTL 600 giây lấy từ tài liệu của Docker, không phải số đo. Để lần sau không phải lấy log bằng tay, script nay tự ghi các dòng từ chối kết nối của Gateway vào file minh chứng (`gatewayLogWhenRecoveryWasSlow`) mỗi khi thời gian phục hồi vượt giới hạn.

**Ảnh hưởng.** Người dùng không xem được danh sách phòng qua Gateway trong nhiều phút dù mọi container đều `healthy`. Ở TH8, hiện tượng "container healthy nhưng nghiệp vụ chưa chạy" được giải thích bằng chu kỳ cập nhật của Eureka (30–90 giây); kiểm thử phục hồi lần này cho thấy còn một nguyên nhân thứ hai, kéo dài hơn nhiều và chỉ xảy ra khi IP của container thay đổi.

**Giải pháp.** Cấu hình cả năm Eureka client (Auth, Room, Reservation, Audit, Gateway) đăng ký bằng địa chỉ IP:

```properties
eureka.instance.prefer-ip-address=true
```

Mỗi lần khởi động, dịch vụ đăng ký lại với IP hiện tại của nó. Consumer nhận IP trực tiếp từ Eureka và không cần hỏi DNS, nên không còn phụ thuộc vào kết quả DNS đã lưu. Thời gian phục hồi quay về mức của chu kỳ Eureka.

**Code thay đổi.** `application.properties` của Auth, Room, Reservation, Audit và `application.yml` của Gateway.

**Kết quả kiểm thử trước và sau.**

| | Trước (lần chạy 20261211-202029) | Sau |
|---|---|---|
| Thao tác | Dừng rồi khởi động lại hai Room instance, chờ nghiệp vụ sẵn sàng | Như trước |
| Kết quả mong đợi | Nghiệp vụ sẵn sàng trong vòng 120 giây sau khi container healthy; gửi lại request nhận 201 | Như trước |
| Kết quả thực tế | Chưa sẵn sàng sau 180 giây (`login=200 rooms=500 probe=200`); tổng cộng ít nhất 509 giây | Container healthy sau 30 giây; nghiệp vụ sẵn sàng sau thêm **34 giây** (`secondsFromHealthyToBusinessReady`); gửi lại request nhận 201 sau 43 ms |
| Trạng thái | FAIL; kéo theo TC-FAIL-02 và TC-REC-02 không chạy được | PASS (lần chạy 20261211-211716); TC-FAIL-02 và TC-REC-02 chạy được và PASS |

Để đo được thay vì chỉ báo hết thời gian chờ, script nay chờ tối đa 660 giây, ghi lại thời gian thực tế và đánh FAIL nếu vượt 120 giây.

**Tác dụng phụ của C5.** Thời gian phục hồi giảm từ ít nhất 509 giây xuống 34 giây, nhưng thời gian client nhận lỗi khi cả hai Room dừng (TC-FAIL-01) lại tăng:

| | Lần chạy 20261211-202029 (đăng ký bằng hostname) | Lần chạy 20261211-211716 (đăng ký bằng IP) |
|---|---|---|
| Response | 503 sau 7691 ms | 503 sau 19048 ms |
| Thời gian ba lần gọi Room trong log | 6592 ms, 3 ms, 54 ms | 6008 ms, 6006 ms, 6011 ms |
| Tổng số đăng ký | 23 → 23 | 38 → 38 |

Ở lần chạy sau, cả ba lần gọi đều mất khoảng 6 giây, bằng hai lần connect timeout 3 giây (mỗi instance một lần). Khi gọi tới IP của một container đã dừng thì không có gì trả lời, nên Consumer phải chờ hết connect timeout. Ở lần chạy đầu, lần gọi thứ hai và thứ ba thất bại gần như ngay lập tức; nguyên nhân chưa được xác minh, khả năng là hostname của container đã dừng không còn phân giải được nên lỗi trả về ngay.

Cả hai kết quả đều trong giới hạn 30 giây của test case và đều không ghi dữ liệu. Nhóm chấp nhận đánh đổi này vì 34 giây phục hồi so với hơn 8 phút là lợi ích lớn hơn nhiều. Cách rút ngắn 19 giây được ghi ở mục "Vấn đề phát hiện nhưng chưa cải tiến".

## Phân tích các test case FAIL của lần chạy 20261211-202029

| Test case | Kết quả thực tế | Nhóm nguyên nhân | Nguyên nhân | Xử lý |
|---|---|---|---|---|
| TC-INT-02 | 500 `INTERNAL_ERROR` thay vì 404 | Lỗi hệ thống (hồi quy) | Mục C4 | Đã sửa mã nguồn |
| TC-REC-01 | Nghiệp vụ chưa sẵn sàng sau 180 giây | Lỗi cấu hình | Mục C5 | Đã sửa cấu hình |
| TC-FAIL-02 | Không chạy được | Lỗi test setup (điều kiện đầu vào không đạt) | Hệ quả của C5: Script yêu cầu luồng nghiệp vụ sẵn sàng trước khi bật độ trễ | Hết khi C5 được sửa |
| TC-REC-02 | Không chạy được | Lỗi test setup (điều kiện đầu vào không đạt) | Như TC-FAIL-02 | Hết khi C5 được sửa |
| TC-PERF-01 | Script báo `Argument types do not match` | Lỗi test setup | Lỗi của script đo trên Windows PowerShell 5.1 ở phần tính thống kê; 20 request chưa được đánh giá. Không phải lỗi của hệ thống | Viết lại phần tính thống kê bằng mảng thường; script nay ghi kèm số dòng khi gặp lỗi |

Ba trong năm test case FAIL không phản ánh lỗi của hệ thống. Hai test case còn lại (TC-INT-02, TC-REC-01) là lỗi thật mà các bài trước chưa phát hiện.

Ở lần chạy 20261211-211716, sau khi sửa, cả năm test case trên đều PASS.

## Vấn đề phát hiện nhưng chưa cải tiến

Các vấn đề sau được ghi nhận trong quá trình kiểm thử và phân tích, có hướng xử lý nhưng chưa triển khai. Chi tiết ở [communication-management.md](communication-management.md), mục 9.

1. Lỗi lấy service token từ Auth được báo với mã của Room.
2. Hai lớp retry chồng nhau: Spring Retry gọi 3 lần, và trong mỗi lần LoadBalancer thử thêm instance còn lại. Một request thất bại vì Room dừng hoặc chậm phải chờ khoảng 19 giây, và Reservation gọi Room tới 6 lần cho một request. Ước tính ban đầu của nhóm là 10 giây; số đo của TC-FAIL-01 và TC-FAIL-02 cho thấy ước tính đó sai. Hướng xử lý: Chỉ giữ một lớp retry và giảm connect timeout.
3. Chưa có `Idempotency-Key` để lần gửi lại nhận đúng kết quả cũ.
4. API Gateway chưa có timeout riêng và chưa ghi log theo Correlation ID.
5. Chưa có Outbox cho sự kiện gửi Audit.
