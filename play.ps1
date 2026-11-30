$ErrorActionPreference = "Stop"

$Root = $PSScriptRoot
$BackendDir = Join-Path $Root "backend"
$GodotDir = Join-Path $Root "godot_client"
$PythonExe = Join-Path $BackendDir ".venv\Scripts\python.exe"
$EnvFile = Join-Path $BackendDir ".env"

if (-not (Test-Path $PythonExe)) {
    throw "Backend Python venv not found at $PythonExe. Run 'python -m venv backend\.venv && backend\.venv\Scripts\pip install -r backend\requirements.txt' first."
}

# Resolve PostgreSQL data dir and port (respecting backend\.env if configured)
$PgPort = 5432
$PgData = Join-Path $Root ".pgdata"
if (Test-Path (Join-Path $Root ".pgdata_live")) {
    $PgData = Join-Path $Root ".pgdata_live"
    $PgPort = 5433
}
if (Test-Path $EnvFile) {
    $envText = Get-Content $EnvFile -Raw
    if ($envText -match ":(\d+)/crimson_sequence") {
        $PgPort = [int]$Matches[1]
    }
}

function Find-PgBin {
    param([string]$ExeName)
    $cmd = Get-Command $ExeName -ErrorAction SilentlyContinue
    if ($cmd) { return $cmd.Source }
    $localPg = Join-Path $env:USERPROFILE ".local\pgsql\bin\$ExeName"
    if (Test-Path $localPg) { return $localPg }
    $candidates = Get-ChildItem "C:\Program Files\PostgreSQL\*\bin\$ExeName" -ErrorAction SilentlyContinue | Sort-Object FullName -Descending
    if ($candidates.Count -gt 0) { return $candidates[0].FullName }
    return $null
}

function Test-PgListening {
    param([int]$Port)
    try {
        $client = New-Object System.Net.Sockets.TcpClient
        $iar = $client.BeginConnect("127.0.0.1", $Port, $null, $null)
        $ok = $iar.AsyncWaitHandle.WaitOne(400)
        if ($ok -and $client.Connected) {
            $client.EndConnect($iar)
            $client.Close()
            return $true
        }
        $client.Close()
    } catch {}
    return $false
}

function Find-GodotBin {
    if ($env:GODOT_BIN -and (Test-Path $env:GODOT_BIN)) { return $env:GODOT_BIN }
    $cmd = Get-Command "godot" -ErrorAction SilentlyContinue
    if ($cmd) { return $cmd.Source }
    $desktop = Get-ChildItem (Join-Path $env:USERPROFILE "Desktop\Godot*.exe") -ErrorAction SilentlyContinue | Where-Object { $_.Name -notlike "*console*" } | Select-Object -First 1
    if ($desktop) { return $desktop.FullName }
    return $null
}

$PgCtl = Find-PgBin "pg_ctl.exe"
if (-not $PgCtl) { throw "PostgreSQL pg_ctl.exe not found in PATH or C:\Program Files\PostgreSQL." }

$GodotBin = Find-GodotBin
if (-not $GodotBin) { throw "Godot 4.7 binary not found. Set GODOT_BIN or place Godot_v4.7.2-stable_win64.exe on Desktop." }

# Start PostgreSQL if needed
if (-not (Test-PgListening -Port $PgPort)) {
    $PidFile = Join-Path $PgData "postmaster.pid"
    if (Test-Path $PidFile) {
        $rawPid = (Get-Content $PidFile -First 1 -ErrorAction SilentlyContinue)
        if ($rawPid -match '^\d+$') {
            $pgProc = Get-Process -Id ([int]$rawPid) -ErrorAction SilentlyContinue
            if (-not $pgProc) {
                Remove-Item $PidFile -Force -ErrorAction SilentlyContinue
            }
        }
    }
    Write-Host "[Crimson Sequence] Starting PostgreSQL ($PgData) on port $PgPort..."
    & $PgCtl -D $PgData -o "-p $PgPort" -l (Join-Path $Root ".pg_launcher.log") start
    Start-Sleep -Seconds 2
} else {
    Write-Host "[Crimson Sequence] PostgreSQL already listening on port $PgPort."
}

# Run migrations
Push-Location $BackendDir
try {
    & $PythonExe -m alembic upgrade head
} finally {
    Pop-Location
}

# Start FastAPI backend
$BackendOut = Join-Path $Root ".uvicorn_play.out.log"
$BackendErr = Join-Path $Root ".uvicorn_play.err.log"
Write-Host "[Crimson Sequence] Launching FastAPI server on http://127.0.0.1:8000 ..."
$UvicornProc = Start-Process -FilePath $PythonExe `
    -ArgumentList @("-m", "uvicorn", "app.main:app", "--host", "127.0.0.1", "--port", "8000") `
    -WorkingDirectory $BackendDir `
    -RedirectStandardOutput $BackendOut `
    -RedirectStandardError $BackendErr `
    -WindowStyle Hidden `
    -PassThru

try {
    $healthy = $false
    for ($i = 0; $i -lt 40; $i++) {
        try {
            $resp = Invoke-RestMethod -Uri "http://127.0.0.1:8000/health" -TimeoutSec 2
            if ($resp.status -eq "ok") {
                $healthy = $true
                break
            }
        } catch {
            Start-Sleep -Milliseconds 500
        }
    }
    if (-not $healthy) {
        throw "Backend failed to become healthy within 20s. Check $BackendErr."
    }

    Write-Host "[Crimson Sequence] Launching Godot 4.7.2 Client..."
    $godotProc = Start-Process -FilePath $GodotBin -WorkingDirectory $GodotDir -PassThru -Wait
    Write-Host "[Crimson Sequence] Godot closed (exit=$($godotProc.ExitCode))."
} finally {
    if ($UvicornProc -and -not $UvicornProc.HasExited) {
        Write-Host "[Crimson Sequence] Stopping FastAPI backend (PID $($UvicornProc.Id))..."
        Stop-Process -Id $UvicornProc.Id -Force -ErrorAction SilentlyContinue
    }
}
