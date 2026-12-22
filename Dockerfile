# Imagem base Python 3.12 sobre Alpine (leve)
FROM python:3.12-alpine

WORKDIR /app

# Dependências de compilação para pacotes Python com extensões nativas
RUN apk add --no-cache \
    gcc \
    musl-dev \
    python3-dev

COPY requirements.txt .

RUN pip install --no-cache-dir -r requirements.txt

COPY . .

RUN mkdir -p logs

EXPOSE 5005

CMD ["python", "app.py"]