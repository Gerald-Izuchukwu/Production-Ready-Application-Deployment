const request = require('supertest');
const server = require('../src/index');

afterAll((done) => {
  server.close(done);
});

describe('GET /', () => {
  it('should return 200 with app info', async () => {
    const res = await request(server).get('/');
    expect(res.statusCode).toBe(200);
    expect(res.body).toHaveProperty('message', 'DevOps Challenge API');
    expect(res.body).toHaveProperty('version');
    expect(res.body).toHaveProperty('hostname');
  });
});

describe('GET /health', () => {
  it('should return 200 with healthy status', async () => {
    const res = await request(server).get('/health');
    expect(res.statusCode).toBe(200);
    expect(res.body.status).toBe('healthy');
    expect(res.body).toHaveProperty('timestamp');
    expect(res.body).toHaveProperty('uptime');
  });
});

describe('GET /info', () => {
  it('should return system info', async () => {
    const res = await request(server).get('/info');
    expect(res.statusCode).toBe(200);
    expect(res.body).toHaveProperty('node');
    expect(res.body).toHaveProperty('platform');
    expect(res.body).toHaveProperty('cpus');
  });
});

describe('GET /nonexistent', () => {
  it('should return 404 for unknown routes', async () => {
    const res = await request(server).get('/nonexistent');
    expect(res.statusCode).toBe(404);
    expect(res.body).toHaveProperty('error', 'Route not found');
  });
});
