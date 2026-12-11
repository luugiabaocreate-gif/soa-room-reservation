package vn.edu.reservationservice.messaging;

import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.slf4j.MDC;
import org.springframework.amqp.AmqpException;
import org.springframework.amqp.rabbit.core.RabbitTemplate;
import org.springframework.stereotype.Service;
import vn.edu.reservationservice.reservation.Reservation;

@Service
public class ReservationEventPublisher {

    private static final Logger LOGGER = LoggerFactory.getLogger(ReservationEventPublisher.class);
    private static final String CORRELATION_ID_HEADER = "X-Correlation-Id";
    private static final String CORRELATION_ID_MDC_KEY = "correlationId";

    private final RabbitTemplate rabbitTemplate;

    public ReservationEventPublisher(RabbitTemplate rabbitTemplate) {
        this.rabbitTemplate = rabbitTemplate;
    }

    public void publishReservationConfirmed(Reservation reservation) {
        ReservationConfirmedEvent event = ReservationConfirmedEvent.from(reservation);
        publish(
                RabbitMqTopologyConfig.RESERVATION_CONFIRMED_ROUTING_KEY,
                event,
                reservation,
                "confirmed"
        );
    }

    public void publishReservationCancelled(Reservation reservation) {
        ReservationCancelledEvent event = ReservationCancelledEvent.from(reservation);
        publish(
                RabbitMqTopologyConfig.RESERVATION_CANCELLED_ROUTING_KEY,
                event,
                reservation,
                "cancelled"
        );
    }

    private void publish(
            String routingKey,
            Object event,
            Reservation reservation,
            String lifecycleAction
    ) {
        // TH9-10: the asynchronous consumer (Audit Service) logs with the same
        // Correlation ID as the HTTP request that produced this event.
        String correlationId = MDC.get(CORRELATION_ID_MDC_KEY);

        try {
            rabbitTemplate.convertAndSend(
                    RabbitMqTopologyConfig.RESERVATION_EVENTS_EXCHANGE,
                    routingKey,
                    event,
                    message -> {
                        if (correlationId != null && !correlationId.isBlank()) {
                            message.getMessageProperties()
                                    .setHeader(CORRELATION_ID_HEADER, correlationId);
                        }
                        return message;
                    }
            );

            LOGGER.info(
                    "Published reservation lifecycle event: action={}, reservationId={}",
                    lifecycleAction,
                    reservation.id()
            );
        } catch (AmqpException exception) {
            LOGGER.error(
                    "Reservation {} was {}, but its event could not be published",
                    reservation.id(),
                    lifecycleAction,
                    exception
            );
        }
    }
}