PRUEBA DE CARGA DEL SERVICIO DE LOGIN - EJERCICIO 1

Esta prueba envía 20 peticiones por segundo a POST /auth/login de
fakestoreapi.com durante 120 segundos, después de un ramp-up de 20 segundos.
Los usuarios se leen de data/users.csv. Cada respuesta debe cumplir tres
condiciones: código HTTP 2xx, token presente y tiempo máximo de 1,5 s. La
tasa de error permitida es menor al 3 %.

REQUISITOS
- Apache JMeter 5.6.3
- Java 18 (JDK o JRE)
- Plugin Custom Thread Groups (jpgc-casutg) 2.10
- PowerShell 7.7.1

ANTES DE EJECUTAR
1. Verificar Java:
   java -version

2. Descargar Apache JMeter 5.6.3, descomprimirlo y definir JMETER_HOME:
   $env:JMETER_HOME = "C:\ruta\apache-jmeter-5.6.3"

3. Abrir %JMETER_HOME%\bin\jmeter.bat, ir a Options > Plugins Manager,
   buscar "Custom Thread Groups", instalarlo y reiniciar JMeter. Debe
   aparecer "jp@gc - Arrivals Thread Group".

4. Verificar que JMeter arranque:
   & "$env:JMETER_HOME\bin\jmeter.bat" --version

EJECUCIÓN
Desde la raíz del proyecto:
   pwsh -File .\scripts\run-test.ps1

El script ejecuta JMeter en modo consola y deja estos archivos:
   results/login-load-test.jtl
   results/summary.json
   reports/html/index.html

Al terminar valida los umbrales y devuelve 0 si se cumplen o 1 si alguno falla.
Si quieres cambiar la carga:
   pwsh -File .\scripts\run-test.ps1 -Tps 20 -RampUp 20 -Hold 120

En Linux o macOS:
   export JMETER_HOME=/ruta/apache-jmeter-5.6.3
   ./scripts/run-test.sh

VALIDACIÓN MANUAL
   pwsh -File .\scripts\validate-results.ps1 -ResultsFile results\login-load-test.jtl -RampUpSeconds 20

ARCHIVOS
   login-load-test.jmx           Plan de prueba
   data/users.csv                Usuarios de prueba
   config/user.properties        Configuración de la salida
   scripts/run-test.ps1          Ejecución y validación
   scripts/validate-results.ps1  Cálculo de métricas
   scripts/run-test.sh           Alternativa para Linux/macOS
   results/                      Resultados de la ejecución
   reports/html/                 Reporte HTML
   conclusiones.txt              Hallazgos y conclusiones

