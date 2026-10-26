# HU0002 — Historia y criterios originales del Excel

**Rol:** Odontólogo

**Necesidad:** registrar mi identificación COP y los datos de mi clínica.

**Finalidad:** obtener una cuenta profesional y activar mi plan de prueba.

**Fuente:** `docs/historias_usuario/TP202620055_Historias_de_Usuario_y_Criterios_de_Aceptacion_v1.0.xlsx`, hoja `HIstoria de Usuario`, filas 8–11.

> Los cuatro criterios que siguen reproducen los campos de origen sin modificar su significado.

## Escenario 1: Registro exitoso

- **Contexto:** Dado que el odontólogo completa sus datos personales, COP, clínica y credenciales
- **Evento:** Cuando crea su cuenta
- **Resultado esperado:** Entonces el sistema registra el perfil profesional y activa el periodo de prueba configurado.

## Escenario 2: Validación COP

- **Contexto:** Dado que el odontólogo ingresa un COP con formato inválido o incompleto
- **Evento:** Cuando intenta registrarse
- **Resultado esperado:** Entonces el sistema bloquea el envío y muestra el campo que debe corregir.

## Escenario 3: Datos de clínica

- **Contexto:** Dado que la cuenta profesional se crea
- **Evento:** Cuando registra nombre, dirección, ubicación en mapa y horario de atención
- **Resultado esperado:** Entonces la información queda asociada a su clínica.

## Escenario 4: Acceso posterior

- **Contexto:** Dado que el registro finaliza correctamente
- **Evento:** Cuando el odontólogo ingresa a la aplicación
- **Resultado esperado:** Entonces accede al dashboard profesional con las funciones habilitadas según su plan.

## Campos visibles en Figma O-015

Nombre completo; número de colegiatura (COP); nombre de clínica; ubicación de clínica; selector en mapa; horario de atención; correo electrónico; contraseña; archivo de credenciales profesionales (PDF o JPG, máximo 5 MB); botón crear cuenta.

**Advertencias de implementación:** el mockup contiene valores de ejemplo, no datos reales. La validación de formato COP no significa verificación de vigencia frente al Colegio Odontológico del Perú. Confirmar la regla del periodo de prueba antes de codificar.
