import { createApp } from './app.js';
import { config } from './config.js';
import { createRoomClient } from './roomClient.js';

const app = createApp(createRoomClient(config));

app.listen(config.port, () => {
  console.log(`room-lookup-express listening on :${config.port}; discovery=${config.roomServiceUrl || config.eurekaUrl}`);
});
