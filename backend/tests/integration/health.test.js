import { describe, it, expect, beforeAll, afterAll } from 'vitest';
import request from 'supertest';
import mongoose from 'mongoose';
import { createApp } from '../../src/app.js';
import { connectTestDatabase, closeTestDatabase } from '../setup.js';

describe('Health and Readiness Endpoints', () => {
  let app;

  beforeAll(async () => {
    await connectTestDatabase();
    app = createApp();
  });

  afterAll(async () => {
    await closeTestDatabase();
  });

  it('GET /api/v1/health should report application liveness', async () => {
    const res = await request(app).get('/api/v1/health');

    expect(res.status).toBe(200);
    expect(res.body.success).toBe(true);
    expect(res.body.data.status).toBe('UP');
    expect(res.body.data.service).toBe('OptiManager Backend');
    expect(typeof res.body.data.uptime).toBe('number');
  });

  it('GET /api/v1/ready should report database readiness when connected', async () => {
    const res = await request(app).get('/api/v1/ready');

    expect(res.status).toBe(200);
    expect(res.body.success).toBe(true);
    expect(res.body.data.status).toBe('READY');
    expect(res.body.data.checks.database).toBe('UP');
    expect(res.body.data.checks.application).toBe('UP');

    // Security check: Must never expose credentials or internal connection strings
    const responseString = JSON.stringify(res.body);
    expect(responseString).not.toContain('mongodb');
    expect(responseString).not.toContain('password');
  });
});
