# Qué ocurre al ejecutar `iniciar-desde-github.ps1`

Diagrama basado en el código real de `iniciar-desde-github.ps1` y `Vagrantfile`, contrastado con `README.md` y `docs/automatizacion.md` del repositorio
[yosulin/universidad-administracion-sistemas](https://github.com/yosulin/universidad-administracion-sistemas).

> El diagrama recoge el flujo básico. Desde el 30/12/2026 el lanzador trata
> además los restos de intentos anteriores y admite `-Desplegar`; ver la tabla
> «Repetir desde cero» del [README](../README.md).

## 1. Leyenda

Tres tipos de trabajo, que se distinguen por la **cabecera y el fondo del bloque**, y cinco actores, que se distinguen por el **color del paso**.

| Tipo de trabajo | Dónde aparece | Qué incluye |
|---|---|---|
| 🟧 **Instalación de herramientas** | Bloque ③ (naranja) | Git, runtime Visual C++, VirtualBox y Vagrant, solo si faltan |
| 🟩 **Despliegue de infraestructura** | Bloques ⑤ y ⑥ (verde azulado) | Vagrantfile del repositorio, `vagrant up` y las cuatro VMs |
| ⬛ **Preparación previa** | Bloques ①, ②, ④ (gris oscuro) | Comprobaciones del PC y obtención del código desde GitHub |
| ⬜ **Configuración posterior de servicios** | Bloque discontinuo gris | Playbooks de Ansible: preparados, **no ejecutados por el lanzador** |

| Color del paso | Actor |
|---|---|
| Amarillo | Usuario |
| Azul | Lanzador PowerShell |
| Gris azulado | Git y GitHub |
| Verde | Vagrant y VirtualBox |
| Morado | Máquinas virtuales |

Los rombos con borde blanco son decisiones; el borde indica quién la toma. Los finales son verdes (correcto, `exit 0`), ámbar (reinicio necesario, `exit 3010`) o rojos (error, `exit 1`). Las flechas rojas discontinuas son caminos de error.

```mermaid
flowchart LR
    classDef usuario fill:#FFF59D,stroke:#F9A825,color:#3E2F00,stroke-width:1.5px
    classDef ps fill:#BBDEFB,stroke:#1565C0,color:#0D2247,stroke-width:1.5px
    classDef git fill:#CFD8DC,stroke:#455A64,color:#10212B,stroke-width:1.5px
    classDef vag fill:#C8E6C9,stroke:#2E7D32,color:#0B3320,stroke-width:1.5px
    classDef vm fill:#E1BEE7,stroke:#6A1B9A,color:#2D0A3E,stroke-width:1.5px
    classDef okEnd fill:#2E7D32,stroke:#1B5E20,color:#FFFFFF,stroke-width:2px
    classDef warnEnd fill:#FFB300,stroke:#E65100,color:#3E2F00,stroke-width:2px
    classDef errEnd fill:#C62828,stroke:#7F0000,color:#FFFFFF,stroke-width:2px
    classDef later fill:#F5F5F5,stroke:#757575,color:#212121,stroke-width:1.5px,stroke-dasharray:5 5
    classDef catInst fill:#EF6C00,stroke:#BF360C,color:#FFFFFF,stroke-width:1px
    classDef catInfra fill:#00796B,stroke:#004D40,color:#FFFFFF,stroke-width:1px
    classDef catPrev fill:#37474F,stroke:#263238,color:#FFFFFF,stroke-width:1px
    classDef catPost fill:#757575,stroke:#424242,color:#FFFFFF,stroke-width:1px,stroke-dasharray:4 3

    subgraph L1["Quién actúa"]
        direction TB
        A1["👤 Usuario"]:::usuario
        A2["Lanzador PowerShell"]:::ps
        A3["Git y GitHub"]:::git
        A4["Vagrant y VirtualBox"]:::vag
        A5["Máquinas virtuales"]:::vm
    end
    subgraph L2["Tipo de trabajo"]
        direction TB
        B1(["③ Instalación de herramientas<br/>Git, VC++, VirtualBox, Vagrant"]):::catInst
        B2(["⑤⑥ Despliegue de infraestructura<br/>Vagrantfile, vagrant up, 4 VMs"]):::catInfra
        B3(["①②④ Comprobaciones y obtención del código<br/>sin instalar ni desplegar"]):::catPrev
        B4(["Configuración posterior de servicios<br/>Ansible · no automática"]):::catPost
    end
    subgraph L3["Forma y salida"]
        direction TB
        D1{"Decisión"}
        E1["Fin correcto · exit 0"]:::okEnd
        E2["Reinicio necesario · exit 3010"]:::warnEnd
        E3["Error · exit 1"]:::errEnd
        E4["Fuera del lanzador"]:::later
    end
```

## 2. Diagrama principal

```mermaid
---
config:
  theme: neutral
  flowchart:
    nodeSpacing: 30
    rankSpacing: 34
    padding: 8
    curve: basis
    wrappingWidth: 300
---
flowchart TD
    %% Color del nodo = quién actúa · fondo del bloque = tipo de trabajo
    classDef banner fill:#37474F,stroke:#263238,color:#FFFFFF,stroke-width:1px
    classDef banInst fill:#EF6C00,stroke:#BF360C,color:#FFFFFF,stroke-width:1px
    classDef banInfra fill:#00796B,stroke:#004D40,color:#FFFFFF,stroke-width:1px
    classDef banPost fill:#757575,stroke:#424242,color:#FFFFFF,stroke-width:1px,stroke-dasharray:4 3
    classDef usuario fill:#FFF59D,stroke:#F9A825,color:#3E2F00,stroke-width:1.5px
    classDef usuariod fill:#FFFFFF,stroke:#F9A825,color:#3E2F00,stroke-width:2.5px
    classDef ps fill:#BBDEFB,stroke:#1565C0,color:#0D2247,stroke-width:1.5px
    classDef psd fill:#FFFFFF,stroke:#1565C0,color:#0D2247,stroke-width:2px
    classDef git fill:#CFD8DC,stroke:#455A64,color:#10212B,stroke-width:1.5px
    classDef gitd fill:#FFFFFF,stroke:#455A64,color:#10212B,stroke-width:2px
    classDef vag fill:#C8E6C9,stroke:#2E7D32,color:#0B3320,stroke-width:1.5px
    classDef vm fill:#E1BEE7,stroke:#6A1B9A,color:#2D0A3E,stroke-width:1.5px
    classDef okEnd fill:#2E7D32,stroke:#1B5E20,color:#FFFFFF,stroke-width:2px
    classDef warnEnd fill:#FFB300,stroke:#E65100,color:#3E2F00,stroke-width:2px
    classDef errEnd fill:#C62828,stroke:#7F0000,color:#FFFFFF,stroke-width:2px
    classDef later fill:#F5F5F5,stroke:#757575,color:#212121,stroke-width:1.5px,stroke-dasharray:5 5

    %% ① Inicio
    U1["👤 <b>① Inicio</b><br/>El usuario descarga iniciar-desde-github.ps1 desde GitHub<br/>y lo ejecuta con PowerShell de 64 bits<br/>Opciones: -Directorio · -SoloComprobar · -SoloPreparar"]:::usuario

    %% ② Comprobaciones
    B2(["② COMPROBACIONES DEL PC · solo lectura"]):::banner
    C1{"¿Windows AMD64 de 64 bits<br/>con virtualización?"}:::psd
    C3{"¿Directorio de<br/>destino válido?"}:::psd
    C4["Detecta Git, VirtualBox y Vagrant<br/>Mide RAM libre y disco: 8 GiB de RAM libre<br/>menos las VMs del proyecto ya en marcha, y 50 GiB<br/>Revisa las rutas de red y admite la host-only de VirtualBox"]:::ps
    C5{"¿RAM, disco y red<br/>192.168.200.0/24 correctos?"}:::psd
    C7{"¿Se indicó<br/>-SoloComprobar?"}:::psd
    ERR_REQ["❌ ERROR de requisitos · exit 1<br/>No es Windows AMD64 de 64 bits · sin virtualización<br/>destino UNC o con archivos ajenos<br/>poca RAM o disco · red solapada"]:::errEnd
    END_SC["✅ Fin correcto · exit 0<br/>Solo inspecciona el PC:<br/>no descarga, instala ni arranca nada"]:::okEnd

    %% ③ Instalación
    subgraph S3[" "]
        B3(["③ INSTALACIÓN DE HERRAMIENTAS"]):::banInst
        P1{"¿Falta alguna<br/>herramienta?"}:::psd
        P2["Descarga desde la fuente oficial, en este orden<br/>Git 2.56.1 → VirtualBox 7.2.22 → Vagrant 2.4.9<br/>Antes de VirtualBox, runtime Visual C++ x64 si falta o es antiguo"]:::ps
        P3{"¿SHA256 y firma válidos?<br/>VC++: solo firma Microsoft"}:::psd
        P5{"¿El usuario acepta<br/>el aviso UAC?"}:::usuariod
        P7{"¿Código de salida<br/>del instalador?"}:::psd
        P8{"¿VirtualBox 7.0 a 7.2<br/>y Vagrant 2.4.9 a 2.x?"}:::psd
        ERR_INST["❌ ERROR de instalación · exit 1<br/>Hash o firma inválidos · UAC rechazado<br/>instalador fallido · versión no validada"]:::errEnd
        REBOOT["⚠️ Requiere reinicio · exit 3010<br/>Se detiene: el usuario reinicia Windows<br/>y vuelve a ejecutar el lanzador"]:::warnEnd
    end

    %% ④ Repositorio
    B4(["④ GIT Y GITHUB · repositorio público, sin credenciales"]):::banner
    R1{"¿Existe copia local<br/>con .git?"}:::psd
    R2["git clone desde GitHub<br/>--branch main --single-branch"]:::git
    R3{"¿Remoto y rama main correctos,<br/>sin cambios locales?"}:::gitd
    R5{"¿Sin commits locales<br/>sin publicar?"}:::gitd
    R6["git merge --ff-only origin/main<br/>actualización fast-forward"]:::git
    R7["Muestra la revisión obtenida<br/>git rev-parse HEAD<br/>Localiza el Vagrantfile del repositorio"]:::git
    ERR_REPO["❌ ERROR de repositorio · exit 1<br/>Otro remoto u otra rama · cambios o commits locales<br/>fallo de git · sin Vagrantfile<br/>El trabajo local se conserva"]:::errEnd

    %% ⑤ ⑥ Vagrant
    subgraph S5[" "]
        B5(["⑤ DESPLIEGUE DE INFRAESTRUCTURA"]):::banInfra
        V1["vagrant validate<br/>sobre el Vagrantfile del repositorio descargado<br/>El lanzador no define las VMs"]:::vag
        V2{"¿Se indicó<br/>-SoloPreparar?"}:::psd
        V3["vagrant up --provider=virtualbox<br/>⑥ Trabajo de Vagrant y VirtualBox: ver el diagrama de detalle"]:::vag
        VMS["Cuatro máquinas virtuales<br/>srv-universidad · Debian 13 · 192.168.200.10<br/>lab01 · Debian 13 · 192.168.200.21<br/>lab02 · Debian 13 · 192.168.200.22<br/>lab03 · Kali Rolling · 192.168.200.23"]:::vm
        V4["vagrant status"]:::vag
        ERR_VAG["❌ ERROR de Vagrant · exit 1<br/>validate, up o status terminan con error"]:::errEnd
        END_SP["✅ Fin correcto · exit 0<br/>Herramientas y repositorio listos y validados<br/>no se arrancan VMs"]:::okEnd
        END_OK["✅ Laboratorio virtual arrancado · exit 0<br/>Es el resultado del lanzador"]:::okEnd
    end

    subgraph SLATER[" "]
        BP(["FASE POSTERIOR · CONFIGURACIÓN DE SERVICIOS"]):::banPost
        A1["Fuera del lanzador<br/>Playbooks de Ansible 01 a 15 en ansible/<br/>OpenLDAP con StartTLS · NFS · clientes LDAP · autofs<br/>sudo · pam_access · cuotas · caducidad<br/>Preparados, pero sin aplicar ni probar<br/>Necesitan un nodo de control Linux (propuesto: srv-universidad)"]:::later
    end

    U1 --> B2
    B2 --> C1
    C1 -- Sí --> C3
    C3 -- Sí --> C4
    C4 --> C5
    C5 -- Sí --> C7
    C7 -- Sí --> END_SC
    C1 -- No --> ERR_REQ
    C3 -- No --> ERR_REQ
    C5 -- No --> ERR_REQ

    C7 -- No --> B3
    B3 --> P1
    P1 -- Sí --> P2
    P2 --> P3
    P3 -- Sí --> P5
    P5 -- "Sí · instalador silencioso" --> P7
    P7 -- "0 · siguiente herramienta" --> P1
    P1 -- "No · se reutilizan sin actualizar" --> P8
    P3 -- No --> ERR_INST
    P5 -- No --> ERR_INST
    P7 -- "otro código" --> ERR_INST
    P8 -- No --> ERR_INST
    P7 -- "3010" --> REBOOT

    P8 -- "Sí · añade al PATH" --> B4
    B4 --> R1
    R1 -- No --> R2
    R1 -- Sí --> R3
    R3 -- "Sí · git fetch" --> R5
    R5 -- "Sí" --> R6
    R2 --> R7
    R6 --> R7
    R3 -- No --> ERR_REPO
    R5 -- No --> ERR_REPO
    R7 -- "sin Vagrantfile" --> ERR_REPO

    R7 --> B5
    B5 --> V1
    V1 -- "válido" --> V2
    V1 -- falla --> ERR_VAG
    V2 -- Sí --> END_SP
    V2 -- No --> V3
    V3 -- falla --> ERR_VAG
    V3 ==> VMS
    VMS ==> V4
    V4 -- falla --> ERR_VAG
    V4 --> END_OK

    END_OK -. "Ejecución posterior; no automática" .-> BP
    BP --> A1

    style S3 fill:#FFF3E0,stroke:#EF6C00,stroke-width:3px,color:#BF360C
    style S5 fill:#E0F2F1,stroke:#00796B,stroke-width:3px,color:#004D40
    style SLATER fill:#EEEEEE,stroke:#757575,stroke-width:2px,stroke-dasharray:6 6,color:#424242

    %% Flechas de error en rojo discontinuo
    linkStyle 7,8,9,18,19,20,21,31,32,33,37,40,43 stroke:#C62828,stroke-dasharray:4 3
```

## 3. Detalle de `vagrant up` (bloque ⑥)

El diagrama principal resume este bloque en un solo paso para no saturarlo. Todo lo que aparece aquí sale del `Vagrantfile` del repositorio, no del lanzador.

```mermaid
---
config:
  theme: neutral
  flowchart:
    nodeSpacing: 30
    rankSpacing: 36
    curve: basis
    wrappingWidth: 300
---
flowchart TD
    classDef vag fill:#C8E6C9,stroke:#2E7D32,color:#0B3320,stroke-width:1.5px
    classDef vagd fill:#FFFFFF,stroke:#2E7D32,color:#0B3320,stroke-width:2px
    classDef vm fill:#E1BEE7,stroke:#6A1B9A,color:#2D0A3E,stroke-width:1.5px
    classDef ps fill:#BBDEFB,stroke:#1565C0,color:#0D2247,stroke-width:1.5px
    classDef okEnd fill:#2E7D32,stroke:#1B5E20,color:#FFFFFF,stroke-width:2px

    subgraph S6["⑥ Vagrant + VirtualBox · despliegue de infraestructura · cada paso se aplica a las cuatro VMs"]
        IN["vagrant up --provider=virtualbox<br/>lanzado desde la carpeta del repositorio"]:::ps
        W1{"¿Imagen base fijada<br/>ya en la caché de Vagrant?"}:::vagd
        W2["Descarga la imagen · requiere Internet<br/>Debian: bento/debian-13 202510.26.0<br/>Kali: kalilinux/rolling 2026.2.0"]:::vag
        W3["Reutiliza la imagen en caché"]:::vag
        W4{"¿Existe ya la VM<br/>del proyecto?"}:::vagd
        W5["Crea la VM desde la imagen<br/>nombre universidad-NOMBRE · sin ventana gráfica"]:::vag
        W6["Arranca la VM existente<br/>No la destruye"]:::vag
        W7["Aplica CPU, RAM y hostname<br/>NAT con SSH solo en 127.0.0.1<br/>Red privada host-only 192.168.200.0/24"]:::vag
        W8["Espera el arranque hasta 600 s<br/>y gestiona el acceso SSH con claves de Vagrant<br/>La carpeta del anfitrión no se comparte"]:::vag
        W9{"¿Es lab03<br/>Kali?"}:::vagd
        W10["Ajuste de red de Kali al crear la VM<br/>NetworkManager deja de gestionar eth1<br/>y systemd-networkd aplica la IP privada"]:::vag
        VM1["srv-universidad<br/>Debian 13 · 192.168.200.10<br/>2 vCPU · 2048 MB"]:::vm
        VM2["lab01<br/>Debian 13 · 192.168.200.21<br/>1 vCPU · 1024 MB"]:::vm
        VM3["lab02<br/>Debian 13 · 192.168.200.22<br/>1 vCPU · 1024 MB"]:::vm
        VM4["lab03<br/>Kali Rolling · 192.168.200.23<br/>1 vCPU · 2048 MB"]:::vm
    end
    OUT["Vuelve al lanzador: vagrant status<br/>y laboratorio arrancado"]:::okEnd

    IN --> W1
    W1 -- No --> W2
    W1 -- Sí --> W3
    W2 --> W4
    W3 --> W4
    W4 -- No --> W5
    W4 -- Sí --> W6
    W5 --> W7
    W6 --> W7
    W7 --> W8
    W8 --> W9
    W9 -- "No" --> VM1 & VM2 & VM3
    W9 -- "Sí" --> W10
    W10 --> VM4
    VM1 ==> OUT
    VM2 ==> OUT
    VM3 ==> OUT
    VM4 ==> OUT

    style S6 fill:#E0F2F1,stroke:#00796B,stroke-width:3px,color:#004D40
```

## 4. Explicación para la demostración (1 a 2 minutos)

> **Idea central:** el lanzador no contiene el laboratorio. Prepara el PC, descarga el repositorio de GitHub y ejecuta el `Vagrantfile` que hay en él. Un solo script, un solo comando.

1. **Inicio.** El usuario descarga un script de PowerShell desde GitHub y lo ejecuta con PowerShell de 64 bits.
2. **Comprobaciones.** Antes de tocar nada, el script revisa que el PC sirve: Windows AMD64 con virtualización activada, un directorio de destino local, 8 GiB de RAM libres, 50 GiB de disco y que la red `192.168.200.0/24` no choque con otra existente. Si se lanza con `-SoloComprobar`, termina aquí sin cambiar nada.
3. **Herramientas.** Si ya hay Git, VirtualBox o Vagrant, los reutiliza. Si falta alguno, lo descarga de su fuente oficial, comprueba la firma digital y el hash SHA256, y lo instala pidiendo permiso a Windows (aviso UAC). Si un instalador pide reiniciar, el script se detiene: se reinicia Windows y se vuelve a ejecutar.
4. **Código.** Clona el repositorio público. Si ya existe, solo lo actualiza cuando es seguro (fast-forward); si hay cambios o commits locales, se detiene y los conserva. Muestra la revisión exacta que obtuvo.
5. **Ejecución.** Ejecuta `vagrant validate`. Con `-SoloPreparar` termina aquí; si no, ejecuta `vagrant up --provider=virtualbox` y `vagrant status`.
6. **Trabajo de Vagrant.** Descarga o reutiliza las imágenes fijadas (Debian 13 y Kali Rolling) y crea o arranca las cuatro máquinas con sus CPU, RAM, hostname, NAT y red privada. A Kali le aplica un pequeño ajuste de red.
7. **Resultado.** Cuatro VMs arrancadas: `srv-universidad` (192.168.200.10), `lab01` (.21), `lab02` (.22) y `lab03` Kali (.23).

**Lo que el lanzador no hace** (conviene decirlo en voz alta): no instala Ansible, OpenLDAP ni NFS. Los playbooks de Ansible ya están en el repositorio, pero se ejecutarán en una fase posterior desde un nodo de control Linux que todavía no se ha elegido. El resultado es un **laboratorio virtual arrancado**, no los servicios universitarios configurados y validados.

## 5. Fidelidad al código: detalles que conviene conocer

- **RAM:** el script exige **8 GiB libres** (restando la RAM de las VMs de este proyecto que ya estén en marcha, con un mínimo de 2 GiB), aunque las cuatro VMs suman 6 GiB. El README recomienda también 8 GiB libres.
- **Verificación de descargas:** Git, VirtualBox y Vagrant usan SHA256 fijado más firma Authenticode válida. VirtualBox y Vagrant, además, comprueban el firmante (Oracle y HashiCorp). Para Git el código solo exige firma válida, sin firmante concreto. El runtime Visual C++ no tiene SHA256 fijado: se exige firma válida de Microsoft.
- **«Reutilizar» no significa «aceptar cualquier versión»:** tras la fase de instalación, el script exige VirtualBox 7.0 a 7.2 y Vagrant 2.4.9 o superior y anterior a 3.0. Una herramienta existente fuera de ese rango produce un error, no una actualización.
- **Orden de comprobaciones:** el chequeo de red va después de RAM y disco; `-SoloComprobar` termina tras todos ellos y no verifica versiones de herramientas.
- **Códigos de salida:** `0` en éxito, `-SoloComprobar` y `-SoloPreparar`; `3010` si un instalador pide reiniciar; `1` en cualquier error.
- **Imágenes y SSH:** el lanzador no descarga imágenes. Lo hace Vagrant, con las versiones que fija el `Vagrantfile` (`bento/debian-13` 202510.26.0, `kalilinux/rolling` 2026.2.0). El acceso SSH usa las claves que gestiona Vagrant, con el puerto NAT ligado a `127.0.0.1`.
- **Estado de la validación según el README:** el lanzador se probó con sintaxis, modo de inspección, clonación real y validación del `Vagrantfile` con herramientas ya instaladas. La instalación completa en un Windows limpio sigue **pendiente de prueba**, y las pruebas funcionales de LDAP, NFS, PAM y permisos están pendientes porque aún no se han aplicado los playbooks.
