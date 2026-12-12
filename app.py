import os, json
from pathlib import Path
from contextlib import asynccontextmanager
from collections import deque
from fastapi import FastAPI, HTTPException, Query
from fastapi.staticfiles import StaticFiles
ROOT=Path(__file__).parent
DATA=json.loads((ROOT/'data/graph.json').read_text(encoding='utf-8'))
DEMO=os.getenv('GRAPH_MODE','demo')=='demo'
DB=os.getenv('NEO4J_DATABASE','neo4j')
@asynccontextmanager
async def lifespan(app):
    if not DEMO:
        from neo4j import GraphDatabase
        driver=GraphDatabase.driver(os.getenv('NEO4J_URI','bolt://localhost:7687'),auth=(os.getenv('NEO4J_USER','neo4j'),os.environ['NEO4J_PASSWORD']))
        app.state.driver=driver
        try:
            driver.verify_connectivity()
            seed(driver)
            yield
        finally: driver.close()
    else: yield

def seed(driver):
    with driver.session(database=DB) as s:
        s.run('CREATE CONSTRAINT formula_id IF NOT EXISTS FOR (n:Formula) REQUIRE n.id IS UNIQUE').consume()
        s.run('CREATE CONSTRAINT category_id IF NOT EXISTS FOR (n:Category) REQUIRE n.id IS UNIQUE').consume()
        def txwrite(tx):
            tx.run('UNWIND $rows AS row MERGE (c:Category {id:row.id}) SET c += row',rows=DATA['categories']).consume()
            tx.run('UNWIND $rows AS row MERGE (n:Formula {id:row.id}) SET n += row WITH n,row MATCH (c:Category {id:row.category}) MERGE (n)-[:IN_CATEGORY]->(c)',rows=DATA['nodes']).consume()
            for typ in ('CONCEPT','DERIVATION','HISTORICAL'):
                tx.run(f'UNWIND $rows AS row MATCH (a:Formula {{id:row.source}}),(b:Formula {{id:row.target}}) MERGE (a)-[r:{typ}]->(b) SET r.reference = row.reference',rows=[e for e in DATA['edges'] if e['type']==typ]).consume()
        s.execute_write(txwrite)
app=FastAPI(title='ElectroGraph API',version='2.4.0',lifespan=lifespan)

def query(q,**params):
    with app.state.driver.session(database=DB) as s:
        return [r.data() for r in s.run(q,**params)]
@app.get('/api/health')
def health():
    if not DEMO: query('RETURN 1 AS ok')
    return {'status':'ok','mode':'demo' if DEMO else 'neo4j'}
@app.get('/api/graph')
def graph():
    if DEMO: return DATA
    return {'categories':[x['item'] for x in query('MATCH (c:Category) RETURN properties(c) AS item ORDER BY c.order, c.id')], 'nodes':[x['item'] for x in query('MATCH (n:Formula) RETURN properties(n) AS item ORDER BY n.id')], 'edges':query('MATCH (a:Formula)-[r:CONCEPT|DERIVATION|HISTORICAL]->(b:Formula) RETURN a.id AS source,b.id AS target,type(r) AS type,r.reference AS reference')}

def bfs(edges,start,end,directed=False,types=None):
    adj={}
    for e in edges:
        if types and e['type'] not in types: continue
        a,b=e['source'],e['target']; adj.setdefault(a,[]).append((b,e))
        if not directed: adj.setdefault(b,[]).append((a,e))
    q=deque([(start,[start],[])]); seen={start}
    while q:
        a,p,ee=q.popleft()
        if a==end: return {'nodes':p,'edges':ee}
        if len(ee)>=20: continue
        for b,e in adj.get(a,[]):
            if b not in seen: seen.add(b); q.append((b,p+[b],ee+[e]))
    return {'nodes':[],'edges':[]}
@app.get('/api/path')
def path(start:str,end:str,directed:bool=False,kind:str=Query('all',pattern='^(all|CONCEPT|DERIVATION|HISTORICAL)$')):
    if DEMO:
        ids={n['id'] for n in DATA['nodes']}
        if start not in ids or end not in ids: raise HTTPException(404,'Unknown formula')
        return bfs(DATA['edges'],start,end,directed,None if kind=='all' else {kind})
    found=query('MATCH (n:Formula) WHERE n.id IN $ids RETURN collect(n.id) AS ids',ids=[start,end])[0]['ids']
    if len(found)!=len({start,end}): raise HTTPException(404,'Unknown formula')
    if start==end: return {'nodes':[start],'edges':[]}
    rel='CONCEPT|DERIVATION|HISTORICAL' if kind=='all' else kind
    arrow='->' if directed else '-'
    rows=query(f'MATCH (a:Formula {{id:$start}}),(b:Formula {{id:$end}}), p=shortestPath((a)-[:{rel}*1..20]{arrow}(b)) RETURN [n IN nodes(p) | n.id] AS nodes, [r IN relationships(p) | {{source:startNode(r).id,target:endNode(r).id,type:type(r),reference:r.reference}}] AS edges',start=start,end=end)
    return rows[0] if rows else {'nodes':[],'edges':[]}
app.mount('/',StaticFiles(directory=ROOT/'static',html=True),name='static')
