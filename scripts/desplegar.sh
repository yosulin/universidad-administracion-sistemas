#!/usr/bin/env bash
# OBJETIVO UNICO: ejecutar en orden los playbooks obligatorios (01 a 11) desde
# el nodo de control. Lo llama scripts/desplegar.ps1, que antes copia el codigo,
# las claves SSH y las huellas de host. No sustituye a ningun playbook.
set -euo pipefail

RAIZ="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
ENTRADA="$HOME/.despliegue"                       # archivos temporales de Windows
SECRETO="$HOME/.config/universidad/ldap_admin_password"
# Los archivos temporales pueden contener contrasenas: se borran siempre.
trap 'rm -rf "$ENTRADA"' EXIT

# --- Paso 1. Huellas de host, leidas por Windows mediante "vagrant ssh" ---
mkdir -p "$HOME/.ssh"
touch "$HOME/.ssh/known_hosts"
while read -r ip tipo clave; do
  ssh-keygen -q -R "$ip" >/dev/null 2>&1 || true
  echo "$ip $tipo $clave" >>"$HOME/.ssh/known_hosts"
done <"$ENTRADA/known_hosts"
chmod 600 "$HOME/.ssh/universidad/"*

# --- Paso 2. Contrasena del administrador LDAP (solo la primera vez) ---
if [ -f "$ENTRADA/ldap" ]; then
  mkdir -p -m 700 "$(dirname "$SECRETO")"
  (umask 077; cp "$ENTRADA/ldap" "$SECRETO")
fi

# --- Paso 3. CSV privado: si no existe, generarlo aqui ---
if [ ! -f "$RAIZ/data/usuarios.csv" ]; then
  opciones=()
  [ -s "$ENTRADA/patron" ] && opciones=(--patron "$(cat "$ENTRADA/patron")")
  python3 "$RAIZ/scripts/generar_csv_usuarios.py" "${opciones[@]}"
fi
chmod 600 "$RAIZ/data/usuarios.csv"

# --- Paso 4. Ansible y colecciones ---
bash "$RAIZ/scripts/preparar_controlador.sh"
source "$HOME/.venvs/universidad/bin/activate"

# --- Paso 5. Comprobar la conexion y aplicar 01 a 11; el primer fallo detiene ---
export LAB_LDAP_ADMIN_PASSWORD="$(cat "$SECRETO")"
cd "$RAIZ/ansible"
ansible all -m ping -o
for playbook in 0[1-9]_*.yml 1[01]_*.yml; do
  echo "===== $playbook"
  ansible-playbook "$playbook"
done
echo "Despliegue terminado: playbooks 01 a 11 aplicados."
