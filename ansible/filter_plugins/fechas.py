"""Conversion de fechas a dias desde 1/1/1970, el formato de shadowExpire.

Ansible carga automaticamente los filtros de ansible/filter_plugins/ porque
esa carpeta esta junto a los playbooks. Este filtro se usa en
14_caducidad_cuentas.yml:  '2027-07-31' | dias_desde_epoch  ->  21030
"""

from datetime import date

# El atributo shadowExpire de LDAP cuenta dias a partir de esta fecha.
EPOCH = date(1970, 1, 1)


def dias_desde_epoch(fecha_iso):
    # 1) Interpretar el texto AAAA-MM-DD; cualquier otro formato es un error
    #    de configuracion y se rechaza antes de tocar LDAP.
    try:
        fecha = date.fromisoformat(str(fecha_iso))
    except ValueError:
        raise ValueError("Fecha no valida; usa el formato AAAA-MM-DD") from None
    # 2) Restar fechas completas: no depende de zonas horarias ni de la hora.
    return (fecha - EPOCH).days


class FilterModule:
    # 3) Registro del filtro con el nombre que se escribe en los playbooks.
    def filters(self):
        return {"dias_desde_epoch": dias_desde_epoch}
