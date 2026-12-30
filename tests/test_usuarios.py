import base64
import csv
import hashlib
import io
from pathlib import Path
import sys
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "ansible" / "filter_plugins"))
sys.path.insert(0, str(ROOT / "scripts"))
from usuarios import FIELDS, usuarios_csv
from ldap_ssha import ldap_ssha
from fechas import dias_desde_epoch
from generar_csv_usuarios import generate


class UsuariosTests(unittest.TestCase):
    # Partir en cada prueba del CSV publico de ejemplo, sin contrasenas.
    def setUp(self):
        self.template = ROOT / "data" / "usuarios.ejemplo.csv"
        self.text = self.template.read_text(encoding="utf-8")
        self.users = usuarios_csv(self.text, False)

    # Volver a convertir la lista de usuarios en texto CSV para alterarlo.
    def serialize(self, users):
        output = io.StringIO(newline="")
        writer = csv.DictWriter(output, fieldnames=FIELDS)
        writer.writeheader()
        writer.writerows(users)
        return output.getvalue()

    # El ejemplo publicado tiene 10 estudiantes y 2 docentes, sin contrasenas.
    def test_public_template_has_twelve_accounts_and_no_passwords(self):
        self.assertEqual(len(self.users), 12)
        self.assertEqual(sum(user["rol"] == "estudiante" for user in self.users), 10)
        self.assertTrue(all(not user["contrasena_inicial"] for user in self.users))

    # Sin contrasenas no se pueden crear cuentas con el ejemplo.
    def test_public_template_cannot_be_imported_as_credentials(self):
        with self.assertRaises(ValueError):
            usuarios_csv(self.text)

    # Dos filas no pueden tener el mismo usuario.
    def test_duplicate_username_rejected(self):
        self.users[1]["usuario"] = self.users[0]["usuario"]
        with self.assertRaises(ValueError):
            usuarios_csv(self.serialize(self.users), False)

    # Ni el mismo UID: compartirian los archivos en NFS.
    def test_duplicate_uid_rejected(self):
        self.users[1]["uidNumber"] = self.users[0]["uidNumber"]
        with self.assertRaises(ValueError):
            usuarios_csv(self.serialize(self.users), False)

    # No se admite el UID de root ni texto que altere el nombre LDAP.
    def test_root_uid_and_dn_injection_rejected(self):
        for field, value in (("uidNumber", 0), ("usuario", "admin,dc=otro")):
            with self.subTest(field=field):
                users = [dict(user) for user in self.users]
                users[0][field] = value
                with self.assertRaises(ValueError):
                    usuarios_csv(self.serialize(users), False)

    # Solo existen los roles estudiante y docente.
    def test_role_escalation_rejected(self):
        self.users[0]["rol"] = "administrador"
        with self.assertRaises(ValueError):
            usuarios_csv(self.serialize(self.users), False)

    # El numero de cuentas de cada rol es el del enunciado.
    def test_wrong_role_count_rejected(self):
        self.users[0]["rol"] = "docente"
        with self.assertRaises(ValueError):
            usuarios_csv(self.serialize(self.users), False)

    # Se rechazan CSV incompletos o con columnas de mas.
    def test_missing_account_and_extra_column_rejected(self):
        with self.assertRaises(ValueError):
            usuarios_csv(self.serialize(self.users[:-1]), False)
        with self.assertRaises(ValueError):
            usuarios_csv(self.text.replace("uidNumber", "uidNumber,columna_extra"), False)

    # Los mensajes de error no revelan contrasenas.
    def test_invalid_password_error_does_not_echo_password(self):
        for user in self.users:
            user["contrasena_inicial"] = "valorprivado"
        with self.assertRaises(ValueError) as error:
            usuarios_csv(self.serialize(self.users))
        self.assertNotIn("valorprivado", str(error.exception))

    # Reordenar el CSV no cambia la identidad de nadie.
    def test_uid_does_not_depend_on_csv_order(self):
        reversed_users = usuarios_csv(self.serialize(list(reversed(self.users))), False)
        self.assertEqual({u["usuario"]: u["uidNumber"] for u in self.users},
                         {u["usuario"]: u["uidNumber"] for u in reversed_users})

    # El generador crea claves distintas y nunca pisa un CSV existente.
    def test_generator_and_no_overwrite(self):
        with tempfile.TemporaryDirectory() as directory:
            target = Path(directory) / "usuarios.csv"
            self.assertEqual(generate(self.template, target), 12)
            content = target.read_text(encoding="utf-8")
            generated = usuarios_csv(content)
            self.assertEqual(len({u["contrasena_inicial"] for u in generated}), 12)
            safe = usuarios_csv(content, True, False)
            self.assertTrue(all("contrasena_inicial" not in u for u in safe))
            with self.assertRaises(FileExistsError):
                generate(self.template, target)
            self.assertEqual(content, target.read_text(encoding="utf-8"))

    # La plantilla de practicas se aplica a cada usuario y se valida.
    def test_password_pattern_is_applied_per_user_and_validated(self):
        with tempfile.TemporaryDirectory() as folder:
            source = ROOT / "data" / "usuarios.ejemplo.csv"
            target = Path(folder) / "usuarios.csv"
            generate(source, target, "Ficticia-{usuario}-prueba")
            users = usuarios_csv(target.read_text(encoding="utf-8"))
            for user in users:
                self.assertEqual(user["contrasena_inicial"], f"Ficticia-{user['usuario']}-prueba")
            for bad in ("sin-marcador-de-usuario", "{usuario}"):
                rejected = Path(folder) / "rechazado.csv"
                with self.assertRaises(ValueError):
                    generate(source, rejected, bad)
                self.assertFalse(rejected.exists())

    # shadowExpire cuenta dias desde el 1/1/1970.
    def test_expiry_date_is_expressed_in_days_since_epoch(self):
        self.assertEqual(dias_desde_epoch("1970-01-01"), 0)
        self.assertEqual(dias_desde_epoch("1970-01-02"), 1)
        self.assertEqual(dias_desde_epoch("2027-07-31"), 21030)
        # Una fecha pasada, usada para forzar una cuenta caducada, es positiva y menor.
        self.assertLess(dias_desde_epoch("2026-01-01"), dias_desde_epoch("2027-07-31"))

    # Una fecha mal escrita detiene el playbook antes de tocar LDAP.
    def test_invalid_expiry_date_is_rejected(self):
        for value in ("31/07/2027", "2027-13-01", "", "manana"):
            with self.subTest(value=value):
                with self.assertRaises(ValueError):
                    dias_desde_epoch(value)

    # El hash permite comprobar la contrasena y cambia en cada cuenta.
    def test_ssha_is_verifiable_and_uses_unique_salts(self):
        value = "Frase de prueba Unicode: \u00f1"
        first, second = ldap_ssha(value), ldap_ssha(value)
        self.assertNotEqual(first, second)
        self.assertTrue(first.startswith("{SSHA}"))
        decoded = base64.b64decode(first[6:])
        self.assertEqual(decoded[:20], hashlib.sha1(value.encode("utf-8") + decoded[20:]).digest())
        self.assertNotIn(value, first)


if __name__ == "__main__":
    unittest.main()
