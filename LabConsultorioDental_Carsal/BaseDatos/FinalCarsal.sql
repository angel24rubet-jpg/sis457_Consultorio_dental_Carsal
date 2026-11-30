-- =====================================================================
-- CONSULTORIO DENTAL CARSAL - BASE DE DATOS FINAL
-- SIS457 - Proyecto final (Aplicación Web WebCarsal)
-- ---------------------------------------------------------------------
-- Base de datos: FinalCarsal
--
-- Contenido:
--   PARTE 1: Crear la base de datos
--   PARTE 2: Tablas (DDL) con la convención de nombres:
--              PK = id, FK = idTabla, campos en camelCase,
--              restricciones pk_, fk_, uq_, ck_
--   PARTE 3: Procedimientos almacenados
--   PARTE 4: Datos preliminares (DML)
--   PARTE 5: Comprobación
--
-- Tablas (10):
--   Usuario, Especialidad, Doctor, HorarioDoctor, Paciente, Servicio,
--   Cita, HistorialClinico, Pago, DetallePago
--
-- Login de SQL Server para la web publicada en IIS:
--   usuario: usrcarsal   contraseña: 123456   (rol db_owner en FinalCarsal)
--   (SQL Server debe tener activada la autenticación de SQL Server y Windows)
--
-- Acceso al sistema (datos preliminares):
--   Administrador:  usuario: administrador   contraseña: admin123
--   Doctor:         usuario: drmendoza       contraseña: doctor123
--
-- ¡ATENCIÓN! Si la base FinalCarsal ya existe, se BORRA y se crea de nuevo.
-- =====================================================================

-- =====================================================================
-- PARTE 1: CREAR LA BASE DE DATOS
-- =====================================================================
USE master;
GO

IF DB_ID('FinalCarsal') IS NOT NULL
BEGIN
    ALTER DATABASE FinalCarsal SET SINGLE_USER WITH ROLLBACK IMMEDIATE;
    DROP DATABASE FinalCarsal;
END;
GO

CREATE DATABASE FinalCarsal;
GO

-- Login con el que se conecta la web publicada en IIS
-- (IIS no corre con tu usuario de Windows, por eso necesita un login de SQL Server)
IF NOT EXISTS (SELECT 1 FROM sys.server_principals WHERE name = 'usrcarsal')
    CREATE LOGIN usrcarsal WITH PASSWORD = N'123456',
        DEFAULT_DATABASE = FinalCarsal,
        CHECK_EXPIRATION = OFF,
        CHECK_POLICY = OFF;
GO

USE FinalCarsal;
GO

CREATE USER usrcarsal FOR LOGIN usrcarsal;
GO

ALTER ROLE db_owner ADD MEMBER usrcarsal;
GO

-- =====================================================================
-- PARTE 2: TABLAS
-- =====================================================================

-- ---------------------------------------------------------------------
-- Usuario: cuentas para iniciar sesión (web y escritorio)
-- claveHash = PBKDF2 con sal aleatoria, formato "sal:hash" en Base64
-- (la FK hacia Doctor se agrega después de crear Doctor)
-- ---------------------------------------------------------------------
CREATE TABLE dbo.Usuario
(
    id            INT IDENTITY(1,1) NOT NULL,
    nombreUsuario VARCHAR(50)  NOT NULL,
    claveHash     VARCHAR(255) NOT NULL,
    rol           VARCHAR(20)  NOT NULL,
    idDoctor      INT          NULL,
    estado        BIT          NOT NULL CONSTRAINT df_Usuario_Estado DEFAULT 1,

    CONSTRAINT pk_Usuario PRIMARY KEY (id),
    CONSTRAINT uq_Usuario_NombreUsuario UNIQUE (nombreUsuario),
    CONSTRAINT ck_Usuario_Rol CHECK (rol IN ('Administrador', 'Doctor'))
);
GO

-- ---------------------------------------------------------------------
-- Especialidad
-- ---------------------------------------------------------------------
CREATE TABLE dbo.Especialidad
(
    id                    INT IDENTITY(1,1) NOT NULL,
    nombre                VARCHAR(100) NOT NULL,
    descripcion           VARCHAR(250) NULL,
    estado                BIT          NOT NULL CONSTRAINT df_Especialidad_Estado DEFAULT 1,
    idUsuarioRegistro     INT          NULL,
    fechaRegistro         DATETIME     NOT NULL CONSTRAINT df_Especialidad_FechaRegistro DEFAULT GETDATE(),
    idUsuarioModificacion INT          NULL,
    fechaModificacion     DATETIME     NULL,

    CONSTRAINT pk_Especialidad PRIMARY KEY (id),
    CONSTRAINT uq_Especialidad_Nombre UNIQUE (nombre),
    CONSTRAINT fk_Especialidad_UsuarioRegistro
        FOREIGN KEY (idUsuarioRegistro) REFERENCES dbo.Usuario(id),
    CONSTRAINT fk_Especialidad_UsuarioModificacion
        FOREIGN KEY (idUsuarioModificacion) REFERENCES dbo.Usuario(id)
);
GO

-- ---------------------------------------------------------------------
-- Doctor
-- ---------------------------------------------------------------------
CREATE TABLE dbo.Doctor
(
    id                    INT IDENTITY(1,1) NOT NULL,
    ci                    VARCHAR(20)  NOT NULL,
    nombres               VARCHAR(100) NOT NULL,
    apellidos             VARCHAR(200) NOT NULL,
    celular               VARCHAR(20)  NULL,
    idEspecialidad        INT          NOT NULL,
    direccion             VARCHAR(200) NULL,
    estado                BIT          NOT NULL CONSTRAINT df_Doctor_Estado DEFAULT 1,
    idUsuarioRegistro     INT          NULL,
    fechaRegistro         DATETIME     NOT NULL CONSTRAINT df_Doctor_FechaRegistro DEFAULT GETDATE(),
    idUsuarioModificacion INT          NULL,
    fechaModificacion     DATETIME     NULL,

    CONSTRAINT pk_Doctor PRIMARY KEY (id),
    CONSTRAINT uq_Doctor_Ci UNIQUE (ci),
    CONSTRAINT fk_Doctor_Especialidad
        FOREIGN KEY (idEspecialidad) REFERENCES dbo.Especialidad(id),
    CONSTRAINT fk_Doctor_UsuarioRegistro
        FOREIGN KEY (idUsuarioRegistro) REFERENCES dbo.Usuario(id),
    CONSTRAINT fk_Doctor_UsuarioModificacion
        FOREIGN KEY (idUsuarioModificacion) REFERENCES dbo.Usuario(id)
);
GO

-- Un usuario con rol Doctor queda vinculado a su registro de Doctor
ALTER TABLE dbo.Usuario ADD CONSTRAINT fk_Usuario_Doctor
    FOREIGN KEY (idDoctor) REFERENCES dbo.Doctor(id);
GO

-- ---------------------------------------------------------------------
-- HorarioDoctor (tabla nueva): turnos de atención de cada doctor
-- diaSemana: 1 = Lunes ... 7 = Domingo
-- ---------------------------------------------------------------------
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
    CONSTRAINT ck_HorarioDoctor_DiaSemana CHECK (diaSemana BETWEEN 1 AND 7),
    CONSTRAINT ck_HorarioDoctor_Horas CHECK (horaFin > horaInicio)
);
GO

-- ---------------------------------------------------------------------
-- Paciente
-- ---------------------------------------------------------------------
CREATE TABLE dbo.Paciente
(
    id                    INT IDENTITY(1,1) NOT NULL,
    ci                    VARCHAR(20)  NOT NULL,
    nombres               VARCHAR(100) NOT NULL,
    primerApellido        VARCHAR(100) NULL,
    segundoApellido       VARCHAR(100) NULL,
    fechaNacimiento       DATE         NULL,
    sexo                  VARCHAR(20)  NULL,
    celular               VARCHAR(20)  NULL,
    direccion             VARCHAR(200) NULL,
    estado                BIT          NOT NULL CONSTRAINT df_Paciente_Estado DEFAULT 1,
    idUsuarioRegistro     INT          NULL,
    fechaRegistro         DATETIME     NOT NULL CONSTRAINT df_Paciente_FechaRegistro DEFAULT GETDATE(),
    idUsuarioModificacion INT          NULL,
    fechaModificacion     DATETIME     NULL,

    CONSTRAINT pk_Paciente PRIMARY KEY (id),
    CONSTRAINT uq_Paciente_Ci UNIQUE (ci),
    -- Al menos un apellido (observación del ingeniero)
    CONSTRAINT ck_Paciente_Apellido
        CHECK (primerApellido IS NOT NULL OR segundoApellido IS NOT NULL),
    CONSTRAINT fk_Paciente_UsuarioRegistro
        FOREIGN KEY (idUsuarioRegistro) REFERENCES dbo.Usuario(id),
    CONSTRAINT fk_Paciente_UsuarioModificacion
        FOREIGN KEY (idUsuarioModificacion) REFERENCES dbo.Usuario(id)
);
GO

-- ---------------------------------------------------------------------
-- Servicio: lo que se cobra (productos de la venta)
-- ---------------------------------------------------------------------
CREATE TABLE dbo.Servicio
(
    id                    INT IDENTITY(1,1) NOT NULL,
    nombre                VARCHAR(100)  NOT NULL,
    descripcion           VARCHAR(250)  NULL,
    precio                DECIMAL(10,2) NOT NULL,
    estado                BIT           NOT NULL CONSTRAINT df_Servicio_Estado DEFAULT 1,
    idUsuarioRegistro     INT           NULL,
    fechaRegistro         DATETIME      NOT NULL CONSTRAINT df_Servicio_FechaRegistro DEFAULT GETDATE(),
    idUsuarioModificacion INT           NULL,
    fechaModificacion     DATETIME      NULL,

    CONSTRAINT pk_Servicio PRIMARY KEY (id),
    CONSTRAINT uq_Servicio_Nombre UNIQUE (nombre),
    CONSTRAINT ck_Servicio_Precio CHECK (precio > 0),
    CONSTRAINT fk_Servicio_UsuarioRegistro
        FOREIGN KEY (idUsuarioRegistro) REFERENCES dbo.Usuario(id),
    CONSTRAINT fk_Servicio_UsuarioModificacion
        FOREIGN KEY (idUsuarioModificacion) REFERENCES dbo.Usuario(id)
);
GO

-- ---------------------------------------------------------------------
-- Cita
-- ---------------------------------------------------------------------
CREATE TABLE dbo.Cita
(
    id                    INT IDENTITY(1,1) NOT NULL,
    idPaciente            INT         NOT NULL,
    idDoctor              INT         NOT NULL,
    fechaHora             DATETIME    NOT NULL,
    estado                VARCHAR(20) NOT NULL CONSTRAINT df_Cita_Estado DEFAULT 'Pendiente',
    idUsuarioRegistro     INT         NULL,
    fechaRegistro         DATETIME    NOT NULL CONSTRAINT df_Cita_FechaRegistro DEFAULT GETDATE(),
    idUsuarioModificacion INT         NULL,
    fechaModificacion     DATETIME    NULL,

    CONSTRAINT pk_Cita PRIMARY KEY (id),
    CONSTRAINT fk_Cita_Paciente
        FOREIGN KEY (idPaciente) REFERENCES dbo.Paciente(id),
    CONSTRAINT fk_Cita_Doctor
        FOREIGN KEY (idDoctor) REFERENCES dbo.Doctor(id),
    CONSTRAINT fk_Cita_UsuarioRegistro
        FOREIGN KEY (idUsuarioRegistro) REFERENCES dbo.Usuario(id),
    CONSTRAINT fk_Cita_UsuarioModificacion
        FOREIGN KEY (idUsuarioModificacion) REFERENCES dbo.Usuario(id),
    CONSTRAINT ck_Cita_Estado
        CHECK (estado IN ('Pendiente', 'Confirmada', 'Atendida', 'Cancelada'))
);
GO

-- ---------------------------------------------------------------------
-- HistorialClinico: atención registrada por el doctor
-- ---------------------------------------------------------------------
CREATE TABLE dbo.HistorialClinico
(
    id                    INT IDENTITY(1,1) NOT NULL,
    idPaciente            INT           NOT NULL,
    idCita                INT           NULL,
    fechaAtencion         DATETIME      NOT NULL CONSTRAINT df_HistorialClinico_FechaAtencion DEFAULT GETDATE(),
    diagnostico           VARCHAR(500)  NOT NULL,
    tratamiento           VARCHAR(500)  NOT NULL,
    observaciones         VARCHAR(1000) NULL,
    idUsuarioRegistro     INT           NULL,
    idUsuarioModificacion INT           NULL,
    fechaModificacion     DATETIME      NULL,

    CONSTRAINT pk_HistorialClinico PRIMARY KEY (id),
    CONSTRAINT fk_HistorialClinico_Paciente
        FOREIGN KEY (idPaciente) REFERENCES dbo.Paciente(id),
    CONSTRAINT fk_HistorialClinico_Cita
        FOREIGN KEY (idCita) REFERENCES dbo.Cita(id),
    CONSTRAINT fk_HistorialClinico_UsuarioRegistro
        FOREIGN KEY (idUsuarioRegistro) REFERENCES dbo.Usuario(id),
    CONSTRAINT fk_HistorialClinico_UsuarioModificacion
        FOREIGN KEY (idUsuarioModificacion) REFERENCES dbo.Usuario(id)
);
GO

-- ---------------------------------------------------------------------
-- Pago: maestro de la venta (una cita atendida se cobra una sola vez)
-- ---------------------------------------------------------------------
CREATE TABLE dbo.Pago
(
    id                    INT IDENTITY(1,1) NOT NULL,
    idCita                INT           NOT NULL,
    fechaPago             DATETIME      NOT NULL CONSTRAINT df_Pago_FechaPago DEFAULT GETDATE(),
    monto                 DECIMAL(10,2) NOT NULL,
    metodoPago            VARCHAR(30)   NOT NULL,
    concepto              VARCHAR(250)  NOT NULL,
    estado                VARCHAR(20)   NOT NULL CONSTRAINT df_Pago_Estado DEFAULT 'Pendiente',
    idUsuarioRegistro     INT           NULL,
    idUsuarioModificacion INT           NULL,
    fechaModificacion     DATETIME      NULL,

    CONSTRAINT pk_Pago PRIMARY KEY (id),
    CONSTRAINT fk_Pago_Cita
        FOREIGN KEY (idCita) REFERENCES dbo.Cita(id),
    CONSTRAINT fk_Pago_UsuarioRegistro
        FOREIGN KEY (idUsuarioRegistro) REFERENCES dbo.Usuario(id),
    CONSTRAINT fk_Pago_UsuarioModificacion
        FOREIGN KEY (idUsuarioModificacion) REFERENCES dbo.Usuario(id),
    CONSTRAINT ck_Pago_Monto  CHECK (monto > 0),
    CONSTRAINT ck_Pago_Metodo CHECK (metodoPago IN ('Efectivo', 'QR')),
    CONSTRAINT ck_Pago_Estado CHECK (estado IN ('Pendiente', 'Pagado'))
);
GO

-- ---------------------------------------------------------------------
-- DetallePago: detalle de la venta (servicios cobrados)
-- ---------------------------------------------------------------------
CREATE TABLE dbo.DetallePago
(
    id             INT IDENTITY(1,1) NOT NULL,
    idPago         INT           NOT NULL,
    idServicio     INT           NOT NULL,
    cantidad       INT           NOT NULL,
    precioUnitario DECIMAL(10,2) NOT NULL,
    subtotal       DECIMAL(10,2) NOT NULL,

    CONSTRAINT pk_DetallePago PRIMARY KEY (id),
    CONSTRAINT fk_DetallePago_Pago
        FOREIGN KEY (idPago) REFERENCES dbo.Pago(id),
    CONSTRAINT fk_DetallePago_Servicio
        FOREIGN KEY (idServicio) REFERENCES dbo.Servicio(id),
    CONSTRAINT ck_DetallePago_Cantidad CHECK (cantidad > 0),
    CONSTRAINT ck_DetallePago_Precio   CHECK (precioUnitario > 0)
);
GO

-- =====================================================================
-- PARTE 3: PROCEDIMIENTOS ALMACENADOS
-- Usan la convención nueva (id, idPaciente, primerApellido...) y
-- devuelven los resultados con los nombres que espera el escritorio.
-- =====================================================================
-- ======================= CITAS =======================

CREATE OR ALTER PROCEDURE dbo.paCitaListar
AS
BEGIN
    SET NOCOUNT ON;

    SELECT
        C.id AS IdCita, C.idPaciente AS IdPaciente, P.ci AS Ci,
        P.nombres AS NombrePaciente, P.primerApellido AS PrimerApellido, P.segundoApellido AS SegundoApellido,
        C.idDoctor AS IdDoctor, D.nombres AS NombreDoctor, D.apellidos AS ApellidosDoctor,
        E.nombre AS Especialidad,
        C.fechaHora AS FechaHora, C.estado AS Estado
    FROM dbo.Cita C
    INNER JOIN dbo.Paciente P     ON C.idPaciente = P.id
    INNER JOIN dbo.Doctor D       ON C.idDoctor = D.id
    INNER JOIN dbo.Especialidad E ON D.idEspecialidad = E.id
    ORDER BY
        CASE WHEN C.fechaHora >= GETDATE() AND C.estado = 'Pendiente'
             THEN 0 ELSE 1 END,
        CASE WHEN C.fechaHora >= GETDATE() AND C.estado = 'Pendiente'
             THEN C.fechaHora END ASC,
        C.fechaHora DESC;
END;
GO

CREATE OR ALTER PROCEDURE dbo.paCitaBuscarPorId
    @IdCita INT
AS
BEGIN
    SET NOCOUNT ON;

    SELECT
        C.id AS IdCita, C.idPaciente AS IdPaciente, P.ci AS Ci,
        P.nombres AS NombrePaciente, P.primerApellido AS PrimerApellido, P.segundoApellido AS SegundoApellido,
        C.idDoctor AS IdDoctor, D.nombres AS NombreDoctor, D.apellidos AS ApellidosDoctor,
        E.nombre AS Especialidad,
        C.fechaHora AS FechaHora, C.estado AS Estado
    FROM dbo.Cita C
    INNER JOIN dbo.Paciente P     ON C.idPaciente = P.id
    INNER JOIN dbo.Doctor D       ON C.idDoctor = D.id
    INNER JOIN dbo.Especialidad E ON D.idEspecialidad = E.id
    WHERE C.id = @IdCita;
END;
GO

CREATE OR ALTER PROCEDURE dbo.paCitaListarPorFecha
    @Fecha DATE
AS
BEGIN
    SET NOCOUNT ON;

    SELECT
        C.id AS IdCita, C.idPaciente AS IdPaciente, P.ci AS Ci,
        P.nombres AS NombrePaciente, P.primerApellido AS PrimerApellido, P.segundoApellido AS SegundoApellido,
        C.idDoctor AS IdDoctor, D.nombres AS NombreDoctor, D.apellidos AS ApellidosDoctor,
        E.nombre AS Especialidad,
        C.fechaHora AS FechaHora, C.estado AS Estado
    FROM dbo.Cita C
    INNER JOIN dbo.Paciente P     ON C.idPaciente = P.id
    INNER JOIN dbo.Doctor D       ON C.idDoctor = D.id
    INNER JOIN dbo.Especialidad E ON D.idEspecialidad = E.id
    WHERE CAST(C.fechaHora AS DATE) = @Fecha
    ORDER BY C.fechaHora ASC;
END;
GO

CREATE OR ALTER PROCEDURE dbo.paCitaHorariosOcupados
    @IdDoctor INT,
    @Fecha DATE
AS
BEGIN
    SET NOCOUNT ON;

    SELECT
        CAST(fechaHora AS TIME) AS HoraOcupada
    FROM dbo.Cita
    WHERE idDoctor = @IdDoctor
      AND CAST(fechaHora AS DATE) = @Fecha
      AND estado = 'Pendiente'
    ORDER BY fechaHora ASC;
END;
GO

CREATE OR ALTER PROCEDURE dbo.paCitaInsertar
    @IdPaciente INT,
    @IdDoctor INT,
    @FechaHora DATETIME,
    @IdUsuarioRegistro INT
AS
BEGIN
    SET NOCOUNT ON;

    BEGIN TRY
        IF NOT EXISTS (SELECT 1 FROM dbo.Paciente
                       WHERE id = @IdPaciente AND estado = 1)
        BEGIN
            RAISERROR('El paciente no existe o está inactivo.', 16, 1);
            RETURN;
        END;

        IF NOT EXISTS (SELECT 1 FROM dbo.Doctor
                       WHERE id = @IdDoctor AND estado = 1)
        BEGIN
            RAISERROR('El doctor no existe o está inactivo.', 16, 1);
            RETURN;
        END;

        IF CAST(@FechaHora AS TIME) < '08:00'
           OR CAST(@FechaHora AS TIME) >= '20:00'
           OR DATEPART(MINUTE, @FechaHora) NOT IN (0, 30)
           OR DATEPART(SECOND, @FechaHora) <> 0
        BEGIN
            RAISERROR('El horario seleccionado no es válido.', 16, 1);
            RETURN;
        END;

        IF EXISTS (SELECT 1 FROM dbo.Cita
                   WHERE idDoctor = @IdDoctor
                     AND fechaHora = @FechaHora
                     AND estado = 'Pendiente')
        BEGIN
            RAISERROR('El doctor ya tiene una cita pendiente en ese horario.', 16, 1);
            RETURN;
        END;

        INSERT INTO dbo.Cita (idPaciente, idDoctor, fechaHora, estado, idUsuarioRegistro)
        VALUES (@IdPaciente, @IdDoctor, @FechaHora, 'Pendiente', @IdUsuarioRegistro);

        SELECT SCOPE_IDENTITY() AS IdCita;
    END TRY
    BEGIN CATCH
        DECLARE @Error NVARCHAR(4000) = ERROR_MESSAGE();
        RAISERROR(@Error, 16, 1);
    END CATCH;
END;
GO

CREATE OR ALTER PROCEDURE dbo.paCitaModificar
    @IdCita INT,
    @IdDoctor INT,
    @FechaHora DATETIME,
    @IdUsuarioModificacion INT
AS
BEGIN
    SET NOCOUNT ON;

    BEGIN TRY
        IF NOT EXISTS (
            SELECT 1 FROM dbo.Cita
            WHERE id = @IdCita AND estado = 'Pendiente'
        )
        BEGIN
            RAISERROR('La cita no existe o no está pendiente.', 16, 1);
            RETURN;
        END;

        IF NOT EXISTS (
            SELECT 1 FROM dbo.Doctor
            WHERE id = @IdDoctor AND estado = 1
        )
        BEGIN
            RAISERROR('El doctor no existe o está inactivo.', 16, 1);
            RETURN;
        END;

        IF CAST(@FechaHora AS TIME) < '08:00'
           OR CAST(@FechaHora AS TIME) >= '20:00'
           OR DATEPART(MINUTE, @FechaHora) NOT IN (0, 30)
           OR DATEPART(SECOND, @FechaHora) <> 0
        BEGIN
            RAISERROR('El horario seleccionado no es válido.', 16, 1);
            RETURN;
        END;

        IF EXISTS (
            SELECT 1 FROM dbo.Cita
            WHERE idDoctor = @IdDoctor
              AND fechaHora = @FechaHora
              AND estado = 'Pendiente'
              AND id <> @IdCita
        )
        BEGIN
            RAISERROR('El doctor ya tiene otra cita en ese horario.', 16, 1);
            RETURN;
        END;

        UPDATE dbo.Cita
        SET
            idDoctor = @IdDoctor,
            fechaHora = @FechaHora,
            idUsuarioModificacion = @IdUsuarioModificacion,
            fechaModificacion = GETDATE()
        WHERE id = @IdCita;
    END TRY
    BEGIN CATCH
        DECLARE @Error NVARCHAR(4000) = ERROR_MESSAGE();
        RAISERROR(@Error, 16, 1);
    END CATCH;
END;
GO

CREATE OR ALTER PROCEDURE dbo.paCitaCancelar
    @IdCita INT,
    @IdUsuarioModificacion INT
AS
BEGIN
    SET NOCOUNT ON;

    IF NOT EXISTS (
        SELECT 1 FROM dbo.Cita
        WHERE id = @IdCita AND estado = 'Pendiente'
    )
    BEGIN
        RAISERROR('La cita no existe o no está pendiente.', 16, 1);
        RETURN;
    END;

    UPDATE dbo.Cita
    SET
        estado = 'Cancelada',
        idUsuarioModificacion = @IdUsuarioModificacion,
        fechaModificacion = GETDATE()
    WHERE id = @IdCita
      AND estado = 'Pendiente';
END;
GO

-- ======================= DOCTORES =======================

CREATE OR ALTER PROCEDURE dbo.paDoctorBuscarPorCi
    @Ci VARCHAR(20)
AS
BEGIN
    SET NOCOUNT ON;

    SELECT
        D.id AS IdDoctor,
        D.ci AS Ci,
        D.nombres AS Nombres,
        D.apellidos AS Apellidos,
        D.celular AS Celular,
        E.nombre AS Especialidad,
        D.direccion AS Direccion
    FROM dbo.Doctor D
    INNER JOIN dbo.Especialidad E ON D.idEspecialidad = E.id
    WHERE D.ci = @Ci
      AND D.estado = 1;
END;
GO

CREATE OR ALTER PROCEDURE dbo.paDoctorInsertar
    @Ci VARCHAR(20),
    @Nombres VARCHAR(100),
    @Apellidos VARCHAR(200),
    @Celular VARCHAR(20) = NULL,
    @IdEspecialidad INT,
    @Direccion VARCHAR(200) = NULL,
    @IdUsuarioRegistro INT
AS
BEGIN
    SET NOCOUNT ON;

    IF EXISTS (SELECT 1 FROM dbo.Doctor WHERE ci = @Ci)
    BEGIN
        RAISERROR('Ya existe un doctor con ese CI.', 16, 1);
        RETURN;
    END

    IF NOT EXISTS (SELECT 1 FROM dbo.Especialidad
                   WHERE id = @IdEspecialidad AND estado = 1)
    BEGIN
        RAISERROR('La especialidad no existe o está inactiva.', 16, 1);
        RETURN;
    END

    INSERT INTO dbo.Doctor
        (ci, nombres, apellidos, celular, idEspecialidad, direccion,
         estado, idUsuarioRegistro, fechaRegistro)
    VALUES
        (@Ci, @Nombres, @Apellidos, @Celular, @IdEspecialidad, @Direccion,
         1, @IdUsuarioRegistro, GETDATE());
END;
GO

CREATE OR ALTER PROCEDURE dbo.paDoctorModificar
    @IdDoctor INT,
    @Ci VARCHAR(20),
    @Nombres VARCHAR(100),
    @Apellidos VARCHAR(200),
    @Celular VARCHAR(20) = NULL,
    @IdEspecialidad INT,
    @Direccion VARCHAR(200) = NULL,
    @IdUsuarioModificacion INT
AS
BEGIN
    SET NOCOUNT ON;

    IF EXISTS (SELECT 1 FROM dbo.Doctor
               WHERE ci = @Ci AND id <> @IdDoctor)
    BEGIN
        RAISERROR('Ya existe otro doctor con ese CI.', 16, 1);
        RETURN;
    END

    IF NOT EXISTS (SELECT 1 FROM dbo.Especialidad
                   WHERE id = @IdEspecialidad AND estado = 1)
    BEGIN
        RAISERROR('La especialidad no existe o está inactiva.', 16, 1);
        RETURN;
    END

    UPDATE dbo.Doctor
    SET ci = @Ci,
        nombres = @Nombres,
        apellidos = @Apellidos,
        celular = @Celular,
        idEspecialidad = @IdEspecialidad,
        direccion = @Direccion,
        idUsuarioModificacion = @IdUsuarioModificacion,
        fechaModificacion = GETDATE()
    WHERE id = @IdDoctor
      AND estado = 1;

    IF @@ROWCOUNT = 0
    BEGIN
        RAISERROR('No se encontró un doctor activo para modificar.', 16, 1);
        RETURN;
    END
END;
GO

CREATE OR ALTER PROCEDURE dbo.paDoctorEliminar
    @IdDoctor INT,
    @IdUsuarioModificacion INT
AS
BEGIN
    SET NOCOUNT ON;

    UPDATE dbo.Doctor
    SET
        estado = 0,
        idUsuarioModificacion = @IdUsuarioModificacion,
        fechaModificacion = GETDATE()
    WHERE id = @IdDoctor
      AND estado = 1;

    IF @@ROWCOUNT = 0
    BEGIN
        RAISERROR('No se encontró un doctor activo para desactivar.', 16, 1);
        RETURN;
    END
END;
GO

-- ======================= ESPECIALIDADES =======================

CREATE OR ALTER PROCEDURE dbo.paEspecialidadListar
AS
BEGIN
    SET NOCOUNT ON;

    SELECT
        id AS IdEspecialidad,
        nombre AS Nombre,
        descripcion AS Descripcion,
        estado AS Estado,
        idUsuarioRegistro AS IdUsuarioRegistro,
        fechaRegistro AS FechaRegistro,
        idUsuarioModificacion AS IdUsuarioModificacion,
        fechaModificacion AS FechaModificacion
    FROM dbo.Especialidad
    ORDER BY id DESC;
END;
GO

CREATE OR ALTER PROCEDURE dbo.paEspecialidadInsertar
    @Nombre VARCHAR(100),
    @Descripcion VARCHAR(250) = NULL,
    @IdUsuarioRegistro INT = NULL
AS
BEGIN
    SET NOCOUNT ON;

    SET @Nombre = LTRIM(RTRIM(@Nombre));
    SET @Descripcion = NULLIF(LTRIM(RTRIM(@Descripcion)), '');

    IF @Nombre IS NULL OR @Nombre = ''
    BEGIN
        RAISERROR('El nombre de la especialidad es obligatorio.', 16, 1);
        RETURN;
    END;

    IF EXISTS (SELECT 1 FROM dbo.Especialidad WHERE nombre = @Nombre)
    BEGIN
        RAISERROR('Ya existe una especialidad con ese nombre.', 16, 1);
        RETURN;
    END;

    INSERT INTO dbo.Especialidad (nombre, descripcion, estado, idUsuarioRegistro, fechaRegistro)
    VALUES (@Nombre, @Descripcion, 1, @IdUsuarioRegistro, GETDATE());
END;
GO

CREATE OR ALTER PROCEDURE dbo.paEspecialidadModificar
    @IdEspecialidad INT,
    @Nombre VARCHAR(100),
    @Descripcion VARCHAR(250) = NULL,
    @IdUsuarioModificacion INT = NULL
AS
BEGIN
    SET NOCOUNT ON;

    SET @Nombre = LTRIM(RTRIM(@Nombre));
    SET @Descripcion = NULLIF(LTRIM(RTRIM(@Descripcion)), '');

    IF @IdEspecialidad <= 0
    BEGIN
        RAISERROR('Seleccione una especialidad válida.', 16, 1);
        RETURN;
    END;

    IF @Nombre IS NULL OR @Nombre = ''
    BEGIN
        RAISERROR('El nombre de la especialidad es obligatorio.', 16, 1);
        RETURN;
    END;

    IF NOT EXISTS (SELECT 1 FROM dbo.Especialidad WHERE id = @IdEspecialidad)
    BEGIN
        RAISERROR('La especialidad no existe.', 16, 1);
        RETURN;
    END;

    IF EXISTS (SELECT 1 FROM dbo.Especialidad
               WHERE nombre = @Nombre AND id <> @IdEspecialidad)
    BEGIN
        RAISERROR('Ya existe otra especialidad con ese nombre.', 16, 1);
        RETURN;
    END;

    UPDATE dbo.Especialidad
    SET
        nombre = @Nombre,
        descripcion = @Descripcion,
        idUsuarioModificacion = @IdUsuarioModificacion,
        fechaModificacion = GETDATE()
    WHERE id = @IdEspecialidad;
END;
GO

CREATE OR ALTER PROCEDURE dbo.paEspecialidadEliminar
    @IdEspecialidad INT,
    @IdUsuarioModificacion INT = NULL
AS
BEGIN
    SET NOCOUNT ON;

    IF @IdEspecialidad <= 0
    BEGIN
        RAISERROR('Seleccione una especialidad válida.', 16, 1);
        RETURN;
    END;

    IF NOT EXISTS (SELECT 1 FROM dbo.Especialidad
                   WHERE id = @IdEspecialidad AND estado = 1)
    BEGIN
        RAISERROR('La especialidad no existe o ya está inactiva.', 16, 1);
        RETURN;
    END;

    IF EXISTS (SELECT 1 FROM dbo.Doctor
               WHERE idEspecialidad = @IdEspecialidad AND estado = 1)
    BEGIN
        RAISERROR('No se puede desactivar: existen doctores activos con esta especialidad.', 16, 1);
        RETURN;
    END;

    UPDATE dbo.Especialidad
    SET
        estado = 0,
        idUsuarioModificacion = @IdUsuarioModificacion,
        fechaModificacion = GETDATE()
    WHERE id = @IdEspecialidad;
END;
GO

-- ======================= PACIENTES =======================

CREATE OR ALTER PROCEDURE dbo.paPacienteListar
AS
BEGIN
    SET NOCOUNT ON;

    SELECT
        id AS IdPaciente, ci AS Ci, nombres AS Nombres, primerApellido AS PrimerApellido,
        segundoApellido AS SegundoApellido, fechaNacimiento AS FechaNacimiento, sexo AS Sexo,
        celular AS Celular, direccion AS Direccion, fechaRegistro AS FechaRegistro, estado AS Estado,
        idUsuarioRegistro AS IdUsuarioRegistro, idUsuarioModificacion AS IdUsuarioModificacion,
        fechaModificacion AS FechaModificacion
    FROM dbo.Paciente
    WHERE estado = 1
    ORDER BY primerApellido, nombres;
END;
GO

CREATE OR ALTER PROCEDURE dbo.paPacienteBuscarPorCi
    @Ci VARCHAR(20)
AS
BEGIN
    SET NOCOUNT ON;

    SELECT
        id AS IdPaciente, ci AS Ci, nombres AS Nombres, primerApellido AS PrimerApellido,
        segundoApellido AS SegundoApellido, fechaNacimiento AS FechaNacimiento, sexo AS Sexo,
        celular AS Celular, direccion AS Direccion, fechaRegistro AS FechaRegistro, estado AS Estado,
        idUsuarioRegistro AS IdUsuarioRegistro, idUsuarioModificacion AS IdUsuarioModificacion,
        fechaModificacion AS FechaModificacion
    FROM dbo.Paciente
    WHERE ci = @Ci AND estado = 1;
END;
GO

CREATE OR ALTER PROCEDURE dbo.paPacienteInsertar
    @Ci VARCHAR(20),
    @Nombres VARCHAR(100),
    @PrimerApellido VARCHAR(100),
    @SegundoApellido VARCHAR(100) = NULL,
    @FechaNacimiento DATE = NULL,
    @Sexo VARCHAR(20) = NULL,
    @Celular VARCHAR(20) = NULL,
    @Direccion VARCHAR(200) = NULL,
    @IdUsuarioRegistro INT
AS
BEGIN
    SET NOCOUNT ON;

    IF EXISTS (SELECT 1 FROM dbo.Paciente WHERE ci = @Ci)
    BEGIN
        RAISERROR('Ya existe un paciente registrado con ese CI.', 16, 1);
        RETURN;
    END;

    INSERT INTO dbo.Paciente (
        ci, nombres, primerApellido, segundoApellido,
        fechaNacimiento, sexo, celular, direccion,
        idUsuarioRegistro, estado
    )
    VALUES (
        @Ci, @Nombres, @PrimerApellido, @SegundoApellido,
        @FechaNacimiento, @Sexo, @Celular, @Direccion,
        @IdUsuarioRegistro, 1
    );
END;
GO

CREATE OR ALTER PROCEDURE dbo.paPacienteModificar
    @IdPaciente INT,
    @Ci VARCHAR(20),
    @Nombres VARCHAR(100),
    @PrimerApellido VARCHAR(100),
    @SegundoApellido VARCHAR(100) = NULL,
    @FechaNacimiento DATE = NULL,
    @Sexo VARCHAR(20) = NULL,
    @Celular VARCHAR(20) = NULL,
    @Direccion VARCHAR(200) = NULL,
    @IdUsuarioModificacion INT
AS
BEGIN
    SET NOCOUNT ON;

    IF EXISTS (
        SELECT 1
        FROM dbo.Paciente
        WHERE ci = @Ci
          AND id <> @IdPaciente
          AND estado = 1
    )
    BEGIN
        RAISERROR('Ya existe otro paciente registrado con ese CI.', 16, 1);
        RETURN;
    END;

    UPDATE dbo.Paciente
    SET ci = @Ci,
        nombres = @Nombres,
        primerApellido = @PrimerApellido,
        segundoApellido = @SegundoApellido,
        fechaNacimiento = @FechaNacimiento,
        sexo = @Sexo,
        celular = @Celular,
        direccion = @Direccion,
        idUsuarioModificacion = @IdUsuarioModificacion,
        fechaModificacion = GETDATE()
    WHERE id = @IdPaciente
      AND estado = 1;
END;
GO

CREATE OR ALTER PROCEDURE dbo.paPacienteEliminar
    @IdPaciente INT,
    @IdUsuarioModificacion INT
AS
BEGIN
    SET NOCOUNT ON;

    UPDATE dbo.Paciente
    SET estado = 0,
        idUsuarioModificacion = @IdUsuarioModificacion,
        fechaModificacion = GETDATE()
    WHERE id = @IdPaciente
      AND estado = 1;
END;
GO

-- ======================= HISTORIAL CLÍNICO =======================

CREATE OR ALTER PROCEDURE dbo.paHistorialListarPorPaciente
    @IdPaciente INT
AS
BEGIN
    SET NOCOUNT ON;

    SELECT
        H.id AS IdHistorial,
        H.idPaciente AS IdPaciente,
        H.idCita AS IdCita,
        H.fechaAtencion AS FechaAtencion,
        H.diagnostico AS Diagnostico,
        H.tratamiento AS Tratamiento,
        H.observaciones AS Observaciones,
        COALESCE(
            DC.nombres + ' ' + DC.apellidos,
            DU.nombres + ' ' + DU.apellidos,
            'No registrado'
        ) AS Doctor,
        U.nombreUsuario AS RegistradoPor
    FROM dbo.HistorialClinico H
    LEFT JOIN dbo.Cita C    ON H.idCita = C.id
    LEFT JOIN dbo.Doctor DC ON C.idDoctor = DC.id
    LEFT JOIN dbo.Usuario U ON H.idUsuarioRegistro = U.id
    LEFT JOIN dbo.Doctor DU ON U.idDoctor = DU.id
    WHERE H.idPaciente = @IdPaciente
    ORDER BY H.fechaAtencion DESC;
END;
GO

CREATE OR ALTER PROCEDURE dbo.paHistorialCitasDisponibles
    @IdPaciente INT
AS
BEGIN
    SET NOCOUNT ON;

    SELECT
        C.id AS IdCita,
        C.fechaHora AS FechaHora,
        CONVERT(VARCHAR(16), C.fechaHora, 120)
            + ' - Dr(a). ' + D.nombres + ' ' + D.apellidos
            AS Descripcion
    FROM dbo.Cita C
    INNER JOIN dbo.Doctor D ON C.idDoctor = D.id
    WHERE C.idPaciente = @IdPaciente
      AND C.estado IN ('Pendiente', 'Confirmada')
      AND NOT EXISTS (
            SELECT 1
            FROM dbo.HistorialClinico H
            WHERE H.idCita = C.id
      )
    ORDER BY C.fechaHora DESC;
END;
GO

CREATE OR ALTER PROCEDURE dbo.paHistorialInsertar
    @IdPaciente INT,
    @IdCita INT = NULL,
    @Diagnostico VARCHAR(500),
    @Tratamiento VARCHAR(500),
    @Observaciones VARCHAR(1000) = NULL,
    @IdUsuarioRegistro INT
AS
BEGIN
    SET NOCOUNT ON;

    BEGIN TRY
        IF NOT EXISTS (
            SELECT 1 FROM dbo.Paciente
            WHERE id = @IdPaciente AND estado = 1
        )
        BEGIN
            RAISERROR('El paciente no existe o está inactivo.', 16, 1);
            RETURN;
        END;

        IF LTRIM(RTRIM(ISNULL(@Diagnostico, ''))) = ''
        BEGIN
            RAISERROR('Debe ingresar el diagnóstico.', 16, 1);
            RETURN;
        END;

        IF LTRIM(RTRIM(ISNULL(@Tratamiento, ''))) = ''
        BEGIN
            RAISERROR('Debe ingresar el tratamiento.', 16, 1);
            RETURN;
        END;

        IF @IdCita IS NOT NULL
        BEGIN
            -- La cita debe ser del mismo paciente y no estar cancelada ni atendida
            IF NOT EXISTS (
                SELECT 1 FROM dbo.Cita
                WHERE id = @IdCita
                  AND idPaciente = @IdPaciente
                  AND estado IN ('Pendiente', 'Confirmada')
            )
            BEGIN
                RAISERROR('La cita no pertenece al paciente o ya no está disponible.', 16, 1);
                RETURN;
            END;

            -- Una cita solo puede tener un registro de historial
            IF EXISTS (SELECT 1 FROM dbo.HistorialClinico WHERE idCita = @IdCita)
            BEGIN
                RAISERROR('Esta cita ya tiene una atención registrada.', 16, 1);
                RETURN;
            END;
        END;

        BEGIN TRANSACTION;

        INSERT INTO dbo.HistorialClinico (
            idPaciente, idCita, fechaAtencion,
            diagnostico, tratamiento, observaciones,
            idUsuarioRegistro
        )
        VALUES (
            @IdPaciente, @IdCita, GETDATE(),
            LTRIM(RTRIM(@Diagnostico)),
            LTRIM(RTRIM(@Tratamiento)),
            NULLIF(LTRIM(RTRIM(@Observaciones)), ''),
            @IdUsuarioRegistro
        );

        DECLARE @IdHistorial INT = SCOPE_IDENTITY();

        -- Marcar la cita como atendida
        IF @IdCita IS NOT NULL
        BEGIN
            UPDATE dbo.Cita
            SET estado = 'Atendida',
                idUsuarioModificacion = @IdUsuarioRegistro,
                fechaModificacion = GETDATE()
            WHERE id = @IdCita;
        END;

        COMMIT TRANSACTION;

        SELECT CAST(@IdHistorial AS DECIMAL(18,0)) AS IdHistorial;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0
            ROLLBACK TRANSACTION;

        DECLARE @Error NVARCHAR(4000) = ERROR_MESSAGE();
        RAISERROR(@Error, 16, 1);
    END CATCH;
END;
GO

CREATE OR ALTER PROCEDURE dbo.paHistorialModificar
    @IdHistorial INT,
    @Diagnostico VARCHAR(500),
    @Tratamiento VARCHAR(500),
    @Observaciones VARCHAR(1000) = NULL,
    @IdUsuarioModificacion INT
AS
BEGIN
    SET NOCOUNT ON;

    BEGIN TRY
        IF NOT EXISTS (SELECT 1 FROM dbo.HistorialClinico WHERE id = @IdHistorial)
        BEGIN
            RAISERROR('El registro de historial no existe.', 16, 1);
            RETURN;
        END;

        IF LTRIM(RTRIM(ISNULL(@Diagnostico, ''))) = ''
        BEGIN
            RAISERROR('Debe ingresar el diagnóstico.', 16, 1);
            RETURN;
        END;

        IF LTRIM(RTRIM(ISNULL(@Tratamiento, ''))) = ''
        BEGIN
            RAISERROR('Debe ingresar el tratamiento.', 16, 1);
            RETURN;
        END;

        UPDATE dbo.HistorialClinico
        SET diagnostico = LTRIM(RTRIM(@Diagnostico)),
            tratamiento = LTRIM(RTRIM(@Tratamiento)),
            observaciones = NULLIF(LTRIM(RTRIM(@Observaciones)), ''),
            idUsuarioModificacion = @IdUsuarioModificacion,
            fechaModificacion = GETDATE()
        WHERE id = @IdHistorial;
    END TRY
    BEGIN CATCH
        DECLARE @Error NVARCHAR(4000) = ERROR_MESSAGE();
        RAISERROR(@Error, 16, 1);
    END CATCH;
END;
GO

-- ======================= COBRO (VENTA) =======================

CREATE OR ALTER PROCEDURE dbo.paServicioListar
AS
BEGIN
    SET NOCOUNT ON;

    SELECT id AS IdServicio, nombre AS Nombre, descripcion AS Descripcion, precio AS Precio
    FROM dbo.Servicio
    WHERE estado = 1
    ORDER BY nombre;
END;
GO

CREATE OR ALTER PROCEDURE dbo.paPagoCitasPorCobrar
    @IdPaciente INT
AS
BEGIN
    SET NOCOUNT ON;

    SELECT
        C.id AS IdCita,
        C.fechaHora AS FechaHora,
        CONVERT(VARCHAR(16), C.fechaHora, 120)
            + ' - Dr(a). ' + D.nombres + ' ' + D.apellidos AS Descripcion
    FROM dbo.Cita C
    INNER JOIN dbo.Doctor D ON C.idDoctor = D.id
    WHERE C.idPaciente = @IdPaciente
      AND C.estado = 'Atendida'
      AND NOT EXISTS (
            SELECT 1 FROM dbo.Pago P
            WHERE P.idCita = C.id AND P.estado = 'Pagado'
      )
    ORDER BY C.fechaHora DESC;
END;
GO

CREATE OR ALTER PROCEDURE dbo.paPagoListar
AS
BEGIN
    SET NOCOUNT ON;

    SELECT
        P.id AS IdPago,
        P.fechaPago AS FechaPago,
        Pa.ci AS Ci,
        Pa.nombres + ' ' + ISNULL(Pa.primerApellido, '') AS Paciente,
        C.fechaHora AS FechaCita,
        P.concepto AS Concepto,
        P.metodoPago AS MetodoPago,
        P.monto AS Monto,
        P.estado AS Estado
    FROM dbo.Pago P
    INNER JOIN dbo.Cita C      ON P.idCita = C.id
    INNER JOIN dbo.Paciente Pa ON C.idPaciente = Pa.id
    ORDER BY P.fechaPago DESC;
END;
GO

CREATE OR ALTER PROCEDURE dbo.paDetallePagoListar
    @IdPago INT
AS
BEGIN
    SET NOCOUNT ON;

    SELECT
        DP.id AS IdDetallePago,
        S.nombre AS Servicio,
        DP.cantidad AS Cantidad,
        DP.precioUnitario AS PrecioUnitario,
        DP.subtotal AS Subtotal
    FROM dbo.DetallePago DP
    INNER JOIN dbo.Servicio S ON DP.idServicio = S.id
    WHERE DP.idPago = @IdPago;
END;
GO

-- ======================= HORARIO DEL DOCTOR =======================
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
-- PARTE 4: DATOS PRELIMINARES
-- Las fechas de las citas se calculan desde el día en que se ejecuta
-- el script: siempre habrá citas pasadas (atendidas, algunas pagadas y
-- otras listas para cobrar) y citas futuras (pendientes).
-- =====================================================================
SET NOCOUNT ON;

-- ---------------------------------------------------------------------
-- 4.1 Usuario administrador          contraseña: admin123
-- ---------------------------------------------------------------------
INSERT INTO dbo.Usuario (nombreUsuario, claveHash, rol, idDoctor)
VALUES ('administrador', 'N/6X/4V2eOxib/LGx9coBA==:iK5/AKCi1+kKE7bsksasXoRUDeHCCVTRZ7eIjqLb96U=', 'Administrador', NULL);
-- id = 1

-- ---------------------------------------------------------------------
-- 4.2 Especialidades
-- ---------------------------------------------------------------------
INSERT INTO dbo.Especialidad (nombre, descripcion, idUsuarioRegistro) VALUES
('Odontología general', 'Diagnóstico, limpieza y tratamientos básicos',      1),  -- 1
('Ortodoncia',          'Corrección de la posición de dientes y maxilares',  1),  -- 2
('Endodoncia',          'Tratamiento de conductos y pulpa dental',           1),  -- 3
('Periodoncia',         'Tratamiento de encías y tejidos de soporte',        1),  -- 4
('Odontopediatría',     'Atención dental de niños',                          1),  -- 5
('Cirugía bucal',       'Extracciones complejas y cirugías de la boca',      1),  -- 6
('Prótesis dental',     'Coronas, puentes y dentaduras',                     1),  -- 7
('Estética dental',     'Blanqueamiento y carillas',                         1);  -- 8

-- ---------------------------------------------------------------------
-- 4.3 Doctores
-- ---------------------------------------------------------------------
INSERT INTO dbo.Doctor (ci, nombres, apellidos, celular, idEspecialidad, direccion, idUsuarioRegistro) VALUES
('5123456', 'Carlos Andrés',  'Mendoza Rojas',     '71234567', 1, 'Calle Junín #45, Sucre',          1),  -- 1
('6234567', 'Lucía',          'Fernández Vargas',  '72345678', 2, 'Av. Las Américas #120, Sucre',    1),  -- 2
('7345678', 'Jorge Luis',     'Salazar Quispe',    '73456789', 3, 'Calle San Alberto #88, Sucre',    1),  -- 3
('8456789', 'Ana María',      'Gutiérrez Flores',  '74567890', 5, 'Av. Hernando Siles #300, Sucre',  1);  -- 4

-- ---------------------------------------------------------------------
-- 4.4 Usuario doctor (vinculado al Dr. Mendoza)   contraseña: doctor123
-- ---------------------------------------------------------------------
INSERT INTO dbo.Usuario (nombreUsuario, claveHash, rol, idDoctor)
VALUES ('drmendoza', '/TUrfLZk5zKiQris2Htasw==:c5xpt92qMM5l9bYSUH/GOHJmKTPguj2nPXtnTk74BlE=', 'Doctor', 1);
-- id = 2

-- ---------------------------------------------------------------------
-- 4.5 Horario de atención de los doctores (tabla HorarioDoctor)
-- ---------------------------------------------------------------------
-- Dr. Mendoza y Dr. Salazar: Lunes a Viernes 08:00-12:00 y 14:00-18:00, Sábado 08:00-12:00
INSERT INTO dbo.HorarioDoctor (idDoctor, diaSemana, horaInicio, horaFin, idUsuarioRegistro)
SELECT D.id, T.dia, T.inicio, T.fin, 1
FROM (VALUES (1), (3)) AS D(id)
CROSS JOIN (VALUES
    (1, '08:00', '12:00'), (1, '14:00', '18:00'),
    (2, '08:00', '12:00'), (2, '14:00', '18:00'),
    (3, '08:00', '12:00'), (3, '14:00', '18:00'),
    (4, '08:00', '12:00'), (4, '14:00', '18:00'),
    (5, '08:00', '12:00'), (5, '14:00', '18:00'),
    (6, '08:00', '12:00')
) AS T(dia, inicio, fin);

-- Dra. Fernández (Ortodoncia): Martes y Jueves 08:00-12:00 y 15:00-19:00, Sábado 09:00-13:00
INSERT INTO dbo.HorarioDoctor (idDoctor, diaSemana, horaInicio, horaFin, idUsuarioRegistro) VALUES
(2, 2, '08:00', '12:00', 1), (2, 2, '15:00', '19:00', 1),
(2, 4, '08:00', '12:00', 1), (2, 4, '15:00', '19:00', 1),
(2, 6, '09:00', '13:00', 1);

-- Dra. Gutiérrez (Odontopediatría): Lunes, Miércoles y Viernes 14:00-19:00
INSERT INTO dbo.HorarioDoctor (idDoctor, diaSemana, horaInicio, horaFin, idUsuarioRegistro) VALUES
(4, 1, '14:00', '19:00', 1),
(4, 3, '14:00', '19:00', 1),
(4, 5, '14:00', '19:00', 1);

-- ---------------------------------------------------------------------
-- 4.6 Pacientes
-- ---------------------------------------------------------------------
INSERT INTO dbo.Paciente (ci, nombres, primerApellido, segundoApellido, fechaNacimiento, sexo, celular, direccion, idUsuarioRegistro) VALUES
('10234567', 'Juan Carlos',    'Pérez',   'Mamani',    '1990-05-14', 'Masculino', '76543210', 'Barrio Petrolero, Calle 3 #12',     1),  -- 1
('10345678', 'María Elena',    'Quispe',  'Choque',    '1985-11-02', 'Femenino',  '77654321', 'Av. Jaime Mendoza #540',            1),  -- 2
('10456789', 'Luis Fernando',  'Rojas',   'Vargas',    '2001-03-21', 'Masculino', '78765432', 'Calle Bolívar #210',                1),  -- 3
('10567890', 'Ana Sofía',      'Torrez',  'Gutiérrez', '2015-08-09', 'Femenino',  '79876543', 'Zona San Matías, Calle 5 #33',      1),  -- 4 (niña)
('10678901', 'Roberto',        NULL,      'Condori',   '1972-01-30', 'Masculino', '60123456', 'Av. del Maestro #77',               1),  -- 5 (un solo apellido)
('10789012', 'Gabriela',       'Flores',  'Romero',    '1995-07-18', 'Femenino',  '61234567', 'Calle Loa #150',                    1),  -- 6
('10890123', 'Diego Alejandro','Mendoza', 'Cruz',      '1978-12-05', 'Masculino', '62345678', 'Barrio Japón, Calle Kioto #9',      1),  -- 7
('10901234', 'Valeria',        'Choque',  'Aguilar',   '2010-04-27', 'Femenino',  '63456789', 'Av. Germán Mendoza #400',           1);  -- 8

-- ---------------------------------------------------------------------
-- 4.7 Servicios (lo que se cobra en la venta)
-- ---------------------------------------------------------------------
INSERT INTO dbo.Servicio (nombre, descripcion, precio, idUsuarioRegistro) VALUES
('Consulta y revisión', 'Evaluación general de la salud bucal',    50.00, 1),  -- 1
('Limpieza dental',     'Profilaxis y eliminación de sarro',      150.00, 1),  -- 2
('Curación con resina', 'Restauración de pieza con caries',       200.00, 1),  -- 3
('Extracción simple',   'Extracción de pieza dental',             150.00, 1),  -- 4
('Endodoncia',          'Tratamiento de conducto',                600.00, 1),  -- 5
('Blanqueamiento',      'Blanqueamiento dental en consultorio',   800.00, 1),  -- 6
('Radiografía dental',  'Radiografía periapical',                  80.00, 1),  -- 7
('Aplicación de flúor', 'Prevención de caries en niños',           60.00, 1);  -- 8

-- ---------------------------------------------------------------------
-- 4.8 Fechas para las citas (días hábiles, Lunes a Viernes)
-- ---------------------------------------------------------------------
DECLARE @hoy DATE = CAST(GETDATE() AS DATE);
DECLARE @d DATE;

-- 6 días hábiles anteriores a hoy (n = 1 es el más reciente)
DECLARE @pasados TABLE (n INT IDENTITY(1,1), fecha DATE);
SET @d = DATEADD(DAY, -1, @hoy);
WHILE (SELECT COUNT(*) FROM @pasados) < 6
BEGIN
    IF ((DATEPART(WEEKDAY, @d) + @@DATEFIRST - 2) % 7) + 1 <= 5
        INSERT INTO @pasados (fecha) VALUES (@d);
    SET @d = DATEADD(DAY, -1, @d);
END;

-- 3 días hábiles posteriores a hoy (n = 1 es el más cercano)
DECLARE @futuros TABLE (n INT IDENTITY(1,1), fecha DATE);
SET @d = DATEADD(DAY, 1, @hoy);
WHILE (SELECT COUNT(*) FROM @futuros) < 3
BEGIN
    IF ((DATEPART(WEEKDAY, @d) + @@DATEFIRST - 2) % 7) + 1 <= 5
        INSERT INTO @futuros (fecha) VALUES (@d);
    SET @d = DATEADD(DAY, 1, @d);
END;

DECLARE @p1 DATETIME = (SELECT fecha FROM @pasados WHERE n = 1),
        @p2 DATETIME = (SELECT fecha FROM @pasados WHERE n = 2),
        @p3 DATETIME = (SELECT fecha FROM @pasados WHERE n = 3),
        @p4 DATETIME = (SELECT fecha FROM @pasados WHERE n = 4),
        @p5 DATETIME = (SELECT fecha FROM @pasados WHERE n = 5),
        @p6 DATETIME = (SELECT fecha FROM @pasados WHERE n = 6),
        @f1 DATETIME = (SELECT fecha FROM @futuros WHERE n = 1),
        @f2 DATETIME = (SELECT fecha FROM @futuros WHERE n = 2),
        @f3 DATETIME = (SELECT fecha FROM @futuros WHERE n = 3);

-- ---------------------------------------------------------------------
-- 4.9 Citas (todas dentro del horario del doctor)
-- ---------------------------------------------------------------------
INSERT INTO dbo.Cita (idPaciente, idDoctor, fechaHora, estado, idUsuarioRegistro) VALUES
-- Pasadas y atendidas
(1, 1, DATEADD(MINUTE,  9*60,      @p6), 'Atendida',   1),  -- 1  pagada
(2, 3, DATEADD(MINUTE, 10*60,      @p5), 'Atendida',   1),  -- 2  pagada
(3, 1, DATEADD(MINUTE, 11*60,      @p4), 'Atendida',   1),  -- 3  pagada
(6, 1, DATEADD(MINUTE,  9*60,      @p3), 'Cancelada',  1),  -- 4  cancelada
(4, 1, DATEADD(MINUTE,  9*60 + 30, @p2), 'Atendida',   1),  -- 5  POR COBRAR
(5, 3, DATEADD(MINUTE, 10*60 + 30, @p1), 'Atendida',   1),  -- 6  POR COBRAR
(1, 1, DATEADD(MINUTE, 15*60,      @p1), 'Atendida',   1),  -- 7  POR COBRAR
-- Futuras
(7, 1, DATEADD(MINUTE,  9*60,      @f1), 'Pendiente',  1),  -- 8
(8, 3, DATEADD(MINUTE, 10*60,      @f1), 'Confirmada', 1),  -- 9
(2, 1, DATEADD(MINUTE, 14*60 + 30, @f2), 'Pendiente',  1),  -- 10
(3, 3, DATEADD(MINUTE, 11*60,      @f3), 'Pendiente',  1);  -- 11

-- ---------------------------------------------------------------------
-- 4.10 Historial clínico de las citas atendidas
-- ---------------------------------------------------------------------
INSERT INTO dbo.HistorialClinico (idPaciente, idCita, fechaAtencion, diagnostico, tratamiento, observaciones, idUsuarioRegistro)
SELECT C.idPaciente, C.id, DATEADD(MINUTE, 30, C.fechaHora), H.diagnostico, H.tratamiento, H.observaciones, 2
FROM dbo.Cita C
INNER JOIN (VALUES
    (1, 'Acumulación de sarro y gingivitis leve',      'Revisión general y limpieza dental',              'Control en 6 meses'),
    (2, 'Pulpitis irreversible en pieza 36',            'Tratamiento de conducto (endodoncia)',            'Colocar corona en la siguiente cita'),
    (3, 'Caries en piezas 14 y 15',                     'Curación con resina en ambas piezas',             NULL),
    (5, 'Caries inicial en molares de leche',           'Aplicación de flúor y radiografía de control',    'Paciente pediátrica, acudió con su madre'),
    (6, 'Absceso en pieza 46',                          'Drenaje y extracción simple',                     'Receta de antibiótico por 7 días'),
    (7, 'Sensibilidad dental en sector anterior',       'Consulta y radiografía',                          'Evaluar blanqueamiento más adelante')
) AS H(idCita, diagnostico, tratamiento, observaciones) ON H.idCita = C.id;

-- ---------------------------------------------------------------------
-- 4.11 Pagos de 3 citas (las citas 5, 6 y 7 quedan POR COBRAR para la demo)
-- ---------------------------------------------------------------------
INSERT INTO dbo.Pago (idCita, fechaPago, monto, metodoPago, concepto, estado, idUsuarioRegistro)
SELECT C.id, DATEADD(MINUTE, 60, C.fechaHora), P.monto, P.metodo, P.concepto, 'Pagado', 1
FROM dbo.Cita C
INNER JOIN (VALUES
    (1, 200.00, 'Efectivo', 'Consulta y revisión, Limpieza dental'),
    (2, 600.00, 'QR',       'Endodoncia'),
    (3, 400.00, 'Efectivo', 'Curación con resina x2')
) AS P(idCita, monto, metodo, concepto) ON P.idCita = C.id;
-- Pagos: id 1 (cita 1), id 2 (cita 2), id 3 (cita 3)

INSERT INTO dbo.DetallePago (idPago, idServicio, cantidad, precioUnitario, subtotal) VALUES
(1, 1, 1,  50.00,  50.00),
(1, 2, 1, 150.00, 150.00),
(2, 5, 1, 600.00, 600.00),
(3, 3, 2, 200.00, 400.00);
GO

-- =====================================================================
-- PARTE 5: COMPROBACIÓN
-- =====================================================================
SELECT 'Usuario'          AS Tabla, COUNT(*) AS Registros FROM dbo.Usuario
UNION ALL SELECT 'Especialidad',     COUNT(*) FROM dbo.Especialidad
UNION ALL SELECT 'Doctor',           COUNT(*) FROM dbo.Doctor
UNION ALL SELECT 'HorarioDoctor',    COUNT(*) FROM dbo.HorarioDoctor
UNION ALL SELECT 'Paciente',         COUNT(*) FROM dbo.Paciente
UNION ALL SELECT 'Servicio',         COUNT(*) FROM dbo.Servicio
UNION ALL SELECT 'Cita',             COUNT(*) FROM dbo.Cita
UNION ALL SELECT 'HistorialClinico', COUNT(*) FROM dbo.HistorialClinico
UNION ALL SELECT 'Pago',             COUNT(*) FROM dbo.Pago
UNION ALL SELECT 'DetallePago',      COUNT(*) FROM dbo.DetallePago;

-- Citas atendidas que todavía se pueden cobrar (para la demo de la venta)
SELECT C.id AS IdCita, P.ci AS CiPaciente,
       P.nombres + ' ' + ISNULL(P.primerApellido, '') + ' ' + ISNULL(P.segundoApellido, '') AS Paciente,
       C.fechaHora AS FechaHora
FROM dbo.Cita C
INNER JOIN dbo.Paciente P ON C.idPaciente = P.id
WHERE C.estado = 'Atendida'
  AND NOT EXISTS (SELECT 1 FROM dbo.Pago G WHERE G.idCita = C.id AND G.estado = 'Pagado');
GO
