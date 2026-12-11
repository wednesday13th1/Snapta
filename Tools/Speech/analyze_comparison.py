#!/usr/bin/env python3
"""PCM integrity only. This cannot score pronunciation/prosody or physical output latency."""
import argparse,array,json,math,pathlib,sys,wave

def analyze(root):
    results=[]
    for path in sorted(root.glob('*.wav')):
        with wave.open(str(path),'rb') as f:
            assert f.getsampwidth()==2
            channels,rate,frames=f.getnchannels(),f.getframerate(),f.getnframes()
            samples=array.array('h',f.readframes(frames))
            if sys.byteorder!='little':samples.byteswap()
        assert frames>0 and rate>0 and len(samples)==frames*channels
        peak=max(map(abs,samples),default=0);clipped=sum(abs(x)>=32767 for x in samples)
        active=[i//channels for i,x in enumerate(samples) if abs(x)>32]
        results.append({'file':path.name,'durationSeconds':frames/rate,'peakNormalized':peak/32768,'rmsNormalized':math.sqrt(sum((x/32768)**2 for x in samples)/max(1,len(samples))),
                        'clippedSamples':clipped,'leadingBelowThresholdMs':(active[0]/rate*1000 if active else frames/rate*1000),'trailingBelowThresholdMs':((frames-1-active[-1])/rate*1000 if active else frames/rate*1000),
                        'note':'Silence threshold is -60dBFS approximately; not proof of complete pronunciation. No frames trimmed.'})
    return results
if __name__=='__main__':
    p=argparse.ArgumentParser();p.add_argument('directory');a=p.parse_args();root=pathlib.Path(a.directory)
    result=analyze(root);assert len(result)>=6 and all(x['rmsNormalized']>0 for x in result)
    (root/'pcm-analysis.json').write_text(json.dumps(result,indent=2));print(json.dumps(result,indent=2))
