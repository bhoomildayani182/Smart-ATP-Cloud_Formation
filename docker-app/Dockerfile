FROM node:18-alpine

WORKDIR /app

# Copy package files
COPY package*.json ./

# Install dependencies and curl for health checks
RUN npm install --production && \
    apk add --no-cache curl

# Copy application code
COPY server.js ./

# Expose port
EXPOSE 80

# Health check using curl
HEALTHCHECK --interval=30s --timeout=3s --start-period=5s --retries=3 \
  CMD curl -f http://localhost:80/HealthCheck || exit 1

# Run application
CMD ["npm", "start"]
