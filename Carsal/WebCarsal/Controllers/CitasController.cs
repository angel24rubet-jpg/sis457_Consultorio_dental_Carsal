
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using Microsoft.AspNetCore.Mvc.Rendering;
using Microsoft.EntityFrameworkCore;
using System.Globalization;
using WebCarsal.Models;

namespace WebCarsal.Controllers
{
    [Authorize]
    public class CitasController : Controller
    {
        private readonly CarsalContext _context;

        public CitasController(CarsalContext context)
        {
            _context = context;
        }

        // DETECTAR SOLICITUD AJAX
        private bool EsSolicitudAjax()
        {
            return Request.Headers["X-Requested-With"] == "XMLHttpRequest";
        }

        // LISTADO: CITAS DEL DIA, BUSQUEDA DE HISTORIAL Y FECHA
        public async Task<IActionResult> Index(string? busqueda, DateTime? fecha)
        {
            var hoy = DateTime.Today;
            var consulta = _context.Cita.AsQueryable();

            // FILTRAR POR FECHA SELECCIONADA
            if (fecha.HasValue)
            {
                var fechaSeleccionada = fecha.Value.Date;
                var diaSiguiente = fechaSeleccionada.AddDays(1);

                consulta = consulta.Where(c =>
                    c.FechaHora >= fechaSeleccionada &&
                    c.FechaHora < diaSiguiente);
            }
            // SI NO HAY FECHA NI BUSQUEDA, MOSTRAR LAS CITAS DE HOY
            else if (string.IsNullOrWhiteSpace(busqueda))
            {
                var manana = hoy.AddDays(1);

                consulta = consulta.Where(c =>
                    c.FechaHora >= hoy &&
                    c.FechaHora < manana);
            }

            // FILTRAR POR CI O NOMBRE DEL PACIENTE
            if (!string.IsNullOrWhiteSpace(busqueda))
            {
                busqueda = busqueda.Trim();

                consulta = consulta.Where(c =>
                    c.IdPacienteNavigation.Ci.Contains(busqueda) ||
                    (c.IdPacienteNavigation.Nombres + " " +
                     (c.IdPacienteNavigation.PrimerApellido ?? "") + " " +
                     (c.IdPacienteNavigation.SegundoApellido ?? ""))
                     .Contains(busqueda));
            }

            var citas = await consulta
                .Include(c => c.IdPacienteNavigation)
                .Include(c => c.IdDoctorNavigation)
                    .ThenInclude(d => d.IdEspecialidadNavigation)
                .OrderByDescending(c => c.FechaHora)
                .ToListAsync();

            ViewBag.Busqueda = busqueda;
            ViewBag.Fecha = fecha?.ToString("yyyy-MM-dd");

            return View(citas);
        }

        // DETALLES
        public async Task<IActionResult> Details(int? id)
        {
            if (id == null)
                return NotFound();

            var cita = await _context.Cita
                .Include(c => c.IdPacienteNavigation)
                .Include(c => c.IdDoctorNavigation)
                    .ThenInclude(d => d.IdEspecialidadNavigation)
                .FirstOrDefaultAsync(c => c.Id == id);

            if (cita == null)
                return NotFound();

            return PartialView("Details", cita);
        }

        // REGISTRAR CITA
        [HttpGet]
        public async Task<IActionResult> Create()
        {
            await CargarListas();

            var modelo = new CitaFormViewModel
            {
                Fecha = DateTime.Today
            };

            return PartialView("Create", modelo);
        }

        [HttpPost]
        [ValidateAntiForgeryToken]
        public async Task<IActionResult> Create(CitaFormViewModel modelo)
        {
            DateTime fechaHora;

            if (!ValidarFechaHora(modelo, out fechaHora))
                ModelState.AddModelError("Hora", "Seleccione una fecha y hora válidas.");

            if (ModelState.IsValid)
            {
                bool pacienteActivo = await _context.Paciente
                    .AnyAsync(p => p.Id == modelo.IdPaciente && p.Estado);

                bool doctorActivo = await _context.Doctor
                    .AnyAsync(d => d.Id == modelo.IdDoctor &&
                                   d.Estado &&
                                   d.IdEspecialidad == modelo.IdEspecialidad);

                bool especialidadActiva = await _context.Especialidad
                    .AnyAsync(e => e.Id == modelo.IdEspecialidad && e.Estado);

                if (!pacienteActivo)
                    ModelState.AddModelError("IdPaciente", "El paciente no está activo.");

                if (!especialidadActiva)
                    ModelState.AddModelError("IdEspecialidad", "La especialidad no está activa.");

                if (!doctorActivo)
                    ModelState.AddModelError("IdDoctor", "El doctor seleccionado no está disponible.");

                bool horarioOcupado = await _context.Cita.AnyAsync(c =>
                    c.IdDoctor == modelo.IdDoctor &&
                    c.FechaHora == fechaHora);

                if (horarioOcupado)
                    ModelState.AddModelError("Hora", "El doctor ya tiene una cita en ese horario.");


                if (!await DoctorAtiende(modelo.IdDoctor, fechaHora))
                    ModelState.AddModelError("Hora", "El doctor no atiende ese día a esa hora.");
            }

            if (!ModelState.IsValid)
            {
                await CargarListas(
                    modelo.IdEspecialidad,
                    modelo.IdDoctor);

                await CargarPacienteSeleccionado(modelo.IdPaciente);

                return PartialView("Create", modelo);
            }

            var cita = new Cita
            {
                IdPaciente = modelo.IdPaciente,
                IdDoctor = modelo.IdDoctor,
                FechaHora = fechaHora,
                Estado = "Pendiente",
                FechaRegistro = DateTime.Now
            };

            _context.Cita.Add(cita);
            await _context.SaveChangesAsync();

            string mensaje = "Cita registrada correctamente.";

            if (EsSolicitudAjax())
                return Json(new { success = true, message = mensaje });

            TempData["Mensaje"] = mensaje;

            return RedirectToAction(nameof(Index));
        }

        // EDITAR CITA
        [HttpGet]
        public async Task<IActionResult> Edit(int? id)
        {
            if (id == null)
                return NotFound();

            var cita = await _context.Cita.FindAsync(id);

            if (cita == null)
                return NotFound();

            if (cita.Estado == "Atendida")
            {
                if (EsSolicitudAjax())
                    return BadRequest(new
                    {
                        success = false,
                        message = "No se puede modificar una cita atendida."
                    });

                TempData["Error"] = "No se puede modificar una cita atendida.";
                return RedirectToAction(nameof(Index));
            }

            var modelo = new CitaFormViewModel
            {
                IdPaciente = cita.IdPaciente,
                IdDoctor = cita.IdDoctor,
                IdEspecialidad = await _context.Doctor
                    .Where(d => d.Id == cita.IdDoctor)
                    .Select(d => d.IdEspecialidad)
                    .FirstAsync(),
                Fecha = cita.FechaHora.Date,
                Hora = cita.FechaHora.ToString("HH:mm")
            };

            ViewBag.IdCita = cita.Id;

            await CargarListas(
                modelo.IdEspecialidad,
                modelo.IdDoctor);

            await CargarPacienteSeleccionado(modelo.IdPaciente);

            return PartialView("Edit", modelo);
        }

        [HttpPost]
        [ValidateAntiForgeryToken]
        public async Task<IActionResult> Edit(int id, CitaFormViewModel modelo)
        {
            var cita = await _context.Cita.FindAsync(id);

            if (cita == null)
                return NotFound();

            if (cita.Estado == "Atendida")
            {
                if (EsSolicitudAjax())
                    return BadRequest(new
                    {
                        success = false,
                        message = "No se puede modificar una cita atendida."
                    });

                TempData["Error"] = "No se puede modificar una cita atendida.";
                return RedirectToAction(nameof(Index));
            }

            DateTime fechaHora;

            if (!ValidarFechaHora(modelo, out fechaHora))
                ModelState.AddModelError("Hora", "Seleccione una fecha y hora válidas.");

            if (ModelState.IsValid)
            {
                bool pacienteActivo = await _context.Paciente
                    .AnyAsync(p => p.Id == modelo.IdPaciente && p.Estado);

                bool doctorActivo = await _context.Doctor
                    .AnyAsync(d => d.Id == modelo.IdDoctor &&
                                   d.Estado &&
                                   d.IdEspecialidad == modelo.IdEspecialidad);

                bool especialidadActiva = await _context.Especialidad
                    .AnyAsync(e => e.Id == modelo.IdEspecialidad && e.Estado);

                if (!pacienteActivo)
                    ModelState.AddModelError("IdPaciente", "El paciente no está activo.");

                if (!especialidadActiva)
                    ModelState.AddModelError("IdEspecialidad", "La especialidad no está activa.");

                if (!doctorActivo)
                    ModelState.AddModelError("IdDoctor", "El doctor seleccionado no está disponible.");

                bool horarioOcupado = await _context.Cita.AnyAsync(c =>
                    c.Id != id &&
                    c.IdDoctor == modelo.IdDoctor &&
                    c.FechaHora == fechaHora);

                if (horarioOcupado)
                    ModelState.AddModelError("Hora", "El doctor ya tiene una cita en ese horario.");
            }

            if (!ModelState.IsValid)
            {
                ViewBag.IdCita = id;

                await CargarListas(
                    modelo.IdEspecialidad,
                    modelo.IdDoctor);

                await CargarPacienteSeleccionado(modelo.IdPaciente);

                return PartialView("Edit", modelo);
            }

            cita.IdPaciente = modelo.IdPaciente;
            cita.IdDoctor = modelo.IdDoctor;
            cita.FechaHora = fechaHora;
            cita.IdUsuarioModificacion = null;
            cita.FechaModificacion = DateTime.Now;

            await _context.SaveChangesAsync();

            string mensaje = "Cita modificada correctamente.";

            if (EsSolicitudAjax())
                return Json(new { success = true, message = mensaje });

            TempData["Mensaje"] = mensaje;

            return RedirectToAction(nameof(Index));
        }

        // BUSCADOR DINAMICO DE PACIENTES
        [HttpGet]
        public async Task<IActionResult> BuscarPacientes(string termino)
        {
            if (string.IsNullOrWhiteSpace(termino) || termino.Trim().Length < 2)
                return Json(new List<object>());

            termino = termino.Trim();

            var pacientes = await _context.Paciente
                .Where(p => p.Estado &&
                    (p.Ci.Contains(termino) ||
                     p.Nombres.Contains(termino) ||
                     (p.PrimerApellido != null && p.PrimerApellido.Contains(termino)) ||
                     (p.SegundoApellido != null && p.SegundoApellido.Contains(termino))))
                .OrderBy(p => p.Nombres)
                .Take(10)
                .Select(p => new
                {
                    id = p.Id,
                    ci = p.Ci,
                    nombre = p.Nombres + " " +
                             (p.PrimerApellido ?? "") + " " +
                             (p.SegundoApellido ?? "")
                })
                .ToListAsync();

            return Json(pacientes);
        }

        // CARGAR PACIENTE SELECCIONADO
        private async Task CargarPacienteSeleccionado(int idPaciente)
        {
            var paciente = await _context.Paciente
                .Where(p => p.Id == idPaciente && p.Estado)
                .Select(p => new
                {
                    id = p.Id,
                    ci = p.Ci,
                    nombre = p.Nombres + " " +
                             (p.PrimerApellido ?? "") + " " +
                             (p.SegundoApellido ?? "")
                })
                .FirstOrDefaultAsync();

            ViewBag.PacienteSeleccionado = paciente;
        }

        // OBTENER DOCTORES SEGUN ESPECIALIDAD
        [HttpGet]
        public async Task<IActionResult> ObtenerDoctores(int idEspecialidad)
        {
            var doctores = await _context.Doctor
                .Where(d => d.Estado && d.IdEspecialidad == idEspecialidad)
                .OrderBy(d => d.Apellidos)
                .ThenBy(d => d.Nombres)
                .Select(d => new
                {
                    id = d.Id,
                    nombre = d.Nombres + " " + d.Apellidos
                })
                .ToListAsync();

            return Json(doctores);
        }

        // OBTENER HORARIOS DISPONIBLES
        [HttpGet]
        public async Task<IActionResult> ObtenerHorarios(
            int idDoctor,
            DateTime fecha,
            int? idCita)
        {
            var inicio = fecha.Date;
            var fin = inicio.AddDays(1);

            var ocupados = await _context.Cita
                .Where(c =>
                    c.IdDoctor == idDoctor &&
                    c.FechaHora >= inicio &&
                    c.FechaHora < fin &&
                    (!idCita.HasValue || c.Id != idCita.Value))
                .Select(c => c.FechaHora)
                .ToListAsync();

            var horarios = new List<string>();
            byte dia = DiaSemana(inicio);

            var turnos = await _context.HorarioDoctor
                .Where(h => h.IdDoctor == idDoctor &&
                            h.Estado &&
                            h.DiaSemana == dia)
                .ToListAsync();

            for (int hora = 8; hora <= 19; hora++)
            {
                for (int minuto = 0; minuto < 60; minuto += 30)
                {
                    if (hora == 19 && minuto > 30)
                        continue;

                    var horario = inicio.AddHours(hora).AddMinutes(minuto);

                    if (horario <= DateTime.Now)
                        continue;
                    // Solo las horas dentro del horario del doctor
                    var horaTurno = TimeOnly.FromDateTime(horario);

                    if (!turnos.Any(t => horaTurno >= t.HoraInicio &&
                                         horaTurno < t.HoraFin))
                        continue;

                    if (!ocupados.Contains(horario))
                        horarios.Add(horario.ToString("HH:mm"));
                }
            }

            return Json(horarios);
        }

        // CARGAR ESPECIALIDADES Y DOCTORES
        private async Task CargarListas(
            int? idEspecialidad = null,
            int? idDoctor = null)
        {
            var especialidades = await _context.Especialidad
                .Where(e => e.Estado)
                .OrderBy(e => e.Nombre)
                .ToListAsync();

            var doctores = await _context.Doctor
                .Where(d => d.Estado &&
                            (!idEspecialidad.HasValue ||
                             d.IdEspecialidad == idEspecialidad.Value))
                .OrderBy(d => d.Apellidos)
                .ThenBy(d => d.Nombres)
                .Select(d => new
                {
                    d.Id,
                    Nombre = d.Nombres + " " + d.Apellidos
                })
                .ToListAsync();

            ViewBag.Especialidades = new SelectList(
                especialidades, "Id", "Nombre", idEspecialidad);

            ViewBag.Doctores = new SelectList(
                doctores, "Id", "Nombre", idDoctor);
        }
        // ¿EL DOCTOR ATIENDE ESE DÍA A ESA HORA? (tabla HorarioDoctor)
        private static byte DiaSemana(DateTime fecha)
        {
            // Lunes = 1 ... Domingo = 7
            return (byte)(((int)fecha.DayOfWeek + 6) % 7 + 1);
        }

        private async Task<bool> DoctorAtiende(int idDoctor, DateTime fechaHora)
        {
            byte dia = DiaSemana(fechaHora);
            var hora = TimeOnly.FromDateTime(fechaHora);

            return await _context.HorarioDoctor.AnyAsync(h =>
                h.IdDoctor == idDoctor &&
                h.Estado &&
                h.DiaSemana == dia &&
                h.HoraInicio <= hora &&
                hora < h.HoraFin);
        }

        // VALIDAR FECHA Y HORA
        private bool ValidarFechaHora(
            CitaFormViewModel modelo,
            out DateTime fechaHora)
        {
            fechaHora = DateTime.MinValue;

            if (modelo.Fecha.Date < DateTime.Today)
                return false;

            if (!TimeSpan.TryParseExact(
                modelo.Hora,
                @"hh\:mm",
                CultureInfo.InvariantCulture,
                out TimeSpan hora))
                return false;

            if (hora < new TimeSpan(8, 0, 0) ||
                hora > new TimeSpan(19, 30, 0))
                return false;

            if (hora.Minutes != 0 && hora.Minutes != 30)
                return false;

            fechaHora = modelo.Fecha.Date.Add(hora);

            if (fechaHora <= DateTime.Now)
                return false;

            return true;
        }
    }
}
