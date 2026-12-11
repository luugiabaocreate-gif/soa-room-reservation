# SOA Room Reservation — TH1 đến TH8 + Campus Operations

> **Một hệ thống quản lý phòng học và đăng ký sử dụng phòng theo hướng dịch vụ (service-oriented), không phải một tập hợp CRUD rời rạc.**
>
> Mục tiêu của dự án là mô tả rõ: ai sở hữu dữ liệu nào, request đi qua đâu, service nào được quyền gọi service nào, lỗi được trả về thế nào và vì sao người dùng không thể xem/sửa dữ liệu không thuộc quyền của mình.

| Phiên bản source đã chốt | Tag/branch | Ý nghĩa |
|---|---|---|
| TH1 → TH5 | `th5-auth-security-complete` | Auth, JWT, RBAC, ownership và evidence. |
| TH6 | `th6-integration-consumption-complete` | Reservation Consumer ↔ Room Provider integration, contract và evidence. |
| Campus Operations Platform | `feature/campus-operations-platform` | Nâng UI thành Login Portal + role workspaces; bổ sung Availability capability và Reservation cancellation lifecycle. |
| TH7 | `feature/service-registry-discovery` | Eureka Service Registry, Service Discovery, hai Room instance và API Gateway. |

> Hai tag TH5/TH6 là baseline ổn định. Nâng cấp Campus Operations được phát triển trên branch riêng để các flow/evidence đã chốt không bị xáo trộn.

---

## 1. Đọc trong 90 giây: dự án này giải quyết việc gì?

Một trường có các phòng lý thuyết/lab. Sinh viên cần đăng ký phòng cho một khoảng thời gian; cán bộ quản lý cần quản trị phòng; quản trị viên có quyền nghiệp vụ rộng hơn. Hệ thống phải trả lời được các câu hỏi rất cụ thể:

1. **Phòng nào có tồn tại, còn hoạt động và đủ chỗ không?** → Room Service.
2. **Khoảng giờ này có bị người khác đăng ký trùng không?** → Reservation Service.
3. **Ai đang gọi API, họ có role gì và họ có được làm việc này không?** → Auth Service + Spring Security.
4. **Sinh viên A có thể gửi mã sinh viên B trong body để tạo/xem hộ không?** → Không. Reservation Service lấy identity từ JWT, không tin body/query của browser.
5. **Một Reservation vừa được xác nhận có được theo dõi độc lập không?** → Reservation publish event; Audit Service consume từ RabbitMQ.

Nói ngắn gọn: **Room quản lý phòng; Reservation quản lý lịch đăng ký; Auth quản lý danh tính/token; Audit quan sát event.** Không service nào được “tiện tay” dùng database của service khác.

---

## 2. Bản đồ năng lực theo từng học phần

| Mốc | Năng lực đã triển khai | Câu hỏi phải trả lời được khi bảo vệ |
|---|---|---|
| **TH1** | Room CRUD, validation, error response, search | Vì sao Room là owner duy nhất của dữ liệu phòng? |
| **TH2** | Reservation, gọi REST Room đồng bộ, retry/fallback, RabbitMQ Audit; **Consumer thứ hai bằng Node.js + Express** ([so sánh framework](docs/th2-framework-comparison.md)) | Reservation tạo được vì sao vẫn phải gọi Room? Khi Room/RabbitMQ chết thì sao? REST có đồng nghĩa Spring Boot không? |
| **TH3** | API v2 filter/sort/pagination, PUT vs PATCH, Swagger/OpenAPI, CORS, Web UI | UI lấy dữ liệu qua API thế nào, không đọc database ra sao? |
| **TH4** | PostgreSQL/JPA, DB riêng theo service, local transaction, khóa chống đặt trùng đồng thời, persistence after restart | Vì sao `room_id` không có foreign key vật lý sang `room_db`? Hai người cùng bấm đặt một phòng thì sao? |
| **TH5** | Auth Service, BCrypt, JWT 15 phút, RBAC, ownership, service token | Khác nhau giữa 401/403? Vì sao Student không giả requesterId? Vì sao service không forward token người dùng? |
| **TH6** | Consumer Reservation tích hợp Room Provider thành flow xác nhận Reservation xuyên service; contract, sequence diagram, error/timeout tests | Consumer gọi Provider nào? Dữ liệu nào được trust? Khi Provider 404/409/503 thì Reservation có được ghi không? |
| **Campus Operations** | Login Portal tách riêng Operations Application; role workspace; Availability read capability; cancellation lifecycle/event; Room Operations UI | Vì sao availability thuộc Reservation Service? UI làm gì và không được làm gì? Vì sao hủy không delete record? |
| **TH7** | Eureka Registry, logical Service ID, discovery/load balancing, hai Room instance, API Gateway | Vì sao Registry không phải Gateway? Consumer nào gọi Provider qua Service ID? Một/all Room instance dừng thì sao? |
| **TH8** | Docker image/Compose, environment/volume, Actuator health, logs, restart/recovery và deployment documentation | Container chạy có đồng nghĩa application/business flow sẵn sàng không? Vì sao container gọi nhau bằng Docker DNS thay vì `localhost`? |

---

## 3. Từ ngữ tối thiểu cho người không học chuyên ngành

| Khái niệm | Cách hiểu đơn giản | Trong dự án này |
|---|---|---|
| **Service** | Một bộ phận độc lập có nhiệm vụ rõ, giao tiếp qua “cửa tiếp nhận” API | Room, Reservation, Auth, Audit |
| **API** | Hợp đồng input/output giữa hai thành phần | `POST /api/v1/reservations`, `GET /api/v2/rooms` |
| **Database owner** | Chỉ một service được đọc/ghi trực tiếp DB của mình | Room → `room_db`; Reservation → `reservation_db`; Auth → `auth_db` |
| **Synchronous** | Bên gọi phải chờ câu trả lời ngay | Reservation gọi Room để kiểm tra phòng trước khi confirm |
| **Asynchronous event** | Bên gửi phát thông báo và không phải chờ bên nhận xử lý | Reservation publish `reservation.confirmed`; Audit consume |
| **JWT** | Thẻ định danh có chữ ký số, hết hạn; API kiểm tra chữ ký trước khi tin | Bearer token sống 900 giây |
| **RBAC** | Role-Based Access Control: quyền dựa trên role | STUDENT / ROOM_MANAGER / ADMIN |
| **Ownership** | Quyền dựa trên việc resource có thuộc người gọi hay không | Student chỉ thấy/tạo Reservation của chính mình |

---

# 4. Kiến trúc tổng thể (System Context / UML Component View)

```mermaid
flowchart LR
    U["👤 Student / Room Manager / Admin"]
    W["🌐 Web UI\nVite :5173\nKhông truy cập DB/MQ"]
    G["🚪 API Gateway :8088\nBrowser entry point"]
    E["🧭 Eureka Registry :8761\nService discovery"]
    A["🔐 AUTH-SERVICE :8083\nBCrypt + JWT issuer"]
    R["🏫 ROOM-SERVICE :8080 / :8084\nRoom API + resource server"]
    RS["🗓️ RESERVATION-SERVICE :8081\nOwnership + orchestration"]
    Q[("🐇 RabbitMQ\n:5672 / UI :15672")]
    AU["🧾 AUDIT-SERVICE :8082\nRabbitMQ consumer"]
    RDB[("room_db\nPostgreSQL :5433")]
    RSDB[("reservation_db\nPostgreSQL :5434")]
    ADB[("auth_db\nPostgreSQL :5435")]

    U -->|"username/password / Bearer JWT"| W
    W -->|"one reachable API URL"| G
    G -->|"lb:// Service ID"| A
    G -->|"lb:// Service ID"| R
    G -->|"lb:// Service ID"| RS

    G -. "register / fetch" .-> E
    A -. "register / fetch" .-> E
    R -. "register / fetch" .-> E
    RS -. "register / fetch" .-> E
    AU -. "register / fetch" .-> E

    A --- ADB
    R --- RDB
    RS --- RSDB

    RS -->|"logical AUTH-SERVICE: client credential"| A
    A -->|"machine JWT\naudience=room-service"| RS
    RS -->|"logical ROOM-SERVICE\nload-balanced REST + machine JWT"| R
    RS -->|"reservation.confirmed"| Q
    Q -->|"consume event"| AU
```

## 4.1 Quy tắc kiến trúc không được phá vỡ

```mermaid
flowchart TB
    subgraph Browser boundary
      UI[Web UI]
    end
    subgraph Service boundary
      AUTH[Auth Service]
      ROOM[Room Service]
      RES[Reservation Service]
      AUDIT[Audit Service]
    end
    subgraph Data boundary
      AUTHDB[(auth_db)]
      ROOMDB[(room_db)]
      RESDB[(reservation_db)]
    end

    AUTH --> AUTHDB
    ROOM --> ROOMDB
    RES --> RESDB
    UI -. "❌ Không query DB" .-> ROOMDB
    RES -. "❌ Không query room_db" .-> ROOMDB
    ROOM -. "❌ Không ghi reservation_db" .-> RESDB
    AUDIT -. "❌ Không nhận browser JWT business flow" .-> UI
```

| Quy tắc | Lý do |
|---|---|
| Reservation chỉ biết `roomId`/`roomCode` như external reference | Room Service vẫn là owner của tồn tại, trạng thái, sức chứa phòng. |
| Không foreign key vật lý `reservation_db → room_db` | Hai DB khác nhau, hai lifecycle khác nhau; cross-service consistency phải qua API/event. |
| Web UI chỉ gọi REST API | Browser không có credential DB/RabbitMQ và không được chứa secret nội bộ. |
| Audit không quyết định Reservation có thành công hay không | Audit là side effect bất đồng bộ; business transaction phải tự nhất quán trong `reservation_db`. |

---

# 5. Trục tích hợp: request đi đâu, input là gì, output là gì?

## 5.1 Ma trận tích hợp

| Từ | Đến | Kiểu | Input | Output/ý nghĩa | Nếu thất bại |
|---|---|---|---|---|---|
| Web UI | API Gateway | HTTP REST | `username`, `password` hoặc Bearer JWT | Một browser entry URL; Gateway route `lb://SERVICE-ID` | gateway/network error |
| API Gateway | Auth / Room / Reservation | HTTP REST forwarding | Public path + existing headers | API contract không đổi; từng service vẫn tự verify JWT/RBAC | downstream `401`/`403`/validation/5xx |
| Reservation | Eureka Registry | Discovery | logical Service ID | danh sách `ROOM-SERVICE`/`AUTH-SERVICE` instance đang UP | không phụ thuộc provider port hard-code |
| Reservation | Auth | HTTP REST + client credential | `clientId`, `clientSecret` | machine JWT có audience `room-service` | controlled server error nếu Auth unavailable/config sai |
| Reservation | Room | HTTP REST + machine JWT | `roomId` | room `id`, `code`, `capacity`, `status` | 404/503 after retry policy |
| Reservation | RabbitMQ | AMQP event | `ReservationConfirmedEvent` | event accepted by broker | Reservation đã commit; event gap là known future-work risk |
| RabbitMQ | Audit | AMQP consume | `reservation.confirmed` event | `AUDIT EVENT RECEIVED` log | audit processing tách khỏi create request |

## 5.2 Luồng login và truy cập API (UML Sequence)

```mermaid
sequenceDiagram
    autonumber
    actor User as Người dùng
    participant UI as Web UI :5173
    participant GW as API Gateway :8088
    participant Auth as Auth Service :8083
    participant DB as auth_db
    participant API as Room / Reservation API

    User->>UI: Nhập username + password
    UI->>GW: POST /api/v1/auth/login
    GW->>Auth: lb://AUTH-SERVICE + same path
    Auth->>DB: Tìm user + BCrypt.matches(password, passwordHash)
    alt Sai password / user inactive / không tồn tại
        Auth-->>GW: 401 INVALID_CREDENTIALS (generic)
        GW-->>UI: 401 INVALID_CREDENTIALS
    else Hợp lệ
        Auth-->>GW: 200 {accessToken, tokenType=Bearer, expiresIn=900}
        GW-->>UI: 200 {accessToken, tokenType=Bearer, expiresIn=900}
        UI->>GW: Request + Authorization: Bearer JWT
        GW->>API: lb:// Service ID + existing headers
        API->>API: Verify signature, issuer, expiry, audience, roles
        alt Token thiếu/sai/hết hạn
            API-->>GW: 401 AUTHENTICATION_REQUIRED
            GW-->>UI: 401 AUTHENTICATION_REQUIRED
        else Token đúng nhưng role không đủ
            API-->>GW: 403 ACCESS_DENIED
            GW-->>UI: 403 ACCESS_DENIED
        else Được phép
            API-->>GW: 200/201 business response
            GW-->>UI: 200/201 business response
        end
    end
```

## 5.3 Luồng tạo Reservation — synchronous + asynchronous (UML Sequence)

```mermaid
sequenceDiagram
    autonumber
    actor Student as Student
    participant UI as Web UI
    participant GW as API Gateway
    participant RES as Reservation Service
    participant AUTH as Auth Service
    participant ROOM as Room Service
    participant RDB as reservation_db
    participant MQ as RabbitMQ
    participant AUDIT as Audit Service

    Student->>UI: Chọn phòng, thời gian, mục đích
    UI->>GW: POST /reservations + user JWT
    GW->>RES: lb://RESERVATION-SERVICE + same headers
    RES->>RES: Verify user JWT + role + ownership
    Note over RES: Với STUDENT, requesterId/name\ntrong body bị thay bằng claims JWT
    RES->>AUTH: POST /service-token (clientId + clientSecret)
    AUTH-->>RES: machine JWT (SERVICE_RESERVATION, audience room-service)
    RES->>ROOM: GET /rooms/{roomId} + machine JWT
    alt Không có phòng / Room unavailable
        ROOM-->>RES: 404 / business error
        RES-->>GW: Controlled 4xx/503 response
        GW-->>UI: Controlled 4xx/503 response
    else Phòng hợp lệ
        ROOM-->>RES: RoomResponse
        RES->>RES: Check time range, capacity, schedule conflict
        RES->>RDB: Local transaction: save CONFIRMED Reservation
        RDB-->>RES: committed Reservation
        RES->>MQ: publish reservation.confirmed
        RES-->>GW: 201 CONFIRMED Reservation
        GW-->>UI: 201 CONFIRMED Reservation
        MQ-->>AUDIT: consume event
        AUDIT->>AUDIT: log AUDIT EVENT RECEIVED
    end
```

> **Điểm thầy có thể hỏi:** Transaction chỉ bảo đảm kiểm tra conflict và ghi vào `reservation_db`. Publish RabbitMQ xảy ra **sau local commit**. Nếu broker chết đúng thời điểm đó, Reservation có thể `CONFIRMED` nhưng Audit event bị thiếu. Transactional outbox là hướng nâng cấp, không giả vờ đã có distributed transaction.

---

# 6. Service contracts và input/output thực tế

## 6.1 Auth Service — `http://localhost:8083`

### Login

```http
POST /api/v1/auth/login
Content-Type: application/json

{
  "username": "student01",
  "password": "DemoPassword123!"
}
```

```json
{
  "accessToken": "<JWT redacted>",
  "tokenType": "Bearer",
  "expiresIn": 900
}
```

### JWT business claims (minh họa)

```json
{
  "iss": "soa-room-reservation-auth",
  "sub": "student01",
  "displayName": "Student One",
  "requesterId": "STUDENT-001",
  "roles": ["STUDENT"],
  "audiences": ["room-service", "reservation-service"],
  "iat": "...",
  "exp": "..."
}
```

> UI chỉ decode payload để hiển thị trạng thái. **UI không phải nơi quyết định quyền.** Room/Reservation tự verify chữ ký và claims ở server.

### Service token (chỉ Reservation Service dùng)

```http
POST /api/v1/auth/service-token
Content-Type: application/json

{
  "clientId": "reservation-service",
  "clientSecret": "<RESERVATION_SERVICE_CLIENT_SECRET>"
}
```

Response là JWT subject `reservation-service`, role `SERVICE_RESERVATION`, audience chỉ `room-service`. Browser không được giữ/hiển thị secret này.

## 6.2 Room Service — `http://localhost:8080`

| Endpoint | Input chính | Role tối thiểu | Output chính |
|---|---|---|---|
| `GET /api/v1/rooms`, `GET /api/v2/rooms` | Bearer JWT; v2 nhận filter/page/sort | Authenticated | list/page Room |
| `GET /api/v1/rooms/{id}` | `id`, Bearer JWT | Authenticated hoặc machine identity đúng audience | Room |
| `POST /api/v1/rooms` | `code`, building, floor, type, capacity, computer counts, status | `ROOM_MANAGER` hoặc `ADMIN` | `201` Room |
| `PUT /api/v1/rooms/{id}` | id + Room body đầy đủ | `ROOM_MANAGER` hoặc `ADMIN` | updated Room |
| `PATCH /api/v1/rooms/{id}` | id + chỉ các trường cần đổi, ví dụ `{"status":"MAINTENANCE"}` | `ROOM_MANAGER` hoặc `ADMIN` | updated Room; quy tắc nghiệp vụ kiểm tra lại trên bản ghi sau merge |
| `DELETE /api/v1/rooms/{id}` | id | `ROOM_MANAGER` hoặc `ADMIN` | `204` |

```json
{
  "code": "A301",
  "building": "A",
  "floor": 3,
  "type": "LAB",
  "capacity": 45,
  "totalComputers": 45,
  "workingComputers": 42,
  "brokenComputers": 3,
  "status": "AVAILABLE"
}
```

## 6.3 Reservation Service — `http://localhost:8081`

| Endpoint | Input chính | Policy | Output |
|---|---|---|---|
| `POST /api/v1/reservations` | roomId, requester fields, purpose, start/end, attendeeCount | `STUDENT` cho chính mình; `ADMIN` có thể tạo hộ | `201 CONFIRMED` nếu room/schedule hợp lệ |
| `GET /api/v1/reservations` | Bearer JWT | Student chỉ list own; manager/admin list schedule | Reservation list |
| `GET /api/v2/reservations` | optional roomId/requesterId/status/from/to/page/size/sort | Student query bị ép requesterId claim | Reservation page |

```json
{
  "roomId": 1,
  "requesterId": "STUDENT-002",
  "requesterName": "Nguoi gia mao",
  "purpose": "Study group",
  "startTime": "2026-10-27T09:00:00",
  "endTime": "2026-10-27T10:00:00",
  "attendeeCount": 20
}
```

Nếu token là `student01`, Reservation Service chuẩn hóa input trên thành:

```json
{
  "requesterId": "STUDENT-001",
  "requesterName": "Student One"
}
```

Hai trường identity do JWT quyết định. Đây là **ownership enforcement server-side**, không phải mẹo khóa ô input ở UI.

## 6.4 Audit Service — `http://localhost:8082`

Audit hiện có health endpoint `/api/v1/audits/hello` và consumer RabbitMQ. Nó log event nhận được; **chưa phải** một hệ thống audit persistence/search hoàn chỉnh. Nói rõ giới hạn này đáng tin hơn việc quảng cáo quá phạm vi source.

---

# 7. Mô hình dữ liệu (UML Class / Data View)

```mermaid
classDiagram
    class AuthUser {
      +Long id
      +String username
      +String passwordHash
      +String displayName
      +AppRole role
      +String requesterId
      +boolean active
    }
    class Room {
      +Long id
      +String code
      +String building
      +Integer floor
      +RoomType type
      +Integer capacity
      +Integer totalComputers
      +Integer workingComputers
      +Integer brokenComputers
      +RoomStatus status
    }
    class Reservation {
      +Long id
      +Long roomId
      +String roomCode
      +String requesterId
      +String requesterName
      +String purpose
      +LocalDateTime startTime
      +LocalDateTime endTime
      +Integer attendeeCount
      +ReservationStatus status
    }
    class ReservationConfirmedEvent {
      +String eventId
      +String eventType
      +String eventVersion
      +String occurredAt
      +Long reservationId
      +Long roomId
      +String roomCode
      +String requesterId
      +String reservationStatus
    }

    Reservation ..> Room : REST lookup by roomId\n(no cross-DB FK)
    ReservationConfirmedEvent --> Reservation : created after confirmation
```

| Database | Bảng/chức năng trọng tâm | Được truy cập trực tiếp bởi |
|---|---|---|
| `auth_db` | `auth_users`: username, BCrypt password hash, role, requesterId, active | Auth Service |
| `room_db` | `rooms`: code, location, type, capacity, computer counts, status | Room Service |
| `reservation_db` | `reservations`: external `room_id`, snapshot `room_code`, requester, slot, status | Reservation Service |

---

# 8. Authentication, authorization và ownership

## 8.1 Local demo accounts

> Chỉ dùng local/demo; password plain text không được lưu DB. Auth Service seed BCrypt hash khi account chưa tồn tại.

| Username | Password local | Role | requesterId |
|---|---|---|---|
| `student01` | `DemoPassword123!` | `STUDENT` | `STUDENT-001` |
| `student02` | `DemoPassword123!` | `STUDENT` | `STUDENT-002` |
| `roommanager01` | `DemoPassword123!` | `ROOM_MANAGER` | — |
| `admin01` | `DemoPassword123!` | `ADMIN` | — |

## 8.2 Role/permission matrix

| Hành động | STUDENT | ROOM_MANAGER | ADMIN | SERVICE_RESERVATION |
|---|:---:|:---:|:---:|:---:|
| Login | Public | Public | Public | Không dùng user login |
| GET Room v1/v2 | ✅ JWT | ✅ JWT | ✅ JWT | ✅ chỉ lookup nội bộ |
| POST/PUT/DELETE Room | ❌ | ✅ | ✅ | ❌ |
| POST Reservation | ✅ nhưng chỉ chính mình | ❌ | ✅ tạo hộ | ❌ |
| GET Reservation v1/v2 | ✅ chỉ own | ✅ lịch tổng | ✅ lịch tổng | ❌ |
| Reservation → Room internal call | ❌ | ❌ | ❌ | ✅ machine JWT riêng |

## 8.3 HTTP semantics phải nói đúng

| Status | Ý nghĩa trong dự án | Ví dụ |
|---|---|---|
| `401 AUTHENTICATION_REQUIRED` | Identity chưa được xác thực: thiếu/malformed/expired/signature/issuer/audience sai | `GET /api/v1/rooms` không gửi Bearer token |
| `403 ACCESS_DENIED` | Token hợp lệ nhưng principal không có role/quyền phù hợp | Student `POST /api/v1/rooms` |
| `400 VALIDATION_ERROR` | Body/query sai định dạng hoặc business input cơ bản sai | endTime không sau startTime |
| `404 ROOM_NOT_FOUND` | Room không tồn tại | Reservation roomId không hợp lệ |
| `409` | Conflict nghiệp vụ | Slot Reservation overlap cùng room |
| `503 ROOM_SERVICE_UNAVAILABLE` | Downstream Room unavailable sau retry/fallback | Room Service không reach được |

---

# 9. Quyết định thiết kế quan trọng và anti-pattern đã tránh

| Không làm | Vì sao sai/rủi ro | Cách source hiện tại làm |
|---|---|---|
| Web UI tự quyết “Student không được tạo Room” | Người dùng có thể gọi API trực tiếp, sửa JS hoặc Postman | Spring Security ở Room Service trả 403 server-side |
| Tin `requesterId` trong JSON body | Student A có thể gửi ID của Student B | ReservationAccessPolicy lấy requesterId/displayName từ JWT |
| Reservation query trực tiếp `room_db` | Coupling DB, phá ownership, khó deploy/scale riêng | REST Room lookup qua contract |
| Reservation forward user JWT sang Room | Downstream nhận end-user privilege/audience không cần thiết | Reservation xin machine token `SERVICE_RESERVATION` audience `room-service` |
| Chỉ nhìn HTTP 200 rồi kết luận security đúng | Có thể 200 nhưng lộ data người khác | Test 401, 403, spoof body, spoof query, Student 02 isolation |
| Dùng `docker compose down -v` để “sửa mọi lỗi” | Xóa toàn bộ local data/evidence persistence | `docker compose ps`, logs, `stop`/`up -d` trước |
| Commit `.env`/JWT/token | Lộ secret, không còn secret management | `.env` ignored; chỉ commit `.env.example` placeholder |

---

# 10. Cấu trúc source: nhìn code theo trách nhiệm, không nhìn theo số file

```text
soa-room-reservation/
├── auth-service/                         # Identity owner
│   ├── auth/                              # User entity, BCrypt login, demo seeds
│   ├── security/JwtTokenService.java      # Issue user/service JWT
│   └── config/SecurityConfig.java
├── room-service/                          # Room owner
│   ├── room/                              # REST contract + Room business rules
│   ├── persistence/                       # JPA RoomEntity/Repository/Mapper
│   └── security/                          # JWT verify/filter/RBAC/error writer
├── reservation-service/                   # Reservation owner/orchestrator
│   ├── reservation/                       # Conflict/capacity/time business rules + JPA
│   ├── client/                            # RoomClient + ServiceTokenClient
│   ├── security/                          # JWT verify + ownership policy
│   └── messaging/                         # RabbitMQ event publisher/topology
├── audit-service/                         # RabbitMQ consumer / audit log
├── web-ui/                                # Vite UI, login/session/Bearer requests
├── security-design/                       # Requirement, role matrix, completed runtime evidence
├── postman/TH5_Security.postman_collection.json
├── postman/TH5_Security_Extended_Evidence.postman_collection.json
├── docs/                                  # Design + operation guides
├── docker-compose.yml                     # RabbitMQ + 3 isolated PostgreSQL DBs
└── scripts/Import-LocalEnv.ps1            # Load .env into one PowerShell process
```

---

# 11. TH8 — Triển khai và vận hành bằng một lệnh

> TH8 biến source TH1–TH7 thành một deployment lặp lại được. `docker-compose.yml` nay chứa **toàn bộ** local topology: Web UI, API Gateway, Eureka, Auth, hai Room instance, Reservation, Audit, RabbitMQ và ba PostgreSQL database. Các database dùng named volume; mỗi Spring Boot service có Actuator health check; container giao tiếp bằng Docker DNS/service name, không dùng `localhost` để gọi container khác.

## 11.1 Khởi động

```powershell
Copy-Item .env.example .env
# thay JWT_SECRET và RESERVATION_SERVICE_CLIENT_SECRET trong .env
.\Start-Project.cmd
```

Launcher chỉ in `PROJECT READY` sau khi Actuator và Eureka đạt trạng thái yêu cầu. Lệnh Compose thuần tương đương:

```powershell
docker compose up -d --build
```

| Thành phần | URL local mặc định |
|---|---|
| Web UI | http://localhost:5173 |
| API Gateway health | http://localhost:8088/actuator/health |
| Eureka Dashboard | http://localhost:8761 |
| RabbitMQ Management | http://localhost:15672 |

## 11.2 Dừng và vận hành

```powershell
.\Stop-Project.cmd
docker compose ps
docker compose logs -f reservation-service
```

Không dùng `docker compose down -v` khi kiểm tra data persistence. Tài liệu TH8 đầy đủ nằm tại:

- [`docs/deployment/deployment-design.md`](docs/deployment/deployment-design.md) — deployment architecture, dependency và ownership.
- [`docs/operation/operation-guide.md`](docs/operation/operation-guide.md) — runbook khởi động/dừng/log/restart.
- [`docs/operation/failure-analysis.md`](docs/operation/failure-analysis.md) — sự cố thường gặp, nguyên nhân, cách xử lý.
- [`docs/test/deployment-test-cases.md`](docs/test/deployment-test-cases.md) — 8 tình huống evidence TH8 (DEP01–DEP07, CONC01).
- [`docs/architecture/microservices-design.md`](docs/architecture/microservices-design.md) — Bài kiểm tra 2, câu 2.1: sơ đồ tích hợp/triển khai, bảng mô tả dịch vụ, quy trình nghiệp vụ.
- [`docs/testing/operation-test.md`](docs/testing/operation-test.md) — Bài kiểm tra 2, câu 2.5: Actuator, log, test case vận hành, phân tích sự cố.

Chạy tự động các case phục hồi và đặt trùng đồng thời (script tự stop/start, không bao giờ `-v`):

```powershell
.\tests\deployment\scripts\Invoke-TH8ReadinessEvidence.ps1
.\tests\deployment\scripts\Invoke-TH8RecoveryEvidence.ps1
```

Consumer so sánh TH2 (Node.js + Express) là profile tùy chọn, không thuộc stack 12 container mặc định:

```powershell
docker compose --profile th2-compare up -d --build room-lookup-express
```


---

# 12. Security evidence và runtime validation

## 12.1 Runtime đã xác nhận trên Windows

| Evidence | Kết quả |
|---|---|
| Auth `clean test` + PostgreSQL runtime + demo account seed | Pass |
| Room `clean test` + runtime :8080 | Pass |
| Room no token | `401 AUTHENTICATION_REQUIRED` JSON |
| Student JWT GET Room | `200` với danh sách Room |
| Student JWT POST Room | `403 ACCESS_DENIED` JSON |
| Reservation `clean test` + runtime :8081 | Pass |
| Web UI login/protected data load sau CORS Authorization fix | Pass |
| Git commit/push TH5 branch | Pass (`3966014`) |

## 12.2 Runtime evidence đã hoàn thành và regression còn dùng

Runtime TH5 đã được chạy thành công trên môi trường local: login đúng/sai, no-token 401, Student Room read 200, Student Room mutation 403, Manager Room create 201, spoof/foreign ownership, Student02 isolation, machine token Room lookup và Audit receipt. Chi tiết kết quả nằm trong [`security-design/test-results.md`](security-design/test-results.md).

Hai collection được giữ với mục đích khác nhau:

1. [`postman/TH5_Security.postman_collection.json`](postman/TH5_Security.postman_collection.json): collection gốc 01–09 của KT1, giữ nguyên để tái hiện demo ban đầu.
2. [`postman/TH5_Security_Extended_Evidence.postman_collection.json`](postman/TH5_Security_Extended_Evidence.postman_collection.json): regression TH5 mở rộng, có Manager create Room 201, Reservation time động và Student02 isolation.

Chạy từng request để giải thích status/body trước; Runner chỉ dùng để kiểm tra lặp lại. Audit terminal là evidence cho `reservation.confirmed` sau Reservation 201. Không lưu full JWT, secret hoặc password hash trong report/video.

### CORS preflight proof khi Web UI báo `NETWORK_ERROR`

```powershell
curl.exe -i -X OPTIONS "http://localhost:8080/api/v2/rooms" `
  -H "Origin: http://localhost:5173" `
  -H "Access-Control-Request-Method: GET" `
  -H "Access-Control-Request-Headers: authorization"
```

Response phải cho phép origin `http://localhost:5173` và header `Authorization`.

---

# 13. UML State View: Reservation lifecycle và giới hạn hiện tại

```mermaid
stateDiagram-v2
    [*] --> InputReceived
    InputReceived --> Rejected: validation / role / ownership failed
    InputReceived --> CheckingRoom: user JWT accepted
    CheckingRoom --> Rejected: Room missing/unavailable/capacity invalid
    CheckingRoom --> CheckingConflict: machine JWT + Room lookup accepted
    CheckingConflict --> Rejected: slot overlaps existing CONFIRMED record
    CheckingConflict --> CONFIRMED: local reservation_db transaction commits
    CONFIRMED --> EventPublished: best-effort publish reservation.confirmed
    EventPublished --> [*]
    Rejected --> [*]
```

`CANCELLED` và `REJECTED` tồn tại trong domain enum cho lifecycle mở rộng; **source hiện tại không expose REST cancellation/rejection workflow hoàn chỉnh**. Đây là giới hạn cần nói rõ, không được trình bày như tính năng đã hoàn tất.

---

# 14. Hướng phát triển thật sự (không “vẽ cho có”)

| Hiện tại đã có | Chưa có / cần làm nếu lên production | Lý do |
|---|---|---|
| HMAC JWT shared secret local | OAuth2/OIDC, asymmetric keys/JWKS, key rotation | Không để mọi resource service cầm shared signing secret dài hạn |
| Client credential local | Identity Provider + managed client credentials + mTLS/TLS | Quản lý secret, revoke/rotate machine identity đúng chuẩn |
| Advisory lock theo `roomId` chống đặt trùng | Exclusion constraint `tsrange` + `btree_gist` ở mức schema | Ràng buộc ngay trong DB, không phụ thuộc mọi code path đều gọi lock |
| RabbitMQ event sau commit | Transactional outbox + idempotent consumer + persistent audit store | Giảm event gap khi DB commit nhưng broker unavailable |
| CORS localhost origin | HTTPS, allowlist production origin, CSP, security headers review | Browser production khác local dev |
| BCrypt demo accounts | Account lifecycle, reset password, MFA/rate limit/lockout policy | Security vận hành thực tế |
| Audit log consumer | Persist/search/export audit trail | Accountability, compliance, diagnosis |

---

# 15. Kịch bản thuyết trình 8–10 phút

| Người trình bày | Trọng tâm | Thời lượng gợi ý |
|---|---|---:|
| **Bảo** (leader) | Vấn đề, service-oriented architecture, boundaries, kết luận/roadmap | 40% |
| **Trà** | Room Service, `room_db`, API/query/persistence | 20% |
| **Nam** | Reservation orchestration, REST Room lookup, RabbitMQ/Audit, failure behavior | 20% |
| **Toàn** | Auth/JWT/RBAC/ownership, Web UI và security evidence | 20% |

Trình tự nói hiệu quả:

1. Bắt đầu bằng **business problem**, không bắt đầu bằng source code.
2. Chỉ vào sơ đồ context: mỗi service có trách nhiệm/DB riêng.
3. Đi theo một request tạo Reservation từ UI đến Audit log.
4. Chỉ ra rủi ro security: giả requesterId, gọi Room không token, Student sửa Room.
5. Demo 401/403/ownership thay vì chỉ show “HTTP 200”.
6. Thừa nhận rõ future work/outbox/OIDC thay vì nói hệ thống “hoàn hảo”.

---

# 16. Checklist cuối trước review/merge

```powershell
Set-Location D:\soa-room-reservation
git status -sb
git diff --check
git log -1 --oneline
git remote -v
```

- [ ] Đúng branch `feature/th5-auth-security` và commit TH5 mong đợi.
- [ ] `.env`, full JWT, service secret không xuất hiện trong `git status`.
- [ ] Docker services healthy.
- [ ] Auth, Room, Reservation, Audit, Web UI khởi động đúng port.
- [x] Runtime evidence 401, 403, Student ownership, Manager/Admin behavior và Audit event đã được xác nhận; xem `security-design/test-results.md`.
- [ ] Mỗi thành viên giải thích được một flow và một failure behavior thuộc phần mình phụ trách.
- [ ] Không merge vào `main` trước khi review evidence/PR.

---

## TH6 — Consumer/Provider integration

TH6 dùng lại nghiệp vụ có thật thay vì dựng service minh họa không liên quan: `Reservation Service` là Consumer, `Room Service` là Provider. Consumer dùng machine JWT để lookup Room, xử lý Room missing/unavailable, kiểm conflict rồi mới commit `reservation_db`; Audit là consumer bất đồng bộ sau commit.

- [`integration/integration-design.md`](integration/integration-design.md) — phạm vi, Consumer/Provider, error/retry/consistency.
- [`integration/api-contract.md`](integration/api-contract.md) — REST contract và HTTP error semantics.
- [`integration/sequence-diagram/reservation-room-confirmation.png`](integration/sequence-diagram/reservation-room-confirmation.png) — sequence diagram.
- [`integration/postman/reservation-room-integration-tests.json`](integration/postman/reservation-room-integration-tests.json) — TH6 integration tests.
- [`integration/test-results.md`](integration/test-results.md) — test procedure and result-recording rule.

## Campus Operations Platform — sau TH6

Nâng cấp này không thêm một "microservice cho đủ số lượng". Nó đưa capability đã có thành một workflow vận hành thực tế và bổ sung hai capability còn thiếu:

- **Two-surface UI:** `/` là Login Portal; `/app.html` là Operations Application. Login không còn chỉ là section bị ẩn trong cùng một HTML.
- **Role workspace:** Student booking/history; Room Manager/ADMIN Room Operations theo đúng API/role của Room Service.
- **Availability API:** `Reservation Service` ghép Room Provider metadata với conflict trong `reservation_db`, trả status privacy-safe thay vì để browser đoán lịch trống.
- **Cancellation lifecycle:** `CONFIRMED → CANCELLED`, server ownership check, giữ audit history và publish `reservation.cancelled` event.

- [`docs/campus-operations-platform.md`](docs/campus-operations-platform.md) — capability boundary, API, lifecycle và roadmap event-driven tiếp theo.
- [`web-ui/README.md`](web-ui/README.md) — hai UI pages, role workspace, smoke test và local runbook.

## Tài liệu liên quan

- [`docs/th5-security-design.md`](docs/th5-security-design.md) — trust boundary, JWT contract, role matrix.
- [`docs/th5-security-test.md`](docs/th5-security-test.md) — checklist security evidence.
- [`docs/th5-operation-guide.md`](docs/th5-operation-guide.md) — Windows operation guide TH5.
- [`security-design/`](security-design/) — requirements, API security, test-result template.
- [`postman/TH5_Security.postman_collection.json`](postman/TH5_Security.postman_collection.json) — collection gốc KT1 01–09.
- [`postman/TH5_Security_Extended_Evidence.postman_collection.json`](postman/TH5_Security_Extended_Evidence.postman_collection.json) — regression collection mở rộng.

> **Thông điệp chính:** Code chỉ là cách hiện thực. Giá trị hệ thống nằm ở các hợp đồng rõ ràng: service nào owner dữ liệu nào, input nào được tin hay không được tin, ai có quyền gì, message nào được gửi khi nào và hệ thống phản ứng ra sao khi một dependency thất bại.


---

## TH7 — Service Registry và Service Discovery

TH7 bổ sung `service-registry` (Eureka :8761) và `api-gateway` (:8088). `AUTH-SERVICE`, `ROOM-SERVICE`, `RESERVATION-SERVICE`, `AUDIT-SERVICE` và Gateway tự đăng ký vào Eureka. Reservation Service dùng logical Service ID `ROOM-SERVICE`/`AUTH-SERVICE` với Spring Cloud LoadBalancer thay vì phụ thuộc hard-coded provider port. Hai Room instance (`room-1`, `room-2`) chia sẻ `room_db` để minh chứng scale-out đúng với stateful business service.

Browser gọi Gateway qua một URL; Gateway route bằng `lb://SERVICE-ID`, còn từng downstream service vẫn giữ kiểm tra JWT/RBAC/ownership. Xem [thiết kế TH7](docs/th7-service-registry.md) và [runbook TH7](docs/th7-runbook.md).


---

## TH8 — Deployment and Operations

TH8 hợp nhất hạ tầng và application topology vào `docker-compose.yml`, container hóa cả Web UI và mọi Spring Boot component, thêm application-level Docker health checks dựa trên `/actuator/health`, `restart: unless-stopped`, log rotation, Docker bridge network và deployment/operation/failure/test documentation. Chi tiết xem [`docs/deployment/deployment-design.md`](docs/deployment/deployment-design.md).


---

## TH9-10 — Kiểm thử, giám sát dịch vụ và quản lý giao tiếp

TH9-10 không thêm service mới mà chứng minh hệ thống kiểm thử được, quan sát được và vận hành được khi dịch vụ phụ thuộc gặp sự cố:

- **Kiểm thử:** 37 test case theo mẫu của bài thực hành (API, Business, Integration, Negative, Failure, Recovery), Postman Collection 48 request và script tự động sinh Test Execution Report.
- **Giám sát:** Liveness và readiness tách riêng, `metrics` chỉ cho ADMIN, mỗi request có một Correlation ID (`X-Correlation-Id`) đi qua Reservation, Room, Auth và Audit, log có thời gian xử lý.
- **Quản lý giao tiếp:** Phân tích timeout, retry, fallback, request lặp, error mapping và Circuit Breaker; kiểm thử Provider dừng và Provider phản hồi chậm.
- **Cải tiến:** Từ chối đăng ký cho thời gian đã qua, Correlation ID, cấu hình liveness và readiness.

Bắt đầu từ [`docs/testing/th9-10/README.md`](docs/testing/th9-10/README.md). Chạy toàn bộ kiểm thử:

```powershell
docker compose up -d --build
.\tests\th9-10\Invoke-TH910Evidence.ps1
```
