# Registro da atividade — Grafana Lab (Carnivorous Green House)

**Data:** 22/12/2025  
**Repositório:** `grafana_lab`

Este documento atende aos itens 1 a 5 do enunciado (`ATIVIDADE.txt`): configuração Docker, testes dos serviços, consultas no Grafana e evidências para anexar na entrega.

---

## 1. Configuração do Dockerfile

Arquivo: `Dockerfile`

| Etapa | Conteúdo | Finalidade |
|-------|----------|------------|
| `FROM python:3.12-alpine` | Imagem oficial Python 3.12 em Alpine Linux | Alinha com o README do projeto; imagem pequena |
| `WORKDIR /app` | Diretório de trabalho no container | Padroniza caminhos para `COPY` e `CMD` |
| `RUN apk add gcc musl-dev python3-dev` | Pacotes de build no Alpine | Compilação de dependências Python (ex.: SQLAlchemy) |
| `COPY requirements.txt` + `pip install` | Instala dependências antes do código | Aproveita cache de camadas do Docker |
| `COPY . .` | Copia a aplicação Flask, templates e static | Imagem autocontida |
| `RUN mkdir -p logs` | Garante pasta de logs | `app.py` grava em `./logs/app.log` |
| `EXPOSE 5005` | Documenta a porta | Mesma porta usada em `socketio.run(..., port=5005)` |
| `CMD ["python", "app.py"]` | Processo principal do container | Inicia a aplicação ao subir o serviço |

**Trecho final configurado:**

```dockerfile
FROM python:3.12-alpine
WORKDIR /app
RUN apk add --no-cache gcc musl-dev python3-dev
COPY requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt
COPY . .
RUN mkdir -p logs
EXPOSE 5005
CMD ["python", "app.py"]
```

---

## 2. Configuração do docker-compose

Arquivo: `docker-compose.yml`

### Visão geral da arquitetura

```text
Flask (carnivorous-garden:5005)
        │ escreve logs/app.log (volume ./logs)
        ▼
Grafana Alloy (:12345) ──push──► Loki (:3100)
                                        ▲
Grafana (:3000) ──── consulta ──────────┘
```

Todos os serviços usam a rede bridge `loki` para resolução DNS interna (`http://loki:3100`).

### Serviço `carnivorous-garden`

- **build:** `context: .`, `dockerfile: Dockerfile`
- **container_name:** `carnivorous-garden`
- **ports:** `5005:5005` (app no host)
- **volumes:** `./logs:/app/logs` — compartilha o arquivo de log com o Alloy
- **restart:** `unless-stopped`

### Serviço `alloy`

- **image:** `grafana/alloy:latest`
- **ports:** `12345:12345` (UI de administração)
- **volumes:**
  - `./alloy-config.alloy` → `/etc/alloy/config.alloy`
  - `./logs` → `/tmp/app-logs` (caminho esperado em `alloy-config.alloy`: `/tmp/app-logs/app.log`)
- **depends_on:** `carnivorous-garden`, `loki`
- **command:** `run --server.http.listen-addr=0.0.0.0:12345 ...`

### Serviço `loki`

- **image:** `grafana/loki:3.0.0`
- **ports:** `3100:3100`
- **volumes:** `./loki-config.yaml` → `/etc/loki/local-config.yaml`
- **command:** `-config.file=/etc/loki/local-config.yaml`

### Serviço `grafana`

- **image:** `grafana/grafana:latest`
- **ports:** `3000:3000`
- **environment:** acesso anônimo com papel **Admin** (somente laboratório)
- **entrypoint (Shell + heredoc):** cria automaticamente o datasource Loki:

```yaml
apiVersion: 1
datasources:
  - name: Loki
    type: loki
    access: proxy
    url: http://loki:3100
    isDefault: true
```

- **depends_on:** `loki`

---

## 3. Teste de execução dos serviços

### Pré-requisitos

- [Docker Desktop](https://www.docker.com/products/docker-desktop/) em execução (Engine ativo).
- Portas livres: **5005**, **3000**, **3100**, **12345**.

### Comandos utilizados

Na pasta do projeto:

```powershell
cd c:\Users\caval\dev\grafana\grafana_lab
docker compose up -d --build
docker compose ps
```

### Resultado esperado — `docker compose ps`

| NAME | STATUS | PORTAS |
|------|--------|--------|
| carnivorous-garden | running | 0.0.0.0:5005->5005/tcp |
| grafana_lab-alloy-1 (ou similar) | running | 0.0.0.0:12345->12345/tcp |
| grafana_lab-loki-1 | running | 0.0.0.0:3100->3100/tcp |
| grafana_lab-grafana-1 | running | 0.0.0.0:3000->3000/tcp |

### Checklist de testes (preencher com prints na entrega)

| # | Teste | URL / comando | Critério de sucesso | Evidência (anexar) |
|---|--------|---------------|---------------------|--------------------|
| 1 | Containers Docker | `docker compose ps` | 4 serviços **running** | Print do terminal |
| 2 | App Python | http://localhost:5005 | Página da estufa carrega | Print do navegador |
| 3 | Grafana | http://localhost:3000 | Interface abre sem login (lab) | Print do home Grafana |
| 4 | Loki via Grafana | Explore → datasource **Loki** → Run query | Retorna linhas de log | Print do Explore |
| 5 | Alloy | http://localhost:12345 | UI do Alloy responde | Print (opcional) |
| 6 | Loki direto | `curl http://localhost:3100/ready` | HTTP 200 / corpo `ready` | Print ou texto do terminal |

### Gerar tráfego e logs na aplicação

1. Abra http://localhost:5005  
2. Cadastre usuário / faça login  
3. Cadastre plantas e use a simulação  
4. (Opcional) Ative o **modo de falhas** para gerar logs `level="ERROR"`  

Verifique o arquivo local:

```powershell
Get-Content .\logs\app.log -Tail 20
```

### Observação sobre este ambiente de edição

Durante a configuração nesta máquina, o comando `docker` **não estava disponível no PATH** (Docker Desktop não instalado ou Engine parado). As configurações dos arquivos foram concluídas; execute os comandos acima na sua estação com Docker ativo e anexe os prints na atividade.

### Logs em caso de falha

```powershell
docker compose logs carnivorous-garden
docker compose logs alloy
docker compose logs loki
docker compose logs grafana
```

---

## 4. Consultas no Grafana (mínimo 3)

No Grafana: **Menu → Explore** → datasource **Loki** → cole a consulta → **Run query** → intervalo de tempo **Last 15 minutes** ou **Last 1 hour**.

### Consulta 1 — Todos os logs do arquivo da aplicação

**LogQL:**

```logql
{filename="/tmp/app-logs/app.log"}
```

**Objetivo:** validar que o Alloy enviou os registros do `app.log` ao Loki.

---

### Consulta 2 — Filtrar apenas erros

**LogQL:**

```logql
{level="ERROR"}
```

**Objetivo:** usar o label `level` criado pelo pipeline no `alloy-config.alloy` (stage `logfmt` + `labels`). Ative o modo de falhas na app se não houver linhas ERROR.

---

### Consulta 3 — Busca textual em mensagens

**LogQL:**

```logql
{filename="/tmp/app-logs/app.log"} |= "login"
```

**Objetivo:** demonstrar filtro por conteúdo (`|=`) em eventos relacionados a autenticação ou navegação (ajuste a palavra-chave conforme as mensagens no seu `app.log`).

**Alternativa (contagem por nível):**

```logql
sum by (level) (count_over_time({filename="/tmp/app-logs/app.log"}[5m]))
```

**Objetivo:** visualizar volume de logs por nível (INFO, WARNING, ERROR) nos últimos 5 minutos.

---

### Tabela para anexar na atividade

| Consulta | LogQL | O que foi observado (preencher) |
|----------|-------|----------------------------------|
| 1 | `{filename="/tmp/app-logs/app.log"}` | |
| 2 | `{level="ERROR"}` | |
| 3 | `{filename="/tmp/app-logs/app.log"} \|= "login"` | |

Anexe **um print por consulta** mostrando a query e o painel de resultados.

---

## 5. Evidências sugeridas para o anexo

1. **Dockerfile** e **docker-compose.yml** (já no repositório; ou PDF/export).  
2. Print de `docker compose ps` com os 4 containers.  
3. Print de http://localhost:5005 (aplicação).  
4. Print de http://localhost:3000 (Grafana).  
5. Três prints do **Explore** com as consultas da seção 4.  
6. (Opcional) Trecho de `logs/app.log` mostrando formato logfmt (`level="INFO"` etc.).

---

## Encerramento / limpeza

```powershell
docker compose stop
# ou remover containers e rede:
docker compose down
```

---

## Referência rápida de arquivos do projeto

| Arquivo | Função |
|---------|--------|
| `app.py` | Flask + logs em `logs/app.log` |
| `alloy-config.alloy` | Coleta, labels e envio ao Loki |
| `loki-config.yaml` | Configuração do servidor Loki |
| `requirements.txt` | Dependências Python |
| `README.md` | Documentação completa do laboratório |