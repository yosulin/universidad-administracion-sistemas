#requires -Version 5.1
<#
.SYNOPSIS
OBJETIVO UNICO: borrar los restos de este laboratorio para empezar de cero.
.DESCRIPTION
Borra SOLO las cuatro VMs universidad-* (con sus discos), sus carpetas sueltas en
VirtualBox y el estado .vagrant de la carpeta del laboratorio. Pide confirmacion.
Conserva data\usuarios.csv, las imagenes descargadas y los programas instalados.
No toca otras VMs. Conviene ejecutarlo ANTES de desinstalar VirtualBox.
.EXAMPLE
.\limpiar-laboratorio.ps1 -WhatIf
#>
[CmdletBinding(SupportsShouldProcess)]
param(
    # Carpeta del laboratorio cuyo estado de Vagrant se borra.
    [string]$Directorio = (Join-Path $env:USERPROFILE 'Laboratorios\universidad-administracion-sistemas'),
    # No preguntar (para repeticiones automatizadas).
    [switch]$SinConfirmar
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
# Lista cerrada: nada que no este aqui se borra.
$vmNames = 'universidad-srv-universidad', 'universidad-lab01', 'universidad-lab02', 'universidad-lab03'

try {
    # Paso 1. Localizar VBoxManage; puede faltar si ya se desinstalo VirtualBox.
    $vbox = "$env:ProgramFiles\Oracle\VirtualBox\VBoxManage.exe"
    if (-not (Test-Path -LiteralPath $vbox)) { $vbox = $null }

    # Paso 2. VMs registradas y carpeta donde VirtualBox guarda las VMs.
    $registered = @{}
    $machineFolder = Join-Path $env:USERPROFILE 'VirtualBox VMs'
    if ($vbox) {
        foreach ($line in (& $vbox list vms)) {
            if ($line -match '^"(.*)" \{(.+)\}$') { $registered[$Matches[1]] = $Matches[2] }
        }
        foreach ($line in (& $vbox list systemproperties)) {
            if ($line -match '^Default machine folder:\s+(.+)$') { $machineFolder = $Matches[1].Trim() }
        }
    }

    # Paso 3. Hacer la lista de lo que se va a borrar y ensenarla.
    $vms = @($vmNames | Where-Object { $registered.ContainsKey($_) })
    $folders = @($vmNames | Where-Object { -not $registered.ContainsKey($_) } |
        ForEach-Object { Join-Path $machineFolder $_ } | Where-Object { Test-Path -LiteralPath $_ })
    $state = Join-Path $Directorio '.vagrant'
    if (-not (Test-Path -LiteralPath $state)) { $state = $null }
    if (-not $vms -and -not $folders -and -not $state) { Write-Host 'No hay restos que borrar.'; exit 0 }

    Write-Host 'Se va a BORRAR de forma definitiva (discos y datos incluidos):' -ForegroundColor Yellow
    $vms | ForEach-Object { Write-Host "  VM       $_" }
    $folders | ForEach-Object { Write-Host "  Carpeta  $_" }
    if ($state) { Write-Host "  Estado   $state" }

    # Paso 4. Confirmacion escrita (no aplica con -WhatIf, que no borra nada).
    if (-not $SinConfirmar -and -not $WhatIfPreference) {
        if ((Read-Host 'Escribe BORRAR para continuar') -cne 'BORRAR') { Write-Host 'Cancelado. No se ha borrado nada.'; exit 0 }
    }

    # Paso 5. Apagar (si hace falta), descartar el estado guardado y borrar cada VM.
    foreach ($vm in $vms) {
        if (-not $PSCmdlet.ShouldProcess($vm, 'Apagar y borrar la VM')) { continue }
        $info = (& $vbox showvminfo $vm --machinereadable) -join "`n"
        if ($info -match 'VMState="(running|paused|stuck)"') {
            & $vbox controlvm $vm poweroff
            Start-Sleep -Seconds 3
        }
        if ($info -match 'VMState="(saved|aborted-saved)"') { & $vbox discardstate $vm }
        & $vbox unregistervm $vm --delete
        if ($LASTEXITCODE -ne 0) { throw "No se pudo borrar $vm. Cierra la ventana de VirtualBox y repite." }
    }
    # Paso 6. Carpetas sueltas y estado de Vagrant.
    foreach ($folder in $folders) {
        if ($PSCmdlet.ShouldProcess($folder, 'Borrar carpeta')) { Remove-Item -LiteralPath $folder -Recurse -Force }
    }
    if ($state -and $PSCmdlet.ShouldProcess($state, 'Borrar estado de Vagrant')) {
        Remove-Item -LiteralPath $state -Recurse -Force
    }
    Write-Host 'Limpieza terminada.'
} catch {
    Write-Host "ERROR: $($_.Exception.Message)" -ForegroundColor Red
    exit 1
}
exit 0
