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
# RESUMEN. Utilidad auxiliar para Windows; NO es uno de los scripts de
# configuracion de la actividad. Esta pensado para ejecutarse muchas veces en el
# mismo PC, aunque queden restos de intentos anteriores. Hace, en este orden:
#   1) comprobar que el PC sirve; 2) instalar Git, VirtualBox y Vagrant si
#   faltan; 3) obtener el repositorio de GitHub; 4) ejecutar SU Vagrantfile.
# Con -Desplegar llama despues a scripts/desplegar.ps1 (Ansible).
# Las VMs se definen solo en el Vagrantfile.
# Nunca borra VMs. Para empezar de cero existe scripts/limpiar-laboratorio.ps1.
# Codigos de salida: 0 correcto, 3010 hay que reiniciar Windows, 1 error.
[CmdletBinding()]
param(
    # Carpeta local donde se clona (o ya esta) el repositorio.
    [string]$Directorio = (Join-Path $env:USERPROFILE 'Laboratorios\universidad-administracion-sistemas'),
    # Solo inspeccionar el PC: no descarga, instala ni arranca nada.
    [switch]$SoloComprobar,
    # Instalar herramientas y obtener el repositorio, sin arrancar las VMs.
    [switch]$SoloPreparar,
    # Tras arrancar las VMs, aplicar tambien los playbooks 01 a 11.
    [switch]$Desplegar
)

# Modo estricto: una variable mal escrita es un error. Cualquier fallo detiene
# el script y lo recoge el bloque catch del final.
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
# Repositorio publico del que se obtiene el codigo.
$repository = 'https://github.com/yosulin/universidad-administracion-sistemas.git'
# Carpeta donde se guardan los instaladores descargados (reutilizables).
$cache = Join-Path $env:LOCALAPPDATA 'universidad-lab\descargas'

# Busca un programa: primero en el PATH y, si no esta, en rutas habituales.
# Devuelve la ruta completa o $null si no existe.
function Find-Tool([string]$Name, [string[]]$Candidates) {
    $command = Get-Command $Name -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($command) { return $command.Source }
    foreach ($candidate in $Candidates) {
        if (Test-Path -LiteralPath $candidate -PathType Leaf) { return $candidate }
    }
    return $null
}

# Ejecuta un programa externo y lanza un error si termina con codigo distinto de 0.
function Invoke-Checked([string]$Command, [string[]]$Arguments) {
    & $Command @Arguments
    if ($LASTEXITCODE -ne 0) { throw "$Command termino con codigo $LASTEXITCODE." }
}

# Comprueba un instalador. Devuelve $null si es correcto o el motivo si no.
function Test-Installer([string]$Path, [string]$Sha256, [string]$Publisher) {
    # El hash fijado en este script debe coincidir con el del archivo.
    if ($Sha256 -and (Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash -ne $Sha256) { return 'SHA256 incorrecto' }
    # La firma Authenticode debe ser valida y, si se exige, del fabricante esperado.
    $signature = Get-AuthenticodeSignature -LiteralPath $Path
    if ($signature.Status -ne 'Valid') { return 'firma digital no valida' }
    if ($Publisher -and $signature.SignerCertificate.Subject -notmatch $Publisher) { return 'firmante inesperado' }
    return $null
}

# Descarga un instalador y lo verifica ANTES de que pueda ejecutarse.
function Get-VerifiedInstaller([string]$Url, [string]$FileName, [string]$Sha256, [string]$Publisher) {
    New-Item -ItemType Directory -Path $cache -Force | Out-Null
    $filePath = Join-Path $cache $FileName
    # Resto de una ejecucion anterior: si el archivo guardado no supera la
    # verificacion (descarga cortada, version vieja), se borra y se baja otra vez.
    if ((Test-Path -LiteralPath $filePath) -and (Test-Installer $filePath $Sha256 $Publisher)) {
        Write-Host "La copia guardada de $FileName no es valida; se descarga de nuevo."
        Remove-Item -LiteralPath $filePath -Force
    }
    if (-not (Test-Path -LiteralPath $filePath)) {
        Write-Host "Descargando $FileName desde $Url"
        # Se descarga con otro nombre: si se corta, no queda como si estuviera completo.
        $partial = "$filePath.parcial"
        Invoke-WebRequest -Uri $Url -OutFile $partial -UseBasicParsing
        Move-Item -LiteralPath $partial -Destination $filePath -Force
    }
    $problem = Test-Installer $filePath $Sha256 $Publisher
    if ($problem) {
        Remove-Item -LiteralPath $filePath -Force
        throw "No se ejecutara $FileName ($problem). Se ha borrado la descarga; vuelve a intentarlo."
    }
    return $filePath
}

# Ejecuta un instalador ya verificado pidiendo permisos de administrador
# (aviso UAC de Windows). 3010 y 1641 significan "instalado, pero hay que
# reiniciar": se detiene el script para que el usuario reinicie cuando quiera.
function Install-Package([string]$Executable, [string]$Arguments) {
    Write-Host 'Windows solicitara autorizacion UAC para instalar el componente.'
    $process = Start-Process -FilePath $Executable -ArgumentList $Arguments -Verb RunAs -WindowStyle Hidden -Wait -PassThru
    if ($process.ExitCode -in 3010, 1641) {
        Write-Host 'Instalacion correcta; requiere reinicio. Reinicia Windows cuando puedas y ejecuta otra vez este script.' -ForegroundColor Yellow
        exit 3010
    }
    # 1618: Windows Installer esta ocupado, tipico justo despues de desinstalar algo.
    if ($process.ExitCode -eq 1618) { throw 'Hay otra instalacion o desinstalacion en curso. Espera o reinicia Windows y repite.' }
    if ($process.ExitCode -ne 0) { throw "Instalador finalizado con codigo $($process.ExitCode). Si acabas de desinstalarlo, reinicia Windows y repite." }
}

# Busca restos de un laboratorio anterior que impedirian crear las VMs: VMs
# registradas con nuestros nombres que esta carpeta no reconoce como suyas, y
# carpetas de VirtualBox que quedaron en disco sin VM registrada. Solo lee.
function Get-LabLeftovers([string]$VBoxManage, [string]$Project) {
    # VMs registradas ahora mismo: nombre -> identificador.
    $registered = @{}
    foreach ($line in (& $VBoxManage list vms)) {
        if ($line -match '^"(.*)" \{(.+)\}$') { $registered[$Matches[1]] = $Matches[2] }
    }
    # Carpeta donde VirtualBox crea las VMs.
    $machineFolder = ''
    foreach ($line in (& $VBoxManage list systemproperties)) {
        if ($line -match '^Default machine folder:\s+(.+)$') { $machineFolder = $Matches[1].Trim() }
    }
    foreach ($name in 'srv-universidad', 'lab01', 'lab02', 'lab03') {
        $vmName = "universidad-$name"
        # Identificador que Vagrant guardo en esta carpeta, si lo hay.
        $idPath = Join-Path $Project ".vagrant\machines\$name\virtualbox\id"
        $own = ''
        if (Test-Path -LiteralPath $idPath) { $own = "$(Get-Content -LiteralPath $idPath -Raw)".Trim() }
        if ($registered.ContainsKey($vmName)) {
            if ($registered[$vmName] -ne $own) { "VM '$vmName' registrada en VirtualBox pero creada desde otra carpeta o intento" }
        } elseif ($machineFolder -and (Test-Path -LiteralPath (Join-Path $machineFolder $vmName))) {
            "Carpeta sin VM: $(Join-Path $machineFolder $vmName)"
        }
    }
}

# Detiene el script, sin borrar nada, si hay restos que chocarian con las VMs.
function Assert-NoLeftovers([string]$VBoxManage, [string]$Project) {
    $leftovers = @(Get-LabLeftovers $VBoxManage $Project)
    if ($leftovers.Count -eq 0) { return }
    $leftovers | ForEach-Object { Write-Host "  - $_" -ForegroundColor Yellow }
    throw 'Quedan restos de un laboratorio anterior. Ejecuta limpiar-laboratorio.cmd (pide confirmacion) y repite.'
}

# Indica si la carpeta es un clon de Git utilizable (no un .git a medio borrar).
function Test-Clone([string]$Git, [string]$Path) {
    $gitDir = Join-Path $Path '.git'
    if (-not (Test-Path -LiteralPath (Join-Path $gitDir 'HEAD'))) { return $false }
    if (-not $Git) { return $true }
    # Sin redirigir errores: en PowerShell 5.1 eso convertiria un aviso en fallo.
    $head = & $Git "--git-dir=$gitDir" rev-parse -q --verify HEAD
    return [bool]$head
}

# Indica si una carpeta sin clon valido son restos de este mismo laboratorio.
function Test-LabFolder([string]$Path) {
    foreach ($item in 'Vagrantfile', '.vagrant', 'data\usuarios.csv', 'iniciar-desde-github.ps1') {
        if (Test-Path -LiteralPath (Join-Path $Path $item)) { return $true }
    }
    return $false
}

try {
    # ===== FASE 1. COMPROBACIONES DEL PC (solo lectura) =====

    # 1.1 Windows con PowerShell de 64 bits.
    if ($env:OS -ne 'Windows_NT' -or -not [Environment]::Is64BitProcess) {
        throw 'Ejecuta este script con PowerShell de 64 bits en Windows AMD64.'
    }
    # 1.2 Procesador AMD64 (Intel/AMD de 64 bits); Architecture 9 = x64.
    $cpu = @(Get-CimInstance Win32_Processor)
    if ($cpu[0].Architecture -ne 9) { throw 'Este laboratorio requiere un PC AMD64 (Intel/AMD x86-64).' }
    # 1.3 Virtualizacion disponible, ya sea con hipervisor activo o habilitada
    # en la UEFI/BIOS. El script no cambia esa configuracion.
    $computer = Get-CimInstance Win32_ComputerSystem
    if (-not $computer.HypervisorPresent -and -not ($cpu | Where-Object VirtualizationFirmwareEnabled)) {
        throw 'No se detecta virtualizacion habilitada. Revisa la configuracion UEFI/BIOS; el script no la cambia.'
    }
    # 1.4 Carpeta de destino: ruta local (no de red). Si tiene archivos, debe ser
    # un clon de Git o restos de este laboratorio, nunca una carpeta ajena.
    $Directorio = [IO.Path]::GetFullPath($Directorio)
    if ($Directorio.StartsWith('\\')) { throw 'Utiliza un directorio local para los archivos del laboratorio.' }
    if ((Test-Path -LiteralPath $Directorio) -and
        @(Get-ChildItem -LiteralPath $Directorio -Force).Count -gt 0 -and
        -not (Test-Path -LiteralPath (Join-Path $Directorio '.git')) -and
        -not (Test-LabFolder $Directorio)) {
        throw 'El destino contiene archivos ajenos a este laboratorio. Elige otra carpeta antes de instalar herramientas.'
    }
    # 1.5 Detectar las herramientas ya instaladas (o $null si faltan).
    $vbox = Find-Tool 'VBoxManage.exe' @("$env:ProgramFiles\Oracle\VirtualBox\VBoxManage.exe")
    $vagrant = Find-Tool 'vagrant.exe' @("$env:ProgramFiles\Vagrant\bin\vagrant.exe", 'C:\HashiCorp\Vagrant\bin\vagrant.exe')
    $git = Find-Tool 'git.exe' @("$env:ProgramFiles\Git\cmd\git.exe", "$env:LOCALAPPDATA\Programs\Git\cmd\git.exe")

    # 1.6 Restos de intentos anteriores y memoria ya usada por nuestras VMs.
    # Con -SoloPreparar no se crean VMs, asi que no se comprueba.
    $runningMemoryMB = 0
    if ($vbox -and -not $SoloPreparar) {
        Assert-NoLeftovers $vbox $Directorio
        # Contar la RAM de las VMs de ESTE proyecto que esten en marcha, para
        # poder repetir el script con el laboratorio activo. Un identificador de
        # una VM ya borrada simplemente no aparece en la lista.
        $running = (& $vbox list runningvms) -join "`n"
        $machineState = Join-Path $Directorio '.vagrant\machines'
        if (Test-Path -LiteralPath $machineState) {
            foreach ($machine in Get-ChildItem -LiteralPath $machineState -Directory) {
                $idPath = Join-Path $machine.FullName 'virtualbox\id'
                if (-not (Test-Path -LiteralPath $idPath)) { continue }
                $machineId = "$(Get-Content -LiteralPath $idPath -Raw)".Trim()
                if (-not $machineId -or -not $running.Contains($machineId)) { continue }
                $info = (& $vbox showvminfo $machineId --machinereadable) -join "`n"
                if ($info -match '(?m)^memory=(\d+)') { $runningMemoryMB += [int]$Matches[1] }
            }
        }
    }
    # 1.7 Memoria libre frente a la necesaria (8 GiB menos lo ya ocupado por
    # las VMs del proyecto, con un minimo de 2 GiB) y disco del destino.
    $osInfo = Get-CimInstance Win32_OperatingSystem
    $freeMemoryMB = [math]::Floor($osInfo.FreePhysicalMemory / 1024)
    $requiredMemoryMB = [math]::Max(2048, 8192 - $runningMemoryMB)
    $drive = Get-CimInstance Win32_LogicalDisk -Filter ("DeviceID='{0}'" -f [IO.Path]::GetPathRoot($Directorio).TrimEnd('\'))
    if (-not $drive) { throw 'No se puede consultar el disco de destino.' }
    Write-Host "Destino: $Directorio"
    Write-Host "RAM libre: $freeMemoryMB MB; requerida: $requiredMemoryMB MB. Disco libre: $([math]::Round($drive.FreeSpace / 1GB, 1)) GiB."
    Write-Host "Git: $git`nVirtualBox: $vbox`nVagrant: $vagrant"
    if (-not $SoloPreparar -and $freeMemoryMB -lt $requiredMemoryMB) { throw 'Libera memoria antes de arrancar las cuatro VMs.' }
    if ($drive.FreeSpace -lt 50GB) { throw 'Se requieren al menos 50 GiB libres en el disco de destino.' }

    # 1.8 Red: la red privada del laboratorio (192.168.200.0/24) no debe
    # solaparse con ninguna ruta del PC. Se compara cada ruta IPv4 bit a bit.
    # Se admite la red host-only de VirtualBox, que es la propia del laboratorio.
    foreach ($route in Get-NetRoute -AddressFamily IPv4) {
        $parts = $route.DestinationPrefix.Split('/')
        $bits = [int]$parts[1]
        # La ruta por defecto (/0) no cuenta.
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
    # 1.9 Salida anticipada: con -SoloComprobar termina aqui, sin cambiar nada.
    if ($SoloComprobar) {
        Write-Host 'Comprobacion terminada. No se ha descargado, instalado ni arrancado nada.'
        return
    }

    # ===== FASE 2. INSTALACION DE HERRAMIENTAS (solo las que faltan) =====
    # Orden: Git, (runtime Visual C++), VirtualBox y Vagrant. Cada instalador
    # se verifica antes de ejecutarse y pide permiso UAC.

    # Las versiones existentes se reutilizan; no se actualizan silenciosamente.
    # Se activa TLS 1.2 para las descargas HTTPS en Windows PowerShell 5.1.
    [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
    # 2.1 Git para Windows 2.56.1 (SHA256 fijado + firma valida).
    if (-not $git) {
        $installer = Get-VerifiedInstaller 'https://github.com/git-for-windows/git/releases/download/v2.56.1.windows.1/Git-2.56.1-64-bit.exe' 'Git-2.56.1-64-bit.exe' 'c330c72e10b408cc39994bfefdb63542b0d93d21699325c3e0bd874af8a5a559' ''
        Install-Package $installer '/VERYSILENT /NORESTART /SP- /SUPPRESSMSGBOXES'
        $git = Find-Tool 'git.exe' @("$env:ProgramFiles\Git\cmd\git.exe")
    }
    if (-not $vbox) {
        # 2.2 VirtualBox necesita el runtime de Visual C++; se instala solo si
        # falta o es anterior a 14.29 (firma de Microsoft exigida).
        $runtime = Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\VisualStudio\14.0\VC\Runtimes\x64' -ErrorAction SilentlyContinue
        if (-not $runtime -or $runtime.Installed -ne 1 -or [version]$runtime.Version.TrimStart('v') -lt [version]'14.29') {
            $installer = Get-VerifiedInstaller 'https://aka.ms/vc14/vc_redist.x64.exe' 'vc_redist.x64.exe' '' 'Microsoft Corporation'
            Install-Package $installer '/install /quiet /norestart'
        }
        # 2.3 VirtualBox 7.2.22 (SHA256 + firma de Oracle), solo la aplicacion y
        # el adaptador de red host-only; sin reinicio automatico.
        $installer = Get-VerifiedInstaller 'https://download.virtualbox.org/virtualbox/7.2.22/VirtualBox-7.2.22-175245-Win.exe' 'VirtualBox-7.2.22-175245-Win.exe' 'afd0ff1656cbe04ed88ce619594ae021419d97cce89fa9bdc443e9a963f1713f' 'Oracle America'
        Install-Package $installer '--silent --ignore-reboot --msiparams ADDLOCAL=VBoxApplication,VBoxNetworkAdp REBOOT=ReallySuppress'
        $vbox = Find-Tool 'VBoxManage.exe' @("$env:ProgramFiles\Oracle\VirtualBox\VBoxManage.exe")
    }
    if (-not $vagrant) {
        # 2.4 Vagrant 2.4.9 (SHA256 + firma de HashiCorp) mediante msiexec, con registro.
        $installer = Get-VerifiedInstaller 'https://releases.hashicorp.com/vagrant/2.4.9/vagrant_2.4.9_windows_amd64.msi' 'vagrant_2.4.9_windows_amd64.msi' '3bdd967927705872a70c7c98e0576afd5acd9dd73b527695f4d9dd75dd26cbe3' 'HashiCorp'
        Install-Package 'msiexec.exe' ('/i "{0}" /qn /norestart /L*v "{1}"' -f $installer, (Join-Path $cache 'vagrant-install.log'))
        $vagrant = Find-Tool 'vagrant.exe' @("$env:ProgramFiles\Vagrant\bin\vagrant.exe", 'C:\HashiCorp\Vagrant\bin\vagrant.exe')
    }
    # 2.5 Las tres herramientas deben existir ya; comprobar versiones
    # compatibles: VirtualBox 7.0 a 7.2 y Vagrant 2.4.9 o superior (menor que 3.0).
    if (-not $git -or -not $vbox -or -not $vagrant) { throw 'No se han localizado las herramientas tras instalarlas.' }
    $vboxVersion = (& $vbox --version) -join ''
    if ($LASTEXITCODE -ne 0 -or $vboxVersion -notmatch '^7\.[012]\.') { throw "VirtualBox no compatible o no operativo: $vboxVersion" }
    $vagrantText = (& $vagrant --version) -join ''
    if ($LASTEXITCODE -ne 0 -or $vagrantText -notmatch '(\d+\.\d+\.\d+)') { throw 'No se puede verificar Vagrant.' }
    if ([version]$Matches[1] -lt [version]'2.4.9' -or [version]$Matches[1] -ge [version]'3.0') { throw "Version no validada: $vagrantText" }
    # 2.6 Anadir las tres al PATH de esta sesion (sin cambios permanentes).
    $env:PATH = "$(Split-Path $vbox);$(Split-Path $vagrant);$(Split-Path $git);$env:PATH"

    # ===== FASE 3. OBTENER EL REPOSITORIO DE GITHUB =====

    # Repositorio publico: sin credenciales ni cambios de identidad Git global.
    # Opciones de Git: sin asistentes de credenciales, sin cabeceras de
    # autenticacion y sin hooks, para que nada ajeno se ejecute.
    $gitOptions = @('-c', 'credential.helper=', '-c', 'http.extraHeader=',
        '-c', 'http.https://github.com/.extraHeader=', '-c', 'core.hooksPath=NUL')
    # 3.0 Restos: la carpeta del laboratorio existe pero sin un clon utilizable
    # (borrado a medias, copia manual del CSV...). No se borra nada: se aparta con
    # otro nombre, se clona de nuevo y se recuperan el CSV y el estado de Vagrant.
    $previous = $null
    if ((Test-Path -LiteralPath $Directorio) -and
        @(Get-ChildItem -LiteralPath $Directorio -Force).Count -gt 0 -and
        -not (Test-Clone $git $Directorio)) {
        if (-not (Test-LabFolder $Directorio)) { throw 'La carpeta de destino contiene archivos ajenos. Elige una carpeta vacia.' }
        $previous = "$($Directorio.TrimEnd('\')).restos-$(Get-Date -Format yyyyMMdd-HHmmss)"
        Write-Host "La carpeta anterior esta incompleta; se guarda como $previous"
        Move-Item -LiteralPath $Directorio -Destination $previous
    }
    if (Test-Clone $git $Directorio) {
        # 3.A Ya hay un clon: actualizarlo sin perder nada.
        # 3.A.1 El remoto "origin" debe ser este mismo repositorio.
        $origin = (& $git @gitOptions -C $Directorio remote get-url origin) -join ''
        if ($LASTEXITCODE -ne 0 -or $origin -ne $repository) { throw 'El destino pertenece a otro repositorio.' }
        # 3.A.2 Sin cambios locales sin guardar (el CSV y .vagrant estan ignorados).
        $dirty = @(& $git @gitOptions -C $Directorio status --porcelain)
        if ($LASTEXITCODE -ne 0 -or $dirty.Count -gt 0) {
            $dirty | ForEach-Object { Write-Host "  $_" }
            throw 'Hay archivos modificados en la carpeta del laboratorio. Muevelos o renombra la carpeta y repite.'
        }
        # 3.A.3 Estar en la rama main.
        $branch = (& $git @gitOptions -C $Directorio branch --show-current) -join ''
        if ($LASTEXITCODE -ne 0 -or $branch -ne 'main') { throw 'El repositorio debe estar en main; no se cambiaran ramas automaticamente.' }
        # 3.A.4 Traer novedades. Si la historia local ya no coincide (commits
        # propios o historia reescrita en GitHub), se guarda en una rama aparte.
        Invoke-Checked $git ($gitOptions + @('-C', $Directorio, 'fetch', 'origin', 'main'))
        $ahead = (& $git @gitOptions -C $Directorio rev-list --count 'origin/main..HEAD') -join ''
        if ($LASTEXITCODE -ne 0) { throw 'No se puede comparar con GitHub.' }
        if ($ahead -ne '0') {
            $backup = "copia-local-$(Get-Date -Format yyyyMMdd-HHmmss)"
            Write-Host "La copia local difiere de GitHub; se guarda en la rama $backup"
            Invoke-Checked $git ($gitOptions + @('-C', $Directorio, 'branch', $backup))
            Invoke-Checked $git ($gitOptions + @('-C', $Directorio, 'reset', '--hard', 'origin/main'))
        } else {
            # 3.A.5 Lo normal: avanzar sin fusiones (fast-forward).
            Invoke-Checked $git ($gitOptions + @('-C', $Directorio, 'merge', '--ff-only', 'origin/main'))
        }
    } else {
        # 3.B No hay clon: la carpeta no existe o esta vacia; se clona main.
        New-Item -ItemType Directory -Path (Split-Path $Directorio -Parent) -Force | Out-Null
        Invoke-Checked $git ($gitOptions + @('clone', '--branch', 'main', '--single-branch', $repository, $Directorio))
    }
    # 3.C Recuperar de la carpeta apartada el CSV (mismas contrasenas) y el
    # estado de Vagrant (para seguir reconociendo las VMs ya creadas).
    if ($previous) {
        $oldCsv = Join-Path $previous 'data\usuarios.csv'
        if (Test-Path -LiteralPath $oldCsv) { Copy-Item -LiteralPath $oldCsv -Destination (Join-Path $Directorio 'data\usuarios.csv') }
        $oldState = Join-Path $previous '.vagrant'
        if (Test-Path -LiteralPath $oldState) { Copy-Item -LiteralPath $oldState -Destination (Join-Path $Directorio '.vagrant') -Recurse }
    }
    # 3.1 Mostrar la revision exacta obtenida y exigir que haya un Vagrantfile.
    $revision = (& $git -C $Directorio rev-parse HEAD) -join ''
    Write-Host "Codigo obtenido de GitHub: $revision"
    if (-not (Test-Path -LiteralPath (Join-Path $Directorio 'Vagrantfile'))) { throw 'El repositorio no contiene Vagrantfile.' }

    # ===== FASE 4. EJECUTAR EL VAGRANTFILE DEL REPOSITORIO =====
    # Se trabaja dentro de la carpeta del repositorio y se vuelve a la
    # carpeta original al terminar (bloque finally).
    Push-Location -LiteralPath $Directorio
    try {
        # 4.1 Comprobar que el Vagrantfile es valido.
        Invoke-Checked $vagrant @('validate')
        # 4.2 Salida anticipada: con -SoloPreparar termina aqui, sin crear VMs.
        if ($SoloPreparar) { Write-Host 'Dependencias y repositorio preparados. No se han arrancado VMs.'; return }
        # 4.3 Segunda revision de restos: si VirtualBox se acaba de instalar, puede
        # recuperar el registro de VMs de una instalacion anterior.
        Assert-NoLeftovers $vbox $Directorio
        # 4.3b Crear o arrancar las cuatro VMs con VirtualBox (no destruye ninguna).
        Invoke-Checked $vagrant @('up', '--provider=virtualbox')
        # 4.4 Mostrar el estado final.
        Invoke-Checked $vagrant @('status')
        # 4.5 Opcional: configurar los servicios con Ansible.
        if ($Desplegar) {
            & (Join-Path $Directorio 'scripts\desplegar.ps1')
            if ($LASTEXITCODE -ne 0) { throw 'El despliegue con Ansible no ha terminado.' }
        }
        Write-Host "Laboratorio arrancado desde GitHub. Gestion: cd '$Directorio'; vagrant status"
    } finally { Pop-Location }
} catch {
    # Cualquier error de las fases anteriores acaba aqui: mensaje en rojo y
    # codigo de salida 1.
    Write-Host "ERROR: $($_.Exception.Message)" -ForegroundColor Red
    exit 1
}
