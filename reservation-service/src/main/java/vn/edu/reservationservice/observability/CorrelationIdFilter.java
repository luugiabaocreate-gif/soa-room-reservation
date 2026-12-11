package vn.edu.reservationservice.observability;

import jakarta.servlet.FilterChain;
import jakarta.servlet.ServletException;
import jakarta.servlet.http.HttpServletRequest;
import jakarta.servlet.http.HttpServletResponse;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.slf4j.MDC;
import org.springframework.core.Ordered;
import org.springframework.core.annotation.Order;
import org.springframework.stereotype.Component;
import org.springframework.web.filter.OncePerRequestFilter;

import java.io.IOException;
import java.util.UUID;
import java.util.regex.Pattern;

/**
 * TH9-10 request tracing for Reservation Service.
 *
 * <p>Every HTTP request gets one Correlation ID: the caller's
 * {@code X-Correlation-Id} header when it is well formed, otherwise a new
 * UUID. The id is stored in the logging context (MDC key
 * {@code correlationId}) so every log line written while the request is
 * processed carries it, and it is echoed in the response header so the client
 * can quote it when reporting a problem.
 *
 * <p>When the request finishes, one access line is logged with the method,
 * path, HTTP status and processing time. Only the path is logged - never the
 * query string, headers or body - so tokens, passwords and personal data stay
 * out of the log.
 */
@Component
@Order(Ordered.HIGHEST_PRECEDENCE)
public class CorrelationIdFilter extends OncePerRequestFilter {

    public static final String HEADER = "X-Correlation-Id";
    public static final String MDC_KEY = "correlationId";

    /** Requests at or above this processing time are logged as slow (WARN). */
    static final long SLOW_REQUEST_THRESHOLD_MS = 1000;

    /**
     * A caller-supplied id is written to the log, so it must not be able to
     * forge log lines: only letters, digits, dot, underscore and hyphen.
     */
    private static final Pattern SAFE_ID = Pattern.compile("[A-Za-z0-9._-]{8,64}");

    private static final Logger LOGGER = LoggerFactory.getLogger(CorrelationIdFilter.class);

    @Override
    protected void doFilterInternal(
            HttpServletRequest request,
            HttpServletResponse response,
            FilterChain filterChain
    ) throws ServletException, IOException {
        String correlationId = resolve(request.getHeader(HEADER));
        long startedAt = System.nanoTime();

        MDC.put(MDC_KEY, correlationId);
        response.setHeader(HEADER, correlationId);
        try {
            filterChain.doFilter(request, response);
        } finally {
            logCompletion(request, response, startedAt);
            MDC.remove(MDC_KEY);
        }
    }

    static String resolve(String requestedId) {
        if (requestedId != null && SAFE_ID.matcher(requestedId).matches()) {
            return requestedId;
        }
        return UUID.randomUUID().toString();
    }

    private void logCompletion(
            HttpServletRequest request,
            HttpServletResponse response,
            long startedAt
    ) {
        String path = request.getRequestURI();
        if (path != null && path.startsWith("/actuator")) {
            // Docker probes /actuator/health every few seconds; keep the log readable.
            return;
        }

        long durationMs = (System.nanoTime() - startedAt) / 1_000_000;
        if (durationMs >= SLOW_REQUEST_THRESHOLD_MS) {
            LOGGER.warn(
                    "Slow request completed: method={} path={} status={} durationMs={}",
                    request.getMethod(), path, response.getStatus(), durationMs
            );
        } else {
            LOGGER.info(
                    "Request completed: method={} path={} status={} durationMs={}",
                    request.getMethod(), path, response.getStatus(), durationMs
            );
        }
    }
}
