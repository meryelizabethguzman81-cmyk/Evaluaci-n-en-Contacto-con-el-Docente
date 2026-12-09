# -*- coding: utf-8 -*-
"""
StreamUIDE - Menu CRUD en consola (Python + pyodbc + SQL Server)
----------------------------------------------------------------
Materia : Estructura, Modelado y Almacenamiento de BDD (UIDE)
Autora  : Mery Elizabeth Guzman Ontaneda

Funciones del menu:
  1. Visualizacion      : todas las filas de todas las tablas (o de una sola).
  2. Insercion          : pide los datos, inserta y muestra la tabla antes y despues.
  3. Borrado            : elimina por clave primaria, pide confirmacion, muestra
                          antes y despues y avisa si hay integridad referencial.
  4. Actualizacion      : modifica por clave primaria (antes y despues).
  5. Consultas avanzadas: Top 3 usuarios, demanda de contenido, enero y mayo
                          y consulta libre (EXISTS, UNION, agregaciones).

Todas las sentencias usan parametros (?) para evitar inyeccion SQL; los nombres
de tabla y de columna salen de un diccionario interno (lista blanca), nunca del
texto que escribe el usuario.
"""

import os
import re
from datetime import date, datetime
from decimal import Decimal, InvalidOperation

import pyodbc

# ---------------------------------------------------------------------------
# 1. CONFIGURACION DE LA CONEXION
# ---------------------------------------------------------------------------
CADENA_CONEXION = (
    "DRIVER={ODBC Driver 17 for SQL Server};"
    "SERVER=(localdb)\\MSSQLLocalDB;"
    "DATABASE=StreamUIDE;"
    "Trusted_Connection=yes;"
)

USAR_COLOR = True      # Poner False si la terminal muestra caracteres raros
MOSTRAR_SQL = True     # Muestra la sentencia SQL ejecutada en insertar/borrar/actualizar

if os.name == "nt":
    os.system("")      # Activa los colores ANSI en la terminal de Windows


# ---------------------------------------------------------------------------
# 2. UTILIDADES DE PRESENTACION
# ---------------------------------------------------------------------------
def _color(codigo, texto):
    return f"\033[{codigo}m{texto}\033[0m" if USAR_COLOR else texto


def dorado(t):
    return _color("1;38;5;220", t)


def rosado(t):
    return _color("38;5;205", t)


def verde(t):
    return _color("92", t)


def rojo(t):
    return _color("91", t)


def gris(t):
    return _color("90", t)


def titulo(texto):
    barra = "=" * 74
    print("\n" + dorado(barra))
    print(dorado(f"  {texto}"))
    print(dorado(barra))


def subtitulo(texto):
    print("\n" + rosado(f"-- {texto} --"))


def pausa():
    input(gris("\nPresione Enter para continuar..."))


def formatear(valor, ancho_max):
    """Convierte un valor de la BD en texto corto para la tabla de consola."""
    if valor is None:
        texto = "NULL"
    elif isinstance(valor, datetime):
        texto = valor.strftime("%Y-%m-%d %H:%M:%S")
    elif isinstance(valor, date):
        texto = valor.isoformat()
    else:
        texto = str(valor)
    if len(texto) > ancho_max:
        texto = texto[: ancho_max - 3] + "..."
    return texto


def imprimir_tabla(columnas, filas, ancho_max=28):
    """Imprime filas en formato de tabla alineada."""
    if not filas:
        print(gris("  (sin registros)"))
        return
    textos = [[formatear(v, ancho_max) for v in fila] for fila in filas]
    numericas = [
        all(isinstance(f[i], (int, float, Decimal)) for f in filas if f[i] is not None)
        for i in range(len(columnas))
    ]
    anchos = [max(len(col), *(len(t[i]) for t in textos)) for i, col in enumerate(columnas)]
    linea = "+" + "+".join("-" * (a + 2) for a in anchos) + "+"

    def armar(celdas, es_encabezado=False):
        partes = []
        for i, celda in enumerate(celdas):
            alineada = celda.rjust(anchos[i]) if numericas[i] and not es_encabezado else celda.ljust(anchos[i])
            partes.append(" " + alineada + " ")
        return "|" + "|".join(partes) + "|"

    print(linea)
    print(dorado(armar(columnas, True)))
    print(linea)
    for fila in textos:
        print(armar(fila))
    print(linea)
    print(gris(f"  {len(filas)} registro(s)"))


# ---------------------------------------------------------------------------
# 3. METADATOS DE LAS TABLAS (lista blanca para insertar / borrar / actualizar)
# ---------------------------------------------------------------------------
def campo(nombre, tipo, ayuda="", opcional=False):
    """tipo: int, dec (decimal), txt, date, dt (fecha y hora)."""
    return {"nombre": nombre, "tipo": tipo, "ayuda": ayuda, "opcional": opcional}


TABLAS = {
    "PLAN_SUSCRIPCION": {
        "pk": ["id_plan"], "auto": True, "cascada": "",
        "cols": [
            campo("nombre", "txt", "ej.: Premium"),
            campo("precio_mensual", "dec", "mayor que 0"),
            campo("max_pantallas", "int", "de 1 a 6"),
            campo("calidad", "txt", "SD, HD, Full HD o 4K"),
        ],
    },
    "USUARIO": {
        "pk": ["id_usuario"], "auto": True,
        "cascada": "sus PERFIL y, a su vez, las VISUALIZACION de esos perfiles",
        "cols": [
            campo("nombre", "txt"),
            campo("apellido", "txt"),
            campo("email", "txt", "debe ser unico"),
            campo("pais", "txt"),
            campo("fecha_registro", "date", "AAAA-MM-DD", opcional=True),
            campo("id_plan", "int", "id de PLAN_SUSCRIPCION"),
        ],
    },
    "PERFIL": {
        "pk": ["id_perfil"], "auto": True,
        "cascada": "sus VISUALIZACION",
        "cols": [
            campo("id_usuario", "int", "id de USUARIO"),
            campo("nombre_perfil", "txt"),
            campo("tipo", "txt", "Adulto o Infantil"),
            campo("idioma", "txt", "2 letras, ej.: ES", opcional=True),
        ],
    },
    "PAGO": {
        "pk": ["id_pago"], "auto": True, "cascada": "",
        "cols": [
            campo("id_usuario", "int", "id de USUARIO"),
            campo("id_plan", "int", "id de PLAN_SUSCRIPCION"),
            campo("fecha_pago", "date", "AAAA-MM-DD"),
            campo("monto", "dec", "mayor que 0"),
            campo("metodo_pago", "txt", "Tarjeta de crédito, Tarjeta de débito, PayPal o Transferencia"),
        ],
    },
    "GENERO": {
        "pk": ["id_genero"], "auto": True,
        "cascada": "sus filas de CONTENIDO_GENERO",
        "cols": [campo("nombre", "txt", "debe ser unico")],
    },
    "CONTENIDO": {
        "pk": ["id_contenido"], "auto": True,
        "cascada": "sus filas de PELICULA, SERIE, EPISODIO y CONTENIDO_GENERO",
        "cols": [
            campo("titulo", "txt"),
            campo("anio_estreno", "int", "1900 a 2100"),
            campo("clasificacion", "txt", "TP, +12, +16 o +18"),
            campo("sinopsis", "txt", opcional=True),
            campo("tipo", "txt", "P = película, S = serie"),
        ],
    },
    "PELICULA": {
        "pk": ["id_contenido"], "auto": False, "cascada": "",
        "cols": [
            campo("id_contenido", "int", "id de un CONTENIDO de tipo P"),
            campo("duracion_min", "int", "mayor que 0"),
            campo("director", "txt"),
        ],
    },
    "SERIE": {
        "pk": ["id_contenido"], "auto": False,
        "cascada": "sus EPISODIO",
        "cols": [
            campo("id_contenido", "int", "id de un CONTENIDO de tipo S"),
            campo("num_temporadas", "int", "mayor que 0"),
            campo("creador", "txt"),
        ],
    },
    "EPISODIO": {
        "pk": ["id_contenido", "num_temporada", "num_episodio"], "auto": False, "cascada": "",
        "cols": [
            campo("id_contenido", "int", "id de una SERIE"),
            campo("num_temporada", "int"),
            campo("num_episodio", "int"),
            campo("titulo", "txt"),
            campo("duracion_min", "int", "mayor que 0"),
        ],
    },
    "CONTENIDO_GENERO": {
        "pk": ["id_contenido", "id_genero"], "auto": False, "cascada": "",
        "cols": [
            campo("id_contenido", "int", "id de CONTENIDO"),
            campo("id_genero", "int", "id de GENERO"),
        ],
    },
    "VISUALIZACION": {
        "pk": ["id_visualizacion"], "auto": True, "cascada": "",
        "cols": [
            campo("id_perfil", "int", "id de PERFIL"),
            campo("id_contenido", "int", "id de CONTENIDO"),
            campo("num_temporada", "int", "solo si es serie", opcional=True),
            campo("num_episodio", "int", "solo si es serie", opcional=True),
            campo("fecha_hora", "dt", "AAAA-MM-DD HH:MM", opcional=True),
            campo("minutos_vistos", "int", "0 o más"),
        ],
    },
}

# Explicacion en lenguaje claro de cada restriccion CHECK de la base de datos
REGLAS_CHECK = {
    "CK_PLAN_precio": "el precio mensual debe ser mayor que 0",
    "CK_PLAN_pantallas": "las pantallas deben estar entre 1 y 6",
    "CK_PLAN_calidad": "la calidad debe ser SD, HD, Full HD o 4K",
    "CK_PERFIL_tipo": "el tipo de perfil debe ser Adulto o Infantil",
    "CK_PAGO_monto": "el monto debe ser mayor que 0",
    "CK_PAGO_metodo": "el método debe ser Tarjeta de crédito, Tarjeta de débito, PayPal o Transferencia",
    "CK_CONTENIDO_anio": "el año de estreno debe estar entre 1900 y 2100",
    "CK_CONTENIDO_clasif": "la clasificación debe ser TP, +12, +16 o +18",
    "CK_CONTENIDO_tipo": "el tipo debe ser P (película) o S (serie)",
    "CK_PELICULA_duracion": "la duración debe ser mayor que 0",
    "CK_SERIE_temporadas": "el número de temporadas debe ser mayor que 0",
    "CK_EPISODIO_duracion": "la duración debe ser mayor que 0",
    "CK_VIS_minutos": "los minutos vistos no pueden ser negativos",
    "CK_VIS_episodio": "temporada y episodio se indican juntos (series) o ambos quedan vacíos (películas)",
}


# ---------------------------------------------------------------------------
# 4. LECTURA Y VALIDACION DE DATOS DEL USUARIO
# ---------------------------------------------------------------------------
def convertir(tipo, texto):
    """Convierte el texto ingresado al tipo de dato que espera SQL Server."""
    if tipo == "int":
        return int(texto)
    if tipo == "dec":
        valor = Decimal(texto.replace(",", "."))
        if not valor.is_finite():
            raise ValueError("decimal no finito")
        return valor
    if tipo == "date":
        return datetime.strptime(texto, "%Y-%m-%d").date()
    if tipo == "dt":
        for formato in ("%Y-%m-%d %H:%M:%S", "%Y-%m-%d %H:%M", "%Y-%m-%d"):
            try:
                return datetime.strptime(texto, formato)
            except ValueError:
                continue
        raise ValueError("fecha y hora no válidas")
    return texto


def leer_valor(cmp, pista_vacio=None):
    """Pide un valor hasta que sea valido. Devuelve None si se deja vacio y se permite."""
    ayuda = f" [{cmp['ayuda']}]" if cmp["ayuda"] else ""
    extra = f" ({pista_vacio})" if pista_vacio else ""
    while True:
        texto = input(f"  {cmp['nombre']}{ayuda}{extra}: ").strip()
        if texto == "":
            if pista_vacio:
                return None
            print(rojo("  Este dato es obligatorio."))
            continue
        try:
            return convertir(cmp["tipo"], texto)
        except (ValueError, InvalidOperation):
            print(rojo("  Valor no válido para este campo, intente de nuevo."))


def pedir_clave(meta):
    """Solicita el valor de cada columna de la clave primaria."""
    print("Ingrese la clave primaria del registro:")
    return [leer_valor(campo(nombre, "int")) for nombre in meta["pk"]]


def confirmar(pregunta):
    return input(f"{pregunta} (s/n): ").strip().lower() in ("s", "si", "sí")


# ---------------------------------------------------------------------------
# 5. ACCESO A DATOS
# ---------------------------------------------------------------------------
def conectar():
    return pyodbc.connect(CADENA_CONEXION, autocommit=False)


def consultar(cur, sql, params=()):
    cur.execute(sql, params)
    columnas = [d[0] for d in cur.description]
    return columnas, [tuple(f) for f in cur.fetchall()]


def mostrar_sql(sql, params=()):
    if MOSTRAR_SQL:
        print(gris(f"  SQL> {sql}"))
        if params:
            print(gris(f"  Parámetros: {list(params)}"))


def ver_tabla(cur, tabla, rotulo=None):
    meta = TABLAS[tabla]
    orden = ", ".join(meta["pk"])
    columnas, filas = consultar(cur, f"SELECT * FROM {tabla} ORDER BY {orden}")
    subtitulo(f"{tabla}" + (f"  ·  {rotulo}" if rotulo else ""))
    imprimir_tabla(columnas, filas)


def elegir_tabla(encabezado):
    titulo(encabezado)
    nombres = list(TABLAS)
    for i, nombre in enumerate(nombres, 1):
        print(f"  {i:>2}. {nombre}")
    print("   0. Volver al menú")
    while True:
        op = input("Elija una tabla: ").strip()
        if op == "0":
            return None
        if op.isdigit() and 1 <= int(op) <= len(nombres):
            return nombres[int(op) - 1]
        print(rojo("  Opción no válida."))


def explicar_error(e, accion):
    """Traduce los errores de SQL Server a mensajes comprensibles."""
    msg = " ".join(str(a) for a in e.args)
    m_restr = re.search(r"\b((?:FK|CK|UQ|PK)_\w+)", msg)
    restriccion = m_restr.group(1) if m_restr else "desconocida"
    m_tabla = re.search(r'(?:tabla|table) "dbo\.(\w+)"', msg)
    tabla_rel = m_tabla.group(1) if m_tabla else "otra tabla"

    print()
    if accion == "eliminar" and "REFERENCE" in msg:
        print(rojo("  ✖ NO SE PUEDE ELIMINAR por integridad referencial."))
        print(f"    El registro está relacionado con la tabla {tabla_rel} "
              f"(restricción {restriccion}).")
        print("    Elimine primero los registros dependientes y vuelva a intentarlo.")
    elif "FOREIGN KEY" in msg:
        print(rojo("  ✖ CLAVE FORÁNEA INEXISTENTE."))
        print(f"    El valor ingresado no existe en la tabla {tabla_rel} "
              f"(restricción {restriccion}).")
    elif "CHECK" in msg:
        print(rojo("  ✖ REGLA DE NEGOCIO NO CUMPLIDA."))
        regla = REGLAS_CHECK.get(restriccion, "Se violó la restricción " + restriccion)
        print(f"    {regla[0].upper() + regla[1:]}.")
    elif "UNIQUE" in msg or "PRIMARY KEY" in msg or "(2627)" in msg or "(2601)" in msg:
        print(rojo("  ✖ VALOR DUPLICADO."))
        print(f"    Ya existe un registro con ese valor (restricción {restriccion}).")
    elif "(515)" in msg:
        print(rojo("  ✖ FALTA UN DATO OBLIGATORIO (la columna no admite NULL)."))
    else:
        print(rojo("  ✖ Error de base de datos:"), msg[:250])
    print(gris("  No se realizó ningún cambio en la base de datos."))


# ---------------------------------------------------------------------------
# 6. OPERACIONES DEL MENU
# ---------------------------------------------------------------------------
def opcion_visualizar(conn):
    titulo("VISUALIZACIÓN DE DATOS")
    print("  1. Todas las tablas (una tras otra)")
    print("  2. Una sola tabla")
    op = input("Elija una opción: ").strip()
    cur = conn.cursor()
    if op == "1":
        for tabla in TABLAS:
            ver_tabla(cur, tabla)
            pausa()
    elif op == "2":
        tabla = elegir_tabla("VISUALIZAR UNA TABLA")
        if tabla:
            ver_tabla(cur, tabla)
            pausa()
    else:
        print(rojo("  Opción no válida."))


def opcion_insertar(conn):
    tabla = elegir_tabla("INSERCIÓN DE REGISTROS")
    if not tabla:
        return
    meta = TABLAS[tabla]
    cur = conn.cursor()
    ver_tabla(cur, tabla, "ANTES de insertar")

    print("\nIngrese los datos del nuevo registro:")
    columnas, valores = [], []
    for cmp in meta["cols"]:
        valor = leer_valor(cmp, "Enter = omitir" if cmp["opcional"] else None)
        if valor is not None:
            columnas.append(cmp["nombre"])
            valores.append(valor)

    salida = f" OUTPUT INSERTED.{meta['pk'][0]}" if meta["auto"] else ""
    sql = (f"INSERT INTO {tabla} ({', '.join(columnas)}){salida} "
           f"VALUES ({', '.join('?' for _ in columnas)})")
    try:
        print()
        mostrar_sql(sql, valores)
        cur.execute(sql, valores)
        nuevo = cur.fetchone() if meta["auto"] else None
        conn.commit()
    except pyodbc.Error as e:
        conn.rollback()
        explicar_error(e, "insertar")
        pausa()
        return

    if nuevo:
        print(verde(f"\n  ✔ Registro insertado correctamente ({meta['pk'][0]} = {nuevo[0]})."))
    else:
        print(verde("\n  ✔ Registro insertado correctamente."))
    ver_tabla(cur, tabla, "DESPUÉS de insertar")
    pausa()


def opcion_eliminar(conn):
    tabla = elegir_tabla("BORRADO DE REGISTROS")
    if not tabla:
        return
    meta = TABLAS[tabla]
    cur = conn.cursor()
    ver_tabla(cur, tabla, "ANTES de eliminar")

    print()
    valores = pedir_clave(meta)
    donde = " AND ".join(f"{pk} = ?" for pk in meta["pk"])
    columnas, filas = consultar(cur, f"SELECT * FROM {tabla} WHERE {donde}", valores)
    if not filas:
        print(rojo("\n  No existe un registro con esa clave primaria."))
        pausa()
        return

    subtitulo("Registro seleccionado para eliminar")
    imprimir_tabla(columnas, filas)
    if meta["cascada"]:
        print(rosado(f"  Atención: al eliminarlo también se borrarán {meta['cascada']}."))
    if not confirmar(dorado("\n¿Confirma que desea ELIMINAR este registro?")):
        print(gris("  Operación cancelada por el usuario."))
        pausa()
        return

    sql = f"DELETE FROM {tabla} WHERE {donde}"
    try:
        print()
        mostrar_sql(sql, valores)
        cur.execute(sql, valores)
        conn.commit()
    except pyodbc.Error as e:
        conn.rollback()
        explicar_error(e, "eliminar")
        pausa()
        return

    print(verde("\n  ✔ Registro eliminado correctamente."))
    ver_tabla(cur, tabla, "DESPUÉS de eliminar")
    pausa()


def opcion_actualizar(conn):
    tabla = elegir_tabla("ACTUALIZACIÓN DE REGISTROS")
    if not tabla:
        return
    meta = TABLAS[tabla]
    editables = [c for c in meta["cols"] if c["nombre"] not in meta["pk"]]
    if not editables:
        print(rojo("\n  Esta tabla solo contiene claves: no hay datos que actualizar."))
        print("  Elimine el registro e inserte uno nuevo.")
        pausa()
        return

    cur = conn.cursor()
    ver_tabla(cur, tabla, "ANTES de actualizar")
    print()
    valores_pk = pedir_clave(meta)
    donde = " AND ".join(f"{pk} = ?" for pk in meta["pk"])
    columnas, filas = consultar(cur, f"SELECT * FROM {tabla} WHERE {donde}", valores_pk)
    if not filas:
        print(rojo("\n  No existe un registro con esa clave primaria."))
        pausa()
        return

    subtitulo("Registro actual")
    imprimir_tabla(columnas, filas)
    print("\nIngrese los nuevos valores (Enter = mantener el valor actual):")
    sets, nuevos = [], []
    for cmp in editables:
        valor = leer_valor(cmp, "Enter = mantener")
        if valor is not None:
            sets.append(f"{cmp['nombre']} = ?")
            nuevos.append(valor)
    if not sets:
        print(gris("\n  No se indicó ningún cambio."))
        pausa()
        return

    sql = f"UPDATE {tabla} SET {', '.join(sets)} WHERE {donde}"
    params = nuevos + valores_pk
    try:
        print()
        mostrar_sql(sql, params)
        cur.execute(sql, params)
        conn.commit()
    except pyodbc.Error as e:
        conn.rollback()
        explicar_error(e, "actualizar")
        pausa()
        return

    print(verde("\n  ✔ Registro actualizado correctamente."))
    ver_tabla(cur, tabla, "DESPUÉS de actualizar")
    pausa()


# ---------------------------------------------------------------------------
# 7. CONSULTAS AVANZADAS
# ---------------------------------------------------------------------------
# 7.1 Top 3 de usuarios con mas visualizaciones (se suman las de todos sus perfiles)
SQL_TOP3_USUARIOS = """
SELECT TOP 3
       u.id_usuario,
       u.nombre + N' ' + u.apellido AS usuario,
       p.nombre                     AS plan_contratado,
       COUNT(v.id_visualizacion)    AS total_visualizaciones,
       SUM(v.minutos_vistos)        AS minutos_totales
FROM USUARIO u
JOIN PERFIL pf          ON pf.id_usuario = u.id_usuario
JOIN VISUALIZACION v    ON v.id_perfil   = pf.id_perfil
JOIN PLAN_SUSCRIPCION p ON p.id_plan     = u.id_plan
GROUP BY u.id_usuario, u.nombre, u.apellido, p.nombre
ORDER BY total_visualizaciones DESC, minutos_totales DESC;
"""

# 7.2 Peliculas y series ordenadas de mayor a menor demanda (LEFT JOIN: incluye las que nadie vio)
SQL_DEMANDA = """
SELECT c.id_contenido,
       c.titulo,
       CASE c.tipo WHEN 'P' THEN N'Película' ELSE N'Serie' END AS tipo,
       COUNT(v.id_visualizacion)         AS visualizaciones,
       COALESCE(SUM(v.minutos_vistos), 0) AS minutos_totales
FROM CONTENIDO c
LEFT JOIN VISUALIZACION v ON v.id_contenido = c.id_contenido
GROUP BY c.id_contenido, c.titulo, c.tipo
ORDER BY visualizaciones DESC, minutos_totales DESC, c.titulo;
"""

# 7.3 Visualizaciones de los meses de enero y mayo (de cualquier anio)
SQL_ENERO_MAYO = """
SELECT v.id_visualizacion,
       CASE MONTH(v.fecha_hora) WHEN 1 THEN N'Enero' ELSE N'Mayo' END AS mes,
       v.fecha_hora,
       u.nombre + N' ' + u.apellido AS usuario,
       pf.nombre_perfil             AS perfil,
       c.titulo,
       CASE c.tipo WHEN 'P' THEN N'Película' ELSE N'Serie' END AS tipo,
       v.minutos_vistos
FROM VISUALIZACION v
JOIN PERFIL pf   ON pf.id_perfil   = v.id_perfil
JOIN USUARIO u   ON u.id_usuario   = pf.id_usuario
JOIN CONTENIDO c ON c.id_contenido = v.id_contenido
WHERE MONTH(v.fecha_hora) IN (1, 5)
ORDER BY MONTH(v.fecha_hora), v.fecha_hora;
"""

# 7.4a Consulta libre: ingresos por plan con una fila de total general (UNION ALL)
SQL_LIBRE_INGRESOS = """
SELECT concepto, pagos, ingresos
FROM (
    SELECT p.nombre AS concepto, COUNT(*) AS pagos, SUM(pg.monto) AS ingresos, 0 AS orden
    FROM PAGO pg
    JOIN PLAN_SUSCRIPCION p ON p.id_plan = pg.id_plan
    GROUP BY p.nombre
    UNION ALL
    SELECT N'TOTAL GENERAL', COUNT(*), SUM(monto), 1
    FROM PAGO
) AS reporte
ORDER BY orden, ingresos DESC;
"""

# 7.4b Consulta libre: clientes que pagan pero no ven nada (riesgo de cancelacion) con NOT EXISTS
SQL_LIBRE_RIESGO = """
SELECT u.id_usuario,
       u.nombre + N' ' + u.apellido AS usuario,
       u.pais,
       p.nombre                     AS plan_contratado,
       COUNT(pg.id_pago)            AS pagos_realizados,
       COALESCE(SUM(pg.monto), 0)   AS total_pagado
FROM USUARIO u
JOIN PLAN_SUSCRIPCION p ON p.id_plan = u.id_plan
LEFT JOIN PAGO pg       ON pg.id_usuario = u.id_usuario
WHERE NOT EXISTS (
        SELECT 1
        FROM PERFIL pf
        JOIN VISUALIZACION v ON v.id_perfil = pf.id_perfil
        WHERE pf.id_usuario = u.id_usuario)
GROUP BY u.id_usuario, u.nombre, u.apellido, u.pais, p.nombre
ORDER BY total_pagado DESC;
"""


def ejecutar_consulta(conn, encabezado, sql, vacio="No hay datos para mostrar."):
    cur = conn.cursor()
    subtitulo(encabezado)
    try:
        columnas, filas = consultar(cur, sql)
    except pyodbc.Error as e:
        print(rojo("  ✖ Error al ejecutar la consulta:"), str(e)[:250])
        return
    if filas:
        imprimir_tabla(columnas, filas, ancho_max=34)
    else:
        print(gris(f"  {vacio}"))


def opcion_consultas(conn):
    titulo("CONSULTAS AVANZADAS")
    print("  1. Top 3 usuarios con más visualizaciones")
    print("  2. Películas y series por demanda (de mayor a menor)")
    print("  3. Visualizaciones de enero y mayo")
    print("  4. Consulta libre: ingresos por plan y clientes en riesgo")
    print("  0. Volver al menú")
    op = input("Elija una opción: ").strip()

    if op == "1":
        ejecutar_consulta(conn, "Top 3 usuarios con más visualizaciones", SQL_TOP3_USUARIOS)
    elif op == "2":
        ejecutar_consulta(conn, "Contenido ordenado por demanda (descendente)", SQL_DEMANDA)
    elif op == "3":
        ejecutar_consulta(conn, "Visualizaciones de enero y mayo", SQL_ENERO_MAYO,
                          "No hay visualizaciones registradas en enero ni en mayo.")
    elif op == "4":
        ejecutar_consulta(conn, "Ingresos por plan (agregación + UNION ALL)", SQL_LIBRE_INGRESOS)
        ejecutar_consulta(conn, "Clientes que pagan pero no han visto contenido (NOT EXISTS)",
                          SQL_LIBRE_RIESGO, "Todos los clientes tienen actividad.")
    elif op == "0":
        return
    else:
        print(rojo("  Opción no válida."))
        return
    pausa()


# ---------------------------------------------------------------------------
# 8. PROGRAMA PRINCIPAL
# ---------------------------------------------------------------------------
def mostrar_menu():
    titulo("STREAMUIDE  |  Sistema de gestión de base de datos")
    print("  1. Visualizar datos")
    print("  2. Insertar registro")
    print("  3. Eliminar registro")
    print("  4. Actualizar registro")
    print("  5. Consultas avanzadas")
    print("  0. Salir")


def main():
    try:
        conn = conectar()
    except pyodbc.Error as e:
        print(rojo("No se pudo conectar a la base de datos StreamUIDE."))
        print("Revise el driver ODBC, el nombre del servidor y que la base exista.")
        print(gris(str(e)[:300]))
        return
    print(verde("¡Conexión exitosa a StreamUIDE!"))

    acciones = {
        "1": opcion_visualizar,
        "2": opcion_insertar,
        "3": opcion_eliminar,
        "4": opcion_actualizar,
        "5": opcion_consultas,
    }
    try:
        while True:
            mostrar_menu()
            op = input("Seleccione una opción: ").strip()
            if op == "0":
                break
            accion = acciones.get(op)
            if accion:
                accion(conn)
            else:
                print(rojo("  Opción no válida, intente de nuevo."))
    except KeyboardInterrupt:
        print("\nPrograma interrumpido por el usuario.")
    finally:
        conn.close()
        print(dorado("\nConexión cerrada. ¡Hasta pronto!"))


if __name__ == "__main__":
    main()
