# DentiScan — Guía de Recuperación y Reproducibilidad desde Clonación Limpia

Ninguno de los tres repositorios públicos de DentiScan (`monorepository-`, `backend`, `frontend`) contiene contraseñas reales, archivos `.env` productivos, llaves de firma Android (`*.jks`/`key.properties`), configuraciones locales de Firebase (`google-services.json`, `firebase_options.dart`), imágenes clínicas DICOM ni pesos entrenados (`*.pt`/`*.pth`).

## 1. Variables de Entorno Seguras
1. En el directorio raíz (`monorepository-` o `backend`):
   - Para entorno local: copiar `.env.example` a `.env.local` y completar contraseñas fuertes generadas localmente (p. ej. desde KeePassXC).
   - Para pruebas QA aisladas (`puerto 8005` / PostgreSQL `:5433`): copiar `.env.test.example` a `.env.test` y exportar `DENTISCAN_TEST_ENV=isolated_qa`.
   - Para AWS EC2 Cloud: copiar `deploy/aws/.env.cloud.example` a `deploy/aws/.env.cloud` siguiendo `deploy/aws/docs/RUNBOOK_DESPLIEGUE_COMPLETO_V14.md`.

## 2. Regeneración de Configuraciones Firebase (Flutter)
Los archivos `frontend/android/app/google-services.json` y `frontend/lib/firebase_options.dart` (en `frontend/` como `android/app/google-services.json` y `lib/firebase_options.dart`) están excluidos intencionalmente:
1. Iniciar sesión en Firebase CLI y FlutterFire CLI con una cuenta autorizada de tu proyecto Firebase:
   ```bash
   firebase login
   dart pub global activate flutterfire_cli
   ```
2. Ejecutar dentro de la raíz del proyecto Flutter:
   ```bash
   flutterfire configure --project=<TU_FIREBASE_PROJECT_ID> --out=lib/firebase_options.dart --platforms=android
   ```
3. Descargar `google-services.json` desde *Firebase Console > Project Settings > Android App* (`com.dentiscan.frontend`) y guardarlo en `android/app/google-services.json`.
4. (Opcional APK release) Crear `android/key.properties` apuntando al keystore local generado fuera de Git.

## 3. Obtención Autorizada y Verificación de los 5 Checkpoints Oficiales (`125.01 MiB`)
Los pesos entrenados y manifiestos de evaluación se distribuyen exclusivamente fuera de GitHub por tamaño y licencia de datasets:
- Solicitar acceso autorizado al paquete de checkpoints (`official_packages/`) al responsable del proyecto (`dentiscan` / bóveda académica autorizada).
- Ubicarlos localmente bajo `backend/ai_service/official_packages/` respetando las rutas del manifiesto `deploy/aws/docs/RUNBOOK_DESPLIEGUE_COMPLETO_V14.md`.
- Verificar integridad SHA-256 antes de ejecutar inferencia CPU/GPU o transferir por SCP a EC2:
  ```bash
  bash deploy/aws/scripts/transfer_and_verify_models.sh --dry-run
  ```
- Aviso de licencias: **Ultralytics YOLO11** se rige por licencia **AGPL-3.0**; PyTorch, Attention U-Net, EfficientNet-B0 y demás dependencias mantienen sus licencias originales declaradas.
