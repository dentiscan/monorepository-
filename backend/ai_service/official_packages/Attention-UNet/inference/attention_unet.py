# models/attention_unet.py
# Arquitectura Attention U-Net para DentiScan (Compatible con Checkpoint V17)
import torch
import torch.nn as nn
import torch.nn.functional as F

class DoubleConv(nn.Module):
    def __init__(self, ci, co):
        super().__init__()
        self.seq = nn.Sequential(
            nn.Conv2d(ci, co, 3, padding=1, bias=False),
            nn.GroupNorm(4, co),
            nn.ReLU(inplace=True),
            nn.Conv2d(co, co, 3, padding=1, bias=False),
            nn.GroupNorm(4, co),
            nn.ReLU(inplace=True)
        )
    def forward(self, x):
        return self.seq(x)

class Gate(nn.Module):
    def __init__(self, c_g, c_x, c_mid):
        super().__init__()
        self.g = nn.Conv2d(c_g, c_mid, 1, bias=False)
        self.x = nn.Conv2d(c_x, c_mid, 1, bias=False)
        self.psi = nn.Sequential(
            nn.ReLU(inplace=True),
            nn.Conv2d(c_mid, 1, 1),
            nn.Sigmoid()
        )
    def forward(self, g, x):
        return x * self.psi(self.g(g) + self.x(x))

class Up(nn.Module):
    def __init__(self, c_in, c_skip, c_out):
        super().__init__()
        self.reduce = nn.Conv2d(c_in, c_out, 1)
        self.att = Gate(c_out, c_skip, max(4, c_out // 2))
        self.refine = DoubleConv(c_out + c_skip, c_out)
    def forward(self, x, skip):
        x = F.interpolate(x, size=skip.shape[2:], mode='bilinear', align_corners=False)
        x = self.reduce(x)
        return self.refine(torch.cat([x, self.att(x, skip)], dim=1))

class AttentionUNet(nn.Module):
    def __init__(self, in_channels=1, base_channels=16):
        super().__init__()
        b = base_channels
        self.pool = nn.MaxPool2d(2)
        self.enc1 = DoubleConv(in_channels, b)
        self.enc2 = DoubleConv(b, 2 * b)
        self.enc3 = DoubleConv(2 * b, 4 * b)
        self.enc4 = DoubleConv(4 * b, 8 * b)
        self.bridge = DoubleConv(8 * b, 16 * b)
        self.up4 = Up(16 * b, 8 * b, 8 * b)
        self.up3 = Up(8 * b, 4 * b, 4 * b)
        self.up2 = Up(4 * b, 2 * b, 2 * b)
        self.up1 = Up(2 * b, b, b)
        self.out = nn.Conv2d(b, 1, 1)

    def forward(self, x):
        s1 = self.enc1(x)
        s2 = self.enc2(self.pool(s1))
        s3 = self.enc3(self.pool(s2))
        s4 = self.enc4(self.pool(s3))
        z = self.bridge(self.pool(s4))
        z = self.up4(z, s4)
        z = self.up3(z, s3)
        z = self.up2(z, s2)
        z = self.up1(z, s1)
        return self.out(z)

def build_model(base_channels=16):
    return AttentionUNet(in_channels=1, base_channels=base_channels)
