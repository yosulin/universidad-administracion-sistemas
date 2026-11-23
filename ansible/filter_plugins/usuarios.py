"""Lectura y validacion del CSV academico, sin mostrar contrasenas en errores."""

import csv
import io
import re
from collections import Counter

FIELDS = ("usuario", "nombre", "apellidos", "rol", "contrasena_inicial", "uidNumber")


def usuarios_csv(text, require_passwords=True, include_passwords=True):
    reader = csv.DictReader(io.StringIO(text.lstrip("\ufeff")))
    if reader.fieldnames != list(FIELDS):
        raise ValueError("Cabecera CSV incorrecta; consulta data/usuarios.ejemplo.csv")
    users = []
    names, ids = set(), set()
    for number, row in enumerate(reader, 2):
        if None in row or any(value is None for value in row.values()):
            raise ValueError(f"Numero de columnas incorrecto en fila {number}")
        row = {key: (value if key == "contrasena_inicial" else value.strip()) for key, value in row.items()}
        if any(any(char in value for char in ("\x00", "\r", "\n")) for value in row.values()):
            raise ValueError(f"Caracter de control no permitido en fila {number}")
        if not re.fullmatch(r"[a-z][a-z0-9_-]{2,30}", row["usuario"]):
            raise ValueError(f"Nombre de usuario no valido en fila {number}")
        if row["usuario"] in names:
            raise ValueError(f"Usuario duplicado en fila {number}")
        if not row["nombre"] or not row["apellidos"]:
            raise ValueError(f"Nombre o apellidos vacios en fila {number}")
        if row["rol"] not in ("estudiante", "docente"):
            raise ValueError(f"Rol no valido en fila {number}")
        if not re.fullmatch(r"[0-9]+", row["uidNumber"]):
            raise ValueError(f"uidNumber no numerico en fila {number}")
        uid = int(row["uidNumber"])
        if not 20000 <= uid <= 59999 or uid in ids:
            raise ValueError(f"uidNumber fuera de rango o duplicado en fila {number}")
        if require_passwords and len(row["contrasena_inicial"]) < 16:
            raise ValueError(f"Contrasena inicial ausente o demasiado corta en fila {number}")
        row["uidNumber"] = uid
        if not include_passwords:
            row.pop("contrasena_inicial")
        names.add(row["usuario"])
        ids.add(uid)
        users.append(row)
    if Counter(user["rol"] for user in users) != {"estudiante": 10, "docente": 2}:
        raise ValueError("El CSV debe contener exactamente 10 estudiantes y 2 docentes")
    return users


class FilterModule:
    def filters(self):
        return {"usuarios_csv": usuarios_csv}
