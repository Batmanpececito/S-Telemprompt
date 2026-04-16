@echo off
TITLE Servidor Teleprompter Pro
:: Check for Admin rights
net session >nul 2>&1
if %errorLevel% == 0 (
    echo Iniciando servidor como Administrador...
) else (
    echo AVISO: No eres Administrador. Intentando ejecucion normal...
    echo (Si falla el QR o la conexion, haz clic derecho y selecciona "Ejecutar como administrador")
    echo.
)

powershell -ExecutionPolicy Bypass -File "%~dp0start_server.ps1"
if %errorLevel% neq 0 (
    echo.
    echo Ocurrio un error al iniciar el servidor.
    pause
)
