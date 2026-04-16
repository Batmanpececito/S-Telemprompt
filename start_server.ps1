# Teleprompter Pro - Robust Static Web Server
# This version handles firewall rules and supports global listening (requires Admin)

$port = 8080

# 1. Check for Admin Rights
$currentPrincipal = New-Object Security.Principal.WindowsPrincipal([Security.Principal.WindowsIdentity]::GetCurrent())
$isAdmin = $currentPrincipal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)

if (!$isAdmin) {
    Write-Host "=========================================================" -ForegroundColor Yellow
    Write-Host "AVISO: NO ERES ADMINISTRADOR" -ForegroundColor Red
    Write-Host "El servidor podra fallar al conectar con el telfono." -ForegroundColor Yellow
    Write-Host "Por favor, cierra esto e inicia PowerShell como Administrador."
    Write-Host "=========================================================" -ForegroundColor Yellow
    Write-Host ""
} else {
    # 2. Add Firewall Rule (Only if Admin)
    Write-Host "Verificando reglas de Firewall..." -ForegroundColor Cyan
    $ruleName = "TeleprompterPort8080"
    $existingRule = Get-NetFirewallRule -DisplayName $ruleName -ErrorAction SilentlyContinue
    if (!$existingRule) {
        New-NetFirewallRule -DisplayName $ruleName -Direction Inbound -LocalPort $port -Protocol TCP -Action Allow -Description "Allow Teleprompter Phone Connection" | Out-Null
        Write-Host "Regla de Firewall creada con xito." -ForegroundColor Green
    } else {
        Write-Host "La regla de Firewall ya existe." -ForegroundColor Green
    }
}

# 3. Detect IP (Prioritize 192.x, 10.x, or 172.x)
$ips = Get-NetIPAddress -AddressFamily IPv4 | Where-Object { 
    $_.IPAddress -notlike "127.*" -and 
    $_.IPAddress -notlike "169.254.*" -and 
    ($_.InterfaceAlias -like "*Wi-Fi*" -or $_.InterfaceAlias -like "*Ethernet*") 
}
$localIp = ($ips | Select-Object -First 1).IPAddress
if (!$localIp) { $localIp = (Get-NetIPAddress -AddressFamily IPv4 -IPAddress "192.*" | Select-Object -First 1).IPAddress }
if (!$localIp) { $localIp = "localhost" }

# Save IP for the web app to use in QR
Set-Content (Join-Path $PSScriptRoot "js\config.js") -Value "window.LOCAL_IP = '$localIp';"

$listener = New-Object System.Net.HttpListener

# 4. Listen on all interfaces (requires Admin for +:port)
try {
    if ($isAdmin) {
        $listener.Prefixes.Add("http://+:${port}/")
    } else {
        $listener.Prefixes.Add("http://localhost:${port}/")
        $listener.Prefixes.Add("http://${localIp}:${port}/")
    }

    $listener.Start()
    Write-Host "=========================================================" -ForegroundColor Cyan
    Write-Host "SERVIDOR TELEPROMPTER EN LNEA" -ForegroundColor Green
    Write-Host "=========================================================" -ForegroundColor Cyan
    Write-Host "1. Abre en tu PC: http://localhost:$port/"
    Write-Host "2. Tu IP para el QR es: $localIp"
    Write-Host "3. Presiona CTRL+C para detener."
    Write-Host ""
    Write-Host "Esperando conexiones..." -ForegroundColor Gray

    while ($listener.IsListening) {
        $context = $listener.GetContext()
        $request = $context.Request
        $response = $context.Response

        $path = $request.Url.LocalPath
        if ($path -eq "/") { $path = "/index.html" }
        
        Write-Host "Peticion recibida: $path" -ForegroundColor Gray
        $filePath = Join-Path $PSScriptRoot $path
        
        if (Test-Path $filePath -PathType Leaf) {
            $content = [System.IO.File]::ReadAllBytes($filePath)
            
            # MIME types mapping
            $ext = [System.IO.Path]::GetExtension($filePath)
            $contentType = switch ($ext) {
                ".html" { "text/html" }
                ".css"  { "text/css" }
                ".js"   { "application/javascript" }
                default { "application/octet-stream" }
            }
            
            $response.ContentType = $contentType
            $response.ContentLength64 = $content.Length
            $response.OutputStream.Write($content, 0, $content.Length)
        } else {
            $response.StatusCode = 404
        }
        $response.Close()
    }
} catch {
    Write-Host "ERROR CRITICO: $($_.Exception.Message)" -ForegroundColor Red
    if ($_.Exception.Message -match "Acceso denegado") {
        Write-Host "TIP: Necesitas ejecutar esto como ADMINISTRADOR para habilitar conexiones externas." -ForegroundColor Yellow
    }
    Pause
} finally {
    if ($listener) { $listener.Stop() }
}
