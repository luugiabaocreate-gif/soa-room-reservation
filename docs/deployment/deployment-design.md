# TH8 — Thiết kế triển khai SOA Room Reservation

## 1. Mục tiêu triển khai

TH8 không thay đổi ownership, API contract hay security model đã chốt từ TH1–TH7. Mục tiêu là biến hệ thống thành một deployment có thể lặp lại trên một máy sạch bằng:

```powershell
docker compose up -d --build
```

Một deployment đạt yêu cầu khi:

1. Docker build được image cho UI và sáu Spring component.
2. Docker Compose khởi động được hạ tầng, service và UI trong một topology.
3. Service gọi service bằng Docker DNS/Eureka Service ID; không có container nào dùng `localhost` để tìm container khác.
4. PostgreSQL/RabbitMQ có named volume; dừng/xóa container thông thường không xóa dữ liệu.
5. Mỗi Spring service có `/actuator/health`; health detail không công khai.
6. Có thể xem log, dừng/restart service, xác minh Eureka và phục hồi.

![Deployment architecture](deployment-architecture.png)

> File SVG cùng sơ đồ có tại [`deployment-architecture.svg`](deployment-architecture.svg), thuận tiện xem sắc nét trên GitHub.

---

## 2. Hai loại “địa chỉ” phải phân biệt

| Nơi request chạy | Địa chỉ đúng | Ví dụ | Lý do |
|---|---|---|---|
| Browser trên máy người dùng | Host/public URL của Gateway | `http://localhost:8088` khi demo local; URL tunnel khi public | `localhost` của browser là máy đang mở trình duyệt. |
| Container gọi container | Tên Docker service | `http://service-registry:8761/eureka/`, `jdbc:postgresql://room-db:5432/room_db` | Docker bridge network cung cấp DNS theo tên service. |
| Business Consumer tìm Provider | Service ID Eureka | `http://ROOM-SERVICE`, `http://AUTH-SERVICE` | LoadBalancer chọn instance Provider đang đăng ký. |

Sai lầm phổ biến là đặt `http://localhost:8761/eureka/` trong container `reservation-service`. Khi đó `localhost` là chính Reservation container, không phải Eureka. TH8 dùng `http://service-registry:8761/eureka/` trong Compose.

---

## 3. Thành phần, ownership và dependency

| Compose service | Trách nhiệm | Dữ liệu/hạ tầng sở hữu | Consumer chính | Provider/dependency | Số instance |
|---|---|---|---|---|---:|
| `web-ui` | Static Login Portal + Operations UI | Không sở hữu business data | Browser | Gateway public URL build-time | 1 |
| `api-gateway` | Browser entry point, route `lb://SERVICE-ID` | Không sở hữu DB | Web UI/browser | Eureka, Auth, Room, Reservation, Audit | 1 |
| `service-registry` | Eureka registration/discovery | Registry state, không phải business DB | Tất cả backend services | — | 1 |
| `auth-service` | BCrypt login, user/service JWT | `auth_db` | UI, Reservation | `auth-db`, Eureka | 1 |
| `room-service-1` | Room Provider | chung `room_db` | Gateway, Reservation | `room-db`, Eureka | 1 trong 2 |
| `room-service-2` | Room Provider | chung `room_db` | Gateway, Reservation | `room-db`, Eureka | 1 trong 2 |
| `reservation-service` | Reservation, ownership, availability, cancellation | `reservation_db` | Gateway | Eureka, Auth, Room, RabbitMQ, `reservation-db` | 1 |
| `audit-service` | Consume reservation lifecycle event | RabbitMQ queue/log; không sở hữu business DB | RabbitMQ | RabbitMQ, Eureka | 1 |
| `rabbitmq` | AMQP broker | `rabbitmq_data` volume | Reservation, Audit | — | 1 |
| `room-db` | PostgreSQL Room | `room_db_data` volume | Room x2 | — | 1 |
| `reservation-db` | PostgreSQL Reservation | `reservation_db_data` volume | Reservation | — | 1 |
| `auth-db` | PostgreSQL Auth | `auth_db_data` volume | Auth | — | 1 |

### Vì sao hai Room instance phải dùng chung `room_db`?

`ROOM-SERVICE` là service có business state. Nếu `room-1` và `room-2` dùng hai database riêng, một instance có thể biết Room A đã đổi trạng thái còn instance kia không biết; đó là dữ liệu không nhất quán, không phải scale-out đúng. Vì vậy cả hai dùng cùng một Room owner database và cùng Service ID `ROOM-SERVICE`.

---

## 4. Luồng khởi động và readiness

```mermaid
flowchart TB
    DB1[(auth-db)] --> AUTH[auth-service]
    DB2[(room-db)] --> ROOM1[room-service-1]
    DB2 --> ROOM2[room-service-2]
    DB3[(reservation-db)] --> RES[reservation-service]
    MQ[(RabbitMQ)] --> RES
    MQ --> AUDIT[audit-service]
    REG[Eureka Registry] --> AUTH
    REG --> ROOM1
    REG --> ROOM2
    REG --> RES
    REG --> AUDIT
    AUTH --> GW[API Gateway]
    ROOM1 --> GW
    ROOM2 --> GW
    RES --> GW
    AUDIT --> GW
    GW --> UI[web-ui]
```

`depends_on` với điều kiện `service_healthy` chỉ điều phối thứ tự bắt đầu. Nó **không** thay thế retry/discovery trong code. Một container có trạng thái `running` cũng không chắc Spring Boot/JPA đã sẵn sàng; vì vậy TH8 dùng healthcheck HTTP đến `/actuator/health`, còn launcher chờ cả Eureka registration.

---

## 5. Cấu hình môi trường và secret

Root `.env.example` chỉ chứa tên biến và giá trị local không nhạy cảm. Mỗi người tạo `.env` riêng rồi thay:

```text
JWT_SECRET=<Base64 32-byte secret>
RESERVATION_SERVICE_CLIENT_SECRET=<random long secret>
```

Quy tắc:

- `.env` đã bị Git ignore, không commit hoặc quay video nội dung file.
- Dockerfile không copy `.env` hoặc hard-code password/secret.
- `WEB_UI_ORIGIN` là **browser origin thực tế** được phép CORS.
- `VITE_API_GATEWAY_BASE_URL` là biến build-time của Vite. Thay đổi biến này cần rebuild image `web-ui`.
- Đổi DB host port chỉ ảnh hưởng máy host; các service nội bộ vẫn dùng `room-db:5432`, `auth-db:5432`, `reservation-db:5432`.

---

## 6. Health, logs và restart policy

- Sáu Spring component expose `health,info`; `management.endpoint.health.show-details=never` để không đưa DB/RabbitMQ details ra endpoint công khai.
- Compose healthcheck gọi chính `/actuator/health`, không chỉ kiểm tra process container.
- `restart: unless-stopped` cho phép Docker tự khởi động lại container sau Docker Engine/máy host restart, nhưng không biến business failure thành business success.
- Docker log driver `local` xoay file ở 10 MB × 3 per container để log không phình vô hạn.

Ba mức phải kiểm tra riêng:

| Mức | Câu hỏi | Công cụ |
|---|---|---|
| Container status | Container có đang chạy không? | `docker compose ps` |
| Application health | Spring Boot và dependency thiết yếu có `UP` không? | `/actuator/health` |
| Business availability | Người dùng có login/tìm/đặt phòng đúng không? | UI/API integration test |

---

## 7. Giới hạn phạm vi trung thực

TH8 là deployment/vận hành lặp lại được ở mức học phần, không tự nhận là production HA hoàn chỉnh. Chưa có Kubernetes, Eureka cluster/HA, automatic backup schedule, distributed tracing, production secret vault hay transactional outbox. Những phần đó là hướng nâng cấp, không phải thứ source hiện tại giả vờ đã có.
