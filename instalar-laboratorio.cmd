@echo off
rem Este archivo lo hice para no tener que escribir comandos: doble clic y listo.
rem Si al PC le falta Git, VirtualBox o Vagrant, los instalo. Luego creo las 4
rem maquinas y les paso los playbooks del 01 al 11.
rem No lo abro como administrador, ya me pide permiso Windows cuando toca.
setlocal
set "PS=%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe"
set "URL=https://raw.githubusercontent.com/yosulin/universidad-administracion-sistemas/main/iniciar-desde-github.ps1"
set "LANZADOR=%TEMP%\universidad-iniciar-desde-github.ps1"

rem Primero me bajo el lanzador de GitHub. Lo bajo cada vez, asi no me quedo con
rem una version vieja. Lo de TLS 1.2 es porque GitHub no acepta nada mas antiguo.
"%PS%" -NoProfile -ExecutionPolicy Bypass -Command "$ErrorActionPreference='Stop'; [Net.ServicePointManager]::SecurityProtocol='Tls12'; Invoke-WebRequest $env:URL -OutFile $env:LANZADOR -UseBasicParsing"
if errorlevel 1 goto sin_descarga

rem Ahora lo lanzo. Con -Desplegar le digo que, ademas de crear las maquinas, las
rem deje configuradas. Si algo se corta a medias, lo vuelvo a lanzar y ya esta.
"%PS%" -NoProfile -ExecutionPolicy Bypass -File "%LANZADOR%" -Desplegar %*
set "CODIGO=%ERRORLEVEL%"
echo.
if "%CODIGO%"=="0" echo Listo, el laboratorio ya esta montado.
if "%CODIGO%"=="3010" echo Hay que reiniciar Windows. Cuando arranque, vuelve a abrir este archivo.
if not "%CODIGO%"=="0" if not "%CODIGO%"=="3010" echo Algo ha fallado. Mira el error que sale justo encima.
pause
exit /b %CODIGO%

:sin_descarga
echo No he podido bajar el lanzador de GitHub. Mira si tienes Internet.
pause
exit /b 1
