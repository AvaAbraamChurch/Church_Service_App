"""Parse St-Takla.org Arabic Bible (converted .doc -> .txt) into structured JSON."""
import re, os, sys, json, gzip

SRC = sys.argv[1]
OUT = sys.argv[2]

DIAC = re.compile('[ً-ْٰـ]')

# file stem -> (id, testament, deutero)
BOOKS = [
 ('01-Genesis','GEN','OT',0),('02-Exodus','EXO','OT',0),('03-Leviticus','LEV','OT',0),('04-Numbers','NUM','OT',0),
 ('05-Deuteronomy','DEU','OT',0),('06-Joshua','JOS','OT',0),('07-Judges','JDG','OT',0),('08-Ruth','RUT','OT',0),
 ('09-1-Samuel','1SA','OT',0),('10-2-Samuel','2SA','OT',0),('11-1-Kings','1KI','OT',0),('12-2-Kings','2KI','OT',0),
 ('13-1-Chronicles','1CH','OT',0),('14-2-Chronicles','2CH','OT',0),('15-Ezra','EZR','OT',0),('16-Nehmiah','NEH','OT',0),
 ('17-Tobit__Deu','TOB','OT',1),('18-Judith__Deu','JDT','OT',1),('19-1-Esther','EST','OT',0),
 ('19-2-Esther-the-rest__Deu','ESA','OT',1),('20-Job','JOB','OT',0),('21-1-Psalms','PSA','OT',0),
 ('21-2-Psalm-151__Deu','PSA151','OT',1),('22-Proverbs','PRO','OT',0),('23-Ecclesiastes','ECC','OT',0),
 ('24-Song-of-Songs','SNG','OT',0),('25-Wisdom__Deu','WIS','OT',1),('26-Sirach__Deu','SIR','OT',1),
 ('27-Isiah','ISA','OT',0),('28-Jeremiah','JER','OT',0),('29-Lamentations','LAM','OT',0),('30-Baruch__Deu','BAR','OT',1),
 ('31-Ezekiel','EZK','OT',0),('32-1-Daniel','DAN','OT',0),('32-2-Daniel-the-rest__Deu','DNA','OT',1),
 ('33-Hosea','HOS','OT',0),('34-Joel','JOL','OT',0),('35-Amos','AMO','OT',0),('36-Obadiah','OBA','OT',0),
 ('37-Jonah','JON','OT',0),('38-Micah','MIC','OT',0),('39-Nahum','NAM','OT',0),('40-Habakuk','HAB','OT',0),
 ('41-Zephaniah','ZEP','OT',0),('42-Haggai','HAG','OT',0),('43-Zechariah','ZEC','OT',0),('44-Malachi','MAL','OT',0),
 ('45-First-Maccabees__Deu','1MA','OT',1),('46-Second-Maccabees__Deu','2MA','OT',1),
 ('47-Matthew','MAT','NT',0),('48-Mark','MRK','NT',0),('49-Luke','LUK','NT',0),('50-John','JHN','NT',0),
 ('51-Acts','ACT','NT',0),('52-Romans','ROM','NT',0),('53-1-Corinthians','1CO','NT',0),('54-2-Corinthians','2CO','NT',0),
 ('55-Galatians','GAL','NT',0),('56-Ephesians','EPH','NT',0),('57-Philipians','PHP','NT',0),('58-Colossians','COL','NT',0),
 ('59-1-thessalonians','1TH','NT',0),('60-2-thessalonians','2TH','NT',0),('61-1-Timothy','1TI','NT',0),
 ('62-2-Timothy','2TI','NT',0),('63-Titus','TIT','NT',0),('64-Phillemon','PHM','NT',0),('65-Hebrews','HEB','NT',0),
 ('66-James','JAS','NT',0),('67-1-Peter','1PE','NT',0),('68-2-Peter','2PE','NT',0),('69-1-John','1JN','NT',0),
 ('70-2-John','2JN','NT',0),('71-3-John','3JN','NT',0),('72-Jude','JUD','NT',0),('73-Revelation','REV','NT',0),
]

UNITS = {'الاول':1,'الحادي':1,'الواحد':1,'الثاني':2,'الثالث':3,'الرابع':4,'الخامس':5,'السادس':6,
         'السابع':7,'الثامن':8,'التاسع':9,'العاشر':10}
TENS = {'العشرون':20,'الثلاثون':30,'الاربعون':40,'الخمسون':50,'الستون':60,'السبعون':70,'الثمانون':80,'التسعون':90}

def norm_letters(s):
    s = DIAC.sub('', s)
    return re.sub('[أإآٱ]', 'ا', s)

def ordinal(words):
    m = re.search(r'\d+', words)
    if m: return int(m.group())
    total = 0
    for w in norm_letters(words).split():
        if w.startswith('و') and w[1:] in UNITS or w.startswith('و') and w[1:] in TENS or w in ('والمئة','والمائة'):
            w = w[1:]
        if w in UNITS: total += UNITS[w]
        elif w in TENS: total += TENS[w]
        elif w == 'عشر': total += 10
        elif w in ('المئة','المائة','مئة','مائة'): total += 100
        elif w == 'بعد': pass
        else: raise ValueError('ordinal word: %r in %r' % (w, words))
    return total

# Source typos fixed here (documented, minimal).
FIXUPS = [
    # Matthew 17: verse marker 26 missing in source
    ('47-Matthew', 'قَالَ لَهُ بُطْرُسُ: «مِنَ الأَجَانِبِ»', '26قَالَ لَهُ بُطْرُسُ: «مِنَ الأَجَانِبِ»'),
]

HEAD = re.compile(r'^(ال)?(ا)?صحاح\s+(.*)$|^(ال)?مزمور\s+(.*)$')

def heading(line):
    x = norm_letters(line.strip())
    m = HEAD.match(x)
    if not m: return None
    rest = m.group(3) if m.group(3) is not None else m.group(5)
    # superscription lines like 'مزمور لداود' are not headings: require an ordinal/number
    try:
        n = ordinal(rest)
    except ValueError:
        return None
    return n if n > 0 else None

def split_verses(text, warn):
    """Sequential verse-number scan. Works for '1text 2text' and '  4. text' styles."""
    verses = []
    m = re.search(r'(?<![\d])(\d+)\s*[.\-]?\s*', text)
    if not m: return None, verses
    pre = text[:m.start()].strip()
    cur = int(m.group(1)); pos = m.end()
    while True:
        nxt = None
        for step in range(1, 4):
            pat = re.compile(r'(?<![\d])%d(?![\d])\s*[.\-]?\s*' % (cur + step))
            mm = pat.search(text, pos)
            if mm:
                # make sure no nearer candidate of a smaller step exists (step order guarantees preference)
                nxt = (cur + step, mm); break
        body = text[pos: nxt[1].start() if nxt else len(text)]
        body = re.sub(r'\s+', ' ', body).strip()
        if body: verses.append([cur, body])
        if not nxt: break
        if nxt[0] != cur + 1: warn('gap after verse %d -> %d' % (cur, nxt[0]))
        cur, pos = nxt[0], nxt[1].end()
    return pre or None, verses

def parse_file(path, warns):
    raw = open(path, encoding='utf-8-sig').read().replace('\r', '')
    for stem, old, new in FIXUPS:
        if os.path.basename(path).startswith(stem):
            assert raw.count(old) == 1, (stem, old)
            raw = raw.replace(old, new)
    lines = raw.split('\n')
    if not any(heading(l) is not None for l in lines):
        # single-chapter book (Obadiah, Philemon, Jude, 2/3 John): drop title line, one chapter
        nonempty = [i for i, l in enumerate(lines) if l.strip()]
        lines = ['الإصحاح الأول'] + lines[nonempty[0] + 1:]
    chapters = []; cur_n = None; buf = []
    def flush():
        if cur_n is None: return
        kept = []
        for l in buf:
            s = l.strip()
            if not s: continue
            # Psalm 119 Hebrew-letter section markers (single letters)
            if len(norm_letters(s).replace('ـ','')) <= 2 and not re.search(r'\d', s): continue
            kept.append(s)
        title, vs = split_verses('\n'.join(kept), lambda w: warns.append('%s ch%d: %s' % (os.path.basename(path), cur_n, w)))
        if vs:  # skip stray headings with no verses (e.g. duplicate 'اصحاح 39' in Ezekiel)
            chapters.append({'n': cur_n, 'title': title, 'verses': vs})
    for l in lines:
        h = heading(l)
        if h is not None:
            flush(); cur_n = h; buf = []
        else:
            buf.append(l)
    flush()
    return chapters

out = []
warns = []
for stem, bid, test, deu in BOOKS:
    chs = parse_file(os.path.join(SRC, stem + '.txt'), warns)
    out.append({'id': bid, 'testament': test, 'deutero': bool(deu), 'chapters': chs})

# merge Psalm 151 into Psalms
p151 = next(b for b in out if b['id'] == 'PSA151')
psa = next(b for b in out if b['id'] == 'PSA')
for c in p151['chapters']:
    c['n'] = 151; psa['chapters'].append(c)
out = [b for b in out if b['id'] != 'PSA151']

# compact: chapters -> {"n","t"?, "v": [[n,text],..]}
compact = {'version': 1, 'source': 'St-Takla.org — Arabic Bible (Van Dyck) with diacritics', 'books': []}
total = 0
for b in out:
    cs = []
    for c in b['chapters']:
        d = {'n': c['n'], 'v': c['verses']}
        if c['title']: d['t'] = re.sub(r'\s+', ' ', c['title'])
        cs.append(d); total += len(c['verses'])
    compact['books'].append({'id': b['id'], 'testament': b['testament'], 'deutero': b['deutero'], 'chapters': cs})

js = json.dumps(compact, ensure_ascii=False, separators=(',', ':'))
open(OUT + '.json', 'w', encoding='utf-8').write(js)
with gzip.open(OUT + '.json.gz', 'wb', compresslevel=9) as g: g.write(js.encode('utf-8'))
print('books', len(compact['books']), 'verses', total, 'json bytes', len(js.encode()), 'gz', os.path.getsize(OUT + '.json.gz'))
print('warnings', len(warns)); print('\n'.join(warns[:80]))
for b in compact['books']:
    ns = [c['n'] for c in b['chapters']]
    print(b['id'], len(ns), 'ch', '' if ns == list(range(ns[0], ns[0]+len(ns))) else 'NONSEQ %s' % ns, sum(len(c['v']) for c in b['chapters']))
