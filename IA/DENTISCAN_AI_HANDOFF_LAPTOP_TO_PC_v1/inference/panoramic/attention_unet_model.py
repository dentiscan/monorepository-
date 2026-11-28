"""
attention_unet_model.py
Implementación de la arquitectura Attention U-Net (Oktay et al., 2018) para segmentación de caries dental.
"""

import torch
import torch.nn as nn
import torch.nn.functional as F

class ConvBlock(nn.Module):
    """Bloque de doble convolución (Conv3x3 -> BN -> ReLU -> Conv3x3 -> BN -> ReLU)"""
    def __init__(self, in_channels, out_channels):
        super(ConvBlock, self).__init__()
        self.conv = nn.Sequential(
            nn.Conv2d(in_channels, out_channels, kernel_size=3, padding=1, bias=False),
            nn.BatchNorm2d(out_channels),
            nn.ReLU(inplace=True),
            nn.Conv2d(out_channels, out_channels, kernel_size=3, padding=1, bias=False),
            nn.BatchNorm2d(out_channels),
            nn.ReLU(inplace=True)
        )

    def forward(self, x):
        return self.conv(x)

class AttentionGate(nn.Module):
    """
    Additive Attention Gate (Oktay et al., 2018).
    Filtra características espaciales redundantes modulando la skip connection con la señal de gating del decoder.
    """
    def __init__(self, f_g, f_l, f_int):
        super(AttentionGate, self).__init__()
        self.w_g = nn.Sequential(
            nn.Conv2d(f_g, f_int, kernel_size=1, stride=1, padding=0, bias=True),
            nn.BatchNorm2d(f_int)
        )
        self.w_x = nn.Sequential(
            nn.Conv2d(f_l, f_int, kernel_size=1, stride=1, padding=0, bias=True),
            nn.BatchNorm2d(f_int)
        )
        self.psi = nn.Sequential(
            nn.Conv2d(f_int, 1, kernel_size=1, stride=1, padding=0, bias=True),
            nn.BatchNorm2d(1),
            nn.Sigmoid()
        )
        self.relu = nn.ReLU(inplace=True)

    def forward(self, g, x):
        # g: señal de gating desde el nivel más profundo (decoder)
        # x: skip connection desde el encoder
        g1 = self.w_g(g)
        x1 = self.w_x(x)
        
        # Ajustar dimensiones espaciales si difieren ligeramente
        if g1.shape[2:] != x1.shape[2:]:
            g1 = F.interpolate(g1, size=x1.shape[2:], mode='bilinear', align_corners=True)
            
        psi = self.relu(g1 + x1)
        psi = self.psi(psi)
        return x * psi

class AttentionUNet(nn.Module):
    """
    Attention U-Net de 4 niveles con puertas de atención aditivas.
    Total de parámetros entrenables: 7,851,773 (con base_features=32).
    """
    def __init__(self, in_channels=3, out_channels=1, base_features=32):
        super(AttentionUNet, self).__init__()
        f = base_features # 32

        # Encoder
        self.enc1 = ConvBlock(in_channels, f)        # 32
        self.pool1 = nn.MaxPool2d(2, 2)

        self.enc2 = ConvBlock(f, f * 2)               # 64
        self.pool2 = nn.MaxPool2d(2, 2)

        self.enc3 = ConvBlock(f * 2, f * 4)           # 128
        self.pool3 = nn.MaxPool2d(2, 2)

        self.enc4 = ConvBlock(f * 4, f * 8)           # 256
        self.pool4 = nn.MaxPool2d(2, 2)

        # Bottleneck con regularización Dropout
        self.bottleneck = nn.Sequential(
            ConvBlock(f * 8, f * 16),                 # 512
            nn.Dropout2d(0.2)
        )

        # Decoder con Attention Gates
        self.up4 = nn.ConvTranspose2d(f * 16, f * 8, kernel_size=2, stride=2)
        self.ag4 = AttentionGate(f_g=f * 8, f_l=f * 8, f_int=f * 4)
        self.dec4 = ConvBlock(f * 16, f * 8)

        self.up3 = nn.ConvTranspose2d(f * 8, f * 4, kernel_size=2, stride=2)
        self.ag3 = AttentionGate(f_g=f * 4, f_l=f * 4, f_int=f * 2)
        self.dec3 = ConvBlock(f * 8, f * 4)

        self.up2 = nn.ConvTranspose2d(f * 4, f * 2, kernel_size=2, stride=2)
        self.ag2 = AttentionGate(f_g=f * 2, f_l=f * 2, f_int=f)
        self.dec2 = ConvBlock(f * 4, f * 2)

        self.up1 = nn.ConvTranspose2d(f * 2, f, kernel_size=2, stride=2)
        self.ag1 = AttentionGate(f_g=f, f_l=f, f_int=f // 2)
        self.dec1 = ConvBlock(f * 2, f)

        # Head de segmentación final (logits sin sigmoid)
        self.out_conv = nn.Conv2d(f, out_channels, kernel_size=1)

    def forward(self, x):
        # Encoder
        e1 = self.enc1(x)
        e2 = self.enc2(self.pool1(e1))
        e3 = self.enc3(self.pool2(e2))
        e4 = self.enc4(self.pool3(e3))

        # Bottleneck
        b = self.bottleneck(self.pool4(e4))

        # Decoder + Attention
        d4 = self.up4(b)
        x4 = self.ag4(g=d4, x=e4)
        d4 = torch.cat((x4, d4), dim=1)
        d4 = self.dec4(d4)

        d3 = self.up3(d4)
        x3 = self.ag3(g=d3, x=e3)
        d3 = torch.cat((x3, d3), dim=1)
        d3 = self.dec3(d3)

        d2 = self.up2(d3)
        x2 = self.ag2(g=d2, x=e2)
        d2 = torch.cat((x2, d2), dim=1)
        d2 = self.dec2(d2)

        d1 = self.up1(d2)
        x1 = self.ag1(g=d1, x=e1)
        d1 = torch.cat((x1, d1), dim=1)
        d1 = self.dec1(d1)

        out = self.out_conv(d1)
        return out

class DiceLoss(nn.Module):
    """Función de pérdida SoftDice diferenciable para tensores continuos de probabilidad"""
    def __init__(self, smooth=1.0):
        super(DiceLoss, self).__init__()
        self.smooth = smooth

    def forward(self, logits, targets):
        probs = torch.sigmoid(logits)
        probs_flat = probs.view(-1)
        targets_flat = targets.view(-1)

        intersection = (probs_flat * targets_flat).sum()
        dice = (2.0 * intersection + self.smooth) / (probs_flat.sum() + targets_flat.sum() + self.smooth)
        return 1.0 - dice

class CombinedBCEDiceLoss(nn.Module):
    """Función de pérdida híbrida combinada: alpha * BCE + (1 - alpha) * SoftDice"""
    def __init__(self, alpha=0.5, smooth=1.0):
        super(CombinedBCEDiceLoss, self).__init__()
        self.alpha = alpha
        self.bce = nn.BCEWithLogitsLoss()
        self.dice = DiceLoss(smooth=smooth)

    def forward(self, logits, targets):
        loss_bce = self.bce(logits, targets)
        loss_dice = self.dice(logits, targets)
        total_loss = self.alpha * loss_bce + (1.0 - self.alpha) * loss_dice
        return total_loss, loss_bce, loss_dice

