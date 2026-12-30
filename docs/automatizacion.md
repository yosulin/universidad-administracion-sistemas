# Scripts de la Actividad 1

Requisitos extraídos del enunciado facilitado: 10 estudiantes, 2 docentes,
3 clientes y un servidor que reúne OpenLDAP y NFS. Cada script debe cumplir
un solo objetivo. Entrega: 13/01/2027; vídeo de un máximo de 7 minutos.

**Interpretación de «3 máquinas».** El enunciado habla de un laboratorio con
3 máquinas donde se montan los homes, y de un servidor que aloja OpenLDAP y
NFS. Se despliegan **4 VMs**: las 3 máquinas del laboratorio (clientes) más el
servidor. Conviene confirmarlo con el profesor, porque una cantidad incorrecta
de VMs penaliza 3 puntos, y mencionar esta lectura al inicio del vídeo.

## Estado de esta preparación

- **OK:** código separado por responsabilidad, CSV de ejemplo sin secretos,
  generador del CSV privado y pruebas de fuentes y datos. Todos los scripts
  están comentados paso a paso.
- **OK (30/12/2026):** playbooks 01 a 11 aplicados en las cuatro VMs, sin cambios
  al repetirlos, y pruebas 1 a 7 superadas en lab01, lab02 y lab03. El 15 se
  usó para la prueba 6 y la cuenta se retiró después.
- **PENDIENTE:** cuotas y caducidad (12 a 14), y un despliegue completo desde
  cero con el código final.

Vagrant conserva toda la definición de las cuatro VMs. Ansible configurará
sus servicios. El lanzador Windows solo obtiene GitHub y ejecuta Vagrant;
no instala Ansible ni aplica automáticamente estos playbooks. Es una utilidad
auxiliar, no uno de los scripts de configuración que exige el enunciado.

## Un objetivo por playbook

| Archivo en ansible/ | Objetivo |
|---|---|
| 01_servidor_ldap.yml | Instalar y configurar OpenLDAP con StartTLS |
| 02_unidades_organizativas.yml | Crear las OU personas y grupos |
| 03_grupos_ldap.yml | Crear estudiantes y docentes como posixGroup |
| 04_usuarios_csv.yml | Dar de alta las 12 cuentas y su pertenencia memberUid |
| 05_servidor_nfs.yml | Configurar las exportaciones NFSv4 |
| 06_directorios_home.yml | Crear los homes con UID/GID numéricos |
| 07_directorios_entregas.yml | Configurar directorios y permisos de entregas |
| 08_clientes_ldap.yml | Configurar NSS/PAM y autenticación LDAP en los clientes |
| 09_clientes_nfs.yml | Automontar homes y entregas mediante autofs |
| 10_clientes_sudo.yml | Autorizar sudo con contraseña al grupo docente |
| 11_clientes_acceso.yml | Restringir las sesiones con pam_access |
| 12_activar_cuotas.yml | (Opcional) Activar usrquota en el servidor |
| 13_asignar_cuotas.yml | (Opcional) Fijar 50/60 MB a estudiantes y 1 GB a docentes |
| 14_caducidad_cuentas.yml | (Opcional) shadowExpire de los estudiantes: 31/07/2027 |
| 15_usuario_prueba_sin_grupo.yml | Demostración: cuenta LDAP fuera de los dos grupos |

No se incluye un playbook que combine estas responsabilidades. El generador
Python solo produce el CSV privado; los filtros validan sus datos, producen
el hash SSHA de las contraseñas iniciales y convierten fechas a días desde
1970. Ningún script crea cuentas locales académicas en cada cliente: las
identidades proceden de LDAP.

Scripts de apoyo, fuera de la configuración del ecosistema y con un objetivo
cada uno: `scripts/generar_csv_usuarios.py` (CSV privado),
`scripts/preparar_controlador.sh` (entorno Ansible en el nodo de control) y
`scripts/copiar_archivo_privado_a_vm.ps1` (llevar claves o CSV a una VM).

## Datos y credenciales

`data/usuarios.ejemplo.csv` contiene doce identidades ficticias y contraseñas
vacías. No puede importarse como archivo de credenciales. Generar el CSV real:

```bash
python3 scripts/generar_csv_usuarios.py
```

Se crea `data/usuarios.csv` con contraseñas aleatorias distintas, sin mostrarlas
en terminal ni sobrescribir un CSV anterior. Está excluido de Git y debe
entregarse al profesor por un medio privado, separado del repositorio público.
En Linux se crea con permisos 0600; en Windows revisar los permisos NTFS si
la carpeta está compartida. Conservarlo para repetir la demostración.

Para un laboratorio de prácticas que se va a eliminar, se pueden pedir
contraseñas fáciles de recordar con una plantilla (mínimo 16 caracteres una vez
sustituido `{usuario}`): `python3 scripts/generar_csv_usuarios.py --patron 'TEXTO-{usuario}-TEXTO'`.
La plantilla elegida no se publica. No usar esta opción fuera de un laboratorio.

Cabecera: usuario,nombre,apellidos,rol,contrasena_inicial,uidNumber. La columna
adicional uidNumber fija la identidad numérica para LDAP y NFS. Se admiten
exactamente 10 roles estudiante y 2 docente; UID únicos entre 20000 y 59999.
Los GID son 20000 (estudiantes) y 20001 (docentes), definidos en group_vars.
No cambiar los UID/GID después de crear datos: su migración no está incluida.
El playbook 04 es de altas: no renombra usuarios, elimina cuentas ni restablece
contraseñas de entradas existentes. No regenerar el CSV de un laboratorio en uso.

La contraseña del administrador LDAP no se guarda en archivos publicados.
En Bash, antes de ejecutar los playbooks que la utilizan:

```bash
read -r -s -p 'Contraseña administrativa LDAP (mínimo 16 caracteres): ' LAB_LDAP_ADMIN_PASSWORD
echo
export LAB_LDAP_ADMIN_PASSWORD
```

Las tareas que usan contraseñas emplean no_log. Las conexiones LDAP de clientes
usan StartTLS y verifican el certificado del servidor, distribuido por SSH.
La clave TLS se genera exclusivamente dentro del servidor y no se copia a Git.

## Preparar el nodo de control

El nodo de control es `srv-universidad`. Ya está en 192.168.200.0/24, tiene SSH a las otras tres
VMs y Debian 13 aporta Python 3.13. Si se prefiere otro nodo, debe ser Linux con
Python 3.12 o posterior, acceso a esa red y SSH a las cuatro VMs. No ejecutar
Ansible directamente en Windows (ansible-core no admite Windows como controlador).

En la VM de control (`vagrant ssh srv-universidad`), con el repositorio clonado:

```bash
git clone https://github.com/yosulin/universidad-administracion-sistemas.git
cd universidad-administracion-sistemas
bash scripts/preparar_controlador.sh
source ~/.venvs/universidad/bin/activate
```

El script crea el entorno aislado, instala ansible-core 2.20.11 y las colecciones
fijadas en requirements.yml, y avisa de las claves o del CSV que falten.

Si Ansible Galaxy no responde (devolvió 503 el 30/12/2026), las mismas versiones
se pueden instalar desde sus repositorios oficiales y repetir el script:

```bash
~/.venvs/universidad/bin/ansible-galaxy collection install \
  git+https://github.com/ansible-collections/community.general.git,12.0.0 \
  git+https://github.com/ansible-collections/ansible.posix.git,2.1.0
```

En lugar de `git clone` se puede llevar el código desde Windows con
`git archive` y `vagrant upload`; así se hizo en la prueba del 30/12/2026, y las
claves y el CSV también se copiaron con `vagrant upload`.

Desde Windows, en la carpeta del repositorio, se llevan al controlador las claves
de cada VM (`.vagrant/machines/NOMBRE/virtualbox/private_key`) y el CSV privado,
sin Git ni scp. Cada llamada copia un archivo con permisos 0600:

```powershell
foreach ($vm in 'srv-universidad','lab01','lab02','lab03') {
  .\scripts\copiar_archivo_privado_a_vm.ps1 -Origen ".vagrant\machines\$vm\virtualbox\private_key" -VM srv-universidad -Destino ".ssh/universidad/$vm"
}
.\scripts\copiar_archivo_privado_a_vm.ps1 -Origen data\usuarios.csv -VM srv-universidad -Destino universidad-administracion-sistemas/data/usuarios.csv
```

Se puede cambiar lab_ssh_key_dir mediante variables. No publicar estas claves ni
habilitar agent forwarding. `preparar_controlador.sh` se ha ejecutado en el
servidor; `copiar_archivo_privado_a_vm.ps1` solo se ha comprobado con `-WhatIf`.

Comprobar las huellas de los servidores y registrar las conexiones SSH
confiables antes de usar Ansible. Se mantiene la comprobación de claves de
host. Las tres Debian comparten la misma clave de host porque viene en la
imagen base. El usuario de conexión es el administrador local vagrant con sudo.
El CSV privado también debe estar en data/ del checkout del controlador;
no se descarga desde GitHub.

## Orden de ejecución para el despliegue posterior

Desde ansible/, con el entorno de control preparado y la variable secreta:

```bash
ansible all -m ping
ansible-playbook 01_servidor_ldap.yml
ansible-playbook 02_unidades_organizativas.yml
ansible-playbook 03_grupos_ldap.yml
ansible-playbook 04_usuarios_csv.yml
ansible-playbook 05_servidor_nfs.yml
ansible-playbook 06_directorios_home.yml
ansible-playbook 07_directorios_entregas.yml
ansible-playbook 08_clientes_ldap.yml
ansible-playbook 09_clientes_nfs.yml
ansible-playbook 10_clientes_sudo.yml
ansible-playbook 11_clientes_acceso.yml
# Opcionales del enunciado: cuotas y caducidad.
ansible-playbook 12_activar_cuotas.yml
ansible-playbook 13_asignar_cuotas.yml
ansible-playbook 14_caducidad_cuentas.yml
unset LAB_LDAP_ADMIN_PASSWORD
```

Ejecutar 11 al final de los obligatorios, después de verificar NSS y el acceso
del administrador. La restricción contempla los grupos estudiantes/docentes y
root/vagrant como administradores locales autorizados. Mantener una sesión de
administración abierta durante la comprobación de PAM. Los hosts objetivo son
exclusivamente los del inventario académico; no utilizar este inventario en
sistemas ajenos.

El 12 modifica `/etc/fstab` del servidor (añade `usrquota` a la línea de `/`) y
remonta la raíz; hay que ejecutarlo con cuidado y con la VM accesible por
`vagrant ssh` por si hiciera falta revertirlo. El 15 es solo para la
demostración y se retira después:

```bash
read -r -s -p 'Contraseña de la cuenta de prueba (16+): ' LAB_TEST_USER_PASSWORD; echo; export LAB_TEST_USER_PASSWORD
ansible-playbook 15_usuario_prueba_sin_grupo.yml
# ... demostración ...
ansible-playbook 15_usuario_prueba_sin_grupo.yml -e lab_test_user_state=absent
unset LAB_TEST_USER_PASSWORD
```

## Qué comprobar en las VMs y mostrar en el vídeo

Las pruebas 1 a 7 se superaron el 30/12/2026; las opcionales 8 y 9 están **PENDIENTES**:

1. `getent passwd estudiante01` y `id docente01` en los tres clientes.
2. Inicio SSH real con las contraseñas privadas de estudiante y docente.
3. Crear un archivo en el home desde lab01 y leerlo iniciando sesión desde
   lab02; verificar también el acceso desde Kali. El home será
   `/home/universidad/USUARIO`, sin reemplazar los homes de administradores locales.
4. `sudo -l` como estudiante debe denegar permisos y como docente debe
   autorizar solicitando su contraseña. Se conserva el administrador local.
5. Escribir una entrega en `/srv/entregas/estudiante01`: el propietario puede
   leer/escribir, un docente leer y otro estudiante no puede acceder. Los
   estudiantes atraviesan la carpeta raíz pero no listan las entregas ajenas.
   Setgid conserva el grupo docente y la ACL por defecto da lectura a los
   archivos creados con permisos habituales; no se aplica retroactivamente
   a archivos preexistentes ni impide al propietario cambiar sus permisos.
6. Probar una cuenta válida fuera de los grupos permitidos y verificar el
   rechazo de sesión; retirar posteriormente la cuenta temporal de prueba.
7. Comprobar persistencia de montajes y repetir los playbooks para revisar
   idempotencia. El certificado inicial no se rota automáticamente.
8. (Opcional) Cuota: en el servidor, `sudo repquota -u /` muestra los límites
   (51200/61440 KiB para estudiantes, 1048576 KiB para docentes). Como
   estudiante, `dd if=/dev/zero of=~/relleno bs=1M count=70` debe detenerse en
   unos 60 MB con «Disk quota exceeded». Borrar `~/relleno` después.
9. (Opcional) Caducidad: con `-e lab_student_expiry_date=2026-01-01` (fecha
   pasada) el estudiante ya no inicia sesión, aunque `getent passwd` lo siga
   mostrando; un docente sí entra. Repetir el playbook 14 sin `-e` para
   restaurar el 31/07/2027.

El vídeo final debe
mostrar código, ejecución y pruebas reales, sin enseñar contraseñas o claves.
Reservar tiempo para la explicación y mantener su duración dentro de 7 minutos.
Guion con tiempos y comandos: [guion_video.md](guion_video.md).

## Validación del código sin desplegar servicios

```bash
python3 -m pip install -r tests/requirements.txt
python3 -m unittest discover -s tests -v
cd ansible
ansible-playbook --syntax-check 01_servidor_ldap.yml
```

GitHub Actions comprueba las fuentes y ejecuta syntax-check de los quince
playbooks con Ansible en Linux, sin conectarse a ninguna VM. Esta validación
no prueba autenticación, montajes ni permisos reales.
