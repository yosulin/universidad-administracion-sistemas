@echo off
rem Con este dejo el PC limpio para volver a empezar de cero: borro las maquinas
rem universidad-* y lo que quede de ellas. Antes de borrar me ensena la lista y
rem tengo que escribir BORRAR, para no cargarme nada sin querer.
rem El usuarios.csv, las imagenes descargadas y los programas no los toco.
setlocal
set "PS=%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe"
set "URL=https://raw.githubusercontent.com/yosulin/universidad-administracion-sistemas/main/scripts/limpiar-laboratorio.ps1"
set "GUION=%TEMP%\universidad-limpiar-laboratorio.ps1"

rem Primero me bajo el script de limpieza de GitHub. Asi me funciona aunque ya
rem haya borrado la carpeta del proyecto.
"%PS%" -NoProfile -ExecutionPolicy Bypass -Command "$ErrorActionPreference='Stop'; [Net.ServicePointManager]::SecurityProtocol='Tls12'; Invoke-WebRequest $env:URL -OutFile $env:GUION -UseBasicParsing"
if errorlevel 1 goto sin_descarga

rem Ahora lo lanzo. Si le pongo -WhatIf solo me dice lo que borraria, sin borrarlo.
"%PS%" -NoProfile -ExecutionPolicy Bypass -File "%GUION%" %*
set "CODIGO=%ERRORLEVEL%"
pause
exit /b %CODIGO%

:sin_descarga
echo No he podido bajar el script de limpieza. Mira si tienes Internet.
pause
exit /b 1
