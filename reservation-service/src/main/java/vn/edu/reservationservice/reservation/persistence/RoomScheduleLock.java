package vn.edu.reservationservice.reservation.persistence;

import org.springframework.beans.factory.annotation.Value;
import org.springframework.stereotype.Component;

/**
 * Serialises "check overlap → insert" per room inside reservation_db.
 *
 * Without it, two concurrent requests for the same room and time slot can
 * both run existsOverlappingReservation() under READ COMMITTED, both see
 * "no conflict" and both insert a CONFIRMED reservation (double booking).
 *
 * pg_advisory_xact_lock(roomId) blocks the second transaction until the
 * first one commits or rolls back; the lock is released automatically at the
 * end of the transaction. Requests for different rooms never wait for each
 * other. Disabled only for the H2 unit-test profile, which has no advisory
 * locks.
 */
@Component
public class RoomScheduleLock {

    private final ReservationRepository reservationRepository;
    private final boolean enabled;

    public RoomScheduleLock(
            ReservationRepository reservationRepository,
            @Value("${reservation.schedule-lock.enabled:true}") boolean enabled
    ) {
        this.reservationRepository = reservationRepository;
        this.enabled = enabled;
    }

    /** Must be called inside an active @Transactional method. */
    public void lockRoom(Long roomId) {
        if (enabled) {
            reservationRepository.acquireRoomScheduleLock(roomId);
        }
    }
}
