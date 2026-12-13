// Build-time renderer; runtime consumes self-contained path-based SVG, no fonts or CDN.
// Install mathjax-full@3.2.2 only if regenerating equations during development.
const fs=require('node:fs');const path=require('node:path');
const base=process.env.MATHJAX_HOME||'mathjax-full';
const {mathjax}=require(base+'/js/mathjax.js');
const {TeX}=require(base+'/js/input/tex.js');
const {SVG}=require(base+'/js/output/svg.js');
const {liteAdaptor}=require(base+'/js/adaptors/liteAdaptor.js');
const {RegisterHTMLHandler}=require(base+'/js/handlers/html.js');
const {AllPackages}=require(base+'/js/input/tex/AllPackages.js');
const adaptor=liteAdaptor();RegisterHTMLHandler(adaptor);
const tex=new TeX({packages:AllPackages,formatError:(jax,err)=>{throw err;}});
const svg=new SVG({fontCache:'none'});
const doc=mathjax.document('',{InputJax:tex,OutputJax:svg});
const dir=path.resolve(__dirname,'..');const data=JSON.parse(fs.readFileSync(path.join(dir,'data/graph.json'),'utf8'));
let math={};for(const n of data.nodes){try{let root=doc.convert(n.latex,{display:true});let s=adaptor.firstChild(root);let out=adaptor.outerHTML(s);let vb=adaptor.getAttribute(s,'viewBox').split(/\s+/).map(Number);if(vb.length!==4||!vb.every(Number.isFinite)||vb[2]<=0||vb[3]<=0||out.includes('data-mml-node="merror"')||!out.includes('<path'))throw Error('Invalid SVG');math[n.id]={latex:n.latex,viewBox:vb.join(' '),w:vb[2],h:vb[3],svg:out};}catch(e){throw Error(n.id+': '+e.message);}}
fs.writeFileSync(path.join(dir,'static/math-svg.js'),'// Offline MathJax 3.2.2 SVG render cache. Regenerate with math/render_math.cjs.\nwindow.EG_MATH='+JSON.stringify(math).replace(/<\//g,'<\\/')+';\n');
console.log('Rendered '+Object.keys(math).length+' LaTeX expressions with MathJax.');
