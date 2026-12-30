# Laboratorio de Administración de Sistemas

Actividad universitaria para preparar una infraestructura Linux reproducible.
Proyecto académico personal, independiente de cualquier entorno empresarial.

Repositorio público: [yosulin/universidad-administracion-sistemas](https://github.com/yosulin/universidad-administracion-sistemas), rama principal `main`.

## Arquitectura

| Máquina | Sistema | Función prevista | vCPU | RAM | IP privada |
|---|---|---|---:|---:|---|
| srv-universidad | Debian 13 | OpenLDAP y NFS | 2 | 2048 MB | 192.168.200.10 |
| lab01 | Debian 13 | Cliente | 1 | 1024 MB | 192.168.200.21 |
| lab02 | Debian 13 | Cliente | 1 | 1024 MB | 192.168.200.22 |
| lab03 | Kali Linux Rolling | Cliente | 1 | 2048 MB | 192.168.200.23 |

**Estado (30/12/2026): playbooks 01 a 11 aplicados y probados en las cuatro VMs.**
LDAP, montajes NFS, sudo, entregas y control de acceso funcionan en lab01,
lab02 y lab03, también después de reiniciar las VMs. Las cuotas y la caducidad
(12 a 14) siguen sin aplicar. Detalle en `docs/infraestructura.md`.

Vagrant define y despliega las VMs, sus imágenes, recursos y redes. Ansible
instala y configura los sistemas y servicios con
playbooks separados por responsabilidad. GitHub conserva el código para
reconstruir el laboratorio. El nodo controlador de Ansible es `srv-universidad`.

## Requisitos e instalación

- Windows x86-64 con virtualización por hardware habilitada.
- Oracle VirtualBox 7.2 estable y HashiCorp Vagrant 2.4.9.
- Git; GitHub CLI solo es necesario para publicar el proyecto.
- 6 GiB de RAM para las VMs, más memoria libre para Windows y el hipervisor;
  se recomienda disponer de al menos 8 GiB libres antes de arrancar las cuatro.
- Espacio libre suficiente para las imágenes base y cuatro discos de crecimiento
  dinámico; reservar al menos 50 GiB y revisar el consumo posteriormente.

Descargar los instaladores para Windows AMD64 desde
[Oracle](https://www.virtualbox.org/wiki/Downloads) y
[HashiCorp](https://releases.hashicorp.com/vagrant/2.4.9/).
Verificar SHA256 y firma digital antes de instalar con permisos administrativos.
No se necesita Extension Pack ni plugins de Vagrant. No desactivar Hyper-V,
WSL2, VBS ni protecciones de Windows. Si se solicita reiniciar, hacerlo antes
del despliegue y con autorización.

Versiones instaladas y comprobadas en este laboratorio: VirtualBox
**7.2.22r175245** y Vagrant **2.4.9**. El instalador de Vagrant solicitó reinicio
(código 3010); no se reinició Windows y se validó todo el laboratorio en esa
sesión. El reinicio del anfitrión queda pendiente cuando el usuario lo decida.
Abrir una terminal nueva para recoger los cambios de PATH del instalador.

```powershell
VBoxManage --version
vagrant --version
```

## Crear y utilizar el laboratorio

### Desde otro PC Windows: lanzador de GitHub

No hace falta tener previamente Git, Vagrant, VirtualBox ni el repositorio.
Descargar el lanzador y ejecutarlo con PowerShell de 64 bits:

```powershell
$lanzador = Join-Path $env:TEMP 'universidad-iniciar-desde-github.ps1'
Invoke-WebRequest 'https://raw.githubusercontent.com/yosulin/universidad-administracion-sistemas/main/iniciar-desde-github.ps1' -OutFile $lanzador -UseBasicParsing
powershell.exe -ExecutionPolicy Bypass -File $lanzador
```

El lanzador instala Git, VirtualBox 7.2.22 y Vagrant 2.4.9 si faltan; añade
el runtime Microsoft Visual C++ si VirtualBox lo necesita. Descarga desde
fuentes oficiales y verifica las firmas; Git, VirtualBox y Vagrant también
usan SHA256 fijados. Reutiliza las herramientas existentes compatibles, sin
actualizarlas silenciosamente. La instalación requiere aceptar los avisos UAC.
Si un instalador devuelve 3010, se detiene: reiniciar Windows cuando proceda
y repetir el mismo comando. No reinicia automáticamente ni cambia Hyper-V,
WSL2, VBS, firewall o la política global de ejecución de PowerShell.

Después clona este repositorio público en
`%USERPROFILE%\Laboratorios\universidad-administracion-sistemas`, obtiene main
y ejecuta **su Vagrantfile** con `vagrant validate`, `vagrant up --provider=virtualbox`
y `vagrant status`. No necesita cuenta GitHub ni GitHub CLI y no publica nada.
Las VMs y sus recursos siguen definidos exclusivamente en el Vagrantfile;
el lanzador solo prepara el PC y obtiene y ejecuta el código del repositorio.

En ejecuciones posteriores actualiza main mediante fast-forward. Se detiene
si hay cambios, commits locales, otra rama o un remoto diferente, conservándolo
todo. No destruye VMs. Comprueba virtualización, memoria, disco y solapamientos
de red antes de empezar; no cierra aplicaciones ni cambia redes ajenas.

Opciones del lanzador:

```powershell
# Solo inspeccionar el PC, sin descargas ni cambios.
powershell.exe -ExecutionPolicy Bypass -File $lanzador -SoloComprobar

# Instalar dependencias, obtener el repositorio y validarlo, sin arrancar VMs.
powershell.exe -ExecutionPolicy Bypass -File $lanzador -SoloPreparar

# Para reutilizar una copia existente, indicar su directorio real.
powershell.exe -ExecutionPolicy Bypass -File $lanzador -Directorio 'C:\Laboratorios\universidad-administracion-sistemas'
```

No ejecutar contra una segunda copia si las VMs del proyecto ya existen en
ese PC: utilizar la carpeta original mediante `-Directorio`. El lanzador no
instala OpenLDAP, NFS ni Ansible. Las pruebas funcionales de las VMs constan
en `docs/infraestructura.md`; `vagrant up` no sustituye esas pruebas.
Validación del lanzador: sintaxis y modo de inspección con Windows PowerShell
5.1; clonación real desde GitHub y validación del Vagrantfile con herramientas
ya instaladas. La instalación completa en un Windows limpio está pendiente
de prueba; no se reinstalaron herramientas ni se crearon VMs para esta comprobación.

### Uso manual desde el repositorio

Ejecutar desde el directorio de este repositorio:

```powershell
vagrant validate
vagrant up --provider=virtualbox
vagrant status
```

Tras el primer despliegue, `vagrant up` vuelve a arrancar las máquinas.
Las tres Debian usan `bento/debian-13`, versión fija `202510.26.0`; Kali usa
la imagen oficial `kalilinux/rolling`, versión fija `2026.2.0`. Ambas son
VirtualBox AMD64. Fijar una versión de la imagen conserva un punto de partida
reproducible; Kali continúa utilizando la rama `kali-rolling`.
La descarga inicial requiere Internet. Debian aporta 64 GiB virtuales por VM;
Kali, 86 GB decimales (unos 80 GiB). El consumo físico crece con los datos.
La imagen oficial Kali incluye Xfce y herramientas preinstaladas; se conservan
y VirtualBox se ejecuta sin ventana gráfica. Un ajuste breve de red en el
Vagrantfile evita que NetworkManager interfiera con la IP privada aplicada
por systemd-networkd. Se ejecuta automáticamente al crear Kali y persiste
tras apagarla; no instala paquetes ni configura servicios académicos.

Para ampliar una instalación que ya tenga las tres Debian, desplegar solo Kali:

```powershell
vagrant validate
vagrant up lab03 --provider=virtualbox
vagrant status
```

```powershell
vagrant ssh srv-universidad
vagrant ssh lab01
vagrant ssh lab02
vagrant ssh lab03
```

Se conserva el usuario administrativo de la imagen y el acceso con claves
gestionado por Vagrant. Dentro de cada VM, `sudo -n true` permite comprobar sudo.

```powershell
vagrant halt
vagrant up
```

Para detener y arrancar únicamente Kali: `vagrant halt lab03` y
`vagrant up lab03`. No es necesario recrear las Debian para incorporar Kali.

Cada VM utiliza NAT para Internet y una interfaz privada host-only en
`192.168.200.0/24`. No se usa puente. SSH por NAT queda ligado a `127.0.0.1`;
Vagrant puede ajustar el puerto de cada VM para evitar colisiones. La red
host-only permite acceso desde el anfitrión. No se publican LDAP ni NFS.
La carpeta del repositorio no se comparte automáticamente con las VMs.

### Repetir desde cero (pruebas y grabación)

1. Doble clic en [limpiar-laboratorio.cmd](limpiar-laboratorio.cmd): borra las
   cuatro VMs `universidad-*` y sus restos, tras escribir `BORRAR`. Conserva el
   CSV y las imágenes descargadas. `limpiar-laboratorio.cmd -WhatIf` solo lista.
2. Opcional: desinstalar VirtualBox desde Windows y reiniciar.
3. Doble clic en `instalar-laboratorio.cmd`.

El lanzador nunca borra VMs. Ante restos de intentos anteriores:

| Resto | Qué hace |
|---|---|
| Descarga cortada o dañada | La borra y la descarga de nuevo |
| Carpeta del laboratorio incompleta | La renombra, clona otra vez y recupera el CSV y `.vagrant` |
| Copia con historia distinta de GitHub | La guarda en una rama `copia-local-…` y se actualiza |
| VMs o carpetas `universidad-*` de otro intento | Se detiene e indica que se ejecute la limpieza |
| Archivos del repositorio modificados | Se detiene sin tocarlos |

### Despliegue completo con un comando

**Con doble clic:** descargar [instalar-laboratorio.cmd](instalar-laboratorio.cmd)
(en GitHub, botón «Download raw file») y ejecutarlo. Hace lo mismo que el comando
siguiente. Windows puede avisar por tratarse de un archivo descargado.

En PowerShell de 64 bits, el mismo lanzador con `-Desplegar` crea las VMs y
después aplica los playbooks 01 a 11:

```powershell
$lanzador = Join-Path $env:TEMP 'universidad-iniciar-desde-github.ps1'
Invoke-WebRequest 'https://raw.githubusercontent.com/yosulin/universidad-administracion-sistemas/main/iniciar-desde-github.ps1' -OutFile $lanzador -UseBasicParsing
powershell.exe -ExecutionPolicy Bypass -File $lanzador -Desplegar
```

La primera vez pide la plantilla de contraseña de las cuentas (con `{usuario}`;
Intro las genera aleatorias) y la contraseña del administrador LDAP (16 o más).
Deja `data/usuarios.csv` en la carpeta del proyecto. Con las VMs ya arrancadas
basta `.\scripts\desplegar.ps1`. No aplica cuotas ni caducidad (12 a 14).

Comprobado el 30/12/2026: `desplegar.ps1` contra las VMs ya desplegadas, con y
sin CSV previo. **Pendiente:** el comando completo en un PC limpio.

## Eliminación controlada

Cuando se decida eliminar exclusivamente este laboratorio, revisar primero
`vagrant status` desde este directorio y ejecutar `vagrant destroy` sin `-f`,
revisando la confirmación de cada máquina. Se perderán sus discos y datos.
Este comando no se ha ejecutado durante la preparación. No eliminar VMs
ajenas al proyecto ni borrar la imagen base si otros proyectos la utilizan.

## Estructura y próximos pasos

- `Vagrantfile`: definición de las cuatro VMs y selección de imagen por máquina.
- `docs/infraestructura.md`: inspección, decisiones y pruebas realmente ejecutadas.
- `data/`: ejemplo público de 10 estudiantes y 2 docentes; CSV real privado excluido de Git.
- `ansible/`: quince playbooks independientes: 11 obligatorios (01 a 11), cuotas
  y caducidad opcionales (12 a 14) y una cuenta de prueba para la demostración (15).
- `scripts/generar_csv_usuarios.py`: genera el CSV privado con contraseñas aleatorias.
- `scripts/preparar_controlador.sh`: prepara el nodo Linux de control de Ansible.
- `scripts/copiar_archivo_privado_a_vm.ps1`: lleva claves SSH o el CSV a una VM.
- `tests/`: comprobaciones de datos, seguridad de plantillas y fuentes.
- `docs/automatizacion.md`: correspondencia con el enunciado y orden de ejecución.
- `docs/guion_video.md`: guion del vídeo de 7 minutos con comandos y demostraciones.
- `docs/diagrama-lanzador.md`: diagrama Mermaid de lo que hace `iniciar-desde-github.ps1`.

## Código de la actividad

Se han separado los objetivos del servidor y de los clientes conforme al
enunciado: OpenLDAP, OU, grupos, usuarios CSV, NFS, homes, entregas, cliente LDAP,
montajes, sudo y acceso, además de las cuotas y la caducidad opcionales.
[Guía de automatización](docs/automatizacion.md).
Se despliegan 4 VMs (las 3 del laboratorio más el servidor); ver la
interpretación del enunciado en la guía.

El ejemplo público contiene doce cuentas ficticias sin contraseñas. Para
obtener el CSV privado que exige la entrega:

```powershell
python scripts/generar_csv_usuarios.py
```

Se crea `data/usuarios.csv`, excluido de Git. Entregar ese archivo por un medio
privado; no escribir contraseñas en el ejemplo público. El generador impide
sobrescribir credenciales existentes. GitHub Actions valida las fuentes y la
sintaxis de Ansible sin conectarse a las VMs. Las cuotas y la caducidad
opcionales están escritas (playbooks 12 a 14) pero sin aplicar ni probar.

No subir `.vagrant/`, discos, imágenes, claves privadas ni contraseñas.
