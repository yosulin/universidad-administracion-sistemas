@echo off
rem Doble clic: borra los restos del laboratorio (VMs universidad-*) para empezar
rem de cero. Ensena lo que va a borrar y pide escribir BORRAR antes de hacerlo.
rem Conserva data\usuarios.csv, las imagenes descargadas y los programas.
setlocal
set "PS=%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe"
set "URL=https://raw.githubusercontent.com/yosulin/universidad-administracion-sistemas/main/scripts/limpiar-laboratorio.ps1"
set "GUION=%TEMP%\universidad-limpiar-laboratorio.ps1"

rem 1. Descargar siempre la version actual: funciona aunque se borrara la carpeta.
"%PS%" -NoProfile -ExecutionPolicy Bypass -Command "$ErrorActionPreference='Stop'; [Net.ServicePointManager]::SecurityProtocol='Tls12'; Invoke-WebRequest $env:URL -OutFile $env:GUION -UseBasicParsing"
if errorlevel 1 goto sin_descarga

rem 2. Ejecutarlo pasando los parametros, por ejemplo -WhatIf.
"%PS%" -NoProfile -ExecutionPolicy Bypass -File "%GUION%" %*
set "CODIGO=%ERRORLEVEL%"
pause
exit /b %CODIGO%

:sin_descarga
echo No se pudo descargar el script de limpieza. Comprueba la conexion a Internet.
pause
exit /b 1
