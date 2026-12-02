$ErrorActionPreference = "Stop"
$Root = Split-Path -Parent $MyInvocation.MyCommand.Path
$Port = 8765

if (-not (Get-Command python -ErrorAction SilentlyContinue)) {
    throw "Python 3 не найден. Установи Python 3 и добавь его в PATH."
}
if (-not (Get-Command cloudflared -ErrorAction SilentlyContinue)) {
    throw "cloudflared не найден в PATH. Установи Cloudflare Tunnel (cloudflared) и повтори запуск."
}
if (Get-NetTCPConnection -LocalPort $Port -State Listen -ErrorAction SilentlyContinue) {
    throw "Порт $Port уже занят. Останови предыдущий VK ID Probe."
}

$server = Start-Process -FilePath "python" -ArgumentList @("$Root\server.py") -WorkingDirectory $Root -PassThru -WindowStyle Minimized
Start-Sleep -Seconds 2
if ($server.HasExited) { throw "Локальный сервер завершился. Проверь Python и server.py." }

Write-Host ""
Write-Host "Скопируй URL вида https://xxxxx.trycloudflare.com из вывода Cloudflare." -ForegroundColor Cyan
Write-Host "Открой этот URL: страница покажет точные Базовый домен и Redirect URI." -ForegroundColor Yellow
Write-Host "Остановить стенд: Ctrl+C в этом окне." -ForegroundColor Gray
Write-Host ""

try {
    cloudflared tunnel --url "http://127.0.0.1:$Port"
}
finally {
    if (-not $server.HasExited) { Stop-Process -Id $server.Id -Force }
}
