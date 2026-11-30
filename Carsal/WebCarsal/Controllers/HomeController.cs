using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using Microsoft.EntityFrameworkCore;
using System.Diagnostics;
using WebCarsal.Models;

namespace WebCarsal.Controllers
{
    [Authorize]
    public class HomeController : Controller
    {
        private readonly CarsalContext _context;

        public HomeController(CarsalContext context)
        {
            _context = context;
        }

        public IActionResult Index()
        {
            return View();
        }

        // HORARIO DE LOS DOCTORES ACTIVOS (tabla HorarioDoctor)
        // Lo usa el panel "Disponibilidad de doctores" del Inicio
        [HttpGet]
        public async Task<IActionResult> HorariosDoctores()
        {
            var doctores = await _context.Doctor
                .AsNoTracking()
                .Where(d => d.Estado)
                .OrderBy(d => d.Apellidos)
                .ThenBy(d => d.Nombres)
                .Select(d => new
                {
                    id = d.Id,
                    nombre = d.Nombres + " " + d.Apellidos,
                    especialidad = d.IdEspecialidadNavigation.Nombre,
                    turnos = d.HorarioDoctor
                        .Where(h => h.Estado)
                        .OrderBy(h => h.DiaSemana)
                        .ThenBy(h => h.HoraInicio)
                        .Select(h => new
                        {
                            dia = h.DiaSemana,       // 1 = Lunes ... 7 = Domingo
                            inicio = h.HoraInicio,   // llega como "08:00:00"
                            fin = h.HoraFin
                        })
                        .ToList()
                })
                .ToListAsync();

            return Json(doctores);
        }

        public IActionResult Privacy()
        {
            return View();
        }

        [ResponseCache(Duration = 0, Location = ResponseCacheLocation.None, NoStore = true)]
        public IActionResult Error()
        {
            return View(new ErrorViewModel { RequestId = Activity.Current?.Id ?? HttpContext.TraceIdentifier });
        }
    }
}