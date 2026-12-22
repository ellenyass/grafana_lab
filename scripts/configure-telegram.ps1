# Configura TELEGRAM_BOT_TOKEN e TELEGRAM_CHAT_ID no arquivo .env
# Execute na pasta raiz do projeto:  .\scripts\configure-telegram.ps1

$ErrorActionPreference = "Stop"
$root = Split-Path -Parent (Split-Path -Parent $MyInvocation.MyCommand.Path)
$envFile = Join-Path $root ".env"

Write-Host ""
Write-Host "=== Telegram para alertas do Grafana ===" -ForegroundColor Cyan
Write-Host ""
Write-Host "1) Abra o Telegram e procure @BotFather"
Write-Host "2) Envie: /newbot"
Write-Host "3) Escolha um nome e um username terminado em 'bot'"
Write-Host "4) Copie o TOKEN que o BotFather enviar"
Write-Host ""
Write-Host "5) Abra o SEU bot no Telegram, clique Iniciar e mande uma mensagem (ex: teste)"
Write-Host ""

$token = Read-Host "Cole aqui o BOT TOKEN (ou Enter para sair)"
if ([string]::IsNullOrWhiteSpace($token)) {
    Write-Host "Nenhum token informado. O .env continua vazio." -ForegroundColor Yellow
    exit 0
}

$token = $token.Trim()
$updatesUrl = "https://api.telegram.org/bot$token/getUpdates"

Write-Host ""
Write-Host "Buscando Chat ID em getUpdates..." -ForegroundColor Cyan

try {
    $response = Invoke-RestMethod -Uri $updatesUrl -Method Get
} catch {
    Write-Host "Erro ao chamar a API do Telegram. Confira o token." -ForegroundColor Red
    Write-Host $_.Exception.Message
    exit 1
}

$chatId = $null
if ($response.ok -and $response.result.Count -gt 0) {
    $last = $response.result[-1]
    if ($last.message.chat.id) {
        $chatId = $last.message.chat.id
    } elseif ($last.my_chat_member.chat.id) {
        $chatId = $last.my_chat_member.chat.id
    }
}

if (-not $chatId) {
    Write-Host ""
    Write-Host "result vazio ou sem chat.id." -ForegroundColor Yellow
    Write-Host "Abra o bot, envie /start ou 'teste' e pressione Enter aqui para tentar de novo."
    Read-Host "Quando tiver enviado a mensagem, pressione Enter"
    try {
        $response = Invoke-RestMethod -Uri $updatesUrl -Method Get
        if ($response.result.Count -gt 0 -and $response.result[-1].message.chat.id) {
            $chatId = $response.result[-1].message.chat.id
        }
    } catch {
        Write-Host "Erro na segunda tentativa." -ForegroundColor Red
        exit 1
    }
}

if (-not $chatId) {
    Write-Host ""
    Write-Host "Ainda não achei o Chat ID. Abra no navegador:" -ForegroundColor Yellow
    Write-Host "  $updatesUrl"
    Write-Host "Copie o numero do campo chat -> id e cole abaixo."
    $chatId = Read-Host "Chat ID"
}

if ([string]::IsNullOrWhiteSpace($chatId)) {
    Write-Host "Chat ID obrigatorio." -ForegroundColor Red
    exit 1
}

$content = @"
# Gerado por scripts/configure-telegram.ps1 em $(Get-Date -Format "yyyy-MM-dd HH:mm")
TELEGRAM_BOT_TOKEN=$token
TELEGRAM_CHAT_ID=$chatId
"@

Set-Content -Path $envFile -Value $content -Encoding UTF8

Write-Host ""
Write-Host "Arquivo .env atualizado em:" $envFile -ForegroundColor Green
Write-Host "Chat ID usado: $chatId"
Write-Host ""
Write-Host "Reiniciando Grafana para aplicar o Contact Point Telegram..." -ForegroundColor Cyan

$docker = "${env:ProgramFiles}\Docker\Docker\resources\bin\docker.exe"
if (-not (Test-Path $docker)) {
    $docker = "docker"
}

Push-Location $root
& $docker compose up -d grafana
Pop-Location

Write-Host ""
Write-Host "Pronto. No Grafana: Alerting -> Contact points -> Telegram Monitor -> Test" -ForegroundColor Green
Write-Host ""