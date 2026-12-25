"""Builds assets/special/passages.json, the data of the app's "Special verses"
section, from the report in local-plan/:

    python3 tool/special_passages.py

The hadith texts, translations, grades and notes are taken word for word from
the report; only the verse ranges (SEGMENTS) and which disputed reports belong
to which entry (OTHER_REPORTS) are set here. Run it again whenever the report
changes. Anything the script cannot place is printed as a warning.
"""
import json
import pathlib
import re
import sys

ROOT = pathlib.Path(__file__).resolve().parent.parent
REPORT = ROOT / 'local-plan' / 'Special ayat and surahs of the Quran in authentic hadith.md'
OUT = ROOT / 'assets' / 'special' / 'passages.json'

# Entry number -> the verses it covers: (surah, first verse, last verse).
SEGMENTS = {
    1: [(2, 255, 255)],
    2: [(2, 285, 286)],
    3: [(18, 1, 10)],
    4: [(3, 190, 200)],
    5: [(99, 7, 8)],
    6: [(2, 163, 163), (3, 1, 2)],
    7: [(1, 1, 7)],
    8: [(2, 1, 286), (3, 1, 200)],
    9: [(18, 1, 110)],
    10: [(67, 1, 30)],
    11: [(48, 1, 29)],
    12: [(81, 1, 29), (82, 1, 19), (84, 1, 25)],
    13: [(109, 1, 6)],
    14: [(112, 1, 4)],
    15: [(113, 1, 5), (114, 1, 6), (112, 1, 4)],
}

# The four Quranic supplications, by their heading in the report.
DUA_SEGMENTS = {
    'Our Lord, give us good in this world and good in the Hereafter': [(2, 201, 201)],
    'The supplication of Yunus (Dhun-Nun)': [(21, 87, 87)],
    'We belong to Allah and to Him we return': [(2, 156, 156)],
    'Allah is enough for us, and He is the best to rely on': [(3, 173, 173)],
}

# Entry number -> codes of the disputed reports (sections A and B) about it.
OTHER_REPORTS = {
    1: ['B1'],
    3: ['A3', 'B2'],
    5: ['A4'],
    9: ['B2'],
    10: ['A1', 'A9', 'B3'],
    13: ['A4', 'A8'],
}

warnings = []


def warn(msg):
    warnings.append(msg)


def plain(text):
    """Markdown to plain text: links keep their words, emphasis marks go."""
    text = re.sub(r'\[([^\]]+)\]\(([^)]+)\)', r'\1', text)
    text = re.sub(r'<(https?://[^>]+)>', r'\1', text)
    text = text.replace('**', '')
    text = re.sub(r'(?<![\w*])\*(?!\s)([^*]+?)\*(?![\w*])', r'\1', text)
    return text.replace('\\.', '.').strip()


# The report's pointers to its own layout, said the way the app lays it out.
# Only these phrases change; the substance stays word for word.
LAYOUT = [
    (r'It is in the (?:tab on disputed reports|same tab), sections? [AB]\.', 'It is under “Other reports” below.'),
    (r'Both are in the same tab, sections A and B\.', 'Both are under “Other reports” below.'),
    (r' is in the tab on disputed reports, section [AB]\.', ' is under “Other reports” below.'),
    (r' are in the tab on disputed reports, section [AB]\.', ' are under “Other reports” below.'),
    (r'see entry 3\.', 'see “The first ten ayat of Surat al-Kahf”.'),
    (r'\bthis report\b', 'this collection'),
]


def for_app(text):
    for pattern, replacement in LAYOUT:
        text = re.sub(pattern, replacement, text)
    if re.search(r'\btab\b|\bsection [ABC]\b|\bentry \d+', text):
        warn(f'layout reference left: {text[:90]}')
    return text


def links(text):
    return [{'label': plain(l), 'url': u} for l, u in re.findall(r'\[([^\]]+)\]\((https?://[^)]+)\)', text)]


ARABIC = re.compile(r'[\u0600-\u06FF]')
HADITH_HEAD = re.compile(r'^\*\*(.+?)\*\* \(sunnah\.com numbering\) · \[sunnah\.com\]\((.+?)\)$')


def paragraphs(lines):
    """Blank-line separated paragraphs; a bullet list stays one paragraph."""
    out, cur = [], []
    for line in lines:
        if line.strip():
            cur.append(line.rstrip())
        elif cur:
            out.append(cur)
            cur = []
    if cur:
        out.append(cur)
    return out


def hadiths(lines, where):
    """The hadith blocks in a run of lines."""
    found, cur = [], None
    for para in paragraphs(lines):
        text = ' '.join(para)
        m = HADITH_HEAD.match(text)
        if m:
            cur = {'ref': m.group(1), 'url': m.group(2), 'narrator': '', 'arabic': '', 'translation': '',
                   'grade': '', 'notes': []}
            found.append(cur)
        elif cur is None:
            continue  # the ayah text before the first hadith
        elif text.startswith('Narrator:'):
            cur['narrator'] = plain(text)
        elif text.startswith('*Translation'):
            cur['translation'] = plain(text.split(':*', 1)[1])
        elif text.startswith('*Grade:*'):
            cur['grade'] = plain(text.split(':*', 1)[1])
        elif text.startswith('*Note:*'):
            cur['notes'].append(for_app(plain(text.split(':*', 1)[1])))
        elif ARABIC.search(text) and not text.startswith('*'):
            cur['arabic'] = (cur['arabic'] + ' ' + text).strip()
        else:
            warn(f'{where}: paragraph not placed: {text[:80]}')
    for h in found:
        for k in ('narrator', 'arabic', 'translation', 'grade'):
            if not h[k]:
                warn(f"{where}: {h['ref']} has no {k}")
    return found


def sections(lines, level):
    """Splits lines at headings of the given level: [(heading, lines)]."""
    mark = '#' * level + ' '
    out = []
    for line in lines:
        if line.startswith(mark):
            out.append((line[len(mark):].strip(), []))
        elif out:
            out[-1][1].append(line)
    return out


def bullets(lines):
    return [plain(l[2:]) for l in lines if l.startswith('- ')]


def segment_dicts(segs):
    return [{'surah': s, 'from': a, 'to': b} for s, a, b in segs]


def main():
    lines = REPORT.read_text(encoding='utf-8').splitlines()
    tops = sections(lines, 1)
    by_title = {t: body for t, body in tops}
    first = by_title['1. Special ayat']
    second = by_title['2. Special surahs']
    disputed = by_title['Disputed, weak and open questions']

    # Sections A and B (disputed) and C (do not use).
    reports = {}
    for title, body in sections(disputed, 2):
        for sub, sublines in sections(body, 3):
            m = re.match(r'^([ABC]\d+)\. (.+)$', sub)
            if not m:
                continue
            code, name = m.groups()
            r = {'code': code, 'title': plain(name), 'refs': [], 'summary': '', 'gradings': [], 'status': '',
                 'notes': []}
            paras = paragraphs(sublines)
            for i, para in enumerate(paras):
                text = ' '.join(para)
                if text.startswith('**') and 'sunnah.com' in text:
                    r['refs'] = links(text)
                    r['refs'] = [{'label': re.sub(r'\*\*', '', x).strip(), 'url': u}
                                 for x, u in re.findall(r'(\*\*[^*]+\*\*) · \[sunnah\.com\]\((https?://[^)]+)\)', text)]
                elif text.startswith('*What it says'):
                    r['summary'] = plain(text.split(':*', 1)[1])
                elif text.startswith('*Gradings') and i + 1 < len(paras):
                    r['gradings'] = bullets(paras[i + 1])
                elif text.startswith('*Status:*'):
                    r['status'] = plain(text.split(':*', 1)[1])
                elif text.startswith('*Note:*'):
                    r['notes'].append(plain(text.split(':*', 1)[1]))
                elif text.startswith('*Opened for this report:*') and i + 1 < len(paras):
                    r['refs'] = [l for p in paras[i + 1] for l in links(p)]
            if not r['summary']:
                warn(f'{code}: no summary')
            if code.startswith('A') and not r['status']:
                r['status'] = 'Graders differ: at least one accepts it and at least one calls it weak.'
            if code.startswith('C') and not r['status']:
                r['status'] = 'Do not use: graded weak or fabricated by every grader listed.'
            reports[code] = r

    passages = []
    for group, body in (('ayat', first), ('surahs', second)):
        for heading, entry in sections(body, 2):
            m = re.match(r'^(\d+)\. (.+)$', heading)
            if not m:
                if heading.startswith('Words of the Quran used as supplications'):
                    for dua, dlines in sections(entry, 3):
                        dua = dua.strip('“”')
                        segs = DUA_SEGMENTS.get(dua)
                        if segs is None:
                            warn(f'supplication not mapped: {dua}')
                            continue
                        passages.append({
                            'id': 'dua-' + re.sub(r'[^a-z]+', '-', dua.lower()).strip('-')[:40],
                            'group': 'duas',
                            'title': dua,
                            'subtitle': '',
                            'singledOutFor': 'Said as a supplication',
                            'short': '',
                            'segments': segment_dicts(segs),
                            'hadiths': hadiths(dlines, dua),
                            'keepExact': [],
                            'otherReports': [],
                        })
                elif not heading.startswith('Fixed times'):
                    warn(f'section not used: {heading}')
                continue
            number, full = int(m.group(1)), m.group(2)
            t = re.match(r'^(.*?)\s*\(([^()]*)\)$', full)
            title, subtitle = (t.group(1), t.group(2)) if t else (full, '')
            parts = dict(sections(entry, 3))
            intro = ' '.join(l for l in entry[:3] if l.startswith('What it is singled out for'))
            singled = re.search(r'singled out for: \*\*(.+?)\*\*', intro)
            passages.append({
                'id': f'entry-{number}',
                'number': number,
                'group': group,
                'title': plain(title),
                'subtitle': plain(subtitle),
                'singledOutFor': singled.group(1) if singled else '',
                'short': for_app(plain(' '.join(parts.get('In short', [])).strip())),
                'segments': segment_dicts(SEGMENTS[number]),
                'hadiths': hadiths(parts.get('What the hadith say', []), f'entry {number}'),
                'keepExact': [for_app(b) for b in bullets(parts.get('Points to keep exact', []))],
                'otherReports': [reports[c] for c in OTHER_REPORTS.get(number, [])],
            })

    numbers = sorted(p['number'] for p in passages if 'number' in p)
    if numbers != list(range(1, 16)):
        warn(f'main entries found: {numbers}')
    data = {
        'source': 'Special ayat and surahs of the Quran in authentic hadith (report, 24 December 2026)',
        'passages': passages,
        'notUsed': [r for c, r in sorted(reports.items()) if c.startswith('C')],
    }
    OUT.parent.mkdir(parents=True, exist_ok=True)
    OUT.write_text(json.dumps(data, ensure_ascii=False, indent=1) + '\n', encoding='utf-8')
    print(f'{len(passages)} passages, {sum(len(p["hadiths"]) for p in passages)} hadith, '
          f'{len(data["notUsed"])} not used -> {OUT.relative_to(ROOT)}')
    for w in warnings:
        print('warning:', w, file=sys.stderr)


if __name__ == '__main__':
    main()
