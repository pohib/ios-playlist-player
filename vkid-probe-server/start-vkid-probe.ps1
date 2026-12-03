$ErrorActionPreference = "Stop"
$Root = Split-Path -Parent $MyInvocation.MyCommand.Path
$Port = 8765
$LogOut = Join-Path $Root "server.stdout.log"
$LogErr = Join-Path $Root "server.stderr.log"

# Use the Python Launcher explicitly. The "python" command may be a Microsoft Store alias.
$PyCommand = Get-Command py -ErrorAction SilentlyContinue
if (-not $PyCommand) {
    throw "Python Launcher 'py' was not found. Install Python from python.org with the Python Launcher enabled."
}
$PythonExe = $PyCommand.Source
if (-not $PythonExe) { $PythonExe = $PyCommand.Name }

try {
    $ProbeOutput = & $PythonExe -3 -c "import sys; print(sys.executable)" 2>&1
    if ($LASTEXITCODE -ne 0 -or -not $ProbeOutput -or ($ProbeOutput -notmatch "python(\.exe)?$")) {
        throw "Python Launcher did not return a valid Python 3 interpreter path."
    }
    Write-Host "Using Python: $ProbeOutput" -ForegroundColor Green
}
catch {
    throw "Could not start Python 3 through 'py -3'. Details: $_"
}
if (-not (Get-Command cloudflared -ErrorAction SilentlyContinue)) { throw "cloudflared was not found in PATH. Install Cloudflare Tunnel first." }
if (Get-NetTCPConnection -LocalPort $Port -State Listen -ErrorAction SilentlyContinue) { throw "Port $Port is already in use. Stop the previous probe server." }

Remove-Item $LogOut, $LogErr -Force -ErrorAction SilentlyContinue
$PythonArgs = @($PythonPrefixArgs) + @("-u", "$Root\server.py")

$server = Start-Process -FilePath $PythonExe -ArgumentList $PythonArgs -WorkingDirectory $Root -PassThru -WindowStyle Hidden -RedirectStandardOutput $LogOut -RedirectStandardError $LogErr

Start-Sleep -Seconds 3
if ($server.HasExited) {
    Write-Host "Probe server exited during startup." -ForegroundColor Red
    Write-Host "----- Python stdout -----" -ForegroundColor Yellow
    if (Test-Path $LogOut) { Get-Content $LogOut }
    Write-Host "----- Python stderr -----" -ForegroundColor Yellow
    if (Test-Path $LogErr) { Get-Content $LogErr }
    throw "Python server failed. Logs are saved in vkid-probe-server."
}

Write-Host ""
Write-Host "VK ID Probe server is running on port $Port." -ForegroundColor Green
Write-Host "Copy the https://xxxxx.trycloudflare.com URL printed by Cloudflare." -ForegroundColor Cyan
Write-Host "Open that URL. The page displays the exact Base domain and Redirect URI." -ForegroundColor Yellow
Write-Host "Press Ctrl+C here to stop the tunnel and local server." -ForegroundColor Gray
Write-Host ""

try {
    cloudflared tunnel --url "http://127.0.0.1:$Port"
}
finally {
    if (-not $server.HasExited) { Stop-Process -Id $server.Id -Force }
    Write-Host ""
    Write-Host "Server stdout:" -ForegroundColor Yellow
    if (Test-Path $LogOut) { Get-Content $LogOut }
    Write-Host "Server stderr:" -ForegroundColor Yellow
    if (Test-Path $LogErr) { Get-Content $LogErr }
}
