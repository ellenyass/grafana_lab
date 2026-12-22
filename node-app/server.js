const express = require("express");
const fs = require("fs");
const path = require("path");
const client = require("prom-client");

const PORT = Number(process.env.PORT) || 8080;
const LOG_FILE = path.join(__dirname, "logs", "app.log");

fs.mkdirSync(path.dirname(LOG_FILE), { recursive: true });

const register = new client.Registry();
client.collectDefaultMetrics({ register, prefix: "node_" });

const httpRequestsTotal = new client.Counter({
  name: "http_requests_total",
  help: "Total de requisições HTTP",
  labelNames: ["method", "route", "status"],
  registers: [register],
});

const httpRequestDuration = new client.Histogram({
  name: "http_request_duration_seconds",
  help: "Duração das requisições HTTP em segundos",
  labelNames: ["method", "route", "status"],
  buckets: [0.005, 0.01, 0.025, 0.05, 0.1, 0.25, 0.5, 1, 2],
  registers: [register],
});

const appErrorsTotal = new client.Counter({
  name: "app_errors_total",
  help: "Erros simulados da aplicação",
  labelNames: ["type"],
  registers: [register],
});

const activeSimulations = new client.Gauge({
  name: "app_active_simulations",
  help: "Simulações de carga ativas",
  registers: [register],
});

function writeLog(level, message, meta = {}) {
  const line = `time="${new Date().toISOString()}" level="${level}" message="${message.replace(/"/g, "'")}" ${Object.entries(meta)
    .map(([k, v]) => `${k}="${String(v).replace(/"/g, "'")}"`)
    .join(" ")}\n`;
  fs.appendFileSync(LOG_FILE, line);
  console.log(line.trim());
}

const app = express();

app.use((req, res, next) => {
  const start = process.hrtime.bigint();
  res.on("finish", () => {
    const route = req.route?.path || req.path;
    const status = String(res.statusCode);
    const labels = { method: req.method, route, status };
    httpRequestsTotal.inc(labels);
    const seconds = Number(process.hrtime.bigint() - start) / 1e9;
    httpRequestDuration.observe(labels, seconds);
    writeLog("INFO", "request_handled", {
      method: req.method,
      route,
      status,
      duration_ms: Math.round(seconds * 1000),
    });
  });
  next();
});

app.get("/", (_req, res) => {
  res.type("html").send(`<!DOCTYPE html>
<html lang="pt-BR"><head><meta charset="utf-8"><title>Lab Node + Prometheus</title></head>
<body>
  <h1>Laboratório — Node.js + Prometheus + Grafana</h1>
  <p>Gere tráfego para alimentar métricas e logs:</p>
  <ul>
    <li><a href="/api/health">/api/health</a></li>
    <li><a href="/api/work?items=5">/api/work?items=5</a></li>
    <li><a href="/api/fail">/api/fail</a> (simula erro HTTP 500)</li>
    <li><a href="/api/load?seconds=30">/api/load?seconds=30</a></li>
    <li><a href="/metrics">/metrics</a> (Prometheus)</li>
  </ul>
</body></html>`);
});

app.get("/api/health", (_req, res) => {
  res.json({ status: "ok", uptime: process.uptime() });
});

app.get("/api/work", (req, res) => {
  const items = Math.min(Number(req.query.items) || 3, 50);
  const results = Array.from({ length: items }, (_, i) => ({
    id: i + 1,
    processed: Math.random() > 0.1,
  }));
  const failures = results.filter((r) => !r.processed).length;
  if (failures > 0) {
    appErrorsTotal.inc({ type: "processing" }, failures);
    writeLog("WARNING", "partial_processing_failure", { failures, items });
  }
  res.json({ items, failures, results });
});

app.get("/api/fail", (_req, res) => {
  appErrorsTotal.inc({ type: "http_500" });
  writeLog("ERROR", "simulated_server_error", { route: "/api/fail" });
  res.status(500).json({ error: "falha simulada para testes de alerta" });
});

app.get("/api/load", (req, res) => {
  const seconds = Math.min(Number(req.query.seconds) || 10, 120);
  activeSimulations.set(seconds);
  writeLog("INFO", "load_simulation_started", { seconds });
  res.json({ message: `Carga simulada por ${seconds}s`, tip: "Chame /api/work várias vezes durante o período." });
  setTimeout(() => {
    activeSimulations.set(0);
    writeLog("INFO", "load_simulation_finished", { seconds });
  }, seconds * 1000);
});

app.get("/metrics", async (_req, res) => {
  res.set("Content-Type", register.contentType);
  res.end(await register.metrics());
});

app.listen(PORT, () => {
  writeLog("INFO", "server_started", { port: PORT });
});