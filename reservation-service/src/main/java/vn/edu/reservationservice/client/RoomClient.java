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
        long startedAt = System.nanoTime();

        try {
            RoomResponse room = roomRestClient.get()
                    .uri("/api/v1/rooms/{id}", roomId)
                    // Use a machine token issued to reservation-service; never forward the user's JWT.
                    .header("Authorization", "Bearer " + serviceTokenClient.roomServiceToken())
                    .retrieve()
                    .body(RoomResponse.class);
            LOGGER.info("Room Service answered for roomId={} in {} ms", roomId, elapsedMs(startedAt));
            return room;
        } catch (HttpClientErrorException.NotFound exception) {
            LOGGER.info("Room Service answered 404 for roomId={} in {} ms", roomId, elapsedMs(startedAt));
            throw new RoomNotFoundException(roomId);
        } catch (RestClientException exception) {
            // TH9-10: one line per failed attempt (timeout, refused connection, 5xx)
            // so the cost of every retry is visible. The exception is rethrown
            // unchanged, so the retry policy above still decides what happens next.
            LOGGER.warn(
                    "Room Service call failed for roomId={} after {} ms: {}",
                    roomId, elapsedMs(startedAt), exception.getClass().getSimpleName()
            );
            throw exception;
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

    private static long elapsedMs(long startedAtNanos) {
        return (System.nanoTime() - startedAtNanos) / 1_000_000;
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

    /**
     * Failures that must reach the caller unchanged: a business answer from the
     * Provider ({@link RoomNotFoundException}) or a failure that is already
     * mapped ({@link RoomServiceUnavailableException}).
     *
     * <p>Spring Retry looks for a recovery method for every exception that
     * leaves a {@code @Retryable} method, retryable or not. Without this
     * method it finds none for these types and wraps them in
     * {@code ExhaustedRetryException("Cannot locate recovery method")}; since
     * the TH8 catch-all handler that wrapper became 500 INTERNAL_ERROR instead
     * of 404 ROOM_NOT_FOUND (found by TH9-10 test case TC-INT-02). The method
     * above stays the closer match for every {@code RestClientException}.
     */
    @Recover
    public RoomResponse rethrowNonRetryableRoomFailure(
            RuntimeException exception,
            Long roomId
    ) {
        throw exception;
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

    /** Same rule as {@link #rethrowNonRetryableRoomFailure} for the directory lookup. */
    @Recover
    public RoomDirectoryPage rethrowNonRetryableDirectoryFailure(
            RuntimeException exception,
            String roomType,
            Integer minimumCapacity
    ) {
        throw exception;
    }
}
