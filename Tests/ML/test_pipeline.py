import importlib.util, json, pathlib, tempfile, unittest
ROOT=pathlib.Path(__file__).resolve().parents[2]
def load(name):
    spec=importlib.util.spec_from_file_location(name,ROOT/'Tools/ML'/f'{name}.py');module=importlib.util.module_from_spec(spec);spec.loader.exec_module(module);return module
prepare=load('prepare_dataset').prepare
calibrate=load('calibrate_image_matching').calibrate
class PipelineTests(unittest.TestCase):
    def test_real_data_split(self):
        with tempfile.TemporaryDirectory() as out:
            report=prepare(ROOT/'Snapta/Resources/snapta_coreml_seed.json',ROOT/'Tools/ML/snapta_category_training.json',out)
            groups=[set(x) for x in report['groups'].values()]
            self.assertEqual(report['dictionaryWords'],20)
            self.assertEqual(report['sourceStatuses'],{'manually_authored_unverified':20})
            for i,a in enumerate(groups):
                for b in groups[i+1:]: self.assertFalse(a & b)
    def test_variants_never_cross_partitions(self):
        with tempfile.TemporaryDirectory() as out:
            root=pathlib.Path(out);words=[{'id':str(i),'word':f'語{i}','definition':f'説明{i}'} for i in range(6)]
            rows=[{'text':w['word']+' 説明の例','label':'自然'} for w in words]+[{'text':'語0 説明の別表現','label':'自然'}]
            (root/'seed.json').write_text(json.dumps(words));(root/'training.json').write_text(json.dumps(rows))
            report=prepare(root/'seed.json',root/'training.json',root/'out')
            self.assertEqual(sum('0' in ids for ids in report['groups'].values()),1)
    def test_calibrated_thresholds_and_model_mismatch(self):
        rows=[{'split':s,'group':s+str(i),'label':i%2==0,'similarity':.8 if i%2==0 else .1,'modelID':'test','imageSHA256':s+str(i)} for s in ['calibration','test'] for i in range(100)]
        thresholds,report=calibrate(rows)
        self.assertLess(thresholds['medium'],thresholds['high'])
        self.assertEqual(report['testHigh']['precision'],1)
        rows[0]['modelID']='other'
        with self.assertRaisesRegex(ValueError,'Mixed'):calibrate(rows)
    def test_identical_images_cannot_leak_under_different_group_names(self):
        rows=[{'split':s,'group':s+str(i),'label':i%2==0,'similarity':.8 if i%2==0 else .1,'modelID':'test','imageSHA256':str(i)} for s in ['calibration','test'] for i in range(100)]
        with self.assertRaisesRegex(ValueError,'Identical'):calibrate(rows)
    def test_no_calibration_on_tiny_or_leaked_data(self):
        rows=[{'split':s,'group':str(i),'label':i%2==0,'similarity':.8 if i%2==0 else .1,'modelID':'test'} for s in ['calibration','test'] for i in range(100)]
        with self.assertRaisesRegex(ValueError,'leakage'): calibrate(rows)
        with self.assertRaisesRegex(ValueError,'Insufficient'):calibrate(rows[:2])
if __name__=='__main__':unittest.main()
