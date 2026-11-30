using System;
using System.Linq;
using CadCarsal;
using System.Collections.Generic;
using System.Data.SqlClient;

namespace ClnCarsal
{
    // Un turno de atención del doctor (resultado de paHorarioDoctorListar)
    public class TurnoDoctor
    {
        public byte DiaSemana { get; set; }
        public string HoraInicio { get; set; }
        public string HoraFin { get; set; }
    }

    public class CitaCln
    {
        // Listar todas las citas ordenadas por proximidad
        public static object Listar()
        {
            using (var contexto = new LabConsultorioDental_CarsalEntities())
            {
                return contexto.paCitaListar().ToList();
            }
        }

        // Buscar una cita por su identificador
        public static object BuscarPorId(int idCita)
        {
            using (var contexto = new LabConsultorioDental_CarsalEntities())
            {
                return contexto.paCitaBuscarPorId(idCita).ToList();
            }
        }

        // Registrar una nueva cita
        public static decimal? Insertar(
            int idPaciente,
            int idDoctor,
            DateTime fechaHora,
            int idUsuarioRegistro)
        {
            // Regla de negocio: la cita debe estar dentro del horario del doctor
            if (!DoctorAtiende(idDoctor, fechaHora))
                throw new Exception("El doctor no atiende ese día a esa hora.");

            using (var contexto = new LabConsultorioDental_CarsalEntities())
            {
                return contexto.paCitaInsertar(
                    idPaciente,
                    idDoctor,
                    fechaHora,
                    idUsuarioRegistro
                ).FirstOrDefault();
            }
        }

        // Modificar una cita pendiente
        public static void Modificar(
            int idCita,
            int idDoctor,
            DateTime fechaHora,
            int idUsuarioModificacion)
        {
            // Regla de negocio: la cita debe estar dentro del horario del doctor
            if (!DoctorAtiende(idDoctor, fechaHora))
                throw new Exception("El doctor no atiende ese día a esa hora.");

            using (var contexto = new LabConsultorioDental_CarsalEntities())
            {
                contexto.paCitaModificar(
                    idCita,
                    idDoctor,
                    fechaHora,
                    idUsuarioModificacion
                );
            }
        }

        // Cancelar lógicamente una cita
        public static void Cancelar(
            int idCita,
            int idUsuarioModificacion)
        {
            using (var contexto = new LabConsultorioDental_CarsalEntities())
            {
                contexto.paCitaCancelar(
                    idCita,
                    idUsuarioModificacion
                );
            }
        }

        // Consultar horarios ocupados de un doctor
        public static object HorariosOcupados(
            int idDoctor,
            DateTime fecha)
        {
            using (var contexto = new LabConsultorioDental_CarsalEntities())
            {
                return contexto.paCitaHorariosOcupados(
                    idDoctor,
                    fecha
                ).ToList();
            }
        }

        // Listar citas de una fecha específica
        public static object ListarPorFecha(DateTime fecha)
        {
            using (var contexto = new LabConsultorioDental_CarsalEntities())
            {
                return contexto.paCitaListarPorFecha(fecha).ToList();
            }
        }

        // Turnos del doctor para el día de esa fecha (tabla HorarioDoctor)
        public static List<TurnoDoctor> TurnosDelDia(int idDoctor, DateTime fecha)
        {
            byte dia = (byte)(((int)fecha.DayOfWeek + 6) % 7 + 1); // Lunes = 1 ... Domingo = 7

            using (var contexto = new LabConsultorioDental_CarsalEntities())
            {
                return contexto.Database
                    .SqlQuery<TurnoDoctor>(
                        "EXEC dbo.paHorarioDoctorListar @IdDoctor",
                        new SqlParameter("@IdDoctor", idDoctor))
                    .ToList()
                    .Where(t => t.DiaSemana == dia)
                    .ToList();
            }
        }

        // ¿El doctor atiende ese día a esa hora?
        public static bool DoctorAtiende(int idDoctor, DateTime fechaHora)
        {
            TimeSpan hora = fechaHora.TimeOfDay;

            return TurnosDelDia(idDoctor, fechaHora).Any(t =>
                hora >= TimeSpan.Parse(t.HoraInicio) &&
                hora < TimeSpan.Parse(t.HoraFin));
        }
    }
}