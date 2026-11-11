// ── answers & grading — keep identical to BibleQuizAnswers in
// lib/core/models/bible/bible_quiz_model.dart ─────────────────────────────
// One string per question ('' = skipped):
//   single / trueFalse: "2" · multi: "0,2" (sorted) · order: "2,0,1"
//   fill: the typed text; key = accepted answers, one per line.

export function toStrings(v: unknown): string[] {
  if (!Array.isArray(v)) return [];
  return v.map((e) =>
    typeof e === 'number' ? (e < 0 ? '' : String(Math.trunc(e))) : typeof e === 'string' ? e : ''
  );
}

export function decodeIndexes(s: string): number[] {
  if (s.trim() === '') return [];
  return s.split(',').map((p) => {
    const n = Number.parseInt(p.trim(), 10);
    return Number.isNaN(n) ? -1 : n;
  });
}

const encodeIndexes = (ix: number[]) => ix.join(',');
const encodeMulti = (ix: number[]) => encodeIndexes([...new Set(ix)].sort((a, b) => a - b));

const TASHKEEL = /[ؐ-ًؚ-ٰٟۖ-ۭـ]/g;
const PUNCT = /[.,،؛;:!؟?"«»()\-]/g;

export function normalize(s: string): string {
  return s
    .replace(TASHKEEL, '')
    .replace(/[أإآٱ]/g, 'ا')
    .replace(/ى/g, 'ي')
    .replace(/ة/g, 'ه')
    .replace(/ؤ/g, 'و')
    .replace(/ئ/g, 'ي')
    .replace(PUNCT, ' ')
    .replace(/\s+/g, ' ')
    .trim()
    .toLowerCase();
}

export function isCorrect(type: string, answer: string, key: string): boolean {
  if (answer.trim() === '' || key.trim() === '') return false;
  if (type === 'fill') {
    const a = normalize(answer);
    return a !== '' && key.split('\n').map((l) => l.trim()).filter(Boolean)
      .some((k) => normalize(k) === a);
  }
  if (type === 'multi') {
    return encodeMulti(decodeIndexes(answer)) === encodeMulti(decodeIndexes(key));
  }
  return encodeIndexes(decodeIndexes(answer)) === encodeIndexes(decodeIndexes(key));
}

