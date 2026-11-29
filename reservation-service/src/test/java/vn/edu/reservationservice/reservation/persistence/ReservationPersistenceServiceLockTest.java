package vn.edu.reservationservice.reservation.persistence;

import org.junit.jupiter.api.Test;
import org.mockito.InOrder;
import vn.edu.reservationservice.client.RoomResponse;
import vn.edu.reservationservice.reservation.ReservationRequest;
import vn.edu.reservationservice.reservation.ReservationStatus;
import vn.edu.reservationservice.reservation.RoomScheduleConflictException;

import java.time.LocalDateTime;

import static org.junit.jupiter.api.Assertions.assertThrows;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.eq;
import static org.mockito.Mockito.inOrder;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.never;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;

class ReservationPersistenceServiceLockTest {

    private static final LocalDateTime START = LocalDateTime.of(2026, 12, 20, 9, 0);
    private static final LocalDateTime END = LocalDateTime.of(2026, 12, 20, 11, 0);

    private final ReservationRepository repository = mock(ReservationRepository.class);
    private final ReservationPersistenceService service = new ReservationPersistenceService(
            repository,
            new RoomScheduleLock(repository, true)
    );

    private final ReservationRequest request = new ReservationRequest(
            7L, "STUDENT-001", "Student One", "Seminar", START, END, 20
    );
    private final RoomResponse room = new RoomResponse(7L, "B205", 40, "AVAILABLE");

    @Test
    void roomLockIsTakenBeforeTheOverlapCheck() {
        when(repository.existsOverlappingReservation(7L, ReservationStatus.CONFIRMED, START, END))
                .thenReturn(true);

        assertThrows(RoomScheduleConflictException.class,
                () -> service.createConfirmedReservation(request, room));

        InOrder order = inOrder(repository);
        order.verify(repository).acquireRoomScheduleLock(7L);
        order.verify(repository).existsOverlappingReservation(7L, ReservationStatus.CONFIRMED, START, END);
        verify(repository, never()).save(any());
    }

    @Test
    void disabledLock_isNeverCalled() {
        ReservationPersistenceService unlocked = new ReservationPersistenceService(
                repository,
                new RoomScheduleLock(repository, false)
        );
        when(repository.existsOverlappingReservation(eq(7L), any(), any(), any())).thenReturn(true);

        assertThrows(RoomScheduleConflictException.class,
                () -> unlocked.createConfirmedReservation(request, room));
        verify(repository, never()).acquireRoomScheduleLock(any());
    }
}
