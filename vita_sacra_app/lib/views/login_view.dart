import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:speech_to_text/speech_to_text.dart';

import '../main.dart';
import '../services/api_service.dart';
import '../services/auth_service.dart';
import '../services/secure_storage_service.dart';
import '../services/biometric_service.dart';
import '../services/comandos_voz.dart';
import '../services/seguimiento_ocular_service.dart';
import '../services/lectura_voz_service.dart';
import 'home_view.dart';
import 'recuperacion_contrasena_view.dart';
import 'registro_view.dart';

class LoginView extends StatefulWidget {
  const LoginView({super.key});

  @override
  State<LoginView> createState() => _LoginViewState();
}

class _LoginViewState extends State<LoginView> {
  final TextEditingController _correoController = TextEditingController();
  final TextEditingController _contrasenaController = TextEditingController();
  final FocusNode _correoFocusNode = FocusNode();
  final FocusNode _contrasenaFocusNode = FocusNode();
  final FocusNode _recuperacionFocusNode = FocusNode();
  final FocusNode _entrarFocusNode = FocusNode();
  final FocusNode _registroFocusNode = FocusNode();

  final AuthService _authService = AuthService();

  bool _mostrarContrasena = false;
  bool _cargando = false;
  bool _biometriaDisponible = false;
  bool _permitirContrasena = false;
  bool _mostrandoOpciones = false;
  bool _seguimientoOcular = false;
  bool _dictadoActivo = false;
  bool _modoComandosVoz = false;
  bool _deteniendoDictado = false;
  bool _modoDictadoContenido = false;
  final GuardiaReinicioVoz _guardiaReinicioVoz = GuardiaReinicioVoz();
  final ScrollController _desplazamientoLogin = ScrollController();
  String _estadoDictado = 'Micrófono detenido.';
  final SpeechToText _speechToText = SpeechToText();

  String? _mensajeErrorGeneral;
  Timer? _timerErrorGeneral;
  Timer? _timerReanudacionDictado;

  final List<String> _frasesPool = [
    'Un espacio para cultivar la sabiduría y el orden.',
    'Nos alegra verte otra vez por aquí.',
    'Conecta de nuevo con tu comunidad y tus recursos.',
    'La constancia es el cimiento de todo gran proyecto.',
  ];

  late final String _fraseBienvenida =
      _frasesPool[Random().nextInt(_frasesPool.length)];

  @override
  void initState() {
    super.initState();
    _cargarDatosIniciales();
    SeguimientoOcularService.instance.estado.addListener(
      _actualizarEstadoOcular,
    );
  }

  Future<void> _cargarDatosIniciales() async {
    try {
      final String? correoGuardado = await SecureStorageService.obtenerCorreo();
      final bool biometriaActiva =
          await SecureStorageService.esBiometriaHabilitada();
      final bool soportaBiometria = await BiometricService.puedeAutenticarse();
      final String? credencial =
          await SecureStorageService.obtenerCredencialBiometrica();

      if (!mounted) return;

      if (correoGuardado != null && correoGuardado.isNotEmpty) {
        _correoController.text = correoGuardado;
      }

      debugPrint('Correo guardado: $correoGuardado');
      debugPrint('Biometria activa: $biometriaActiva');
      debugPrint('Soporta biometria: $soportaBiometria');
      debugPrint('Credencial: ${credencial != null && credencial.isNotEmpty}');

      setState(() {
        _biometriaDisponible =
            biometriaActiva &&
            soportaBiometria &&
            credencial != null &&
            credencial.isNotEmpty;
      });

      debugPrint('Biometria activada: $biometriaActiva');
      debugPrint('Biometria disponible: $soportaBiometria');
      debugPrint('Credencial biometrica disponible: ${credencial != null}');
    } catch (error) {
      debugPrint('Error al cargar datos iniciales: $error');
    }
  }

  String? _validarCorreoTexto(String correo) {
    if (correo.trim().isEmpty) {
      return 'El campo de correo electrónico no puede estar vacío.';
    }

    if (!correo.contains('@')) {
      return 'El correo electrónico está incompleto (falta el símbolo "@").';
    }

    final List<String> partes = correo.trim().split('@');

    if (partes.length > 2 || partes[0].isEmpty) {
      return 'El nombre de usuario antes del "@" no es válido.';
    }

    if (partes[1].isEmpty || !partes[1].contains('.')) {
      return 'El dominio del correo está incompleto o le falta un punto (ej. .com).';
    }

    final RegExp expresion = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');

    if (!expresion.hasMatch(correo.trim())) {
      return 'El correo electrónico contiene caracteres no permitidos.';
    }

    return null;
  }

  String? _validarContrasenaTexto(String contrasena) {
    if (contrasena.isEmpty) {
      return 'La contraseña no puede estar vacía.';
    }

    if (contrasena.length < 6) {
      return 'La contraseña es muy corta (mínimo 6 caracteres).';
    }

    return null;
  }

  void _mostrarErrorGeneral(String mensaje) {
    if (!mounted) return;

    _timerErrorGeneral?.cancel();

    setState(() {
      _mensajeErrorGeneral = mensaje;
    });

    _timerErrorGeneral = Timer(const Duration(seconds: 6), () {
      if (mounted) {
        setState(() {
          _mensajeErrorGeneral = null;
        });
      }
    });
  }

  Future<void> _ofrecerActivarBiometria() async {
    final bool yaActivada = await SecureStorageService.esBiometriaHabilitada();
    final String? credencialGuardada =
        await SecureStorageService.obtenerCredencialBiometrica();

    if (!mounted) return;

    if (yaActivada &&
        credencialGuardada != null &&
        credencialGuardada.isNotEmpty) {
      return;
    }

    if (yaActivada &&
        (credencialGuardada == null || credencialGuardada.isEmpty)) {
      await SecureStorageService.guardarBiometriaHabilitada(false);
      if (!mounted) return;
    }

    final bool? activar = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (context) {
        return AlertDialog(
          title: const Text('Activar acceso biometrico'),
          content: const Text(
            '¿Deseas utilizar tu huella digital para ingresar '
            'a Vita Sacra en tus proximos accesos?',
          ),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.pop(context, false);
              },
              child: const Text('Ahora no'),
            ),
            ElevatedButton(
              onPressed: () {
                Navigator.pop(context, true);
              },
              child: const Text('Activar'),
            ),
          ],
        );
      },
    );

    if (!mounted) return;

    if (activar != true) {
      await SecureStorageService.guardarBiometriaHabilitada(false);
      return;
    }

    try {
      final bool soportaBiometria = await BiometricService.puedeAutenticarse();

      if (!mounted) return;

      if (!soportaBiometria) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'No se detecto una huella registrada. '
              'Configura la biometria en tu dispositivo.',
            ),
          ),
        );
        return;
      }

      final bool autenticado = await BiometricService.autenticarUsuario(
        mensaje: 'Confirma tu identidad para activar la biometria',
      );

      if (!mounted) return;

      if (!autenticado) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('No se pudo activar el acceso biometrico.'),
          ),
        );
        return;
      }

      final String idDispositivo =
          await SecureStorageService.obtenerIdDispositivo();

      debugPrint('Registrando dispositivo biometrico...');

      final String credencial = await _authService.registrarBiometria(
        idDispositivo: idDispositivo,
      );

      debugPrint('Credencial recibida correctamente.');

      await SecureStorageService.guardarCredencialBiometrica(credencial);

      final String? credencialVerificada =
          await SecureStorageService.obtenerCredencialBiometrica();

      if (credencialVerificada == null || credencialVerificada.isEmpty) {
        throw const ApiException(
          'No fue posible guardar la credencial biometrica.',
        );
      }

      await SecureStorageService.guardarBiometriaHabilitada(true);

      if (!mounted) return;

      setState(() {
        _biometriaDisponible = true;
      });

      debugPrint('Registro biometrico completado.');
      debugPrint('Biometria disponible: $_biometriaDisponible');

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Acceso biometrico habilitado correctamente.'),
        ),
      );
    } catch (error) {
      await SecureStorageService.guardarBiometriaHabilitada(false);

      debugPrint('Error al activar biometria: $error');

      if (!mounted) return;

      setState(() {
        _biometriaDisponible = false;
      });

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Ocurrio un error al registrar la biometria: $error'),
        ),
      );
    }
  }

  Future<void> _alternarDictado() async {
    if (_dictadoActivo) {
      await _detenerDictado();
      return;
    }
    if (VitaSacraApp.of(context)?.comandosVozHabilitados != true) {
      _mostrarErrorGeneral(
        'Activa primero los comandos de voz en Configuración.',
      );
      return;
    }

    bool disponible;
    try {
      disponible = await _speechToText.initialize(
        onError: (error) {
          if (!mounted) return;
          _timerReanudacionDictado?.cancel();
          _timerReanudacionDictado = null;
          _guardiaReinicioVoz.cancelar();
          final mensaje = error.errorMsg.toLowerCase();
          setState(() {
            _dictadoActivo = false;
            _modoDictadoContenido = false;
            _estadoDictado =
                mensaje.contains('permission') ||
                    mensaje.contains('not-allowed')
                ? 'Permiso del micrófono denegado. Habilítalo en los ajustes del dispositivo.'
                : 'No se pudo reconocer la voz ($mensaje). Toca el micrófono para reintentar.';
          });
        },
        onStatus: (status) {
          if (!mounted) return;
          if (status == 'listening') {
            _timerReanudacionDictado?.cancel();
            _timerReanudacionDictado = null;
            _guardiaReinicioVoz.confirmarEscucha();
            return;
          }
          if (_dictadoActivo && !_deteniendoDictado) {
            setState(
              () =>
                  _estadoDictado = 'Escucha activa; reanudando reconocimiento…',
            );
            if (_guardiaReinicioVoz.programar()) {
              _timerReanudacionDictado = Timer(
                const Duration(milliseconds: 250),
                () {
                  _timerReanudacionDictado = null;
                  _reanudarEscuchaDictado();
                },
              );
            }
            return;
          }
          setState(() {
            _dictadoActivo = false;
            _modoDictadoContenido = false;
            if (status == 'done' || status == 'notListening') {
              _estadoDictado =
                  'Escucha detenida. Toca el micrófono para reanudar.';
            }
          });
        },
      );
    } catch (_) {
      _timerReanudacionDictado?.cancel();
      _timerReanudacionDictado = null;
      _guardiaReinicioVoz.cancelar();
      if (mounted) {
        setState(() {
          _dictadoActivo = false;
          _modoDictadoContenido = false;
          _estadoDictado = 'No se pudo iniciar el reconocimiento de voz. Comprueba los permisos y vuelve a intentarlo.';
        });
      }
      return;
    }
    if (!disponible || !mounted) {
      _mostrarErrorGeneral(
        'El reconocimiento de voz no está disponible en este dispositivo.',
      );
      return;
    }

    setState(() {
      _dictadoActivo = true;
      _modoComandosVoz = false;
      _modoDictadoContenido = false;
      _estadoDictado =
          'Micrófono activo. Di “seleccionar” para activar comandos.';
    });
    await _escucharDictado();
  }

  Future<void> _escucharDictado() async {
    try {
      await _speechToText.listen(
        listenOptions: SpeechListenOptions(
          cancelOnError: true,
          partialResults: true,
          localeId: 'es_MX',
          listenFor: const Duration(minutes: 2),
          pauseFor: const Duration(seconds: 8),
        ),
        onResult: (resultado) {
          if (!mounted) return;
          if (!resultado.finalResult) {
            if (resultado.recognizedWords.isNotEmpty) {
              setState(
                () => _estadoDictado =
                    'Reconociendo: ${resultado.recognizedWords}',
              );
            }
            return;
          }
          _procesarComandoDictado(resultado.recognizedWords);
        },
      );
    } catch (_) {
      _guardiaReinicioVoz.cancelar();
      if (!mounted) return;
      setState(() {
        _dictadoActivo = false;
        _modoComandosVoz = false;
        _modoDictadoContenido = false;
        _estadoDictado = 'No se pudo iniciar el micrófono. Comprueba los permisos y vuelve a intentarlo.';
      });
    }
  }

  Future<void> _reanudarEscuchaDictado() async {
    if (!mounted || !_dictadoActivo || _deteniendoDictado) {
      _guardiaReinicioVoz.cancelar();
      return;
    }
    await _escucharDictado();
  }

  Future<void> _detenerDictado() async {
    _timerReanudacionDictado?.cancel();
    _timerReanudacionDictado = null;
    _guardiaReinicioVoz.cancelar();
    _deteniendoDictado = true;
    var estado = 'Micrófono detenido.';
    try {
      await _speechToText.stop();
    } catch (_) {
      estado = 'No se pudo detener correctamente el micrófono.';
    } finally {
      _deteniendoDictado = false;
      if (mounted) {
        setState(() {
          _dictadoActivo = false;
          _modoComandosVoz = false;
          _modoDictadoContenido = false;
          _estadoDictado = estado;
        });
      }
    }
  }

  TextEditingController? _controladorCampoEnfocado() {
    if (_correoFocusNode.hasFocus) return _correoController;
    if (_contrasenaFocusNode.hasFocus &&
        (!_biometriaDisponible || _permitirContrasena)) {
      return _contrasenaController;
    }
    return null;
  }

  void _borrarCaracterEnCampo() {
    final controller = _controladorCampoEnfocado();
    if (controller == null) {
      setState(() => _estadoDictado = 'Selecciona un campo antes de borrar.');
      return;
    }
    final valor = controller.value;
    var inicio = valor.selection.isValid
        ? valor.selection.start
        : valor.text.length;
    var fin = valor.selection.isValid ? valor.selection.end : inicio;
    if (inicio == fin && inicio > 0) {
      inicio--;
      final unidad = valor.text.codeUnitAt(inicio);
      if (unidad >= 0xDC00 &&
          unidad <= 0xDFFF &&
          inicio > 0 &&
          valor.text.codeUnitAt(inicio - 1) >= 0xD800 &&
          valor.text.codeUnitAt(inicio - 1) <= 0xDBFF) {
        inicio--;
      }
    }
    controller.value = TextEditingValue(
      text: valor.text.replaceRange(inicio, fin, ''),
      selection: TextSelection.collapsed(offset: inicio),
    );
    setState(() => _estadoDictado = 'Se borró el elemento seleccionado.');
  }

  Future<void> _procesarComandoDictado(String frase) async {
    final comando = AnalizadorComandosVoz.analizar(frase);
    if (comando.tipo == TipoComandoVoz.activarModoComandos) {
      setState(() {
        _modoComandosVoz = true;
        _modoDictadoContenido = false;
        _estadoDictado =
            'Modo de comandos activo. Di el nombre del campo, “redactar”, '
            '“salir”, “borrar” o “desplazar hacia arriba/abajo”.';
      });
      return;
    }
    if (comando.tipo == TipoComandoVoz.detener ||
        comando.tipo == TipoComandoVoz.cancelar) {
      _detenerDictado();
      setState(() {
        _dictadoActivo = false;
        _modoComandosVoz = false;
        _modoDictadoContenido = false;
        _estadoDictado = 'Dictado y micrófono detenidos.';
      });
      return;
    }
    if (comando.tipo == TipoComandoVoz.salirCampo) {
      FocusScope.of(context).unfocus();
      setState(() {
        _modoComandosVoz = false;
        _modoDictadoContenido = false;
        _estadoDictado = 'Saliste del campo y del modo de comandos. Di “seleccionar” para activarlos otra vez.';
      });
      return;
    }
    if (!_modoComandosVoz) {
      setState(
        () => _estadoDictado = 'Di “seleccionar” antes de usar un comando.',
      );
      return;
    }
    if (comando.tipo == TipoComandoVoz.borrarUno) {
      _borrarCaracterEnCampo();
      return;
    }
    if (comando.tipo == TipoComandoVoz.borrarTodo) {
      final controller = _controladorCampoEnfocado();
      if (controller == null) {
        setState(
          () => _estadoDictado = 'Selecciona un campo antes de vaciarlo.',
        );
        return;
      }
      final confirmado = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Vaciar campo'),
          content: const Text(
            '¿Quieres borrar todo el texto únicamente del campo seleccionado?',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Borrar todo'),
            ),
          ],
        ),
      );
      if (confirmado == true) {
        controller.clear();
        setState(() => _estadoDictado = 'Se vació el campo seleccionado.');
      } else if (mounted) {
        setState(() => _estadoDictado = 'Se conservó el contenido del campo.');
      }
      return;
    }
    if (comando.tipo == TipoComandoVoz.desplazarArriba ||
        comando.tipo == TipoComandoVoz.desplazarAbajo) {
      if (!_desplazamientoLogin.hasClients) return;
      final direccion = comando.tipo == TipoComandoVoz.desplazarArriba ? -1 : 1;
      final destino =
          (_desplazamientoLogin.offset +
                  direccion * MediaQuery.sizeOf(context).height * 0.75)
              .clamp(
                _desplazamientoLogin.position.minScrollExtent,
                _desplazamientoLogin.position.maxScrollExtent,
              )
              .toDouble();
      await _desplazamientoLogin.animateTo(
        destino,
        duration: const Duration(milliseconds: 350),
        curve: Curves.easeOut,
      );
      return;
    }
    if (comando.tipo == TipoComandoVoz.seleccionarCampo) {
      _modoDictadoContenido = false;
      if (comando.destino == 'correo') {
        _correoFocusNode.requestFocus();
      } else if (comando.destino == 'contrasena' &&
          (!_biometriaDisponible || _permitirContrasena)) {
        _contrasenaFocusNode.requestFocus();
      } else {
        _mostrarErrorGeneral('Ese campo no está disponible en este momento.');
        return;
      }
      setState(() {
        _estadoDictado =
            'Campo ${comando.destino} seleccionado. Di “redactar” para empezar.';
      });
      return;
    }
    if (comando.tipo == TipoComandoVoz.iniciarDictado) {
      if (!_correoFocusNode.hasFocus && !_contrasenaFocusNode.hasFocus) {
        _mostrarErrorGeneral(
          'Selecciona el campo “correo” o “contraseña” antes de dictar.',
        );
        return;
      }
      setState(() {
        _modoDictadoContenido = true;
        _estadoDictado =
            'Dictando en el campo seleccionado. Di “salir” o “no” para salir; '
            '“borrar” elimina un carácter y “borrar todo” pide confirmación.';
      });
      return;
    }
    if (comando.tipo == TipoComandoVoz.seleccionarApartado) {
      _mostrarErrorGeneral(
        'Inicia sesión para abrir el apartado ${comando.destino}.',
      );
      return;
    }
    if (_modoDictadoContenido && frase.trim().isNotEmpty) {
      final controller = _contrasenaFocusNode.hasFocus
          ? _contrasenaController
          : _correoController;
      final selection = controller.selection;
      final start = selection.isValid
          ? selection.start
          : controller.text.length;
      final end = selection.isValid ? selection.end : controller.text.length;
      final text = frase.trim();
      final inserted = controller.text.replaceRange(start, end, text);
      controller.value = TextEditingValue(
        text: inserted,
        selection: TextSelection.collapsed(offset: start + text.length),
      );
      setState(
        () => _estadoDictado = 'Texto dictado. Revisa antes de continuar.',
      );
      return;
    }
    setState(() => _estadoDictado = 'Comando no reconocido.');
  }

  void _actualizarEstadoOcular() {
    if (!mounted) return;
    final seguimiento = SeguimientoOcularService.instance;
    setState(() {
      _seguimientoOcular = seguimiento.activo;
    });
  }

  String _estadoSeguimientoOcularBreve() {
    final seguimiento = SeguimientoOcularService.instance;
    if (seguimiento.pausado) return 'Seguimiento pausado.';
    if (seguimiento.activo) return 'Cámara activa; estado abajo.';
    final estado = seguimiento.estado.value;
    if (estado.startsWith('No se pudo') ||
        estado.startsWith('Seguimiento detenido')) {
      return estado;
    }
    return 'Cámara apagada.';
  }

  Future<void> _activarSeguimientoOcular() async {
    final seguimiento = SeguimientoOcularService.instance;
    if (seguimiento.activo || seguimiento.pausado) {
      await seguimiento.detener();
      if (!mounted) return;
      setState(() => _seguimientoOcular = false);
      return;
    }

    final app = VitaSacraApp.of(context);
    if (app?.consentimientoCamara != true) {
      final bool? aceptado = await showDialog<bool>(
        context: context,
        barrierDismissible: false,
        builder: (dialogContext) => AlertDialog(
          title: const Text('Consentimiento para cámara y gestos'),
          content: const Text(
            'La cámara frontal se procesa solo en este dispositivo para '
            'detectar los iris, estimar la dirección de la mirada y reconocer '
            'parpadeos y gestos de cabeza. No se guardan ni transmiten imágenes. '
            'La estimación no es una herramienta clínica. Puedes desactivar '
            'la cámara cuando quieras.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('Aceptar y activar'),
            ),
          ],
        ),
      );
      if (aceptado != true || !mounted) return;
      await app?.cambiarConsentimientoCamara(true);
    }

    final bool activo = await seguimiento.activar();
    if (!mounted) return;
    setState(() => _seguimientoOcular = activo);
  }

  Future<void> _establecerPreferenciaGestos(bool habilitados) async {
    await VitaSacraApp.of(context)?.cambiarGestosHabilitados(habilitados);
    if (!habilitados) await SeguimientoOcularService.instance.detener();
    if (mounted) setState(() {});
  }

  Future<void> _establecerPreferenciaVoz(bool habilitada) async {
    await VitaSacraApp.of(context)?.cambiarComandosVoz(habilitada);
    if (!habilitada && _dictadoActivo) {
      _deteniendoDictado = true;
      await _speechToText.stop();
      if (mounted) {
        setState(() {
          _dictadoActivo = false;
          _modoDictadoContenido = false;
          _estadoDictado = 'Comandos de voz desactivados.';
        });
      }
      _deteniendoDictado = false;
    }
  }

  Future<void> _alternarPausaSeguimiento() async {
    final seguimiento = SeguimientoOcularService.instance;
    if (seguimiento.pausado) {
      await seguimiento.reanudar();
    } else {
      await seguimiento.pausar();
    }
    if (mounted) setState(() {});
  }

  Future<void> _iniciarSesion() async {
    if (_cargando) return;
    final app = VitaSacraApp.of(context);
    final navigator = Navigator.of(context);

    setState(() {
      _mensajeErrorGeneral = null;
    });

    final String correoText = _correoController.text;
    final String contrasenaText = _contrasenaController.text;

    final String? errorC = _validarCorreoTexto(correoText);

    if (errorC != null) {
      _mostrarErrorGeneral(errorC);
      return;
    }

    final String? errorP = _validarContrasenaTexto(contrasenaText);

    if (errorP != null) {
      _mostrarErrorGeneral(errorP);
      return;
    }

    FocusScope.of(context).unfocus();

    setState(() {
      _cargando = true;
    });

    try {
      await _authService.iniciarSesion(
        correo: correoText.trim(),
        contrasena: contrasenaText,
      );

      final bool sesionValida = await _authService.sesionValida();

      if (!sesionValida) {
        throw const ApiException(
          'No fue posible verificar la sesión activa en el servidor.',
        );
      }

      await SecureStorageService.guardarCorreo(correoText.trim());

      if (!mounted) return;

      setState(() {
        _permitirContrasena = false;
      });

      await _ofrecerActivarBiometria();

      if (!mounted) return;

      await app?.cambiarUsuarioPreferencias(correoText.trim().toLowerCase());
      navigator.pushAndRemoveUntil(
        MaterialPageRoute(builder: (context) => const HomeView()),
        (route) => false,
      );
    } on ApiException catch (error) {
      if (!mounted) return;

      final String msg = error.mensaje.toLowerCase();

      if (msg.contains('credenciales') ||
          msg.contains('incorrect') ||
          msg.contains('password') ||
          msg.contains('contraseña')) {
        _mostrarErrorGeneral('Correo o contraseña incorrectos.');
      } else {
        _mostrarErrorGeneral(error.mensaje);
      }
    } catch (error) {
      debugPrint('Error al iniciar sesion: $error');

      if (!mounted) return;

      _mostrarErrorGeneral(
        'El servidor no responde o no hay conexión con FastAPI.',
      );
    } finally {
      if (mounted) {
        setState(() {
          _cargando = false;
        });
      }
    }
  }

  Future<void> _intentarAccesoBiometrico() async {
    if (_cargando) return;
    final app = VitaSacraApp.of(context);
    final navigator = Navigator.of(context);

    final String? correoGuardado = await SecureStorageService.obtenerCorreo();

    if (!mounted) return;

    if (correoGuardado == null || correoGuardado.isEmpty) {
      _mostrarErrorGeneral('Inicia sesión con tu contraseña para continuar.');
      return;
    }

    setState(() {
      _cargando = true;
      _mensajeErrorGeneral = null;
    });

    try {
      final bool autenticado = await BiometricService.autenticarUsuario(
        mensaje: 'Usa tu huella para acceder a Vita Sacra',
      );

      if (!autenticado) {
        if (!mounted) return;

        setState(() {
          _permitirContrasena = true;
        });

        _mostrarErrorGeneral(
          'Autenticación cancelada. Puedes escribir tu contraseña.',
        );
        return;
      }

      final String? credencial =
          await SecureStorageService.obtenerCredencialBiometrica();
      final String idDispositivo =
          await SecureStorageService.obtenerIdDispositivo();

      if (credencial == null || credencial.isEmpty) {
        throw const ApiException(
          'No se encontro una credencial biometrica registrada.',
        );
      }

      await _authService.iniciarSesionBiometrica(
        correo: correoGuardado,
        idDispositivo: idDispositivo,
        credencial: credencial,
      );

      final bool sesionValida = await _authService.sesionValida();

      if (!sesionValida) {
        throw const ApiException(
          'El servidor no pudo validar la nueva sesion.',
        );
      }

      if (!mounted) return;

      await app?.cambiarUsuarioPreferencias(
        correoGuardado.trim().toLowerCase(),
      );
      navigator.pushAndRemoveUntil(
        MaterialPageRoute(builder: (context) => const HomeView()),
        (route) => false,
      );
    } on ApiException catch (error) {
      debugPrint('Error de autenticacion biometrica: ${error.mensaje}');

      if (!mounted) return;

      setState(() {
        _permitirContrasena = true;
      });

      _mostrarErrorGeneral(
        'No fue posible validar la huella. '
        'Inicia sesión con tu contraseña.',
      );
    } catch (error) {
      debugPrint('Error en acceso biometrico: $error');

      if (!mounted) return;

      setState(() {
        _permitirContrasena = true;
      });

      _mostrarErrorGeneral(
        'No fue posible validar el acceso. '
        'Inicia sesión con tu contraseña.',
      );
    } finally {
      if (mounted) {
        setState(() {
          _cargando = false;
        });
      }
    }
  }

  void _mostrarOpcionesAcceso() {
    if (_mostrandoOpciones || _cargando) return;

    _mostrandoOpciones = true;

    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) {
        return Padding(
          padding: const EdgeInsets.all(24.0),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: Colors.grey[300],
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(height: 20),
              const Text(
                'Opciones de acceso',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 10),
              const Text(
                'Selecciona como deseas ingresar a Vita Sacra.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 14, color: Colors.grey),
              ),
              const SizedBox(height: 24),
              if (_biometriaDisponible)
                ListTile(
                  leading: const CircleAvatar(
                    backgroundColor: Color(0xFFE8F0FE),
                    child: Icon(Icons.fingerprint, color: Colors.blue),
                  ),
                  title: const Text(
                    'Ingresar con huella digital',
                    style: TextStyle(fontWeight: FontWeight.w600),
                  ),
                  subtitle: const Text(
                    'Utilizar el sensor biometrico del dispositivo.',
                  ),
                  onTap: () {
                    Navigator.pop(context);
                    _intentarAccesoBiometrico();
                  },
                ),
              const Divider(),
              ListTile(
                leading: const CircleAvatar(
                  backgroundColor: Color(0xFFF1F3F4),
                  child: Icon(Icons.keyboard, color: Colors.black87),
                ),
                title: const Text(
                  'Ingresar con contraseña',
                  style: TextStyle(fontWeight: FontWeight.w600),
                ),
                subtitle: const Text('Escribir tu contraseña habitual.'),
                onTap: () {
                  Navigator.pop(context);

                  setState(() {
                    _permitirContrasena = true;
                  });

                  WidgetsBinding.instance.addPostFrameCallback((_) {
                    if (mounted) {
                      FocusScope.of(context).requestFocus(_contrasenaFocusNode);
                    }
                  });
                },
              ),
              const SizedBox(height: 10),
            ],
          ),
        );
      },
    ).whenComplete(() {
      _mostrandoOpciones = false;
    });
  }

  Future<void> _abrirRecuperacion() async {
    if (_cargando) return;

    final String? mensaje = await Navigator.push<String>(
      context,
      MaterialPageRoute<String>(
        builder: (context) => RecuperacionContrasenaView(
          correoInicial: _correoController.text.trim(),
        ),
      ),
    );

    if (!mounted) return;

    if (mensaje != null && mensaje.isNotEmpty) {
      _contrasenaController.clear();

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(mensaje), behavior: SnackBarBehavior.floating),
      );
    }
  }

  Future<void> _mostrarAyudaAccesibilidad() async {
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Ayudas de accesibilidad'),
        scrollable: true,
        content: const SizedBox(
          width: 420,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Lectura en voz alta',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
              Text('Lee controles y mensajes; no usa el micrófono.'),
              SizedBox(height: 12),
              Text(
                'Comandos de voz',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
              Text(
                'Activa la opción y toca “Iniciar comandos de voz”. Di '
                '“seleccionar” y el nombre del campo; “redactar” dicta, '
                '“borrar” elimina un carácter y “borrar todo” pide '
                'confirmación. “Salir” o “no” termina el dictado.',
              ),
              SizedBox(height: 12),
              Text(
                'Seguimiento por gestos',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
              Text(
                'Activa la opción y luego la cámara; mira al centro de la '
                'pantalla con ojos abiertos para calibrar. El punto sigue la '
                'dirección estimada mediante los iris; dos parpadeos seleccionan, '
                'asentir confirma y negar cancela. Se procesa en este dispositivo; '
                'la luz y la postura afectan la estimación.',
              ),
              SizedBox(height: 12),
              Text('El micrófono y la cámara solo se activan al iniciarlos.'),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cerrar'),
          ),
        ],
      ),
    );
  }

  Future<void> _abrirRegistro() async {
    if (_cargando) return;

    final String? mensaje = await Navigator.push<String>(
      context,
      MaterialPageRoute(builder: (context) => const RegistroView()),
    );

    if (!mounted) return;

    if (mensaje != null && mensaje.isNotEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(mensaje), behavior: SnackBarBehavior.floating),
      );
    }
  }

  @override
  void dispose() {
    _timerErrorGeneral?.cancel();
    _timerReanudacionDictado?.cancel();
    _guardiaReinicioVoz.cancelar();
    _deteniendoDictado = true;
    SeguimientoOcularService.instance.estado.removeListener(
      _actualizarEstadoOcular,
    );
    _speechToText.stop();
    _correoController.dispose();
    _contrasenaController.dispose();
    _correoFocusNode.dispose();
    _contrasenaFocusNode.dispose();
    _recuperacionFocusNode.dispose();
    _entrarFocusNode.dispose();
    _registroFocusNode.dispose();
    _authService.cerrarServicio();
    _desplazamientoLogin.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ColorScheme colores = Theme.of(context).colorScheme;

    return Scaffold(
      backgroundColor: colores.surface,
      body: Stack(
        fit: StackFit.expand,
        children: [
          SafeArea(
            child: Center(
              child: SingleChildScrollView(
                controller: _desplazamientoLogin,
                padding: const EdgeInsets.symmetric(
                  horizontal: 24.0,
                  vertical: 20.0,
                ),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 400),
                  child: AutofillGroup(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const SizedBox(height: 10),
                        Text(
                          'Iniciar sesión',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 28,
                            fontWeight: FontWeight.bold,
                            color: colores.primary,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          _fraseBienvenida,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 14,
                            color: colores.onSurfaceVariant,
                            height: 1.3,
                          ),
                        ),
                        const SizedBox(height: 24),
                        Center(
                          child: Semantics(
                            label: 'Logotipo de Vita Sacra',
                            image: true,
                            child: Image.asset(
                              'assets/images/vita_sacra_logo.png',
                              width: 330,
                              height: 165,
                              fit: BoxFit.contain,
                            ),
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          'v1.0.0 — Arca',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 13,
                            letterSpacing: 1.1,
                            color: colores.onSurfaceVariant.withValues(
                              alpha: 0.8,
                            ),
                          ),
                        ),
                        const SizedBox(height: 28),
                        ExpansionTile(
                          title: const Text('Opciones de accesibilidad'),
                          subtitle: const Text(
                            'Ayudas opcionales; el micrófono y la cámara no se activan hasta que los inicies.',
                          ),
                          tilePadding: EdgeInsets.zero,
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                              ),
                              decoration: BoxDecoration(
                                color: colores.surfaceContainerLow,
                                borderRadius: BorderRadius.circular(16),
                                border: Border.all(
                                  color: colores.outlineVariant,
                                ),
                              ),
                              child: Column(
                                children: [
                                  Material(
                                    color: Colors.transparent,
                                    child: SwitchListTile(
                                      contentPadding: EdgeInsets.zero,
                                      title: const Text('Lectura en voz alta'),
                                      subtitle: const Text(
                                        'Lee en voz alta controles y mensajes. No usa el micrófono.',
                                      ),
                                      value:
                                          VitaSacraApp.of(context)
                                              ?.lecturaVoz ??
                                          false,
                                      onChanged: (valor) async {
                                        await VitaSacraApp.of(context)
                                            ?.cambiarLecturaVoz(valor);
                                        if (!valor) {
                                          await LecturaVozService.instance
                                              .detener();
                                        }
                                      },
                                    ),
                                  ),
                                  const Divider(height: 1),
                                  Material(
                                    color: Colors.transparent,
                                    child: SwitchListTile(
                                      contentPadding: EdgeInsets.zero,
                                      title: const Text(
                                        'Comandos y dictado por voz',
                                      ),
                                      subtitle: Text(
                                        _dictadoActivo
                                            ? _estadoDictado
                                            : 'Micrófono apagado.',
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                      value:
                                          VitaSacraApp.of(context)
                                              ?.comandosVozHabilitados ??
                                          false,
                                      onChanged: _establecerPreferenciaVoz,
                                    ),
                                  ),
                                  if (VitaSacraApp.of(context)
                                          ?.comandosVozHabilitados ==
                                      true)
                                    Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        TextButton.icon(
                                          onPressed: _alternarDictado,
                                          icon: Icon(
                                            _dictadoActivo
                                                ? Icons.mic_off
                                                : Icons.mic_none_outlined,
                                          ),
                                          label: Text(
                                            _dictadoActivo
                                                ? 'Detener micrófono'
                                                : 'Iniciar comandos de voz',
                                          ),
                                        ),
                                      ],
                                    ),
                                  const Divider(height: 1),
                                  Material(
                                    color: Colors.transparent,
                                    child: SwitchListTile(
                                      contentPadding: EdgeInsets.zero,
                                      title: const Text(
                                        'Controles de cámara por gesto',
                                      ),
                                      subtitle: Text(
                                        _estadoSeguimientoOcularBreve(),
                                      ),
                                      value:
                                          VitaSacraApp.of(context)
                                              ?.gestosHabilitados ??
                                          false,
                                      onChanged: _establecerPreferenciaGestos,
                                    ),
                                  ),
                                  if (VitaSacraApp.of(context)
                                          ?.gestosHabilitados ==
                                      true)
                                    Padding(
                                      padding: const EdgeInsets.only(bottom: 8),
                                      child: Wrap(
                                        spacing: 8,
                                        runSpacing: 4,
                                        children: [
                                          FilledButton.tonalIcon(
                                            onPressed:
                                                _activarSeguimientoOcular,
                                            icon: Icon(
                                              _seguimientoOcular ||
                                                      SeguimientoOcularService
                                                          .instance
                                                          .pausado
                                                  ? Icons.stop
                                                  : Icons.videocam_outlined,
                                            ),
                                            label: Text(
                                              _seguimientoOcular ||
                                                      SeguimientoOcularService
                                                          .instance
                                                          .pausado
                                                  ? 'Desactivar cámara'
                                                  : 'Activar cámara en esta sesión',
                                            ),
                                          ),
                                          if ((_seguimientoOcular ||
                                                  SeguimientoOcularService
                                                      .instance
                                                      .pausado) &&
                                              SeguimientoOcularService
                                                  .instance
                                                  .calibrado) ...[
                                            TextButton.icon(
                                              onPressed:
                                                  _alternarPausaSeguimiento,
                                              icon: Icon(
                                                SeguimientoOcularService
                                                        .instance
                                                        .pausado
                                                    ? Icons.play_arrow
                                                    : Icons.pause,
                                              ),
                                              label: Text(
                                                SeguimientoOcularService
                                                        .instance
                                                        .pausado
                                                    ? 'Reanudar'
                                                    : 'Pausar',
                                              ),
                                            ),
                                            TextButton.icon(
                                              onPressed:
                                                  SeguimientoOcularService
                                                      .instance
                                                      .recalibrar,
                                              icon: const Icon(
                                                Icons.center_focus_strong,
                                              ),
                                              label: const Text('Recalibrar'),
                                            ),
                                          ],
                                        ],
                                      ),
                                    ),
                                  if (_seguimientoOcular)
                                    Container(
                                      width: double.infinity,
                                      margin: const EdgeInsets.only(bottom: 10),
                                      padding: const EdgeInsets.all(12),
                                      decoration: BoxDecoration(
                                        color: colores.surfaceContainerLow,
                                        borderRadius: BorderRadius.circular(12),
                                      ),
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Semantics(
                                            liveRegion: true,
                                            child: Text(
                                              SeguimientoOcularService
                                                  .instance
                                                  .estado
                                                  .value,
                                              style: const TextStyle(
                                                fontWeight: FontWeight.bold,
                                              ),
                                            ),
                                          ),
                                          const SizedBox(height: 8),
                                          ValueListenableBuilder<double>(
                                            valueListenable:
                                                SeguimientoOcularService
                                                    .instance
                                                    .progresoCalibracion,
                                            builder: (context, progreso, _) =>
                                                LinearProgressIndicator(
                                                  value: progreso,
                                                  semanticsLabel: 'Progreso de calibración de mirada',
                                                ),
                                          ),
                                          const SizedBox(height: 6),
                                          ValueListenableBuilder<double>(
                                            valueListenable:
                                                SeguimientoOcularService
                                                    .instance
                                                    .progresoCalibracion,
                                            builder: (context, progreso, _) => Text(
                                              progreso >= 1
                                                  ? 'Calibración completa.'
                                                  : 'Calibrando mirada: ${(progreso * 12).round()} de 12 muestras estables.',
                                            ),
                                          ),
                                          ValueListenableBuilder<bool>(
                                            valueListenable:
                                                SeguimientoOcularService
                                                    .instance
                                                    .parpadeoDuranteCalibracion,
                                            builder: (context, detectado, _) =>
                                                detectado
                                                ? const Text(
                                                    'Parpadeo detectado durante la calibración.',
                                                    style: TextStyle(
                                                      fontWeight:
                                                          FontWeight.bold,
                                                    ),
                                                  )
                                                : const SizedBox.shrink(),
                                          ),
                                        ],
                                      ),
                                    ),
                                  Align(
                                    alignment: Alignment.centerLeft,
                                    child: TextButton.icon(
                                      onPressed: _mostrarAyudaAccesibilidad,
                                      icon: const Icon(Icons.help_outline),
                                      label: const Text(
                                        'Cómo usar estas ayudas',
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 20),
                        if (_mensajeErrorGeneral != null) ...[
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 12,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: colores.error,
                                width: 1.2,
                              ),
                              boxShadow: [
                                BoxShadow(
                                  color: colores.error.withValues(alpha: 0.08),
                                  blurRadius: 6,
                                  offset: const Offset(0, 2),
                                ),
                              ],
                            ),
                            child: Row(
                              children: [
                                Icon(
                                  Icons.error_outline,
                                  color: colores.error,
                                  size: 20,
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Text(
                                    _mensajeErrorGeneral!,
                                    style: TextStyle(
                                      color: colores.error,
                                      fontSize: 13,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 16),
                        ],
                        TextFormField(
                          controller: _correoController,
                          focusNode: _correoFocusNode,
                          enabled: !_cargando,
                          keyboardType: TextInputType.emailAddress,
                          textInputAction: TextInputAction.next,
                          autofillHints: const [
                            AutofillHints.email,
                            AutofillHints.username,
                          ],
                          onChanged: (_) {
                            if (_mensajeErrorGeneral != null) {
                              setState(() {
                                _mensajeErrorGeneral = null;
                              });
                            }
                          },
                          decoration: const InputDecoration(
                            labelText: 'Correo electrónico',
                            hintText: 'correo@ejemplo.com',
                            prefixIcon: Icon(Icons.email_outlined),
                          ),
                        ),
                        const SizedBox(height: 22),
                        TextFormField(
                          controller: _contrasenaController,
                          focusNode: _contrasenaFocusNode,
                          enabled: !_cargando,
                          readOnly:
                              _biometriaDisponible && !_permitirContrasena,
                          obscureText: !_mostrarContrasena,
                          textInputAction: TextInputAction.done,
                          autofillHints: const [AutofillHints.password],
                          onTap: () {
                            if (_biometriaDisponible &&
                                !_permitirContrasena &&
                                !_cargando) {
                              FocusScope.of(context).unfocus();
                              _mostrarOpcionesAcceso();
                            }
                          },
                          onChanged: (_) {
                            if (_mensajeErrorGeneral != null) {
                              setState(() {
                                _mensajeErrorGeneral = null;
                              });
                            }
                          },
                          onFieldSubmitted: (_) {
                            if (!_cargando) {
                              _iniciarSesion();
                            }
                          },
                          decoration: InputDecoration(
                            labelText: 'Contraseña',
                            prefixIcon: const Icon(Icons.lock_outline),
                            suffixIcon: IconButton(
                              onPressed: _cargando
                                  ? null
                                  : () {
                                      setState(() {
                                        _mostrarContrasena =
                                            !_mostrarContrasena;
                                      });
                                    },
                              icon: Icon(
                                _mostrarContrasena
                                    ? Icons.visibility_off
                                    : Icons.visibility,
                              ),
                            ),
                          ),
                        ),
                        Align(
                          alignment: Alignment.centerRight,
                          child: TextButton(
                            focusNode: _recuperacionFocusNode,
                            onPressed: _cargando ? null : _abrirRecuperacion,
                            child: const Text('¿Olvidaste tu contraseña?'),
                          ),
                        ),
                        const SizedBox(height: 12),
                        SizedBox(
                          height: 52,
                          child: ElevatedButton(
                            focusNode: _entrarFocusNode,
                            onPressed: _cargando ? null : _iniciarSesion,
                            child: _cargando
                                ? const SizedBox(
                                    width: 24,
                                    height: 24,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: Colors.white,
                                    ),
                                  )
                                : const Text(
                                    'Entrar',
                                    style: TextStyle(
                                      fontSize: 16,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                          ),
                        ),
                        const SizedBox(height: 24),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Text(
                              '¿No tienes una cuenta?',
                              style: TextStyle(
                                color: colores.onSurfaceVariant,
                                fontSize: 14,
                              ),
                            ),
                            TextButton(
                              focusNode: _registroFocusNode,
                              onPressed: _cargando ? null : _abrirRegistro,
                              style: TextButton.styleFrom(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                ),
                              ),
                              child: const Text(
                                'Regístrate',
                                style: TextStyle(fontWeight: FontWeight.bold),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
          ValueListenableBuilder<Offset?>(
            valueListenable: SeguimientoOcularService.instance.posicionObjetivo,
            builder: (context, posicion, _) {
              if (posicion == null ||
                  !SeguimientoOcularService.instance.activo) {
                return const SizedBox.shrink();
              }
              final size = MediaQuery.sizeOf(context);
              final left = (posicion.dx * size.width - 12)
                  .clamp(0.0, size.width - 24)
                  .toDouble();
              final top = (posicion.dy * size.height - 12)
                  .clamp(0.0, size.height - 24)
                  .toDouble();
              return Positioned(
                left: left,
                top: top,
                child: IgnorePointer(
                  child: Semantics(
                    label: 'Objetivo aproximado de cámara',
                    child: Container(
                      width: 24,
                      height: 24,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: Theme.of(context).colorScheme.primaryContainer,
                        border: Border.all(
                          color: Theme.of(context).colorScheme.primary,
                          width: 2,
                        ),
                        boxShadow: const [
                          BoxShadow(color: Colors.black26, blurRadius: 4),
                        ],
                      ),
                      child: Center(
                        child: Container(
                          width: 6,
                          height: 6,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: Theme.of(context).colorScheme.primary,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}
