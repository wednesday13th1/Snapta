import hashlib,json,pathlib,sqlite3,tempfile,unittest
from test_pipeline import load,ROOT
builder=load('build_dictionary_index')
class DictionaryImportTests(unittest.TestCase):
    def test_packaged_records_preserve_every_supplied_field(self):
        source=ROOT/'Tools/ML/data/snapta_dictionary_30000.json'
        words=json.loads(source.read_text());manifest=json.loads((ROOT/'Snapta/Resources/snapta_dictionary.json').read_text())
        self.assertEqual(len(words),30000)
        self.assertEqual(manifest['sourceSHA256'],hashlib.sha256(source.read_bytes()).hexdigest())
        with sqlite3.connect(f'file:{ROOT}/Snapta/Resources/snapta_dictionary.sqlite?mode=ro',uri=True) as con:
            raw={key:json.loads(payload) for key,payload in con.execute("select id,payload from records where origin='imported'")}
            self.assertEqual(len(raw),30000)
            for row in words:self.assertEqual(raw[row['id']],row)
            self.assertEqual(con.execute('pragma integrity_check').fetchone()[0],'ok')
            self.assertEqual(con.execute('select count(*) from entries').fetchone()[0],30012)
            self.assertTrue(all(row['releaseApproved'] is False for row in raw.values()))
            self.assertEqual(con.execute('select canonical_id from aliases where id=?',('ja_00002',)).fetchone()[0],'jawiki_3e1f965b1a8a9c3f46ec')
    def test_aliases_keep_both_sources_and_unknowns(self):
        with tempfile.TemporaryDirectory() as temp:
            root=pathlib.Path(temp)
            old=[{'id':'old','word':'植物','definition':'old text','sourceStatus':'manually_authored_unverified'}]
            new=[{'id':'new','word':'植物','definition':'new text','readingCandidates':['しょくぶつ'],'difficulty':None,'categoryStatus':'weak_label','releaseApproved':False,'licenseURL':'https://example.test/license','sourceStatus':'dictionary_imported_needs_review'}]
            (root/'old.json').write_text(json.dumps(old));(root/'new.json').write_text(json.dumps(new))
            report=builder.build(root/'new.json',root/'old.json',root/'index.sqlite',root/'active.json')
            self.assertEqual(hashlib.sha256((root/'active.json').read_bytes()).hexdigest(),report['dictionarySHA256'])
            con=sqlite3.connect(root/'index.sqlite')
            self.assertEqual(con.execute('select count(*) from records').fetchone()[0],2)
            self.assertEqual(con.execute('select canonical_id from aliases where id="old"').fetchone()[0],'new')
            self.assertIsNone(con.execute('select difficulty from entries').fetchone()[0]);con.close()
    def test_token_contract(self):
        self.assertEqual(builder.terms('植物',query=True),['b690dz7269'])
        self.assertEqual(builder.terms('ＡＩ',query=True),['b61z69','w6169'])
if __name__=='__main__':unittest.main()
