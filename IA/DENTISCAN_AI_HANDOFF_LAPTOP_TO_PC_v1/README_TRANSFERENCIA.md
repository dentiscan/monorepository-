# INSTRUCCIONES DE TRANSFERENCIA: LAPTOP A PC OFICIAL (DENTISCAN)

> **Paquete:** `DENTISCAN_AI_HANDOFF_LAPTOP_TO_PC_v1`  
> **Origen:** Laptop de Entrenamiento (`D:\Users\bruce\Downloads\Entrenamiento PANORAMICA`)  
> **Destino:** PC Oficial de Desarrollo (`C:\Project\Proyecto_de_tesis_TP1`)

---

## 1. PASO A PASO PARA LA MIGRACIÓN FÍSICA

1. **Localizar el archivo ZIP generado en esta laptop:**
   - Ruta: `D:\Users\bruce\Downloads\Entrenamiento PANORAMICA\DENTISCAN_AI_HANDOFF_LAPTOP_TO_PC_v1.zip`
   - Archivo de hash: `DENTISCAN_AI_HANDOFF_LAPTOP_TO_PC_v1.zip.sha256`

2. **Copiar a un medio de almacenamiento portátil:**
   - Copiar `DENTISCAN_AI_HANDOFF_LAPTOP_TO_PC_v1.zip` en una memoria USB o disco externo.
   - Alternativamente, transferir por red local (LAN), Google Drive institucional o OneDrive.

3. **Verificar el hash en la PC antes de descomprimir (Windows PowerShell):**
   ```powershell
   Get-FileHash -Path "DENTISCAN_AI_HANDOFF_LAPTOP_TO_PC_v1.zip" -Algorithm SHA256
   ```
   *Comparar la salida con el contenido de `DENTISCAN_AI_HANDOFF_LAPTOP_TO_PC_v1.zip.sha256`.*

4. **Descomprimir en la PC:**
   - Se puede extraer en una carpeta temporal o directamente en la raíz de su proyecto:
   ```powershell
   Expand-Archive -Path "DENTISCAN_AI_HANDOFF_LAPTOP_TO_PC_v1.zip" -DestinationPath "C:\Project\Proyecto_de_tesis_TP1\ai_handoff"
   ```

5. **Ejecutar la verificación automática en la PC:**
   ```powershell
   cd C:\Project\Proyecto_de_tesis_TP1\ai_handoff\DENTISCAN_AI_HANDOFF_LAPTOP_TO_PC_v1
   python scripts\verify_pc_installation.py
   ```

---

## 2. QUÉ HACER CON EL OTRO CHAT DE ANTIGRAVITY EN LA PC

1. Abra su IDE en la PC con el proyecto oficial `C:\Project\Proyecto_de_tesis_TP1`.
2. Abra el chat de Antigravity en la PC.
3. Abra el archivo `PROMPT_PARA_ANTIGRAVITY_PC.md` que viene en la raíz de este paquete.
4. Copie todo su contenido y péguelo en el chat de Antigravity de su PC.
5. El agente de la PC leerá este prompt, reconocerá los 10 modelos, los contratos y procederá con la integración fluida en FastAPI y Flutter sin romper su arquitectura existente.
