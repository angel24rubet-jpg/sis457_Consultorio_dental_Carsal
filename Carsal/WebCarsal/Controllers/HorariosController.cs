using System.Globalization;
using System.Security.Claims;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using Microsoft.AspNetCore.Mvc.Rendering;
using Microsoft.EntityFrameworkCore;
using WebCarsal.Models;

namespace WebCarsal.Controllers
{
    // GESTIÓN DE LA TABLA HorarioDoctor
    // Registrar, editar y eliminar (lógicamente) los turnos de cada doctor
    [Authorize]
    public class HorariosController : Controller
    {
        private readonly CarsalContext _context;

        // Rango en el que puede atender el consultorio
        private static readonly TimeOnly HoraApertura = new(7, 0);
        private static readonly TimeOnly HoraCierre = new(20, 0);

        public static readonly string[] NombresDias =
            { "", "Lunes", "Martes", "Miércoles", "Jueves", "Viernes", "Sábado", "Domingo" };

        public HorariosController(CarsalContext context)
        {
            _context = context;
        }

        // LISTA DE TURNOS DE UN DOCTOR + FORMULARIO PARA AGREGAR
        public async Task<IActionResult> Index(int? idDoctor)
        {
            var doctores = await _context.Doctor
                .Include(d => d.IdEspecialidadNavigation)
                .Where(d => d.Estado)
                .OrderBy(d => d.Apellidos)
                .ThenBy(d => d.Nombres)
                .ToListAsync();

            // Si no eligió doctor, se muestra el primero
            if (!idDoctor.HasValue && doctores.Any())
                idDoctor = doctores.First().Id;

            ViewBag.Doctores = new SelectList(
                doctores.Select(d => new
                {
                    d.Id,
                    Nombre = d.Nombres + " " + d.Apellidos + " - " + d.IdEspecialidadNavigation.Nombre
                }),
                "Id", "Nombre", idDoctor);

            ViewBag.Doctor = doctores.FirstOrDefault(d => d.Id == idDoctor);

            ViewBag.Turnos = await _context.HorarioDoctor
                .Where(h => h.IdDoctor == idDoctor && h.Estado)
                .OrderBy(h => h.DiaSemana)
                .ThenBy(h => h.HoraInicio)
                .ToListAsync();

            return View(new HorarioFormViewModel
            {
                IdDoctor = idDoctor ?? 0,
                DiaSemana = 1,
                HoraInicio = "08:00",
                HoraFin = "12:00"
            });
        }

        // REGISTRAR TURNO
        [HttpPost]
        [ValidateAntiForgeryToken]
        public async Task<IActionResult> Create(HorarioFormViewModel modelo)
        {
            string? error = await Validar(modelo);

            if (error != null)
            {
                TempData["Error"] = error;
                return RedirectToAction(nameof(Index), new { idDoctor = modelo.IdDoctor });
            }

            _context.HorarioDoctor.Add(new HorarioDoctor
            {
                IdDoctor = modelo.IdDoctor,
                DiaSemana = modelo.DiaSemana,
                HoraInicio = Hora(modelo.HoraInicio),
                HoraFin = Hora(modelo.HoraFin),
                Estado = true,
                IdUsuarioRegistro = UsuarioActual(),
                FechaRegistro = DateTime.Now
            });

            await _context.SaveChangesAsync();

            TempData["Mensaje"] = $"Turno del {NombresDias[modelo.DiaSemana]} " +
                                  $"{modelo.HoraInicio} - {modelo.HoraFin} registrado.";

            return RedirectToAction(nameof(Index), new { idDoctor = modelo.IdDoctor });
        }

        // FORMULARIO DE EDICIÓN
        [HttpGet]
        public async Task<IActionResult> Edit(int id)
        {
            var turno = await _context.HorarioDoctor
                .Include(h => h.IdDoctorNavigation)
                .FirstOrDefaultAsync(h => h.Id == id && h.Estado);

            if (turno == null)
                return NotFound();

            ViewBag.NombreDoctor = turno.IdDoctorNavigation.Nombres + " " +
                                   turno.IdDoctorNavigation.Apellidos;

            return View(new HorarioFormViewModel
            {
                Id = turno.Id,
                IdDoctor = turno.IdDoctor,
                DiaSemana = turno.DiaSemana,
                HoraInicio = turno.HoraInicio.ToString("HH:mm"),
                HoraFin = turno.HoraFin.ToString("HH:mm")
            });
        }

        // GUARDAR EDICIÓN
        [HttpPost]
        [ValidateAntiForgeryToken]
        public async Task<IActionResult> Edit(int id, HorarioFormViewModel modelo)
        {
            if (id != modelo.Id)
                return NotFound();

            var turno = await _context.HorarioDoctor
                .Include(h => h.IdDoctorNavigation)
                .FirstOrDefaultAsync(h => h.Id == id && h.Estado);

            if (turno == null)
                return NotFound();

            modelo.IdDoctor = turno.IdDoctor; // el doctor no se cambia

            string? error = await Validar(modelo);

            // No dejar citas pendientes fuera del nuevo horario
            if (error == null)
            {
                int citas = await CitasFueraDelTurno(turno, Hora(modelo.HoraInicio), Hora(modelo.HoraFin), modelo.DiaSemana);

                if (citas > 0)
                    error = $"No se puede cambiar: hay {citas} cita(s) pendiente(s) que quedarían fuera del nuevo horario.";
            }

            if (error != null)
            {
                ModelState.AddModelError("", error);
                ViewBag.NombreDoctor = turno.IdDoctorNavigation.Nombres + " " +
                                       turno.IdDoctorNavigation.Apellidos;
                return View(modelo);
            }

            turno.DiaSemana = modelo.DiaSemana;
            turno.HoraInicio = Hora(modelo.HoraInicio);
            turno.HoraFin = Hora(modelo.HoraFin);
            turno.IdUsuarioModificacion = UsuarioActual();
            turno.FechaModificacion = DateTime.Now;

            await _context.SaveChangesAsync();

            TempData["Mensaje"] = "Turno actualizado correctamente.";
            return RedirectToAction(nameof(Index), new { idDoctor = turno.IdDoctor });
        }

        // ELIMINACIÓN LÓGICA (estado = 0)
        [HttpPost]
        [ValidateAntiForgeryToken]
        public async Task<IActionResult> Eliminar(int id)
        {
            var turno = await _context.HorarioDoctor
                .FirstOrDefaultAsync(h => h.Id == id && h.Estado);

            if (turno == null)
                return NotFound();

            // Si el doctor tiene citas pendientes en ese turno, no se puede quitar
            int citas = await CitasFueraDelTurno(turno, null, null, null);

            if (citas > 0)
            {
                TempData["Error"] = $"No se puede eliminar: el doctor tiene {citas} cita(s) " +
                                    $"pendiente(s) en ese turno. Reprograme o cancele las citas primero.";
                return RedirectToAction(nameof(Index), new { idDoctor = turno.IdDoctor });
            }

            turno.Estado = false;
            turno.IdUsuarioModificacion = UsuarioActual();
            turno.FechaModificacion = DateTime.Now;

            await _context.SaveChangesAsync();

            TempData["Mensaje"] = $"Turno del {NombresDias[turno.DiaSemana]} eliminado.";
            return RedirectToAction(nameof(Index), new { idDoctor = turno.IdDoctor });
        }

        // ================= MÉTODOS DE APOYO =================

        // Reglas de negocio de un turno. Devuelve el error o null si todo está bien.
        private async Task<string?> Validar(HorarioFormViewModel modelo)
        {
            if (!ModelState.IsValid)
                return ModelState.Values
                    .SelectMany(v => v.Errors)
                    .Select(e => e.ErrorMessage)
                    .FirstOrDefault() ?? "Revise los datos del turno.";

            bool doctorActivo = await _context.Doctor
                .AnyAsync(d => d.Id == modelo.IdDoctor && d.Estado);

            if (!doctorActivo)
                return "El doctor no existe o está inactivo.";

            var inicio = Hora(modelo.HoraInicio);
            var fin = Hora(modelo.HoraFin);

            if (fin <= inicio)
                return "La hora de fin debe ser mayor a la hora de inicio.";

            if (inicio < HoraApertura || fin > HoraCierre)
                return "El turno debe estar entre las 07:00 y las 20:00.";

            if ((fin - inicio).TotalMinutes < 60)
                return "El turno debe durar al menos 1 hora.";

            // Dos turnos se cruzan si uno empieza antes de que el otro termine
            bool seCruza = await _context.HorarioDoctor.AnyAsync(h =>
                h.Id != modelo.Id &&
                h.IdDoctor == modelo.IdDoctor &&
                h.DiaSemana == modelo.DiaSemana &&
                h.Estado &&
                inicio < h.HoraFin &&
                fin > h.HoraInicio);

            if (seCruza)
                return $"El turno se cruza con otro horario del doctor el {NombresDias[modelo.DiaSemana]}.";

            return null;
        }

        // Cuenta las citas futuras (Pendiente o Confirmada) que están dentro del turno
        // actual y que quedarían fuera si el turno cambia (o se elimina: nuevos = null)
        private async Task<int> CitasFueraDelTurno(
            HorarioDoctor turno, TimeOnly? nuevoInicio, TimeOnly? nuevoFin, byte? nuevoDia)
        {
            var citas = await _context.Cita
                .Where(c => c.IdDoctor == turno.IdDoctor &&
                            c.FechaHora > DateTime.Now &&
                            (c.Estado == "Pendiente" || c.Estado == "Confirmada"))
                .Select(c => c.FechaHora)
                .ToListAsync();

            return citas.Count(fecha =>
            {
                byte dia = (byte)(((int)fecha.DayOfWeek + 6) % 7 + 1);
                var hora = TimeOnly.FromDateTime(fecha);

                bool estaEnElTurno = dia == turno.DiaSemana &&
                                     hora >= turno.HoraInicio && hora < turno.HoraFin;

                if (!estaEnElTurno)
                    return false;

                if (nuevoInicio == null) // se elimina el turno
                    return true;

                bool sigueDentro = dia == nuevoDia &&
                                   hora >= nuevoInicio && hora < nuevoFin;

                return !sigueDentro;
            });
        }

        private static TimeOnly Hora(string texto)
        {
            return TimeOnly.ParseExact(texto, "HH:mm", CultureInfo.InvariantCulture);
        }

        private int? UsuarioActual()
        {
            return int.TryParse(User.FindFirstValue(ClaimTypes.NameIdentifier), out int id)
                ? id
                : null;
        }
    }
}