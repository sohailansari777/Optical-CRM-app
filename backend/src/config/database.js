import mongoose from 'mongoose';
import env from './env.js';
import logger from './logger.js';

/**
 * Sanitizes MongoDB connection URI for safe logging (removes user:pass credentials)
 * @param {string} uri
 * @returns {string} Sanitized URI
 */
export const sanitizeMongoUri = (uri) => {
  if (!uri) return '';
  return uri.replace(/\/\/(.*?)@/, '//*****:*****@');
};

/**
 * Connect to dedicated MongoDB instance
 */
export const connectDatabase = async () => {
  const uri = env.MONGODB_URI;
  const safeUri = sanitizeMongoUri(uri);

  try {
    logger.info({ uri: safeUri }, 'Connecting to dedicated MongoDB instance...');

    // Recommended Mongoose connection options
    await mongoose.connect(uri, {
      serverSelectionTimeoutMS: 15000,
      connectTimeoutMS: 20000,
      maxPoolSize: 20,
      minPoolSize: 2,
    });

    logger.info('✅ Successfully connected to MongoDB database');

    // Ensure customer collection indexes have proper partialFilterExpression
    try {
      const { migrateCustomerIndexes } = await import('../../scripts/migrate-customer-indexes.js');
      await migrateCustomerIndexes();
    } catch (idxErr) {
      logger.warn({ err: idxErr.message }, 'Notice during customer index verification');
    }
  } catch (error) {
    logger.error({ err: error.message }, '❌ Failed to connect to MongoDB');
    throw error;
  }
};

/**
 * Check if MongoDB connection is active and healthy
 * readyState: 0 = disconnected, 1 = connected, 2 = connecting, 3 = disconnecting
 * @returns {boolean}
 */
export const isDatabaseConnected = () => {
  return mongoose.connection.readyState === 1;
};

/**
 * Gracefully close MongoDB connection
 */
export const disconnectDatabase = async () => {
  if (mongoose.connection.readyState !== 0) {
    logger.info('Closing MongoDB connection...');
    await mongoose.disconnect();
    logger.info('MongoDB connection closed.');
  }
};

// Listen to connection lifecycle events
mongoose.connection.on('disconnected', () => {
  logger.warn('MongoDB connection lost / disconnected.');
});

mongoose.connection.on('reconnected', () => {
  logger.info('MongoDB connection re-established.');
});

mongoose.connection.on('error', (err) => {
  logger.error({ err: err.message }, 'MongoDB connection error occurred.');
});

export default {
  connectDatabase,
  disconnectDatabase,
  isDatabaseConnected,
  sanitizeMongoUri,
};
