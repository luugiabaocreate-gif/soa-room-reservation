import { test } from 'node:test';
import assert from 'node:assert/strict';
import { createRoomClient } from '../src/roomClient.js';

const config = {
  eurekaUrl: 'http://registry/eureka',
  roomServiceId: 'ROOM-SERVICE',
  roomServiceUrl: '',
  timeoutMs: 3000,
  registryCacheMs: 10000,
};

const json = (status, body) => ({
  status,
  ok: status >= 200 && status < 300,
  json: async () => body,
});

const eurekaTwoInstances = json(200, {
  application: {
    instance: [
      { instanceId: 'ROOM-SERVICE:room-1', ipAddr: '10.0.0.1', port: { $: 8080 }, status: 'UP' },
      { instanceId: 'ROOM-SERVICE:room-2', ipAddr: '10.0.0.2', port: { $: 8084 }, status: 'UP' },
      { instanceId: 'ROOM-SERVICE:room-3', ipAddr: '10.0.0.3', port: { $: 8085 }, status: 'DOWN' },
    ],
  },
});

function fakeFetch(handler) {
  const calls = [];
  const impl = async (url, options) => {
    calls.push({ url, options });
    return handler(url, options);
  };
  return { impl, calls };
}

test('discovers only UP instances and round-robins between them', async () => {
  const { impl, calls } = fakeFetch((url) => (url.includes('/eureka/apps/')
    ? eurekaTwoInstances
    : json(200, { id: 1, code: 'A301' })));
  const client = createRoomClient(config, impl);

  const first = await client.getRoom(1, 'Bearer t');
  const second = await client.getRoom(1, 'Bearer t');

  assert.equal(first.servedBy, 'ROOM-SERVICE:room-1');
  assert.equal(second.servedBy, 'ROOM-SERVICE:room-2');
  assert.equal(calls.filter((c) => c.url.includes('/eureka/apps/')).length, 1, 'registry is cached');
  assert.equal(calls[1].url, 'http://10.0.0.1:8080/api/v1/rooms/1');
  assert.equal(calls[1].options.headers.Authorization, 'Bearer t');
});

test('provider 404 becomes ROOM_NOT_FOUND', async () => {
  const { impl } = fakeFetch((url) => (url.includes('/eureka/') ? eurekaTwoInstances : json(404, {})));
  await assert.rejects(createRoomClient(config, impl).getRoom(99, 'Bearer t'), { status: 404, code: 'ROOM_NOT_FOUND' });
});

test('no UP instance becomes 503 ROOM_SERVICE_UNAVAILABLE', async () => {
  const { impl } = fakeFetch(() => json(404, {}));
  await assert.rejects(createRoomClient(config, impl).getRoom(1, 'Bearer t'), { status: 503, code: 'ROOM_SERVICE_UNAVAILABLE' });
});

test('connection refused becomes 503 and forces re-discovery', async () => {
  let registryCalls = 0;
  const { impl } = fakeFetch((url) => {
    if (url.includes('/eureka/')) { registryCalls += 1; return eurekaTwoInstances; }
    throw new TypeError('fetch failed');
  });
  const client = createRoomClient(config, impl);
  await assert.rejects(client.getRoom(1, 'Bearer t'), { status: 503 });
  await assert.rejects(client.getRoom(1, 'Bearer t'), { status: 503 });
  assert.equal(registryCalls, 2);
});

test('timeout becomes 504 ROOM_SERVICE_TIMEOUT', async () => {
  const { impl } = fakeFetch((url) => {
    if (url.includes('/eureka/')) return eurekaTwoInstances;
    const error = new Error('The operation was aborted due to timeout');
    error.name = 'TimeoutError';
    throw error;
  });
  await assert.rejects(createRoomClient(config, impl).getRoom(1, 'Bearer t'), { status: 504, code: 'ROOM_SERVICE_TIMEOUT' });
});

test('missing token and invalid id are rejected before any network call', async () => {
  const { impl, calls } = fakeFetch(() => json(200, {}));
  const client = createRoomClient(config, impl);
  await assert.rejects(client.getRoom(1, undefined), { status: 401 });
  await assert.rejects(client.getRoom('abc', 'Bearer t'), { status: 400 });
  assert.equal(calls.length, 0);
});

test('provider 403 is passed through as ACCESS_DENIED', async () => {
  const { impl } = fakeFetch((url) => (url.includes('/eureka/') ? eurekaTwoInstances : json(403, {})));
  await assert.rejects(createRoomClient(config, impl).getRoom(1, 'Bearer t'), { status: 403, code: 'ACCESS_DENIED' });
});
