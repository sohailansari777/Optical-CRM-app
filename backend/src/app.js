import express from 'express';
import helmet from 'helmet';
import pinoHttp from 'pino-http';
import env from './config/env.js';
import logger from './config/logger.js';
import configureCors from './config/cors.js';
import { isDatabaseConnected } from './config/database.js';
import requestIdMiddleware from './middlewares/request-id.js';
import notFoundHandler from './middlewares/not-found.js';
import errorHandler from './middlewares/error-handler.js';
import { sendSuccess, sendError } from './utils/response.js';

// Route modules
import setupRoutes from './modules/setup/setup.routes.js';
import authRoutes from './modules/auth/auth.routes.js';
import userRoutes from './modules/users/user.routes.js';
import shopRoutes from './modules/shops/shop.routes.js';
import customerRoutes from './modules/customers/customer.routes.js';
import inventoryRoutes from './modules/inventory/inventory.routes.js';
import lensRoutes from './modules/lenses/lens.routes.js';
import orderRoutes from './modules/orders/order.routes.js';
import dashboardRoutes from './modules/dashboard/dashboard.routes.js';
import aiRoutes from './modules/ai/ai.routes.js';

import path from 'node:path';
import { fileURLToPath } from 'node:url';

const __filename = fileURLToPath(import.meta.url);
const __dirname = path.dirname(__filename);

export const createApp = () => {
  const app = express();

  // 1. Security Headers (configured to allow developer console UI)
  app.use(
    helmet({
      contentSecurityPolicy: false,
    })
  );

  // 2. CORS Handling
  app.use(configureCors());

  // Static assets for visual Web Console & uploaded logos
  app.use(express.static(path.join(__dirname, 'public')));
  app.use('/uploads', express.static(path.join(__dirname, 'public/uploads')));

  // 3. Request ID Tracing
  app.use(requestIdMiddleware);

  // 4. Request Logging (Structured Pino, redacting authorization and passwords)
  if (env.NODE_ENV !== 'test') {
    app.use(
      pinoHttp({
        logger,
        genReqId: (req) => req.id,
        customLogLevel: (req, res, err) => {
          if (res.statusCode >= 500 || err) return 'error';
          if (res.statusCode >= 400) return 'warn';
          return 'info';
        },
      })
    );
  }

  // 5. Body Parsing with safe size limits (allows up to 2MB for 1MB binary encoded as base64)
  app.use(express.json({ limit: '2mb' }));
  app.use(express.urlencoded({ extended: true, limit: '2mb' }));

  // 6. Base Health Check Endpoint (Process liveness)
  app.get('/api/v1/health', (req, res) => {
    return sendSuccess(res, 200, {
      status: 'UP',
      uptime: Math.floor(process.uptime()),
      timestamp: new Date().toISOString(),
      service: 'OptiManager Backend',
    });
  });

  // 7. System Readiness Endpoint (Evaluates database readiness without exposing secrets)
  app.get('/api/v1/ready', (req, res) => {
    const dbConnected = isDatabaseConnected();

    if (!dbConnected) {
      return sendError(
        res,
        503,
        'SERVICE_UNAVAILABLE',
        'Database connection is not ready.',
        {
          database: 'DOWN',
          application: 'UP',
          timestamp: new Date().toISOString(),
        }
      );
    }

    return sendSuccess(res, 200, {
      status: 'READY',
      checks: {
        database: 'UP',
        application: 'UP',
      },
      timestamp: new Date().toISOString(),
    });
  });

  // 8. Application Routes
  app.use('/api/v1/setup', setupRoutes);
  app.use('/api/v1/auth', authRoutes);
  app.use('/api/v1/users', userRoutes);
  app.use('/api/v1/shops', shopRoutes);
  app.use('/api/v1/customers', customerRoutes);
  app.use('/api/v1/inventory', inventoryRoutes);
  app.use('/api/v1/lenses', lensRoutes);
  app.use('/api/v1/sales', orderRoutes);
  app.use('/api/v1/orders', orderRoutes);
  app.use('/api/v1/dashboard', dashboardRoutes);
  app.use('/api/v1/ai', aiRoutes);

  // 9. 404 Not Found Middleware
  app.use(notFoundHandler);

  // 10. Centralized Error Handling Middleware
  app.use(errorHandler);

  return app;
};

export default createApp;
