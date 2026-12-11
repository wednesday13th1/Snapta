#!/usr/bin/env python3
"""Offline, deterministic index build. Treat source strings as data, never verification.
Raw records (including duplicate senses/old IDs) are retained; only canonical words enter search.
"""
import argparse, collections, hashlib, json, os, pathlib, re, sqlite3, unicodedata

def normalized(text):
    return ''.join(c for c in unicodedata.normalize('NFKC',text).lower() if not c.isspace() and not unicodedata.category(c).startswith('P'))
def identity(row):return ('ja' if row.get('language') in (None,'日本語') else row['language'].lower())+':'+normalized(row['word'])
def terms(text, query=False):
    result=set()
    for run in re.findall(r'[^\W_]+',unicodedata.normalize('NFKC',text).lower()):
        if run.isascii():result.add('w'+run.encode().hex())
        if not query or len(run)==1:result.update('u'+format(ord(c),'x') for c in run)
        if len(run)>1:result.update('b'+format(ord(a),'x')+'z'+format(ord(b),'x') for a,b in zip(run,run[1:]))
    return sorted(result)
def fields(row):
    head=' '.join([row['word'],row.get('reading') or '']+(row.get('readingCandidates') or []))
    body=row.get('definition') or ''
    meta=' '.join([row.get('category') or '']+sum([(row.get(k) or []) for k in ['tags','relatedWords','visualFeatures','imageKeywords']],[]))
    return [' '.join(terms(x)) for x in [head,body,meta]]
def build(source, legacy, output, export_json=None):
    source,legacy,output=map(pathlib.Path,[source,legacy,output]);raw=source.read_bytes();old=legacy.read_bytes()
    imported=json.loads(raw);previous=json.loads(old)
    if not isinstance(imported,list):raise ValueError('Expected a JSON array')
    records=[];ids=set();canonical={};aliases={}
    for origin,rows in [('legacy',previous),('imported',imported)]:
        for row in rows:
            if not isinstance(row,dict):raise ValueError('Expected objects')
            for key in ['id','word','definition']:
                if not isinstance(row.get(key),str) or not row[key].strip():raise ValueError('Missing '+key)
            if row['id'] in ids:raise ValueError('Duplicate ID: '+row['id'])
            for key in ['readingCandidates','tags','relatedWords','visualFeatures','imageKeywords']:
                if row.get(key) is not None and (not isinstance(row[key],list) or not all(isinstance(x,str) for x in row[key])):raise ValueError('Invalid '+key)
            for key in ['photographable','releaseApproved']:
                if row.get(key) is not None and type(row[key]) is not bool:raise ValueError('Invalid '+key)
            if row.get('difficulty') is not None and (type(row['difficulty']) is not int or row['difficulty']<1):raise ValueError('Invalid difficulty')
            ids.add(row['id']);records.append((row,origin));key=identity(row)
            # Prefer the imported metadata for a repeated word; do not overwrite old saved card snapshots.
            # Multiple senses within the same import retain the first candidate and all raw senses.
            if key not in canonical or (origin=='imported' and canonical[key][1]=='legacy'):canonical[key]=(row,origin)
    for row,_ in records:aliases[row['id']]=canonical[identity(row)][0]['id']
    candidates=sorted([row for row,_ in canonical.values()],key=lambda x:x['id'])
    canonical_bytes=(json.dumps(candidates,ensure_ascii=False,separators=(',',':'))+'\n').encode()
    digest=hashlib.sha256(canonical_bytes).hexdigest()
    report={'schemaVersion':1,'dictionarySHA256':digest,'sourceSHA256':hashlib.sha256(raw).hexdigest(),'legacySHA256':hashlib.sha256(old).hexdigest(),
        'importedRecords':len(imported),'legacyRecords':len(previous),'rawRecords':len(records),'searchableWords':len(candidates),'aliases':len(aliases)-len(candidates),
        'sourceStatuses':dict(collections.Counter(r.get('sourceStatus','unknown') for r in imported)),
        'categoryStatuses':dict(collections.Counter(r.get('categoryStatus','unknown') for r in imported)),
        'categories':dict(collections.Counter(r.get('category','unknown') for r in imported)),
        'missingReadings':sum(not r.get('reading') for r in imported),'unknownDifficulty':sum(r.get('difficulty') is None for r in imported),
        'releaseApproved':sum(r.get('releaseApproved') is True for r in imported),
        'licenseClaims':dict(collections.Counter(str(r.get('license','unknown')) for r in imported)),
        'verification':'Source/licensing claims retained as supplied, not independently verified.'}
    output.parent.mkdir(parents=True,exist_ok=True);temp=output.with_suffix('.building.sqlite')
    if temp.exists():temp.unlink()
    con=sqlite3.connect(temp)
    try:
        con.executescript('''PRAGMA page_size=4096;PRAGMA journal_mode=OFF;
        CREATE TABLE metadata(key TEXT PRIMARY KEY,value TEXT NOT NULL);
        CREATE TABLE records(id TEXT PRIMARY KEY,origin TEXT NOT NULL,payload TEXT NOT NULL);
        CREATE TABLE entries(id TEXT UNIQUE NOT NULL,identity TEXT UNIQUE NOT NULL,language TEXT NOT NULL,difficulty INTEGER);
        CREATE TABLE aliases(id TEXT PRIMARY KEY,canonical_id TEXT NOT NULL);
        CREATE VIRTUAL TABLE search USING fts5(head,definition,metadata,content='',tokenize='ascii');''')
        with con:
            con.executemany('INSERT INTO records VALUES(?,?,?)',[(r['id'],o,json.dumps(r,ensure_ascii=False,separators=(',',':'))) for r,o in records])
            con.executemany('INSERT INTO aliases VALUES(?,?)',sorted(aliases.items()))
            for number,row in enumerate(candidates,1):
                value=row.get('difficulty');band=None if value is None else 1 if value<=1 else 2 if value==2 else 3
                con.execute('INSERT INTO entries(rowid,id,identity,language,difficulty) VALUES(?,?,?,?,?)',(number,row['id'],identity(row),row.get('language') or 'ja',band))
                con.execute('INSERT INTO search(rowid,head,definition,metadata) VALUES(?,?,?,?)',(number,*fields(row)))
            con.executemany('INSERT INTO metadata VALUES(?,?)',[(k,str(v)) for k,v in [('schemaVersion',1),('dictionarySHA256',digest),('wordCount',len(candidates)),('importedCount',len(imported))]])
            con.execute("INSERT INTO search(search,rank) VALUES('rank','bm25(8.0,2.0,1.0)')")
            con.execute("INSERT INTO search(search) VALUES('optimize')")
            con.execute("INSERT INTO search(search) VALUES('integrity-check')")
        if con.execute('PRAGMA integrity_check').fetchone()[0]!='ok':raise ValueError('SQLite integrity failure')
        con.execute('VACUUM')
    finally:con.close()
    os.replace(temp,output)
    manifest=output.with_suffix('.json');manifest.write_text(json.dumps(report,ensure_ascii=False,indent=2)+'\n')
    if export_json:pathlib.Path(export_json).write_bytes(canonical_bytes)
    return report
if __name__=='__main__':
    p=argparse.ArgumentParser();p.add_argument('--source',required=True);p.add_argument('--legacy',required=True);p.add_argument('--output',required=True);p.add_argument('--export-json');a=p.parse_args()
    print(json.dumps(build(a.source,a.legacy,a.output,a.export_json),ensure_ascii=False,indent=2))
