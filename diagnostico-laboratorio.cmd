@echo off
rem Este lo uso cuando algo no arranca y no se por que. Junto toda la informacion
rem que me puede dar una pista y la dejo en un zip en el Escritorio.
rem Solo miro, no cambio nada de Windows ni de las maquinas. Tampoco guardo
rem contrasenas ni claves.
setlocal
set "LAB_DIAG_FILE=%~f0"
rem El codigo de PowerShell lo tengo aqui mismo, mas abajo, para llevar un solo archivo.
"%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe" -NoProfile -ExecutionPolicy Bypass -Command "$t = Get-Content -LiteralPath $env:LAB_DIAG_FILE -Raw; Invoke-Expression $t.Substring($t.LastIndexOf('#POWERSHELL') + 11)"
pause
exit /b
#POWERSHELL
$ErrorActionPreference = 'Continue'
# Lo dejo en el Escritorio, que es donde lo encuentro. Con LAB_DIAG_DIR lo cambio
# de sitio cuando hago pruebas.
$destino = $env:LAB_DIAG_DIR
if (-not $destino) { $destino = [Environment]::GetFolderPath('Desktop') }
$trabajo = Join-Path $env:TEMP "diagnostico-lab-$(Get-Date -Format yyyyMMdd-HHmmss)"
New-Item -ItemType Directory -Path $trabajo -Force | Out-Null
$informe = Join-Path $trabajo 'informe.txt'

# Con esto voy anadiendo apartados al informe. Si uno falla, apunto el error y sigo
# con el siguiente, que si no me quedo sin informe.
function Add-Section([string]$Titulo, [scriptblock]$Codigo) {
    Write-Host "Mirando: $Titulo"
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
            # Saco una captura de la pantalla de la maquina, asi veo donde se ha quedado.
            if ($datos -match 'VMState="running"') { & $vbox controlvm $vm screenshotpng (Join-Path $trabajo "$vm.png") }
            $config = ($datos | Select-String '^CfgFile="(.+)"$').Matches[0].Groups[1].Value -replace '\\\\', '\'
            $log = Join-Path (Split-Path $config) 'Logs\VBox.log'
            Copy-Item -LiteralPath $log -Destination (Join-Path $trabajo "$vm-VBox.log")
            'Lineas relevantes del registro:'
            Select-String -LiteralPath $log -Pattern 'NEM:|HM:|snail|Guru|VERR_|[Hh]eartbeat|Guest Additions' |
                Select-Object -Last 25 | ForEach-Object Line
            # Ahora pruebo si la maquina contesta por SSH.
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
Write-Host "`nYa esta. Este es el archivo que tienes que enviar: $zip" -ForegroundColor Green
if (-not $env:LAB_DIAG_DIR) { Start-Process explorer.exe "/select,`"$zip`"" }
