const { performance } = require('node:perf_hooks');

const origin = new URL(process.env.OS10_LOAD_ORIGIN ?? 'http://127.0.0.1:3500');
if (!['127.0.0.1', 'localhost', '[::1]'].includes(origin.hostname)) {
  throw new Error('Use an isolated loopback backend for this benchmark.');
}
const path = process.env.OS10_LOAD_PATH ?? '/api/v1/health/ready';
if (!path.startsWith('/api/v1/') || path.startsWith('//')) throw new Error('Invalid request path');
const concurrency = 100;
const count = 1000;
const timings = [];
let failures = 0;
const began = performance.now();
const startCpu = process.cpuUsage();

async function worker(index) {
  for (let request = index; request < count; request += concurrency) {
    const start = performance.now();
    try {
      const signed = process.env.OS10_LOAD_TOKEN;
      const response = await fetch(new URL(path, origin), {
        headers: signed ? { authorization: `Bearer ${signed}` } : undefined,
        signal: AbortSignal.timeout(5000),
      });
      await response.arrayBuffer();
      if (!response.ok) failures++;
    } catch {
      failures++;
    } finally {
      timings.push(performance.now() - start);
    }
  }
}

Promise.all(Array.from({ length: concurrency }, (_, index) => worker(index))).then(() => {
  timings.sort((a, b) => a - b);
  const percentile = (fraction) => Number(timings[Math.ceil(count * fraction) - 1].toFixed(2));
  console.log(JSON.stringify({
    path, concurrency, count, failures, p50_ms: percentile(0.50), p95_ms: percentile(0.95),
    p99_ms: percentile(0.99), wall_ms: Math.round(performance.now() - began),
    generator_cpu_us: process.cpuUsage(startCpu), generator_rss_bytes: process.memoryUsage().rss,
  }));
  process.exitCode = failures === 0 ? 0 : 1;
});
