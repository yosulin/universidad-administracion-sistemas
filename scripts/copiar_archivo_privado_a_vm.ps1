#requires -Version 5.1
<#
.SYNOPSIS
OBJETIVO UNICO: copiar un archivo privado (clave SSH o CSV) a una VM del
laboratorio con permisos restrictivos, usando solo "vagrant ssh".
.DESCRIPTION
Sirve para llevar al nodo de control las claves de .vagrant\machines\NOMBRE\
virtualbox\private_key y el data\usuarios.csv, que nunca se publican en Git.
No necesita scp ni plugins de Vagrant. Admite -WhatIf para ver que haria.
.EXAMPLE
.\scripts\copiar_archivo_privado_a_vm.ps1 -Origen .vagrant\machines\lab01\virtualbox\private_key -VM srv-universidad -Destino .ssh/universidad/lab01
.EXAMPLE
.\scripts\copiar_archivo_privado_a_vm.ps1 -Origen data\usuarios.csv -VM srv-universidad -Destino universidad-administracion-sistemas/data/usuarios.csv -WhatIf
#>
[CmdletBinding(SupportsShouldProcess)]
param(
    # Archivo local que se copia.
    [Parameter(Mandatory)][string]$Origen,
    # Maquina destino; solo las cuatro del laboratorio.
    [Parameter(Mandatory)][ValidateSet('srv-universidad', 'lab01', 'lab02', 'lab03')][string]$VM,
    # Ruta en la VM, relativa a /home/vagrant. Solo caracteres seguros.
    [Parameter(Mandatory)][ValidatePattern('^[A-Za-z0-9_./-]+$')][string]$Destino,
    # Permisos octales del archivo copiado; 600 = solo el propietario.
    [ValidatePattern('^[0-7]{3,4}$')][string]$Modo = '600'
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

try {
    # Paso 1. El origen debe existir y ser pequeno: viaja dentro de la orden SSH.
    $archivo = Get-Item -LiteralPath $Origen -ErrorAction Stop
    if ($archivo.PSIsContainer) { throw 'El origen debe ser un archivo, no una carpeta.' }
    if ($archivo.Length -gt 16KB) { throw 'El archivo supera 16 KiB; este script es solo para claves y el CSV.' }

    # Paso 2. Trabajar desde la raiz del repositorio, donde esta el Vagrantfile.
    $raiz = Split-Path -Parent $PSScriptRoot
    Push-Location -LiteralPath $raiz
    try {
        # Paso 3. Codificar en Base64: evita problemas de saltos de linea y
        # comillas al pasar el contenido por PowerShell y SSH.
        $contenido = [Convert]::ToBase64String([IO.File]::ReadAllBytes($archivo.FullName))

        # Paso 4. Orden remota: umask restrictiva, crear la carpeta, decodificar
        # al destino y fijar el modo. Ninguna parte lleva comillas ni espacios
        # gracias al ValidatePattern del parametro Destino.
        $remoto = "umask 077; mkdir -p `$(dirname $Destino) && echo $contenido | base64 -d > $Destino && chmod $Modo $Destino"

        # Paso 5. Ejecutar solo si no se pidio -WhatIf. No se imprime el contenido.
        if ($PSCmdlet.ShouldProcess("$VM`:$Destino", "Copiar $($archivo.Name) con modo $Modo")) {
            & vagrant ssh $VM -c $remoto
            if ($LASTEXITCODE -ne 0) { throw "vagrant ssh termino con codigo $LASTEXITCODE." }
            Write-Host "Copiado $($archivo.Name) a $VM`:$Destino (modo $Modo)."
        }
    } finally { Pop-Location }
} catch {
    Write-Host "ERROR: $($_.Exception.Message)" -ForegroundColor Red
    exit 1
}
