package vn.edu.authservice.config;

import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Configuration;
import org.springframework.security.config.Customizer;
import org.springframework.security.config.annotation.web.builders.HttpSecurity;
import org.springframework.security.config.annotation.web.configurers.AbstractHttpConfigurer;
import org.springframework.security.config.http.SessionCreationPolicy;
import org.springframework.security.core.userdetails.UserDetailsService;
import org.springframework.security.core.userdetails.UsernameNotFoundException;
import org.springframework.security.crypto.bcrypt.BCryptPasswordEncoder;
import org.springframework.security.crypto.password.PasswordEncoder;
import org.springframework.security.web.SecurityFilterChain;

@Configuration
public class SecurityConfig {

    @Bean
    PasswordEncoder passwordEncoder() {
        return new BCryptPasswordEncoder();
    }

    /**
     * Login is implemented explicitly by AuthService against auth_users.
     * This bean prevents Spring Boot from creating an unused random default user.
     */
    @Bean
    UserDetailsService authServiceUserDetailsService() {
        return username -> {
            throw new UsernameNotFoundException(
                    "Auth Service does not expose Spring Security form login"
            );
        };
    }

    @Bean
    SecurityFilterChain securityFilterChain(HttpSecurity http) throws Exception {
        return http
                .csrf(AbstractHttpConfigurer::disable)
                .httpBasic(AbstractHttpConfigurer::disable)
                .formLogin(AbstractHttpConfigurer::disable)
                .logout(AbstractHttpConfigurer::disable)
                .cors(Customizer.withDefaults())
                .sessionManagement(session -> session
                        .sessionCreationPolicy(SessionCreationPolicy.STATELESS))
                .authorizeHttpRequests(authorize -> authorize
                        .requestMatchers(
                                // Boot error dispatch must stay reachable so 5xx is not masked by denyAll().
                                "/error",
                                "/api/v1/auth/login",
                                "/api/v1/auth/service-token",
                                "/swagger-ui/**",
                                "/swagger-ui.html",
                                // health + liveness/readiness groups (no details are shown)
                                "/actuator/health",
                                "/actuator/health/**",
                                "/actuator/info",
                                "/v3/api-docs/**"
                        ).permitAll()
                        .anyRequest().denyAll())
                .build();
    }
}
