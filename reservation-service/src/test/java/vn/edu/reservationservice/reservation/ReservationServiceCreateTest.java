package vn.edu.reservationservice.reservation;

import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.extension.ExtendWith;
import org.mockito.InjectMocks;
import org.mockito.Mock;
import org.mockito.junit.jupiter.MockitoExtension;
import vn.edu.reservationservice.client.RoomClient;
import vn.edu.reservationservice.client.RoomNotFoundException;
import vn.edu.reservationservice.client.RoomResponse;
import vn.edu.reservationservice.client.RoomServiceUnavailableException;
import vn.edu.reservationservice.messaging.ReservationEventPublisher;
import vn.edu.reservationservice.reservation.persistence.ReservationPersistenceService;
import vn.edu.reservationservice.reservation.persistence.ReservationRepository;
import vn.edu.reservationservice.security.ReservationAccessPolicy;

import java.time.LocalDateTime;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertSame;
import static org.junit.jupiter.api.Assertions.assertThrows;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.never;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.verifyNoInteractions;
import static org.mockito.Mockito.when;

/**
 * TH2/TH4/TH6 business rules of the Consumer flow, isolated from HTTP,
 * PostgreSQL and RabbitMQ: nothing is written or published unless the Room
 * Provider confirmed the room and the local checks passed.
 */
@ExtendWith(MockitoExtension.class)
class ReservationServiceCreateTest {

    // Relative to "now": since TH9-10 a start time in the past is rejected,
    // so a fixed calendar date would make these tests fail once it has passed.
    private static final LocalDateTime START = LocalDateTime.now()
            .plusDays(30).withHour(9).withMinute(0).withSecond(0).withNano(0);
    private static final LocalDateTime END = START.plusHours(2);

    @Mock
    private RoomClient roomClient;
    @Mock
    private ReservationEventPublisher reservationEventPublisher;
    @Mock
    private ReservationRepository reservationRepository;
    @Mock
    private ReservationPersistenceService reservationPersistenceService;
    @Mock
    private ReservationAccessPolicy reservationAccessPolicy;

    @InjectMocks
    private ReservationService reservationService;

    @BeforeEach
    void ownershipPolicyKeepsRequest() {
        when(reservationAccessPolicy.enforceCreateOwnership(any()))
                .thenAnswer(call -> call.getArgument(0));
    }

    private ReservationRequest request(int attendees, LocalDateTime start, LocalDateTime end) {
        return new ReservationRequest(1L, "STUDENT-001", "Student One", "Ôn tập", start, end, attendees);
    }

    @Test
    void validRequest_isPersistedThenPublished() {
        RoomResponse room = new RoomResponse(1L, "A301", 45, "AVAILABLE");
        Reservation saved = mock(Reservation.class);
        ReservationRequest request = request(30, START, END);
        when(roomClient.getRoomById(1L)).thenReturn(room);
        when(reservationPersistenceService.createConfirmedReservation(request, room)).thenReturn(saved);

        assertSame(saved, reservationService.createReservation(request));
        verify(reservationEventPublisher).publishReservationConfirmed(saved);
    }

    @Test
    void endBeforeStart_isRejectedBeforeCallingRoomService() {
        assertThrows(InvalidReservationTimeException.class,
                () -> reservationService.createReservation(request(10, END, START)));
        verifyNoInteractions(roomClient, reservationPersistenceService, reservationEventPublisher);
    }

    @Test
    void startInThePast_isRejectedBeforeCallingRoomService() {
        LocalDateTime yesterday = LocalDateTime.now().minusDays(1);

        InvalidReservationTimeException exception = assertThrows(
                InvalidReservationTimeException.class,
                () -> reservationService.createReservation(
                        request(10, yesterday, yesterday.plusHours(1))));

        assertEquals("Thời gian bắt đầu phải ở tương lai", exception.getMessage());
        verifyNoInteractions(roomClient, reservationPersistenceService, reservationEventPublisher);
    }

    @Test
    void roomNotAvailable_isRejectedAndNothingIsWritten() {
        when(roomClient.getRoomById(1L)).thenReturn(new RoomResponse(1L, "A301", 45, "MAINTENANCE"));

        assertThrows(RoomUnavailableException.class,
                () -> reservationService.createReservation(request(10, START, END)));
        verifyNoInteractions(reservationPersistenceService, reservationEventPublisher);
    }

    @Test
    void attendeesAboveCapacity_isRejectedAndNothingIsWritten() {
        when(roomClient.getRoomById(1L)).thenReturn(new RoomResponse(1L, "A301", 45, "AVAILABLE"));

        assertThrows(RoomUnavailableException.class,
                () -> reservationService.createReservation(request(46, START, END)));
        verifyNoInteractions(reservationPersistenceService, reservationEventPublisher);
    }

    @Test
    void roomProviderNotFound_propagatesAndNothingIsWritten() {
        when(roomClient.getRoomById(1L)).thenThrow(new RoomNotFoundException(1L));

        assertThrows(RoomNotFoundException.class,
                () -> reservationService.createReservation(request(10, START, END)));
        verifyNoInteractions(reservationPersistenceService, reservationEventPublisher);
    }

    @Test
    void roomProviderDown_propagates503AndNothingIsWritten() {
        when(roomClient.getRoomById(1L))
                .thenThrow(new RoomServiceUnavailableException(1L, new RuntimeException("connection refused")));

        assertThrows(RoomServiceUnavailableException.class,
                () -> reservationService.createReservation(request(10, START, END)));
        verifyNoInteractions(reservationPersistenceService, reservationEventPublisher);
    }

    @Test
    void scheduleConflict_isNotPublished() {
        RoomResponse room = new RoomResponse(1L, "A301", 45, "AVAILABLE");
        ReservationRequest request = request(10, START, END);
        when(roomClient.getRoomById(1L)).thenReturn(room);
        when(reservationPersistenceService.createConfirmedReservation(request, room))
                .thenThrow(new RoomScheduleConflictException(1L));

        assertThrows(RoomScheduleConflictException.class,
                () -> reservationService.createReservation(request));
        verify(reservationEventPublisher, never()).publishReservationConfirmed(any());
    }
}
