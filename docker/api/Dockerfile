# Smart ATP - API Service Dockerfile
FROM node:18-alpine

WORKDIR /app

# Create API server with /HealthCheck endpoint
RUN echo 'const http = require("http"); \
\
const server = http.createServer((req, res) => { \
  // Health Check Endpoint \
  if (req.url === "/HealthCheck" || req.url === "/healthcheck") { \
    res.writeHead(200, {"Content-Type": "application/json"}); \
    res.end(JSON.stringify({ \
      status: "healthy", \
      service: "Smart ATP API", \
      version: "1.0.0", \
      timestamp: new Date().toISOString(), \
      uptime: process.uptime() \
    })); \
    return; \
  } \
  \
  // Root endpoint \
  if (req.url === "/" || req.url === "") { \
    res.writeHead(200, {"Content-Type": "application/json"}); \
    res.end(JSON.stringify({ \
      message: "Smart ATP API Service", \
      version: "1.0.0", \
      endpoints: { \
        health: "/HealthCheck", \
        api: "/api/*" \
      } \
    })); \
    return; \
  } \
  \
  // API endpoint example \
  if (req.url.startsWith("/api")) { \
    res.writeHead(200, {"Content-Type": "application/json"}); \
    res.end(JSON.stringify({ \
      message: "API endpoint", \
      path: req.url, \
      method: req.method \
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
  console.log(`Smart ATP API Service running on port ${PORT}`); \
  console.log(`Health check available at: http://localhost:${PORT}/HealthCheck`); \
});' > server.js

EXPOSE 80

# Docker health check using /HealthCheck endpoint
HEALTHCHECK --interval=30s --timeout=5s --start-period=10s --retries=3 \
  CMD node -e "require('http').get('http://localhost:80/HealthCheck', (res) => process.exit(res.statusCode === 200 ? 0 : 1)).on('error', () => process.exit(1))"

CMD ["node", "server.js"]
