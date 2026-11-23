"""Generar un CSV privado de 12 cuentas con contrasenas iniciales aleatorias."""

import argparse
import csv
import os
from pathlib import Path
import secrets
import sys

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "ansible" / "filter_plugins"))
from usuarios import FIELDS, usuarios_csv


def generate(source, destination):
    users = usuarios_csv(source.read_text(encoding="utf-8-sig"), require_passwords=False)
    for user in users:
        user["contrasena_inicial"] = secrets.token_urlsafe(24)
    # O_EXCL impide reemplazar credenciales de una ejecucion anterior.
    descriptor = os.open(destination, os.O_WRONLY | os.O_CREAT | os.O_EXCL, 0o600)
    with os.fdopen(descriptor, "w", encoding="utf-8", newline="") as stream:
        writer = csv.DictWriter(stream, fieldnames=FIELDS)
        writer.writeheader()
        writer.writerows(users)
    return len(users)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--plantilla", type=Path, default=ROOT / "data" / "usuarios.ejemplo.csv")
    parser.add_argument("--salida", type=Path, default=ROOT / "data" / "usuarios.csv")
    args = parser.parse_args()
    try:
        count = generate(args.plantilla, args.salida)
    except (OSError, ValueError) as error:
        parser.exit(1, f"No se genero el CSV: {error}\n")
    print(f"CSV privado generado: {args.salida} ({count} cuentas). No publicarlo en GitHub.")


if __name__ == "__main__":
    main()
