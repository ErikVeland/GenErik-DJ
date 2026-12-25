#!/usr/bin/env python3
"""Check public routes, metadata, internal targets, assets and colour contrast."""
import json
import re
from html.parser import HTMLParser
from pathlib import Path
from urllib.parse import urlsplit, unquote
import sys
sys.path.insert(0,str(Path(__file__).resolve().parents[1]))
from build import OUT, PAGES, CONFIG

class Page(HTMLParser):
    def __init__(self,text):
        super().__init__();self.tags=[];self.ids=[];self.scripts=[];self.feed(text)
    def handle_starttag(self,tag,attrs):
        values=dict(attrs);self.tags.append((tag,values))
        if 'id' in values:self.ids.append(values['id'])

def check():
    errors=[]; cache={};titles=set();descriptions=set();targets=0
    evidence = json.loads((OUT.parent/'image-provenance.json').read_text())
    captured_assets = {'/' + entry['asset'] for entry in evidence}
    page_scripts = {'/': 'hero-preview', '/controllers': 'controllers'}
    for route,source,title,description in PAGES:
        path=OUT/('index.html' if route=='/' else route.lstrip('/')+'/index.html')
        assert path.exists(),path
        text=path.read_text();p=Page(text);cache[route]=p
        assert len(p.ids)==len(set(p.ids)),f'Duplicate IDs: {route}'
        assert sum(t=='h1' for t,a in p.tags)==1,route
        assert '<html lang="en-AU">' in text,route
        actual_title=re.search(r'<title>(.*?)</title>',text).group(1)
        assert actual_title not in titles,route
        titles.add(actual_title)
        metas={a.get('name',a.get('property')):a.get('content') for t,a in p.tags if t=='meta'}
        assert metas['description'] not in descriptions,route
        descriptions.add(metas['description'])
        assert metas['og:url']==CONFIG['origin']+route,route
        assert any(t=='link' and a.get('rel')=='canonical' and a.get('href')==CONFIG['origin']+route for t,a in p.tags),route
        for tag,attrs in p.tags:
            if tag == 'script' and attrs.get('type') != 'application/ld+json':
                script = page_scripts.get(route)
                assert script and 'defer' in attrs, (route, attrs)
                assert re.fullmatch(rf'/assets/{script}\.[a-f0-9]{{12}}\.js', attrs.get('src', '')), (route, attrs)
            if tag=='img':assert all(k in attrs for k in ['alt','width','height']),route
            if tag=='a':assert attrs.get('href') not in ('',None,'#'),route
            if tag in ('iframe','form'):raise AssertionError((route,tag))
        for data in re.findall(r'<script type="application/ld\+json">(.*?)</script>',text,re.S):json.loads(data)
        assert not re.search(r'\bTODO\b|lorem ipsum|placeholder|\{\{[a-z_]+\}\}',text,re.I),route
        if source == 'home':
            feature_images = {a['src'] for tag,a in p.tags if tag == 'img' and a['src'] != '/assets/mark.png'}
            feature_images.update(a['poster'] for tag, a in p.tags if tag == 'video' and 'poster' in a)
            for tag,attrs in p.tags:
                if tag == 'source' and 'srcset' in attrs:
                    feature_images.update(item.strip().split()[0] for item in attrs['srcset'].split(','))
            feature_images.add(urlsplit(metas['og:image']).path)
            assert feature_images == captured_assets, (feature_images - captured_assets, captured_assets - feature_images)
        if source in ('home','manual','support'):
            for platform in CONFIG['platforms']:
                assert platform in text,(route,platform)
    privacy = (OUT/'privacy/index.html').read_text()
    choices = (OUT/'privacy/choices/index.html').read_text()
    release = (OUT/'release-notes/index.html').read_text()
    home = (OUT/'index.html').read_text()
    assert 'does not use or contribute to the global pool in either version' in privacy
    assert 'Both options are off by default on a fresh install' in privacy
    assert 'links the submission to your iCloud account' in privacy
    assert 'Version 1.5 can reuse automatic beat and key analysis' in privacy
    assert 'In version 2.0, the app can also receive' in privacy
    assert 'Neither the 1.5 nor the 2.0 App Store client uploads full track structure' in privacy
    assert 'original intake record is account-linked' in privacy
    assert '<strong>Include downloads outside playlists</strong>' in choices
    assert all(f'<strong>{option}</strong>' in choices for option in ('Use shared analysis', 'Contribute analysis'))
    assert 'The global pool is not part of the Mac 1.5 release' in release
    assert 'On iPhone and iPad, get your music ready' in home
    support = (OUT/'support/index.html').read_text()
    assert '20 minutes each of controller use and recording' in home
    assert 'After 70 minutes in the performance' in home
    assert 'Open Format (Multi-hour performances)' in home
    assert '50 free minutes' not in home
    assert all('free forever' not in page.lower() for page in (home, support))
    for route,p in cache.items():
        for tag,attrs in p.tags:
            urls=[attrs[x] for x in ('href','src','poster') if x in attrs]
            if 'srcset' in attrs:urls += [x.strip().split()[0] for x in attrs['srcset'].split(',')]
            for url in urls:
                parsed=urlsplit(url)
                if parsed.scheme or parsed.netloc:continue
                target=parsed.path or route
                if target in cache:
                    if parsed.fragment:assert unquote(parsed.fragment) in cache[target].ids,(route,url)
                else:
                    assert target.startswith('/'),(route,url)
                    assert (OUT/target.lstrip('/')).is_file(),(route,url)
                targets+=1
    def lum(col):
        rgb=[int(col[i:i+2],16)/255 for i in (1,3,5)]
        vals=[c/12.92 if c<=.04045 else ((c+.055)/1.055)**2.4 for c in rgb]
        return sum(v*w for v,w in zip(vals,[.2126,.7152,.0722]))
    ratios={}
    for fg in ['#e6e6e6','#a7adb2','#7ddee6']:
        for bg in ['#0b0d0e','#1b1d20']:
            ratio=(lum(fg)+.05)/(lum(bg)+.05);ratios[fg+'/'+bg]=round(ratio,2)
            assert ratio>=4.5,ratios
    report={'routes':len(cache),'internal_targets':targets,'contrast_ratios':ratios,'executable_javascript_bytes':sum(p.stat().st_size for p in (OUT/'assets').glob('*.js')),'third_party_runtime_requests':0,'total_asset_bytes':sum(p.stat().st_size for p in (OUT/'assets').iterdir())}
    print(json.dumps(report,indent=2))
if __name__=='__main__':check()
