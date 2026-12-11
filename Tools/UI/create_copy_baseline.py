#!/usr/bin/env python3
"""Reconstruct this pass's UI baseline using unchanged protected business/data files."""
import argparse,pathlib,shutil,subprocess
root=pathlib.Path(__file__).resolve().parents[2]
p=argparse.ArgumentParser();p.add_argument('--output',type=pathlib.Path,default=pathlib.Path('/tmp/SnaptaCopyBaseline'));a=p.parse_args()
subprocess.run(['python3',str(root/'Tools/UI/verify_copy_integrity.py')],check=True)
source=a.output/'Snapta';source.mkdir(parents=True,exist_ok=True)
shutil.copytree(root/'Snapta',source,dirs_exist_ok=True)
base=root/'docs/ui-copy-comparison/baseline-ui'
for file in base.rglob('*.swift'):
 target=source/file.relative_to(base);target.parent.mkdir(parents=True,exist_ok=True);shutil.copyfile(file,target)
subprocess.run(['python3',str(root/'Tools/UI/make_test_project.py'),'--source-root',str(source),'--output',str(a.output/'Project')],check=True)
