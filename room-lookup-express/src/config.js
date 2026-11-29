// All configuration comes from environment variables (TH8: no secrets or
// host-specific addresses in source code).
export const config = {
  port: Number(process.env.PORT ?? 8090),
  // Eureka REST API of the Service Registry. Inside Docker Compose this is
  // the Docker DNS name, never localhost.
  eurekaUrl: (process.env.EUREKA_URL ?? 'http://localhost:8761/eureka').replace(/\/$/, ''),
  roomServiceId: process.env.ROOM_SERVICE_ID ?? 'ROOM-SERVICE',
  // Optional diagnostic override that bypasses Eureka (e.g. http://localhost:8080).
  roomServiceUrl: process.env.ROOM_SERVICE_URL ?? '',
  timeoutMs: Number(process.env.ROOM_SERVICE_TIMEOUT_MS ?? 3000),
  registryCacheMs: Number(process.env.REGISTRY_CACHE_MS ?? 10000),
};
