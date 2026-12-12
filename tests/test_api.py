import os, unittest
os.environ['GRAPH_MODE']='demo'
from fastapi.testclient import TestClient
from app import app,DATA,bfs
class GraphTests(unittest.TestCase):
    def test_dataset(self):
        ids={n['id'] for n in DATA['nodes']}
        self.assertEqual(len(ids),len(DATA['nodes']))
        self.assertEqual(len(DATA['edges']),len({(e['source'],e['target'],e['type']) for e in DATA['edges']}))
        for n in DATA['nodes']:
            for key in ('en','fa','equation','desc_en','desc_fa','source'): self.assertTrue(n[key])
            self.assertTrue(bfs(DATA['edges'],'ohm',n['id'])['nodes'],n['id'])
        for e in DATA['edges']:
            self.assertIn(e['source'],ids);self.assertIn(e['target'],ids)
            if e['type']=='HISTORICAL': self.assertTrue(e['reference'])
    def test_api(self):
        with TestClient(app) as c:
            self.assertEqual(c.get('/api/health').json(),{'status':'ok','mode':'demo'})
            self.assertEqual(len(c.get('/api/graph').json()['nodes']),len(DATA['nodes']))
            self.assertEqual(c.get('/').status_code,200)
            self.assertEqual(c.get('/api/path',params={'start':'invalid','end':'ohm'}).status_code,404)
            self.assertEqual(c.get('/api/path',params={'start':'ohm','end':'ohm'}).json()['nodes'],['ohm'])
            self.assertTrue(c.get('/api/path',params={'start':'ohm','end':'buck'}).json()['nodes'])
            self.assertEqual(c.get('/api/path',params={'start':'faraday','end':'maxwell','directed':'true','kind':'HISTORICAL'}).json()['nodes'],['faraday','maxwell'])
            self.assertEqual(c.get('/api/path',params={'start':'maxwell','end':'faraday','directed':'true','kind':'HISTORICAL'}).json()['nodes'],[])
if __name__=='__main__':unittest.main()
