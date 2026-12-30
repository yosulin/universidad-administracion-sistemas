#requires -Version 5.1
<#
.SYNOPSIS
OBJETIVO UNICO: llevar al servidor lo necesario y lanzar alli scripts/desplegar.sh,
que aplica los playbooks 01 a 11. Las cuatro VMs deben estar arrancadas.
.DESCRIPTION
Solo usa "vagrant ssh" y "vagrant upload". Pide las contrasenas la primera vez;
no las guarda en el repositorio. Se puede repetir.
.EXAMPLE
.\scripts\desplegar.ps1
#>
[CmdletBinding()]
param(
    # Plantilla de contrasena de las cuentas, con {usuario}. Vacia = aleatorias.
    [string]$PatronContrasena,
    # Contrasena del administrador LDAP (16 caracteres o mas).
    [string]$ContrasenaLdap
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$servidor = 'srv-universidad'
$proyecto = 'universidad-administracion-sistemas'
$ips = [ordered]@{ 'srv-universidad' = '192.168.200.10'; 'lab01' = '192.168.200.21'
    'lab02' = '192.168.200.22'; 'lab03' = '192.168.200.23' }

# Pide un texto sin mostrarlo en pantalla (importante al grabar el video).
function Read-Secret([string]$Mensaje) {
    $seguro = Read-Host $Mensaje -AsSecureString
    return (New-Object Net.NetworkCredential('', $seguro)).Password
}

# Ejecuta vagrant y se detiene si falla.
function Invoke-Vagrant {
    & vagrant @args
    if ($LASTEXITCODE -ne 0) { throw "vagrant $($args[0]) termino con codigo $LASTEXITCODE." }
}

# Sube un texto como archivo temporal, sin que aparezca en la linea de comandos.
function Send-Text([string]$Texto, [string]$Destino) {
    $temporal = [IO.Path]::GetTempFileName()
    try {
        [IO.File]::WriteAllText($temporal, $Texto)
        Invoke-Vagrant upload $temporal $Destino $servidor | Out-Null
    } finally { Remove-Item -LiteralPath $temporal -Force }
}

# Indica si existe un archivo en el servidor.
function Test-Remote([string]$Ruta) {
    # No se redirigen errores: en PowerShell 5.1 un simple aviso pararia el script.
    & vagrant ssh $servidor -c "test -s $Ruta"
    return $LASTEXITCODE -eq 0
}

Push-Location -LiteralPath (Split-Path -Parent $PSScriptRoot)
try {
    $csv = Join-Path (Get-Location) 'data\usuarios.csv'

    # Antes de copiar nada: las cuatro VMs tienen que estar arrancadas.
    $estado = (Invoke-Vagrant status --machine-readable) -join "`n"
    foreach ($vm in $ips.Keys) {
        if ($estado -notmatch ",$vm,state,running") { throw "La VM $vm no esta arrancada. Ejecuta 'vagrant up' y repite." }
    }

    Write-Host '== Copiando el codigo al servidor'
    # Se renuevan solo las copias de codigo; data/ se conserva.
    Invoke-Vagrant ssh $servidor -c "rm -rf $proyecto/ansible $proyecto/scripts .despliegue; umask 077; mkdir -p $proyecto/data .ssh/universidad .despliegue"
    Invoke-Vagrant upload ansible "$proyecto/ansible" $servidor | Out-Null
    Invoke-Vagrant upload scripts "$proyecto/scripts" $servidor | Out-Null
    Invoke-Vagrant upload data\usuarios.ejemplo.csv "$proyecto/data/usuarios.ejemplo.csv" $servidor | Out-Null

    Write-Host '== Copiando claves SSH y leyendo huellas de host'
    $huellas = foreach ($vm in $ips.Keys) {
        Invoke-Vagrant upload ".vagrant\machines\$vm\virtualbox\private_key" ".ssh/universidad/$vm" $servidor | Out-Null
        $linea = (Invoke-Vagrant ssh $vm -c 'cat /etc/ssh/ssh_host_ed25519_key.pub') -join ''
        $partes = $linea.Trim() -split '\s+'
        "$($ips[$vm]) $($partes[0]) $($partes[1])"
    }
    Send-Text (($huellas -join "`n") + "`n") '.despliegue/known_hosts'

    # CSV: manda el local; si no lo hay, el del servidor; si tampoco, se genera.
    if (Test-Path -LiteralPath $csv) {
        Invoke-Vagrant upload $csv "$proyecto/data/usuarios.csv" $servidor | Out-Null
    } elseif (-not (Test-Remote "$proyecto/data/usuarios.csv")) {
        if (-not $PSBoundParameters.ContainsKey('PatronContrasena')) {
            $PatronContrasena = Read-Secret 'Plantilla de contrasena con {usuario} (Intro = aleatorias)'
        }
        if ($PatronContrasena -and -not $PatronContrasena.Contains('{usuario}')) {
            throw 'La plantilla debe contener {usuario}, por ejemplo Texto-{usuario}-Texto.'
        }
        if ($PatronContrasena) { Send-Text $PatronContrasena '.despliegue/patron' }
    }
    if (-not (Test-Remote '.config/universidad/ldap_admin_password')) {
        if (-not $ContrasenaLdap) { $ContrasenaLdap = Read-Secret 'Contrasena del administrador LDAP (16 o mas)' }
        if ($ContrasenaLdap.Length -lt 16) { throw 'La contrasena LDAP necesita 16 caracteres o mas.' }
        Send-Text $ContrasenaLdap '.despliegue/ldap'
    }

    Write-Host '== Ejecutando Ansible en el servidor'
    Invoke-Vagrant ssh $servidor -c "bash $proyecto/scripts/desplegar.sh"

    # Recuperar el CSV generado: es el que hay que entregar.
    if (-not (Test-Path -LiteralPath $csv)) {
        $base64 = (Invoke-Vagrant ssh $servidor -c "base64 -w0 $proyecto/data/usuarios.csv") -join ''
        [IO.File]::WriteAllBytes($csv, [Convert]::FromBase64String($base64.Trim()))
        Write-Host "CSV con las contrasenas guardado en $csv (fuera de Git)."
    }
} catch {
    Write-Host "ERROR: $($_.Exception.Message)" -ForegroundColor Red
    exit 1
} finally { Pop-Location }
exit 0
