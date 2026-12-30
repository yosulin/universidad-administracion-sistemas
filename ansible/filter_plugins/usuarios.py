"""Lectura y validacion del CSV academico, sin mostrar contrasenas en errores.

Filtro de Ansible `usuarios_csv`. Se usa en group_vars/all.yml para cargar
data/usuarios.csv. Si algo es incorrecto, lanza ValueError con la fila, pero
sin escribir nunca el valor de una contrasena.
"""

import csv
import io
import re
from collections import Counter

# Columnas obligatorias y en este orden exacto.
FIELDS = ("usuario", "nombre", "apellidos", "rol", "contrasena_inicial", "uidNumber")


def usuarios_csv(text, require_passwords=True, include_passwords=True):
    # require_passwords: exigir contrasena inicial de 16+ caracteres (alta de
    #   cuentas). include_passwords: False quita la columna de la salida, para
    #   los playbooks que no necesitan contrasenas.

    # Paso 1. Abrir el texto como CSV (se ignora una marca BOM inicial) y
    # comprobar que la cabecera es exactamente la esperada.
    reader = csv.DictReader(io.StringIO(text.lstrip("\ufeff")))
    if reader.fieldnames != list(FIELDS):
        raise ValueError("Cabecera CSV incorrecta; consulta data/usuarios.ejemplo.csv")
    users = []
    names, ids = set(), set()

    # Paso 2. Validar fila a fila (la fila 1 es la cabecera, por eso se
    # empieza a contar en 2).
    for number, row in enumerate(reader, 2):
        # 2a. Ninguna fila con columnas de mas o de menos.
        if None in row or any(value is None for value in row.values()):
            raise ValueError(f"Numero de columnas incorrecto en fila {number}")
        # 2b. Quitar espacios sobrantes, salvo en la contrasena, que se respeta.
        row = {key: (value if key == "contrasena_inicial" else value.strip()) for key, value in row.items()}
        # 2c. Rechazar caracteres de control que podrian alterar LDAP o SSH.
        if any(any(char in value for char in ("\x00", "\r", "\n")) for value in row.values()):
            raise ValueError(f"Caracter de control no permitido en fila {number}")
        # 2d. Usuario: minusculas, cifras, guion y guion bajo; evita inyectar
        # texto en el DN de LDAP. Ademas, sin duplicados.
        if not re.fullmatch(r"[a-z][a-z0-9_-]{2,30}", row["usuario"]):
            raise ValueError(f"Nombre de usuario no valido en fila {number}")
        if row["usuario"] in names:
            raise ValueError(f"Usuario duplicado en fila {number}")
        if not row["nombre"] or not row["apellidos"]:
            raise ValueError(f"Nombre o apellidos vacios en fila {number}")
        # 2e. Solo existen dos roles; no se puede crear otro, p. ej. administrador.
        if row["rol"] not in ("estudiante", "docente"):
            raise ValueError(f"Rol no valido en fila {number}")
        # 2f. uidNumber numerico, entre 20000 y 59999 (nunca root ni UID del
        # sistema) y unico.
        if not re.fullmatch(r"[0-9]+", row["uidNumber"]):
            raise ValueError(f"uidNumber no numerico en fila {number}")
        uid = int(row["uidNumber"])
        if not 20000 <= uid <= 59999 or uid in ids:
            raise ValueError(f"uidNumber fuera de rango o duplicado en fila {number}")
        # 2g. Contrasena inicial larga; el mensaje no repite su valor.
        if require_passwords and len(row["contrasena_inicial"]) < 16:
            raise ValueError(f"Contrasena inicial ausente o demasiado corta en fila {number}")
        # 2h. Fila aceptada: guardar el UID como numero y, si se pide, retirar
        # la contrasena del resultado.
        row["uidNumber"] = uid
        if not include_passwords:
            row.pop("contrasena_inicial")
        names.add(row["usuario"])
        ids.add(uid)
        users.append(row)

    # Paso 3. Exigir exactamente 10 estudiantes y 2 docentes, como el enunciado.
    if Counter(user["rol"] for user in users) != {"estudiante": 10, "docente": 2}:
        raise ValueError("El CSV debe contener exactamente 10 estudiantes y 2 docentes")
    return users


class FilterModule:
    # Registro del filtro con el nombre que se escribe en los playbooks.
    def filters(self):
        return {"usuarios_csv": usuarios_csv}
