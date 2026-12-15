#!/usr/bin/env python3
"""Turns ElevenLabs recordings into one audio clip per spoken line.

Lines come from `collect_lines_test.dart` (tool/voice/lines/<tag>.json).
They are recorded in chunks: each chunk is one ElevenLabs generation that
reads a few dozen lines, one per paragraph. Using the word timings that
come with the recording, this cuts it between lines, trims each clip and saves it as
AAC in assets/audio/<tag>/, with index.json mapping the exact line text the
app speaks to its file.

  python3 tool/voice/make_clips.py prepare ur-PK [--part games]
      writes tool/voice/work/ur-PK/chunks.json and prints each chunk's text
  python3 tool/voice/make_clips.py cut ur-PK 0 recording.mp3 words.json
      cuts chunk 0 at the word timings ElevenLabs returns with the
      recording, and adds its clips to assets/audio/ur-PK/

Needs only macOS `afconvert`.
"""
import array
import hashlib
import json
import os
import re
import subprocess
import sys
import tempfile
import wave

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
LINES = os.path.join(ROOT, 'tool', 'voice', 'lines')
WORK = os.path.join(ROOT, 'tool', 'voice', 'work')
ASSETS = os.path.join(ROOT, 'assets', 'audio')
CHUNK_CHARS = 520

# How a line is read aloud when its written form would be read badly:
# lone letters by name, counts and sums in words.
NUMBERS = {
    'en': 'zero one two three four five six seven eight nine ten'.split(),
    'de': 'null eins zwei drei vier fünf sechs sieben acht neun zehn'.split(),
    'ur': 'صفر ایک دو تین چار پانچ چھ سات آٹھ نو دس'.split(),
}
PLUS = {'en': 'plus', 'de': 'plus', 'ur': 'جمع'}
EQUALS = {'en': 'is', 'de': 'ist', 'ur': 'برابر'}
LETTER_NAMES = {
    'de': dict(zip('ABCDEFGHIJKLMNOPQRSTUVWXYZ',
                   'A Be Ce De E Ef Ge Ha I Jott Ka El Em En O Pe Ku Er Es Te U Fau We Ix Ypsilon Zett'.split())),
    'ur': {
        'ا': 'الف', 'ب': 'بے', 'پ': 'پے', 'ت': 'تے', 'ٹ': 'ٹے', 'ث': 'ثے', 'ج': 'جیم', 'چ': 'چے',
        'ح': 'حے', 'خ': 'خے', 'د': 'دال', 'ڈ': 'ڈال', 'ذ': 'ذال', 'ر': 'رے', 'ڑ': 'ڑے', 'ز': 'زے',
        'ژ': 'ژے', 'س': 'سین', 'ش': 'شین', 'ص': 'صاد', 'ض': 'ضاد', 'ط': 'طوئے', 'ظ': 'ظوئے',
        'ع': 'عین', 'غ': 'غین', 'ف': 'فے', 'ق': 'قاف', 'ک': 'کاف', 'گ': 'گاف', 'ل': 'لام', 'م': 'میم',
        'ن': 'نون', 'و': 'واؤ', 'ہ': 'ہے', 'ی': 'چھوٹی یے', 'ے': 'بڑی یے', 'ء': 'ہمزہ',
    },
}
URDU_DIGITS = '۰۱۲۳۴۵۶۷۸۹'


def ascii_digits(s):
    return ''.join(str(URDU_DIGITS.index(c)) if c in URDU_DIGITS else c for c in s)


def spoken(text, lang):
    t = ascii_digits(text.strip())
    if len(t) == 1 and not t.isdigit():
        return LETTER_NAMES.get(lang, {}).get(t, t) + '.'
    m = re.fullmatch(r'(\d+) \+ (\d+) = (\d+)', t)
    if m:
        a, b, c = (NUMBERS[lang][int(x)] for x in m.groups())
        return f'{a} {PLUS[lang]} {b} {EQUALS[lang]} {c}.'.capitalize()
    m = re.fullmatch(r'(\d+)(!.*)?', t)
    if m:
        word = NUMBERS[lang][int(m.group(1))]
        return word.capitalize() + (m.group(2) or '!')
    names = LETTER_NAMES.get(lang)
    if names:
        # A lone letter inside a sentence ("ب والے بلبلے"), by its name.
        t = re.sub(r'(?<!\S)(\S)(?=[\s,!?.؟۔-]|$)', lambda c: names.get(c.group(1), c.group(1)), t)
    if lang == 'ur':
        # Urdu digits inside a sentence, as words.
        t = re.sub(r'\d+', lambda d: NUMBERS['ur'][int(d.group())], t)
    if not re.search(r'[.!?؟۔]$', t):
        t += '.'
    return t


def clip_name(key):
    return hashlib.sha1(key.encode()).hexdigest()[:12] + '.m4a'


def prepare(tag, parts):
    lang = tag.split('-')[0]
    data = json.load(open(os.path.join(LINES, f'{tag}.json'), encoding='utf-8'))
    index = load_index(tag)
    lines = [k for p in parts for k in data[p] if k not in index]
    chunks, cur, size = [], [], 0
    for key in lines:
        say = spoken(key, lang)
        if cur and size + len(say) > CHUNK_CHARS:
            chunks.append(cur)
            cur, size = [], 0
        cur.append({'key': key, 'say': say})
        size += len(say) + 2
    if cur:
        chunks.append(cur)
    os.makedirs(os.path.join(WORK, tag), exist_ok=True)
    json.dump(chunks, open(os.path.join(WORK, tag, 'chunks.json'), 'w', encoding='utf-8'), ensure_ascii=False, indent=1)
    total = 0
    for i, c in enumerate(chunks):
        text = '\n\n'.join(l['say'] for l in c)
        total += len(text)
        print(f'=== chunk {i}: {len(c)} lines, {len(text)} chars ===')
        print(text)
    print(f'--- {tag}: {len(chunks)} chunks, {total} chars')


def load_index(tag):
    path = os.path.join(ASSETS, tag, 'index.json')
    return json.load(open(path, encoding='utf-8')) if os.path.exists(path) else {}


def read_pcm(mp3):
    tmp = tempfile.mktemp(suffix='.wav')
    subprocess.run(['afconvert', '-f', 'WAVE', '-d', 'LEI16@22050', '-c', '1', mp3, tmp], check=True)
    with wave.open(tmp) as w:
        rate = w.getframerate()
        pcm = array.array('h', w.readframes(w.getnframes()))
    os.remove(tmp)
    return rate, pcm


def norm(s):
    return ''.join(c for c in s.lower() if c.isalnum())


def line_spans(chunk, words):
    """Start and end (seconds) of each line, from ElevenLabs' word timings.

    Words are matched to lines by their letters, so punctuation the model
    splits off or merges in does not matter. Fails loudly on a mismatch:
    a clip must never hold the wrong words."""
    spans, w = [], 0
    for line in chunk:
        target, acc, first = norm(line['say']), '', None
        while acc != target:
            if w >= len(words):
                sys.exit(f'recording ends before: {line["say"]}')
            piece = norm(words[w]['text'])
            if piece and not target.startswith(acc + piece):
                sys.exit(f'recording says {words[w]["text"]!r} where {line["say"]!r} expects {target[len(acc):][:20]!r}')
            if piece and first is None:
                first = words[w]['start']
            acc += piece
            last = words[w]['end']
            w += 1
        spans.append((first, last))
    return spans


def cut(tag, chunk_id, mp3, words_json):
    chunk = json.load(open(os.path.join(WORK, tag, 'chunks.json'), encoding='utf-8'))[chunk_id]
    words = json.load(open(words_json, encoding='utf-8'))
    spans = line_spans(chunk, words)
    rate, pcm = read_pcm(mp3)
    hop = rate // 100  # 10 ms frames
    energy = [(sum(x * x for x in pcm[i:i + hop]) / hop) ** .5 for i in range(0, len(pcm) - hop, hop)]
    loud = sorted(energy)[int(len(energy) * .9)]
    quiet = [e < loud * .03 for e in energy]

    out = os.path.join(ASSETS, tag)
    os.makedirs(out, exist_ok=True)
    index = load_index(tag)
    for k, line in enumerate(chunk):
        # Cut halfway between this line and its neighbours, then trim the
        # silence at both ends, keeping a short natural lead-in and tail.
        lo = 0 if k == 0 else (spans[k - 1][1] + spans[k][0]) / 2
        hi = len(energy) / 100 if k == len(chunk) - 1 else (spans[k][1] + spans[k + 1][0]) / 2
        a, b = int(lo * 100), min(len(energy), int(hi * 100))
        while a < b and quiet[a]:
            a += 1
        while b > a and quiet[b - 1]:
            b -= 1
        a, b = max(0, a - 5), min(len(energy), b + 15)
        tmp = tempfile.mktemp(suffix='.wav')
        with wave.open(tmp, 'wb') as w:
            w.setnchannels(1)
            w.setsampwidth(2)
            w.setframerate(rate)
            w.writeframes(pcm[a * hop:b * hop].tobytes())
        name = clip_name(line['key'])
        subprocess.run(['afconvert', '-f', 'm4af', '-d', 'aac', '-b', '48000', tmp, os.path.join(out, name)], check=True)
        os.remove(tmp)
        index[line['key']] = name
        print(f'{(b - a) / 100:5.2f}s  {line["say"]}')
    json.dump(dict(sorted(index.items())), open(os.path.join(out, 'index.json'), 'w', encoding='utf-8'),
              ensure_ascii=False, indent=1)


if __name__ == '__main__':
    cmd, tag = sys.argv[1], sys.argv[2]
    if cmd == 'prepare':
        parts = ['games', 'lessons']
        if '--part' in sys.argv:
            parts = [sys.argv[sys.argv.index('--part') + 1]]
        prepare(tag, parts)
    elif cmd == 'cut':
        cut(tag, int(sys.argv[3]), sys.argv[4], sys.argv[5])
