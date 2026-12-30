"""Simulate renewal without network access, production credentials or package uploads."""
import json, os, time, unittest
from pathlib import Path
from unittest.mock import patch
import renew

class TestRenewal(unittest.TestCase):
    def setUp(self):
        v=Path('release/VERSION').read_text().strip()
        self.latest={'tag_name':'v'+v,'assets':[{'name':'stable.json'},{'name':'package','digest':'sha256:abc'}]}
        self.current={'version':v,'expires':time.time()+86400,'assets':{'deb':{'name':'package','sha256':'abc'}}}
        self.calls=[]
    def cli(self,*args):
        if args[0]=='api':return json.dumps(self.latest)
        if args[1]=='download':
            (Path(args[args.index('--dir')+1])/args[-1]).write_text(json.dumps(self.current))
        elif args[1]=='upload':
            assert Path(args[5]).name=='renewal.json'
            self.calls.append(args)
        else: raise AssertionError(args)
    def run_job(self):
        with patch.dict(os.environ,GITHUB_REPOSITORY=renew.REPO,GITHUB_REF='refs/heads/main'), \
             patch.object(renew,'gh',self.cli),patch.object(renew,'verify',lambda x:x), \
             patch.object(renew,'sign',lambda v,h:dict(self.current,expires=time.time()+90*86400)):
            renew.renew()
    def test_new(self):
        self.run_job()
        self.assertNotIn('--clobber',self.calls[0])
    def test_repeat(self):
        self.latest['assets'].append({'name':'renewal.json'})
        self.run_job()
        self.assertIn('--clobber',self.calls[0])
    def test_changed(self):
        self.latest['assets'][1]['digest']='sha256:changed'
        with self.assertRaises(RuntimeError):self.run_job()
        self.assertEqual(self.calls,[])
    def test_recent(self):
        self.current['expires']=time.time()+60*86400
        self.run_job()
        self.assertEqual(self.calls,[])

if __name__=='__main__':unittest.main()
