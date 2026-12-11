#!/usr/bin/env python3
import html,json,pathlib
from compare_visible_copy import report,count
root=pathlib.Path('docs/ui-copy-comparison')
text,b,a=report(root);(root/'counts.md').write_text(text)
rows=json.loads((root/'operation-copy.json').read_text())['screens']
options=''.join(f'<option value="{html.escape(r["screen"])}">{html.escape(r["screen"])}</option>' for r in rows)
data=json.dumps(rows,ensure_ascii=False).replace('<','\\u003c')
page='''<!doctype html><html lang="ja"><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><title>Snapta 操作テキスト比較</title>
<style>body{font:16px system-ui;margin:24px;color:#202a31;background:#faf9f5}main{max-width:1100px;margin:auto}select{font:inherit;padding:10px;min-height:44px}section{display:grid;grid-template-columns:1fr 1fr;gap:20px}figure{margin:0}img{width:100%;height:auto;border:1px solid #ddd}figcaption{font-weight:bold;padding:14px 0}p{line-height:1.7}small{display:block;color:#555}ul{padding-left:24px}#labels{align-items:start}@media(max-width:600px){body{margin:12px}section{gap:8px}}</style>
<main><h1>Snapta 操作テキスト比較</h1>
<p>同じiPhone 17 Pro、402×874pt、同じカード・入力・設定で比較。カード本文、読み、フォルダ名、数値、安全上の注意を除いた、実際に見える操作ラベルを集計しています。</p>
<p><strong>36状態：BEFORE字 → AFTER字（RATE%減）</strong></p>
<label>画面 <select id="screen">OPTIONS</select></label><p id="metric"></p>
<section><figure><figcaption>修正前</figcaption><img id="before" alt="修正前の画面"></figure><figure><figcaption>修正後</figcaption><img id="after" alt="修正後の画面"></figure></section>
<h2>集計した操作テキスト</h2><section id="labels"><div><h3>修正前</h3><ul id="before-copy"></ul></div><div><h3>修正後</h3><ul id="after-copy"></ul></div></section>
<small>空白は字数に含めません。アイコンのみの操作は0字ですがVoiceOverラベルは保持しています。OCRの誤認識、分割文字、淡い無効ボタンは画面写真とアクセシビリティ情報で照合・補正。画面単位の割合には幅があり、30〜50%は36状態の合計に対する達成値です。最小限の画面はそのまま残しています。</small>
<p><a href="README.md">条件・注意事項・テスト結果</a> · <a href="operation-copy.json">集計の全内訳</a> · <a href="counts.md">全画面の字数表</a></p></main>
<script>const rows=DATA;const select=document.querySelector('#screen');function size(a){return a.reduce((s,t)=>s+t.replace(/\\s/g,'').length,0)}function show(){let r=rows.find(r=>r.screen===select.value);for(let phase of ['before','after']){document.querySelector('#'+phase).src=phase+'/'+r.screen+'.png';let list=document.querySelector('#'+phase+'-copy');list.replaceChildren(...r[phase].map(t=>{let li=document.createElement('li');li.textContent=t;return li}))}let b=size(r.before),a=size(r.after);document.querySelector('#metric').textContent=b+'字 → '+a+'字（'+((1-a/b)*100).toFixed(1)+'%減）'}select.addEventListener('change',show);show()</script></html>'''
page=page.replace('BEFORE',str(b)).replace('AFTER',str(a)).replace('RATE',f'{(1-a/b)*100:.1f}').replace('OPTIONS',options).replace('DATA',data)
(root/'index.html').write_text(page)
print(f'{len(rows)} states: {b} -> {a}, {(1-a/b)*100:.1f}%')
