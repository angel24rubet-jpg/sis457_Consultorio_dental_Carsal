using System.ComponentModel.DataAnnotations;

namespace WebCarsal.Models
{
    // Datos del formulario para registrar o editar un turno de HorarioDoctor
    public class HorarioFormViewModel
    {
        public int Id { get; set; }

        [Required(ErrorMessage = "Seleccione el doctor.")]
        [Range(1, int.MaxValue, ErrorMessage = "Seleccione el doctor.")]
        [Display(Name = "Doctor")]
        public int IdDoctor { get; set; }

        [Required(ErrorMessage = "Seleccione el día.")]
        [Range(1, 7, ErrorMessage = "Seleccione un día válido.")]
        [Display(Name = "Día")]
        public byte DiaSemana { get; set; }

        [Required(ErrorMessage = "Ingrese la hora de inicio.")]
        [RegularExpression(@"^([01]\d|2[0-3]):[0-5]\d$", ErrorMessage = "Hora no válida (HH:mm).")]
        [Display(Name = "Hora de inicio")]
        public string HoraInicio { get; set; } = string.Empty;

        [Required(ErrorMessage = "Ingrese la hora de fin.")]
        [RegularExpression(@"^([01]\d|2[0-3]):[0-5]\d$", ErrorMessage = "Hora no válida (HH:mm).")]
        [Display(Name = "Hora de fin")]
        public string HoraFin { get; set; } = string.Empty;
    }
}