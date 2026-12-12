"""Run against the live Docker service after startup: python tests/neo4j_smoke.py"""
from urllib.request import urlopen
import json
BASE='http://localhost:8000'
def get(p):
    with urlopen(BASE+p,timeout=20) as r: return json.load(r)
assert get('/api/health')['mode']=='neo4j'
g=get('/api/graph'); assert len(g['nodes'])>=165 and len(g['edges'])>=289
p=get('/api/path?start=ohm&end=buck'); assert p['nodes'][0]=='ohm' and p['nodes'][-1]=='buck'
p=get('/api/path?start=faraday&end=maxwell&directed=true&kind=HISTORICAL'); assert p['nodes']==['faraday','maxwell']
print('Live Neo4j API smoke test passed')
