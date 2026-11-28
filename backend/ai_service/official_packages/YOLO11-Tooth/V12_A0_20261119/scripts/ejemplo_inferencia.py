#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""Prueba local explícita: NO es un servicio HTTP ni realiza uso clínico autónomo."""
from __future__ import annotations
import argparse
import json
from pathlib import Path
import sys

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / 'adaptador'))
from ADAPTADOR_INFERENCIA_V12 import DentiScanToothAdapterV12


def main():
    p = argparse.ArgumentParser(description='Ejemplo de inferencia YOLO11-Tooth para una imagen autorizada.')
    p.add_argument('--image', required=True, help='Ruta a radiografia panoramica autorizada.')
    p.add_argument('--device', default='cpu', choices=['cpu','cuda:0'])
    p.add_argument('--conf', type=float, default=0.25)
    p.add_argument('--output', help='Ruta segura opcional para guardar respuesta JSON clinica.')
    args=p.parse_args()
    adapter=DentiScanToothAdapterV12(
        checkpoint_path=ROOT/'modelo'/'best.pt',
        schema_path=ROOT/'adaptador'/'CONTRATO_INFERENCIA_V12.json',
    )
    result=adapter.segment_teeth(args.image, conf_threshold=args.conf,orientation='unknown',device=args.device)
    print('Version:',result['metadata']['model_version'])
    print('Dientes emitidos:',result['metadata']['total_teeth_detected'])
    print('Descartes registrados:',result['metadata']['discarded_detections_count'])
    print('Revision odontologica obligatoria; no diagnostica caries.')
    if args.output:
        out=Path(args.output)
        if out.exists():
            raise FileExistsError('Se evita sobrescribir un JSON clinico existente.')
        out.parent.mkdir(parents=True,exist_ok=True)
        with out.open('x',encoding='utf-8') as f:
            json.dump(result,f,ensure_ascii=False,indent=2)
        print('JSON guardado en ruta solicitada. Protegerlo como dato medico.')

if __name__=='__main__':
    main()
