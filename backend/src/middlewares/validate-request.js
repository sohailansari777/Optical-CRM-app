import { ZodError } from 'zod';
import { sendError } from '../utils/response.js';

/**
 * OptiManager Request Validation Middleware Factory
 * Validates request body, query, or params against a Zod schema.
 * 
 * @param {import('zod').ZodSchema} schema - Zod schema to validate against
 * @param {'body' | 'query' | 'params'} source - Target request property (default 'body')
 */
export const validateRequest = (schema, source = 'body') => {
  return async (req, res, next) => {
    try {
      const validated = await schema.parseAsync(req[source]);
      req[source] = validated;
      next();
    } catch (error) {
      if (error instanceof ZodError) {
        const details = error.issues.map((issue) => ({
          field: issue.path.join('.'),
          message: issue.message,
          code: issue.code,
        }));

        return sendError(
          res,
          400,
          'VALIDATION_ERROR',
          'Please verify your input fields.',
          details
        );
      }
      next(error);
    }
  };
};

export default validateRequest;
