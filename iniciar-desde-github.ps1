#requires -Version 5.1
<#
.SYNOPSIS
Instala las dependencias y ejecuta el Vagrantfile del repositorio publico.
.EXAMPLE
powershell.exe -ExecutionPolicy Bypass -File .\iniciar-desde-github.ps1
.EXAMPLE
.\iniciar-desde-github.ps1 -SoloComprobar
.EXAMPLE
.\iniciar-desde-github.ps1 -SoloPreparar -Directorio C:\Laboratorios\universidad
#>
[CmdletBinding()]
param(
    [string]$Directorio = (Join-Path $env:USERPROFILE 'Laboratorios\universidad-administracion-sistemas'),
    [switch]$SoloComprobar,
    [switch]$SoloPreparar
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$repository = 'https://github.com/yosulin/universidad-administracion-sistemas.git'
$cache = Join-Path $env:LOCALAPPDATA 'universidad-lab\descargas'

function Find-Tool([string]$Name, [string[]]$Candidates) {
    $command = Get-Command $Name -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($command) { return $command.Source }
    foreach ($candidate in $Candidates) {
        if (Test-Path -LiteralPath $candidate -PathType Leaf) { return $candidate }
    }
    return $null
}

function Invoke-Checked([string]$Command, [string[]]$Arguments) {
    & $Command @Arguments
    if ($LASTEXITCODE -ne 0) { throw "$Command termino con codigo $LASTEXITCODE." }
}

function Get-VerifiedInstaller([string]$Url, [string]$FileName, [string]$Sha256, [string]$Publisher) {
    New-Item -ItemType Directory -Path $cache -Force | Out-Null
    $filePath = Join-Path $cache $FileName
    if (-not (Test-Path -LiteralPath $filePath)) {
        Write-Host "Descargando $FileName desde $Url"
        Invoke-WebRequest -Uri $Url -OutFile $filePath -UseBasicParsing
    }
    if ($Sha256 -and (Get-FileHash -LiteralPath $filePath -Algorithm SHA256).Hash -ne $Sha256) {
        throw "SHA256 incorrecto en $filePath. No se ejecutara; revisa o retira esa descarga."
    }
    $signature = Get-AuthenticodeSignature -LiteralPath $filePath
    if ($signature.Status -ne 'Valid') { throw "Firma digital no valida: $filePath" }
    if ($Publisher -and $signature.SignerCertificate.Subject -notmatch $Publisher) {
        throw "Firmante inesperado: $filePath"
    }
    return $filePath
}

function Install-Package([string]$Executable, [string]$Arguments) {
    Write-Host 'Windows solicitara autorizacion UAC para instalar el componente.'
    $process = Start-Process -FilePath $Executable -ArgumentList $Arguments -Verb RunAs -WindowStyle Hidden -Wait -PassThru
    if ($process.ExitCode -eq 3010) {
        Write-Host 'Instalacion correcta; requiere reinicio. Reinicia Windows cuando puedas y ejecuta otra vez este script.' -ForegroundColor Yellow
        exit 3010
    }
    if ($process.ExitCode -ne 0) { throw "Instalador finalizado con codigo $($process.ExitCode)." }
}

try {
    if ($env:OS -ne 'Windows_NT' -or -not [Environment]::Is64BitProcess) {
        throw 'Ejecuta este script con PowerShell de 64 bits en Windows AMD64.'
    }
    $cpu = @(Get-CimInstance Win32_Processor)
    if ($cpu[0].Architecture -ne 9) { throw 'Este laboratorio requiere un PC AMD64 (Intel/AMD x86-64).' }
    $computer = Get-CimInstance Win32_ComputerSystem
    if (-not $computer.HypervisorPresent -and -not ($cpu | Where-Object VirtualizationFirmwareEnabled)) {
        throw 'No se detecta virtualizacion habilitada. Revisa la configuracion UEFI/BIOS; el script no la cambia.'
    }
    $Directorio = [IO.Path]::GetFullPath($Directorio)
    if ($Directorio.StartsWith('\\')) { throw 'Utiliza un directorio local para los archivos del laboratorio.' }
    if ((Test-Path -LiteralPath $Directorio) -and
        -not (Test-Path -LiteralPath (Join-Path $Directorio '.git') -PathType Container) -and
        @(Get-ChildItem -LiteralPath $Directorio -Force).Count -gt 0) {
        throw 'El destino contiene archivos y no es un clon Git. Elige otra carpeta antes de instalar herramientas.'
    }
    $vbox = Find-Tool 'VBoxManage.exe' @("$env:ProgramFiles\Oracle\VirtualBox\VBoxManage.exe")
    $vagrant = Find-Tool 'vagrant.exe' @("$env:ProgramFiles\Vagrant\bin\vagrant.exe", 'C:\HashiCorp\Vagrant\bin\vagrant.exe')
    $git = Find-Tool 'git.exe' @("$env:ProgramFiles\Git\cmd\git.exe", "$env:LOCALAPPDATA\Programs\Git\cmd\git.exe")

    # Contar la RAM ya asignada a VMs de ESTE proyecto para permitir reejecuciones.
    $runningMemoryMB = 0
    $machineState = Join-Path $Directorio '.vagrant\machines'
    if ($vbox -and (Test-Path -LiteralPath $machineState)) {
        foreach ($machine in Get-ChildItem -LiteralPath $machineState -Directory) {
            $idPath = Join-Path $machine.FullName 'virtualbox\id'
            if (Test-Path -LiteralPath $idPath) {
                $machineId = (Get-Content -LiteralPath $idPath -Raw).Trim()
                $info = (& $vbox showvminfo $machineId --machinereadable 2>$null) -join "`n"
                if ($LASTEXITCODE -ne 0) { throw "No se puede inspeccionar la VM de $($machine.Name)." }
                if ($info -match 'VMState="running"' -and $info -match '(?m)^memory=(\d+)') {
                    $runningMemoryMB += [int]$Matches[1]
                }
            }
        }
    }
    $osInfo = Get-CimInstance Win32_OperatingSystem
    $freeMemoryMB = [math]::Floor($osInfo.FreePhysicalMemory / 1024)
    $requiredMemoryMB = [math]::Max(2048, 8192 - $runningMemoryMB)
    $drive = Get-CimInstance Win32_LogicalDisk -Filter ("DeviceID='{0}'" -f [IO.Path]::GetPathRoot($Directorio).TrimEnd('\'))
    if (-not $drive) { throw 'No se puede consultar el disco de destino.' }
    Write-Host "Destino: $Directorio"
    Write-Host "RAM libre: $freeMemoryMB MB; requerida: $requiredMemoryMB MB. Disco libre: $([math]::Round($drive.FreeSpace / 1GB, 1)) GiB."
    Write-Host "Git: $git`nVirtualBox: $vbox`nVagrant: $vagrant"
    if ($freeMemoryMB -lt $requiredMemoryMB) { throw 'Libera memoria antes de arrancar las cuatro VMs.' }
    if ($drive.FreeSpace -lt 50GB) { throw 'Se requieren al menos 50 GiB libres en el disco de destino.' }

    # Evitar solapamientos con redes ajenas. Se admite la red host-only de VirtualBox.
    foreach ($route in Get-NetRoute -AddressFamily IPv4) {
        $parts = $route.DestinationPrefix.Split('/')
        $bits = [int]$parts[1]
        if ($bits -eq 0) { continue }
        $routeBytes = ([ipaddress]$parts[0]).GetAddressBytes()
        $labBytes = ([ipaddress]'192.168.200.0').GetAddressBytes()
        $overlaps = $true
        for ($bit = 0; $bit -lt [math]::Min($bits, 24); $bit++) {
            $mask = 128 -shr ($bit % 8)
            $index = [int][math]::Floor($bit / 8)
            if (($routeBytes[$index] -band $mask) -ne ($labBytes[$index] -band $mask)) { $overlaps = $false; break }
        }
        if ($overlaps) {
            $adapter = Get-NetAdapter -InterfaceIndex $route.InterfaceIndex -ErrorAction SilentlyContinue
            if (-not $adapter -or $adapter.InterfaceDescription -notlike '*VirtualBox Host-Only*') {
                throw "La red del laboratorio se solapa con $($route.DestinationPrefix) en $($route.InterfaceAlias). No se modificara esa red."
            }
        }
    }
    if ($SoloComprobar) {
        Write-Host 'Comprobacion terminada. No se ha descargado, instalado ni arrancado nada.'
        return
    }

    # Las versiones existentes se reutilizan; no se actualizan silenciosamente.
    [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
    if (-not $git) {
        $installer = Get-VerifiedInstaller 'https://github.com/git-for-windows/git/releases/download/v2.56.1.windows.1/Git-2.56.1-64-bit.exe' 'Git-2.56.1-64-bit.exe' 'c330c72e10b408cc39994bfefdb63542b0d93d21699325c3e0bd874af8a5a559' ''
        Install-Package $installer '/VERYSILENT /NORESTART /SP- /SUPPRESSMSGBOXES'
        $git = Find-Tool 'git.exe' @("$env:ProgramFiles\Git\cmd\git.exe")
    }
    if (-not $vbox) {
        $runtime = Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\VisualStudio\14.0\VC\Runtimes\x64' -ErrorAction SilentlyContinue
        if (-not $runtime -or $runtime.Installed -ne 1 -or [version]$runtime.Version.TrimStart('v') -lt [version]'14.29') {
            $installer = Get-VerifiedInstaller 'https://aka.ms/vc14/vc_redist.x64.exe' 'vc_redist.x64.exe' '' 'Microsoft Corporation'
            Install-Package $installer '/install /quiet /norestart'
        }
        $installer = Get-VerifiedInstaller 'https://download.virtualbox.org/virtualbox/7.2.22/VirtualBox-7.2.22-175245-Win.exe' 'VirtualBox-7.2.22-175245-Win.exe' 'afd0ff1656cbe04ed88ce619594ae021419d97cce89fa9bdc443e9a963f1713f' 'Oracle America'
        Install-Package $installer '--silent --ignore-reboot --msiparams ADDLOCAL=VBoxApplication,VBoxNetworkAdp REBOOT=ReallySuppress'
        $vbox = Find-Tool 'VBoxManage.exe' @("$env:ProgramFiles\Oracle\VirtualBox\VBoxManage.exe")
    }
    if (-not $vagrant) {
        $installer = Get-VerifiedInstaller 'https://releases.hashicorp.com/vagrant/2.4.9/vagrant_2.4.9_windows_amd64.msi' 'vagrant_2.4.9_windows_amd64.msi' '3bdd967927705872a70c7c98e0576afd5acd9dd73b527695f4d9dd75dd26cbe3' 'HashiCorp'
        Install-Package 'msiexec.exe' ('/i "{0}" /qn /norestart /L*v "{1}"' -f $installer, (Join-Path $cache 'vagrant-install.log'))
        $vagrant = Find-Tool 'vagrant.exe' @("$env:ProgramFiles\Vagrant\bin\vagrant.exe", 'C:\HashiCorp\Vagrant\bin\vagrant.exe')
    }
    if (-not $git -or -not $vbox -or -not $vagrant) { throw 'No se han localizado las herramientas tras instalarlas.' }
    $vboxVersion = (& $vbox --version) -join ''
    if ($LASTEXITCODE -ne 0 -or $vboxVersion -notmatch '^7\.[012]\.') { throw "VirtualBox no compatible o no operativo: $vboxVersion" }
    $vagrantText = (& $vagrant --version) -join ''
    if ($LASTEXITCODE -ne 0 -or $vagrantText -notmatch '(\d+\.\d+\.\d+)') { throw 'No se puede verificar Vagrant.' }
    if ([version]$Matches[1] -lt [version]'2.4.9' -or [version]$Matches[1] -ge [version]'3.0') { throw "Version no validada: $vagrantText" }
    $env:PATH = "$(Split-Path $vbox);$(Split-Path $vagrant);$(Split-Path $git);$env:PATH"

    # Repositorio publico: sin credenciales ni cambios de identidad Git global.
    $gitOptions = @('-c', 'credential.helper=', '-c', 'http.extraHeader=',
        '-c', 'http.https://github.com/.extraHeader=', '-c', 'core.hooksPath=NUL')
    if (Test-Path -LiteralPath (Join-Path $Directorio '.git') -PathType Container) {
        $origin = (& $git @gitOptions -C $Directorio remote get-url origin) -join ''
        if ($LASTEXITCODE -ne 0 -or $origin -ne $repository) { throw 'El destino pertenece a otro repositorio.' }
        $dirty = @(& $git @gitOptions -C $Directorio status --porcelain)
        if ($LASTEXITCODE -ne 0 -or $dirty.Count -gt 0) { throw 'Hay cambios locales; se conservan y se detiene la actualizacion.' }
        $branch = (& $git @gitOptions -C $Directorio branch --show-current) -join ''
        if ($LASTEXITCODE -ne 0 -or $branch -ne 'main') { throw 'El repositorio debe estar en main; no se cambiaran ramas automaticamente.' }
        Invoke-Checked $git ($gitOptions + @('-C', $Directorio, 'fetch', 'origin', 'main'))
        $ahead = (& $git @gitOptions -C $Directorio rev-list --count 'origin/main..HEAD') -join ''
        if ($LASTEXITCODE -ne 0 -or $ahead -ne '0') { throw 'Hay commits locales no publicados; se conservan sin fusionarlos.' }
        Invoke-Checked $git ($gitOptions + @('-C', $Directorio, 'merge', '--ff-only', 'origin/main'))
    } else {
        if ((Test-Path -LiteralPath $Directorio) -and @(Get-ChildItem -LiteralPath $Directorio -Force).Count -gt 0) {
            throw 'La carpeta de destino contiene archivos y no es el repositorio esperado. Elige una carpeta vacia.'
        }
        New-Item -ItemType Directory -Path (Split-Path $Directorio -Parent) -Force | Out-Null
        Invoke-Checked $git ($gitOptions + @('clone', '--branch', 'main', '--single-branch', $repository, $Directorio))
    }
    $revision = (& $git -C $Directorio rev-parse HEAD) -join ''
    Write-Host "Codigo obtenido de GitHub: $revision"
    if (-not (Test-Path -LiteralPath (Join-Path $Directorio 'Vagrantfile'))) { throw 'El repositorio no contiene Vagrantfile.' }
    Push-Location -LiteralPath $Directorio
    try {
        Invoke-Checked $vagrant @('validate')
        if ($SoloPreparar) { Write-Host 'Dependencias y repositorio preparados. No se han arrancado VMs.'; return }
        Invoke-Checked $vagrant @('up', '--provider=virtualbox')
        Invoke-Checked $vagrant @('status')
        Write-Host "Laboratorio arrancado desde GitHub. Gestion: cd '$Directorio'; vagrant status"
    } finally { Pop-Location }
} catch {
    Write-Host "ERROR: $($_.Exception.Message)" -ForegroundColor Red
    exit 1
}
