"""Generar un CSV privado de 12 cuentas con contrasenas iniciales aleatorias."""

import argparse
import csv
import os
from pathlib import Path
import secrets
import sys

# Paso 1. Reutilizar el validador de los playbooks para que el CSV generado
# cumpla las mismas reglas (10 estudiantes, 2 docentes, UID validos).
ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "ansible" / "filter_plugins"))
from usuarios import FIELDS, usuarios_csv


def generate(source, destination):
    # Paso 2. Leer la plantilla publica (sin contrasenas) y validarla.
    users = usuarios_csv(source.read_text(encoding="utf-8-sig"), require_passwords=False)
    # Paso 3. Dar a cada cuenta una contrasena propia, aleatoria y de 32
    # caracteres (24 bytes), generada con el modulo criptografico `secrets`.
    for user in users:
        user["contrasena_inicial"] = secrets.token_urlsafe(24)
    # Paso 4. Crear el archivo con permisos 0600. O_EXCL impide reemplazar
    # credenciales de una ejecucion anterior: si existe, falla.
    descriptor = os.open(destination, os.O_WRONLY | os.O_CREAT | os.O_EXCL, 0o600)
    with os.fdopen(descriptor, "w", encoding="utf-8", newline="") as stream:
        writer = csv.DictWriter(stream, fieldnames=FIELDS)
        writer.writeheader()
        writer.writerows(users)
    return len(users)


def main():
    # Paso 5. Opciones: plantilla de entrada y archivo de salida.
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--plantilla", type=Path, default=ROOT / "data" / "usuarios.ejemplo.csv")
    parser.add_argument("--salida", type=Path, default=ROOT / "data" / "usuarios.csv")
    args = parser.parse_args()
    # Paso 6. Generar e informar; los errores salen con codigo 1 y sin
    # mostrar nunca contrasenas.
    try:
        count = generate(args.plantilla, args.salida)
    except (OSError, ValueError) as error:
        parser.exit(1, f"No se genero el CSV: {error}\n")
    print(f"CSV privado generado: {args.salida} ({count} cuentas). No publicarlo en GitHub.")


if __name__ == "__main__":
    main()
