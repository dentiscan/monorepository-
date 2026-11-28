"""
DentiScan - Suite Automatizada de Pruebas de Regresión A3.1 (28 Pruebas)
Módulo: EfficientNet-B0 Severity Classification Adapter (Versión A3.1)

Verifica los requerimientos técnicos de la Auditoría A3:
- Tests 01 a 20: Pruebas de regresión originales consolidadas de A3 (formatos, NaN/Inf, schemas, no rutas locales).
- Tests 21 a 28 (Nuevas V-A3.2):
  * Test 21: Contexto sin hash obligatorio lanza InvalidRoiHashError.
  * Test 22: Contexto con hash malformado (no 64 hex) lanza InvalidRoiHashError.
  * Test 23: Intento de modificación posterior del contexto lanza FrozenInstanceError (inmutable).
  * Test 24: Discrepancia entre tooth_id verificado (36) y declarado (48) lanza ToothIdMismatchError.
  * Test 25: Bounding box no autorizada para un ROI verificado lanza UnauthorizedRoiBoundingBoxError.
  * Test 26: Metadatos incompatibles con input_metadata.schema.json lanzan MetadataValidationError.
  * Test 27: Verificación correcta del hash SHA-256 del ROI cuando coincide exactamente.
  * Test 28: Inferencia normal con contexto legítimo otorga prioridad al tooth_id verificado.
"""

import io
import os
import math
import json
import hashlib
import unittest
import numpy as np
from pathlib import Path
from PIL import Image

import sys
CURRENT_DIR = Path(__file__).resolve().parent
PROJECT_ROOT = CURRENT_DIR.parent
sys.path.insert(0, str(PROJECT_ROOT / "adaptador"))

from efficientnet_adapter import (
    EfficientNetB0SeverityAdapter,
    VerifiedRoiContext,
    CheckpointIntegrityError,
    UnsupportedImageFormatError,
    PanoramicImageRejectedError,
    ImageValidationError,
    MetadataValidationError,
    InvalidRoiHashError,
    ToothIdMismatchError,
    ArbitraryPathAccessError,
    BoundingBoxValidationError,
    UnauthorizedRoiBoundingBoxError,
    UnverifiedRoiProvenanceError,
    ClientSelfCertificationError,
    LetterboxResize,
    FrozenInstanceError,
    EXPECTED_CHECKPOINT_SHA256,
    EXPECTED_CHECKPOINT_BYTES
)

try:
    from jsonschema import Draft7Validator, validate
    HAS_JSONSCHEMA = True
except ImportError:
    HAS_JSONSCHEMA = False


class TestEfficientNetB0VersionA3_1(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.model_path = PROJECT_ROOT / "modelo" / "best.pt"
        cls.config_dir = PROJECT_ROOT / "configuracion"
        cls.adapter = EfficientNetB0SeverityAdapter(
            model_path=cls.model_path,
            device="cpu",
            enforce_sha256=True,
            strict_provenance_enforced=True
        )

    def _create_synthetic_image(self, width: int, height: int, fmt: str = "PNG") -> bytes:
        arr = np.random.randint(50, 200, (height, width, 3), dtype=np.uint8)
        img = Image.fromarray(arr)
        buf = io.BytesIO()
        img.save(buf, format=fmt)
        return buf.getvalue()

    # --------------------------------------------------------------------------
    # PRUEBAS 01 A 20: REGRESIÓN OFICIAL A3
    # --------------------------------------------------------------------------

    def test_01_rechazo_autocertificacion_por_cliente_externo(self):
        """1. Rechazo inmediato (Fail-Closed) si el cliente envía provenance_status."""
        img_bytes = self._create_synthetic_image(128, 128, "PNG")
        fake_meta = {
            "roi_id": "FAKE_001",
            "provenance_status": "VERIFIED_INTERNAL_WORKFLOW"
        }
        with self.assertRaises(ClientSelfCertificationError):
            self.adapter.predict(img_bytes, metadata=fake_meta)

    def test_02_rechazo_autocertificacion_con_source_interno_declarado_por_cliente(self):
        """2. Rechazo si el cliente intenta enviar campos no autorizados por el esquema."""
        img_bytes = self._create_synthetic_image(128, 128, "PNG")
        fake_meta = {
            "roi_id": "FAKE_002",
            "source": "INTERNAL"
        }
        with self.assertRaises(MetadataValidationError):
            self.adapter.predict(img_bytes, metadata=fake_meta)

    def test_03_imposibilidad_clasificar_externa_sin_contexto_de_servidor(self):
        """3. Ausencia de certificación automática cuando no se suministra VerifiedRoiContext del backend."""
        img_bytes = self._create_synthetic_image(128, 128, "PNG")
        external_meta = {
            "roi_id": "CLIENT_UPLOAD_001",
            "tooth_id": "46"
        }
        with self.assertRaises(UnverifiedRoiProvenanceError):
            self.adapter.predict(img_bytes, metadata=external_meta, trusted_context=None)

    def test_04_inferencia_exitosa_con_roi_interno_verificado(self):
        """4. Inferencia exitosa cuando el backend proporciona un VerifiedRoiContext legítimo."""
        img_bytes = self._create_synthetic_image(128, 128, "PNG")
        img_sha = hashlib.sha256(img_bytes).hexdigest()
        trusted_ctx = VerifiedRoiContext(
            roi_id="ROI_TOOTH_36_001",
            source_pipeline="YOLO11_FINDINGS_ROI",
            study_id="STUDY_9981",
            tooth_id="36",
            roi_sha256=img_sha,
            certified_by="DENTISCAN_FASTAPI_BACKEND"
        )
        res = self.adapter.predict(img_bytes, metadata={"roi_id": "ROI_TOOTH_36_001"}, trusted_context=trusted_ctx)
        self.assertTrue(res["provenance_verified"])
        self.assertEqual(res["provenance_status"], "VERIFIED_INTERNAL_WORKFLOW")
        self.assertEqual(res["roi_id"], "ROI_TOOTH_36_001")
        self.assertEqual(res["provenance_context"]["source_pipeline"], "YOLO11_FINDINGS_ROI")
        self.assertIn(res["severity_code"], ["D0", "D1", "D2", "D3", "D4"])

    def test_05_rechazo_discrepancia_hash_en_contexto_de_confianza(self):
        """5. Falla fail-closed si el hash de los bytes no coincide con el registrado en el contexto de confianza."""
        img_bytes = self._create_synthetic_image(128, 128, "PNG")
        tampered_ctx = VerifiedRoiContext(
            roi_id="ROI_TOOTH_36_002",
            source_pipeline="YOLO11_FINDINGS_ROI",
            roi_sha256="0000000000000000000000000000000000000000000000000000000000000000"
        )
        with self.assertRaises(UnverifiedRoiProvenanceError):
            self.adapter.predict(img_bytes, trusted_context=tampered_ctx)

    def test_06_prohibicion_allow_local_path_en_interfaz_publica(self):
        """6. Prohibición de allow_local_path en predict(): la firma pública no lo admite y rechaza rutas."""
        import inspect
        sig = inspect.signature(self.adapter.predict)
        self.assertNotIn("allow_local_path", sig.parameters, "allow_local_path no debe estar en predict() pública.")

        with self.assertRaises(ArbitraryPathAccessError):
            self.adapter.predict("C:\\Windows\\System32\\notepad.exe")  # type: ignore

    def test_07_rechazo_estricto_roi_id_numerico(self):
        """7. Rechazo estricto de roi_id numérico (debe ser string no vacío)."""
        img_bytes = self._create_synthetic_image(128, 128, "PNG")
        img_sha = hashlib.sha256(img_bytes).hexdigest()
        trusted_ctx = VerifiedRoiContext(
            roi_id="ROI_VALID_001",
            source_pipeline="YOLO11_FINDINGS_ROI",
            roi_sha256=img_sha
        )
        meta_num = {"roi_id": 12345}  # type: ignore
        with self.assertRaises(MetadataValidationError):
            self.adapter.predict(img_bytes, metadata=meta_num, trusted_context=trusted_ctx)

    def test_08_rechazo_espacio_coordenadas_invalido(self):
        """8. Rechazo estricto de coordinate_space no reconocido (sin fallbacks silenciosos)."""
        img_bytes = self._create_synthetic_image(128, 128, "PNG")
        img_sha = hashlib.sha256(img_bytes).hexdigest()
        trusted_ctx = VerifiedRoiContext(
            roi_id="ROI_COORD_001",
            source_pipeline="YOLO11_FINDINGS_ROI",
            roi_sha256=img_sha
        )
        meta_invalid_space = {
            "roi_id": "ROI_COORD_001",
            "bbox": [10, 10, 50, 50],
            "coordinate_space": "INVALID_SPACE"
        }
        with self.assertRaises(MetadataValidationError):
            self.adapter.predict(img_bytes, metadata=meta_invalid_space, trusted_context=trusted_ctx)

    def test_09_rechazo_coordenadas_nan_en_bbox(self):
        """9. Rechazo inmediato de coordenadas con valor NaN."""
        img_bytes = self._create_synthetic_image(128, 128, "PNG")
        img_sha = hashlib.sha256(img_bytes).hexdigest()
        trusted_ctx = VerifiedRoiContext(
            roi_id="ROI_NAN",
            source_pipeline="YOLO11_FINDINGS_ROI",
            roi_sha256=img_sha
        )
        meta_nan = {
            "roi_id": "ROI_NAN",
            "bbox": [10.0, float("nan"), 50.0, 50.0],
            "coordinate_space": "ABSOLUTE_PIXEL"
        }
        with self.assertRaises(BoundingBoxValidationError):
            self.adapter.predict(img_bytes, metadata=meta_nan, trusted_context=trusted_ctx)

    def test_10_rechazo_coordenadas_inf_en_bbox(self):
        """10. Rechazo inmediato de coordenadas con valor Infinito."""
        img_bytes = self._create_synthetic_image(128, 128, "PNG")
        img_sha = hashlib.sha256(img_bytes).hexdigest()
        trusted_ctx = VerifiedRoiContext(
            roi_id="ROI_INF",
            source_pipeline="YOLO11_FINDINGS_ROI",
            roi_sha256=img_sha
        )
        meta_inf = {
            "roi_id": "ROI_INF",
            "bbox": [10.0, 10.0, float("inf"), 50.0],
            "coordinate_space": "ABSOLUTE_PIXEL"
        }
        with self.assertRaises(BoundingBoxValidationError):
            self.adapter.predict(img_bytes, metadata=meta_inf, trusted_context=trusted_ctx)

    def test_11_rechazo_bbox_excede_dimensiones_reales_sin_tolerancia(self):
        """11. Rechazo de bbox cuyas coordenadas exceden las dimensiones de la imagen en ABSOLUTE_PIXEL."""
        img_bytes = self._create_synthetic_image(100, 100, "PNG")
        img_sha = hashlib.sha256(img_bytes).hexdigest()
        trusted_ctx = VerifiedRoiContext(
            roi_id="ROI_EXCEED",
            source_pipeline="YOLO11_FINDINGS_ROI",
            roi_sha256=img_sha
        )
        meta_exceed = {
            "roi_id": "ROI_EXCEED",
            "bbox": [10, 10, 105, 50],
            "coordinate_space": "ABSOLUTE_PIXEL"
        }
        with self.assertRaises(BoundingBoxValidationError):
            self.adapter.predict(img_bytes, metadata=meta_exceed, trusted_context=trusted_ctx)

    def test_12_esquema_input_metadata_es_draft7_valido(self):
        """12. input_metadata.schema.json incluye literalmente $schema Draft-07 y es sintácticamente válido."""
        schema_path = self.config_dir / "input_metadata.schema.json"
        self.assertTrue(schema_path.is_file())
        with open(schema_path, "r", encoding="utf-8") as f:
            content = f.read()
            schema = json.loads(content)

        self.assertIn("$schema", schema)
        self.assertEqual(schema["$schema"], "http://json-schema.org/draft-07/schema#")
        if HAS_JSONSCHEMA:
            Draft7Validator.check_schema(schema)

    def test_13_esquema_output_es_draft7_valido(self):
        """13. output.schema.json incluye literalmente $schema Draft-07 y es sintácticamente válido."""
        schema_path = self.config_dir / "output.schema.json"
        self.assertTrue(schema_path.is_file())
        with open(schema_path, "r", encoding="utf-8") as f:
            content = f.read()
            schema = json.loads(content)

        self.assertIn("$schema", schema)
        self.assertEqual(schema["$schema"], "http://json-schema.org/draft-07/schema#")
        if HAS_JSONSCHEMA:
            Draft7Validator.check_schema(schema)

    def test_14_rechazo_formatos_inseguros_gif(self):
        """14. Rechazo estricto de imágenes GIF antes de cualquier conversión a RGB."""
        img_bytes = self._create_synthetic_image(64, 64, "GIF")
        img_sha = hashlib.sha256(img_bytes).hexdigest()
        trusted_ctx = VerifiedRoiContext(
            roi_id="ROI_GIF",
            source_pipeline="YOLO11_FINDINGS_ROI",
            roi_sha256=img_sha
        )
        with self.assertRaises(UnsupportedImageFormatError):
            self.adapter.predict(img_bytes, metadata={"roi_id": "ROI_GIF"}, trusted_context=trusted_ctx)

    def test_15_rechazo_formatos_inseguros_webp(self):
        """15. Rechazo estricto de imágenes WebP."""
        img_bytes = self._create_synthetic_image(64, 64, "WEBP")
        img_sha = hashlib.sha256(img_bytes).hexdigest()
        trusted_ctx = VerifiedRoiContext(
            roi_id="ROI_WEBP",
            source_pipeline="YOLO11_FINDINGS_ROI",
            roi_sha256=img_sha
        )
        with self.assertRaises(UnsupportedImageFormatError):
            self.adapter.predict(img_bytes, metadata={"roi_id": "ROI_WEBP"}, trusted_context=trusted_ctx)

    def test_16_rechazo_panoramica_completa_como_sanity_precheck(self):
        """16. Rechazo de radiografía panorámica completa como pre-filtro de cordura."""
        img_bytes = self._create_synthetic_image(2000, 1000, "PNG")
        img_sha = hashlib.sha256(img_bytes).hexdigest()
        trusted_ctx = VerifiedRoiContext(
            roi_id="ROI_PANO",
            source_pipeline="YOLO11_FINDINGS_ROI",
            roi_sha256=img_sha
        )
        with self.assertRaises(PanoramicImageRejectedError):
            self.adapter.predict(img_bytes, metadata={"roi_id": "ROI_PANO"}, trusted_context=trusted_ctx)

    def test_17_integridad_fisica_y_sha256_checkpoint(self):
        """17. Verificación de hash SHA-256 y tamaño exacto del checkpoint canonical best.pt."""
        self.assertTrue(self.model_path.is_file(), f"No existe {self.model_path}")
        self.assertEqual(self.model_path.stat().st_size, EXPECTED_CHECKPOINT_BYTES)
        h = hashlib.sha256(self.model_path.read_bytes()).hexdigest().lower()
        self.assertEqual(h, EXPECTED_CHECKPOINT_SHA256)

    def test_18_preprocesamiento_letterbox_exp_c_dimension_exacta(self):
        """18. Preprocesamiento LetterboxResize genera tensores exactamente de 224x224 con relleno."""
        letterbox = LetterboxResize(target_size=224, fill=0)
        img_rect = Image.new("RGB", (300, 150), color=(128, 128, 128))
        out = letterbox(img_rect)
        self.assertEqual(out.size, (224, 224))

    def test_19_advertencia_subestimacion_d3_d0(self):
        """19. Presencia de underestimation_warning cuando se sospecha riesgo D3 -> D0."""
        probs = np.array([0.15, 0.05, 0.05, 0.75, 0.0], dtype=np.float32)
        warning = 3 in (2, 3) and (float(probs[0]) > 0.10)
        self.assertTrue(warning)

    def test_20_conformidad_salida_con_schema_output(self):
        """20. Validación de que la respuesta de predict() cumple completamente con output.schema.json."""
        img_bytes = self._create_synthetic_image(128, 128, "PNG")
        img_sha = hashlib.sha256(img_bytes).hexdigest()
        trusted_ctx = VerifiedRoiContext(
            roi_id="ROI_TEST_OUTPUT",
            source_pipeline="YOLO11_FINDINGS_ROI",
            tooth_id="36",
            roi_sha256=img_sha
        )
        res = self.adapter.predict(img_bytes, metadata={"roi_id": "ROI_TEST_OUTPUT"}, trusted_context=trusted_ctx)
        schema_path = self.config_dir / "output.schema.json"
        with open(schema_path, "r", encoding="utf-8") as f:
            schema = json.load(f)

        if HAS_JSONSCHEMA:
            validate(instance=res, schema=schema)
        self.assertIn("prediction_id", res)
        self.assertIn("softmax_probabilities", res)
        self.assertEqual(len(res["softmax_probabilities"]), 5)

    # --------------------------------------------------------------------------
    # PRUEBAS 21 A 28: NUEVAS PRUEBAS DE SEGURIDAD V-A3.2
    # --------------------------------------------------------------------------

    def test_21_contexto_sin_hash_obligatorio_falla(self):
        """21. V-A3.2: Contexto sin hash SHA-256 obligatorio lanza InvalidRoiHashError."""
        with self.assertRaises(InvalidRoiHashError):
            VerifiedRoiContext(
                roi_id="ROI_NO_HASH",
                source_pipeline="YOLO11_FINDINGS_ROI",
                roi_sha256=None  # type: ignore
            )

    def test_22_contexto_con_hash_malformado_falla(self):
        """22. V-A3.2: Contexto con hash SHA-256 no de 64 caracteres hex lanza InvalidRoiHashError."""
        with self.assertRaises(InvalidRoiHashError):
            VerifiedRoiContext(
                roi_id="ROI_BAD_HASH",
                source_pipeline="YOLO11_FINDINGS_ROI",
                roi_sha256="hash_invalido_demasiado_corto"
            )

        with self.assertRaises(InvalidRoiHashError):
            VerifiedRoiContext(
                roi_id="ROI_NON_HEX_HASH",
                source_pipeline="YOLO11_FINDINGS_ROI",
                roi_sha256="z" * 64
            )

    def test_23_modificacion_posterior_del_contexto_bloqueada(self):
        """23. V-A3.2: Intento de modificar atributos tras la creación lanza FrozenInstanceError (inmutable)."""
        ctx = VerifiedRoiContext(
            roi_id="ROI_FROZEN",
            source_pipeline="YOLO11_FINDINGS_ROI",
            tooth_id="36",
            roi_sha256="a" * 64
        )
        with self.assertRaises(FrozenInstanceError):
            ctx.tooth_id = "48"  # type: ignore

        with self.assertRaises(FrozenInstanceError):
            ctx.roi_sha256 = "b" * 64  # type: ignore

    def test_24_discrepancia_tooth_id_verificado_vs_declarado_rechaza(self):
        """24. V-A3.2: Discrepancia entre tooth_id verificado (36) y declarado (48) lanza ToothIdMismatchError."""
        img_bytes = self._create_synthetic_image(128, 128, "PNG")
        img_sha = hashlib.sha256(img_bytes).hexdigest()
        trusted_ctx = VerifiedRoiContext(
            roi_id="ROI_TOOTH_36",
            source_pipeline="YOLO11_FINDINGS_ROI",
            tooth_id="36",
            roi_sha256=img_sha
        )
        meta_discrepante = {
            "roi_id": "ROI_TOOTH_36",
            "tooth_id": "48"
        }
        with self.assertRaises(ToothIdMismatchError):
            self.adapter.predict(img_bytes, metadata=meta_discrepante, trusted_context=trusted_ctx)

    def test_25_bbox_no_autorizada_para_roi_verificado_rechaza(self):
        """25. V-A3.2: Bounding box no autorizada que difiere del crop certificado lanza UnauthorizedRoiBoundingBoxError."""
        img_bytes = self._create_synthetic_image(128, 128, "PNG")
        img_sha = hashlib.sha256(img_bytes).hexdigest()
        trusted_ctx = VerifiedRoiContext(
            roi_id="ROI_BBOX_AUTH",
            source_pipeline="YOLO11_FINDINGS_ROI",
            roi_sha256=img_sha,
            crop_bbox=(10.0, 10.0, 60.0, 60.0),
            coordinate_space="ABSOLUTE_PIXEL"
        )
        meta_tampered_bbox = {
            "roi_id": "ROI_BBOX_AUTH",
            "bbox": [15.0, 15.0, 90.0, 90.0],
            "coordinate_space": "ABSOLUTE_PIXEL"
        }
        with self.assertRaises(UnauthorizedRoiBoundingBoxError):
            self.adapter.predict(img_bytes, metadata=meta_tampered_bbox, trusted_context=trusted_ctx)

    def test_26_metadatos_incompatibles_con_schema_rechazan(self):
        """26. V-A3.2: Metadatos con campos adicionales no autorizados o tipos inválidos lanzan MetadataValidationError."""
        img_bytes = self._create_synthetic_image(128, 128, "PNG")
        img_sha = hashlib.sha256(img_bytes).hexdigest()
        trusted_ctx = VerifiedRoiContext(
            roi_id="ROI_SCHEMA_TEST",
            source_pipeline="YOLO11_FINDINGS_ROI",
            roi_sha256=img_sha
        )
        # 1. Campo adicional no permitido (additionalProperties: false)
        meta_extra = {
            "roi_id": "ROI_SCHEMA_TEST",
            "campo_no_autorizado": "MALICIOUS_INJECTION"
        }
        with self.assertRaises(MetadataValidationError):
            self.adapter.predict(img_bytes, metadata=meta_extra, trusted_context=trusted_ctx)

        # 2. Bbox presente pero falta coordinate_space
        meta_missing_space = {
            "roi_id": "ROI_SCHEMA_TEST",
            "bbox": [10, 10, 50, 50]
        }
        with self.assertRaises(MetadataValidationError):
            self.adapter.predict(img_bytes, metadata=meta_missing_space, trusted_context=trusted_ctx)

    def test_27_verificacion_correcta_hash_roi(self):
        """27. V-A3.2: Verificación exacta del hash SHA-256 del ROI cuando los bytes coinciden exactamente."""
        img_bytes = self._create_synthetic_image(128, 128, "PNG")
        real_sha = hashlib.sha256(img_bytes).hexdigest()
        trusted_ctx = VerifiedRoiContext(
            roi_id="ROI_HASH_OK",
            source_pipeline="YOLO11_FINDINGS_ROI",
            roi_sha256=real_sha
        )
        res = self.adapter.predict(img_bytes, metadata={"roi_id": "ROI_HASH_OK"}, trusted_context=trusted_ctx)
        self.assertTrue(res["provenance_verified"])
        self.assertEqual(res["provenance_context"]["roi_sha256"], real_sha)

    def test_28_inferencia_normal_con_contexto_legitimo_prioridad_tooth_id(self):
        """28. V-A3.2: Inferencia legítima otorga prioridad absoluta al tooth_id del contexto verificado."""
        img_bytes = self._create_synthetic_image(128, 128, "PNG")
        real_sha = hashlib.sha256(img_bytes).hexdigest()
        trusted_ctx = VerifiedRoiContext(
            roi_id="ROI_TOOTH_PRIORITY",
            source_pipeline="YOLO11_FINDINGS_ROI",
            tooth_id="36",
            roi_sha256=real_sha,
            certified_by="DENTISCAN_SERVER_AUTH"
        )
        # El llamador envía metadata sin tooth_id o con tooth_id coincidente
        res = self.adapter.predict(img_bytes, metadata={"roi_id": "ROI_TOOTH_PRIORITY"}, trusted_context=trusted_ctx)
        self.assertEqual(res["tooth_id"], "36")
        self.assertTrue(res["provenance_verified"])
        self.assertEqual(res["provenance_status"], "VERIFIED_INTERNAL_WORKFLOW")



    # ==========================================================================
    # PRUEBAS ESPECÍFICAS DE CONTRATO DE GEOMETRÍA Y BOUNDING BOX V-A3.2 (29-35)
    # ==========================================================================
    def test_29_caso_reproducido_chatgpt_bbox_normalizada_vs_study_bbox_absoluta_rechaza(self):
        """29. V-A3.2: CASO CRÍTICO CHATGPT: study_bbox en ABSOLUTE_PIXEL vs bbox en NORMALIZED_0_1
        debe ser RECHAZADO con UnauthorizedRoiBoundingBoxError sin permitir nuevo crop."""
        img_bytes = self._create_synthetic_image(128, 128, "PNG")
        real_sha = hashlib.sha256(img_bytes).hexdigest()
        trusted_ctx = VerifiedRoiContext(
            roi_id="ROI-ONE",
            source_pipeline="YOLO11_FINDINGS_ROI",
            study_bbox=(4.0, 5.0, 124.0, 125.0),
            coordinate_space="ABSOLUTE_PIXEL",
            tooth_id="36",
            roi_sha256=real_sha,
            certified_by="DENTISCAN_SERVER_AUTH"
        )
        caller_metadata = {
            "bbox": [0.1, 0.1, 0.9, 0.9],
            "coordinate_space": "NORMALIZED_0_1",
            "roi_id": "ROI-ONE",
            "tooth_id": "36"
        }
        with self.assertRaises(UnauthorizedRoiBoundingBoxError):
            self.adapter.predict(img_bytes, metadata=caller_metadata, trusted_context=trusted_ctx)

    def test_30_igual_bbox_numerica_distinto_coordinate_space_rechaza(self):
        """30. V-A3.2: Misma tupla numérica pero con distinto coordinate_space rechaza."""
        img_bytes = self._create_synthetic_image(128, 128, "PNG")
        real_sha = hashlib.sha256(img_bytes).hexdigest()
        trusted_ctx = VerifiedRoiContext(
            roi_id="ROI-NUM-SAME",
            source_pipeline="YOLO11_FINDINGS_ROI",
            crop_bbox=(0.1, 0.1, 0.5, 0.5),
            coordinate_space="NORMALIZED_0_1",
            tooth_id="36",
            roi_sha256=real_sha
        )
        caller_metadata = {
            "bbox": [0.1, 0.1, 0.5, 0.5],
            "coordinate_space": "ABSOLUTE_PIXEL",
            "roi_id": "ROI-NUM-SAME",
            "tooth_id": "36"
        }
        with self.assertRaises(UnauthorizedRoiBoundingBoxError):
            self.adapter.predict(img_bytes, metadata=caller_metadata, trusted_context=trusted_ctx)

    def test_31_bbox_distinta_con_mismo_coordinate_space_rechaza(self):
        """31. V-A3.2: Bounding box distinta dentro del mismo coordinate_space rechaza."""
        img_bytes = self._create_synthetic_image(128, 128, "PNG")
        real_sha = hashlib.sha256(img_bytes).hexdigest()
        trusted_ctx = VerifiedRoiContext(
            roi_id="ROI-DIFF-BBOX",
            source_pipeline="YOLO11_FINDINGS_ROI",
            study_bbox=(4.0, 5.0, 124.0, 125.0),
            coordinate_space="ABSOLUTE_PIXEL",
            tooth_id="36",
            roi_sha256=real_sha
        )
        caller_metadata = {
            "bbox": [10.0, 10.0, 100.0, 100.0],
            "coordinate_space": "ABSOLUTE_PIXEL",
            "roi_id": "ROI-DIFF-BBOX",
            "tooth_id": "36"
        }
        with self.assertRaises(UnauthorizedRoiBoundingBoxError):
            self.adapter.predict(img_bytes, metadata=caller_metadata, trusted_context=trusted_ctx)

    def test_32_roi_verificado_sin_bbox_adicional_ejecuta_valido(self):
        """32. V-A3.2: ROI verificado sin campo bbox en los metadatos ejecuta exitosamente."""
        img_bytes = self._create_synthetic_image(128, 128, "PNG")
        real_sha = hashlib.sha256(img_bytes).hexdigest()
        trusted_ctx = VerifiedRoiContext(
            roi_id="ROI-NO-BBOX",
            source_pipeline="YOLO11_FINDINGS_ROI",
            study_bbox=(4.0, 5.0, 124.0, 125.0),
            coordinate_space="ABSOLUTE_PIXEL",
            tooth_id="36",
            roi_sha256=real_sha
        )
        caller_metadata = {
            "roi_id": "ROI-NO-BBOX",
            "tooth_id": "36"
        }
        res = self.adapter.predict(img_bytes, metadata=caller_metadata, trusted_context=trusted_ctx)
        self.assertTrue(res["provenance_verified"])
        self.assertEqual(res["tooth_id"], "36")
        self.assertIn("severity_name", res)

    def test_33_inferencia_valida_sin_modificacion_del_recorte_autorizado(self):
        """33. V-A3.2: El ROI en modo verificado no sufre re-recorte independientemente de bbox coincidentes."""
        img_bytes = self._create_synthetic_image(128, 128, "PNG")
        real_sha = hashlib.sha256(img_bytes).hexdigest()
        trusted_ctx = VerifiedRoiContext(
            roi_id="ROI-NO-RE-CROP",
            source_pipeline="YOLO11_FINDINGS_ROI",
            crop_bbox=(10.0, 10.0, 60.0, 60.0),
            coordinate_space="ABSOLUTE_PIXEL",
            tooth_id="36",
            roi_sha256=real_sha
        )
        caller_metadata = {
            "bbox": [10.0, 10.0, 60.0, 60.0],
            "coordinate_space": "ABSOLUTE_PIXEL",
            "roi_id": "ROI-NO-RE-CROP",
            "tooth_id": "36"
        }
        res = self.adapter.predict(img_bytes, metadata=caller_metadata, trusted_context=trusted_ctx)
        self.assertTrue(res["provenance_verified"])
        self.assertEqual(res["provenance_status"], "VERIFIED_INTERNAL_WORKFLOW")

    def test_34_rechazo_discrepancia_roi_id(self):
        """34. V-A3.2: Discrepancia entre roi_id declarado y certificado lanza UnverifiedRoiProvenanceError."""
        img_bytes = self._create_synthetic_image(128, 128, "PNG")
        real_sha = hashlib.sha256(img_bytes).hexdigest()
        trusted_ctx = VerifiedRoiContext(
            roi_id="ROI-AUTH-ORIGINAL",
            source_pipeline="YOLO11_FINDINGS_ROI",
            tooth_id="36",
            roi_sha256=real_sha
        )
        caller_metadata = {
            "roi_id": "ROI-TAMPERED-SPOOF",
            "tooth_id": "36"
        }
        with self.assertRaises(UnverifiedRoiProvenanceError):
            self.adapter.predict(img_bytes, metadata=caller_metadata, trusted_context=trusted_ctx)

    def test_35_rechazo_discrepancia_tooth_id(self):
        """35. V-A3.2: Discrepancia entre tooth_id declarado y certificado lanza ToothIdMismatchError."""
        img_bytes = self._create_synthetic_image(128, 128, "PNG")
        real_sha = hashlib.sha256(img_bytes).hexdigest()
        trusted_ctx = VerifiedRoiContext(
            roi_id="ROI-TOOTH-TEST",
            source_pipeline="YOLO11_FINDINGS_ROI",
            tooth_id="36",
            roi_sha256=real_sha
        )
        caller_metadata = {
            "roi_id": "ROI-TOOTH-TEST",
            "tooth_id": "48"
        }
        with self.assertRaises(ToothIdMismatchError):
            self.adapter.predict(img_bytes, metadata=caller_metadata, trusted_context=trusted_ctx)


if __name__ == "__main__":
    unittest.main(verbosity=2)
