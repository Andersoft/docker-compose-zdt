const http = require('http');
const version = process.env.VERSION || '7.0.0';
const startTime = Date.now();
const WARMUP_DURATION = 15000; // 15 seconds

const server = http.createServer((req, res) => {
  const uptime = Date.now() - startTime;
  const isHealthy = uptime >= WARMUP_DURATION;

  // 1. Handle Health Check (Docker uses this)
  if (req.url === '/health') {
    if (isHealthy) {
      res.writeHead(200);
      res.end('Healthy');
    } else {
      res.writeHead(503);
      res.end('Warming up...');
    }
    return;
  }

  // 2. Handle Traffic Gatekeeping (Nginx/Users see this)
  if (!isHealthy) {
    console.log(`[${version}] 503 Sent: Request arrived before warm-up finished.`);
    res.writeHead(503, { 'Retry-After': '5' });
    res.end('Service Temporarily Unavailable: API is warming up.\n');
    return;
  }

  // 3. Normal API Logic
  res.writeHead(200);
  res.end(`Hello World from API version: ${version} (Uptime: ${Math.round(uptime/1000)}s)\n`);
});

server.listen(3000, () => {
    console.log(`API ${version} started. Blocking traffic for ${WARMUP_DURATION/1000}s...`);
});
 
process.on('SIGTERM', () => {
  console.log('SIGTERM signal received: closing HTTP server');
  
  // We add a tiny 2-second delay BEFORE closing.
  // This gives Traefik time to notice the container is shutting down 
  // and stop sending NEW traffic here.
  setTimeout(() => {
      server.close(() => {
          console.log('HTTP server closed. All connections drained.');
          process.exit(0);
      });
  }, 2000); 
});