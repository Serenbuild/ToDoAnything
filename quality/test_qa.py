import unittest
import qa

class Contract(unittest.TestCase):
    def test_compose(self):
        result = qa.detect({'mac/App.swift':'import AppKit','src/a.rs':'use rusqlite; .todoarchive','mac/Info.plist':''})
        self.assertTrue({'desktop','store','sync'} <= set(result))
    def test_no_guess_from_tests(self):
        self.assertEqual(set(qa.detect({'tests/fake.rs':'rusqlite', 'README.md':'AppKit'})),{'base'})
    def test_equal_limit(self):
        self.assertEqual(qa.compare(10,10),'PASS')
    def test_budget(self):
        self.assertEqual(qa.compare(11,10),'FAIL')
    def test_unapproved(self):
        self.assertEqual(qa.compare(12,None),'OBSERVE')
    def test_no_samples(self):
        self.assertEqual(qa.compare(None,10),'UNKNOWN')
    def test_incomplete(self):
        self.assertRaises(ValueError,qa.samples,'launch current_bytes=1 peak_bytes=2')
    def test_skipped(self):
        self.assertEqual(qa.parse_tests('test example ... ignored',0,['example'])['example'],'UNKNOWN')
    def test_failed_process(self):
        self.assertNotEqual(qa.parse_tests('test example ... ok',1,['example'])['example'],'PASS')
    def test_retried(self):
        self.assertNotEqual(qa.parse_tests('test a ... FAILED\ntest a ... ok',0,['a'])['a'],'PASS')
    def test_no_approval(self):
        self.assertNotIn('approve',dir(qa))

    def test_copy_only(self):
        hits=qa.detect({'App.swift':'NSPasteboard.general.setString(log)'})
        self.assertIn('copy',hits)
        self.assertNotIn('clipboard',hits)

    def test_matrix(self):
        import pilot, json
        p=qa.plan(pilot.ROOT,json.loads((pilot.HERE/'project.json').read_text()))
        seq='\n'.join(f'{x} current_bytes=1 peak_bytes=21000000' for x in qa.PHASES)
        r=pilot.report(p,'abc','macOS-15-arm64','test separate_stores_do_not_mix ... ok',0,seq)
        self.assertEqual(r['reference'],'FAIL')
        self.assertEqual(r['cells']['STORES']['macOS-15-arm64'],'PASS')
        self.assertTrue(all(x=='UNKNOWN' for x in r['cells']['ACCOUNT'].values()))
        self.assertEqual(r['release'],'OWNER_REVIEW_REQUIRED')
        self.assertIn('21,000,000',pilot.markdown(p,r))

    def test_other_types(self):
        hits=qa.detect({'a.py':'argparse FastAPI( OpenAI','package.json':'react-dom'})
        self.assertTrue({'api','cli','web','ai'} <= set(hits))

    def test_duplicate(self):
        seq='\n'.join(f'{x} current_bytes=1 peak_bytes=2' for x in qa.PHASES)
        self.assertRaises(ValueError,qa.samples,seq+'\n'+seq)


    def test_policy_drift(self):
        import review,copy
        a=dict(profiles=['base'],scope=['a','b'],cases={'first':{}},rules={},policy={'reference_bytes':10},spec_id='a')
        b=copy.deepcopy(a)
        b['policy']['reference_bytes']=11
        b['scope'].remove('b')
        b['cases'].clear()
        self.assertEqual(len(review.changes(a,b)),3)
        self.assertEqual(review.changes(a,a),[])

    def test_hash(self):
        import review,hashlib
        from pathlib import Path
        p=Path(__file__)
        self.assertEqual(review.file_hash(p),hashlib.sha256(p.read_bytes()).hexdigest())

    def test_nonmonotonic(self):
        seq='\n'.join(f'{x} current_bytes=1 peak_bytes={20-i}' for i,x in enumerate(qa.PHASES))
        self.assertRaises(ValueError,qa.samples,seq)

if __name__=='__main__':
    unittest.main()
