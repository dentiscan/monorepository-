# Conjunto Mínimo de Demostración en Nube — DentiScan V10

## Política de Aislamiento de Datos y Privacidad
1. **No se copia `dentiscan_db` completo hacia AWS** para evitar migrar registros históricos inconsistentes (92 filas sin imagen física en disco entre `2026-10-24` y `2026-10-26`) ni exponer datos personales en demostraciones públicas o temporales.
2. **Solo cuentas sintéticas de demostración:** `seed_cloud_demo.py` crea una clínica, un odontólogo y un paciente 100% ficticios usando las Sagas reales (`POST /api/v1/registration/dentist` y `/patient`) y contraseñas efímeras/ambientales nunca guardadas en Git.
3. **Imágenes autorizadas no-Test:**
   - `sample_images/demo_pano_nontest_01.jpg` (`H02_067310a32e78.jpg`, partición limpia no-Test `h02_nontest_cache`).
   - `sample_images/demo_pano_nontest_02.jpg` (`H02_a22f17ee0617.jpg`, partición limpia no-Test `h02_nontest_cache`).
   - `sample_images/demo_intraoral_anon_01.png` (`anon_intra_511b606d6117011f_f09e9f5c.png`, imagen intraoral anonimizada sin PII).
4. **Prohibición estricta:** Ningún conjunto de evaluación final (Test) se utiliza para demos ni benchmarks.
