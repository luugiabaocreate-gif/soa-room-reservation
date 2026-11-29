import express from 'express';
import { RoomLookupError } from './roomClient.js';

export function createApp(roomClient) {
  const app = express();

  app.get('/health', (_req, res) => res.json({ status: 'UP' }));

  app.get('/api/express/info', (_req, res) => res.json({
    service: 'Room Lookup (Express)',
    framework: 'Node.js + Express',
    role: 'Consumer of ROOM-SERVICE (Spring Boot Provider)',
    status: 'UP',
  }));

  app.get('/api/express/rooms/:id', async (req, res) => {
    try {
      const result = await roomClient.getRoom(req.params.id, req.get('Authorization'));
      res.json(result);
    } catch (error) {
      sendError(res, req, error);
    }
  });

  app.use((req, res) => sendError(res, req, new RoomLookupError(404, 'NOT_FOUND', 'Không có endpoint này')));

  return app;
}

function sendError(res, req, error) {
  const known = error instanceof RoomLookupError;
  if (!known) {
    console.error(`Unhandled error on ${req.path}`, error);
  }
  res.status(known ? error.status : 500).json({
    timestamp: new Date().toISOString(),
    status: known ? error.status : 500,
    code: known ? error.code : 'INTERNAL_ERROR',
    message: known ? error.message : 'Hệ thống gặp lỗi không mong muốn',
    path: req.originalUrl,
  });
}
