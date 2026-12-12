"""Optional UI regression: pip install playwright; python -m playwright install chromium;
then python tests/browser_smoke.py. Uses embedded data and blocks external fonts."""
from pathlib import Path
from playwright.sync_api import sync_playwright
import os
ROOT = Path(__file__).resolve().parents[1]
with sync_playwright() as p:
    browser = p.chromium.launch(executable_path=os.getenv('CHROMIUM_PATH') or None, args=['--no-sandbox'])
    page = browser.new_page(viewport={'width': 1600, 'height': 1000})
    errors = []
    page.on('pageerror', lambda e: errors.append(str(e)))
    page.route('https://**/*', lambda r: r.abort())
    page.set_content((ROOT/'demo.html').read_text(encoding='utf-8'), wait_until='domcontentloaded')
    page.wait_for_selector('.atlas-node', state='attached')
    for locale in ('fa','en'):
        if locale == 'en': page.locator('#lang').click()
        for width,height in ((1600,1000),(390,844)):
            page.set_viewport_size({'width':width,'height':height})
            page.wait_for_timeout(900)
            result = page.evaluate('''()=>{let n=[...document.querySelectorAll('.atlas-node')], a=n.map(g=>{let m=g.transform.baseVal.getItem(0).matrix,r=g.querySelector('.node-hit');return [m.e+Number(r.getAttribute('x')),m.f+Number(r.getAttribute('y')),Number(r.getAttribute('width')),Number(r.getAttribute('height'))]});let overlaps=0;for(let i=0;i<a.length;i++)for(let j=0;j<i;j++){let [x,y,w,h]=a[i],[X,Y,W,H]=a[j];if(x<X+W&&X<x+w&&y<Y+H&&Y<y+h)overlaps++}return {nodes:n.length,edges:document.querySelectorAll('.atlas-edge').length,full:n.every(g=>g.querySelector('.atlas-equation').textContent===window.ELECTROGRAPH_DATA.nodes.find(x=>x.id===g.dataset.id).equation),frames:n.filter(g=>g.querySelector('.card')).length,overlaps}}''')
            print(locale,width,result)
            assert result == dict(nodes=165,edges=289,full=True,frames=0,overlaps=0),result
    page.set_viewport_size({'width':1600,'height':1000})
    page.wait_for_timeout(800)
    page.locator('.atlas-node[data-id=ohm]').evaluate('(e)=>e.dispatchEvent(new MouseEvent("click",{bubbles:true}))')
    page.wait_for_timeout(800)
    assert page.locator('.atlas-node').count()==165
    assert page.locator('.atlas-edge.lit').count()==39
    page.locator('#fitRelated').click()
    page.locator('#full').click()
    page.wait_for_timeout(800)
    assert not errors,errors
    browser.close()
