import env from './config/env.js';
import logger from './config/logger.js';
import { connectDatabase, disconnectDatabase } from './config/database.js';
import { createApp } from './app.js';

const startServer = async () => {
  try {
    // 1. Establish database connection before accepting traffic
    await connectDatabase();

    // 2. Initialize Express application
    const app = createApp();

    const server = app.listen(env.PORT, () => {
      logger.info(
        `🚀 OptiManager Server running in [${env.NODE_ENV}] mode on port ${env.PORT}`
      );
    });

    // 3. Graceful shutdown handler
    const gracefulShutdown = async (signal) => {
      logger.info(`Received ${signal}. Starting graceful shutdown...`);

      server.close(async () => {
        logger.info('HTTP server closed. Finishing pending requests.');
        try {
          await disconnectDatabase();
          logger.info('Shutdown complete.');
          process.exit(0);
        } catch (err) {
          logger.error({ err: err.message }, 'Error occurred during database disconnection.');
          process.exit(1);
        }
      });

      // Force shutdown if cleanup takes too long
      setTimeout(() => {
        logger.error('Graceful shutdown timed out. Forcing process exit.');
        process.exit(1);
      }, 10000).unref();
    };

    process.on('SIGTERM', () => gracefulShutdown('SIGTERM'));
    process.on('SIGINT', () => gracefulShutdown('SIGINT'));

    process.on('unhandledRejection', (reason) => {
      logger.error({ err: reason }, 'Unhandled Promise Rejection detected');
    });

    process.on('uncaughtException', (err) => {
      logger.fatal({ err: err.message, stack: err.stack }, 'Uncaught Exception detected. Shutting down.');
      process.exit(1);
    });
  } catch (error) {
    logger.fatal(
      { err: error.message },
      '❌ Fatal server bootstrap error. Express server not started.'
    );
    process.exit(1);
  }
};

startServer();
