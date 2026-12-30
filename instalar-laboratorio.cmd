@echo off
rem Doble clic: descarga el lanzador de GitHub y despliega el laboratorio completo.
rem Instala Git, VirtualBox y Vagrant si faltan, crea las 4 VMs y aplica 01 a 11.
rem No hace falta ejecutarlo como administrador; Windows pedira permiso al instalar.
setlocal
set "PS=%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe"
set "URL=https://raw.githubusercontent.com/yosulin/universidad-administracion-sistemas/main/iniciar-desde-github.ps1"
set "LANZADOR=%TEMP%\universidad-iniciar-desde-github.ps1"

rem 1. Descargar siempre la version actual del lanzador (TLS 1.2 para GitHub).
"%PS%" -NoProfile -ExecutionPolicy Bypass -Command "$ErrorActionPreference='Stop'; [Net.ServicePointManager]::SecurityProtocol='Tls12'; Invoke-WebRequest $env:URL -OutFile $env:LANZADOR -UseBasicParsing"
if errorlevel 1 goto sin_descarga

rem 2. Ejecutarlo con -Desplegar; se puede repetir las veces que haga falta.
"%PS%" -NoProfile -ExecutionPolicy Bypass -File "%LANZADOR%" -Desplegar %*
set "CODIGO=%ERRORLEVEL%"
echo.
if "%CODIGO%"=="0" echo Terminado correctamente.
if "%CODIGO%"=="3010" echo Reinicia Windows y vuelve a ejecutar este archivo.
if not "%CODIGO%"=="0" if not "%CODIGO%"=="3010" echo Ha fallado. Revisa el mensaje de error anterior.
pause
exit /b %CODIGO%

:sin_descarga
echo No se pudo descargar el lanzador. Comprueba la conexion a Internet.
pause
exit /b 1
