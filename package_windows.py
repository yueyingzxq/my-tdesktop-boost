# -*- coding: utf-8 -*-
import os
import sys
import shutil
import zipfile

try:
    if hasattr(sys.stdout, 'reconfigure'):
        sys.stdout.reconfigure(encoding='utf-8', errors='replace')
    if hasattr(sys.stderr, 'reconfigure'):
        sys.stderr.reconfigure(encoding='utf-8', errors='replace')
except Exception:
    pass

def log(msg):
    try:
        print(str(msg))
    except Exception:
        try:
            print(str(msg).encode('ascii', errors='backslashreplace').decode('ascii'))
        except Exception:
            pass

def main():
    log("=== Windows Packaging Script ===")
    workspace = os.environ.get('GITHUB_WORKSPACE', os.getcwd())
    tbuild = os.environ.get('TBUILD', os.path.join(workspace, 'TBuild'))
    repo_name = os.environ.get('REPO_NAME', 'my-tdesktop-boost')
    
    candidate_repo_dirs = [
        os.path.join(tbuild, repo_name),
        os.path.join(workspace, repo_name),
        workspace,
        os.getcwd()
    ]
    repo_dir = None
    for d in candidate_repo_dirs:
        if os.path.isfile(os.path.join(d, '新手使用指南.txt')) or os.path.isfile(os.path.join(d, 'update.bat')) or os.path.isfile(os.path.join(d, 'README.md')):
            repo_dir = d
            break
            
    log(f"Workspace: {workspace}")
    log(f"Repo Dir: {repo_dir}")
    
    artifact_dir = os.path.join(workspace, 'artifact')
    os.makedirs(artifact_dir, exist_ok=True)
    
    # 1. Check binaries (Telegram.exe, Updater.exe, and modules/x64/TelegramWidgetHelper.exe)
    binaries = ['Telegram.exe', 'Updater.exe', os.path.join('modules', 'x64', 'TelegramWidgetHelper.exe')]
    possible_out_dirs = [
        artifact_dir,
        os.path.join(tbuild, repo_name, 'out', 'Release'),
        os.path.join(workspace, 'out', 'Release')
    ]
    for b in binaries:
        dst = os.path.join(artifact_dir, b)
        if not os.path.isfile(dst):
            os.makedirs(os.path.dirname(dst), exist_ok=True)
            for d in possible_out_dirs:
                src = os.path.join(d, b)
                if os.path.isfile(src):
                    log(f"Copying {b} from {d} -> {artifact_dir}")
                    shutil.copy2(src, dst)
                    break
        if os.path.isfile(dst):
            log(f"Found binary: {dst} ({os.path.getsize(dst):,} bytes)")
        else:
            log(f"WARNING: Binary {b} not found yet in {artifact_dir} or out dirs!")

    # 2. Copy user-facing docs and scripts
    user_files = ['新手使用指南.txt', '一键更新.bat', 'update.bat', 'update.ps1', 'README.md']
    if repo_dir:
        for fname in user_files:
            src = os.path.join(repo_dir, fname)
            if os.path.isfile(src):
                dst = os.path.join(artifact_dir, fname)
                log(f"Copying user asset: {fname} -> {dst}")
                shutil.copy2(src, dst)
        # Also copy 新手使用指南.txt to QuickStart_Guide.txt for non-ASCII safety on Release upload
        guide_src = os.path.join(repo_dir, '新手使用指南.txt')
        if os.path.isfile(guide_src):
            shutil.copy2(guide_src, os.path.join(artifact_dir, 'QuickStart_Guide.txt'))
            log("Copied QuickStart_Guide.txt")

    # 3. Create Telegram_x64_qt6.zip preserving subdirectories (e.g. modules/x64/...)
    zip_path = os.path.join(artifact_dir, 'Telegram_x64_qt6.zip')
    log(f"Creating zip package: {zip_path}")
    
    files_to_zip = []
    for root, _, filenames in os.walk(artifact_dir):
        for fname in filenames:
            if fname.lower().endswith('.zip'):
                continue
            fpath = os.path.join(root, fname)
            rel_path = os.path.relpath(fpath, artifact_dir).replace('\\', '/')
            files_to_zip.append((fpath, rel_path))
    files_to_zip.sort(key=lambda item: item[1])
            
    log(f"Files to include in zip ({len(files_to_zip)}): {[r for _, r in files_to_zip]}")
    with zipfile.ZipFile(zip_path, 'w', compression=zipfile.ZIP_DEFLATED, compresslevel=6) as zf:
        for fpath, rel_path in files_to_zip:
            log(f"  Adding: {rel_path} ({os.path.getsize(fpath):,} bytes)...")
            zf.write(fpath, arcname=rel_path)
            
    log(f"Zip created successfully! Size: {os.path.getsize(zip_path):,} bytes")
    log("=== Packaging complete ===")

if __name__ == '__main__':
    main()
