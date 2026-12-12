from pathlib import Path
ROOT=Path(__file__).parent
p=ROOT/'static'
h=(p/'index.html').read_text(encoding='utf-8')
h=h.replace('<link rel="stylesheet" href="style.css?v=24"><script defer src="app.js?v=24"></script>','<style>'+ (p/'style.css').read_text(encoding='utf-8')+'</style>')
h=h.replace('</body>','<script>window.ELECTROGRAPH_DATA='+(ROOT/'data/graph.json').read_text(encoding='utf-8').replace('</','<\\/')+';</script><script>'+ (p/'app.js').read_text(encoding='utf-8')+'</script></body>')
(ROOT/'demo.html').write_text(h,encoding='utf8')
