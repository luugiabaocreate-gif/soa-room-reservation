package vn.edu.auditservice.messaging;

import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.slf4j.MDC;
import org.springframework.amqp.rabbit.annotation.RabbitListener;
import org.springframework.messaging.handler.annotation.Header;
import org.springframework.messaging.handler.annotation.Payload;
import org.springframework.stereotype.Component;

@Component
public class ReservationAuditConsumer {

    private static final Logger LOGGER = LoggerFactory.getLogger(ReservationAuditConsumer.class);
    private static final String CORRELATION_ID_HEADER = "X-Correlation-Id";
    private static final String CORRELATION_ID_MDC_KEY = "correlationId";

    /**
     * TH9-10: Reservation Service copies the Correlation ID of the originating
     * HTTP request onto the message. Logging with it here links the
     * asynchronous audit record to the synchronous Reservation and Room logs.
     * Events published before this header existed simply have no id.
     */
    @RabbitListener(queues = "reservation.audit.queue")
    public void consumeReservationLifecycleEvent(
            @Payload ReservationConfirmedAuditMessage event,
            @Header(name = CORRELATION_ID_HEADER, required = false) String correlationId
    ) {
        boolean hasCorrelationId = correlationId != null && !correlationId.isBlank();
        if (hasCorrelationId) {
            MDC.put(CORRELATION_ID_MDC_KEY, correlationId);
        }
        try {
            LOGGER.info(
                    "AUDIT EVENT RECEIVED: eventId={}, type={}, reservationId={}, roomCode={}, requesterId={}, status={}",
                    event.eventId(),
                    event.eventType(),
                    event.reservationId(),
                    event.roomCode(),
                    event.requesterId(),
                    event.reservationStatus()
            );
        } finally {
            if (hasCorrelationId) {
                MDC.remove(CORRELATION_ID_MDC_KEY);
            }
        }
    }
}