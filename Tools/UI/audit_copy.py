#!/usr/bin/env python3
"""Fixed-copy inventory, not a screenshot/OCR measurement.
Existing card words, definitions, user folder names, accessibility strings and SF Symbol IDs are excluded.
Before is a read-only snapshot of the screens captured before editing this task.
"""
import argparse, pathlib, re, subprocess
CALL=re.compile(r'\b(?:Text|Label|Button|PrimaryButton|PhotoChoiceButton|ScreenHeader|Picker|TextField|DisclosureGroup|ProgressView|navigationTitle|LabeledField)\s*\(\s*(?:(?:title|label):\s*)?"((?:\\.|[^"\\])*)"')
def copy_text(text):
    values=[]
    for value in CALL.findall(text):
        value=re.sub(r'\\\([^)]*\)','',value)
        values.append(value.replace('\\n',''))
    return values
if __name__=='__main__':
    p=argparse.ArgumentParser();group=p.add_mutually_exclusive_group(required=True)
    group.add_argument('--before');group.add_argument('--before-ref');p.add_argument('--after',default='Snapta/Screens');a=p.parse_args()
    print('| Screen | Before | After | Reduction |');print('| --- | ---: | ---: | ---: |')
    total_before=total_after=0
    for new in sorted(pathlib.Path(a.after).glob('*.swift')):
        if a.before:
            old=pathlib.Path(a.before)/new.name
            if not old.exists():continue
            old_text=old.read_text()
        else:
            found=subprocess.run(['git','show',a.before_ref+':'+new.as_posix()],text=True,capture_output=True)
            if found.returncode:continue
            old_text=found.stdout
        b=sum(map(len,copy_text(old_text)));n=sum(map(len,copy_text(new.read_text())));total_before+=b;total_after+=n
        print(f'| {new.stem} | {b} | {n} | {(1-n/b)*100 if b else 0:.1f}% |')
    print(f'| Total | {total_before} | {total_after} | {(1-total_after/total_before)*100:.1f}% |')
