/* =====================================================================
   StreamUIDE - Datos de prueba adicionales (enero y mayo de 2026)
   Motivo: las visualizaciones originales solo son de octubre, por lo que la
   consulta "visualizaciones de enero y mayo" no devolvería filas.
   Ejecutar en SSMS DESPUÉS de StreamUIDE_SQLServer.sql (una sola vez; si ya
   existen visualizaciones en enero o mayo, no inserta nada).
   Respeta las reglas: RN5 (perfil infantil solo ve contenido TP) y RN6
   (series con temporada y episodio; películas con NULL).
   ===================================================================== */
USE StreamUIDE;
GO

IF NOT EXISTS (SELECT 1 FROM VISUALIZACION WHERE MONTH(fecha_hora) IN (1, 5))
BEGIN
    INSERT INTO VISUALIZACION (id_perfil, id_contenido, fecha_hora, minutos_vistos, num_temporada, num_episodio) VALUES
        (3,  11, N'2026-01-10T20:30:00',  58, 1, 1),     -- Carlos: Breaking Bad, T1E1
        (1,   9, N'2026-01-18T22:00:00', 136, NULL, NULL), -- María: Matrix
        (6,  12, N'2026-01-25T21:10:00',  62, 1, 1),     -- Diego: Game of Thrones, T1E1
        (5,   7, N'2026-05-03T19:30:00', 155, NULL, NULL), -- Lucía: Gladiador
        (9,   1, N'2026-05-12T20:45:00', 175, NULL, NULL), -- Valentina: El Padrino
        (2,   3, N'2026-05-17T16:30:00',  95, NULL, NULL), -- Kids Salazar (infantil): Intensamente (TP)
        (12, 16, N'2026-05-22T23:15:00',  51, 1, 1);     -- Andrés: Dark, T1E1
END
GO

-- Verificación: deben aparecer 7 filas (3 de enero y 4 de mayo)
SELECT id_visualizacion, id_perfil, id_contenido, fecha_hora, minutos_vistos
FROM VISUALIZACION
WHERE MONTH(fecha_hora) IN (1, 5)
ORDER BY fecha_hora;
GO
