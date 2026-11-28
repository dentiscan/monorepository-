import os
import hashlib
import re

source_root = r'C:\Project\Proyecto_de_tesis_TP1\DIENTE 3D'
target_root = r'C:\Project\Proyecto_de_tesis_TP1\frontend\assets\models'

def get_hash(path):
    h = hashlib.sha256()
    with open(path, 'rb') as f:
        while chunk := f.read(65536):
            h.update(chunk)
    return h.hexdigest()

def normalize_name(src_name):
    name = src_name
    name = re.sub(r'\(.*?\)', '', name)
    name = name.replace(' ', '')
    s1 = re.sub('(.)([A-Z][a-z]+)', r'\1_\2', name)
    s2 = re.sub('([a-z0-9])([A-Z])', r'\1_\2', s1).lower()
    return s2

mapping_table = []
changed_count = 0
identical_count = 0

for sev in ['d0', 'd1', 'd2', 'd3', 'd4']:
    src_dir = os.path.join(source_root, sev.upper())
    tgt_dir = os.path.join(target_root, sev.lower())
    
    src_files = os.listdir(src_dir)
    tgt_files = os.listdir(tgt_dir)
    
    for sf in sorted(src_files):
        if not sf.endswith('.glb'):
            continue
        norm = normalize_name(sf)
        sf_path = os.path.join(src_dir, sf)
        tf_path = os.path.join(tgt_dir, norm)
        
        src_size = os.path.getsize(sf_path)
        src_sha = get_hash(sf_path)
        
        tgt_exists = os.path.exists(tf_path)
        if tgt_exists:
            tgt_size = os.path.getsize(tf_path)
            tgt_sha = get_hash(tf_path)
            is_same = (src_sha == tgt_sha)
            if is_same:
                identical_count += 1
                status = 'IDENTICAL'
            else:
                changed_count += 1
                status = 'CHANGED'
        else:
            tgt_size = 0
            tgt_sha = 'MISSING'
            status = 'NEW_TARGET'
            changed_count += 1
            
        mapping_table.append({
            'sev': sev.upper(),
            'src_name': sf,
            'tgt_name': norm,
            'status': status,
            'src_size': src_size,
            'tgt_size': tgt_size,
            'src_sha': src_sha,
            'tgt_sha': tgt_sha
        })

print(f"TOTAL PAIRS ANALYZED: {len(mapping_table)}")
print(f"IDENTICAL: {identical_count}")
print(f"CHANGED / DIFFERENT: {changed_count}")
print("\nDETAILED BREAKDOWN BY SEVERITY:")
for item in mapping_table:
    if item['status'] != 'IDENTICAL':
        diff_bytes = item['src_size'] - item['tgt_size']
        print(f"[{item['sev']}] {item['src_name']:42} -> {item['tgt_name']:30} | {item['status']} | Old: {item['tgt_size']} B, New: {item['src_size']} B ({diff_bytes:+d} B) | Old SHA: {item['tgt_sha'][:10]}..., New SHA: {item['src_sha'][:10]}...")
    else:
        print(f"[{item['sev']}] {item['src_name']:42} -> {item['tgt_name']:30} | {item['status']} ({item['src_size']} B)")

