# Câu 2.1 – Kiến trúc tích hợp và triển khai

Hệ thống quản lý phòng học và đăng ký sử dụng phòng gồm 5 service nghiệp vụ (Room Service chạy 2 instance), một Service Registry (Eureka), một API Gateway và các thành phần hạ tầng (3 PostgreSQL, RabbitMQ, Web UI). Tất cả được triển khai bằng một file Docker Compose, gồm 12 container trong mạng `soa-network`.

## 1. Sơ đồ kiến trúc

**Sơ đồ tích hợp** ([integration-architecture.png](integration-architecture.png), mã nguồn Mermaid ở [integration-architecture.mmd](integration-architecture.mmd)) cho biết service nào gọi service nào, bằng cơ chế gì, và mỗi service sở hữu database nào. Màu xanh dương là Consumer, màu xanh lá là Provider.

![Kiến trúc tích hợp](integration-architecture.png)

**Sơ đồ triển khai** ([deployment-architecture.png](deployment-architecture.png)) cho biết các container, cổng, Docker network và volume.

![Kiến trúc triển khai](deployment-architecture.png)

## 2. Bảng mô tả dịch vụ

| Service (Service ID) | Chức năng | API chính | Database | Vai trò | Phụ thuộc |
|---|---|---|---|---|---|
| Auth Service (`AUTH-SERVICE`) | Đăng nhập, băm mật khẩu BCrypt, cấp JWT cho người dùng và machine token cho service | `POST /api/v1/auth/login`, `POST /api/v1/auth/service-token` | `auth_db` | Provider | auth-db, Eureka |
| Room Service (`ROOM-SERVICE`, 2 instance) | Quản lý phòng học: thêm, sửa, xóa, tìm kiếm, lọc, phân trang | `GET/POST /api/v1/rooms`, `GET/PUT/PATCH/DELETE /api/v1/rooms/{id}`, `GET /api/v2/rooms` | `room_db` (2 instance dùng chung) | Provider | room-db, Eureka |
| Reservation Service (`RESERVATION-SERVICE`) | Đăng ký, hủy, tra cứu lịch sử dụng phòng; kiểm tra phòng trống theo khung giờ | `POST/GET /api/v1/reservations`, `PATCH /api/v1/reservations/{id}/cancel`, `GET /api/v2/reservations`, `GET /api/v3/availability` | `reservation_db` | **Consumer** của Room và Auth; Provider cho Gateway | reservation-db, Eureka, Auth, Room, RabbitMQ |
| Audit Service (`AUDIT-SERVICE`) | Nhận và ghi nhận sự kiện đăng ký/hủy phòng | Consumer queue `reservation.audit.queue` | Không có DB nghiệp vụ | Consumer sự kiện | RabbitMQ, Eureka |
| API Gateway (`API-GATEWAY`) | Cổng vào duy nhất của trình duyệt, định tuyến `lb://SERVICE-ID` | `/api/v1/auth/**`, `/api/v1/rooms/**`, `/api/v1/reservations/**`… | Không | Consumer (định tuyến) | Eureka, các service |
| Service Registry (Eureka) | Lưu danh sách instance đang hoạt động, phục vụ Service Discovery | `/eureka/apps` | Không | Hạ tầng | Không |

Nguyên tắc dữ liệu: Mỗi service chỉ đọc/ghi database của chính mình. `reservation_db` chỉ lưu `roomId` của phòng, không có khóa ngoại sang `room_db`. Mọi thông tin về phòng đều được lấy qua API của Room Service.

## 3. Quy trình nghiệp vụ có giao tiếp giữa các dịch vụ: Sinh viên đăng ký phòng

1. Sinh viên đăng nhập qua Gateway và nhận JWT từ Auth Service.
2. Sinh viên gửi `POST /api/v1/reservations` qua Gateway. Gateway tìm `RESERVATION-SERVICE` qua Eureka rồi chuyển tiếp request.
3. Reservation Service kiểm tra JWT và quyền sở hữu: sinh viên chỉ được đăng ký cho chính mình.
4. Reservation Service (Consumer) xin machine token từ Auth Service (Provider), rồi gọi `GET /api/v1/rooms/{id}` tới `http://ROOM-SERVICE`. LoadBalancer chọn `room-service-1` hoặc `room-service-2`.
5. Dựa trên kết quả của Room, Reservation kiểm tra phòng có tồn tại không, có đang `AVAILABLE` không và có đủ sức chứa không. Sau đó, trong transaction của `reservation_db`, nó khóa theo phòng, kiểm tra trùng lịch rồi lưu đăng ký với trạng thái `CONFIRMED`.
6. Reservation gửi sự kiện `reservation.confirmed` lên RabbitMQ. Audit Service nhận sự kiện này một cách bất đồng bộ.

Khi Provider lỗi: Room trả 404 thì Reservation trả `404 ROOM_NOT_FOUND`. Room không phản hồi hoặc không còn instance thì Reservation trả `503 ROOM_SERVICE_UNAVAILABLE` (sau 3 lần thử). Room phản hồi quá 3 giây thì trả `504 ROOM_SERVICE_TIMEOUT`. Trong mọi trường hợp lỗi, không có đăng ký nào được ghi.
