using System.Security.Cryptography;
using Microsoft.AspNetCore.Identity;
using WebCarsal.Models;

namespace WebCarsal
{
    // Cifrado de contraseñas COMPATIBLE con el sistema de escritorio (ClnCarsal.SeguridadCln):
    // PBKDF2 con sal aleatoria de 16 bytes, 100000 iteraciones, hash de 32 bytes,
    // guardado como "sal:hash" en Base64.
    // Así un mismo usuario puede entrar al escritorio y a la web.
    public static class Util
    {
        private const int Iteraciones = 100000;

        public static string GenerarHash(string clave)
        {
            byte[] sal = RandomNumberGenerator.GetBytes(16);

            byte[] hash = Rfc2898DeriveBytes.Pbkdf2(
                clave, sal, Iteraciones, HashAlgorithmName.SHA1, 32);

            return Convert.ToBase64String(sal) + ":" + Convert.ToBase64String(hash);
        }

        public static bool VerificarClave(Usuario usuario, string clave)
        {
            if (string.IsNullOrWhiteSpace(clave) || string.IsNullOrWhiteSpace(usuario.ClaveHash))
                return false;

            string guardado = usuario.ClaveHash;

            // Formato del escritorio: "sal:hash"
            if (guardado.Contains(':'))
            {
                string[] partes = guardado.Split(':');
                if (partes.Length != 2)
                    return false;

                try
                {
                    byte[] sal = Convert.FromBase64String(partes[0]);
                    byte[] hashOriginal = Convert.FromBase64String(partes[1]);

                    byte[] hashCalculado = Rfc2898DeriveBytes.Pbkdf2(
                        clave, sal, Iteraciones, HashAlgorithmName.SHA1, hashOriginal.Length);

                    return CryptographicOperations.FixedTimeEquals(hashOriginal, hashCalculado);
                }
                catch (FormatException)
                {
                    return false;
                }
            }

            // Usuarios creados antes desde la web (PasswordHasher de ASP.NET)
            var resultado = new PasswordHasher<Usuario>()
                .VerifyHashedPassword(usuario, guardado, clave);

            return resultado != PasswordVerificationResult.Failed;
        }
    }
}