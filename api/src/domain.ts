// 纯函数：分组、复习调度、日期、答案比对。不依赖数据库，便于单测。

import type { GroupMode } from './config.ts';

/** 把单元词数切成每组的词数 */
export function groupSizes(total: number, size: number, mode: GroupMode): number[] {
  if (total <= 0) return [];
  if (size <= 0) throw new Error('groupSize 必须大于 0');
  const count = Math.ceil(total / size);
  if (mode === 'chunk') {
    return Array.from({ length: count }, (_, i) => Math.min(size, total - i * size));
  }
  const base = Math.floor(total / count);
  const extra = total % count;
  return Array.from({ length: count }, (_, i) => base + (i < extra ? 1 : 0));
}

/** 第 index 组在单元词表中的 [start, end) 区间 */
export function groupRange(sizes: number[], index: number): [number, number] {
  if (index < 0 || index >= sizes.length) throw new RangeError('分组不存在');
  const start = sizes.slice(0, index).reduce((a, b) => a + b, 0);
  return [start, start + sizes[index]];
}

/** 上海时区的日期字符串 YYYY-MM-DD */
export function localDate(d: Date, timeZone: string): string {
  return new Intl.DateTimeFormat('en-CA', { timeZone, year: 'numeric', month: '2-digit', day: '2-digit' }).format(d);
}

export function addDays(date: string, days: number): string {
  const d = new Date(`${date}T00:00:00Z`);
  d.setUTCDate(d.getUTCDate() + days);
  return d.toISOString().slice(0, 10);
}

export interface ReviewState {
  stage: number;
  dueDate: string | null;
}

/**
 * 复习调度：答对进入下一档间隔，走完全部间隔后 dueDate 为 null（视为掌握）；
 * 答错回到第一档。
 */
export function nextReview(stage: number, correct: boolean, today: string, intervals: number[]): ReviewState {
  if (!correct) return { stage: 0, dueDate: addDays(today, intervals[0]) };
  const next = stage + 1;
  if (next >= intervals.length) return { stage: next, dueDate: null };
  return { stage: next, dueDate: addDays(today, intervals[next]) };
}

/** 学完一组后的初始复习状态 */
export function firstReview(today: string, intervals: number[]): ReviewState {
  return { stage: 0, dueDate: addDays(today, intervals[0]) };
}

/** 填空与拼写的模糊匹配：忽略大小写、首尾空白、多余空格与弯引号差异 */
export function normalizeAnswer(s: string): string {
  return s
    .trim()
    .toLowerCase()
    .replace(/[‘’]/g, "'")
    .replace(/\s+/g, ' ');
}

export function answerMatches(input: string, expected: string): boolean {
  return normalizeAnswer(input) === normalizeAnswer(expected);
}

/** 连续打卡天数：从今天（或昨天）往前数 */
export function streak(dates: string[], today: string): number {
  const set = new Set(dates);
  let cursor = set.has(today) ? today : addDays(today, -1);
  let n = 0;
  while (set.has(cursor)) {
    n++;
    cursor = addDays(cursor, -1);
  }
  return n;
}

/** 解析课外原句中的挖空标记：She is [[curious]] about it. */
export function parseBlank(text: string): { before: string; answer: string; after: string } {
  const m = /^(.*?)\[\[(.+?)\]\](.*)$/s.exec(text);
  if (!m) throw new Error(`句子缺少 [[目标词]] 标记：${text}`);
  return { before: m[1], answer: m[2], after: m[3] };
}

/** 专项练习与消消乐。mode 写入练习记录，label 给管理页。 */
export const PRACTICE_LABEL: Record<string, string> = {
  en2cn: '看英选义',
  cn2en: '看义选英',
  link: '连连看',
  dictation: '纸笔听写',
  spell: '拼写',
  match: '消消乐',
};

/**
 * 消消乐每局固定对数。PRD 要求方块数不随对错增减；
 * 技术方案要求一组 14 词（28 张牌）在手机竖屏必要时分批。每局最多 6 对，最后一局可以更少。
 */
export const MATCH_PAIRS_PER_BOARD = 6;

export function matchBoards(wordCount: number, perBoard = MATCH_PAIRS_PER_BOARD): number[] {
  if (wordCount <= 0) return [];
  if (perBoard <= 0) throw new Error('每局对数必须大于 0');
  const boards: number[] = [];
  let left = wordCount;
  while (left > 0) {
    boards.push(Math.min(perBoard, left));
    left -= perBoard;
  }
  return boards;
}

/**
 * 连连看时限（秒）。PRD 要求限时，没有规定秒数：每对 8 秒，最少 30 秒。
 * 学生端用同一口径，改这里时要一起改 app/lib/practice_rules.dart。
 */
export const LINK_SECONDS_PER_PAIR = 8;
export const LINK_MIN_SECONDS = 30;

export function linkTimeLimitSeconds(pairs: number): number {
  if (pairs <= 0) return LINK_MIN_SECONDS;
  return Math.max(LINK_MIN_SECONDS, pairs * LINK_SECONDS_PER_PAIR);
}

const isLatinLetter = (ch: string | undefined) => !!ch && /[A-Za-z]/.test(ch);

/**
 * 在一句英文里定位教研标出的实际词形。
 * 只认整段相同的写法，不按原形去套变形（discover 对不上 discovered，practice 对不上 practices）。
 * start1 是从 1 开始的字符位置；词形只出现一次时可以不填。
 */
/** 音节音频按 | 分段，空段表示这一段没有切片。全空则当作没填。 */
export function splitSyllableAudio(raw: string | undefined | null): string[] | undefined {
  if (raw == null || !raw.trim()) return undefined;
  const parts = raw.split('|').map((s) => s.trim());
  if (parts.every((p) => p === '')) return undefined;
  return parts;
}

export function joinSyllableAudio(parts: string[] | undefined): string | undefined {
  if (!parts?.some((p) => p.trim())) return undefined;
  return parts.map((p) => p.trim()).join('|');
}

export function locateForm(en: string, form: string, start1?: number): { start: number; end: number } {
  if (!form) throw new Error('缺少词形');
  const okAt = (i: number) =>
    i >= 0 && i + form.length <= en.length && en.startsWith(form, i) && !isLatinLetter(en[i - 1]) && !isLatinLetter(en[i + form.length]);
  if (start1 != null) {
    if (!Number.isInteger(start1) || start1 < 1) throw new Error('起始位置须为正整数');
    const i = start1 - 1;
    if (!okAt(i)) throw new Error(`起始位置 ${start1} 处不是「${form}」`);
    return { start: i, end: i + form.length };
  }
  const hits: number[] = [];
  for (let i = 0; i <= en.length - form.length; i++) if (okAt(i)) hits.push(i);
  if (hits.length === 0) throw new Error(`词形「${form}」不在这一句里`);
  if (hits.length > 1) throw new Error(`词形「${form}」出现多次，请填起始位置`);
  return { start: hits[0], end: hits[0] + form.length };
}
