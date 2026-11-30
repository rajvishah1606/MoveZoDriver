"""Read-only Dart UI scan; --patch prints mechanical display-widget edits.

This scanner skips comments and Dart string literals when replacing constructors.
Run from the repository root. It never writes project files.
"""
import argparse
import json
import pathlib
import re

TOKEN = re.compile(r"//[^\n]*|/\*[\s\S]*?\*/|r?'(?:\\.|[^'\\])*'|r?\"(?:\\.|[^\"\\])*\"|\bText\s*\(")

def migrate(source):
    return TOKEN.sub(lambda m: "AppLocalizedText(" if re.fullmatch(r"Text\s*\(", m.group()) else m.group(), source)

def patch_for(path):
    old = path.read_text()
    new = migrate(old)
    if new == old:
        return None
    if not re.search(r"^part of ", new, re.M):
        new = "import 'package:movezodriver/core/widgets/app_localized_text.dart';\n" + new
    import difflib
    lines = list(difflib.unified_diff(old.splitlines(), new.splitlines(), n=2))[2:]
    return "*** Begin Patch\n*** Update File: " + str(path.resolve()) + "\n" + "\n".join("@@" if line.startswith("@@") else line for line in lines) + "\n*** End Patch"

def protect_data(path):
    old = path.read_text()
    # These model fields are customer/server data, not UI copy.
    pattern = re.compile(r'(AppLocalizedText\(\s*(?:offer\.(?:customerName|customerPhone|receiverName|receiverPhone|pickupAddress|dropAddress|instructions|orderId|customerRating)|order\.(?:id|bookingReference)|address|label|name)\s*,)(?!\s*translate:)')
    # Generic labels ARE UI text; only address widgets use label as route data.
    if path.name not in ['trip_stop_row.dart', 'route_row.dart']:
        pattern = re.compile(pattern.pattern.replace('|label', ''))
    new = pattern.sub(r'\1\ntranslate: false,', old)
    if new == old: return None
    import difflib
    lines = list(difflib.unified_diff(old.splitlines(), new.splitlines(), n=2))[2:]
    return '*** Begin Patch\n*** Update File: ' + str(path.resolve()) + '\n' + '\n'.join('@@' if l.startswith('@@') else l for l in lines) + '\n*** End Patch'

if __name__ == '__main__':
    parser = argparse.ArgumentParser()
    parser.add_argument('--patch', action='store_true')
    parser.add_argument('--file')
    parser.add_argument('--patch-all', action='store_true')
    parser.add_argument('--missing', action='store_true')
    parser.add_argument('--protect-data', action='store_true')
    args = parser.parse_args()
    if args.protect_data:
        print(json.dumps([patch for p in pathlib.Path('lib/screens').rglob('*.dart') if (patch := protect_data(p))]))
    elif args.missing:
        catalog = json.loads(pathlib.Path('assets/translations/en.json').read_text())
        copies = set(catalog.values()) | set(catalog.keys())
        found = {}
        for p in pathlib.Path('lib/screens').rglob('*.dart'):
            for m in TOKEN.finditer(p.read_text()):
                value = m.group()
                if not value.startswith(("'", '"')): continue
                value = value[1:-1]
                if '$' in value or '\\' in value or '\n' in value or value in copies: continue
                if not re.match(r'[A-Z]', value) or '/' in value: continue
                found.setdefault(value, []).append(str(p))
        print(json.dumps(found, ensure_ascii=False))
    elif args.patch_all:
        patches = [patch_for(p) for p in pathlib.Path('lib').rglob('*.dart') if p.name != 'app_localized_text.dart']
        print(json.dumps([p for p in patches if p]))
    elif args.patch:
        print(json.dumps(patch_for(pathlib.Path(args.file))))
    else:
        files = [str(p) for p in pathlib.Path('lib').rglob('*.dart')
                 if p.name != 'app_localized_text.dart' and migrate(p.read_text()) != p.read_text()]
        print(json.dumps(files))
