package vn.edu.reservationservice.common;

import jakarta.servlet.http.HttpServletRequest;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.http.HttpStatus;
import org.springframework.http.ResponseEntity;
import org.springframework.http.converter.HttpMessageNotReadableException;
import org.springframework.security.access.AccessDeniedException;
import org.springframework.web.ErrorResponse;
import org.springframework.web.bind.MethodArgumentNotValidException;
import org.springframework.web.bind.annotation.ExceptionHandler;
import org.springframework.web.bind.annotation.RestControllerAdvice;
import org.springframework.web.client.RestClientException;
import org.springframework.web.method.annotation.MethodArgumentTypeMismatchException;
import vn.edu.reservationservice.client.RoomNotFoundException;
import vn.edu.reservationservice.client.RoomServiceUnavailableException;
import vn.edu.reservationservice.reservation.InvalidReservationTimeException;
import vn.edu.reservationservice.reservation.ReservationNotCancellableException;
import vn.edu.reservationservice.reservation.ReservationNotFoundException;
import vn.edu.reservationservice.reservation.RoomScheduleConflictException;
import vn.edu.reservationservice.reservation.RoomUnavailableException;

import java.net.SocketTimeoutException;
import java.time.Instant;
import java.util.List;
import java.util.Map;

@RestControllerAdvice
public class GlobalExceptionHandler {

    private static final Logger LOGGER = LoggerFactory.getLogger(GlobalExceptionHandler.class);

    @ExceptionHandler(MethodArgumentNotValidException.class)
    public ResponseEntity<Map<String, Object>> handleValidationError(
            MethodArgumentNotValidException exception,
            HttpServletRequest request
    ) {
        List<String> errors = exception.getBindingResult()
                .getFieldErrors()
                .stream()
                .map(error -> error.getField() + ": " + error.getDefaultMessage())
                .toList();

        Map<String, Object> response = Map.of(
                "timestamp", Instant.now().toString(),
                "status", HttpStatus.BAD_REQUEST.value(),
                "code", "VALIDATION_ERROR",
                "message", "Dữ liệu đầu vào không hợp lệ",
                "errors", errors,
                "path", request.getRequestURI()
        );

        return ResponseEntity
                .status(HttpStatus.BAD_REQUEST)
                .body(response);
    }

    @ExceptionHandler(InvalidReservationTimeException.class)
    public ResponseEntity<Map<String, Object>> handleInvalidReservationTime(
            InvalidReservationTimeException exception,
            HttpServletRequest request
    ) {
        return buildError(
                HttpStatus.BAD_REQUEST,
                "INVALID_RESERVATION_TIME",
                exception.getMessage(),
                request.getRequestURI()
        );
    }

    @ExceptionHandler(RoomNotFoundException.class)
    public ResponseEntity<Map<String, Object>> handleRoomNotFound(
            RoomNotFoundException exception,
            HttpServletRequest request
    ) {
        return buildError(
                HttpStatus.NOT_FOUND,
                "ROOM_NOT_FOUND",
                exception.getMessage(),
                request.getRequestURI()
        );
    }

    @ExceptionHandler(ReservationNotFoundException.class)
    public ResponseEntity<Map<String, Object>> handleReservationNotFound(
            ReservationNotFoundException exception,
            HttpServletRequest request
    ) {
        return buildError(
                HttpStatus.NOT_FOUND,
                "RESERVATION_NOT_FOUND",
                exception.getMessage(),
                request.getRequestURI()
        );
    }

    @ExceptionHandler(ReservationNotCancellableException.class)
    public ResponseEntity<Map<String, Object>> handleReservationNotCancellable(
            ReservationNotCancellableException exception,
            HttpServletRequest request
    ) {
        return buildError(
                HttpStatus.CONFLICT,
                "RESERVATION_NOT_CANCELLABLE",
                exception.getMessage(),
                request.getRequestURI()
        );
    }

    @ExceptionHandler(RoomServiceUnavailableException.class)
    public ResponseEntity<Map<String, Object>> handleRoomServiceUnavailable(
            RoomServiceUnavailableException exception,
            HttpServletRequest request
    ) {
        // TH2/TH6: a provider that accepted the connection but answered too
        // slowly is a timeout (504). A connect timeout means the instance is
        // gone (e.g. stale Eureka entry after docker stop) -> unavailable (503).
        if (isReadTimeout(exception)) {
            return buildError(
                    HttpStatus.GATEWAY_TIMEOUT,
                    "ROOM_SERVICE_TIMEOUT",
                    "Room Service phản hồi quá thời gian cho phép. Vui lòng thử lại sau.",
                    request.getRequestURI()
            );
        }

        return buildError(
                HttpStatus.SERVICE_UNAVAILABLE,
                "ROOM_SERVICE_UNAVAILABLE",
                exception.getMessage(),
                request.getRequestURI()
        );
    }

    @ExceptionHandler(RoomUnavailableException.class)
    public ResponseEntity<Map<String, Object>> handleRoomUnavailable(
            RoomUnavailableException exception,
            HttpServletRequest request
    ) {
        return buildError(
                HttpStatus.CONFLICT,
                "ROOM_NOT_AVAILABLE",
                exception.getMessage(),
                request.getRequestURI()
        );
    }

    @ExceptionHandler(RoomScheduleConflictException.class)
    public ResponseEntity<Map<String, Object>> handleScheduleConflict(
            RoomScheduleConflictException exception,
            HttpServletRequest request
    ) {
        return buildError(
                HttpStatus.CONFLICT,
                "ROOM_SCHEDULE_CONFLICT",
                exception.getMessage(),
                request.getRequestURI()
        );
    }

    @ExceptionHandler(IllegalArgumentException.class)
    public ResponseEntity<Map<String, Object>> handleBadRequest(
            IllegalArgumentException exception,
            HttpServletRequest request
    ) {
        return buildError(
                HttpStatus.BAD_REQUEST,
                "BAD_REQUEST",
                exception.getMessage(),
                request.getRequestURI()
        );
    }

    @ExceptionHandler({
            MethodArgumentTypeMismatchException.class,
            HttpMessageNotReadableException.class
    })
    public ResponseEntity<Map<String, Object>> handleInvalidFormat(
            Exception exception,
            HttpServletRequest request
    ) {
        return buildError(
                HttpStatus.BAD_REQUEST,
                "INVALID_REQUEST_FORMAT",
                "JSON hoặc query parameter không đúng định dạng",
                request.getRequestURI()
        );
    }

    /**
     * Ownership checks in ReservationAccessPolicy throw AccessDeniedException
     * from the service layer. Keep the same 403 contract as the security
     * filter chain instead of letting the generic handler turn it into 500.
     */
    @ExceptionHandler(AccessDeniedException.class)
    public ResponseEntity<Map<String, Object>> handleAccessDenied(
            AccessDeniedException exception,
            HttpServletRequest request
    ) {
        return buildError(
                HttpStatus.FORBIDDEN,
                "ACCESS_DENIED",
                exception.getMessage(),
                request.getRequestURI()
        );
    }

    /**
     * Any downstream REST failure that was not already translated by a client
     * (for example Auth Service unavailable while issuing a machine token).
     */
    @ExceptionHandler(RestClientException.class)
    public ResponseEntity<Map<String, Object>> handleDownstreamFailure(
            RestClientException exception,
            HttpServletRequest request
    ) {
        LOGGER.error("Downstream service call failed on {}", request.getRequestURI(), exception);
        return buildError(
                HttpStatus.SERVICE_UNAVAILABLE,
                "UPSTREAM_SERVICE_UNAVAILABLE",
                "Một dịch vụ phụ thuộc đang tạm thời không phản hồi. Vui lòng thử lại sau.",
                request.getRequestURI()
        );
    }

    /**
     * Last line of defence: no stack trace or internal detail reaches the client,
     * and Spring MVC's own exceptions (404 unknown path, 405 wrong method...)
     * keep their real status instead of becoming 500.
     */
    @ExceptionHandler(Exception.class)
    public ResponseEntity<Map<String, Object>> handleUnexpected(
            Exception exception,
            HttpServletRequest request
    ) {
        if (exception instanceof ErrorResponse errorResponse) {
            HttpStatus status = HttpStatus.resolve(errorResponse.getStatusCode().value());
            if (status != null && status.is4xxClientError()) {
                return buildError(status, status.name(), status.getReasonPhrase(), request.getRequestURI());
            }
        }

        LOGGER.error("Unhandled exception on {}", request.getRequestURI(), exception);
        return buildError(
                HttpStatus.INTERNAL_SERVER_ERROR,
                "INTERNAL_ERROR",
                "Hệ thống gặp lỗi không mong muốn. Vui lòng thử lại sau.",
                request.getRequestURI()
        );
    }

    private static boolean isReadTimeout(Throwable exception) {
        Throwable current = exception;
        while (current != null) {
            if (current instanceof SocketTimeoutException timeout) {
                String message = timeout.getMessage();
                // HttpURLConnection: "Connect timed out" vs "Read timed out".
                return message == null || !message.toLowerCase(java.util.Locale.ROOT).contains("connect");
            }
            current = current.getCause() == current ? null : current.getCause();
        }
        return false;
    }

    private ResponseEntity<Map<String, Object>> buildError(
            HttpStatus status,
            String code,
            String message,
            String path
    ) {
        Map<String, Object> response = Map.of(
                "timestamp", Instant.now().toString(),
                "status", status.value(),
                "code", code,
                "message", message,
                "path", path
        );

        return ResponseEntity
                .status(status)
                .body(response);
    }
}
