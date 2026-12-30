"""Hash de contrasena inicial compatible con el esquema SSHA de OpenLDAP.

Filtro de Ansible `ldap_ssha`, usado en 04_usuarios_csv.yml y
15_usuario_prueba_sin_grupo.yml para que LDAP guarde un hash y no la
contrasena en claro.
"""

import base64
import hashlib
import secrets


def ldap_ssha(password):
    # Paso 1. Sal aleatoria de 16 bytes: dos cuentas con la misma contrasena
    # producen hashes distintos.
    salt = secrets.token_bytes(16)
    # Paso 2. SHA-1 de (contrasena + sal), que es lo que define el esquema SSHA.
    digest = hashlib.sha1(password.encode("utf-8") + salt).digest()
    # Paso 3. Guardar hash y sal juntos en Base64, con el prefijo {SSHA} que
    # OpenLDAP reconoce.
    return "{SSHA}" + base64.b64encode(digest + salt).decode("ascii")


class FilterModule:
    # Registro del filtro con el nombre que se escribe en los playbooks.
    def filters(self):
        return {"ldap_ssha": ldap_ssha}
