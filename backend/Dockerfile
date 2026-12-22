# Multi-stage Docker build for OptiManager Backend
FROM node:22-alpine AS base
WORKDIR /usr/src/app

# Install dependencies
COPY package*.json ./
RUN npm ci --omit=dev

# Application source code
COPY . .

# Ensure upload directory exists and is writable by non-root node user
RUN mkdir -p src/public/uploads/logos && chown -R node:node src/public/uploads

# Expose HTTP port
EXPOSE 5000

# Set production environment
ENV NODE_ENV=production

# Run as non-root node user for security
USER node

# Health check using native Node HTTP probe
HEALTHCHECK --interval=30s --timeout=5s --start-period=5s --retries=3 \
  CMD node -e "require('http').get('http://localhost:5000/api/v1/health', (r) => { if (r.statusCode !== 200) process.exit(1); })"

CMD ["node", "src/server.js"]
