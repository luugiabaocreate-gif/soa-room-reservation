# TH8 recovery evidence - run 20261129-215508

| Mã | Thời gian | Kết quả thực tế | PASS/FAIL | Evidence |
|---|---|---|---|---|
| DEP04 | 2026-11-29 21:57:48 | room-1 served 10 consecutive probes while room-2 was stopped; room-2 rejoined=True; non-200 during Eureka transition=0 | PASS | [th8-dep04-20261129-215508.json](th8-dep04-20261129-215508.json) |
| DEP05 | 2026-11-29 21:59:30 | probe HTTP 503 ROOM_SERVICE_UNAVAILABLE, POST reservation HTTP 503 ROOM_SERVICE_UNAVAILABLE; reservations 3 -> 3; business recovered after 35 s | PASS | [th8-dep05-20261129-215508.json](th8-dep05-20261129-215508.json) |
| DEP06 | 2026-11-29 22:00:12 | created reservation id=5 (HTTP 201); found after restart of reservation-db + reservation-service=True | PASS | [th8-dep06-20261129-215508.json](th8-dep06-20261129-215508.json) |
| DEP07 | 2026-11-29 22:02:55 | all 12 services healthy after down/up=True; DEP06 reservation id=5 still present=True | PASS | [th8-dep07-20261129-215508.json](th8-dep07-20261129-215508.json) |
| CONC01 | 2026-11-29 22:03:02 | 10 parallel POST same room/slot -> 1 x 201, 9 x 409 | PASS | [th8-conc01-20261129-215508.json](th8-conc01-20261129-215508.json) |

