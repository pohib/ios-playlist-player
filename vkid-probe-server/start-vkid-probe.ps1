$ErrorActionPreference = "Stop"
$Root = Split-Path -Parent $MyInvocation.MyCommand.Path
$Port = 8765
$LogOut = Join-Path $Root "server.stdout.log"
$LogErr = Join-Path $Root "server.stderr.log"

# Prefer a working Python interpreter over the Microsoft Store execution alias.
$PythonExe = $null
$PythonPrefixArgs = @()
$Candidates = @(
    @{ Command = "py"; Prefix = @("-3") },
    @{ Command = "python"; Prefix = @() },
    @{ Command = "python3"; Prefix = @() }
)

foreach ($Candidate in $Candidates) {
    $Command = Get-Command $Candidate.Command -ErrorAction SilentlyContinue
    if (-not $Command) { continue }

    try {
        $ProbeArgs = @($Candidate.Prefix) + @("-c", "import sys; print(sys.executable)")
        $ProbeOutput = & $Command.Source @ProbeArgs 2>&1
        if ($LASTEXITCODE -eq 0 -and $ProbeOutput -match "python(\.exe)?$") {
            $PythonExe = $Command.Source
            $PythonPrefixArgs = @($Candidate.Prefix)
            Write-Host "Using Python: $ProbeOutput" -ForegroundColor Green
            break
        }
    }
    catch {
        # Try the next candidate.
    }
}

if (-not $PythonExe) {
    throw "A working Python 3 interpreter was not found. Install Python 3 and ensure the 'py' launcher or 'python' is available in PATH."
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
