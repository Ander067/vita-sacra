import 'package:flutter/material.dart';

class AvisoPrivacidadView extends StatelessWidget {
  const AvisoPrivacidadView({super.key});

  static const String correoContacto = 'system.vitasacra@gmail.com';

  @override
  Widget build(BuildContext context) {
    final ColorScheme colores = Theme.of(context).colorScheme;
    final TextTheme textos = Theme.of(context).textTheme;

    return Scaffold(
      appBar: AppBar(title: const Text('Privacidad y protección de datos')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            Text(
              'Cómo se usan tus datos en Vita Sacra',
              style: textos.headlineMedium?.copyWith(
                color: colores.primary,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'Resumen informativo de las funciones actuales',
              style: textos.titleMedium,
            ),
            const SizedBox(height: 20),
            Card(
              color: colores.secondaryContainer,
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Text(
                  'Esta explicación se basa en lo que hacen actualmente la '
                  'aplicación móvil y su API. No es una garantía de seguridad '
                  'absoluta ni sustituye un aviso legal revisado por la '
                  'institución responsable.',
                  style: textos.bodyMedium?.copyWith(
                    color: colores.onSecondaryContainer,
                  ),
                ),
              ),
            ),
            _seccion(
              context,
              titulo: '1. Datos que se usan',
              contenido:
                  'Para crear y usar una cuenta, la app envía tu nombre, '
                  'correo y contraseña a la API de Vita Sacra. El servidor '
                  'guarda la contraseña como una huella criptográfica (hash), '
                  'no como texto legible. '
                  'Puedes añadir un domicilio y una foto de perfil. Si subes '
                  'una foto, el servidor la convierte a JPEG y guarda una '
                  'versión de hasta 512 × 512 píxeles. Al usar otras funciones '
                  'también se asocian a tu cuenta tus comentarios y respuestas '
                  '(y los archivos que adjuntes), valoraciones, publicaciones '
                  'guardadas, intereses y solicitudes de rol con su motivo. '
                  'No encontramos un formulario para registrar síntomas ni '
                  'un expediente médico personal; evita escribir datos de salud privados '
                  'en comentarios.',
            ),
            _seccion(
              context,
              titulo: '2. Para qué se utilizan',
              contenido:
                  'Estos datos permiten crear y mostrar tu perfil, iniciar y '
                  'proteger la sesión, verificar el correo, recuperar o '
                  'cambiar la contraseña y ofrecer las funciones que '
                  'solicitas. Tus intereses se usan para seleccionar '
                  'recomendaciones por categoría. La app registra la '
                  'aceptación del aviso de versión 1.0 al crear la cuenta.',
            ),
            _seccion(
              context,
              titulo: '3. Qué puede ver otra gente',
              contenido:
                  'Los comentarios publicados se muestran junto con el nombre '
                  'del autor y pueden incluir respuestas y archivos '
                  'adjuntos. La foto de perfil también se sirve mediante una '
                  'URL pública, sin exigir inicio de sesión; cualquier persona '
                  'que tenga esa dirección puede solicitarla y su caché puede '
                  'durar hasta un año. Elige una imagen que estés dispuesto '
                  'a compartir y no publiques información personal tuya ni '
                  'de otras personas.',
            ),
            _seccion(
              context,
              titulo: '4. Cámara, micrófono y biometría',
              contenido:
                  'Los controles por gestos usan la cámara frontal solo '
                  'después de activarlos y aceptar el consentimiento. El '
                  'análisis se hace en el dispositivo para detectar los iris, '
                  'estimar la dirección de la mirada y reconocer parpadeos; '
                  'la app no '
                  'guarda ni envía las imágenes a su API. Puedes detenerla o '
                  'pausarla en Configuración; al desactivar gestos o retirar '
                  'el consentimiento, la cámara se detiene. Los comandos de '
                  'voz tampoco comienzan solos: activas la opción y tocas el '
                  'micrófono para escuchar o dictar. La app no guarda una '
                  'grabación de audio, pero el reconocimiento depende del '
                  'servicio de voz del dispositivo, cuyas prácticas de '
                  'procesamiento la app no controla. Evita dictar contraseñas '
                  'o información de salud. El acceso biométrico '
                  'comprueba tu rostro o huella mediante el sistema del '
                  'dispositivo; la app no recibe la plantilla biométrica. '
                  'Guarda localmente una credencial propia y un identificador '
                  'de dispositivo, y el servidor conserva el hash de la '
                  'credencial.',
            ),
            _seccion(
              context,
              titulo: '5. Datos que quedan en tu dispositivo',
              contenido:
                  'Los tokens de acceso y renovación, el correo recordado y '
                  'los datos necesarios para el acceso biométrico se guardan '
                  'con el almacenamiento seguro del sistema. Al cerrar '
                  'sesión, la app borra los tokens e intenta revocar la sesión '
                  'y el acceso biométrico en el servidor. Preferencias como '
                  'tema, tamaño de texto, contraste, lectura y comandos de '
                  'voz, controles por gestos y consentimiento de cámara se '
                  'guardan localmente con SharedPreferences; no se envían a '
                  'la API como parte de su configuración.',
            ),
            _seccion(
              context,
              titulo: '6. Conexiones y servicios externos',
              contenido:
                  'La app se comunica con la API configurada para el servicio. '
                  'La protección del trayecto depende de cómo se publique '
                  'esa API: en el código, la dirección predeterminada es '
                  'HTTP local y Android permite tráfico HTTP sin cifrar. '
                  'Antes de enviar datos reales, confirma con el equipo que '
                  'la versión desplegada usa HTTPS. Para verificar o recuperar '
                  'una cuenta se envían correos mediante el servidor SMTP '
                  'configurado (por defecto, Brevo); el proveedor de correo '
                  'recibe la dirección y el mensaje con el código. Si haces '
                  'una aportación, PayPal procesa el pago en su propio sitio; '
                  'Vita Sacra le envía el importe, la moneda y una referencia '
                  'que incluye el identificador de tu cuenta. Vita Sacra '
                  'guarda el importe, la moneda y los identificadores y '
                  'estado de la orden, no los datos de tu tarjeta. Las '
                  'condiciones de esos servicios externos dependen de sus '
                  'proveedores. En los flujos de la app revisados no '
                  'encontramos integración de publicidad o analítica; esto no '
                  'descarta registros técnicos del servidor, del sistema del '
                  'dispositivo o de los proveedores externos.',
            ),
            _seccion(
              context,
              titulo: '7. Seguridad, conservación y límites',
              contenido:
                  'El servidor usa hash para contraseñas y credenciales de '
                  'renovación, y requiere sesión autenticada para operaciones '
                  'de cuenta. Son medidas visibles en el código, no una '
                  'garantía de que ningún incidente pueda ocurrir. El código '
                  'no define un plazo general de conservación ni un borrado '
                  'automático de cuentas; borrar un comentario lo oculta, pero '
                  'no elimina físicamente su registro. La app móvil no ofrece '
                  'un control para borrar comentarios, fotos de perfil o la '
                  'cuenta completa.',
            ),
            _seccion(
              context,
              titulo: '8. Controles y solicitudes',
              contenido:
                  'En la app puedes cambiar tu nombre o domicilio, subir o '
                  'reemplazar la foto, quitar publicaciones guardadas, '
                  'actualizar una valoración, retirar intereses, cerrar '
                  'sesión y desactivar los controles de cámara o voz. No hay '
                  'una opción móvil para borrar la foto, tus comentarios o la '
                  'cuenta completa. Para preguntar por tus datos o solicitar '
                  'una corrección o eliminación, escribe a $correoContacto '
                  'desde el correo asociado a tu cuenta. La app no automatiza '
                  'esa solicitud; el equipo deberá revisar y confirmar qué '
                  'puede atender.',
            ),
            _seccion(
              context,
              titulo: 'Contacto y revisión',
              contenido:
                  'Para consultas relacionadas con privacidad: '
                  '$correoContacto. Este resumen describe la implementación '
                  'observada, pero el código no identifica por sí solo a la '
                  'entidad legal responsable ni acredita una revisión legal. '
                  'El equipo del proyecto debe verificarlo y mantenerlo '
                  'actualizado.',
            ),
          ],
        ),
      ),
    );
  }

  Widget _seccion(
    BuildContext context, {
    required String titulo,
    required String contenido,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            titulo,
            style: Theme.of(context).textTheme.titleMedium
                ?.copyWith(fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 8),
          Text(contenido),
        ],
      ),
    );
  }
}
