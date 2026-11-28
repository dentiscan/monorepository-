import os
import shutil
import hashlib
import re

source_root = r'C:\Project\Proyecto_de_tesis_TP1\DIENTE 3D'
target_root = r'C:\Project\Proyecto_de_tesis_TP1\frontend\assets\models'
backup_root = r'C:\Project\Proyecto_de_tesis_TP1\backups\assets_models_backup_20261113_pre_update'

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

# Step 1: Backup current assets
print(f"Creating backup of existing models to {backup_root}...")
if os.path.exists(backup_root):
    shutil.rmtree(backup_root)
shutil.copytree(target_root, backup_root)
print("Backup created successfully.")

# Step 2: Copy and normalize updated models
severities = ['d0', 'd1', 'd2', 'd3', 'd4']
updated_count = 0
unchanged_count = 0

for sev in severities:
    src_dir = os.path.join(source_root, sev.upper())
    tgt_dir = os.path.join(target_root, sev.lower())
    os.makedirs(tgt_dir, exist_ok=True)
    
    src_files = os.listdir(src_dir)
    for sf in sorted(src_files):
        if not sf.endswith('.glb'):
            continue
        norm_name = normalize_name(sf)
        sf_path = os.path.join(src_dir, sf)
        tf_path = os.path.join(tgt_dir, norm_name)
        
        src_sha = get_hash(sf_path)
        tgt_sha = get_hash(tf_path) if os.path.exists(tf_path) else None
        
        if src_sha != tgt_sha:
            shutil.copy2(sf_path, tf_path)
            new_sha = get_hash(tf_path)
            assert new_sha == src_sha, f"Verification failed for {norm_name}!"
            updated_count += 1
            print(f"[{sev.upper()}] UPDATED: {sf} -> {norm_name} ({os.path.getsize(tf_path)} bytes)")
        else:
            unchanged_count += 1
            print(f"[{sev.upper()}] UNCHANGED: {norm_name} (already matches)")

print(f"\nReplacement complete: {updated_count} updated, {unchanged_count} unchanged (Total: {updated_count + unchanged_count})")

