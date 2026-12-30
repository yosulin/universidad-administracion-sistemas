"""Comprobaciones de fuentes: no conectan a las VMs ni sustituyen syntax-check."""

from pathlib import Path
import unittest

import yaml
from jinja2 import Environment, StrictUndefined, nodes

ROOT = Path(__file__).resolve().parents[1]
ANSIBLE = ROOT / "ansible"


class AnsibleSourcesTests(unittest.TestCase):
    # Cargar las variables comunes y un motor de plantillas estricto: usar una
    # variable no definida es un error.
    def setUp(self):
        self.variables = yaml.safe_load((ANSIBLE / "group_vars" / "all.yml").read_text(encoding="utf-8"))
        self.environment = Environment(undefined=StrictUndefined, keep_trailing_newline=True)

    # El enunciado fija el numero de maquinas; el inventario no puede cambiarlo.
    def test_inventory_is_exactly_one_server_and_three_clients(self):
        inventory = yaml.safe_load((ANSIBLE / "inventario.yml").read_text(encoding="utf-8"))
        groups = inventory["all"]["children"]
        self.assertEqual(set(groups["servidores"]["hosts"]), {"srv-universidad"})
        self.assertEqual(set(groups["clientes"]["hosts"]), {"lab01", "lab02", "lab03"})

    def test_fifteen_separate_playbooks_and_valid_template_references(self):
        # 11 obligatorios (01-11), 2 de cuotas (12-13), 1 de caducidad (14)
        # y 1 de cuenta de prueba para la demostracion de acceso (15).
        playbooks = sorted(ANSIBLE.glob("[0-9][0-9]_*.yml"))
        self.assertEqual(len(playbooks), 15)
        self.assertEqual([file.name[:2] for file in playbooks], [f"{n:02d}" for n in range(1, 16)])
        for file in playbooks:
            with self.subTest(file=file.name):
                plays = yaml.safe_load(file.read_text(encoding="utf-8"))
                self.assertEqual(len(plays), 1)
                play = plays[0]
                self.assertIn(play["hosts"], ("servidores", "clientes"))
                self.assertTrue(play["become"])
                self.assertNotIn("import_playbook", play)
                for task in play["tasks"]:
                    self.assertIn("name", task)
                    modules = [key for key in task if key.startswith(("ansible.", "community."))]
                    self.assertEqual(len(modules), 1, task["name"])
                    if modules[0] == "ansible.builtin.template":
                        self.assertTrue((ANSIBLE / "templates" / task[modules[0]]["src"]).is_file())

    # Las expresiones {{ }} de todos los YAML deben ser validas y usar solo
    # filtros que existen.
    def test_jinja_expressions_parse_and_known_filters_are_used(self):
        allowed = set(self.environment.filters) | {
            "dict2items", "b64decode", "usuarios_csv", "ldap_ssha", "dias_desde_epoch",
        }

        def check(value):
            if isinstance(value, dict):
                for child in value.values():
                    check(child)
            elif isinstance(value, list):
                for child in value:
                    check(child)
            elif isinstance(value, str):
                ast = self.environment.parse(value)
                for expression in ast.find_all(nodes.Filter):
                    self.assertIn(expression.name, allowed)

        for file in ANSIBLE.rglob("*.yml"):
            with self.subTest(file=str(file.relative_to(ANSIBLE))):
                check(yaml.safe_load(file.read_text(encoding="utf-8")))

    # Cada plantilla se genera completa con las variables del proyecto.
    def test_every_template_renders_without_undefined_variables(self):
        for file in (ANSIBLE / "templates").glob("*.j2"):
            with self.subTest(file=file.name):
                rendered = self.environment.from_string(file.read_text(encoding="utf-8")).render(self.variables)
                self.assertNotIn("{{", rendered)

    # NFS solo para la red del laboratorio y sin dar permisos al root de un cliente.
    def test_nfs_is_private_and_keeps_root_squash(self):
        exports = self.environment.from_string((ANSIBLE / "templates" / "nfs.exports.j2").read_text()).render(self.variables)
        lines = [line for line in exports.splitlines() if line and not line.startswith("#")]
        self.assertEqual(len(lines), 2)
        self.assertTrue(all("192.168.200.0/24(" in line and "root_squash" in line for line in lines))
        self.assertNotIn("no_root_squash", exports)

    # Los administradores locales van primero y lo demas se deniega al final.
    def test_access_policy_keeps_admins_and_ends_with_deny(self):
        content = self.environment.from_string((ANSIBLE / "templates" / "access-universidad.conf.j2").read_text()).render(self.variables)
        rules = [line for line in content.splitlines() if line and not line.startswith("#")]
        self.assertIn("root vagrant", rules[0])
        self.assertIn("(estudiantes) (docentes)", rules[1])
        self.assertEqual(rules[-1], "- : ALL : ALL")

    # sudo solo para docentes, pidiendo contrasena y validado con visudo.
    def test_sudo_requires_teacher_password_and_validates_syntax_at_deployment(self):
        play = yaml.safe_load((ANSIBLE / "10_clientes_sudo.yml").read_text())[0]
        policy = play["tasks"][-1]["ansible.builtin.copy"]
        self.assertEqual(policy["content"], "%docentes ALL=(ALL:ALL) ALL\n")
        self.assertIn("visudo", policy["validate"])
        self.assertNotIn("NOPASSWD", policy["content"])

    # Ninguna tarea que use una contrasena puede escribirla en la salida.
    def test_ldap_password_tasks_are_not_logged(self):
        for name in ("01_servidor_ldap.yml", "02_unidades_organizativas.yml", "03_grupos_ldap.yml",
                     "04_usuarios_csv.yml", "14_caducidad_cuentas.yml", "15_usuario_prueba_sin_grupo.yml"):
            play = yaml.safe_load((ANSIBLE / name).read_text(encoding="utf-8"))[0]
            for task in play["tasks"]:
                if any(secret in str(task) for secret in
                       ("lab_admin_password", "contrasena_inicial", "lab_test_user_password")):
                    self.assertTrue(task.get("no_log"), task["name"])

    # Regresion: sin debconf-utils el playbook 01 fallaba al repetirlo.
    def test_debconf_utils_is_installed_before_using_debconf(self):
        tasks = yaml.safe_load((ANSIBLE / "01_servidor_ldap.yml").read_text(encoding="utf-8"))[0]["tasks"]
        install = next(i for i, task in enumerate(tasks)
                       if task.get("ansible.builtin.apt", {}).get("name") == "debconf-utils")
        debconf = next(i for i, task in enumerate(tasks) if "ansible.builtin.debconf" in task)
        self.assertLess(install, debconf)
        self.assertTrue(tasks[install]["ansible.builtin.apt"]["update_cache"])

    # Regresion: preconfigurar en cada ejecucion marcaba cambios falsos.
    def test_slapd_is_only_preseeded_before_its_first_installation(self):
        tasks = yaml.safe_load((ANSIBLE / "01_servidor_ldap.yml").read_text(encoding="utf-8"))[0]["tasks"]
        debconf = next(task for task in tasks if "ansible.builtin.debconf" in task)
        self.assertEqual(debconf["when"], "'slapd' not in ansible_facts.packages")

    # Regresion: con una raiz fsid=0 en solo lectura no se podia escribir en los homes.
    def test_shares_are_writable_and_mounted_by_their_full_path(self):
        exports = (ANSIBLE / "templates" / "nfs.exports.j2").read_text(encoding="utf-8")
        lines = [line for line in exports.splitlines() if line and not line.startswith("#")]
        self.assertEqual(len(lines), 2)
        for line, name in zip(lines, ("homes", "entregas")):
            self.assertTrue(line.startswith("{{ lab_exports_root }}/" + name + " "), line)
            self.assertIn("(rw,", line)
            self.assertIn("root_squash", line)
        automount = (ANSIBLE / "templates" / "auto.universidad.j2").read_text(encoding="utf-8")
        for name in ("homes", "entregas"):
            self.assertIn(":{{ lab_exports_root }}/" + name, automount)

    # El respaldo desde GitHub instala las mismas versiones que Galaxy.
    def test_github_fallback_pins_the_same_collection_versions(self):
        def load(name):
            return yaml.safe_load((ANSIBLE / name).read_text(encoding="utf-8"))["collections"]

        galaxy = {item["name"]: item["version"] for item in load("requirements.yml")}
        github = {item["name"].split("/")[-1].removesuffix(".git"): item["version"]
                  for item in load("requirements-github.yml")}
        self.assertEqual(galaxy, github)

    # Regresion: ejecutar 06 antes que 05 dejaba la carpeta homes a nombre de un alumno.
    def test_home_parent_directories_belong_to_root_before_creating_homes(self):
        tasks = yaml.safe_load((ANSIBLE / "06_directorios_home.yml").read_text(encoding="utf-8"))[0]["tasks"]
        parents, homes = [task for task in tasks if "ansible.builtin.file" in task]
        self.assertEqual(parents["loop"], ["{{ lab_exports_root }}", "{{ lab_exports_root }}/homes"])
        options = parents["ansible.builtin.file"]
        self.assertEqual((options["owner"], options["group"], options["mode"]), ("root", "root", "0755"))
        self.assertIn("item.usuario", homes["ansible.builtin.file"]["path"])

    def test_quota_limits_match_the_assignment(self):
        # Estudiantes: 50 MB blando y 60 MB duro. Docentes: 1 GB. Unidades: KiB.
        quotas = self.variables["lab_quotas"]
        self.assertEqual(quotas["estudiante"], {"soft_kb": 50 * 1024, "hard_kb": 60 * 1024})
        self.assertEqual(quotas["docente"], {"soft_kb": 1024 * 1024, "hard_kb": 1024 * 1024})
        self.assertEqual(set(quotas), set(self.variables["lab_roles"]))

    # El servidor no conoce los nombres de LDAP: las cuotas van por UID.
    def test_quota_playbooks_use_numeric_ids_and_the_root_filesystem(self):
        activar = yaml.safe_load((ANSIBLE / "12_activar_cuotas.yml").read_text(encoding="utf-8"))[0]
        asignar = yaml.safe_load((ANSIBLE / "13_asignar_cuotas.yml").read_text(encoding="utf-8"))[0]
        self.assertIn("usrquota", str(activar["tasks"]))
        setquota = [task for task in asignar["tasks"] if "ansible.builtin.command" in task][0]
        argv = setquota["ansible.builtin.command"]["argv"]
        self.assertEqual(argv[:2], ["setquota", "-u"])
        self.assertIn("uidNumber", argv[2])
        self.assertEqual(argv[-1], "/")

    # Solo caducan los estudiantes, al final del curso.
    def test_only_students_expire_and_default_date_is_end_of_course(self):
        self.assertEqual(self.variables["lab_student_expiry_date"], "2027-07-31")
        play = yaml.safe_load((ANSIBLE / "14_caducidad_cuentas.yml").read_text(encoding="utf-8"))[0]
        text = str(play["tasks"])
        self.assertIn("estudiante", text)
        self.assertNotIn("docente", text)
        self.assertIn("shadowExpire", text)

    # La cuenta de demostracion no puede pertenecer a ningun grupo permitido.
    def test_test_account_is_outside_both_academic_groups(self):
        test_user = self.variables["lab_test_user"]
        gids = {role["gid"] for role in self.variables["lab_roles"].values()}
        self.assertNotIn(test_user["gid"], gids)
        self.assertGreaterEqual(test_user["uid"], 20000)
        # El YAML cargado ya no contiene comentarios: la cuenta no se anade a ningun memberUid.
        play = yaml.safe_load((ANSIBLE / "15_usuario_prueba_sin_grupo.yml").read_text(encoding="utf-8"))[0]
        self.assertNotIn("memberUid", str(play))

    # La limpieza solo puede borrar las cuatro VMs del laboratorio.
    def test_cleanup_only_targets_the_four_lab_machines(self):
        script = (ROOT / "scripts" / "limpiar-laboratorio.ps1").read_text(encoding="utf-8")
        declared = next(line for line in script.splitlines() if line.startswith("$vmNames ="))
        inventory = yaml.safe_load((ANSIBLE / "inventario.yml").read_text(encoding="utf-8"))
        hosts = [host for group in inventory["all"]["children"].values() for host in group["hosts"]]
        self.assertEqual(sorted(declared.split("'")[1::2]), sorted(f"universidad-{host}" for host in hosts))
        self.assertIn("-cne 'BORRAR'", script)

    # cmd.exe necesita CRLF y el archivo se descarga tal cual desde GitHub.
    def test_double_click_files_use_windows_line_endings(self):
        for name in ("instalar-laboratorio.cmd", "limpiar-laboratorio.cmd",
                     "diagnostico-laboratorio.cmd"):
            content = (ROOT / name).read_bytes()
            self.assertEqual(content.count(b"\n"), content.count(b"\r\n"), name)


if __name__ == "__main__":
    unittest.main()
