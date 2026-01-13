# Simple Test Dockerfile for ECS Module
FROM node:18-alpine

WORKDIR /app

# Create a simple test server
RUN echo 'const http = require("http"); \
const server = http.createServer((req, res) => { \
  res.writeHead(200, {"Content-Type": "application/json"}); \
  res.end(JSON.stringify({ \
    status: "healthy", \
    service: "Smart ATP Test", \
    timestamp: new Date().toISOString() \
  })); \
}); \
server.listen(80, "0.0.0.0", () => console.log("Server running on port 80"));' > server.js

EXPOSE 80

# Health check - tests if server is responding
HEALTHCHECK --interval=30s --timeout=3s --start-period=10s --retries=3 \
  CMD node -e "require('http').get('http://localhost:80', (res) => process.exit(res.statusCode === 200 ? 0 : 1)).on('error', () => process.exit(1))"

CMD ["node", "server.js"]
