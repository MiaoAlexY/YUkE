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

/** 金句闯关。语音评测厂商未定，这里只决定文案和能否进入下一关，不发学币，也不解锁模块四。 */
export const QUOTE_SCORE_LOW = 60;
export const QUOTE_SCORE_HIGH = 85;
export const QUOTE_STAGES = ['shadow', 'cloze', 'recite'] as const;
export type QuoteStage = (typeof QUOTE_STAGES)[number];

export type QuoteOutcome =
  | 'retry'
  | 'choose'
  | 'text_wrong'
  | 'provisional_high'
  | 'provisional_skip'
  | 'text_ok'
  | 'degraded';

export interface QuoteDecision {
  advance: boolean;
  outcome: QuoteOutcome;
  /** 厂商未选定。记下来的结果都标暂定，不是最终通关规则。 */
  provisional: true;
  /** 不发学币，也不在这里规定数量。 */
  coins: null;
  /** 不据此解锁模块四。降级完成是否算通过仍待确认。 */
  unlocksModule4: false;
  /** 没有正式语音评测。 */
  official: false;
  message: string;
}

export type QuotePiece = { kind: 'text'; text: string } | { kind: 'blank'; index: number };

/** 解析金句里的 [[实际词形]]。可有多处挖空。 */
export function parseQuoteText(text: string): { forms: string[]; pieces: QuotePiece[] } {
  const pieces: QuotePiece[] = [];
  const forms: string[] = [];
  const re = /\[\[(.+?)\]\]/g;
  let last = 0;
  let m: RegExpExecArray | null;
  while ((m = re.exec(text))) {
    const form = m[1].trim();
    if (!form || /[[\]]/.test(form)) throw new Error('挖空内容无效');
    if (m.index > last) pieces.push({ kind: 'text', text: text.slice(last, m.index) });
    pieces.push({ kind: 'blank', index: forms.length });
    forms.push(form);
    last = m.index + m[0].length;
  }
  if (forms.length === 0) throw new Error('金句缺少 [[目标词]]');
  if (last < text.length) pieces.push({ kind: 'text', text: text.slice(last) });
  return { forms, pieces };
}

export function quotePlain(text: string): string {
  const { forms, pieces } = parseQuoteText(text);
  return pieces.map((p) => (p.kind === 'text' ? p.text : forms[p.index])).join('');
}

export function quoteBlanksMatch(forms: readonly string[], inputs: readonly string[]): boolean {
  return inputs.length === forms.length && forms.every((form, i) => answerMatches(inputs[i] ?? '', form));
}

/** 课本短句练习。与金句闯关分开：听写、中译英、挖空。不接语音评测，也不改金句的 60–85 分口径。 */
export const SHORT_SENTENCE_MODES = ['dictation', 'translate', 'cloze'] as const;
export type ShortSentenceMode = (typeof SHORT_SENTENCE_MODES)[number];

export function parseShortSentence(text: string): { forms: string[]; pieces: QuotePiece[] } {
  try {
    return parseQuoteText(text);
  } catch (e) {
    const msg = e instanceof Error ? e.message : '短句无法解析';
    if (msg.includes('缺少')) throw new Error('短句缺少 [[ ]] 挖空标记');
    throw e instanceof Error ? e : new Error(msg);
  }
}

export function shortSentencePlain(text: string): string {
  const { forms, pieces } = parseShortSentence(text);
  return pieces.map((p) => (p.kind === 'text' ? p.text : forms[p.index])).join('');
}

/** 听写和中译英比对整句；挖空比对各空。沿用大小写、空白和弯引号的模糊匹配。 */
export function checkShortSentence(input: {
  mode: ShortSentenceMode;
  text: string;
  answerText?: string | null;
  blanks?: readonly string[] | null;
}): { correct: boolean; expected: string; expectedBlanks: string[] } {
  const { forms } = parseShortSentence(input.text);
  const expected = shortSentencePlain(input.text);
  if (input.mode === 'cloze') {
    return { correct: quoteBlanksMatch(forms, input.blanks ?? []), expected, expectedBlanks: forms };
  }
  return { correct: answerMatches(input.answerText ?? '', expected), expected, expectedBlanks: forms };
}

/**
 * 把挖空对上本单元的词。
 * listed 给出时按顺序认词条编号或原形，变形必须写在这里，不按原形自动去配。
 * 省略 listed 时，每一处挖空必须与某个单词原形完全一致（忽略大小写）。
 */
export function resolveQuoteWordKeys(
  text: string,
  catalog: { key: string; headword: string }[],
  listed?: readonly string[],
): string[] {
  const { forms } = parseQuoteText(text);
  const byKey = new Map(catalog.map((w) => [w.key, w.key]));
  const byHead = new Map(catalog.map((w) => [w.headword.toLowerCase(), w.key]));
  const pick = (token: string) => byKey.get(token) ?? byHead.get(token.toLowerCase());
  if (listed && listed.length > 0) {
    if (listed.length !== forms.length) throw new Error(`目标词有 ${listed.length} 个，挖空有 ${forms.length} 处`);
    return listed.map((token) => {
      const key = pick(token);
      if (!key) throw new Error(`目标词 ${token} 不在本单元`);
      return key;
    });
  }
  return forms.map((form) => {
    const key = byHead.get(form.toLowerCase());
    if (!key) throw new Error(`挖空「${form}」不是本单元单词原形。变形请在目标词里写明，不要按原形自动匹配`);
    return key;
  });
}

function quoteDecision(advance: boolean, outcome: QuoteOutcome, message: string): QuoteDecision {
  return { advance, outcome, provisional: true, coins: null, unlocksModule4: false, official: false, message };
}

/**
 * 三关能否前进。文案由接口下发，学生端照样显示。
 * 60 分以下必须再试。60–85 分只给出「再试一次 / 先过」，先过记为暂定。
 * 高于 85 分用「通关成功」，但是暂代分。文本填空对了可以前进。
 * 麦克风不可用或环境嘈杂时只认文本，记为降级完成（暂定）。
 */
export function judgeQuote(input: {
  stage: QuoteStage;
  degraded: boolean;
  localScore: number | null;
  /** null 表示这次没有提交文本。 */
  textCorrect: boolean | null;
  midChoice?: 'retry' | 'skip' | null;
}): QuoteDecision {
  if (input.degraded) {
    if (input.textCorrect === true) {
      return quoteDecision(true, 'degraded', '已用文本填空完成，记为「降级完成」（暂定）。是否计为通过、是否解锁模块四，还待确认。');
    }
    if (input.textCorrect === false) return quoteDecision(false, 'text_wrong', '还没对上，再试一次。');
    return quoteDecision(false, 'retry', '麦克风不可用或环境嘈杂时，请改用文本填空。录音不会上传。');
  }
  const textStage = input.stage === 'cloze' || input.stage === 'recite';
  if (textStage && input.textCorrect === true) {
    return quoteDecision(
      true,
      'text_ok',
      input.stage === 'recite' ? '原句打对了。这是打字比对，不是正式语音评测分。' : '填对了。这是打字比对，不是正式语音评测分。',
    );
  }
  if (textStage && input.textCorrect === false) return quoteDecision(false, 'text_wrong', '还没对上，再试一次。');
  if (input.localScore == null) {
    return quoteDecision(false, 'retry', '这次没有可参考的音量。可以再录一次，或在环境嘈杂时改用文本填空。');
  }
  if (input.localScore < QUOTE_SCORE_LOW) return quoteDecision(false, 'retry', '再试一次');
  if (input.localScore >= QUOTE_SCORE_HIGH) {
    return quoteDecision(true, 'provisional_high', '通关成功。这是本机音量暂代分，不是正式语音评测，本次不发学币。');
  }
  if (input.midChoice === 'skip') {
    return quoteDecision(true, 'provisional_skip', '已选择先过（暂定）。60–85 分是否算通关、是否发学币，还待确认。');
  }
  if (input.midChoice === 'retry') return quoteDecision(false, 'retry', '再试一次');
  return quoteDecision(false, 'choose', '可以再试一次，或先过。60–85 分是否算通关、是否发学币，还待确认。');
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
