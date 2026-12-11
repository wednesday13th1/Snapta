#!/usr/bin/env python3
"""Validate, retain unverified provenance, and split connected word/near-duplicate groups.
No network, generated words, or automatic verification. All outputs are reproducible.
"""
import argparse, collections, hashlib, json, pathlib, random, re, unicodedata

def normalize(text):
    return ''.join(c for c in unicodedata.normalize('NFKC', text).casefold() if not c.isspace())

def prepare(seed, training, out):
    words = json.loads(pathlib.Path(seed).read_text())
    rows = json.loads(pathlib.Path(training).read_text())
    if not isinstance(words, list) or not isinstance(rows, list): raise ValueError('Expected JSON arrays')
    clean, identities, ids = [], {}, set()
    for word in words:
        for field in ('id', 'word', 'definition'):
            if not isinstance(word.get(field), str) or not word[field].strip(): raise ValueError(f'Missing {field}')
        identity = (word.get('language', 'ja'), normalize(word['word']))
        if word['id'] in ids: raise ValueError('Duplicate dictionary ID: ' + word['id'])
        ids.add(word['id'])
        if identity in identities:
            if normalize(word['definition']) != normalize(identities[identity]['definition']): raise ValueError('Conflicting definitions')
            continue
        identities[identity] = word; clean.append(word)
    # Union connected samples sharing the same headword, normalized text, or near-identical character trigrams.
    samples = []
    for row in rows:
        if not isinstance(row.get('text'), str) or not isinstance(row.get('label'), str): raise ValueError('Invalid training row')
        text = row['text'].strip(); label = row['label'].strip()
        if not text or not label: continue
        matched = [w for w in clean if text.startswith(w['word'] + ' ') or text == w['word']]
        group = matched[0]['id'] if matched else normalize(text.split()[0])
        samples.append({'text': text, 'label': label, 'group': group})
    parent = list(range(len(samples)))
    def root(i):
        while i != parent[i]: parent[i] = parent[parent[i]]; i = parent[i]
        return i
    def grams(text):
        text = normalize(text); return {text[i:i+3] for i in range(max(1,len(text)-2))}
    for i, a in enumerate(samples):
        for j, b in enumerate(samples[:i]):
            ga, gb = grams(a['text']), grams(b['text'])
            if a['group'] == b['group'] or normalize(a['text']) == normalize(b['text']) or len(ga & gb) / max(1,len(ga | gb)) >= .8:
                if a['label'] != b['label']: raise ValueError('Conflicting labels in similar samples')
                parent[root(i)] = root(j)
    groups = collections.defaultdict(list)
    for i,s in enumerate(samples): groups[root(i)].append(s)
    by_label = collections.defaultdict(list)
    for group in groups.values(): by_label[group[0]['label']].append(group)
    splits = {k: [] for k in ('train', 'validation', 'test')}
    rng = random.Random(42)
    for label, groups in sorted(by_label.items()):
        rng.shuffle(groups)
        n = len(groups)
        if n < 2: raise ValueError(f'{label}: need at least 2 independent groups')
        ntest, nval = max(1, round(n*.15)), (max(1, round(n*.15)) if n>=3 else 0)
        for i, group in enumerate(groups):
            split = 'test' if i < ntest else 'validation' if i < ntest+nval else 'train'
            splits[split].extend(group)
    out = pathlib.Path(out); out.mkdir(parents=True, exist_ok=True)
    # All duplicate and variant rows stay together; remove exact duplicate rows within each split.
    for name, samples in splits.items():
        unique = {(normalize(x['text']), x['label']): x for x in samples}
        splits[name] = list(unique.values())
        (out/f'{name}.json').write_text(json.dumps([{'text':x['text'], 'label':x['label']} for x in unique.values()], ensure_ascii=False, indent=2))
    report = {'seedSHA256': hashlib.sha256(pathlib.Path(seed).read_bytes()).hexdigest(), 'dictionaryWords': len(clean),
              'sourceStatuses': dict(collections.Counter(w.get('sourceStatus','unknown') for w in clean)),
              'groups': {name: sorted(set(x['group'] for x in samples)) for name,samples in splits.items()},
              'counts': {name: dict(collections.Counter(x['label'] for x in samples)) for name,samples in splits.items()},
              'warning': 'Tiny unverified seed. Metrics are exploratory, not evidence of production accuracy.'}
    (out/'split-report.json').write_text(json.dumps(report, ensure_ascii=False, indent=2))
    (out/'dictionary.json').write_text(json.dumps(clean, ensure_ascii=False, indent=2))
    return report

if __name__ == '__main__':
    p=argparse.ArgumentParser();p.add_argument('--seed', required=True);p.add_argument('--training', required=True);p.add_argument('--out', required=True)
    a=p.parse_args();print(json.dumps(prepare(a.seed,a.training,a.out),ensure_ascii=False,indent=2))
