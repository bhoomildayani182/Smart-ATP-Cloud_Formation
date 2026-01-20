# Smart ATP - Worker Service Dockerfile
FROM node:18-alpine

WORKDIR /app

# Create Worker server with /HealthCheck endpoint
# Workers typically don't need HTTP endpoints, but we include one for health monitoring
RUN echo 'const http = require("http"); \
\
// Simulated worker state \
let jobsProcessed = 0; \
let isProcessing = false; \
\
// Simulate background job processing \
setInterval(() => { \
  isProcessing = true; \
  console.log(`Processing job ${jobsProcessed + 1}...`); \
  setTimeout(() => { \
    jobsProcessed++; \
    isProcessing = false; \
    console.log(`Job ${jobsProcessed} completed. Total jobs: ${jobsProcessed}`); \
  }, 1000); \
}, 10000); // Process a job every 10 seconds \
\
// HTTP server for health checks \
const server = http.createServer((req, res) => { \
  // Health Check Endpoint \
  if (req.url === "/HealthCheck" || req.url === "/healthcheck") { \
    res.writeHead(200, {"Content-Type": "application/json"}); \
    res.end(JSON.stringify({ \
      status: "healthy", \
      service: "Smart ATP Worker", \
      version: "1.0.0", \
      timestamp: new Date().toISOString(), \
      uptime: process.uptime(), \
      stats: { \
        jobsProcessed: jobsProcessed, \
        isProcessing: isProcessing \
      } \
    })); \
    return; \
  } \
  \
  // Root endpoint \
  if (req.url === "/" || req.url === "") { \
    res.writeHead(200, {"Content-Type": "application/json"}); \
    res.end(JSON.stringify({ \
      message: "Smart ATP Worker Service", \
      version: "1.0.0", \
      type: "background-worker", \
      endpoints: { \
        health: "/HealthCheck", \
        stats: "/stats" \
      } \
    })); \
    return; \
  } \
  \
  // Stats endpoint \
  if (req.url === "/stats") { \
    res.writeHead(200, {"Content-Type": "application/json"}); \
    res.end(JSON.stringify({ \
      jobsProcessed: jobsProcessed, \
      isProcessing: isProcessing, \
      uptime: process.uptime() \
    })); \
    return; \
  } \
  \
  // 404 for unknown routes \
  res.writeHead(404, {"Content-Type": "application/json"}); \
  res.end(JSON.stringify({ error: "Not Found" })); \
}); \
\
const PORT = process.env.PORT || 80; \
server.listen(PORT, "0.0.0.0", () => { \
  console.log(`Smart ATP Worker Service running on port ${PORT}`); \
  console.log(`Health check available at: http://localhost:${PORT}/HealthCheck`); \
  console.log("Background job processing started..."); \
});' > server.js

EXPOSE 80

# Docker health check using /HealthCheck endpoint
HEALTHCHECK --interval=30s --timeout=5s --start-period=10s --retries=3 \
  CMD node -e "require('http').get('http://localhost:80/HealthCheck', (res) => process.exit(res.statusCode === 200 ? 0 : 1)).on('error', () => process.exit(1))"

CMD ["node", "server.js"]
