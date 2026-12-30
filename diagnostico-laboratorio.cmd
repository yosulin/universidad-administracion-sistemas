@echo off
rem Doble clic: recoge informacion para diagnosticar un fallo del laboratorio y la
rem deja en un unico archivo, diagnostico-laboratorio.zip, en el Escritorio.
rem Solo lee: no cambia Windows ni las VMs. No incluye contrasenas ni claves.
setlocal
set "LAB_DIAG_FILE=%~f0"
rem El codigo PowerShell va en este mismo archivo, despues de la marca final.
"%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe" -NoProfile -ExecutionPolicy Bypass -Command "$t = Get-Content -LiteralPath $env:LAB_DIAG_FILE -Raw; Invoke-Expression $t.Substring($t.LastIndexOf('#POWERSHELL') + 11)"
pause
exit /b
#POWERSHELL
$ErrorActionPreference = 'Continue'
# Carpeta de salida: el Escritorio (LAB_DIAG_DIR permite cambiarla en pruebas).
$destino = $env:LAB_DIAG_DIR
if (-not $destino) { $destino = [Environment]::GetFolderPath('Desktop') }
$trabajo = Join-Path $env:TEMP "diagnostico-lab-$(Get-Date -Format yyyyMMdd-HHmmss)"
New-Item -ItemType Directory -Path $trabajo -Force | Out-Null
$informe = Join-Path $trabajo 'informe.txt'

# Anade una seccion al informe; si algo falla, apunta el error y sigue.
function Add-Section([string]$Titulo, [scriptblock]$Codigo) {
    Write-Host "Recogiendo: $Titulo"
    $salida = try { & $Codigo | Out-String -Width 200 } catch { "ERROR: $($_.Exception.Message)" }
    Add-Content -LiteralPath $informe -Value "===== $Titulo =====`r`n$salida" -Encoding UTF8
}

Add-Section 'Equipo (fisico o virtual)' {
    Get-CimInstance Win32_ComputerSystem | Format-List Manufacturer, Model, HypervisorPresent, TotalPhysicalMemory
    Get-CimInstance Win32_Processor | Format-List Name, NumberOfCores, NumberOfLogicalProcessors, VirtualizationFirmwareEnabled
    Get-CimInstance Win32_OperatingSystem | Format-List Caption, BuildNumber, FreePhysicalMemory
}
Add-Section 'Funciones de virtualizacion de Windows' {
    Get-CimInstance Win32_OptionalFeature -Filter "Name LIKE '%Hyper%' OR Name LIKE 'VirtualMachinePlatform' OR Name LIKE '%Linux%'" |
        Format-Table Name, InstallState
    Get-CimInstance -Namespace root\Microsoft\Windows\DeviceGuard -ClassName Win32_DeviceGuard |
        Format-List VirtualizationBasedSecurityStatus, SecurityServicesRunning
}

$vbox = "$env:ProgramFiles\Oracle\VirtualBox\VBoxManage.exe"
if (Test-Path -LiteralPath $vbox) {
    Add-Section 'VirtualBox y sus VMs' { & $vbox --version; & $vbox list vms; 'En marcha:'; & $vbox list runningvms }
    foreach ($linea in (& $vbox list vms)) {
        if ($linea -notmatch '^"(universidad-[^"]+)"') { continue }
        $vm = $Matches[1]
        Add-Section "VM $vm" {
            $datos = & $vbox showvminfo $vm --machinereadable
            $datos | Select-String '^(VMState=|memory=|cpus=|Forwarding)'
            # Imagen de la consola, para ver en que punto del arranque esta.
            if ($datos -match 'VMState="running"') { & $vbox controlvm $vm screenshotpng (Join-Path $trabajo "$vm.png") }
            $config = ($datos | Select-String '^CfgFile="(.+)"$').Matches[0].Groups[1].Value -replace '\\\\', '\'
            $log = Join-Path (Split-Path $config) 'Logs\VBox.log'
            Copy-Item -LiteralPath $log -Destination (Join-Path $trabajo "$vm-VBox.log")
            'Lineas relevantes del registro:'
            Select-String -LiteralPath $log -Pattern 'NEM:|HM:|snail|Guru|VERR_|[Hh]eartbeat|Guest Additions' |
                Select-Object -Last 25 | ForEach-Object Line
            # Comprobar si el SSH de la VM llega a presentarse.
            $puerto = $datos | Select-String '^Forwarding\(\d+\)="ssh,tcp,127\.0\.0\.1,(\d+)'
            if ($puerto) {
                $p = [int]$puerto.Matches[0].Groups[1].Value
                try {
                    $cliente = New-Object Net.Sockets.TcpClient('127.0.0.1', $p)
                    $cliente.ReceiveTimeout = 15000
                    $respuesta = (New-Object IO.StreamReader($cliente.GetStream())).ReadLine()
                    "SSH en el puerto ${p}: $respuesta"
                    $cliente.Close()
                } catch { "SSH en el puerto ${p}: sin respuesta" }
            }
        }
    }
} else { Add-Section 'VirtualBox' { 'No instalado' } }

$zip = Join-Path $destino 'diagnostico-laboratorio.zip'
Compress-Archive -Path (Join-Path $trabajo '*') -DestinationPath $zip -Force
Remove-Item -LiteralPath $trabajo -Recurse -Force
Write-Host "`nLISTO. Envia este archivo: $zip" -ForegroundColor Green
if (-not $env:LAB_DIAG_DIR) { Start-Process explorer.exe "/select,`"$zip`"" }
