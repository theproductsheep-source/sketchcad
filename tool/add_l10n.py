"""Acrescenta chaves aos três ARB (pt é o modelo).

Uso: python3 tool/add_l10n.py arquivo.json
O JSON tem {chave: {pt, en, es, ph?}} e, opcionalmente, "_remove": {"keys": [...]}.
"""
import json
import sys
from collections import OrderedDict

new = json.load(open(sys.argv[1], encoding='utf-8'), object_pairs_hook=OrderedDict)
remove = new.pop('_remove', {}).get('keys', [])
for lang in ('pt', 'en', 'es'):
    path = f'lib/l10n/app_{lang}.arb'
    data = json.load(open(path, encoding='utf-8'), object_pairs_hook=OrderedDict)
    for key, entry in new.items():
        if key in data:
            continue
        data[key] = entry[lang]
        ph = entry.get('ph')
        if ph and lang == 'pt':
            data['@' + key] = {'placeholders': {p: {'type': t} for p, t in ph.items()}}
    for k in remove:
        data.pop(k, None)
        data.pop('@' + k, None)
    with open(path, 'w', encoding='utf-8') as f:
        json.dump(data, f, ensure_ascii=False, indent=2)
        f.write('\n')
print('ok')
