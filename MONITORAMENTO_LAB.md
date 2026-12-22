# Laboratório — Node.js, Prometheus, Grafana e alertas Telegram

## Arquitetura (3 serviços)

```text
Node.js (node-app:8080)
   │ logs → ./logs/app.log
   │ métricas → GET /metrics (HTTP)
   ▼
Prometheus (:9090) — scrape HTTP a cada 15s
   ▼
Grafana (:3000) — 4 dashboards + regras de alerta
   ▼
Telegram — Contact Point "Telegram Monitor" (via .env)
```

| Serviço | URL | Função |
|---------|-----|--------|
| **node-app** | http://localhost:8080 | Estudo de caso: logs + métricas Prometheus |
| **Prometheus** | http://localhost:9090 | Coleta métricas via HTTP/HTTPS (`/metrics`) |
| **Grafana** | http://localhost:3000 | Dashboards, Explore e alertas |

Stack Loki/Flask anterior: `docker compose -f docker-compose.loki.yml up -d`

---

## Subir o ambiente

```powershell
cd c:\Users\caval\dev\grafana\grafana_lab
docker compose down
docker compose up -d --build
docker compose ps
```

### Telegram (material de apoio)

1. Crie o bot com **@BotFather** (`/newbot`) e copie o **token**.
2. Envie `/start` e uma mensagem ao bot.
3. Abra `https://api.telegram.org/bot<SEU_TOKEN>/getUpdates` e copie `chat.id`.
4. Crie o arquivo `.env` na raiz do projeto:

```env
TELEGRAM_BOT_TOKEN=123456:ABC...
TELEGRAM_CHAT_ID=123456789
```

5. Reinicie o Grafana: `docker compose up -d grafana`
6. No Grafana: **Alerting → Contact points → Telegram Monitor → Test**

Regras provisionadas usam métricas Prometheus; a política padrão envia para **Telegram Monitor** quando o `.env` está preenchido.

---

## Análise de logs

Arquivo: `logs/app.log` (formato chave=valor, nível `INFO` / `WARNING` / `ERROR`).

| Evento | Origem | Uso no lab |
|--------|--------|------------|
| `server_started` | subida da API | Validar app no container |
| `request_handled` | cada HTTP | Correlacionar com dashboards HTTP |
| `partial_processing_failure` | `/api/work` | Métrica `app_errors_total{type="processing"}` |
| `simulated_server_error` | `/api/fail` | HTTP 500 + alerta de taxa 5xx |
| `load_simulation_*` | `/api/load` | Gauge `app_active_simulations` |

Gerar tráfego de teste:

```powershell
1..20 | ForEach-Object { Invoke-WebRequest "http://localhost:8080/api/work?items=10" -UseBasicParsing | Out-Null }
1..10 | ForEach-Object { try { Invoke-WebRequest "http://localhost:8080/api/fail" -UseBasicParsing } catch {} }
Get-Content .\logs\app.log -Tail 30
```

No Prometheus (http://localhost:9090/targets): job `node-lab-app` deve estar **UP**.

---

## Quatro dashboards (pasta Grafana **Laboratorio**)

| # | Título | UID | Conteúdo principal |
|---|--------|-----|-------------------|
| 1 | Lab 01 — Visão HTTP | `lab-http-overview` | Taxa total, por status e por rota |
| 2 | Lab 02 — Latência HTTP | `lab-latency` | p50/p95/p99 e média por rota |
| 3 | Lab 03 — Erros e falhas | `lab-errors` | Taxa 5xx, `app_errors_total`, carga ativa |
| 4 | Lab 04 — Processo Node.js | `lab-node-process` | CPU, memória RSS, heap, event loop |

Provisionados em `grafana/provisioning/dashboards/json/`.

---

## Alertas

| Regra | Condição (resumo) | For | Objetivo |
|-------|-------------------|-----|----------|
| Alta taxa de erros HTTP 5xx | `sum(rate(http_requests_total{status=~"5.."}[5m])) > 0.05` | 2m | Disparar após chamadas a `/api/fail` |
| Picos de erros da aplicação | `sum(increase(app_errors_total[5m])) > 5` | 1m | Falhas em processamento |

**Validar alerta:** gere várias falhas 5xx, aguarde estado **Pending → Firing** em **Alerting → Alert rules**, confirme mensagem no Telegram e depois pare as falhas para testar resolução.

---

## Checklist (guia Telegram)

- [ ] Bot criado no BotFather  
- [ ] Token e Chat ID no `.env`  
- [ ] Contact Point **Telegram Monitor** com teste OK  
- [ ] Política apontando para Telegram (automática com `.env`)  
- [ ] Quatro dashboards visíveis  
- [ ] Alerta real recebido ao provocar 5xx  

---

## Comandos úteis

```powershell
docker compose logs -f node-app
docker compose logs -f prometheus
docker compose logs -f grafana
docker compose down
```