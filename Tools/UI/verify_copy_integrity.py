#!/usr/bin/env python3
"""Fail if a UI-copy pass changes business/data resources or removes important notices."""
import hashlib,json,pathlib
root=pathlib.Path(__file__).resolve().parents[2]
review=root/'docs/ui-copy-comparison'
expected=json.loads((review/'protected-hashes.json').read_text())
changed=[name for name,digest in expected.items() if hashlib.sha256((root/name).read_bytes()).hexdigest()!=digest]
assert not changed, f'Protected source/data changed: {changed}'
text='\n'.join(p.read_text() for folder in ['Screens','Components'] for p in (root/'Snapta'/folder).glob('*.swift'))
notices=[
 '意味・出典は未確認', 'まだ公開できません', '写真は自分だけに保存', '写真は自動公開されません',
 '意味や読みが違うことがあります。大人と確認して使おう。', '写真が2枚必要です',
 '確認済みのことばが見つかりませんでした。',
 '意味に合う写真か確認してください。', '関連性は低めです。この写真も使えます。',
 '確認済みの読みがない語は、Apple音声で表記から読み上げます。入力した読みは辞書の確認済み情報とは区別します。',
 '高品質の声がない場合は標準の声を使います。端末の設定で追加した声も自動で確認します。',
 'SSMLの発話は試聴で比較してください。利用できない場合は通常の読み上げになります。',
 'スピーカーから聞こえるまでの実測値ではありません。', '出典・利用条件', '利用条件: '
]
for notice in notices: assert notice in text, f'Missing notice: {notice}'
for field in ['word.source', 'word.license', 'word.licenseURL', 'word.readingCandidates', 'word.sourceStatus']:
 assert field in (root/'Snapta/Components/DictionaryInfoView.swift').read_text(), f'Metadata removed: {field}'
# Layout-only test factories are gated out of Release; ordinary debug app cannot opt in.
app=(root/'Snapta/App/SnaptaApp.swift').read_text()
assert '#if DEBUG' in app and 'com.snapta.uiqa' in app and 'SNAPTA_COPY_REVIEW' in app
print(f'PASS: {len(expected)} model/service/resource hashes, {len(notices)} important notices, dictionary metadata, QA-only entry gate')

for old in (review/'baseline-ui/Design').glob('*.swift'):
 current=(root/'Snapta/Design'/old.name).read_text()
 current=current.replace('\n                .background { KeyboardDismissalAnchor().frame(width: 0, height: 0).allowsHitTesting(false) }', '')
 assert old.read_text() == current, 'Design/font system changed'
before=(review/'baseline-ui/Components/WordCard.swift').read_text().split('VStack(spacing: compact ? 3 : 7)',1)[1]
after=(root/'Snapta/Components/WordCard.swift').read_text().split('VStack(spacing: compact ? 3 : 7)',1)[1]
assert before == after, 'Card typography or data presentation changed'
print('PASS: unchanged design system and card word/reading typography')
