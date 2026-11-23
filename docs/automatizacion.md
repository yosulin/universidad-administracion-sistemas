# Scripts de la Actividad 1

Requisitos extraídos del enunciado facilitado: 10 estudiantes, 2 docentes,
3 clientes y un servidor que reúne OpenLDAP y NFS. Cada script debe cumplir
un solo objetivo. Entrega: 13/01/2027; vídeo de un máximo de 7 minutos.

## Estado de esta preparación

- **OK:** código separado por responsabilidad, CSV de ejemplo sin secretos,
  generador del CSV privado y pruebas de fuentes y datos.
- **PENDIENTE:** aplicar los playbooks y comprobar LDAP, PAM, NFS y permisos
  en las VMs. No confundir validación de fuentes con funcionamiento real.
- **Fuera de esta entrega de código:** cuotas y caducidad, opcionales en el
  enunciado. Se incorpora el CSV porque también figura entre los entregables.

Vagrant conserva toda la definición de las cuatro VMs. Ansible configurará
sus servicios. El lanzador Windows solo obtiene GitHub y ejecuta Vagrant;
no instala Ansible ni aplica automáticamente estos playbooks.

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

No se incluye un playbook que combine estas responsabilidades. El generador
Python solo produce el CSV privado; los filtros validan sus datos y producen
el hash SSHA de las contraseñas iniciales. Ningún script crea cuentas locales
académicas en cada cliente: las identidades procederán de LDAP.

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

## Preparar el nodo de control en la siguiente fase

Todavía no se ha elegido ni instalado el controlador. Deberá ser un nodo
Linux con Python 3.12 o posterior compatible, acceso a 192.168.200.0/24 y SSH a las cuatro VMs. No ejecutar
Ansible directamente en Windows. Ejemplo de entorno aislado para ese nodo:

```bash
python3 -m venv ~/.venvs/universidad
source ~/.venvs/universidad/bin/activate
python -m pip install ansible-core==2.20.11
cd ansible
ansible-galaxy collection install -r requirements.yml
```

Python debe disponer de venv/pip. Las colecciones quedan fijadas en
requirements.yml. Copiar privadamente la clave de cada VM desde
`.vagrant/machines/NOMBRE/virtualbox/private_key` al controlador en
`~/.ssh/universidad/NOMBRE`, con permisos 0600. Se puede cambiar lab_ssh_key_dir
mediante variables. No publicar estas claves ni habilitar agent forwarding.

Comprobar las huellas de los servidores y registrar las conexiones SSH
confiables antes de usar Ansible. Se mantiene la comprobación de claves de
host. El usuario de conexión es el administrador local vagrant con sudo.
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
unset LAB_LDAP_ADMIN_PASSWORD
```

Ejecutar 11 al final, después de verificar NSS y el acceso del administrador.
La restricción contempla los grupos estudiantes/docentes y root/vagrant como
administradores locales autorizados. Mantener una sesión de administración
abierta durante la comprobación de PAM. Los hosts objetivo son exclusivamente
los del inventario académico; no utilizar este inventario en sistemas ajenos.

## Qué comprobar en las VMs y mostrar en el vídeo

Estas pruebas están **PENDIENTES**, hasta aplicar la configuración:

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

La configuración no ha superado todavía estas pruebas. El vídeo final debe
mostrar código, ejecución y pruebas reales, sin enseñar contraseñas o claves.
Reservar tiempo para la explicación y mantener su duración dentro de 7 minutos.

## Validación del código sin desplegar servicios

```bash
python3 -m pip install -r tests/requirements.txt
python3 -m unittest discover -s tests -v
cd ansible
ansible-playbook --syntax-check 01_servidor_ldap.yml
```

GitHub Actions comprueba las fuentes y ejecuta syntax-check de los once
playbooks con Ansible en Linux, sin conectarse a ninguna VM. Esta validación
no prueba autenticación, montajes ni permisos reales.
