# Guion del vídeo (máximo 7 minutos)

Cada minuto de más resta 0,5 puntos, así que el guion suma **6 min 45 s**. El
vídeo debe mostrar arquitectura, código, instalación/ejecución y el sistema
funcionando. **No grabar el despliegue desde cero** (descarga imágenes y puede
pedir reinicios): grabar con el laboratorio ya construido y los playbooks
aplicados, y ejecutar en directo solo un playbook corto como ejemplo.

> Estado: las demostraciones 1 a 4 se comprobaron el 30/12/2026; las de cuota y
> caducidad están **pendientes**. No mostrar contraseñas ni claves en pantalla
> (`read -s`, y pegar las contraseñas sin que se vean).

## Preparación antes de grabar

- Cuatro VMs arrancadas (`vagrant status`) y los playbooks 01 a 14 aplicados.
- Cuatro terminales abiertas: servidor, lab01, lab02 y lab03 (o dos y se cambia).
- Contraseñas del CSV privado a mano, fuera de pantalla.
- La cuenta de prueba `externo01` creada con el playbook 15.
- Los comandos de abajo copiados en un archivo para pegarlos sin errores.

## Guion con tiempos

| Tiempo | Qué se ve | Qué se dice |
|---|---|---|
| 0:00–1:00 | Tabla de arquitectura del `README.md` (o el diagrama de `docs/diagrama-lanzador.md`) y `vagrant status` | Cuatro VMs: servidor con OpenLDAP y NFS, y tres clientes (dos Debian, un Kali Rolling). Aclarar que las 3 máquinas del laboratorio son los clientes. Los playbooks hacen un objetivo cada uno. |
| 1:00–2:00 | `ls ansible/`, abrir 2 o 3 playbooks (01, 04, 11) y el CSV de ejemplo | Un script, un objetivo. Altas desde CSV con 10 estudiantes y 2 docentes; el hash SSHA; `no_log` para ocultar contraseñas; StartTLS. |
| 2:00–2:45 | En el controlador: `ansible-playbook 10_clientes_sudo.yml` (o 09) | Instalación y ejecución de un playbook real; resto ya aplicado y repetible (idempotente). |
| 2:45–3:30 | Demo 1: `ssh estudiante01@192.168.200.21`, crear archivo; `ssh estudiante01@192.168.200.22`, leerlo | Mismo usuario, dos máquinas, mismos archivos: el home viaja por NFS. |
| 3:30–4:15 | Demo 2: `sudo -l` como estudiante (denegado) y como docente (pide contraseña y autoriza) | Solo el grupo docentes aparece en sudoers. |
| 4:15–4:45 | Demo 3: `getent passwd externo01`, y `ssh externo01@192.168.200.21` rechazado | La cuenta existe en LDAP, pero pam_access la rechaza por no estar en los dos grupos. |
| 4:45–5:30 | Demo 4: estudiante escribe en `/srv/entregas/estudiante01`; docente lo lee; `estudiante02` no puede entrar | Permisos 2750 y ACL por defecto: lectura docente y aislamiento entre estudiantes. |
| 5:30–6:10 | (Opcional) Cuota: `dd` de 70 MB como estudiante falla en 60 MB; `repquota` en el servidor | Límite blando 50 MB, duro 60 MB; docentes 1 GB. |
| 6:10–6:45 | (Opcional) Caducidad: aplicar 14 con fecha pasada y probar el login rechazado; restaurar | shadowExpire en días desde 1970; docentes no caducan. |

## Comandos de cada demostración

Demo 1: mismos archivos en dos máquinas.

```bash
ssh estudiante01@192.168.200.21 'echo hola > ~/prueba.txt; hostname'
ssh estudiante01@192.168.200.22 'cat ~/prueba.txt; hostname'
```

Demo 2: sudo.

```bash
ssh estudiante01@192.168.200.21 'sudo -l'      # debe denegar
ssh docente01@192.168.200.21 'sudo -l'         # pide contraseña y autoriza
```

Demo 3: cuenta válida fuera de los grupos.

```bash
ssh docente01@192.168.200.21 'getent passwd externo01; id externo01'
ssh externo01@192.168.200.21                   # sesión rechazada
```

Demo 4: entregas.

```bash
ssh estudiante01@192.168.200.21 'echo trabajo > /srv/entregas/estudiante01/practica.txt'
ssh docente01@192.168.200.22   'cat /srv/entregas/estudiante01/practica.txt'     # lee
ssh estudiante02@192.168.200.23 'cat /srv/entregas/estudiante01/practica.txt'     # denegado (Kali)
ssh estudiante02@192.168.200.23 'ls /srv/entregas'                                # no lista las ajenas
```

Opcional, cuota.

```bash
ssh estudiante01@192.168.200.21 'dd if=/dev/zero of=~/relleno bs=1M count=70; rm -f ~/relleno'
ssh vagrant@192.168.200.10 'sudo repquota -u /'    # o: vagrant ssh srv-universidad -c "sudo repquota -u /"
```

Opcional, caducidad (desde `ansible/` en el controlador).

```bash
ansible-playbook 14_caducidad_cuentas.yml -e lab_student_expiry_date=2026-01-01
ssh estudiante01@192.168.200.21                # rechazada
ssh docente01@192.168.200.21 'echo entra'      # los docentes no caducan
ansible-playbook 14_caducidad_cuentas.yml      # restaurar 31/07/2027
```

## Después de grabar

Retirar la cuenta de prueba (`-e lab_test_user_state=absent` en el playbook 15),
borrar `practica.txt` y `prueba.txt`, y volver a la fecha de caducidad real.
Revisar el vídeo para confirmar que no aparecen contraseñas, claves ni el
contenido de `data/usuarios.csv`, y que dura 7:00 o menos.
