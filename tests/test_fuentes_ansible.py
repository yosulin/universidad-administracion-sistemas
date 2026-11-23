"""Comprobaciones de fuentes: no conectan a las VMs ni sustituyen syntax-check."""

from pathlib import Path
import unittest

import yaml
from jinja2 import Environment, StrictUndefined, nodes

ROOT = Path(__file__).resolve().parents[1]
ANSIBLE = ROOT / "ansible"


class AnsibleSourcesTests(unittest.TestCase):
    def setUp(self):
        self.variables = yaml.safe_load((ANSIBLE / "group_vars" / "all.yml").read_text(encoding="utf-8"))
        self.environment = Environment(undefined=StrictUndefined, keep_trailing_newline=True)

    def test_inventory_is_exactly_one_server_and_three_clients(self):
        inventory = yaml.safe_load((ANSIBLE / "inventario.yml").read_text(encoding="utf-8"))
        groups = inventory["all"]["children"]
        self.assertEqual(set(groups["servidores"]["hosts"]), {"srv-universidad"})
        self.assertEqual(set(groups["clientes"]["hosts"]), {"lab01", "lab02", "lab03"})

    def test_eleven_separate_playbooks_and_valid_template_references(self):
        playbooks = sorted(ANSIBLE.glob("[0-9][0-9]_*.yml"))
        self.assertEqual(len(playbooks), 11)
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

    def test_jinja_expressions_parse_and_known_filters_are_used(self):
        allowed = set(self.environment.filters) | {"dict2items", "b64decode", "usuarios_csv", "ldap_ssha"}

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

    def test_every_template_renders_without_undefined_variables(self):
        for file in (ANSIBLE / "templates").glob("*.j2"):
            with self.subTest(file=file.name):
                rendered = self.environment.from_string(file.read_text(encoding="utf-8")).render(self.variables)
                self.assertNotIn("{{", rendered)

    def test_nfs_is_private_and_keeps_root_squash(self):
        exports = self.environment.from_string((ANSIBLE / "templates" / "nfs.exports.j2").read_text()).render(self.variables)
        lines = [line for line in exports.splitlines() if line and not line.startswith("#")]
        self.assertEqual(len(lines), 3)
        self.assertTrue(all("192.168.200.0/24(" in line and "root_squash" in line for line in lines))
        self.assertNotIn("no_root_squash", exports)

    def test_access_policy_keeps_admins_and_ends_with_deny(self):
        content = self.environment.from_string((ANSIBLE / "templates" / "access-universidad.conf.j2").read_text()).render(self.variables)
        rules = [line for line in content.splitlines() if line and not line.startswith("#")]
        self.assertIn("root vagrant", rules[0])
        self.assertIn("(estudiantes) (docentes)", rules[1])
        self.assertEqual(rules[-1], "- : ALL : ALL")

    def test_sudo_requires_teacher_password_and_validates_syntax_at_deployment(self):
        play = yaml.safe_load((ANSIBLE / "10_clientes_sudo.yml").read_text())[0]
        policy = play["tasks"][-1]["ansible.builtin.copy"]
        self.assertEqual(policy["content"], "%docentes ALL=(ALL:ALL) ALL\n")
        self.assertIn("visudo", policy["validate"])
        self.assertNotIn("NOPASSWD", policy["content"])

    def test_ldap_password_tasks_are_not_logged(self):
        for name in ("01_servidor_ldap.yml", "02_unidades_organizativas.yml", "03_grupos_ldap.yml", "04_usuarios_csv.yml"):
            play = yaml.safe_load((ANSIBLE / name).read_text(encoding="utf-8"))[0]
            for task in play["tasks"]:
                if "lab_admin_password" in str(task) or "contrasena_inicial" in str(task):
                    self.assertTrue(task.get("no_log"), task["name"])


if __name__ == "__main__":
    unittest.main()
