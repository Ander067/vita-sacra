import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'config/app_theme.dart';
import 'services/seguimiento_ocular_service.dart';
import 'views/splash_view.dart';

const String _claveTemaPreferido = 'vita_sacra_theme_mode';
const String _claveTemaDaltonico = 'vita_sacra_theme_daltonico';
const String _claveAltoContraste = 'vita_sacra_alto_contraste';
const String _claveTamanoTexto = 'vita_sacra_tamano_texto';
const String _claveLecturaVoz = 'vita_sacra_lectura_voz';
const String _claveComandosVoz = 'vita_sacra_comandos_voz';
const String _claveGestos = 'vita_sacra_gestos';
const String _claveConsentimientoCamara = 'vita_sacra_consentimiento_camara';
const List<double> _factoresTextoDisponibles = [1.0, 1.18, 1.35];

// Punto de entrada de la aplicacion.
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  final SharedPreferences preferencias = await SharedPreferences.getInstance();

  runApp(VitaSacraApp(preferencias: preferencias));
}

// Widget principal de Vita Sacra.
class VitaSacraApp extends StatefulWidget {
  const VitaSacraApp({super.key, this.preferencias});

  final SharedPreferences? preferencias;

  // Obtener el estado principal de la aplicacion.
  static VitaSacraAppState? of(BuildContext context) {
    return context.findAncestorStateOfType<VitaSacraAppState>();
  }

  @override
  State<VitaSacraApp> createState() => VitaSacraAppState();
}

// Estado principal de la aplicacion.
class VitaSacraAppState extends State<VitaSacraApp> {
  late ThemeMode _temaActual;
  bool _temaDaltonico = false;
  bool _altoContraste = false;
  double _factorTexto = 1.0;
  bool _lecturaVoz = false;
  bool _comandosVozHabilitados = false;
  bool _gestosHabilitados = false;
  bool _consentimientoCamara = false;
  bool _objetivoGestualSeleccionado = false;
  String? _usuarioPreferenciasId;
  int _revisionCambioTexto = 0;
  Future<void> _colaGuardadoTexto = Future<void>.value();
  final GlobalKey<NavigatorState> _navigatorKey = GlobalKey<NavigatorState>();

  // Consultar el tema seleccionado.
  ThemeMode get temaActual => _temaActual;
  bool get temaDaltonico => _temaDaltonico;
  bool get altoContraste => _altoContraste;
  double get factorTexto => _factorTexto;
  bool get lecturaVoz => _lecturaVoz;
  bool get comandosVozHabilitados => _comandosVozHabilitados;
  bool get gestosHabilitados => _gestosHabilitados;
  bool get consentimientoCamara => _consentimientoCamara;
  bool get objetivoGestualSeleccionado => _objetivoGestualSeleccionado;

  @override
  void initState() {
    super.initState();
    _temaActual = _leerTemaGuardado();
    _temaDaltonico = widget.preferencias?.getBool(_claveTemaDaltonico) ?? false;
    _altoContraste = widget.preferencias?.getBool(_claveAltoContraste) ?? false;
    _factorTexto = _normalizarFactorTexto(
      widget.preferencias?.getDouble(_claveTamanoTexto),
    );
    _lecturaVoz = widget.preferencias?.getBool(_claveLecturaVoz) ?? false;
    _comandosVozHabilitados =
        widget.preferencias?.getBool(_claveComandosVoz) ?? false;
    _gestosHabilitados = widget.preferencias?.getBool(_claveGestos) ?? false;
    _consentimientoCamara =
        widget.preferencias?.getBool(_claveConsentimientoCamara) ?? false;
    _configurarControlesGestuales();
  }

  String _claveUsuario(String clave, String usuario) =>
      '${clave}_${_identificadorPreferencias(usuario)}';

  String _identificadorPreferencias(String usuario) {
    var hash = 0xcbf29ce484222325;
    for (final unidad in usuario.trim().toLowerCase().codeUnits) {
      hash = ((hash ^ unidad) * 0x100000001b3) & 0xFFFFFFFFFFFFFFFF;
    }
    return hash.toRadixString(16);
  }

  Future<void> cambiarUsuarioPreferencias(String? usuario) async {
    final identidad = usuario?.trim().toLowerCase();
    final nuevaIdentidad = identidad == null || identidad.isEmpty
        ? null
        : identidad;
    if (_usuarioPreferenciasId == nuevaIdentidad) return;
    _revisionCambioTexto++;

    final preferencias = widget.preferencias;
    if (nuevaIdentidad == null) {
      final tema = preferencias?.getString(_claveTemaPreferido);
      if (!mounted) return;
      setState(() {
        _usuarioPreferenciasId = null;
        _temaActual = tema == 'light'
            ? ThemeMode.light
            : tema == 'dark'
            ? ThemeMode.dark
            : ThemeMode.system;
        _temaDaltonico = preferencias?.getBool(_claveTemaDaltonico) ?? false;
        _altoContraste = preferencias?.getBool(_claveAltoContraste) ?? false;
        _factorTexto = _normalizarFactorTexto(
          preferencias?.getDouble(_claveTamanoTexto),
        );
        _lecturaVoz = preferencias?.getBool(_claveLecturaVoz) ?? false;
        _comandosVozHabilitados =
            preferencias?.getBool(_claveComandosVoz) ?? false;
        _gestosHabilitados = preferencias?.getBool(_claveGestos) ?? false;
        _consentimientoCamara =
            preferencias?.getBool(_claveConsentimientoCamara) ?? false;
      });
      await SeguimientoOcularService.instance.detener();
      return;
    }

    final puedeMigrarPreferenciasInvitado = _usuarioPreferenciasId == null;
    final guestTheme = _temaActual.name;
    final guestDaltonico = _temaDaltonico;
    final guestContraste = _altoContraste;
    final guestTexto = _factorTexto;
    final guestLectura = _lecturaVoz;
    final guestComandos = _comandosVozHabilitados;
    final guestGestos = _gestosHabilitados;
    final guestConsentimientoCamara = _consentimientoCamara;
    String clave(String key) => _claveUsuario(key, nuevaIdentidad);
    const clavesPreferencias = [
      _claveTemaPreferido,
      _claveTemaDaltonico,
      _claveAltoContraste,
      _claveTamanoTexto,
      _claveLecturaVoz,
      _claveComandosVoz,
      _claveGestos,
      _claveConsentimientoCamara,
    ];
    final tienePreferenciasDeCuenta =
        preferencias != null &&
        clavesPreferencias.any(
          (clavePreferencia) =>
              preferencias.containsKey(clave(clavePreferencia)),
        );
    final copiarPreferenciasInvitado =
        puedeMigrarPreferenciasInvitado && !tienePreferenciasDeCuenta;

    if (preferencias != null && copiarPreferenciasInvitado) {
      final valoresInvitado = <String, Object>{
        _claveTemaPreferido: guestTheme,
        _claveTemaDaltonico: guestDaltonico,
        _claveAltoContraste: guestContraste,
        _claveTamanoTexto: guestTexto,
        _claveLecturaVoz: guestLectura,
        _claveComandosVoz: guestComandos,
        _claveGestos: guestGestos,
        _claveConsentimientoCamara: guestConsentimientoCamara,
      };
      for (final entrada in valoresInvitado.entries) {
        final destino = clave(entrada.key);
        if (preferencias.containsKey(destino)) continue;
        switch (entrada.value) {
          case String valor:
            await preferencias.setString(destino, valor);
          case bool valor:
            await preferencias.setBool(destino, valor);
          case double valor:
            await preferencias.setDouble(destino, valor);
        }
      }
    }

    if (!mounted) return;
    setState(() {
      _usuarioPreferenciasId = nuevaIdentidad;
      final tema =
          preferencias?.getString(clave(_claveTemaPreferido)) ??
          (copiarPreferenciasInvitado ? guestTheme : null);
      _temaActual = tema == 'light'
          ? ThemeMode.light
          : tema == 'dark'
          ? ThemeMode.dark
          : ThemeMode.system;
      _temaDaltonico =
          preferencias?.getBool(clave(_claveTemaDaltonico)) ??
          (copiarPreferenciasInvitado ? guestDaltonico : false);
      _altoContraste =
          preferencias?.getBool(clave(_claveAltoContraste)) ??
          (copiarPreferenciasInvitado ? guestContraste : false);
      _factorTexto = _normalizarFactorTexto(
        preferencias?.getDouble(clave(_claveTamanoTexto)) ??
            (copiarPreferenciasInvitado ? guestTexto : null),
      );
      _lecturaVoz =
          preferencias?.getBool(clave(_claveLecturaVoz)) ??
          (copiarPreferenciasInvitado ? guestLectura : false);
      _comandosVozHabilitados =
          preferencias?.getBool(clave(_claveComandosVoz)) ??
          (copiarPreferenciasInvitado ? guestComandos : false);
      _gestosHabilitados =
          preferencias?.getBool(clave(_claveGestos)) ??
          (copiarPreferenciasInvitado ? guestGestos : false);
      _consentimientoCamara =
          preferencias?.getBool(clave(_claveConsentimientoCamara)) ??
          (copiarPreferenciasInvitado ? guestConsentimientoCamara : false);
    });

    final seguimiento = SeguimientoOcularService.instance;
    if (_gestosHabilitados && _consentimientoCamara) {
      await seguimiento.activar();
    } else if (seguimiento.activo || seguimiento.pausado) {
      await seguimiento.detener();
    }
  }

  String _claveActual(String clave) {
    final usuario = _usuarioPreferenciasId;
    return usuario == null ? clave : _claveUsuario(clave, usuario);
  }

  double _normalizarFactorTexto(double? factor) =>
      _factoresTextoDisponibles.contains(factor) ? factor! : 1.0;

  ThemeMode _leerTemaGuardado() {
    final String? temaGuardado = widget.preferencias?.getString(
      _claveTemaPreferido,
    );

    switch (temaGuardado) {
      case 'light':
        return ThemeMode.light;
      case 'dark':
        return ThemeMode.dark;
      case 'system':
      default:
        return ThemeMode.system;
    }
  }

  // Cambiar y guardar el tema de toda la aplicacion.
  Future<void> cambiarTema(ThemeMode tema) async {
    if (_temaActual == tema) {
      return;
    }

    final SharedPreferences? preferencias = widget.preferencias;

    if (preferencias != null) {
      final bool guardado = await preferencias.setString(
        _claveActual(_claveTemaPreferido),
        tema.name,
      );

      if (!guardado) {
        throw StateError('No fue posible guardar la preferencia del tema.');
      }
    }

    if (!mounted) {
      return;
    }

    setState(() {
      _temaActual = tema;
    });
  }

  Future<void> cambiarTemaDaltonico(bool activo) async {
    await widget.preferencias?.setBool(
      _claveActual(_claveTemaDaltonico),
      activo,
    );
    if (!mounted) return;
    setState(() => _temaDaltonico = activo);
  }

  Future<void> cambiarAltoContraste(bool activo) async {
    await widget.preferencias?.setBool(
      _claveActual(_claveAltoContraste),
      activo,
    );
    if (!mounted) return;
    setState(() => _altoContraste = activo);
  }

  Future<void> cambiarTamanoTexto(double factor) async {
    if (!_factoresTextoDisponibles.contains(factor)) {
      throw ArgumentError.value(factor, 'factor', 'Factor de texto no válido.');
    }

    if (_factorTexto == factor) return;

    final int revision = ++_revisionCambioTexto;
    final double factorAnterior = _factorTexto;
    if (mounted) setState(() => _factorTexto = factor);

    final preferencias = widget.preferencias;
    if (preferencias == null) return;

    final String clave = _claveActual(_claveTamanoTexto);
    final Future<void> guardado = _colaGuardadoTexto.then((_) async {
      final bool guardado = await preferencias.setDouble(clave, factor);
      if (!guardado) {
        throw StateError('No fue posible guardar el tamaño de letra.');
      }
    });
    _colaGuardadoTexto = guardado.then<void>(
      (_) {},
      onError: (Object error, StackTrace stackTrace) {},
    );

    try {
      await guardado;
    } catch (_) {
      if (mounted && revision == _revisionCambioTexto) {
        setState(() => _factorTexto = factorAnterior);
      }
      rethrow;
    }
  }

  Future<void> cambiarLecturaVoz(bool activa) async {
    await widget.preferencias?.setBool(_claveActual(_claveLecturaVoz), activa);
    if (!mounted) return;
    setState(() => _lecturaVoz = activa);
  }

  Future<void> cambiarComandosVoz(bool activos) async {
    await widget.preferencias?.setBool(
      _claveActual(_claveComandosVoz),
      activos,
    );
    if (!mounted) return;
    setState(() => _comandosVozHabilitados = activos);
  }

  Future<void> cambiarGestosHabilitados(bool activos) async {
    await widget.preferencias?.setBool(_claveActual(_claveGestos), activos);
    if (!mounted) return;
    setState(() => _gestosHabilitados = activos);
    final seguimiento = SeguimientoOcularService.instance;
    if (!activos) {
      await seguimiento.detener();
    } else if (_consentimientoCamara &&
        !seguimiento.activo &&
        !seguimiento.pausado) {
      await seguimiento.activar();
    }
  }

  Future<void> cambiarConsentimientoCamara(bool aceptado) async {
    await widget.preferencias?.setBool(
      _claveActual(_claveConsentimientoCamara),
      aceptado,
    );
    if (!mounted) return;
    setState(() => _consentimientoCamara = aceptado);
    if (!aceptado) {
      await SeguimientoOcularService.instance.detener();
    } else if (_gestosHabilitados &&
        !SeguimientoOcularService.instance.activo &&
        !SeguimientoOcularService.instance.pausado) {
      await SeguimientoOcularService.instance.activar();
    }
  }

  void _configurarControlesGestuales() {
    final seguimiento = SeguimientoOcularService.instance;
    seguimiento.onTargetMove = (direccion) {
      final context = FocusManager.instance.primaryFocus?.context;
      if (context == null) return;
      final scope = FocusScope.of(context);
      if (direccion == DireccionObjetivo.derecha ||
          direccion == DireccionObjetivo.abajo) {
        scope.nextFocus();
      } else {
        scope.previousFocus();
      }
      _actualizarSeleccionGestual(false);
    };
    seguimiento.onDoubleBlink = () {
      if (FocusManager.instance.primaryFocus?.context == null) {
        seguimiento.estado.value = 'No hay un control enfocado. Mueve el rostro para cambiar el objetivo.';
        return;
      }
      _actualizarSeleccionGestual(true);
      seguimiento.estado.value = 'Objetivo seleccionado. Asiente para confirmar o niega para cancelar.';
    };
    seguimiento.onNodConfirm = () {
      final context = FocusManager.instance.primaryFocus?.context;
      if (!_objetivoGestualSeleccionado) {
        seguimiento.estado.value =
            'Primero haz dos parpadeos para seleccionar un control.';
        return;
      }
      if (context == null) {
        seguimiento.estado.value =
            'No hay un control enfocado que se pueda confirmar.';
        return;
      }
      Actions.maybeInvoke(context, const ActivateIntent());
      _actualizarSeleccionGestual(false);
      seguimiento.estado.value =
          'Confirmación enviada al control seleccionado.';
    };
    seguimiento.onShakeCancel = () {
      if (_objetivoGestualSeleccionado) {
        _actualizarSeleccionGestual(false);
        seguimiento.estado.value = 'Selección cancelada.';
        return;
      }
      _navigatorKey.currentState?.maybePop();
    };
  }

  void _actualizarSeleccionGestual(bool seleccionado) {
    if (!mounted || _objetivoGestualSeleccionado == seleccionado) return;
    setState(() => _objetivoGestualSeleccionado = seleccionado);
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      navigatorKey: _navigatorKey,
      title: 'Vita Sacra',
      debugShowCheckedModeBanner: false,
      theme: _temaDaltonico
          ? AppTheme.temaDaltonicoClaro(altoContraste: _altoContraste)
          : (_altoContraste
                ? AppTheme.temaClaroAltoContraste
                : AppTheme.temaClaro),
      darkTheme: _temaDaltonico
          ? AppTheme.temaDaltonicoOscuro(altoContraste: _altoContraste)
          : (_altoContraste
                ? AppTheme.temaOscuroAltoContraste
                : AppTheme.temaOscuro),
      themeMode: _temaActual,
      builder: (context, child) {
        return MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(_factorTexto)),
          child: Stack(
            fit: StackFit.expand,
            children: [
              child ?? const SizedBox.shrink(),
              ValueListenableBuilder<Offset?>(
                valueListenable:
                    SeguimientoOcularService.instance.posicionObjetivo,
                builder: (context, posicion, _) {
                  if (posicion == null ||
                      !SeguimientoOcularService.instance.activo) {
                    return const SizedBox.shrink();
                  }
                  final size = MediaQuery.sizeOf(context);
                  return Positioned(
                    left: (posicion.dx * size.width - 14)
                        .clamp(0.0, size.width - 28)
                        .toDouble(),
                    top: (posicion.dy * size.height - 14)
                        .clamp(0.0, size.height - 28)
                        .toDouble(),
                    child: IgnorePointer(
                      child: Semantics(
                        label: 'Puntero aproximado de seguimiento facial',
                        child: Container(
                          width: 28,
                          height: 28,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: Theme.of(context)
                                .colorScheme
                                .primaryContainer,
                            border: Border.all(
                              color: Theme.of(context).colorScheme.primary,
                              width: 3,
                            ),
                            boxShadow: const [
                              BoxShadow(color: Colors.black38, blurRadius: 6),
                            ],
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
      },
      home: const SplashView(),
    );
  }
}
