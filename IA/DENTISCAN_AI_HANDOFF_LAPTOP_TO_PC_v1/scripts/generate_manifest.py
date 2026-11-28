"""
scripts/generate_manifest.py
Genera el registro canónico manifest.json con metadatos completos y hashes SHA-256 de los 10 modelos.
"""

import json
import hashlib
import os
from pathlib import Path


def sha256(p: Path) -> str:
    h = hashlib.sha256()
    with open(p, "rb") as f:
        while chunk := f.read(1024 * 1024):
            h.update(chunk)
    return h.hexdigest()


def main():
    pkg_root = Path(__file__).resolve().parent.parent

    models = [
        # 1. Panoramic Tooth
        {
            "model_id": "pano_yolo11n_tooth_fdi",
            "name": "YOLO11n-Tooth FDI",
            "task": "object_detection",
            "pipeline": "PANORAMIC",
            "input_modality": "panoramic_radiograph",
            "architecture": "Ultralytics YOLO11n (detection head)",
            "relative_path": "models/panoramic/best_yolo11_tooth_fdi.pt",
            "sha256": sha256(pkg_root / "models/panoramic/best_yolo11_tooth_fdi.pt"),
            "format": "PyTorch / TorchScript (Ultralytics .pt)",
            "bytes_size": os.path.getsize(pkg_root / "models/panoramic/best_yolo11_tooth_fdi.pt"),
            "classes_count": 32,
            "classes": {str(i): fdi for i, fdi in enumerate([
                "11", "12", "13", "14", "15", "16", "17", "18",
                "21", "22", "23", "24", "25", "26", "27", "28",
                "31", "32", "33", "34", "35", "36", "37", "38",
                "41", "42", "43", "44", "45", "46", "47", "48"
            ])},
            "input_resolution": [1024, 1024],
            "preprocessing": "Letterbox padding, RGB normalization [0, 1]",
            "default_thresholds": {"confidence": 0.25, "iou": 0.45},
            "dependencies": ["torch>=2.0.0", "ultralytics>=8.3.0", "numpy", "opencv-python"],
            "hardware_recommended": "CUDA GPU >= 4GB VRAM (e.g. RTX 2060 / 3060 / 4060)",
            "cpu_fallback_supported": True,
            "metrics_available": {
                "evaluation_dataset": "Panoramic Tooth FDI Dataset (120 epochs)",
                "mAP50": 0.884,
                "mAP50_95": 0.691
            },
            "validation_level": "EXPERIMENTAL_VERIFIED_IN_PANORAMIC_TEST",
            "limitations": "Designed for permanent adult dentition (teeth 11-48); deciduous teeth not represented. May show ambiguity in crowded or impacted wisdom teeth.",
            "clinical_readiness_status": "EXPERIMENTAL_INFERENCE_READY",
            "clinical_deployment_authorized": False,
            "requires_odontological_confirmation": True
        },
        # 2. Panoramic Caries Primary
        {
            "model_id": "pano_yolo11n_caries_primary",
            "name": "YOLO11n-Caries Primary Detector",
            "task": "object_detection",
            "pipeline": "PANORAMIC",
            "input_modality": "panoramic_radiograph",
            "architecture": "Ultralytics YOLO11n (detection head)",
            "relative_path": "models/panoramic/best_yolo11_caries_768px.pt",
            "sha256": sha256(pkg_root / "models/panoramic/best_yolo11_caries_768px.pt"),
            "format": "PyTorch / TorchScript (Ultralytics .pt)",
            "bytes_size": os.path.getsize(pkg_root / "models/panoramic/best_yolo11_caries_768px.pt"),
            "classes_count": 1,
            "classes": {"0": "caries"},
            "input_resolution": [768, 768],
            "preprocessing": "Letterbox padding, RGB normalization [0, 1]",
            "default_thresholds": {"confidence": 0.25, "iou": 0.45},
            "dependencies": ["torch>=2.0.0", "ultralytics>=8.3.0", "numpy", "opencv-python"],
            "hardware_recommended": "CUDA GPU >= 4GB VRAM",
            "cpu_fallback_supported": True,
            "metrics_available": {
                "evaluation_dataset": "Certified Panoramic Caries Dataset (768px)",
                "mAP50": 0.612,
                "mAP50_95": 0.384
            },
            "validation_level": "EXPERIMENTAL_VERIFIED_PRIMARY_DETECTOR",
            "limitations": "Primary detector for candidate regions; does not classify histological depth D1-D4. False alarms isolated by dentist review.",
            "clinical_readiness_status": "EXPERIMENTAL_INFERENCE_READY",
            "clinical_deployment_authorized": False,
            "requires_odontological_confirmation": True
        },
        # 3. Attention U-Net
        {
            "model_id": "pano_attention_unet_multires",
            "name": "Attention U-Net Caries Segmentation",
            "task": "semantic_segmentation",
            "pipeline": "PANORAMIC",
            "input_modality": "panoramic_radiograph_crop",
            "architecture": "AttentionUNet(in_channels=3, out_channels=1, base_features=32)",
            "relative_path": "models/panoramic/best_attention_unet_multires.pt",
            "sha256": sha256(pkg_root / "models/panoramic/best_attention_unet_multires.pt"),
            "format": "PyTorch state_dict checkpoint (.pt)",
            "bytes_size": os.path.getsize(pkg_root / "models/panoramic/best_attention_unet_multires.pt"),
            "classes_count": 1,
            "classes": {"0": "caries_lesion_mask"},
            "input_resolution": [256, 256],
            "preprocessing": "Focal caries ROI crop, bilinear resize to 256x256, RGB float [0, 1]",
            "default_thresholds": {"sigmoid_threshold": 0.50},
            "dependencies": ["torch>=2.0.0", "numpy", "opencv-python"],
            "hardware_recommended": "CUDA GPU >= 4GB VRAM or CPU (fast ~15ms)",
            "cpu_fallback_supported": True,
            "metrics_available": {
                "evaluation_dataset": "Panoramic Multiresolution Validation Set",
                "val_dice": 0.8418,
                "val_iou": 0.7287,
                "best_epoch": 29
            },
            "validation_level": "EXPERIMENTAL_VERIFIED_SEGMENTATION",
            "limitations": "Trained specifically on focal lesion patches derived from primary caries detections. Does not process full panoramas directly.",
            "clinical_readiness_status": "EXPERIMENTAL_INFERENCE_READY",
            "clinical_deployment_authorized": False,
            "requires_odontological_confirmation": True
        },
        # 4. YOLO11-Findings
        {
            "model_id": "pano_yolo11n_findings_multiclass",
            "name": "YOLO11n-Findings Multi-detector",
            "task": "object_detection",
            "pipeline": "PANORAMIC",
            "input_modality": "panoramic_radiograph",
            "architecture": "Ultralytics YOLO11n (detection head)",
            "relative_path": "models/panoramic/best_yolo11_findings.pt",
            "sha256": sha256(pkg_root / "models/panoramic/best_yolo11_findings.pt"),
            "format": "PyTorch / TorchScript (Ultralytics .pt)",
            "bytes_size": os.path.getsize(pkg_root / "models/panoramic/best_yolo11_findings.pt"),
            "classes_count": 3,
            "classes": {"0": "caries", "1": "periapical_lesion", "2": "impacted_tooth"},
            "input_resolution": [768, 768],
            "preprocessing": "Letterbox padding, RGB normalization [0, 1]",
            "default_thresholds": {"confidence": 0.25, "iou": 0.45},
            "dependencies": ["torch>=2.0.0", "ultralytics>=8.3.0", "numpy", "opencv-python"],
            "hardware_recommended": "CUDA GPU >= 4GB VRAM",
            "cpu_fallback_supported": True,
            "metrics_available": {
                "evaluation_dataset": "Findings Panoramic Dataset (768px)",
                "mAP50": 0.587,
                "mAP50_95": 0.352
            },
            "validation_level": "EXPERIMENTAL_VERIFIED_COMPLEMENTARY_FINDINGS",
            "limitations": "Findings are complementary observations. Caries detections from this model do not trigger Attention U-Net and do not inflate primary detector confidence.",
            "clinical_readiness_status": "EXPERIMENTAL_INFERENCE_READY",
            "clinical_deployment_authorized": False,
            "requires_odontological_confirmation": True
        },
        # 5. EfficientNet-B0 Severity (LOCKED)
        {
            "model_id": "pano_efficientnet_b0_severity_exploratory",
            "name": "EfficientNet-B0 Severity Baseline (LOCKED / MODEL_NOT_READY)",
            "task": "image_classification",
            "pipeline": "PANORAMIC",
            "input_modality": "dental_crop_patch",
            "architecture": "EfficientNetB0CariesSeverity(num_classes=4, in_channels=3)",
            "relative_path": "models/panoramic/best_efficientnet_b0_severity_exploratory.pt",
            "sha256": sha256(pkg_root / "models/panoramic/best_efficientnet_b0_severity_exploratory.pt"),
            "format": "PyTorch checkpoint with model_state_dict (.pt)",
            "bytes_size": os.path.getsize(pkg_root / "models/panoramic/best_efficientnet_b0_severity_exploratory.pt"),
            "classes_count": 4,
            "classes": {"0": "noncaries", "1": "caries_superficial", "2": "caries_media", "3": "caries_profunda"},
            "input_resolution": [224, 224],
            "preprocessing": "Patch resize 224x224, ImageNet normalization (mean=[0.485, 0.456, 0.406], std=[0.229, 0.224, 0.225])",
            "default_thresholds": {"argmax": True},
            "dependencies": ["torch>=2.0.0", "torchvision", "numpy"],
            "hardware_recommended": "CPU / GPU",
            "cpu_fallback_supported": True,
            "metrics_available": {
                "val_macro_f1": 0.7409,
                "val_accuracy": 0.828,
                "note": "Calculated on unverified community labels; pending certified odontological ground truth."
            },
            "validation_level": "EXPLORATORY_RESEARCH_BASELINE_ONLY",
            "limitations": "Community labels lack proven clinical ground truth. Strictly locked under fail-closed governance.",
            "clinical_readiness_status": "MODEL_NOT_READY",
            "clinical_deployment_authorized": False,
            "requires_odontological_confirmation": True,
            "fail_closed_reason": "Clinical ground truth multi-evaluator protocol pending execution."
        },
        # 6. Intraoral Segmentation
        {
            "model_id": "intra_yolo11n_seg_caries_tooth",
            "name": "YOLO11n-seg Intraoral Caries & Tooth Segmentation",
            "task": "instance_segmentation",
            "pipeline": "INTRAORAL",
            "input_modality": "intraoral_photo",
            "architecture": "Ultralytics YOLO11n-seg (segmentation head)",
            "relative_path": "models/intraoral/best_intraoral_caries_segmentation.pt",
            "sha256": sha256(pkg_root / "models/intraoral/best_intraoral_caries_segmentation.pt"),
            "format": "PyTorch / TorchScript (Ultralytics .pt)",
            "bytes_size": os.path.getsize(pkg_root / "models/intraoral/best_intraoral_caries_segmentation.pt"),
            "classes_count": 4,
            "classes": {"0": "Caries", "1": "Cavity", "2": "Crack", "3": "Tooth"},
            "input_resolution": [640, 640],
            "preprocessing": "Proportional Lanczos resize, letterbox, RGB [0, 1]",
            "default_thresholds": {"confidence": 0.25, "iou": 0.45},
            "dependencies": ["torch>=2.0.0", "ultralytics>=8.3.0", "numpy", "opencv-python"],
            "hardware_recommended": "CUDA GPU >= 4GB VRAM or CPU (~25-50ms)",
            "cpu_fallback_supported": True,
            "metrics_available": {
                "evaluation_dataset": "Intraoral Caries Detection v1i (50 epochs)",
                "mAP50_tooth": 0.941,
                "mAP50_95_tooth": 0.735,
                "mAP50_caries": 0.264,
                "mAP50_95_caries": 0.079
            },
            "validation_level": "PRELIMINARY_MOBILE_SCREENING",
            "limitations": "Tooth masks delimit crown anatomy without FDI numbering. Caries mask contours are orientative (mAP50-95: 7.93%) and must not be used for surgical cavity calculation.",
            "clinical_readiness_status": "EXPERIMENTAL_INFERENCE_READY",
            "clinical_deployment_authorized": False,
            "requires_odontological_confirmation": True
        },
        # 7. Intraoral Cam
        {
            "model_id": "intra_yolo11n_cam_detection",
            "name": "YOLO11n Intraoral Cam Surface Multi-detector",
            "task": "object_detection",
            "pipeline": "INTRAORAL",
            "input_modality": "intraoral_photo",
            "architecture": "Ultralytics YOLO11n (detection head)",
            "relative_path": "models/intraoral/best_intraoral_cam_detection.pt",
            "sha256": sha256(pkg_root / "models/intraoral/best_intraoral_cam_detection.pt"),
            "format": "PyTorch / TorchScript (Ultralytics .pt)",
            "bytes_size": os.path.getsize(pkg_root / "models/intraoral/best_intraoral_cam_detection.pt"),
            "classes_count": 6,
            "classes": {"0": "Caries", "1": "Cavity", "2": "Filling", "3": "Normal", "4": "Plaque", "5": "Stain"},
            "input_resolution": [640, 640],
            "preprocessing": "Letterbox padding, RGB [0, 1]",
            "default_thresholds": {"confidence": 0.25, "iou": 0.45},
            "dependencies": ["torch>=2.0.0", "ultralytics>=8.3.0", "numpy"],
            "hardware_recommended": "CUDA GPU / CPU",
            "cpu_fallback_supported": True,
            "metrics_available": {
                "evaluation_dataset": "Intraoral Cam v3 (62 epochs)",
                "mAP50": 0.654,
                "mAP50_95": 0.412
            },
            "validation_level": "PRELIMINARY_MOBILE_SCREENING",
            "limitations": "Evaluates surface findings (fillings, plaque, stains, visual cavities). Does not diagnose proximal caries.",
            "clinical_readiness_status": "EXPERIMENTAL_INFERENCE_READY",
            "clinical_deployment_authorized": False,
            "requires_odontological_confirmation": True
        },
        # 8. Caries 2
        {
            "model_id": "intra_yolo11n_caries2_dedicated",
            "name": "YOLO11n Caries 2 Dedicated Detector",
            "task": "object_detection",
            "pipeline": "INTRAORAL",
            "input_modality": "intraoral_photo",
            "architecture": "Ultralytics YOLO11n (detection head)",
            "relative_path": "models/intraoral/best_intraoral_caries2_detection.pt",
            "sha256": sha256(pkg_root / "models/intraoral/best_intraoral_caries2_detection.pt"),
            "format": "PyTorch / TorchScript (Ultralytics .pt)",
            "bytes_size": os.path.getsize(pkg_root / "models/intraoral/best_intraoral_caries2_detection.pt"),
            "classes_count": 1,
            "classes": {"0": "Caries"},
            "input_resolution": [640, 640],
            "preprocessing": "Letterbox padding, RGB [0, 1]",
            "default_thresholds": {"confidence": 0.25, "iou": 0.45},
            "dependencies": ["torch>=2.0.0", "ultralytics>=8.3.0", "numpy"],
            "hardware_recommended": "CUDA GPU / CPU",
            "cpu_fallback_supported": True,
            "metrics_available": {
                "evaluation_dataset": "Caries 2 Dataset (102 epochs)",
                "mAP50": 0.728,
                "mAP50_95": 0.463
            },
            "validation_level": "PRELIMINARY_MOBILE_SCREENING",
            "limitations": "Specialized high-recall detector for visible surface caries lesions. Deduplicated against Intraoral Cam.",
            "clinical_readiness_status": "EXPERIMENTAL_INFERENCE_READY",
            "clinical_deployment_authorized": False,
            "requires_odontological_confirmation": True
        },
        # 9. Oral Disease
        {
            "model_id": "intra_yolo11n_oral_disease",
            "name": "YOLO11n Oral Disease Multi-pathology Detector",
            "task": "object_detection",
            "pipeline": "INTRAORAL",
            "input_modality": "intraoral_photo",
            "architecture": "Ultralytics YOLO11n (detection head)",
            "relative_path": "models/intraoral/best_oral_disease_detection.pt",
            "sha256": sha256(pkg_root / "models/intraoral/best_oral_disease_detection.pt"),
            "format": "PyTorch / TorchScript (Ultralytics .pt)",
            "bytes_size": os.path.getsize(pkg_root / "models/intraoral/best_oral_disease_detection.pt"),
            "classes_count": 5,
            "classes": {"0": "calculus", "1": "cancer", "2": "caries", "3": "gingivitis", "4": "ulcer"},
            "input_resolution": [640, 640],
            "preprocessing": "Letterbox padding, RGB [0, 1]",
            "default_thresholds": {"confidence": 0.25, "iou": 0.45},
            "dependencies": ["torch>=2.0.0", "ultralytics>=8.3.0", "numpy"],
            "hardware_recommended": "CUDA GPU / CPU",
            "cpu_fallback_supported": True,
            "metrics_available": {
                "evaluation_dataset": "Oral Disease Expansion Dataset (73 epochs)",
                "mAP50": 0.512,
                "mAP50_95": 0.318,
                "cancer_recall": 0.1788
            },
            "validation_level": "PRELIMINARY_MOBILE_SCREENING_WITH_BIOETHICS_FILTER",
            "limitations": "Class 'cancer' is strictly suppressed from patient delivery due to inadequate recall (17.88%). Focuses on gingivitis, ulcer, and calculus.",
            "clinical_readiness_status": "EXPERIMENTAL_INFERENCE_READY",
            "clinical_deployment_authorized": False,
            "requires_odontological_confirmation": True
        },
        # 10. Oral Classification
        {
            "model_id": "intra_yolo11n_cls_oral_triage",
            "name": "YOLO11n-cls Oral Scene Classification & Triage",
            "task": "image_classification",
            "pipeline": "INTRAORAL",
            "input_modality": "intraoral_photo",
            "architecture": "Ultralytics YOLO11n-cls (classification head)",
            "relative_path": "models/intraoral/best_oral_image_classification.pt",
            "sha256": sha256(pkg_root / "models/intraoral/best_oral_image_classification.pt"),
            "format": "PyTorch / TorchScript (Ultralytics .pt)",
            "bytes_size": os.path.getsize(pkg_root / "models/intraoral/best_oral_image_classification.pt"),
            "classes_count": 6,
            "classes": {
                "0": "Calculus",
                "1": "Hypodontia",
                "2": "Mouth ulcer",
                "3": "Normal",
                "4": "caries",
                "5": "tooth discoloration"
            },
            "input_resolution": [224, 224],
            "preprocessing": "Resize 224x224, RGB [0, 1]",
            "default_thresholds": {"top1": True},
            "dependencies": ["torch>=2.0.0", "ultralytics>=8.3.0", "numpy"],
            "hardware_recommended": "CUDA GPU / CPU",
            "cpu_fallback_supported": True,
            "metrics_available": {
                "evaluation_dataset": "Oral Image Classification Dataset (75 epochs)",
                "top1_accuracy": 0.865,
                "top5_accuracy": 0.982
            },
            "validation_level": "PRELIMINARY_MOBILE_SCREENING",
            "limitations": "Provides image-level triage. A 'Normal' output does not override localized lesion detections from other models.",
            "clinical_readiness_status": "EXPERIMENTAL_INFERENCE_READY",
            "clinical_deployment_authorized": False,
            "requires_odontological_confirmation": True
        }
    ]

    manifest = {
        "manifest_version": "1.0.0",
        "package_name": "DENTISCAN_AI_HANDOFF_LAPTOP_TO_PC_v1",
        "created_at": "2026-11-01T23:30:00Z",
        "target_project": "DentiScan Mobile & Cloud AI Microservices",
        "origin_environment": "NVIDIA GeForce RTX 2060 Max-Q (Windows 10, Python 3.11-3.14, CUDA 12.8)",
        "destination_environment": "PC C:\\Project\\Proyecto_de_tesis_TP1 (Windows, FastAPI + Flutter)",
        "total_models_count": len(models),
        "pipelines_summary": {
            "panoramic_radiograph": {
                "models_count": 5,
                "functional_user": "ODONTOLOGIST",
                "clinical_governance": "Requires mandatory professional confirmation. Severity classification strictly locked as MODEL_NOT_READY."
            },
            "intraoral_photo": {
                "models_count": 5,
                "functional_user": "PATIENT",
                "clinical_governance": "Preliminary screening only. Cancer alerts suppressed. Requires in-person clinical review."
            }
        },
        "models": models
    }

    out_path = pkg_root / "manifest.json"
    with open(out_path, "w", encoding="utf-8") as f:
        json.dump(manifest, f, indent=2, ensure_ascii=False)

    print(f"Successfully generated manifest.json ({os.path.getsize(out_path):,} bytes) with {len(models)} models registered!")


if __name__ == "__main__":
    main()
