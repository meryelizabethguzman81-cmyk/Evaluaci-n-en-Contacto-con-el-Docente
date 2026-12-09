/* =====================================================================
   UNIVERSIDAD INTERNACIONAL DEL ECUADOR (UIDE)
   Materia : Estructura, Modelado y Almacenamiento de Bases de Datos
   Actividad: Aprendizaje Autónomo 2
   Sistema  : StreamUIDE - Servicio de Streaming (similar a Netflix)
   SGBD     : Microsoft SQL Server (T-SQL) - SQL Server 2017 o superior
   Versión   : incluye FK compuesta VISUALIZACION -> EPISODIO y plan por pago
   Contenido: 1) Creación de BD y tablas (PK, FK, restricciones)
              2) Población de datos (>= 10 registros por entidad)
              3) Consultas de verificación
   Ejecución: abrir en SSMS y ejecutar completo (F5). El script se puede
              ejecutar varias veces: si las tablas ya existen, las elimina
              y las vuelve a crear (así los id IDENTITY siempre coinciden
              con las claves foráneas de la población de datos).
   ===================================================================== */

IF DB_ID(N'StreamUIDE') IS NULL
    CREATE DATABASE StreamUIDE;
GO
USE StreamUIDE;
GO

/* Limpieza: elimina las tablas en orden inverso a sus dependencias
   (DROP TABLE IF EXISTS requiere SQL Server 2016 o superior). */
DROP TABLE IF EXISTS VISUALIZACION;
DROP TABLE IF EXISTS CONTENIDO_GENERO;
DROP TABLE IF EXISTS EPISODIO;
DROP TABLE IF EXISTS SERIE;
DROP TABLE IF EXISTS PELICULA;
DROP TABLE IF EXISTS CONTENIDO;
DROP TABLE IF EXISTS GENERO;
DROP TABLE IF EXISTS PAGO;
DROP TABLE IF EXISTS PERFIL;
DROP TABLE IF EXISTS USUARIO;
DROP TABLE IF EXISTS PLAN_SUSCRIPCION;
GO

/* Diagramas en SSMS: si al abrir "Diagramas de base de datos" aparece el error
   "database does not have a valid owner", quite los comentarios de la línea
   siguiente y ejecútela una sola vez.
   -- ALTER AUTHORIZATION ON DATABASE::StreamUIDE TO sa; */
GO

/* ---------------------------------------------------------------------
   1. CREACIÓN DE TABLAS
   --------------------------------------------------------------------- */

CREATE TABLE PLAN_SUSCRIPCION (
    id_plan         INT IDENTITY(1,1) NOT NULL,
    nombre          NVARCHAR(40)  NOT NULL,
    precio_mensual  DECIMAL(6,2)  NOT NULL,
    max_pantallas   TINYINT       NOT NULL,
    calidad         NVARCHAR(10)  NOT NULL,
    CONSTRAINT PK_PLAN_SUSCRIPCION PRIMARY KEY (id_plan),
    CONSTRAINT UQ_PLAN_nombre      UNIQUE (nombre),
    CONSTRAINT CK_PLAN_precio      CHECK (precio_mensual > 0),
    CONSTRAINT CK_PLAN_pantallas   CHECK (max_pantallas BETWEEN 1 AND 6),
    CONSTRAINT CK_PLAN_calidad     CHECK (calidad IN (N'SD', N'HD', N'Full HD', N'4K'))
);
GO

CREATE TABLE USUARIO (
    id_usuario      INT IDENTITY(1,1) NOT NULL,
    nombre          NVARCHAR(60)  NOT NULL,
    apellido        NVARCHAR(60)  NOT NULL,
    email           NVARCHAR(100) NOT NULL,
    pais            NVARCHAR(40)  NOT NULL,
    fecha_registro  DATE          NOT NULL CONSTRAINT DF_USUARIO_registro DEFAULT (CAST(GETDATE() AS DATE)),
    id_plan         INT           NOT NULL,
    CONSTRAINT PK_USUARIO       PRIMARY KEY (id_usuario),
    CONSTRAINT UQ_USUARIO_email UNIQUE (email),
    CONSTRAINT FK_USUARIO_PLAN  FOREIGN KEY (id_plan) REFERENCES PLAN_SUSCRIPCION (id_plan)
);
GO

CREATE TABLE PERFIL (
    id_perfil       INT IDENTITY(1,1) NOT NULL,
    id_usuario      INT           NOT NULL,
    nombre_perfil   NVARCHAR(40)  NOT NULL,
    tipo            NVARCHAR(10)  NOT NULL,
    idioma          CHAR(2)       NOT NULL CONSTRAINT DF_PERFIL_idioma DEFAULT ('ES'),
    CONSTRAINT PK_PERFIL         PRIMARY KEY (id_perfil),
    CONSTRAINT UQ_PERFIL_nombre  UNIQUE (id_usuario, nombre_perfil),
    CONSTRAINT CK_PERFIL_tipo    CHECK (tipo IN (N'Adulto', N'Infantil')),
    CONSTRAINT FK_PERFIL_USUARIO FOREIGN KEY (id_usuario) REFERENCES USUARIO (id_usuario)
        ON DELETE CASCADE
);
GO

/* PAGO guarda el plan y el monto vigentes al momento de pagar: así un cambio de
   plan o de precio no altera el historial de cobros. */
CREATE TABLE PAGO (
    id_pago         INT IDENTITY(1,1) NOT NULL,
    id_usuario      INT           NOT NULL,
    id_plan         INT           NOT NULL,
    fecha_pago      DATE          NOT NULL,
    monto           DECIMAL(8,2)  NOT NULL,
    metodo_pago     NVARCHAR(30)  NOT NULL,
    CONSTRAINT PK_PAGO         PRIMARY KEY (id_pago),
    CONSTRAINT CK_PAGO_monto   CHECK (monto > 0),
    CONSTRAINT CK_PAGO_metodo  CHECK (metodo_pago IN (N'Tarjeta de crédito', N'Tarjeta de débito', N'PayPal', N'Transferencia')),
    CONSTRAINT FK_PAGO_USUARIO FOREIGN KEY (id_usuario) REFERENCES USUARIO (id_usuario),
    CONSTRAINT FK_PAGO_PLAN    FOREIGN KEY (id_plan)    REFERENCES PLAN_SUSCRIPCION (id_plan)
);
GO

CREATE TABLE GENERO (
    id_genero       INT IDENTITY(1,1) NOT NULL,
    nombre          NVARCHAR(30)  NOT NULL,
    CONSTRAINT PK_GENERO        PRIMARY KEY (id_genero),
    CONSTRAINT UQ_GENERO_nombre UNIQUE (nombre)
);
GO

/* Superclase de la especialización (total y disjunta): Película / Serie */
CREATE TABLE CONTENIDO (
    id_contenido    INT IDENTITY(1,1) NOT NULL,
    titulo          NVARCHAR(120) NOT NULL,
    anio_estreno    SMALLINT      NOT NULL,
    clasificacion   NVARCHAR(3)   NOT NULL,
    sinopsis        NVARCHAR(300) NULL,
    tipo            CHAR(1)       NOT NULL,   -- discriminador: P = Película, S = Serie
    CONSTRAINT PK_CONTENIDO       PRIMARY KEY (id_contenido),
    CONSTRAINT CK_CONTENIDO_anio  CHECK (anio_estreno BETWEEN 1900 AND 2100),
    CONSTRAINT CK_CONTENIDO_clasif CHECK (clasificacion IN (N'TP', N'+12', N'+16', N'+18')),
    CONSTRAINT CK_CONTENIDO_tipo  CHECK (tipo IN ('P', 'S'))
);
GO

/* Subclases: comparten la PK de la superclase (PK = FK) */
CREATE TABLE PELICULA (
    id_contenido    INT           NOT NULL,
    duracion_min    SMALLINT      NOT NULL,
    director        NVARCHAR(100) NOT NULL,
    CONSTRAINT PK_PELICULA           PRIMARY KEY (id_contenido),
    CONSTRAINT CK_PELICULA_duracion  CHECK (duracion_min > 0),
    CONSTRAINT FK_PELICULA_CONTENIDO FOREIGN KEY (id_contenido) REFERENCES CONTENIDO (id_contenido)
        ON DELETE CASCADE
);
GO

CREATE TABLE SERIE (
    id_contenido    INT           NOT NULL,
    num_temporadas  TINYINT       NOT NULL,
    creador         NVARCHAR(120) NOT NULL,
    CONSTRAINT PK_SERIE            PRIMARY KEY (id_contenido),
    CONSTRAINT CK_SERIE_temporadas CHECK (num_temporadas > 0),
    CONSTRAINT FK_SERIE_CONTENIDO  FOREIGN KEY (id_contenido) REFERENCES CONTENIDO (id_contenido)
        ON DELETE CASCADE
);
GO

/* Entidad débil: un episodio se identifica por serie + temporada + número */
CREATE TABLE EPISODIO (
    id_contenido    INT           NOT NULL,   -- id de la SERIE (clave parcial heredada)
    num_temporada   TINYINT       NOT NULL,
    num_episodio    SMALLINT      NOT NULL,
    titulo          NVARCHAR(120) NOT NULL,
    duracion_min    SMALLINT      NOT NULL,
    CONSTRAINT PK_EPISODIO          PRIMARY KEY (id_contenido, num_temporada, num_episodio),
    CONSTRAINT CK_EPISODIO_duracion CHECK (duracion_min > 0),
    CONSTRAINT FK_EPISODIO_SERIE    FOREIGN KEY (id_contenido) REFERENCES SERIE (id_contenido)
        ON DELETE CASCADE
);
GO

/* Relación M:N entre CONTENIDO y GENERO */
CREATE TABLE CONTENIDO_GENERO (
    id_contenido    INT NOT NULL,
    id_genero       INT NOT NULL,
    CONSTRAINT PK_CONTENIDO_GENERO PRIMARY KEY (id_contenido, id_genero),
    CONSTRAINT FK_CG_CONTENIDO     FOREIGN KEY (id_contenido) REFERENCES CONTENIDO (id_contenido)
        ON DELETE CASCADE,
    CONSTRAINT FK_CG_GENERO        FOREIGN KEY (id_genero) REFERENCES GENERO (id_genero)
        ON DELETE CASCADE
);
GO

/* Entidad asociativa: un PERFIL visualiza un CONTENIDO en una fecha y hora.
   Si el contenido es una serie, num_temporada y num_episodio indican el episodio
   visto (FK compuesta hacia EPISODIO); en las películas quedan en NULL.
   En SQL Server una FK compuesta con algún NULL no se valida, por eso el CHECK
   exige que ambos campos estén llenos o ambos vacíos. */
CREATE TABLE VISUALIZACION (
    id_visualizacion INT IDENTITY(1,1) NOT NULL,
    id_perfil        INT          NOT NULL,
    id_contenido     INT          NOT NULL,
    num_temporada    TINYINT      NULL,
    num_episodio     SMALLINT     NULL,
    fecha_hora       DATETIME2(0) NOT NULL CONSTRAINT DF_VIS_fecha DEFAULT (SYSDATETIME()),
    minutos_vistos   SMALLINT     NOT NULL,
    CONSTRAINT PK_VISUALIZACION     PRIMARY KEY (id_visualizacion),
    CONSTRAINT CK_VIS_minutos       CHECK (minutos_vistos >= 0),
    CONSTRAINT CK_VIS_episodio      CHECK ((num_temporada IS NULL AND num_episodio IS NULL)
                                        OR (num_temporada IS NOT NULL AND num_episodio IS NOT NULL)),
    CONSTRAINT FK_VIS_PERFIL        FOREIGN KEY (id_perfil) REFERENCES PERFIL (id_perfil)
        ON DELETE CASCADE,
    CONSTRAINT FK_VIS_CONTENIDO     FOREIGN KEY (id_contenido) REFERENCES CONTENIDO (id_contenido),
    CONSTRAINT FK_VIS_EPISODIO      FOREIGN KEY (id_contenido, num_temporada, num_episodio)
        REFERENCES EPISODIO (id_contenido, num_temporada, num_episodio)
);
GO

/* Índices sobre claves foráneas de mayor uso en consultas */
CREATE INDEX IX_USUARIO_plan        ON USUARIO (id_plan);
CREATE INDEX IX_PAGO_usuario        ON PAGO (id_usuario);
CREATE INDEX IX_PAGO_plan           ON PAGO (id_plan);
CREATE INDEX IX_VIS_perfil          ON VISUALIZACION (id_perfil);
CREATE INDEX IX_VIS_contenido       ON VISUALIZACION (id_contenido);
GO

/* ---------------------------------------------------------------------
   2. POBLACIÓN DE DATOS (datos de prueba ficticios)
   Los id autonuméricos (IDENTITY) se generan en el orden de inserción;
   por eso las claves foráneas de abajo asumen una base recién creada.
   --------------------------------------------------------------------- */

-- PLAN_SUSCRIPCION (10 registros)
INSERT INTO PLAN_SUSCRIPCION (nombre, precio_mensual, max_pantallas, calidad) VALUES
    (N'Móvil', 3.99, 1, N'SD'),
    (N'Básico', 5.99, 1, N'HD'),
    (N'Estudiante', 4.99, 1, N'HD'),
    (N'Estándar', 8.99, 2, N'HD'),
    (N'Dúo', 10.99, 2, N'Full HD'),
    (N'Familiar', 12.99, 4, N'Full HD'),
    (N'Premium', 14.99, 4, N'4K'),
    (N'Premium Plus', 17.99, 6, N'4K'),
    (N'Anual Estándar', 7.49, 2, N'HD'),
    (N'Anual Premium', 12.49, 4, N'4K');
GO
-- USUARIO (10 registros)
INSERT INTO USUARIO (nombre, apellido, email, pais, fecha_registro, id_plan) VALUES
    (N'María Fernanda', N'Salazar', N'maria.salazar@example.com', N'Ecuador', N'2024-01-15', 4),
    (N'Carlos Andrés', N'Mora', N'carlos.mora@example.com', N'Ecuador', N'2024-03-20', 7),
    (N'Lucía', N'Paredes', N'lucia.paredes@example.com', N'Colombia', N'2025-02-02', 2),
    (N'Diego Armando', N'Cedeño', N'diego.cedeno@example.com', N'Ecuador', N'2023-11-05', 6),
    (N'Valentina', N'Rojas', N'valentina.rojas@example.com', N'Chile', N'2025-06-11', 3),
    (N'Jorge Luis', N'Intriago', N'jorge.intriago@example.com', N'Ecuador', N'2024-03-01', 9),
    (N'Camila', N'Torres', N'camila.torres@example.com', N'Perú', N'2025-04-18', 1),
    (N'Andrés Felipe', N'Vera', N'andres.vera@example.com', N'México', N'2024-09-25', 8),
    (N'Sofía', N'Mendoza', N'sofia.mendoza@example.com', N'Ecuador', N'2025-10-09', 5),
    (N'Mateo', N'Alvarado', N'mateo.alvarado@example.com', N'Argentina', N'2025-08-30', 10);
GO
-- PERFIL (15 registros)
INSERT INTO PERFIL (id_usuario, nombre_perfil, tipo, idioma) VALUES
    (1, N'María', N'Adulto', N'ES'),
    (1, N'Kids Salazar', N'Infantil', N'ES'),
    (2, N'Carlos', N'Adulto', N'EN'),
    (2, N'Carlos Jr.', N'Infantil', N'ES'),
    (3, N'Lucía', N'Adulto', N'ES'),
    (4, N'Diego', N'Adulto', N'ES'),
    (4, N'Mamá', N'Adulto', N'ES'),
    (4, N'Peques', N'Infantil', N'ES'),
    (5, N'Valentina', N'Adulto', N'ES'),
    (6, N'Jorge', N'Adulto', N'ES'),
    (7, N'Camila', N'Adulto', N'ES'),
    (8, N'Andrés', N'Adulto', N'EN'),
    (8, N'Invitados', N'Adulto', N'ES'),
    (9, N'Sofía', N'Adulto', N'ES'),
    (10, N'Mateo', N'Adulto', N'ES');
GO
-- PAGO (15 registros)
INSERT INTO PAGO (id_usuario, id_plan, fecha_pago, monto, metodo_pago) VALUES
    (1, 2, N'2026-09-15', 5.99, N'Tarjeta de crédito'),
    (1, 2, N'2026-10-15', 5.99, N'Tarjeta de crédito'),
    (2, 7, N'2026-09-20', 14.99, N'PayPal'),
    (2, 7, N'2026-10-20', 14.99, N'PayPal'),
    (3, 2, N'2026-10-02', 5.99, N'Tarjeta de débito'),
    (4, 6, N'2026-10-05', 12.99, N'Tarjeta de crédito'),
    (5, 3, N'2026-10-11', 4.99, N'Transferencia'),
    (6, 9, N'2026-03-01', 89.88, N'Tarjeta de crédito'),
    (7, 1, N'2026-10-18', 3.99, N'Tarjeta de débito'),
    (8, 8, N'2026-09-25', 17.99, N'Tarjeta de crédito'),
    (8, 8, N'2026-10-25', 17.99, N'Tarjeta de crédito'),
    (9, 5, N'2026-10-09', 10.99, N'PayPal'),
    (10, 10, N'2026-08-30', 149.88, N'Tarjeta de crédito'),
    (3, 2, N'2026-11-02', 5.99, N'Tarjeta de débito'),
    (1, 4, N'2026-11-15', 8.99, N'Tarjeta de crédito');
GO
-- GENERO (10 registros)
INSERT INTO GENERO (nombre) VALUES
    (N'Drama'),
    (N'Comedia'),
    (N'Ciencia ficción'),
    (N'Acción'),
    (N'Animación'),
    (N'Crimen'),
    (N'Suspenso'),
    (N'Fantasía'),
    (N'Musical'),
    (N'Misterio');
GO
-- CONTENIDO (20 registros: ids 1-10 películas, ids 11-20 series)
INSERT INTO CONTENIDO (titulo, anio_estreno, clasificacion, sinopsis, tipo) VALUES
    (N'El Padrino', 1972, N'+16', N'La saga de la familia Corleone y la sucesión del poder en la mafia.', 'P'),
    (N'Parásitos', 2019, N'+16', N'Una familia pobre se infiltra en el hogar de una familia adinerada.', 'P'),
    (N'Intensamente', 2015, N'TP', N'Las emociones de una niña se enfrentan a una gran mudanza.', 'P'),
    (N'Interestelar', 2014, N'+12', N'Un grupo de astronautas viaja por un agujero de gusano para salvar a la humanidad.', 'P'),
    (N'Coco', 2017, N'TP', N'Un niño viaja a la Tierra de los Muertos para descubrir la historia de su familia.', 'P'),
    (N'El Origen', 2010, N'+12', N'Un ladrón roba secretos entrando en los sueños de sus víctimas.', 'P'),
    (N'Gladiador', 2000, N'+16', N'Un general romano traicionado busca venganza en la arena.', 'P'),
    (N'La La Land', 2016, N'+12', N'Una actriz y un pianista persiguen sus sueños en Los Ángeles.', 'P'),
    (N'Matrix', 1999, N'+16', N'Un programador descubre que la realidad es una simulación.', 'P'),
    (N'Whiplash', 2014, N'+16', N'Un joven baterista se somete a un exigente profesor de jazz.', 'P'),
    (N'Breaking Bad', 2008, N'+16', N'Un profesor de química se convierte en fabricante de metanfetamina.', 'S'),
    (N'Game of Thrones', 2011, N'+16', N'Casas nobles luchan por el control de los Siete Reinos.', 'S'),
    (N'The Office', 2005, N'+12', N'Comedia de falsos documentales sobre la vida en una oficina.', 'S'),
    (N'Friends', 1994, N'+12', N'Seis amigos enfrentan la vida y el amor en Nueva York.', 'S'),
    (N'Chernobyl', 2019, N'+16', N'Reconstrucción del desastre nuclear de 1986.', 'S'),
    (N'Dark', 2017, N'+16', N'La desaparición de un niño revela secretos y viajes en el tiempo.', 'S'),
    (N'La Casa de Papel', 2017, N'+16', N'Un grupo de ladrones planea un atraco a la Fábrica de Moneda.', 'S'),
    (N'Narcos', 2015, N'+16', N'El ascenso y la caída de los grandes narcotraficantes colombianos.', 'S'),
    (N'Avatar: La leyenda de Aang', 2005, N'TP', N'Un joven avatar debe dominar los cuatro elementos para detener la guerra.', 'S'),
    (N'Sherlock', 2010, N'+12', N'Un detective moderno resuelve crímenes en Londres junto al Dr. Watson.', 'S');
GO
-- PELICULA (10 registros)
INSERT INTO PELICULA (id_contenido, duracion_min, director) VALUES
    (1, 175, N'Francis Ford Coppola'),
    (2, 132, N'Bong Joon-ho'),
    (3, 95, N'Pete Docter'),
    (4, 169, N'Christopher Nolan'),
    (5, 105, N'Lee Unkrich'),
    (6, 148, N'Christopher Nolan'),
    (7, 155, N'Ridley Scott'),
    (8, 128, N'Damien Chazelle'),
    (9, 136, N'Lana Wachowski y Lilly Wachowski'),
    (10, 107, N'Damien Chazelle');
GO
-- SERIE (10 registros)
INSERT INTO SERIE (id_contenido, num_temporadas, creador) VALUES
    (11, 5, N'Vince Gilligan'),
    (12, 8, N'David Benioff y D. B. Weiss'),
    (13, 9, N'Greg Daniels'),
    (14, 10, N'David Crane y Marta Kauffman'),
    (15, 1, N'Craig Mazin'),
    (16, 3, N'Baran bo Odar y Jantje Friese'),
    (17, 5, N'Álex Pina'),
    (18, 3, N'Chris Brancato, Carlo Bernard y Doug Miro'),
    (19, 3, N'Michael Dante DiMartino y Bryan Konietzko'),
    (20, 4, N'Mark Gatiss y Steven Moffat');
GO
-- EPISODIO (11 registros)
INSERT INTO EPISODIO (id_contenido, num_temporada, num_episodio, titulo, duracion_min) VALUES
    (11, 1, 1, N'Pilot', 58),
    (11, 1, 2, N'Cat''s in the Bag...', 48),
    (12, 1, 1, N'Winter Is Coming', 62),
    (13, 1, 1, N'Pilot', 22),
    (14, 1, 1, N'The One Where Monica Gets a Roommate', 22),
    (15, 1, 1, N'1:23:45', 60),
    (16, 1, 1, N'Secrets', 51),
    (17, 1, 1, N'Efectuar lo acordado', 70),
    (18, 1, 1, N'Descenso', 57),
    (19, 1, 1, N'The Boy in the Iceberg', 23),
    (20, 1, 1, N'A Study in Pink', 88);
GO
-- CONTENIDO_GENERO (42 registros)
INSERT INTO CONTENIDO_GENERO (id_contenido, id_genero) VALUES
    (1, 1),
    (1, 6),
    (2, 1),
    (2, 7),
    (3, 5),
    (3, 2),
    (4, 3),
    (4, 1),
    (5, 5),
    (5, 9),
    (5, 8),
    (6, 3),
    (6, 4),
    (6, 7),
    (7, 4),
    (7, 1),
    (8, 9),
    (8, 1),
    (9, 3),
    (9, 4),
    (10, 1),
    (10, 9),
    (11, 1),
    (11, 6),
    (12, 8),
    (12, 1),
    (13, 2),
    (14, 2),
    (15, 1),
    (16, 3),
    (16, 10),
    (16, 7),
    (17, 4),
    (17, 6),
    (17, 7),
    (18, 6),
    (18, 1),
    (19, 5),
    (19, 8),
    (19, 4),
    (20, 10),
    (20, 6);
GO
-- VISUALIZACION (16 registros; NULL en temporada y episodio cuando es película)
INSERT INTO VISUALIZACION (id_perfil, id_contenido, fecha_hora, minutos_vistos, num_temporada, num_episodio) VALUES
    (1, 11, N'2026-10-03T21:15:00', 58, 1, 1),
    (1, 11, N'2026-10-04T21:20:00', 48, 1, 2),
    (1, 2, N'2026-10-05T20:30:00', 132, NULL, NULL),
    (2, 5, N'2026-10-06T16:00:00', 105, NULL, NULL),
    (3, 4, N'2026-10-07T22:10:00', 169, NULL, NULL),
    (3, 16, N'2026-10-09T23:00:00', 51, 1, 1),
    (4, 3, N'2026-10-08T15:20:00', 95, NULL, NULL),
    (5, 14, N'2026-10-10T19:45:00', 22, 1, 1),
    (6, 1, N'2026-10-11T21:00:00', 120, NULL, NULL),
    (7, 17, N'2026-10-12T20:15:00', 70, 1, 1),
    (8, 19, N'2026-10-13T17:30:00', 23, 1, 1),
    (9, 13, N'2026-10-14T18:40:00', 22, 1, 1),
    (10, 20, N'2026-10-15T22:00:00', 88, 1, 1),
    (11, 8, N'2026-10-16T20:05:00', 128, NULL, NULL),
    (12, 6, N'2026-10-17T21:30:00', 148, NULL, NULL),
    (15, 15, N'2026-10-18T22:45:00', 60, 1, 1);
GO
/* ---------------------------------------------------------------------
   3. CONSULTAS DE VERIFICACIÓN
   --------------------------------------------------------------------- */

-- 3.1 Cantidad de registros por tabla
SELECT 'PLAN_SUSCRIPCION' AS tabla, COUNT(*) AS registros FROM PLAN_SUSCRIPCION UNION ALL
SELECT 'USUARIO',          COUNT(*) FROM USUARIO          UNION ALL
SELECT 'PERFIL',           COUNT(*) FROM PERFIL           UNION ALL
SELECT 'PAGO',             COUNT(*) FROM PAGO             UNION ALL
SELECT 'GENERO',           COUNT(*) FROM GENERO           UNION ALL
SELECT 'CONTENIDO',        COUNT(*) FROM CONTENIDO        UNION ALL
SELECT 'PELICULA',         COUNT(*) FROM PELICULA         UNION ALL
SELECT 'SERIE',            COUNT(*) FROM SERIE            UNION ALL
SELECT 'EPISODIO',         COUNT(*) FROM EPISODIO         UNION ALL
SELECT 'CONTENIDO_GENERO', COUNT(*) FROM CONTENIDO_GENERO UNION ALL
SELECT 'VISUALIZACION',    COUNT(*) FROM VISUALIZACION;
GO

-- 3.2 Usuarios con su plan y total pagado (PLAN es palabra reservada de T-SQL: por eso el alias es plan_contratado)
SELECT u.nombre + N' ' + u.apellido AS usuario, p.nombre AS plan_contratado,
       p.precio_mensual, COALESCE(SUM(pg.monto), 0) AS total_pagado
FROM USUARIO u
JOIN PLAN_SUSCRIPCION p ON p.id_plan = u.id_plan
LEFT JOIN PAGO pg       ON pg.id_usuario = u.id_usuario
GROUP BY u.id_usuario, u.nombre, u.apellido, p.nombre, p.precio_mensual
ORDER BY total_pagado DESC;
GO

-- 3.3 Catálogo con sus géneros (STRING_AGG requiere SQL Server 2017+)
SELECT c.id_contenido, c.titulo, c.tipo,
       STRING_AGG(g.nombre, N', ') AS generos
FROM CONTENIDO c
JOIN CONTENIDO_GENERO cg ON cg.id_contenido = c.id_contenido
JOIN GENERO g            ON g.id_genero = cg.id_genero
GROUP BY c.id_contenido, c.titulo, c.tipo
ORDER BY c.id_contenido;
GO

-- 3.4 Contenido más visto (minutos totales por título)
SELECT c.titulo, COUNT(*) AS reproducciones, SUM(v.minutos_vistos) AS minutos_totales
FROM VISUALIZACION v
JOIN CONTENIDO c ON c.id_contenido = v.id_contenido
GROUP BY c.id_contenido, c.titulo
ORDER BY minutos_totales DESC;
GO

-- 3.5 Episodios con la serie a la que pertenecen (entidad débil)
SELECT c.titulo AS serie, e.num_temporada, e.num_episodio, e.titulo AS episodio, e.duracion_min
FROM EPISODIO e
JOIN SERIE s     ON s.id_contenido = e.id_contenido
JOIN CONTENIDO c ON c.id_contenido = s.id_contenido
ORDER BY c.titulo, e.num_temporada, e.num_episodio;
GO

-- 3.6 Minutos vistos por episodio (solo series): el episodio que vio cada perfil
SELECT c.titulo AS serie, v.num_temporada, v.num_episodio, e.titulo AS episodio,
       pf.nombre_perfil, v.minutos_vistos
FROM VISUALIZACION v
JOIN EPISODIO e  ON e.id_contenido = v.id_contenido AND e.num_temporada = v.num_temporada
                AND e.num_episodio = v.num_episodio
JOIN CONTENIDO c ON c.id_contenido = v.id_contenido
JOIN PERFIL pf   ON pf.id_perfil = v.id_perfil
ORDER BY c.titulo, v.num_temporada, v.num_episodio;
GO

-- 3.7 Historial de pagos con el plan vigente en cada fecha (ejemplo: cambio de plan de un usuario)
SELECT u.nombre + N' ' + u.apellido AS usuario, pg.fecha_pago, p.nombre AS plan_pagado, pg.monto
FROM PAGO pg
JOIN USUARIO u         ON u.id_usuario = pg.id_usuario
JOIN PLAN_SUSCRIPCION p ON p.id_plan = pg.id_plan
WHERE pg.id_usuario = 1
ORDER BY pg.fecha_pago;
GO

-- 3.8 Regla de negocio RN6: visualizaciones de series sin episodio o de películas con episodio (debe devolver 0 filas)
SELECT v.id_visualizacion, c.titulo, c.tipo, v.num_temporada, v.num_episodio
FROM VISUALIZACION v
JOIN CONTENIDO c ON c.id_contenido = v.id_contenido
WHERE (c.tipo = 'S' AND v.num_episodio IS NULL)
   OR (c.tipo = 'P' AND v.num_episodio IS NOT NULL);
GO

-- 3.9 Regla de negocio RN5: perfiles infantiles que vieron contenido no apto (debe devolver 0 filas)
SELECT pf.nombre_perfil, c.titulo, c.clasificacion
FROM VISUALIZACION v
JOIN PERFIL pf   ON pf.id_perfil = v.id_perfil
JOIN CONTENIDO c ON c.id_contenido = v.id_contenido
WHERE pf.tipo = N'Infantil' AND c.clasificacion <> N'TP';
GO
