package vn.edu.reservationservice.client;

import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.beans.factory.annotation.Qualifier;
import org.springframework.retry.annotation.Backoff;
import org.springframework.retry.annotation.Recover;
import org.springframework.retry.annotation.Retryable;
import org.springframework.stereotype.Service;
import org.springframework.web.client.HttpClientErrorException;
import org.springframework.web.client.HttpServerErrorException;
import org.springframework.web.client.ResourceAccessException;
import org.springframework.web.client.RestClient;
import org.springframework.web.client.RestClientException;

@Service
public class RoomClient {

    private static final Logger LOGGER = LoggerFactory.getLogger(RoomClient.class);

    private final RestClient roomRestClient;
    private final ServiceTokenClient serviceTokenClient;

    public RoomClient(
            @Qualifier("roomRestClient") RestClient roomRestClient,
            ServiceTokenClient serviceTokenClient
    ) {
        this.roomRestClient = roomRestClient;
        this.serviceTokenClient = serviceTokenClient;
    }

    @Retryable(
            retryFor = {
                    ResourceAccessException.class,
                    HttpServerErrorException.class
            },
            maxAttemptsExpression = "${room.service.retry.max-attempts}",
            backoff = @Backoff(
                    delayExpression = "${room.service.retry.backoff-delay-ms}"
            )
    )
    public RoomResponse getRoomById(Long roomId) {
        LOGGER.info("Calling Room Service to verify roomId={}", roomId);

        try {
            return roomRestClient.get()
                    .uri("/api/v1/rooms/{id}", roomId)
                    // Use a machine token issued to reservation-service; never forward the user's JWT.
                    .header("Authorization", "Bearer " + serviceTokenClient.roomServiceToken())
                    .retrieve()
                    .body(RoomResponse.class);
        } catch (HttpClientErrorException.NotFound exception) {
            throw new RoomNotFoundException(roomId);
        } catch (IllegalStateException | IllegalArgumentException exception) {
            throw new RoomServiceUnavailableException(roomId, exception);
        }
    }

    /**
     * Provider lookup used by Reservation Service's availability read model.
     * The user JWT is never forwarded; this remains a machine-to-machine call.
     */
    @Retryable(
            retryFor = {
                    ResourceAccessException.class,
                    HttpServerErrorException.class
            },
            maxAttemptsExpression = "${room.service.retry.max-attempts}",
            backoff = @Backoff(
                    delayExpression = "${room.service.retry.backoff-delay-ms}"
            )
    )
    public RoomDirectoryPage findAvailableRooms(String roomType, Integer minimumCapacity) {
        LOGGER.info(
                "Calling Room Service directory for availability: type={}, minCapacity={}",
                roomType,
                minimumCapacity
        );

        try {
            return roomRestClient.get()
                    .uri(uriBuilder -> {
                        var builder = uriBuilder
                                .path("/api/v2/rooms")
                                .queryParam("status", "AVAILABLE")
                                .queryParam("minCapacity", minimumCapacity)
                                .queryParam("page", 0)
                                .queryParam("size", 50)
                                .queryParam("sort", "code,asc");
                        if (roomType != null) {
                            builder.queryParam("type", roomType);
                        }
                        return builder.build();
                    })
                    .header("Authorization", "Bearer " + serviceTokenClient.roomServiceToken())
                    .retrieve()
                    .body(RoomDirectoryPage.class);
        } catch (IllegalStateException | IllegalArgumentException exception) {
            throw new RoomServiceUnavailableException("lấy danh mục phòng phù hợp", exception);
        }
    }

    /**
     * Evidence endpoint for TH7. This request follows exactly the same
     * discovery-enabled Room client as the business calls above, but returns
     * only the provider instance identity so load distribution is observable.
     */
    public RoomProviderInstance discoverServingRoomInstance() {
        try {
            return roomRestClient.get()
                    .uri("/api/v1/rooms/provider-info")
                    .header("Authorization", "Bearer " + serviceTokenClient.roomServiceToken())
                    .retrieve()
                    .body(RoomProviderInstance.class);
        } catch (ResourceAccessException | HttpServerErrorException exception) {
            // TH8 DEP05: all Room instances stopped (or stale Eureka entry) must
            // become a controlled 503/504, never an unhandled exception.
            throw new RoomServiceUnavailableException("khám phá một Room Service instance", exception);
        } catch (IllegalStateException | IllegalArgumentException exception) {
            throw new RoomServiceUnavailableException("khám phá một Room Service instance", exception);
        }
    }

    @Recover
    public RoomResponse recoverFromRoomServiceFailure(
            RestClientException exception,
            Long roomId
    ) {
        LOGGER.error(
                "Room Service remains unavailable after all retry attempts. roomId={}",
                roomId,
                exception
        );

        throw new RoomServiceUnavailableException(roomId, exception);
    }

    @Recover
    public RoomDirectoryPage recoverFromRoomDirectoryFailure(
            RestClientException exception,
            String roomType,
            Integer minimumCapacity
    ) {
        LOGGER.error(
                "Room Service directory remains unavailable after all retry attempts. type={}, minCapacity={}",
                roomType,
                minimumCapacity,
                exception
        );

        throw new RoomServiceUnavailableException("lấy danh mục phòng phù hợp", exception);
    }
}