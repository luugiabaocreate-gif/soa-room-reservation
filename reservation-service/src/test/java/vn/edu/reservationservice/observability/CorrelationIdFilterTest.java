package vn.edu.reservationservice.observability;

import jakarta.servlet.FilterChain;
import org.junit.jupiter.api.Test;
import org.slf4j.MDC;
import org.springframework.mock.web.MockHttpServletRequest;
import org.springframework.mock.web.MockHttpServletResponse;

import java.util.concurrent.atomic.AtomicReference;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertNotEquals;
import static org.junit.jupiter.api.Assertions.assertNotNull;
import static org.junit.jupiter.api.Assertions.assertNull;
import static org.junit.jupiter.api.Assertions.assertTrue;

/**
 * TH9-10 scenario 7: every request has exactly one Correlation ID that is
 * visible to the code handling the request and returned to the caller.
 */
class CorrelationIdFilterTest {

    private final CorrelationIdFilter filter = new CorrelationIdFilter();

    /** Runs the filter and returns the id the request-handling code would see in MDC. */
    private String idSeenWhileHandling(MockHttpServletRequest request, MockHttpServletResponse response)
            throws Exception {
        AtomicReference<String> seen = new AtomicReference<>();
        FilterChain handler = (servletRequest, servletResponse) ->
                seen.set(MDC.get(CorrelationIdFilter.MDC_KEY));
        filter.doFilter(request, response, handler);
        return seen.get();
    }

    @Test
    void wellFormedCallerId_isKeptLoggedAndEchoed() throws Exception {
        MockHttpServletRequest request = new MockHttpServletRequest("POST", "/api/v1/reservations");
        request.addHeader(CorrelationIdFilter.HEADER, "th910-demo-0001");
        MockHttpServletResponse response = new MockHttpServletResponse();

        assertEquals("th910-demo-0001", idSeenWhileHandling(request, response));
        assertEquals("th910-demo-0001", response.getHeader(CorrelationIdFilter.HEADER));
    }

    @Test
    void missingId_isGenerated() throws Exception {
        MockHttpServletRequest request = new MockHttpServletRequest("GET", "/api/v1/reservations");
        MockHttpServletResponse response = new MockHttpServletResponse();

        String seen = idSeenWhileHandling(request, response);

        assertNotNull(seen);
        assertTrue(seen.length() >= 8);
        assertEquals(seen, response.getHeader(CorrelationIdFilter.HEADER));
    }

    @Test
    void unsafeCallerId_isReplacedSoItCannotForgeLogLines() throws Exception {
        MockHttpServletRequest request = new MockHttpServletRequest("GET", "/api/v1/reservations");
        request.addHeader(CorrelationIdFilter.HEADER, "abc 123 ERROR fake=line");
        MockHttpServletResponse response = new MockHttpServletResponse();

        String seen = idSeenWhileHandling(request, response);

        assertNotEquals("abc 123 ERROR fake=line", seen);
        assertEquals(seen, response.getHeader(CorrelationIdFilter.HEADER));
    }

    @Test
    void idIsRemovedFromLoggingContextWhenTheRequestEnds() throws Exception {
        idSeenWhileHandling(
                new MockHttpServletRequest("GET", "/api/v1/reservations"),
                new MockHttpServletResponse());

        assertNull(MDC.get(CorrelationIdFilter.MDC_KEY));
    }
}
