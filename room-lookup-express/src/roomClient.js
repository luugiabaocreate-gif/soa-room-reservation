/**
 * Room Provider client written without any Spring/Eureka library.
 *
 * 1. Discovery: GET {eureka}/apps/ROOM-SERVICE (Eureka REST API, JSON) and keep
 *    only instances whose status is UP.
 * 2. Load balancing: simple client-side round robin over those instances.
 * 3. Call: GET /api/v1/rooms/{id} with a 3 s timeout (AbortSignal.timeout).
 * 4. Error mapping identical in meaning to the Spring Reservation Consumer:
 *    404 -> ROOM_NOT_FOUND, 401/403 passed through, no instance / connection
 *    refused / 5xx -> 503 ROOM_SERVICE_UNAVAILABLE, timeout -> 504.
 *
 * fetchImpl and clock are injectable so the logic is unit-testable.
 */
export class RoomLookupError extends Error {
  constructor(status, code, message) {
    super(message);
    this.status = status;
    this.code = code;
  }
}

export function createRoomClient(config, fetchImpl = fetch, now = () => Date.now()) {
  let cache = { at: 0, instances: [] };
  let cursor = 0;

  async function discoverInstances() {
    if (config.roomServiceUrl) {
      return [{ baseUrl: config.roomServiceUrl.replace(/\/$/, ''), instanceId: 'static-override' }];
    }
    if (cache.instances.length > 0 && now() - cache.at < config.registryCacheMs) {
      return cache.instances;
    }

    let response;
    try {
      response = await fetchImpl(`${config.eurekaUrl}/apps/${config.roomServiceId}`, {
        headers: { Accept: 'application/json' },
        signal: AbortSignal.timeout(config.timeoutMs),
      });
    } catch {
      throw new RoomLookupError(503, 'SERVICE_REGISTRY_UNAVAILABLE', 'Không kết nối được Service Registry');
    }
    if (response.status === 404) {
      cache = { at: now(), instances: [] };
      return [];
    }
    if (!response.ok) {
      throw new RoomLookupError(503, 'SERVICE_REGISTRY_UNAVAILABLE', `Service Registry trả HTTP ${response.status}`);
    }

    const body = await response.json();
    const raw = body?.application?.instance ?? [];
    const list = Array.isArray(raw) ? raw : [raw];
    const instances = list
      .filter((instance) => instance?.status === 'UP')
      .map((instance) => ({
        baseUrl: `http://${instance.ipAddr}:${instance.port?.$ ?? instance.port}`,
        instanceId: instance.instanceId,
      }));
    cache = { at: now(), instances };
    return instances;
  }

  async function getRoom(roomId, authorizationHeader) {
    if (!/^[1-9]\d*$/.test(String(roomId))) {
      throw new RoomLookupError(400, 'BAD_REQUEST', 'roomId phải là số nguyên dương');
    }
    if (!authorizationHeader?.startsWith('Bearer ')) {
      throw new RoomLookupError(401, 'AUTHENTICATION_REQUIRED', 'Cần đăng nhập bằng Bearer JWT để gọi API này');
    }

    const instances = await discoverInstances();
    if (instances.length === 0) {
      throw new RoomLookupError(503, 'ROOM_SERVICE_UNAVAILABLE', 'Không còn ROOM-SERVICE instance nào UP trong Eureka');
    }
    const target = instances[cursor++ % instances.length];

    let response;
    try {
      response = await fetchImpl(`${target.baseUrl}/api/v1/rooms/${roomId}`, {
        // On-behalf-of call: the caller's own JWT (audience room-service) is
        // forwarded only to the one Provider it was issued for. Room Service
        // still verifies signature, issuer, expiry and audience itself.
        headers: { Accept: 'application/json', Authorization: authorizationHeader },
        signal: AbortSignal.timeout(config.timeoutMs),
      });
    } catch (error) {
      cache = { at: 0, instances: [] }; // force re-discovery after a dead instance
      if (error?.name === 'TimeoutError') {
        throw new RoomLookupError(504, 'ROOM_SERVICE_TIMEOUT', 'Room Service phản hồi quá thời gian cho phép');
      }
      throw new RoomLookupError(503, 'ROOM_SERVICE_UNAVAILABLE', 'Room Service đang tạm thời không phản hồi');
    }

    if (response.status === 404) {
      throw new RoomLookupError(404, 'ROOM_NOT_FOUND', `Không tìm thấy phòng có id ${roomId}`);
    }
    if (response.status === 401 || response.status === 403) {
      const code = response.status === 401 ? 'AUTHENTICATION_REQUIRED' : 'ACCESS_DENIED';
      throw new RoomLookupError(response.status, code, 'Room Service từ chối token của người gọi');
    }
    if (!response.ok) {
      throw new RoomLookupError(503, 'ROOM_SERVICE_UNAVAILABLE', `Room Service trả HTTP ${response.status}`);
    }

    return { room: await response.json(), servedBy: target.instanceId };
  }

  return { getRoom, discoverInstances };
}
