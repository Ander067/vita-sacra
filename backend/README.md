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

1. Conecta el equipo y el teléfono a la misma red privada. En el router,
   reserva una dirección DHCP para el equipo usando la MAC e interfaz que
   muestra el lanzador; la reserva evita que cambie la IP que queda grabada en
   el APK.
2. Si Windows Firewall bloquea la conexión, permite Python o TCP 8000 solo en
   el perfil **Privado**. El lanzador no crea reglas ni habilita el acceso en
   redes públicas.
3. Desde `vita_sacra_app`, compila con la IP LAN indicada por el script (usa
   la IP reservada):

   ```powershell
   flutter build apk --release --dart-define="API_BASE_URL=http://192.168.1.20:8000"
   ```

   Sustituye `192.168.1.20` por la IPv4 LAN real. El valor por defecto de
   `api_config.dart` y el `127.0.0.1` usado por `iniciar_flutter.ps1` no son
   direcciones del equipo desde Android; este flujo Wi-Fi no requiere ADB
   Reverse.
4. Con Uvicorn activo, abre `http://<IPv4-LAN>:8000/` en el navegador del
   teléfono. Debe responder con el estado de la API. Si no responde, verifica
   que ambos dispositivos estén en la misma red, el perfil privado y la regla
   local de TCP 8000. Después instala el APK y prueba el inicio de sesión.
5. Si la IP cambia, el lanzador lo informa sin reiniciar el servidor. Actualiza
   la reserva DHCP y recompila el APK solo si la dirección fijada cambió.

Para desarrollo interactivo con un dispositivo detectado por ADB, el script
existente conserva su modo habitual con ADB Reverse. También puede ejecutar
Flutter Run contra la misma API LAN, sin Reverse:

```powershell
cd vita_sacra_app
.\iniciar_flutter.ps1 -ApiBaseUrl "http://192.168.1.20:8000"
```

Sustituye la dirección por la IP LAN actual. El teléfono debe estar en la
misma red Wi-Fi; este modo no cambia el comportamiento por defecto del script.

Para revertir, reinstala el APK anterior o recompila con el valor anterior de
`API_BASE_URL`; no se requiere revertir una migración de base de datos. El
servidor se detiene con `Ctrl+C`.
