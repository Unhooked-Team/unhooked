import json, sys
o = json.load(open(sys.argv[1]))
def short(c):
    return ' '.join(f"{k}={v}" for k, v in c.items() if k not in ('c',))
print('path', o['path'], '| svgLabels', list(o['svgLabels'].keys()))
print('shapes', o['hrefShapes'])
print('articles', o['articles']['count'], 'videos', len(o['videos']), 'roles', o['roles'])
print('fixed:'); [print('  ', short(f)) for f in o['fixed']]
print('reels/explore links:')
for b in o['reelsExploreLinks'][:8]:
    print(' ', b['href'], '|', b['label']); [print('     ', short(c)) for c in b['chain']]
print('textHits:')
for t in o['textHits']:
    print(' ', t['text']); [print('     ', short(c)) for c in t['chain']]
def tree(n, d=0):
    if not n: return
    print('  ' * d + short(n))
    for c in n.get('c', []): tree(c, d + 1)
if '--tree' in sys.argv: tree(o['mainTree'])
if '--videos' in sys.argv:
    for v in o['videos'][:2]:
        print('video chain:'); [print('   ', short(c)) for c in v]
