#!/usr/bin/env python3
"""Select thresholds on calibration pairs only; report independent test measurements.
Similarity is NOT a probability. Image groups must not cross the two partitions.
"""
import argparse, json, math, pathlib

def calibrate(rows,min_pairs=100):
    cal=[x for x in rows if x['split']=='calibration'];test=[x for x in rows if x['split']=='test']
    if len(cal)<min_pairs or len(test)<min_pairs: raise ValueError('Insufficient independent calibration/test image pairs')
    if {x['group'] for x in cal}&{x['group'] for x in test}:raise ValueError('Image group leakage')
    if {x.get('imageSHA256') for x in cal if x.get('imageSHA256')}&{x.get('imageSHA256') for x in test if x.get('imageSHA256')}:raise ValueError('Identical image leakage')
    models={x['modelID'] for x in rows}
    if len(models)!=1:raise ValueError('Mixed embedding spaces')
    if any(not math.isfinite(x['similarity']) or not -1<=x['similarity']<=1 or type(x['label']) is not bool for x in rows):raise ValueError('Invalid score/label')
    if any(not any(x['label'] for x in part) or not any(not x['label'] for x in part) for part in [cal,test]):raise ValueError('Each partition needs positive and negative pairs')
    def metrics(part,t):
        tp=sum(x['label'] and x['similarity']>=t for x in part);fp=sum(not x['label'] and x['similarity']>=t for x in part)
        return {'precision':tp/max(1,tp+fp),'recall':tp/sum(x['label'] for x in part),'accepted':tp+fp}
    thresholds=sorted(set(x['similarity'] for x in cal))
    high=next((t for t in thresholds if metrics(cal,t)['precision']>=.95 and metrics(cal,t)['accepted']>=10),None)
    if high is None:raise ValueError('No adequately supported high-relevance threshold; keep auto-setting disabled')
    candidates=[t for t in thresholds if t<high and metrics(cal,t)['recall']>=.9]
    if not candidates:raise ValueError('No distinct medium threshold')
    medium=max(candidates)
    if metrics(test,high)['precision']<.95:raise ValueError('Held-out precision gate failed; do not enable automatic selection')
    return {'modelID':next(iter(models)),'validationSamples':len(cal),'medium':medium,'high':high}, {'calibrationHigh':metrics(cal,high),'testHigh':metrics(test,high),'testMedium':metrics(test,medium),'testSamples':len(test)}
if __name__=='__main__':
    p=argparse.ArgumentParser();p.add_argument('--scores',required=True);p.add_argument('--manifest',required=True);a=p.parse_args()
    calibration,report=calibrate(json.loads(pathlib.Path(a.scores).read_text()))
    path=pathlib.Path(a.manifest);manifest=json.loads(path.read_text())
    if manifest['modelID']!=calibration['modelID']:raise ValueError('Manifest model mismatch')
    manifest['calibration']=calibration;path.write_text(json.dumps(manifest,ensure_ascii=False,separators=(',',':')))
    path.with_name('image-calibration-report.json').write_text(json.dumps(report,indent=2))
