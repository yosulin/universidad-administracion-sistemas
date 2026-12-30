#!/usr/bin/env bash
# OBJETIVO UNICO: dejar un nodo Linux listo para ejecutar los playbooks de
# ansible/ (entorno Python aislado, ansible-core y colecciones fijadas).
# No ejecuta ningun playbook ni modifica las VMs.
#
# Uso, desde la raiz del repositorio en el nodo de control:
#   bash scripts/preparar_controlador.sh
#
# Nodo recomendado: srv-universidad (ya esta en la red 192.168.200.0/24 y es
# Debian 13 con Python 3.13). Tambien sirve cualquier Linux con Python >= 3.12.
set -euo pipefail

# --- Paso 1. Localizar el repositorio a partir de la ruta de este script ---
RAIZ="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
# Carpeta del entorno virtual; se puede cambiar con LAB_VENV=/otra/ruta.
VENV="${LAB_VENV:-$HOME/.venvs/universidad}"
# Carpeta de claves SSH; debe coincidir con lab_ssh_key_dir de group_vars.
CLAVES="$HOME/.ssh/universidad"
# Misma version que usa la validacion automatica de GitHub Actions.
ANSIBLE_CORE="2.20.11"

# --- Paso 2. Exigir Linux y Python 3.12 o posterior (requisito de ansible-core) ---
[ "$(uname -s)" = "Linux" ] || { echo "ERROR: ejecuta esto en un nodo Linux, no en Windows." >&2; exit 1; }
command -v python3 >/dev/null || { echo "ERROR: falta python3." >&2; exit 1; }
python3 -c 'import sys; sys.exit(0 if sys.version_info >= (3, 12) else 1)' \
  || { echo "ERROR: se necesita Python 3.12 o posterior." >&2; exit 1; }

# --- Paso 3. Instalar venv/pip solo si faltan (con sudo) ---
if ! python3 -c 'import venv, ensurepip' 2>/dev/null; then
  echo "Instalando python3-venv con apt..."
  # Lock::Timeout: una VM recien creada puede estar usando apt por su cuenta.
  sudo apt-get -o DPkg::Lock::Timeout=300 update
  sudo apt-get -o DPkg::Lock::Timeout=300 install -y python3-venv
fi

# --- Paso 4. Crear el entorno virtual y instalar ansible-core fijado ---
python3 -m venv "$VENV"
"$VENV/bin/python" -m pip install --quiet --upgrade pip
"$VENV/bin/python" -m pip install --quiet "ansible-core==$ANSIBLE_CORE"

# --- Paso 5. Instalar las colecciones de Ansible con versiones fijadas ---
# Si Galaxy no responde, se usan los repositorios oficiales de GitHub (con git).
if ! "$VENV/bin/ansible-galaxy" collection install -r "$RAIZ/ansible/requirements.yml"; then
  echo "Galaxy no responde; instalando las mismas versiones desde GitHub..."
  if ! command -v git >/dev/null; then
    sudo apt-get -o DPkg::Lock::Timeout=300 update
    sudo apt-get -o DPkg::Lock::Timeout=300 install -y git
  fi
  "$VENV/bin/ansible-galaxy" collection install -r "$RAIZ/ansible/requirements-github.yml"
fi

# --- Paso 6. Preparar la carpeta de claves con permisos privados ---
mkdir -p "$CLAVES"
chmod 700 "$CLAVES"

# --- Paso 7. Avisar de lo que aun falta, sin fallar: son pasos manuales ---
faltan=0
for vm in srv-universidad lab01 lab02 lab03; do
  if [ ! -f "$CLAVES/$vm" ]; then
    echo "AVISO: falta la clave SSH $CLAVES/$vm (copiarla con permisos 0600)."
    faltan=1
  fi
done
if [ ! -f "$RAIZ/data/usuarios.csv" ]; then
  echo "AVISO: falta data/usuarios.csv (genera uno con scripts/generar_csv_usuarios.py o copialo)."
  faltan=1
fi

# --- Paso 8. Resumen final con el comando para activar el entorno ---
echo "Controlador listo. Activa el entorno con: source $VENV/bin/activate"
[ "$faltan" -eq 0 ] || echo "Completa los avisos anteriores antes de lanzar los playbooks."
