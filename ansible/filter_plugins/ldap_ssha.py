"""Hash de contrasena inicial compatible con el esquema SSHA de OpenLDAP."""

import base64
import hashlib
import secrets


def ldap_ssha(password):
    salt = secrets.token_bytes(16)
    digest = hashlib.sha1(password.encode("utf-8") + salt).digest()
    return "{SSHA}" + base64.b64encode(digest + salt).decode("ascii")


class FilterModule:
    def filters(self):
        return {"ldap_ssha": ldap_ssha}
