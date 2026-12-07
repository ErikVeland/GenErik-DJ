#!/usr/bin/env python3
"""Build the complete static site without network access or runtime dependencies."""
from datetime import date
import hashlib
from itertools import groupby
import html
import json
import shutil
from pathlib import Path

ROOT = Path(__file__).resolve().parent
CONFIG = json.loads((ROOT / 'site.json').read_text())
OUT = ROOT / 'dist'
PLATFORMS = ', '.join(CONFIG['platforms'][:-1]) + ' and ' + CONFIG['platforms'][-1]
PAGES = [
    ('/', 'home', 'GenErik DJ — Native DJ software', f'DJ software for {PLATFORMS}. Choose the controls you need, hide the rest and mix by touch.'),
    ('/controllers', 'controllers', 'Supported Controllers', 'Search and filter the GenErik DJ hardware controller compatibility directory.'),
    ('/manual', 'manual', 'Manual', 'Task-based help for the GenErik DJ iOS release covering the library, decks, grids, Sync, mixing and recording.'),
    ('/support', 'support', 'Support', 'Get help with GenErik DJ. Troubleshooting, bug reports, feature requests and contact details for Erik Veland.'),
    ('/privacy', 'privacy', 'Privacy', 'How the GenErik DJ app and website handle music, preparation, iCloud, diagnostics and support information.'),
    ('/privacy/choices', 'choices', 'Privacy choices', 'Manage GenErik DJ permissions, local data, iCloud preparation and privacy requests.'),
    ('/accessibility', 'accessibility', 'Accessibility', 'Accessibility information for the GenErik DJ website and the app’s current verification limits.'),
    ('/terms', 'terms', 'Terms of use', 'Application licensing, Apple’s Standard EULA and contact details for GenErik DJ.'),
    ('/release-notes', 'releases', 'Release notes', 'What’s new in GenErik DJ for iPhone, iPad and Mac, including global sharing for track analysis.'),
    ('/legal', 'legal', 'Legal', 'GenErik DJ privacy, terms, accessibility, licences and developer contact information.'),
    ('/credits', 'credits', 'Credits & licences', 'Open-source audio, analysis and typography acknowledgements for GenErik DJ.'),
    ('/404', '404', 'Page not found', 'The requested GenErik DJ page does not exist.'),
    ('/503', '503', 'Temporarily unavailable', 'The GenErik DJ website is temporarily unavailable.')
]


PROFILE_TYPES = {
    'automatic-core-profile': 'Automatic core mapping',
    'automatic-profile': 'Automatic mapping',
    'partial-midi-profile': 'Partial MIDI mapping',
    'native-accessory': 'Native accessory',
    'native-midi': 'Native MIDI',
}

PRIVATE_BUILD_CONTROLLER_IDS = {
    'traktors2mk2',
    'traktors2mk3',
    'traktors3',
    'traktors4mk2',
    'traktorz1',
}


def controller_directory():
    source = ROOT.parent / 'docs/coordination/controller-catalogue.json'
    models = json.loads(source.read_text())['models']
    makes = {'evolutionxsession': 'Evolution', 'mixmandm2': 'Mixman'}
    def manufacturer(model):
        if model['manufacturer'] == 'Other':
            return makes.get(model['id'], 'Other')
        return model['manufacturer']

    models = sorted((m for m in models if m['isPhysicalModel'] and m['implementation'] in PROFILE_TYPES),
                    key=lambda m: (manufacturer(m).casefold(), m['name'].casefold()))
    assert models and len({m['id'] for m in models}) == len(models)
    assert PRIVATE_BUILD_CONTROLLER_IDS <= {m['id'] for m in models}
    groups = []
    for make, members in groupby(models, manufacturer):
        items = []
        for model in members:
            name = ' '.join(f'<span class="model-word">{html.escape(word)}</span>'
                            for word in model['name'].split())
            mapping = PROFILE_TYPES[model['implementation']]
            connection = html.escape(model.get('connection') or 'See device documentation')
            availability = ''
            if model['id'] in PRIVATE_BUILD_CONTROLLER_IDS:
                availability = ' <strong class="controller-availability">Native support unavailable on the App Store</strong>'
            items.append(f'<li><strong>{name}</strong> <span class="mapping">{mapping}</span> '
                         f'<span>{connection}{availability}</span></li>')
        groups.append(f'<section data-make="{html.escape(make, quote=True)}">'
                      f'<h3>{html.escape(make)}</h3><ul>{"".join(items)}</ul></section>')
    return len(models), len(groups), ''.join(groups)


def comparison_table(entries, generik, heading):
    entries = [generik, *entries]
    ranked = sorted((entry for entry in entries if entry['models'] is not None),
                    key=lambda entry: -entry['models'])
    rows = []
    for entry in ranked + [row for row in entries if row['models'] is None]:
        models = entry['models']
        rank = 1 + sum(row['models'] > models for row in ranked) if models is not None else None
        app = html.escape(entry['app'])
        notes = html.escape(entry['notes'])
        source = html.escape(entry['source'], quote=True)
        source_label = html.escape(entry.get('source_label', 'Hardware list'))
        rank_label = str(rank) if rank is not None else '—'
        count_label = str(models) if models is not None else '—'
        row_class = ' class="comparison-generik"' if entry is generik else ''
        rows.append(
            f'<tr{row_class}><th scope="row">{app}</th><td>{rank_label}</td>'
            f'<td><strong>{count_label}</strong></td><td>{notes} '
            f'<a href="{source}">{source_label}</a></td></tr>'
        )
    return (
        f'<table class="hardware-comparison" aria-labelledby="{heading}">'
        '<thead><tr><th scope="col">DJ app</th>'
        '<th scope="col">Rank</th><th scope="col">Models</th><th scope="col">Source scope</th>'
        f'</tr></thead><tbody>{"".join(rows)}</tbody></table>'
    )


def beta_link():
    url = CONFIG.get('testflight_url')
    if not url:
        return ''
    import re
    if not re.fullmatch(r'https://testflight\.apple\.com/join/[A-Za-z0-9]+', url):
        raise ValueError('Expected a public TestFlight invitation URL')
    return f'<a class="contact-link" href="{html.escape(url, quote=True)}">Join the iOS TestFlight beta</a>'

def fingerprint_asset(name):
    original = OUT / 'assets' / name
    fingerprint = hashlib.sha256(original.read_bytes()).hexdigest()[:12]
    fingerprinted = original.with_stem(f'{original.stem}.{fingerprint}')
    original.rename(fingerprinted)
    return '/assets/' + fingerprinted.name


def build():
    if OUT.exists():
        shutil.rmtree(OUT)
    OUT.mkdir()
    shutil.copytree(ROOT / 'assets', OUT / 'assets')
    css = fingerprint_asset('site.css')
    page_scripts = {
        'home': fingerprint_asset('hero-preview.js'),
        'controllers': fingerprint_asset('controllers.js'),
    }
    origin = CONFIG['origin']
    navigation = [('/', 'Product'), ('/controllers', 'Controllers'), ('/manual', 'Manual'), ('/support', 'Support')]
    footer = navigation + [('/privacy', 'Privacy'), ('/privacy/choices', 'Privacy choices'), ('/accessibility', 'Accessibility'), ('/terms', 'Terms'), ('/release-notes', 'Release notes'), ('/legal', 'Legal'), ('/credits', 'Credits')]
    def links(items, route):
        return ''.join(f'<a href="{url}"' + (' aria-current="page"' if url == route else '') + f'>{label}</a>' for url, label in items)
    app_store_url = html.escape(CONFIG['app_store_url'], quote=True)
    mac_store_url = html.escape(CONFIG['mac_app_store_url'], quote=True)
    app_store_link = f'<a class="contact-link" href="{app_store_url}">Download for iPhone and iPad</a>'
    mac_app_store_link = f'<a class="contact-link" href="{mac_store_url}">Download on the Mac App Store</a>'
    model_count, make_count, controller_groups = controller_directory()
    app_store_models = model_count - len(PRIVATE_BUILD_CONTROLLER_IDS)
    comparison = json.loads((ROOT / 'controller-comparison.json').read_text())
    comparison_date = date.fromisoformat(comparison['checked'])
    controller_stats = {
        '{{app_store_controller_total}}': app_store_models,
        '{{controller_total}}': model_count,
        '{{controller_make_count}}': make_count,
    }
    for route, source, title, description in PAGES:
        is_home = route == '/'
        title_full = title if is_home else title + ' — GenErik DJ'
        canonical = origin + (route if not is_home else '/')
        schema = [{"@context": "https://schema.org", "@type": "WebSite", "@id": origin + '/#website', "name": CONFIG['name'], "url": origin + '/', "inLanguage": "en-AU", "creator": {"@type": "Person", "name": CONFIG['developer'], "url": origin + '/support'}}]
        if is_home:
            schema.append({
                "@context": "https://schema.org",
                "@type": "SoftwareApplication",
                "name": CONFIG["name"],
                "url": canonical,
                "applicationCategory": "MultimediaApplication",
                "operatingSystem": CONFIG["operating_systems"],
                "availableOnDevice": ["iPhone", "iPad", "Mac"],
                "description": "DJ software for iPhone, iPad and Mac with global sharing for track analysis.",
                "softwareVersion": CONFIG["ios_version"],
                "downloadUrl": CONFIG["app_store_url"],
                "author": {"@type": "Person", "name": CONFIG["developer"]},
                "image": origin + '/assets/social-309.jpg',
            })
        elif source not in ('404', '503'):
            schema.append({"@context":"https://schema.org", "@type":"BreadcrumbList", "itemListElement":[{"@type":"ListItem","position":1,"name":"GenErik DJ","item":origin+'/'},{"@type":"ListItem","position":2,"name":title,"item":canonical}]})
        body = (ROOT / 'content' / (source + '.html')).read_text().replace('{{platforms}}', html.escape(PLATFORMS))
        body = body.replace('{{ios_version}}', html.escape(CONFIG['ios_version']))
        body = body.replace('{{mac_version}}', html.escape(CONFIG['mac_version']))
        body = body.replace('{{app_store_link}}', app_store_link)
        body = body.replace('{{mac_app_store_link}}', mac_app_store_link)
        if is_home or source == 'controllers':
            for placeholder, value in controller_stats.items():
                body = body.replace(placeholder, str(value))
        if source == 'controllers':
            body = body.replace('{{controller_groups}}', controller_groups)
            body = body.replace('{{comparison_date}}', comparison_date.isoformat())
            body = body.replace('{{comparison_date_label}}', f'{comparison_date.day} {comparison_date:%B %Y}')
            body = body.replace('{{ios_comparison}}', comparison_table(comparison['ios'], {
                'app': f"GenErik DJ {CONFIG['ios_version']}",
                'models': app_store_models,
                'notes': 'Mappings available on iPhone and iPad through the App Store.',
                'source': '#mapped-hardware',
                'source_label': 'Catalogue',
            }, 'ios-hardware-ranking'))
            body = body.replace('{{desktop_comparison}}', comparison_table(comparison['desktop'], {
                'app': f"GenErik DJ {CONFIG['mac_version']} for Mac",
                'models': app_store_models,
                'notes': 'Mac App Store mappings. The Mac and iOS builds use the same mapping library.',
                'source': '#mapped-hardware',
                'source_label': 'Catalogue',
            }, 'desktop-hardware-ranking'))
        if is_home:
            body = body.replace('{{testflight_link}}', beta_link())
        page_script = f'<script src="{page_scripts[source]}" defer></script>' if source in page_scripts else ''
        if not is_home:
            body = f'<div class="document-heading"><h1>{html.escape(title)}</h1><a href="/">GenErik DJ</a></div><div class="document-body">{body}</div>'
        robots = '<meta name="robots" content="noindex,follow">' if source in ('404', '503') else ''
        page_class = 'home' if is_home else 'document document--wide' if source == 'controllers' else 'document'
        page = f'''<!doctype html>
<html lang="en-AU"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1">
<title>{html.escape(title_full)}</title><meta name="description" content="{html.escape(description, quote=True)}">
<link rel="canonical" href="{canonical}">{robots}
<meta property="og:type" content="website"><meta property="og:site_name" content="GenErik DJ"><meta property="og:locale" content="en_AU">
<meta property="og:title" content="{html.escape(title_full, quote=True)}"><meta property="og:description" content="{html.escape(description, quote=True)}"><meta property="og:url" content="{canonical}">
<meta property="og:image" content="{origin}/assets/social-309.jpg"><meta property="og:image:width" content="1200"><meta property="og:image:height" content="900"><meta property="og:image:alt" content="GenErik DJ on iPad with two tracks loaded and layered waveforms.">
<meta name="twitter:card" content="summary_large_image"><meta name="theme-color" content="#0b0d0e">
<link rel="icon" href="/assets/favicon.png" type="image/png"><link rel="preload" href="/assets/archivo-latin.woff2" as="font" type="font/woff2" crossorigin><link rel="stylesheet" href="{css}">
<script type="application/ld+json">{json.dumps(schema,ensure_ascii=False).replace('<', chr(92)+'u003c')}</script>
{page_script}</head><body><a class="skip" href="#main">Skip to content</a>
<header class="site-header"><div class="header-inner"><a class="brand" href="/" aria-label="GenErik DJ home"><img src="/assets/mark.png" alt="" width="37" height="37">GenErik DJ</a><nav class="primary-nav" aria-label="Primary">{links(navigation, route)}</nav></div></header>
<main id="main" class="page {page_class}">{body}</main>
<footer class="site-footer"><div class="footer-inner"><nav class="footer-nav" aria-label="Footer">{links(footer, route)}</nav><div class="footer-meta"><p>© 2026 Erik Veland</p><p>Independent DJ software.</p><p><a href="mailto:{CONFIG['contact']}">{CONFIG['contact']}</a></p></div></div></footer></body></html>'''
        target = OUT / ('index.html' if is_home else route.lstrip('/') + '/index.html')
        target.parent.mkdir(parents=True,exist_ok=True)
        target.write_text(page)
    public = [p[0] for p in PAGES if p[1] not in ('404', '503')]
    (OUT / 'sitemap.xml').write_text('<?xml version="1.0" encoding="UTF-8"?>\n<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9">' + ''.join(f'<url><loc>{origin}{p}</loc></url>' for p in public) + '</urlset>\n')
    (OUT / 'robots.txt').write_text(f'User-agent: *\nAllow: /\nSitemap: {origin}/sitemap.xml\n')
    print(f'Built {len(PAGES)} routes in {OUT}')

if __name__ == '__main__':
    build()
