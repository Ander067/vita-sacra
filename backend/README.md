# Backend Vita Sacra en Windows

Desde PowerShell, inicia la API con:

```powershell
cd backend
.\start_vita_sacra.ps1
```

El lanzador valida el entorno Python existente y que el puerto 8000 esté libre,
inicia `main:app` desde `backend`, comprueba `/` y consulta
`/verificar-conexion`. No instala dependencias, no muestra `.env`, no cambia
la configuración de Flutter y no detiene procesos ajenos. Pulsa `Ctrl+C` para
detener únicamente el Uvicorn iniciado por el script. Si otra aplicación ya
usa el puerto, identifica el PID mostrado y resuélvelo manualmente.

## Conectar Android por Wi-Fi

1. Conecta el equipo y el teléfono a la misma red privada. Una reserva DHCP
   solo es necesaria si eliges fijar manualmente una URL LAN; no es necesaria
   para Flutter Run con ADB Reverse ni para el flujo Tailscale de abajo.
2. Si Windows Firewall bloquea la conexión, revisa las reglas existentes del
   perfil **Privado**. El lanzador no crea reglas ni habilita el acceso en
   redes públicas; no abras ni reenvíes el puerto 8000 desde el router.
3. Desde `vita_sacra_app`, inicia la app de desarrollo con la IP LAN indicada
   por el script (usa la IP reservada):

   ```powershell
   Set-Location ..\vita_sacra_app
   .\iniciar_flutter.ps1 -ApiBaseUrl "http://192.168.1.20:8000"
   ```

   Sustituye `192.168.1.20` por la IPv4 LAN real. Este flujo ejecuta Flutter
   Run desde el código fuente y no requiere compilar manualmente una APK
   Release. El valor por defecto `127.0.0.1` de `api_config.dart` no es una
   dirección del equipo desde Android.
4. Con Uvicorn activo, abre `http://<IPv4-LAN>:8000/` en el navegador del
   teléfono. Debe responder con el estado de la API. Si no responde, verifica
   que ambos dispositivos estén en la misma red, el perfil privado y la regla
   local de TCP 8000. Prueba el inicio de sesión desde Flutter Run.
5. Si la IP cambia, vuelve a ejecutar Flutter Run sin `-ApiBaseUrl` para usar
   ADB Reverse, o pasa la IPv4 LAN actual como override. Ninguno de estos pasos
   requiere compilar una APK.

Para desarrollo interactivo con un dispositivo detectado por ADB, el script
existente conserva su modo habitual con ADB Reverse. También puede ejecutar
Flutter Run contra la misma API LAN, sin Reverse:

```powershell
cd vita_sacra_app
.\iniciar_flutter.ps1 -ApiBaseUrl "http://192.168.1.20:8000"
```

Sustituye la dirección por la IP LAN actual. El teléfono debe estar en la
misma red Wi-Fi; este modo no cambia el comportamiento por defecto del script.

## Acceder desde otra red con Tailscale

Para usar la API desde otra Wi-Fi o datos móviles, instala Tailscale por cuenta
propia en Windows y Android e inicia sesión en **la misma tailnet**. No se
requieren cambios en el backend ni en la base de datos. No publiques ni
reenvíes el puerto 8000 en el router y no uses Tailscale Funnel. El lanzador
conserva su escucha actual en todas las interfaces para no romper el acceso
LAN; Serve ofrece el acceso remoto privado, pero el script no administra el
firewall. No debe existir una regla de entrada para el puerto 8000 en el perfil
Público ni un reenvío del puerto en el router. Si el firewall o la tailnet
bloquean Serve, no abras el puerto como alternativa.

1. Instala Tailscale desde [tailscale.com/download](https://tailscale.com/download)
   en Windows y desde [Google Play](https://play.google.com/store/apps/details?id=com.tailscale.ipn)
   en Android. Abre ambas aplicaciones, inicia sesión con la misma cuenta y
   conecta los dos dispositivos. En Android, acepta el permiso para crear la
   conexión VPN. El servidor debe permanecer encendido y conectado.
2. Comprueba en el panel de administración de Tailscale que
   [**MagicDNS**](https://tailscale.com/docs/features/magicdns) esté habilitado
   y que la tailnet permita HTTPS certificates. En Windows, deja activado el
   uso de DNS de Tailscale. MagicDNS asigna un nombre DNS estable al equipo; la
   app Android resuelve ese nombre a través del DNS del sistema mientras
   Tailscale está conectado.
3. En una terminal PowerShell, inicia la API y el acceso remoto desde el mismo
   lanzador:

   ```powershell
   Set-Location .\backend
   .\start_vita_sacra.ps1
   ```

   Si detecta Tailscale conectada y no hay rutas Serve existentes, configura
   automáticamente la ruta privada HTTPS hacia `127.0.0.1:8000` e imprime el
   FQDN MagicDNS. Si ya existe exactamente esa ruta, la reutiliza sin cambiarla.
   Si no encuentra Tailscale, está desconectada o hay configuración diferente,
   muestra una advertencia y conserva el arranque por LAN; no intenta iniciar
   sesión ni reemplazar rutas. También evita configurar Serve si detecta una
   sesión `tailscale serve` foreground, que `tailscale serve status --json`
   puede omitir; si no puede inspeccionar los procesos, no cambia Serve. Para
   revisar el estado manualmente puedes usar `tailscale status` y
   `tailscale serve status`. Si PowerShell no encuentra el
   CLI, prueba `& "$env:ProgramFiles\Tailscale\tailscale.exe" status`.
4. En otra PowerShell, ejecuta el lanzador de desarrollo Flutter:

   ```powershell
   Set-Location .\vita_sacra_app
   .\iniciar_flutter.ps1
   ```

   Si detecta Tailscale conectada y la ruta privada de Vita Sacra activa,
   `iniciar_flutter.ps1` toma automáticamente el FQDN HTTPS; no necesita
   recompilar por cambiar de Wi-Fi o a datos móviles. También puedes pasar una
   URL explícita con `.\iniciar_flutter.ps1 -ApiBaseUrl "https://<FQDN-MagicDNS>"`
   para omitir la detección. La URL explícita permanece fija en esa sesión de
   Flutter Run. Sin Tailscale/Serve válido, el script conserva el fallback
   existente de ADB Reverse para desarrollo local.
5. Con el teléfono conectado a Tailscale y usando otra red, abre el FQDN
   impreso por el lanzador de backend seguido de `/` o `/docs` para verificar.
   La app y el servidor solo se comunican mientras el equipo está encendido,
   este lanzador mantiene Uvicorn/Serve activos, Android tiene Tailscale
   conectado y las reglas de acceso de la tailnet permiten la conexión. Al
   detener normalmente el lanzador con `Ctrl+C`, se retira la ruta Serve que
   ese proceso creó; una ruta previa que solo reutilizó permanece intacta.

`iniciar_flutter.ps1` ejecuta la app desde el código fuente para desarrollo y
actualizaciones; no es necesario construir manualmente una APK Release para
probar cambios con Flutter Run. Una APK Release ya instalada conserva la URL
`API_BASE_URL` que se incluyó al crear esa versión y el script no puede cambiar
su configuración ni actualizar su código.

Si el hostname no resuelve, confirma que MagicDNS y el DNS de Tailscale estén
activos, vuelve a conectar Tailscale en Android y prueba el FQDN completo.
Si `iniciar_flutter.ps1` elige ADB Reverse, comprueba que la salida de
`tailscale status` esté conectada y que `tailscale serve status` muestre la
ruta HTTPS a `http://127.0.0.1:8000`; ejecuta de nuevo primero el lanzador del
backend. El parámetro `-ApiBaseUrl` explícito siempre prevalece sobre la
detección automática.
Si el lanzador reporta una configuración Serve distinta, inspecciónala con
`tailscale serve status`; resuelve manualmente el conflicto y vuelve a ejecutar
el lanzador. No uses `tailscale serve reset`: borraría toda la configuración.
Un firewall local o una política de la tailnet todavía puede bloquear el
tráfico; este flujo no crea reglas de firewall ni abre el puerto 8000 a Internet
por Tailscale. El listener LAN existente sigue sujeto a reglas locales y del
router; no permitas el perfil Público ni reenvíes el puerto. No uses Funnel
como alternativa. Tailscale Serve requiere HTTPS habilitado en la tailnet.

Al detener el backend con `Ctrl+C`, se libera el puerto y se retira la ruta
Tailscale Serve creada por este proceso. No se requieren cambios SQL ni
reinstalaciones de APK para este flujo de desarrollo.
