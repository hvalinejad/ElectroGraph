"""Build the self-contained Windows launcher and the optional Gephi exchange input."""
from pathlib import Path
import base64,gzip,textwrap,re,json,xml.etree.ElementTree as ET,math
root=Path(__file__).resolve().parent
static=root/'static'; data=json.loads((root/'data/graph.json').read_text(encoding='utf-8'))
# The portable version uses locally installed Vazir if available, otherwise the system font.
css=(static/'style.css').read_text(encoding='utf-8')
css=re.sub(r'@font-face\{font-family:Vazir;src:[^}]+\}',lambda m:'@font-face{font-family:Vazir;src:local("Vazir Bold"),local("Vazirmatn Bold");font-weight:700;font-display:swap}' if 'font-weight:700' in m[0] else '@font-face{font-family:Vazir;src:local("Vazir"),local("Vazir Regular"),local("Vazirmatn");font-display:swap}',css)
js=(static/'app.js').read_text(encoding='utf-8'); assert js.rstrip().endswith('init();')
js=js.rstrip()[:-len('init();')]+'\n'+(root/'events.js').read_text(encoding='utf-8')
h=(static/'index.html').read_text(encoding='utf-8');h=re.sub(r'<link rel="stylesheet" href="style.css[^\"]*">',lambda _: '<style>'+css+'</style>',h)
# Place script after body content, not in head; deferred inline scripts do not defer.
h=re.sub(r'<script defer src="(?:math-svg|app)\.js[^"]*"></script>','',h)
mathjs=(static/'math-svg.js').read_text(encoding='utf-8')
cache=json.loads(mathjs.split('window.EG_MATH=',1)[1].strip().removesuffix(';'))
assert {n['id']:n['latex'] for n in data['nodes']}=={k:v['latex'] for k,v in cache.items()}, 'Regenerate LaTeX SVG cache before building.'
raw=json.dumps(data,ensure_ascii=False,separators=(',',':')).replace('</','<\\/')
h=h.replace('</body>','<script>window.EG_OFFICIAL_READY=__EG_OFFICIAL_READY__;window.ELECTROGRAPH_DATA='+raw+';</script><script>'+mathjs+'</script><script>'+js+'</script></body>')
header=r'''@echo off
setlocal
chcp 65001 >nul
title ElectroGraph 2.8 Portable - Local server and logs
set "EG_LAUNCHER=%~f0"
set "EG_RUN_TEST="
if /I "%~1"=="--test" set "EG_RUN_TEST=1"
"%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe" -NoLogo -NoProfile -Command "$ErrorActionPreference='Stop'; $p=[regex]::Split([IO.File]::ReadAllText($env:EG_LAUNCHER),'(?m)^:EG_(?:PS|PAYLOAD)\r?$'); if($p.Count -ne 3){throw 'Invalid launcher payload'}; & ([ScriptBlock]::Create($p[1])) $p[2]"
set "EG_EXIT=%errorlevel%"
if not "%EG_EXIT%"=="0" (
  echo [ERROR] ElectroGraph stopped with exit code %EG_EXIT%.
  pause
)
exit /b %EG_EXIT%
:EG_PS
'''
ps=(root/'launcher.ps1').read_text(encoding='ascii'); enc=base64.b64encode(gzip.compress(h.encode(),mtime=0)).decode('ascii')
out=header+ps.rstrip()+'\n:EG_PAYLOAD\n'+'\n'.join(textwrap.wrap(enc,100))+'\n'
(root.parent/'ElectroGraph-Portable.bat').write_bytes(out.replace('\n','\r\n').encode('ascii'))
# Standards-based directed multigraph: each scientific relationship is preserved in edge kind.
ns='http://gexf.net/1.3'; viz=ns+'/viz'; ET.register_namespace('',ns);ET.register_namespace('viz',viz)
def q(tag):return '{'+ns+'}'+tag
def v(tag):return '{'+viz+'}'+tag
x=ET.Element(q('gexf'),version='1.3');meta=ET.SubElement(x,q('meta'));ET.SubElement(meta,q('creator')).text='ElectroGraph 2.8';ET.SubElement(meta,q('description')).text='Formula atlas; initial positions are circular seed coordinates, not Gephi output.'
g=ET.SubElement(x,q('graph'),mode='static',defaultedgetype='directed'); a=ET.SubElement(g,q('attributes'),{'class':'node'}); b=ET.SubElement(g,q('attributes'),{'class':'edge'})
for group,keys in [(a,('fa','equation','latex','category','source')),(b,('relation','reference'))]:
 for k in keys: ET.SubElement(group,q('attribute'),id=k,title=k,type='string')
nodes=ET.SubElement(g,q('nodes'));edges=ET.SubElement(g,q('edges'));cats={c['id']:c for c in data['categories']}
for i,n in enumerate(data['nodes']):
 no=ET.SubElement(nodes,q('node'),id=n['id'],label=n['en']+' · '+n['equation']);av=ET.SubElement(no,q('attvalues'))
 for k in ('fa','equation','latex','category','source'): ET.SubElement(av,q('attvalue'),{'for':k,'value':str(n.get(k,''))})
 a=2*math.pi*i/len(data['nodes']);ET.SubElement(no,v('position'),x=str(100*math.cos(a)),y=str(100*math.sin(a)),z='0');c=cats[n['category']]['color'][1:];ET.SubElement(no,v('color'),r=str(int(c[:2],16)),g=str(int(c[2:4],16)),b=str(int(c[4:],16)),a='1.0');ET.SubElement(no,v('size'),value='8')
for i,e in enumerate(data['edges']):
 ed=ET.SubElement(edges,q('edge'),id=str(i),source=e['source'],target=e['target'],kind=e['type'],label=e['type']);av=ET.SubElement(ed,q('attvalues'))
 for k,val in [('relation',e['type']),('reference',e.get('reference') or '')]:ET.SubElement(av,q('attvalue'),{'for':k,'value':val})
ET.ElementTree(x).write(root/'gephi/graph.gexf',encoding='utf-8',xml_declaration=True)
print('Built BAT and GEXF:',len(data['nodes']),len(data['edges']))
