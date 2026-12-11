#!/usr/bin/env python3
"""Count reviewed visible labels, not source-code literals or VoiceOver-only labels.
The inventory is an auditable transcription of screenshots. Raw AX/OCR traces are retained.
"""
import argparse, json, pathlib

def count(items):
    return sum(len(''.join(label.split())) for label in items)

def report(root, require_images=True):
    inventory=json.loads((root/'operation-copy.json').read_text())
    lines=['| 画面・状態 | 修正前 | 修正後 | 削減 |','| --- | ---: | ---: | ---: |']
    before=after=0
    names=set()
    for row in inventory['screens']:
        name=row['screen'];assert name not in names;names.add(name)
        if require_images:
            for phase in ['before','after']:assert (root/phase/(name+'.png')).is_file(), f'Missing screenshot: {phase}/{name}'
        b,a=count(row['before']),count(row['after']);before+=b;after+=a
        lines.append(f'| {name} | {b} | {a} | {(1-a/b)*100:.1f}% |')
    lines.append(f'| **合計（{len(names)}状態）** | **{before}** | **{after}** | **{(1-after/before)*100:.1f}%** |')
    return '\n'.join(lines)+'\n',before,after

if __name__=='__main__':
    p=argparse.ArgumentParser();p.add_argument('--root',type=pathlib.Path,default=pathlib.Path('docs/ui-copy-comparison'));p.add_argument('--draft',action='store_true');a=p.parse_args()
    markdown,before,after=report(a.root,not a.draft)
    if not a.draft:
        assert .30 <= 1-after/before <= .50, 'Aggregate visible-copy goal not met'
        (a.root/'counts.md').write_text(markdown)
    print(markdown)
