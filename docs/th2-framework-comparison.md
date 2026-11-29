# TH2 — Cùng một bài toán Consumer, hai framework

Bài toán: **một Consumer cần xác minh phòng `roomId` qua Room Provider (Spring Boot) trước khi dùng dữ liệu đó.**

- Consumer 1: `reservation-service` (Java 17, Spring Boot) — dùng trong nghiệp vụ tạo Reservation.
- Consumer 2: `room-lookup-express` (Node.js 22, Express) — xem [`room-lookup-express/README.md`](../room-lookup-express/README.md).

Cả hai gọi **cùng một contract** `GET /api/v1/rooms/{id}` của `ROOM-SERVICE`, cùng tìm Provider qua **Eureka**, cùng ánh xạ lỗi về một ý nghĩa. Room Provider không biết và không cần biết Consumer viết bằng ngôn ngữ nào.

## Bảng so sánh

| Tiêu chí | Spring Boot (`reservation-service`) | Node.js + Express (`room-lookup-express`) |
|---|---|---|
| Ngôn ngữ | Java 17, kiểu tĩnh | JavaScript (ES module), kiểu động |
| Tạo REST API | `@RestController`, `@GetMapping`, `@PathVariable` | `app.get('/api/express/rooms/:id', handler)` |
| HTTP Client | `RestClient` + `SimpleClientHttpRequestFactory` (timeout) | `fetch` có sẵn trong Node 22 + `AbortSignal.timeout(3000)` |
| JSON | Jackson tự map JSON ↔ `record RoomResponse` | `response.json()` / `res.json()`; không có kiểu, tự kiểm tra trường |
| Service Discovery | `spring-cloud-starter-netflix-eureka-client` + `@LoadBalanced` → gọi `http://ROOM-SERVICE` | Tự gọi Eureka REST API `GET /eureka/apps/ROOM-SERVICE`, lọc `status=UP`, round-robin (~40 dòng) |
| Retry / fallback | `@Retryable(maxAttempts=3)` + `@Recover` (khai báo) | Chưa retry; tự xóa cache registry khi instance chết để lần sau khám phá lại (viết tay) |
| Xử lý lỗi | `@RestControllerAdvice` tập trung | Hàm `sendError` + lớp `RoomLookupError` |
| Bảo mật khi gọi Provider | Xin **machine token** riêng từ Auth (`SERVICE_RESERVATION`, audience `room-service`), không forward JWT người dùng | **On-behalf-of**: chuyển JWT của chính người gọi, chỉ tới đúng Provider có trong audience; Room vẫn tự verify |
| Dependency | Spring Boot parent + Web MVC, Security, JPA, Validation, Eureka, Retry, AMQP, springdoc, jjwt… | Một package: `express` |
| Cấu hình | `application.properties` + biến môi trường | Chỉ biến môi trường (`src/config.js`) |
| Kích thước image | JRE 17 (≈ vài trăm MB) | `node:22-alpine` (≈ hơn 100 MB) |
| Thời gian khởi động | *Đo:* `docker compose logs reservation-service \| findstr "Started"` → … giây | *Đo:* thời gian từ `docker compose up` đến dòng `listening on :8090` → … giây |
| Unit test | JUnit 5 + Mockito (`ReservationServiceCreateTest`) | `node:test` có sẵn, inject `fetch` giả (7 test) |
| Mức độ phức tạp | Nhiều khái niệm (bean, proxy, annotation), nhưng retry/discovery/security có sẵn | Ít khái niệm, đọc thẳng được; mỗi năng lực hạ tầng phải tự viết hoặc thêm thư viện |

> Hai dòng "thời gian khởi động" cần được đo trên máy nhóm rồi điền số thật — không ghi số ước lượng.

## Kết luận

1. **REST API không đồng nghĩa với Spring Boot.** Express gọi được Provider Spring Boot chỉ nhờ ba thứ chung: HTTP, JSON và JWT Bearer.
2. **Contract mới là thứ được chia sẻ**, không phải code: hai Consumer cùng phụ thuộc `GET /api/v1/rooms/{id}` và cùng cách hiểu `404/503/504`.
3. **Discovery cũng độc lập với framework:** Eureka có REST API, nên Node.js đăng ký/khám phá được mà không cần thư viện Netflix.
4. Spring Boot đổi độ phức tạp lấy năng lực có sẵn (retry, load balancer, security filter). Express gọn hơn nhưng nhóm phải tự chịu trách nhiệm cho từng năng lực đó.
5. Khác biệt bảo mật là **có chủ đích**: Reservation là service độc lập nên dùng danh tính máy; Express chỉ là lớp tra cứu thay mặt người dùng, nên dùng token của chính người dùng và chỉ gửi tới một Provider.
