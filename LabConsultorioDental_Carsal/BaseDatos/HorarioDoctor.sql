-- =====================================================================
-- CONSULTORIO DENTAL CARSAL - TABLA NUEVA: HorarioDoctor
-- ---------------------------------------------------------------------
-- Guarda qué días y en qué horas atiende cada doctor.
-- Un doctor puede tener varios turnos (ej. Lunes 08:00-12:00 y
-- Lunes 14:00-18:00)  ->  relación 1 a N:  Doctor 1 ---- N HorarioDoctor
--
-- diaSemana: 1 = Lunes, 2 = Martes, ... 6 = Sábado, 7 = Domingo
--
-- Sirve para:
--   * Mostrar el horario de atención de cada doctor.
--   * No permitir citas fuera del horario del doctor.
--
-- No modifica ninguna tabla existente: el escritorio y la web siguen
-- funcionando igual después de ejecutarlo.
-- El script se puede ejecutar más de una vez.
-- =====================================================================
USE LabConsultorioDental_Carsal;
GO

-- =====================================================================
-- 1. CREAR LA TABLA
-- =====================================================================
IF OBJECT_ID('dbo.HorarioDoctor') IS NULL
BEGIN
    CREATE TABLE dbo.HorarioDoctor
    (
        id                    INT IDENTITY(1,1) NOT NULL,
        idDoctor              INT      NOT NULL,
        diaSemana             TINYINT  NOT NULL,
        horaInicio            TIME(0)  NOT NULL,
        horaFin               TIME(0)  NOT NULL,
        estado                BIT      NOT NULL CONSTRAINT df_HorarioDoctor_Estado DEFAULT 1,
        idUsuarioRegistro     INT      NULL,
        fechaRegistro         DATETIME NOT NULL CONSTRAINT df_HorarioDoctor_FechaRegistro DEFAULT GETDATE(),
        idUsuarioModificacion INT      NULL,
        fechaModificacion     DATETIME NULL,

        CONSTRAINT pk_HorarioDoctor PRIMARY KEY (id),

        CONSTRAINT fk_HorarioDoctor_Doctor
            FOREIGN KEY (idDoctor) REFERENCES dbo.Doctor(id),
        CONSTRAINT fk_HorarioDoctor_UsuarioRegistro
            FOREIGN KEY (idUsuarioRegistro) REFERENCES dbo.Usuario(id),
        CONSTRAINT fk_HorarioDoctor_UsuarioModificacion
            FOREIGN KEY (idUsuarioModificacion) REFERENCES dbo.Usuario(id),

        CONSTRAINT ck_HorarioDoctor_DiaSemana
            CHECK (diaSemana BETWEEN 1 AND 7),
        CONSTRAINT ck_HorarioDoctor_Horas
            CHECK (horaFin > horaInicio)
    );
END;
GO

-- =====================================================================
-- 2. DATOS PRELIMINARES
--    A cada doctor activo que todavía no tenga horario:
--      Lunes a Viernes: 08:00-12:00 y 14:00-18:00
--      Sábado:          08:00-12:00
-- =====================================================================
;WITH Turno AS
(
    SELECT dia, inicio, fin
    FROM (VALUES
        (1, '08:00', '12:00'), (1, '14:00', '18:00'),
        (2, '08:00', '12:00'), (2, '14:00', '18:00'),
        (3, '08:00', '12:00'), (3, '14:00', '18:00'),
        (4, '08:00', '12:00'), (4, '14:00', '18:00'),
        (5, '08:00', '12:00'), (5, '14:00', '18:00'),
        (6, '08:00', '12:00')
    ) AS T(dia, inicio, fin)
)
INSERT INTO dbo.HorarioDoctor (idDoctor, diaSemana, horaInicio, horaFin)
SELECT D.id, T.dia, T.inicio, T.fin
FROM dbo.Doctor D
CROSS JOIN Turno T
WHERE D.estado = 1
  AND NOT EXISTS (SELECT 1 FROM dbo.HorarioDoctor H WHERE H.idDoctor = D.id);
GO

-- =====================================================================
-- 3. PROCEDIMIENTOS ALMACENADOS
-- =====================================================================

-- Listar el horario de un doctor (o de todos si @IdDoctor es NULL)
CREATE OR ALTER PROCEDURE dbo.paHorarioDoctorListar
    @IdDoctor INT = NULL
AS
BEGIN
    SET NOCOUNT ON;

    SELECT
        H.id AS IdHorario,
        H.idDoctor AS IdDoctor,
        D.nombres + ' ' + D.apellidos AS Doctor,
        H.diaSemana AS DiaSemana,
        CASE H.diaSemana
            WHEN 1 THEN 'Lunes'     WHEN 2 THEN 'Martes'
            WHEN 3 THEN 'Miércoles' WHEN 4 THEN 'Jueves'
            WHEN 5 THEN 'Viernes'   WHEN 6 THEN 'Sábado'
            ELSE 'Domingo'
        END AS Dia,
        CONVERT(VARCHAR(5), H.horaInicio, 108) AS HoraInicio,
        CONVERT(VARCHAR(5), H.horaFin, 108)    AS HoraFin
    FROM dbo.HorarioDoctor H
    INNER JOIN dbo.Doctor D ON H.idDoctor = D.id
    WHERE H.estado = 1
      AND (@IdDoctor IS NULL OR H.idDoctor = @IdDoctor)
    ORDER BY Doctor, H.diaSemana, H.horaInicio;
END;
GO

-- Registrar un turno (no permite que se cruce con otro del mismo doctor)
CREATE OR ALTER PROCEDURE dbo.paHorarioDoctorInsertar
    @IdDoctor INT,
    @DiaSemana TINYINT,
    @HoraInicio TIME(0),
    @HoraFin TIME(0),
    @IdUsuarioRegistro INT
AS
BEGIN
    SET NOCOUNT ON;

    IF NOT EXISTS (SELECT 1 FROM dbo.Doctor WHERE id = @IdDoctor AND estado = 1)
    BEGIN
        RAISERROR('El doctor no existe o está inactivo.', 16, 1);
        RETURN;
    END

    IF @DiaSemana NOT BETWEEN 1 AND 7
    BEGIN
        RAISERROR('El día debe estar entre 1 (Lunes) y 7 (Domingo).', 16, 1);
        RETURN;
    END

    IF @HoraFin <= @HoraInicio
    BEGIN
        RAISERROR('La hora de fin debe ser mayor a la hora de inicio.', 16, 1);
        RETURN;
    END

    -- Dos turnos se cruzan si uno empieza antes de que el otro termine
    IF EXISTS (SELECT 1 FROM dbo.HorarioDoctor
               WHERE idDoctor = @IdDoctor
                 AND diaSemana = @DiaSemana
                 AND estado = 1
                 AND @HoraInicio < horaFin
                 AND @HoraFin > horaInicio)
    BEGIN
        RAISERROR('El turno se cruza con otro horario del doctor ese día.', 16, 1);
        RETURN;
    END

    INSERT INTO dbo.HorarioDoctor
        (idDoctor, diaSemana, horaInicio, horaFin,
         estado, idUsuarioRegistro, fechaRegistro)
    VALUES
        (@IdDoctor, @DiaSemana, @HoraInicio, @HoraFin,
         1, @IdUsuarioRegistro, GETDATE());
END;
GO

-- Eliminación lógica de un turno
CREATE OR ALTER PROCEDURE dbo.paHorarioDoctorEliminar
    @IdHorario INT,
    @IdUsuarioModificacion INT
AS
BEGIN
    SET NOCOUNT ON;

    UPDATE dbo.HorarioDoctor
    SET estado = 0,
        idUsuarioModificacion = @IdUsuarioModificacion,
        fechaModificacion = GETDATE()
    WHERE id = @IdHorario;
END;
GO

-- ¿El doctor atiende en esa fecha y hora?  Devuelve Atiende = 1 o 0.
-- Se usará al registrar una cita.
CREATE OR ALTER PROCEDURE dbo.paHorarioDoctorVerificar
    @IdDoctor INT,
    @FechaHora DATETIME
AS
BEGIN
    SET NOCOUNT ON;

    -- Día de la semana con Lunes = 1, sin importar la configuración del servidor
    DECLARE @Dia TINYINT = ((DATEPART(WEEKDAY, @FechaHora) + @@DATEFIRST - 2) % 7) + 1;
    DECLARE @Hora TIME(0) = CAST(@FechaHora AS TIME(0));

    SELECT CAST(CASE WHEN EXISTS (
                SELECT 1 FROM dbo.HorarioDoctor
                WHERE idDoctor = @IdDoctor
                  AND diaSemana = @Dia
                  AND estado = 1
                  AND @Hora >= horaInicio
                  AND @Hora <  horaFin)
           THEN 1 ELSE 0 END AS BIT) AS Atiende;
END;
GO

-- =====================================================================
-- COMPROBAR
-- =====================================================================
EXEC dbo.paHorarioDoctorListar;

-- Prueba: un lunes a las 09:00 debe dar 1, un domingo debe dar 0
DECLARE @Doc INT = (SELECT TOP 1 id FROM dbo.Doctor WHERE estado = 1);
EXEC dbo.paHorarioDoctorVerificar @Doc, '2026-11-30 09:00';  -- lunes
EXEC dbo.paHorarioDoctorVerificar @Doc, '2026-11-29 09:00';  -- domingo
GO
