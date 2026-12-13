from pathlib import Path
import json
ROOT=Path(__file__).parent
cats=[('fund','Circuit fundamentals','مبانی مدار','#38bdf8'),('passive','Passive components','قطعات پسیو','#2dd4bf'),('ac','AC & resonance','جریان متناوب و تشدید','#a78bfa'),('analog','Analog & filters','آنالوگ و فیلتر','#f472b6'),('semi','Semiconductors','نیمه‌رساناها','#fb923c'),('em','Electromagnetism','الکترومغناطیس','#facc15'),('power','Power electronics','الکترونیک قدرت','#34d399'),('digital','Digital & converters','دیجیتال و مبدل‌ها','#60a5fa'),('signal','Signals & noise','سیگنال و نویز','#e879f9'),('rf','RF & transmission','فرکانس رادیویی و انتقال','#f87171'),('control','Control & stability','کنترل و پایداری','#a3e635'),('measure','Measurement & sensors','اندازه‌گیری و حسگر','#22d3ee')]
refs={'fund':'https://openstax.org/books/university-physics-volume-2/pages/10-key-equations','passive':'https://www.allaboutcircuits.com/textbook/','ac':'https://www.allaboutcircuits.com/textbook/alternating-current/','analog':'https://ocw.mit.edu/courses/6-002-circuits-and-electronics-spring-2007/','semi':'https://ocw.mit.edu/courses/6-002-circuits-and-electronics-spring-2007/','em':'https://openstax.org/books/university-physics-volume-2/pages/16-1-maxwells-equations-and-electromagnetic-waves','power':'https://ocw.mit.edu/courses/6-622-power-electronics-spring-2023/lists/typed-lecture-notes/','digital':'https://www.allaboutcircuits.com/textbook/','signal':'https://ocw.mit.edu/courses/res-6-008-digital-signal-processing-spring-2011/','rf':'https://eng.libretexts.org/Bookshelves/Electrical_Engineering/Electronics/Fundamentals_of_Microwave_and_RF_Design_(Steer)','control':'https://ocw.mit.edu/courses/6-302-feedback-systems-spring-2007/','measure':'https://ocw.mit.edu/courses/6-071j-introduction-to-electronics-signals-and-measurement-spring-2006/pages/lecture-notes/'}
ieee='https://ethw.org/Archives%3AHistory_of_IEEE_Since_1984_-_TECHNICAL_TOPICS'; ox='https://doi.org/10.1093/acrefore/9780190871994.013.131'; kir='https://ieeexplore.ieee.org/document/4066784'
hist={
'fourier':(1822,'Joseph Fourier','ژوزف فوریه','Heat theory publication develops Fourier series and integrals; the displayed transform uses later notation.','انتشار نظریه گرما و توسعه سری‌ها و انتگرال‌های فوریه؛ رابطه نمایشی نمادگذاری متأخر دارد.','https://doi.org/10.1016/B978-044450871-3/50107-8'),
 'thevenin':(1883,'Léon Charles Thévenin','لئون شارل تونن','Thévenin published the voltage-source equivalent; Helmholtz had proposed it in 1853.','تونن معادل منبع ولتاژ را منتشر کرد؛ هلمهولتز در ۱۸۵۳ پیش‌تر آن را مطرح کرده بود.','https://ieeexplore.ieee.org/document/48845'),
 'norton':(1926,'Edward Lawry Norton','ادوارد لوری نورتن','Independent current-source equivalent formulation.','صورت‌بندی مستقل معادل منبع جریان.','https://technav.ieee.org/topic/equivalent-circuits/'),
 'noise':(1928,'J. B. Johnson / Harry Nyquist','جان جانسون / هری نایکوئیست','Johnson measured thermal noise; Nyquist provided the theoretical explanation.','جانسون نویز حرارتی را اندازه‌گیری کرد و نایکوئیست توضیح نظری ارائه داد.','https://doi.org/10.1103/PhysRev.32.110'),
 'friis':(1946,'Harald T. Friis','هارالد فریس','Publication of a simple radio transmission formula; modern form shown.','انتشار رابطه ساده انتقال رادیویی؛ صورت امروزی نمایش داده شده است.','https://doi.org/10.1109/JRPROC.1946.234568'),
 'sample':(1949,'Claude Shannon','کلود شانون','Communication in the Presence of Noise includes a sampling-theorem formulation; earlier results also exist.','مقاله ارتباط در حضور نویز شامل صورت‌بندی قضیه نمونه‌برداری است؛ نتایج پیشین نیز وجود دارند.','https://doi.org/10.1109/JRPROC.1949.232969'),

'coulomb':(1785,'Charles-Augustin de Coulomb','شارل آگوستن کولن','Inverse-square electrostatic force experiments.','آزمایش‌های نیروی الکترواستاتیکی با قانون عکس مربع.','https://www.nationalacademies.org/read/10736/chapter/3'),
'ohm':(1827,'Georg Simon Ohm','گئورگ سیمون اهم','Publication of mathematical theory of the galvanic circuit.','انتشار نظریه ریاضی مدار گالوانیکی.',ieee),
'faraday':(1831,'Michael Faraday','مایکل فارادی','Discovery of electromagnetic induction; displayed equation uses modern notation.','کشف القای الکترومغناطیسی؛ معادله با نمادگذاری امروزی.',ox),
'kcl':(1845,'Gustav Kirchhoff','گوستاو کیرشهف','Publication of circuit laws.','انتشار قوانین مدار.',kir),
'kvl':(1845,'Gustav Kirchhoff','گوستاو کیرشهف','Publication of circuit laws.','انتشار قوانین مدار.',kir),
'ampere':(1865,'James Clerk Maxwell','جیمز کلرک ماکسول','Publication of unified field theory, including displacement current.','انتشار نظریه یکپارچه میدان شامل جریان جابه‌جایی.',ox),
'maxwell':(1865,'James Clerk Maxwell','جیمز کلرک ماکسول','Electromagnetic wave prediction from unified field theory.','پیش‌بینی موج الکترومغناطیسی از نظریه یکپارچه میدان.',ieee),
'shannon':(1948,'Claude Shannon','کلود شانون','Publication of A Mathematical Theory of Communication.','انتشار مقاله نظریه ریاضی ارتباطات.','https://ieeexplore.ieee.org/document/6773024'),
}
# Only these specific pairs have a documented historical influence, not all concept links.
historical={('faraday','ampere'):ox,('faraday','maxwell'):ox,('ohm','thevenin'):'https://ieee-cas.org/files/ieeecass/2022-01/a_short_history_of_circuits_and_systems-_ebook-_web.pdf',('kcl','thevenin'):'https://ieee-cas.org/files/ieeecass/2022-01/a_short_history_of_circuits_and_systems-_ebook-_web.pdf',('kvl','thevenin'):'https://ieee-cas.org/files/ieeecass/2022-01/a_short_history_of_circuits_and_systems-_ebook-_web.pdf'}
derived={ 'joule','seriesr','parallelr','vdiv','idiv','norton','maxpower','capcurrent','capenergy','indenergy','capseries','capparallel','indseries','indparallel','rc','rl','rcstep','rlstep','sinrms','zc','zl','rlcz','resonance','qseries','bandwidth','lowpass','highpass','cutoff','opinv','opnon','opsum','opint','opdiff','diodesmall','bjtgm','bjtrpi','mosgm','transformer','buck','buckripple','buckcap','boost','boostripple','flyback','conduction','gateloss','rectifier','linearreg','clockmax','quant','adcsnr','convfreq','vswr','returnloss','fspl','loadeddiv','capesr','selfres','complexpower','wein','led','buckboundary','boostboundary','thermalres','enob','rfdelay','closedloop','overshoot','shunt','bridge' }
steps={
'joule':('Substitute V = IR into P = VI.','رابطه V = IR را در P = VI جای‌گذاری کنید.'),
'vdiv':('KVL gives I = Vᵢ/(R₁+R₂); Ohm gives Vₒ = IR₂.','از KVL جریان I = Vᵢ/(R₁+R₂) و سپس Vₒ = IR₂ به دست می‌آید.'),
'rc':('KVL: Vᵢ = Ri + v; substitute i = C dv/dt. The coefficient of dv/dt is RC.','در KVL رابطه Vᵢ = Ri + v و سپس i = C dv/dt را جای‌گذاری کنید؛ ضریب مشتق RC است.'),
'resonance':('Set the imaginary part of series RLC impedance to zero: ωL = 1/(ωC). Solve for f.','قسمت موهومی امپدانس RLC سری را صفر کنید: ωL = 1/(ωC). سپس f را به دست آورید.'),
'cutoff':('For low-pass, magnitude squared is 1/[1+(ωRC)²]. Set it to 1/2.','مربع قدرمطلق پایین‌گذر برابر 1/[1+(ωRC)²] است؛ آن را برابر ۱/۲ قرار دهید.'),
'opinv':('Virtual ground gives Iᵢ = Vᵢ/Rᵢ; KCL forces that current through R𝒻, so Vₒ = −IᵢR𝒻.','زمین مجازی جریان Iᵢ = Vᵢ/Rᵢ را تعیین می‌کند؛ KCL همان جریان را از R𝒻 عبور می‌دهد، پس Vₒ = −IᵢR𝒻.'),
'buck':('Inductor volt-second balance: D(Vᵢ−Vₒ)+(1−D)(−Vₒ)=0.','تعادل ولت‌ثانیه سلف: D(Vᵢ−Vₒ)+(1−D)(−Vₒ)=0.'),
'boost':('Volt-second balance: DVᵢ+(1−D)(Vᵢ−Vₒ)=0.','تعادل ولت‌ثانیه: DVᵢ+(1−D)(Vᵢ−Vₒ)=0.'),
'quant':('For uniform error on [−Δ/2, Δ/2], variance = Δ²/12.','برای خطای یکنواخت در بازه [−Δ/2, Δ/2]، واریانس Δ²/12 است.'),
'adcsnr':('Full-scale sine RMS = FSR/(2√2). Divide by Δ/√12 and take 20 log₁₀.','مقدار مؤثر سینوس تمام‌مقیاس FSR/(2√2) است؛ بر Δ/√12 تقسیم و ۲۰ لگاریتم بگیرید.'),
'mosgm':('Differentiate saturation current with respect to VGS at fixed VDS.','از جریان اشباع نسبت به VGS در VDS ثابت مشتق بگیرید.'),
}
latex=json.loads((ROOT/'data/latex.json').read_text(encoding='utf-8'))
ns=[]; es=[]
for line in (ROOT/'data/formulas.txt').read_text(encoding='utf-8').splitlines():
 if not line or line.startswith('#'): continue
 id,cat,en,fa,eq,parents,den,dfa=line.split('|'); n=dict(id=id,category=cat,en=en,fa=fa,equation=eq,latex=latex[id],desc_en=den,desc_fa=dfa,source=refs[cat]);
 if id in hist:
  year,a,b,c,d,u=hist[id]; n.update(year=year,person_en=a,person_fa=b,history_en=c,history_fa=d,history_source=u)
 if id in steps: n.update(derivation_en=steps[id][0],derivation_fa=steps[id][1])
 if id=='friis': n['source']='https://doi.org/10.1109/JRPROC.1946.234568'
 if id=='shannon': n['source']='https://ieeexplore.ieee.org/document/6773024'
 if id=='noise': n['source']='https://doi.org/10.1103/PhysRev.32.110'
 ns.append(n)
 for p in filter(None,parents.split(',')):
  es.append(dict(source=p,target=id,type='DERIVATION' if id in derived else 'CONCEPT'))
for (p,c),ref in sorted(historical.items()): es.append(dict(source=p,target=c,type='HISTORICAL',reference=ref))
# historical link between Faraday and Maxwell's wave prediction coexists with a conceptual link.
ids={n['id'] for n in ns}; assert set(latex)==ids; assert len(ids)==len(ns); assert all(e['source'] in ids and e['target'] in ids for e in es); assert len({(e['source'],e['target'],e['type']) for e in es})==len(es)
# keep graph navigable across math and digital domains; relationships are pedagogical.
es.append(dict(source='boolean',target='digpower',type='CONCEPT'))
# Connect basic definitions through explicit conceptual edges.
es.extend(dict(source=a,target=b,type='CONCEPT') for a,b in [('charge','flux'),('voltage','omega'),('flux','faraday'),('omega','timing'),('moslin','digpower'),('sample','adc') ] if not any(e['source']==a and e['target']==b for e in es))
# More conservative: link math through sampling, and digital through CMOS.
data=dict(categories=[dict(id=i,en=e,fa=f,color=c,order=j) for j,(i,e,f,c) in enumerate(cats)],nodes=ns,edges=es)
(ROOT/'data/graph.json').write_text(json.dumps(data,ensure_ascii=False,indent=2),encoding='utf8')
print(len(ns),len(es),len(hist))
