package vn.edu.roomservice.observability;

import jakarta.servlet.FilterChain;
import jakarta.servlet.ServletException;
import jakarta.servlet.http.HttpServletRequest;
import jakarta.servlet.http.HttpServletResponse;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.boot.autoconfigure.condition.ConditionalOnProperty;
import org.springframework.stereotype.Component;
import org.springframework.web.filter.OncePerRequestFilter;

import java.io.IOException;
import java.util.regex.Pattern;

/**
 * TEST-ONLY slow Provider simulation for TH9-10 scenario 4.
 *
 * <p>This bean does not exist unless {@code testing.simulated-delay.enabled}
 * is {@code true}. The default is {@code false}; only the test override file
 * {@code docker-compose.th9-slow-provider.yml} switches it on. When active,
 * {@code GET /api/v1/rooms/{id}} - the lookup Reservation Service performs
 * before it confirms a reservation - answers after the configured delay so the
 * Consumer's read timeout can be observed. No other endpoint is affected.
 */
@Component
@ConditionalOnProperty(name = "testing.simulated-delay.enabled", havingValue = "true")
public class SimulatedDelayFilter extends OncePerRequestFilter {

    private static final Logger LOGGER = LoggerFactory.getLogger(SimulatedDelayFilter.class);
    private static final Pattern ROOM_LOOKUP = Pattern.compile("^/api/v1/rooms/\\d+$");

    private final long delayMs;

    public SimulatedDelayFilter(@Value("${testing.simulated-delay.ms:0}") long delayMs) {
        this.delayMs = delayMs;
        LOGGER.warn(
                "TEST-ONLY simulated Provider delay is ENABLED: GET /api/v1/rooms/{id} waits {} ms. "
                        + "Never enable this outside a test run.",
                delayMs
        );
    }

    @Override
    protected void doFilterInternal(
            HttpServletRequest request,
            HttpServletResponse response,
            FilterChain filterChain
    ) throws ServletException, IOException {
        if (delayMs > 0
                && "GET".equals(request.getMethod())
                && ROOM_LOOKUP.matcher(request.getRequestURI()).matches()) {
            LOGGER.warn("TEST-ONLY: delaying {} by {} ms", request.getRequestURI(), delayMs);
            try {
                Thread.sleep(delayMs);
            } catch (InterruptedException interrupted) {
                Thread.currentThread().interrupt();
            }
        }
        filterChain.doFilter(request, response);
    }
}
