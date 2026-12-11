#!/usr/bin/env python3
"""Export ONE pinned SigLIP2 checkpoint for compatible image/text vectors.
No image training on JSON. No invented calibration or external image download.
"""
import argparse, hashlib, json, pathlib

def main():
    p=argparse.ArgumentParser();p.add_argument('--seed',required=True);p.add_argument('--revision',required=True);p.add_argument('--out',required=True)
    p.add_argument('--validation-pairs',help='Local licensed images: [{image,wordID,label,split,group}], split=calibration/test')
    a=p.parse_args()
    if len(a.revision)!=40 or any(c not in '0123456789abcdef' for c in a.revision):p.error('Pin a full model commit hash')
    import numpy as np, torch, coremltools as ct
    from transformers import AutoModel, AutoProcessor
    from PIL import Image, ImageOps
    checkpoint='google/siglip2-base-patch16-224';model_id=checkpoint+'@'+a.revision
    model=AutoModel.from_pretrained(checkpoint,revision=a.revision,trust_remote_code=False,attn_implementation='eager').eval()
    processor=AutoProcessor.from_pretrained(checkpoint,revision=a.revision,trust_remote_code=False)
    data=pathlib.Path(a.seed).read_bytes();words=json.loads(data)
    texts=[' '.join([w['word'],w.get('definition','')]+w.get('visualFeatures',[])+w.get('imageKeywords',[])) for w in words]
    with torch.no_grad():
        inputs=processor.tokenizer(texts,padding='max_length',truncation=True,max_length=64,return_tensors='pt')
        vectors=model.get_text_features(**inputs).numpy()
    mean=torch.tensor(processor.image_processor.image_mean).view(1,3,1,1)
    std=torch.tensor(processor.image_processor.image_std).view(1,3,1,1)
    class ImageEncoder(torch.nn.Module):
        def __init__(self):super().__init__();self.model=model;self.register_buffer('mean',mean);self.register_buffer('std',std)
        def forward(self,image):return self.model.get_image_features(pixel_values=(image-self.mean)/self.std)
    wrapper=ImageEncoder().eval();example=torch.rand(1,3,224,224)
    with torch.no_grad():traced=torch.jit.trace(wrapper,example,strict=False)
    exported=ct.convert(traced,inputs=[ct.ImageType(name='image',shape=example.shape,scale=1/255.0,color_layout=ct.colorlayout.RGB)],outputs=[ct.TensorType(name='embedding')],minimum_deployment_target=ct.target.iOS17,convert_to='mlprogram',compute_precision=ct.precision.FLOAT16)
    exported.user_defined_metadata['snapta.modelID']=model_id
    out=pathlib.Path(a.out);out.mkdir(parents=True,exist_ok=True);exported.save(str(out/'SnaptaSigLIPImage.mlpackage'))
    manifest={'modelID':model_id,'imageModel':'SnaptaSigLIPImage','inputName':'image','outputName':'embedding','width':224,'height':224,'dimension':int(vectors.shape[1]),'dictionarySHA256':hashlib.sha256(data).hexdigest(),'vectors':{w['id']:v.tolist() for w,v in zip(words,vectors)},'calibration':None}
    # Runtime uses centered square crop. Match that exact pipeline in parity and threshold evaluation.
    report=[];scores=[];by_id=manifest['vectors']
    if a.validation_pairs:
        for pair in json.loads(pathlib.Path(a.validation_pairs).read_text()):
            image_path=pathlib.Path(a.validation_pairs).parent/pair['image']
            image=ImageOps.fit(ImageOps.exif_transpose(Image.open(image_path)).convert('RGB'),(224,224),method=Image.Resampling.BICUBIC)
            actual=exported.predict({'image':image})['embedding'].ravel()
            tensor=torch.from_numpy(np.asarray(image).copy()).permute(2,0,1).unsqueeze(0).float()/255
            with torch.no_grad():expected=wrapper(tensor).numpy().ravel()
            cosine=lambda x,y:float(np.dot(x,y)/(np.linalg.norm(x)*np.linalg.norm(y)))
            report.append({'image':pair['image'],'cosineParity':cosine(actual,expected)})
            scores.append({**pair,'imageSHA256':hashlib.sha256(image_path.read_bytes()).hexdigest(),'similarity':cosine(actual,np.array(by_id[pair['wordID']])),'modelID':model_id})
        if min(x['cosineParity'] for x in report)<.99:raise RuntimeError('Conversion parity below .99; do not ship')
    (out/'multimodal-index.json').write_text(json.dumps(manifest,ensure_ascii=False,separators=(',',':')))
    (out/'multimodal-conversion-report.json').write_text(json.dumps({'status':'evaluated' if report else 'NOT VALIDATED: supply licensed real image pairs','parity':report},ensure_ascii=False,indent=2))
    if scores:(out/'image-scores.json').write_text(json.dumps(scores,ensure_ascii=False,indent=2))
    print('Automatic decisions remain DISABLED until calibrate_image_matching.py succeeds. Preserve Apache-2.0 license/NOTICE.')
if __name__=='__main__':main()
