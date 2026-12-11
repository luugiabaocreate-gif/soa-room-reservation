package vn.edu.reservationservice.security;

import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Configuration;
import org.springframework.http.HttpMethod;
import org.springframework.security.config.Customizer;
import org.springframework.security.config.annotation.web.builders.HttpSecurity;
import org.springframework.security.config.annotation.web.configuration.EnableWebSecurity;
import org.springframework.security.config.annotation.web.configurers.AbstractHttpConfigurer;
import org.springframework.security.config.http.SessionCreationPolicy;
import org.springframework.security.core.userdetails.UserDetailsService;
import org.springframework.security.core.userdetails.UsernameNotFoundException;
import org.springframework.security.web.SecurityFilterChain;
import org.springframework.security.web.authentication.UsernamePasswordAuthenticationFilter;

@Configuration
@EnableWebSecurity
public class SecurityConfig {

    /**
     * Authentication is JWT only (httpBasic and formLogin are disabled). Without
     * this bean Spring Boot creates an unused in-memory user and prints its
     * random password to the log ("Using generated security password").
     */
    @Bean
    UserDetailsService noLocalUsers() {
        return username -> {
            throw new UsernameNotFoundException(
                    "Reservation Service authenticates with JWT only"
            );
        };
    }

    @Bean
    SecurityFilterChain securityFilterChain(
            HttpSecurity http,
            JwtAuthenticationFilter jwtAuthenticationFilter,
            SecurityErrorResponseWriter errorWriter
    ) throws Exception {
        return http
                .csrf(AbstractHttpConfigurer::disable)
                .httpBasic(AbstractHttpConfigurer::disable)
                .formLogin(AbstractHttpConfigurer::disable)
                .logout(AbstractHttpConfigurer::disable)
                .cors(Customizer.withDefaults())
                .sessionManagement(session -> session
                        .sessionCreationPolicy(SessionCreationPolicy.STATELESS))
                .exceptionHandling(exceptions -> exceptions
                        .authenticationEntryPoint((request, response, exception) ->
                                errorWriter.writeUnauthorized(request, response,
                                        "Cần đăng nhập bằng Bearer JWT để gọi API này"))
                        .accessDeniedHandler((request, response, exception) ->
                                errorWriter.writeForbidden(request, response,
                                        "Tài khoản đã đăng nhập nhưng không có quyền thực hiện thao tác này")))
                .authorizeHttpRequests(authorize -> authorize
                        .requestMatchers(
                                // Spring Boot forwards unhandled exceptions to /error. It must be
                                // reachable, otherwise every 5xx is masked as 401 by denyAll().
                                "/error",
                                "/swagger-ui/**",
                                "/swagger-ui.html",
                                // health + liveness/readiness groups (no details are shown)
                                "/actuator/health",
                                "/actuator/health/**",
                                "/actuator/info",
                                "/v3/api-docs/**",
                                "/api/v1/reservations/hello",
                                "/api/v1/reservations/info"
                        ).permitAll()
                        .requestMatchers(HttpMethod.POST, "/api/v1/reservations")
                        .hasAnyRole("STUDENT", "ADMIN")
                        .requestMatchers(HttpMethod.PATCH, "/api/v1/reservations/*/cancel")
                        .hasAnyRole("STUDENT", "ADMIN")
                        .requestMatchers(HttpMethod.GET,
                                "/api/v1/reservations/**",
                                "/api/v2/reservations/**",
                                "/api/v3/availability/**",
                                "/api/v1/discovery/**")
                        .hasAnyRole("STUDENT", "ROOM_MANAGER", "ADMIN")
                        // TH9-10: operational metrics are not public; ADMIN only.
                        .requestMatchers("/actuator/metrics", "/actuator/metrics/**")
                        .hasRole("ADMIN")
                        .anyRequest().denyAll())
                .addFilterBefore(jwtAuthenticationFilter, UsernamePasswordAuthenticationFilter.class)
                .build();
    }
}
