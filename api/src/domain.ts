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
