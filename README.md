# Prueba de carga del servicio de login

Este proyecto contiene una prueba de carga para `POST /auth/login` de Fake Store API, configurada con Apache JMeter. La idea es mantener un ritmo de 20 peticiones por segundo y revisar tres cosas: que el login responda correctamente, que incluya un token y que no tarde más de 1,5 segundos.

## Requisitos

- Apache JMeter 5.6.3
- Java 18
- Plugin **Custom Thread Groups** 2.10 para JMeter (incluye `Arrivals Thread Group`)
- PowerShell 7.7.1 para los scripts `.ps1`

El plan usa un modelo de llegadas abierto: intenta iniciar las peticiones al ritmo configurado, aunque algunas respuestas tarden más. Los usuarios de prueba están en `data/users.csv` y se reutilizan durante la prueba.

## Preparación

1. Instala Java 18 y Apache JMeter 5.6.3.
2. Define `JMETER_HOME` con la ruta donde descomprimiste JMeter. En PowerShell, por ejemplo:

   ```powershell
   $env:JMETER_HOME = 'C:\ruta\apache-jmeter-5.6.3'
   ```

3. Abre el administrador de plugins de JMeter, instala **Custom Thread Groups** 2.10 y confirma que esté disponible `jp@gc - Arrivals Thread Group`.
4. Comprueba la instalación:

   ```powershell
   & "$env:JMETER_HOME\bin\jmeter.bat" --version
   ```

## Ejecutar la prueba

Desde la carpeta raíz del proyecto, ejecuta:

```powershell
pwsh -File .\scripts\run-test.ps1
```

La configuración predeterminada aplica 20 segundos de subida gradual y luego mantiene la carga durante 120 segundos. Al terminar, el script valida los umbrales y devuelve un código de salida: `0` si todos pasan y `1` si alguno falla.

Para cambiar la duración o el ritmo, puedes pasar parámetros al script. Por ejemplo, esta variante conserva 20 peticiones por segundo y reduce la fase sostenida a 60 segundos:

```powershell
pwsh -File .\scripts\run-test.ps1 -Tps 20 -RampUp 20 -Hold 60
```

En Linux o macOS se puede usar `scripts/run-test.sh`, con `JMETER_HOME` definido previamente.

## Validar un resultado existente

Para analizar un JTL sin iniciar otra prueba:

```powershell
pwsh -File .\scripts\validate-results.ps1 `
  -ResultsFile .\results\login-load-test.jtl `
  -RampUpSeconds 20
```

La validación compara el throughput estable con un mínimo de 20 peticiones por segundo, el tiempo máximo con 1.500 ms y la tasa de error con un límite inferior al 3 %. También muestra percentiles como referencia.

## Archivos de resultados

- `results/login-load-test.jtl`: muestras individuales de JMeter.
- `results/summary.json`: resumen calculado por el script de validación.
- `reports/html/index.html`: dashboard HTML de JMeter, con estadísticas y gráficas.
- `conclusiones.txt`: hallazgos y conclusión de la ejecución registrada.


## Ejecución registrada

Los archivos incluidos reflejan una ejecución de 2.620 peticiones. El throughput durante la fase estable fue de 20,01 peticiones por segundo y la tasa de error fue de 0,27 %. Sin embargo, siete peticiones superaron los 1.500 ms; el máximo fue de 2.258 ms. Por ese motivo, la ejecución registrada **no cumple el criterio de tiempo máximo**, aunque sí cumple los criterios de throughput y tasa de error.

Los resultados guardados son evidencia de esa ejecución concreta; una nueva ejecución puede producir valores diferentes, especialmente porque el servicio probado es externo y la latencia también depende de la red.
