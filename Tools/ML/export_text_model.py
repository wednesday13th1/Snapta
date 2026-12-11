#!/usr/bin/env python3
"""Explicit opt-in download, fixed HF revision, full SentenceTransformer pooling/projection.
Exports Core ML + dictionary vectors + WordPiece vocabulary and parity fixtures.
"""
import argparse, hashlib, json, pathlib

def main():
    p=argparse.ArgumentParser();p.add_argument('--seed', required=True);p.add_argument('--revision', required=True, help='40-character Hugging Face commit hash')
    p.add_argument('--model', default='sentence-transformers/distiluse-base-multilingual-cased-v2');p.add_argument('--out',required=True)
    a=p.parse_args()
    if len(a.revision)!=40 or any(c not in '0123456789abcdef' for c in a.revision): p.error('Pin a full model commit hash')
    import torch, numpy as np, coremltools as ct
    from sentence_transformers import SentenceTransformer
    encoder=SentenceTransformer(a.model, revision=a.revision, device='cpu', trust_remote_code=False)
    encoder.eval(); tokenizer=encoder.tokenizer
    backend=json.loads(tokenizer.backend_tokenizer.to_str())
    if backend['model']['type']!='WordPiece' or backend.get('normalizer',{}).get('type')!='BertNormalizer': raise ValueError('Swift adapter supports BertNormalizer + WordPiece only')
    normalizer=backend['normalizer'];max_length=min(128,encoder.max_seq_length)
    encoder.max_seq_length=max_length
    class Wrapper(torch.nn.Module):
        def __init__(self): super().__init__();self.encoder=encoder
        def forward(self,input_ids,attention_mask): return self.encoder({'input_ids':input_ids,'attention_mask':attention_mask})['sentence_embedding']
    wrapper=Wrapper().eval()
    example=tokenizer(['日本の伝統文化'],padding='max_length',truncation=True,max_length=max_length,return_tensors='pt')
    inputs=(example['input_ids'].to(torch.int32),example['attention_mask'].to(torch.int32))
    with torch.no_grad(): traced=torch.jit.trace(wrapper,inputs,strict=False)
    model=ct.convert(traced,inputs=[ct.TensorType(name='input_ids',shape=(1,max_length),dtype=np.int32),ct.TensorType(name='attention_mask',shape=(1,max_length),dtype=np.int32)],outputs=[ct.TensorType(name='embedding')],convert_to='mlprogram',minimum_deployment_target=ct.target.iOS17,compute_precision=ct.precision.FLOAT16)
    model.user_defined_metadata['snapta.modelID']=a.model+'@'+a.revision
    out=pathlib.Path(a.out);out.mkdir(parents=True,exist_ok=True);model.save(str(out/'SnaptaTextEmbedding.mlpackage'))
    data=pathlib.Path(a.seed).read_bytes();words=json.loads(data)
    texts=[' '.join([w['word'],w.get('reading',''),w.get('definition',''),w.get('category','')]+w.get('tags',[])+w.get('relatedWords',[])) for w in words]
    vectors=encoder.encode(texts,convert_to_numpy=True,normalize_embeddings=False)
    fixtures=['木漏れ日と葉痕','日本の伝統文化。','Cybersecurity & architecture','École 東京 １２３','hello\tworld\n写真','Hello,世界!']
    manifest={'schemaVersion':1,'modelID':a.model+'@'+a.revision,'modelName':'SnaptaTextEmbedding','dictionarySHA256':hashlib.sha256(data).hexdigest(),'dimension':int(vectors.shape[1]),
      'tokenizer':{'vocab':backend['model']['vocab'],'lowercase':normalizer.get('lowercase',False),'stripAccents':normalizer.get('strip_accents') if normalizer.get('strip_accents') is not None else normalizer.get('lowercase',False),'chineseCharacters':normalizer.get('handle_chinese_chars',True),'maxLength':max_length,
        'fixtures':[{'text':s,'ids':tokenizer(s,padding='max_length',truncation=True,max_length=max_length)['input_ids']} for s in fixtures]},
      'vectors':{w['id']:v.tolist() for w,v in zip(words,vectors)}}
    (out/'text-embedding.json').write_text(json.dumps(manifest,ensure_ascii=False,separators=(',',':')))
    # Conversion parity is required before distribution, not assumed after a successful conversion.
    scores=[]
    for text in fixtures:
        inputs=tokenizer(text,padding='max_length',truncation=True,max_length=max_length,return_tensors='np')
        actual=model.predict({k:inputs[k].astype(np.int32) for k in ('input_ids','attention_mask')})['embedding'].ravel()
        expected=encoder.encode([text])[0]
        similarity=float(np.dot(actual,expected)/(np.linalg.norm(actual)*np.linalg.norm(expected)))
        scores.append({'text':text,'cosineParity':similarity})
    (out/'text-conversion-report.json').write_text(json.dumps(scores,ensure_ascii=False,indent=2))
    if min(x['cosineParity'] for x in scores)<.99: raise RuntimeError('Converted model parity below .99; do not ship')
    print('Exported. Keep Apache-2.0 license/NOTICE with distribution. Validate retrieval on held-out Japanese themes.')
if __name__=='__main__':main()
