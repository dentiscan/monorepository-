"""
efficientnet_b0_severity.py
Definición de la arquitectura EfficientNet-B0 para Clasificación de Severidad de Caries Dental.
"""

import torch
import torch.nn as nn
import torchvision.models as models
from typing import Tuple

CLASS_NAMES = ["noncaries", "caries_superficial", "caries_media", "caries_profunda"]
CLASS_TO_IDX = {name: idx for idx, name in enumerate(CLASS_NAMES)}
IDX_TO_CLASS = {idx: name for idx, name in enumerate(CLASS_NAMES)}

class EfficientNetB0CariesSeverity(nn.Module):
    """
    Arquitectura para clasificación de profundidad de caries en parches dentales.
    Backbone: EfficientNet-B0 preentrenado en ImageNet.
    Cabezal: Capa densa intermedia con regularización de abandono (Dropout) y Batch Normalization.
    Salida pura: Logits lineales sin activación Softmax integrada.
    """
    def __init__(self, num_classes: int = 4, pretrained: bool = False, dropout_rate: float = 0.3):
        super().__init__()
        weights = models.EfficientNet_B0_Weights.DEFAULT if pretrained else None
        base_model = models.efficientnet_b0(weights=weights)
        self.features = base_model.features
        self.avgpool = base_model.avgpool
        
        in_features = base_model.classifier[1].in_features  # 1280
        
        self.classifier = nn.Sequential(
            nn.Dropout(p=dropout_rate),
            nn.Linear(in_features, 256),
            nn.SiLU(inplace=True),
            nn.BatchNorm1d(256),
            nn.Dropout(p=dropout_rate * 0.66),
            nn.Linear(256, num_classes)
        )
        
    def forward(self, x: torch.Tensor) -> torch.Tensor:
        x = self.features(x)
        x = self.avgpool(x)
        x = torch.flatten(x, 1)
        logits = self.classifier(x)
        return logits
        
    def predict_probabilities(self, x: torch.Tensor) -> torch.Tensor:
        """Forward pass con evaluación Softmax numéricamente estable."""
        logits = self.forward(x)
        return torch.softmax(logits, dim=1)

