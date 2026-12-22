// 内容导入：标准 JSON 格式 → 数据库。按 key 增量更新，学生进度不丢。
// 教研的 Excel / 词卡转写成此格式后导入，格式说明见 data/README.md。

import { tx, type DB } from './db.ts';
import { joinSyllableAudio, locateForm, parseBlank, parseShortSentence, resolveQuoteWordKeys, splitSyllableAudio } from './domain.ts';

export interface SentenceInput {
  key: string;
  text: string;
  translation?: string;
  explanation?: string;
  explanationStatus?: 'none' | 'draft' | 'approved';
}

export interface QuestionInput {
  key: string;
  type: 'choice' | 'spelling';
  stem: string;
  options?: string[];
  answer: string;
  analysis?: string;
}

export interface PassageMarkInput {
  /** 第几句，从 1 开始，按课文句子的顺序 */
  line: number;
  wordKey: string;
  /** 这一句里实际写出的词形，不是单词原形 */
  form: string;
  /** 从 1 开始的字符位置。词形只出现一次时可以不填 */
  start?: number;
}

export interface PassageInput {
  key: string;
  title: string;
  /** 须写明是否原创示例。未获教材授权前不要放入课文原文 */
  note?: string;
  lines: { en: string; cn: string }[];
  /** 省略表示这次导入不改标注；空数组表示清空 */
  marks?: PassageMarkInput[];
}

export interface QuoteInput {
  key: string;
  /** 用 [[实际词形]] 标出要抠掉的词，可以有多处 */
  text: string;
  translation: string;
  /** 须写明原创或非教材原文。未获教材授权前不要放入课文原句 */
  note?: string;
  /** 与挖空一一对应的词条编号或原形。变形必须写明，省略时每个挖空须等于本单元某个原形 */
  words?: string[];
}

export interface ShortSentenceInput {
  key: string;
  /** 用 [[ ]] 标出挖空。听写和中译英用去掉标记后的整句 */
  text: string;
  translation: string;
  /** 须写明原创或非教材原文。未获教材授权前不要放入课文原句 */
  note?: string;
}

export interface WordInput {
  key: string;
  headword: string;
  phonetic?: string;
  pos?: string;
  meaning: string;
  syllables?: string;
  /** 与音节等长，用 | 拆开后的每一段。空字符串表示这一段没有切片 */
  syllableAudio?: string[];
  exampleEn?: string;
  exampleCn?: string;
  image?: string;
  sentences?: SentenceInput[];
  questions?: QuestionInput[];
}

export interface ContentFile {
  textbook: { code: string; name: string };
  units: { seq: number; title: string; words: WordInput[]; passages?: PassageInput[]; quotes?: QuoteInput[]; shortSentences?: ShortSentenceInput[] }[];
}

/** 校验内容文件，返回全部问题（空数组 = 通过），相当于导入校验报告 */
export function validateContent(c: ContentFile): string[] {
  const errors: string[] = [];
  const keys = new Set<string>();
  const seen = (k: string, where: string) => {
    if (!k) errors.push(`${where}：缺少 key`);
    else if (keys.has(k)) errors.push(`${where}：key 重复 ${k}`);
    else keys.add(k);
  };
  if (!c?.textbook?.code || !c.textbook.name) errors.push('textbook 缺少 code 或 name');
  if (!Array.isArray(c?.units) || c.units.length === 0) errors.push('units 为空');
  for (const u of c?.units ?? []) {
    const uw = `Unit ${u.seq}`;
    if (!Number.isInteger(u.seq)) errors.push(`${uw}：seq 必须是整数`);
    if (!Array.isArray(u.words) || u.words.length === 0) errors.push(`${uw}：words 为空`);
    for (const w of u.words ?? []) {
      const ww = `${uw} / ${w.headword ?? w.key}`;
      seen(w.key, ww);
      if (!w.headword) errors.push(`${ww}：缺少 headword`);
      if (!w.meaning) errors.push(`${ww}：缺少 meaning`);
      // 只比字母：high-tech 的音节写作 high-tech，the Olympics 写作 the-O-lym-pics
      const letters = (s: string) => s.replace(/[^a-z]/gi, '').toLowerCase();
      if (w.syllables && letters(w.syllables) !== letters(w.headword ?? '')) {
        errors.push(`${ww}：音节 ${w.syllables} 去掉连字符后与单词不一致`);
      }
      if (w.syllableAudio?.some((p) => p.trim())) {
        const parts = (w.syllables ?? '').split('-').filter(Boolean);
        if (!parts.length) errors.push(`${ww}：填写音节音频前要先填音节`);
        else if (w.syllableAudio.length !== parts.length) {
          errors.push(`${ww}：音节音频有 ${w.syllableAudio.length} 段，音节有 ${parts.length} 段，请用 | 对齐`);
        }
        for (const url of w.syllableAudio) {
          if (url.trim() && !/^https?:\/\//i.test(url.trim())) {
            errors.push(`${ww}：音节音频须是 http(s) 网址或留空`);
          }
        }
      }
      for (const s of w.sentences ?? []) {
        seen(s.key, `${ww} 原句`);
        try {
          parseBlank(s.text);
        } catch {
          errors.push(`${ww} 原句 ${s.key}：缺少 [[目标词]] 挖空标记`);
        }
      }
      for (const q of w.questions ?? []) {
        seen(q.key, `${ww} 真题`);
        if (q.type !== 'choice' && q.type !== 'spelling') errors.push(`${ww} 真题 ${q.key}：type 只能是 choice 或 spelling`);
        if (q.type === 'choice' && (!q.options || q.options.length < 2 || !q.options.includes(q.answer))) {
          errors.push(`${ww} 真题 ${q.key}：选择题须有 options 且包含 answer`);
        }
      }
    }
    for (const p of u.passages ?? []) {
      const pw = `${uw} 课文 ${p.title || p.key || ''}`.trim();
      seen(p.key, pw);
      if (!p.title) errors.push(`${pw}：缺少标题`);
      // 未授权前的导入检查，避免课文原文直接入库。不是最终的内容政策。
      if (!p.note || !/原创|非教材原文/.test(p.note)) {
        errors.push(`${pw}：说明须包含「原创」或「非教材原文」`);
      }
      if (!p.lines?.length) errors.push(`${pw}：至少要有一句`);
      for (const [i, line] of (p.lines ?? []).entries()) {
        if (!line?.en?.trim() || !line?.cn?.trim()) errors.push(`${pw} 第 ${i + 1} 句：英文和中文都要填`);
      }
      const wordByKey = new Map((u.words ?? []).map((w) => [w.key, w]));
      const occupied: { line: number; start: number; end: number }[] = [];
      for (const [i, m] of (p.marks ?? []).entries()) {
        const mw = `${pw} 标注 ${i + 1}`;
        const line = p.lines?.[m.line - 1];
        if (!line?.en) {
          errors.push(`${mw}：第 ${m.line} 句不存在`);
          continue;
        }
        if (!wordByKey.has(m.wordKey)) {
          errors.push(`${mw}：单词 ${m.wordKey} 不在本单元`);
          continue;
        }
        try {
          const loc = locateForm(line.en, m.form, m.start);
          if (occupied.some((o) => o.line === m.line && loc.start < o.end && o.start < loc.end)) {
            errors.push(`${mw}：和同一句里的另一处标注重叠`);
          } else {
            occupied.push({ line: m.line, start: loc.start, end: loc.end });
          }
        } catch (e) {
          errors.push(`${mw}：${e instanceof Error ? e.message : '词形无法定位'}`);
        }
      }
    }
    const quotes = u.quotes ?? [];
    if (quotes.length > 0 && (quotes.length < 3 || quotes.length > 5)) {
      errors.push(`${uw}：金句须为 3–5 句，当前是 ${quotes.length} 句`);
    }
    const catalog = (u.words ?? []).map((w) => ({ key: w.key, headword: w.headword }));
    for (const q of quotes) {
      const qw = `${uw} 金句 ${q.key || ''}`.trim();
      seen(q.key, qw);
      if (!q.translation?.trim()) errors.push(`${qw}：缺少中文翻译`);
      if (!q.note || !/原创|非教材原文/.test(q.note)) {
        errors.push(`${qw}：说明须包含「原创」或「非教材原文」`);
      }
      try {
        resolveQuoteWordKeys(q.text, catalog, q.words);
      } catch (e) {
        errors.push(`${qw}：${e instanceof Error ? e.message : '金句无法解析'}`);
      }
    }
    for (const line of u.shortSentences ?? []) {
      const lw = `${uw} 课本短句 ${line.key || ''}`.trim();
      seen(line.key, lw);
      if (!line.text?.trim()) errors.push(`${lw}：缺少英文`);
      if (!line.translation?.trim()) errors.push(`${lw}：缺少中文翻译`);
      if (!line.note || !/原创|非教材原文/.test(line.note)) {
        errors.push(`${lw}：说明须包含「原创」或「非教材原文」`);
      }
      try {
        parseShortSentence(line.text ?? '');
      } catch (e) {
        errors.push(`${lw}：${e instanceof Error ? e.message : '短句无法解析'}`);
      }
    }
  }
  return errors;
}

export interface ImportStats {
  units: number;
  words: number;
  sentences: number;
  questions: number;
  passages: number;
  quotes: number;
  shortSentences: number;
}

export interface KindDiff {
  /** 本次会从在用改为下架的行数 */
  retire: number;
  /** 库里还没有这个 key，会新增 */
  add: number;
  /** 已下架的 key 重新出现，会恢复为在用。不计入新增 */
  restore: number;
}

export interface ImportPlan {
  words: KindDiff;
  sentences: KindDiff;
  questions: KindDiff;
  passages: KindDiff;
  quotes: KindDiff;
  shortSentences: KindDiff;
  /** 有下架或新增时，管理页和命令行须显式确认后才写入 */
  needsConfirm: boolean;
  message: string;
}

interface ContentKeys {
  words: Set<string>;
  sentences: Set<string>;
  questions: Set<string>;
  passages: Set<string>;
  quotes: Set<string>;
  shortSentences: Set<string>;
}

function contentKeys(c: ContentFile): ContentKeys {
  const words = new Set<string>();
  const sentences = new Set<string>();
  const questions = new Set<string>();
  const passages = new Set<string>();
  const quotes = new Set<string>();
  const shortSentences = new Set<string>();
  for (const u of c.units ?? []) {
    for (const w of u.words ?? []) {
      if (w.key) words.add(w.key);
      for (const s of w.sentences ?? []) if (s.key) sentences.add(s.key);
      for (const q of w.questions ?? []) if (q.key) questions.add(q.key);
    }
    for (const p of u.passages ?? []) if (p.key) passages.add(p.key);
    for (const q of u.quotes ?? []) if (q.key) quotes.add(q.key);
    for (const line of u.shortSentences ?? []) if (line.key) shortSentences.add(line.key);
  }
  return { words, sentences, questions, passages, quotes, shortSentences };
}

function diffKind(all: Map<string, number>, activeHere: Set<string>, incoming: Set<string>): KindDiff {
  let add = 0;
  let restore = 0;
  let retire = 0;
  for (const key of incoming) {
    if (!all.has(key)) add++;
    else if (all.get(key) === 1) restore++;
  }
  for (const key of activeHere) if (!incoming.has(key)) retire++;
  return { retire, add, restore };
}

function importMessage(d: { words: KindDiff; sentences: KindDiff; questions: KindDiff; passages: KindDiff; quotes: KindDiff; shortSentences: KindDiff }): string {
  const bits = [
    `下架 ${d.words.retire} 个旧词、新增 ${d.words.add} 个新词`,
    `下架 ${d.sentences.retire} 条旧原句、新增 ${d.sentences.add} 条新原句`,
    `下架 ${d.questions.retire} 道旧真题、新增 ${d.questions.add} 道新真题`,
    `下架 ${d.passages.retire} 篇旧课文、新增 ${d.passages.add} 篇新课文`,
    `下架 ${d.quotes.retire} 条旧金句、新增 ${d.quotes.add} 条新金句`,
    `下架 ${d.shortSentences.retire} 条旧课本短句、新增 ${d.shortSentences.add} 条新课本短句`,
  ];
  const back = [
    d.words.restore ? `${d.words.restore} 个词` : '',
    d.sentences.restore ? `${d.sentences.restore} 条原句` : '',
    d.questions.restore ? `${d.questions.restore} 道真题` : '',
    d.passages.restore ? `${d.passages.restore} 篇课文` : '',
    d.quotes.restore ? `${d.quotes.restore} 条金句` : '',
    d.shortSentences.restore ? `${d.shortSentences.restore} 条课本短句` : '',
  ].filter(Boolean);
  const restore = back.length ? `，并重新上架 ${back.join('、')}` : '';
  return `本次导入将${bits.join('，')}${restore}，请确认是否继续`;
}

/** 对照库里已有的 key，算出下架 / 新增。不写库。校验通过后再调用。 */
export function planImport(db: DB, c: ContentFile): ImportPlan {
  const keys = contentKeys(c);
  const tb = db.prepare('SELECT id FROM textbook WHERE code = ?').get(c.textbook.code) as { id: number } | undefined;
  const allOf = (table: string) => new Map(
    (db.prepare(`SELECT key, archived FROM ${table}`).all() as { key: string; archived: number }[])
      .map((r) => [r.key, r.archived]),
  );
  const activeOf = (sql: string) => new Set(
    tb ? (db.prepare(sql).all(tb.id) as { key: string }[]).map((r) => r.key) : [],
  );
  const words = diffKind(allOf('word'), activeOf(
    `SELECT w.key AS key FROM word w JOIN unit u ON u.id = w.unit_id WHERE u.textbook_id = ? AND w.archived = 0`,
  ), keys.words);
  const sentences = diffKind(allOf('sentence'), activeOf(
    `SELECT s.key AS key FROM sentence s JOIN word w ON w.id = s.word_id JOIN unit u ON u.id = w.unit_id
     WHERE u.textbook_id = ? AND s.archived = 0`,
  ), keys.sentences);
  const questions = diffKind(allOf('question'), activeOf(
    `SELECT q.key AS key FROM question q JOIN word w ON w.id = q.word_id JOIN unit u ON u.id = w.unit_id
     WHERE u.textbook_id = ? AND q.archived = 0`,
  ), keys.questions);
  const passages = diffKind(allOf('passage'), activeOf(
    `SELECT p.key AS key FROM passage p JOIN unit u ON u.id = p.unit_id WHERE u.textbook_id = ? AND p.archived = 0`,
  ), keys.passages);
  const quotes = diffKind(allOf('quote'), activeOf(
    `SELECT q.key AS key FROM quote q JOIN unit u ON u.id = q.unit_id WHERE u.textbook_id = ? AND q.archived = 0`,
  ), keys.quotes);
  const shortSentences = diffKind(allOf('short_sentence'), activeOf(
    `SELECT s.key AS key FROM short_sentence s JOIN unit u ON u.id = s.unit_id WHERE u.textbook_id = ? AND s.archived = 0`,
  ), keys.shortSentences);
  const needsConfirm = [words, sentences, questions, passages, quotes, shortSentences].some((d) => d.retire > 0 || d.add > 0);
  const message = importMessage({ words, sentences, questions, passages, quotes, shortSentences });
  return { words, sentences, questions, passages, quotes, shortSentences, needsConfirm, message };
}

export function importContent(db: DB, c: ContentFile): ImportStats {
  const errors = validateContent(c);
  if (errors.length) throw new Error(`内容校验未通过：\n- ${errors.join('\n- ')}`);

  return tx(db, () => {
    db.prepare(
      `INSERT INTO textbook (code, name) VALUES (?, ?)
       ON CONFLICT(code) DO UPDATE SET name = excluded.name, content_version = content_version + 1`,
    ).run(c.textbook.code, c.textbook.name);
    const tb = db.prepare('SELECT id FROM textbook WHERE code = ?').get(c.textbook.code) as { id: number };

    const upUnit = db.prepare(
      `INSERT INTO unit (textbook_id, seq, title) VALUES (?, ?, ?)
       ON CONFLICT(textbook_id, seq) DO UPDATE SET title = excluded.title RETURNING id`,
    );
    const upWord = db.prepare(
      `INSERT INTO word (key, unit_id, seq, headword, phonetic, pos, meaning, syllables, example_en, example_cn, image_url, syllable_audio, archived)
       VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, 0)
       ON CONFLICT(key) DO UPDATE SET unit_id = excluded.unit_id, seq = excluded.seq, headword = excluded.headword,
         phonetic = excluded.phonetic, pos = excluded.pos, meaning = excluded.meaning, syllables = excluded.syllables,
         example_en = excluded.example_en, example_cn = excluded.example_cn, image_url = excluded.image_url,
         syllable_audio = excluded.syllable_audio, archived = 0
       RETURNING id`,
    );
    // 已审核的讲解不被导入覆盖，除非新文件也给出了讲解；原句文本改了而没给讲解时清空旧讲解，避免讲解对不上句子
    const upSentence = db.prepare(
      `INSERT INTO sentence (key, word_id, text, translation, explanation, explanation_status, archived)
       VALUES (?, ?, ?, ?, ?, ?, 0)
       ON CONFLICT(key) DO UPDATE SET word_id = excluded.word_id, text = excluded.text, translation = excluded.translation,
         explanation = CASE WHEN excluded.explanation IS NOT NULL THEN excluded.explanation
                            WHEN sentence.text = excluded.text THEN sentence.explanation ELSE NULL END,
         explanation_status = CASE WHEN excluded.explanation IS NOT NULL THEN excluded.explanation_status
                                   WHEN sentence.text = excluded.text THEN sentence.explanation_status ELSE 'none' END,
         archived = 0`,
    );
    const upQuestion = db.prepare(
      `INSERT INTO question (key, word_id, type, stem, options, answer, analysis, archived) VALUES (?, ?, ?, ?, ?, ?, ?, 0)
       ON CONFLICT(key) DO UPDATE SET word_id = excluded.word_id, type = excluded.type, stem = excluded.stem,
         options = excluded.options, answer = excluded.answer, analysis = excluded.analysis, archived = 0`,
    );

    const upPassage = db.prepare(
      `INSERT INTO passage (key, unit_id, seq, title, note, archived) VALUES (?, ?, ?, ?, ?, 0)
       ON CONFLICT(key) DO UPDATE SET unit_id = excluded.unit_id, seq = excluded.seq, title = excluded.title,
         note = excluded.note, archived = 0
       RETURNING id`,
    );
    const clearLines = db.prepare('DELETE FROM passage_line WHERE passage_id = ?');
    const upLine = db.prepare('INSERT INTO passage_line (passage_id, seq, en, cn) VALUES (?, ?, ?, ?)');
    const clearMarks = db.prepare('DELETE FROM passage_mark WHERE passage_id = ?');
    const upMark = db.prepare(
      'INSERT INTO passage_mark (passage_id, line_seq, word_id, form, start_at) VALUES (?, ?, ?, ?, ?)',
    );
    const wordIdOf = db.prepare('SELECT id FROM word WHERE key = ? AND unit_id = ?');
    const upQuote = db.prepare(
      `INSERT INTO quote (key, unit_id, seq, text, translation, note, words, archived) VALUES (?, ?, ?, ?, ?, ?, ?, 0)
       ON CONFLICT(key) DO UPDATE SET unit_id = excluded.unit_id, seq = excluded.seq, text = excluded.text,
         translation = excluded.translation, note = excluded.note, words = excluded.words, archived = 0`,
    );
    const upShort = db.prepare(
      `INSERT INTO short_sentence (key, unit_id, seq, text, translation, note, archived) VALUES (?, ?, ?, ?, ?, ?, 0)
       ON CONFLICT(key) DO UPDATE SET unit_id = excluded.unit_id, seq = excluded.seq, text = excluded.text,
         translation = excluded.translation, note = excluded.note, archived = 0`,
    );
    const stats: ImportStats = { units: 0, words: 0, sentences: 0, questions: 0, passages: 0, quotes: 0, shortSentences: 0 };
    const keys = contentKeys(c);
    db.exec('CREATE TEMP TABLE IF NOT EXISTS import_keys (kind TEXT, key TEXT, PRIMARY KEY (kind, key))');
    db.exec('DELETE FROM import_keys');
    const remember = db.prepare('INSERT INTO import_keys (kind, key) VALUES (?, ?)');
    for (const [kind, set] of Object.entries(keys) as [string, Set<string>][]) {
      for (const key of set) remember.run(kind, key);
    }
    for (const u of c.units) {
      const unit = upUnit.get(tb.id, u.seq, u.title) as { id: number };
      stats.units++;
      u.words.forEach((w, i) => {
        const word = upWord.get(
          w.key, unit.id, i + 1, w.headword, w.phonetic ?? null, w.pos ?? null, w.meaning,
          w.syllables ?? null, w.exampleEn ?? null, w.exampleCn ?? null, w.image ?? null,
          w.syllableAudio?.some((p) => p.trim()) ? JSON.stringify(w.syllableAudio.map((p) => p.trim())) : null,
        ) as { id: number };
        stats.words++;
        for (const s of w.sentences ?? []) {
          const status = s.explanation ? (s.explanationStatus ?? 'draft') : 'none';
          upSentence.run(s.key, word.id, s.text, s.translation ?? null, s.explanation ?? null, status);
          stats.sentences++;
        }
        for (const q of w.questions ?? []) {
          upQuestion.run(q.key, word.id, q.type, q.stem, q.options ? JSON.stringify(q.options) : null, q.answer, q.analysis ?? null);
          stats.questions++;
        }
      });
      (u.passages ?? []).forEach((p, i) => {
        const passage = upPassage.get(p.key, unit.id, i + 1, p.title, p.note ?? null) as { id: number };
        clearLines.run(passage.id);
        p.lines.forEach((line, n) => upLine.run(passage.id, n + 1, line.en, line.cn));
        if (p.marks) {
          clearMarks.run(passage.id);
          for (const m of p.marks) {
            const loc = locateForm(p.lines[m.line - 1].en, m.form, m.start);
            const word = wordIdOf.get(m.wordKey, unit.id) as { id: number };
            upMark.run(passage.id, m.line, word.id, m.form, loc.start);
          }
        }
        stats.passages++;
      });
      const catalog = u.words.map((w) => ({ key: w.key, headword: w.headword }));
      (u.quotes ?? []).forEach((q, i) => {
        const wordKeys = resolveQuoteWordKeys(q.text, catalog, q.words);
        upQuote.run(q.key, unit.id, i + 1, q.text, q.translation, q.note ?? null, JSON.stringify(wordKeys));
        stats.quotes++;
      });
      (u.shortSentences ?? []).forEach((line, i) => {
        upShort.run(line.key, unit.id, i + 1, line.text, line.translation, line.note ?? null);
        stats.shortSentences++;
      });
    }
    // 文件里没有的 key 只下架，不删除，学生进度和外键都留着
    const archive = (table: string, kind: string, scope: string) => {
      db.prepare(
        `UPDATE ${table} SET archived = 1 WHERE archived = 0 AND ${scope}
         AND key NOT IN (SELECT key FROM import_keys WHERE kind = ?)`,
      ).run(tb.id, kind);
    };
    archive('word', 'words', 'unit_id IN (SELECT id FROM unit WHERE textbook_id = ?)');
    archive('sentence', 'sentences',
      'word_id IN (SELECT w.id FROM word w JOIN unit u ON u.id = w.unit_id WHERE u.textbook_id = ?)');
    archive('question', 'questions',
      'word_id IN (SELECT w.id FROM word w JOIN unit u ON u.id = w.unit_id WHERE u.textbook_id = ?)');
    archive('passage', 'passages', 'unit_id IN (SELECT id FROM unit WHERE textbook_id = ?)');
    archive('quote', 'quotes', 'unit_id IN (SELECT id FROM unit WHERE textbook_id = ?)');
    archive('short_sentence', 'shortSentences', 'unit_id IN (SELECT id FROM unit WHERE textbook_id = ?)');
    return stats;
  });
}

/** 从数据库导出一本教材的全部内容（与导入格式一致，可编辑后重新导入） */
export function exportContent(db: DB, code: string): ContentFile | null {
  const tb = db.prepare('SELECT id, code, name FROM textbook WHERE code = ?').get(code) as
    { id: number; code: string; name: string } | undefined;
  if (!tb) return null;
  const opt = <T>(v: T | null): T | undefined => (v == null ? undefined : v);
  const units = db.prepare('SELECT id, seq, title FROM unit WHERE textbook_id = ? ORDER BY seq').all(tb.id) as
    { id: number; seq: number; title: string }[];
  const wordsOf = db.prepare('SELECT * FROM word WHERE unit_id = ? AND archived = 0 ORDER BY seq');
  const sentencesOf = db.prepare('SELECT * FROM sentence WHERE word_id = ? AND archived = 0 ORDER BY id');
  const questionsOf = db.prepare('SELECT * FROM question WHERE word_id = ? AND archived = 0 ORDER BY id');
  const quotesOf = db.prepare('SELECT * FROM quote WHERE unit_id = ? AND archived = 0 ORDER BY seq, id');
  const shortsOf = db.prepare('SELECT * FROM short_sentence WHERE unit_id = ? AND archived = 0 ORDER BY seq, id');
  const passagesOf = db.prepare('SELECT * FROM passage WHERE unit_id = ? AND archived = 0 ORDER BY seq, id');
  const linesOf = db.prepare('SELECT seq, en, cn FROM passage_line WHERE passage_id = ? ORDER BY seq, id');
  const marksOf = db.prepare(
    `SELECT pm.line_seq, pm.form, pm.start_at, w.key AS word_key
     FROM passage_mark pm JOIN word w ON w.id = pm.word_id
     WHERE pm.passage_id = ? AND w.archived = 0 ORDER BY pm.line_seq, pm.start_at`,
  );
  return {
    textbook: { code: tb.code, name: tb.name },
    units: units.map((u) => {
      const passages = (passagesOf.all(u.id) as Record<string, string | number | null>[]).map((p) => {
        const lines = linesOf.all(p.id) as { seq: number; en: string; cn: string }[];
        const marks = (marksOf.all(p.id) as { line_seq: number; form: string; start_at: number; word_key: string }[])
          .map((m) => {
            const en = lines.find((l) => l.seq === m.line_seq)?.en ?? '';
            let unique = false;
            try {
              unique = locateForm(en, m.form).start === m.start_at;
            } catch {
              unique = false;
            }
            return {
              line: m.line_seq, wordKey: m.word_key, form: m.form,
              ...(unique ? {} : { start: m.start_at + 1 }),
            };
          });
        return {
          key: String(p.key), title: String(p.title), note: opt(p.note as string | null),
          lines: lines.map((l) => ({ en: l.en, cn: l.cn })),
          ...(marks.length ? { marks } : {}),
        };
      });
      const quotes = (quotesOf.all(u.id) as Record<string, string | number | null>[]).map((q) => ({
        key: String(q.key),
        text: String(q.text),
        translation: String(q.translation),
        note: opt(q.note as string | null),
        words: q.words ? (JSON.parse(String(q.words)) as string[]) : undefined,
      }));
      const shortSentences = (shortsOf.all(u.id) as Record<string, string | number | null>[]).map((line) => ({
        key: String(line.key),
        text: String(line.text),
        translation: String(line.translation),
        note: opt(line.note as string | null),
      }));
      return {
      seq: u.seq,
      title: u.title,
      ...(passages.length ? { passages } : {}),
      ...(quotes.length ? { quotes } : {}),
      ...(shortSentences.length ? { shortSentences } : {}),
      words: (wordsOf.all(u.id) as Record<string, string | number | null>[]).map((w) => ({
        key: String(w.key), headword: String(w.headword), phonetic: opt(w.phonetic as string | null),
        pos: opt(w.pos as string | null), meaning: String(w.meaning), syllables: opt(w.syllables as string | null),
        exampleEn: opt(w.example_en as string | null), exampleCn: opt(w.example_cn as string | null),
        image: opt(w.image_url as string | null),
        syllableAudio: splitSyllableAudio(joinSyllableAudio(
          w.syllable_audio ? (JSON.parse(String(w.syllable_audio)) as string[]) : undefined,
        )),
        sentences: (sentencesOf.all(w.id) as Record<string, string | null>[]).map((s) => ({
          key: String(s.key), text: String(s.text), translation: opt(s.translation),
          explanation: opt(s.explanation),
          explanationStatus: s.explanation ? (s.explanation_status as 'draft' | 'approved') : undefined,
        })),
        questions: (questionsOf.all(w.id) as Record<string, string | null>[]).map((q) => ({
          key: String(q.key), type: q.type as 'choice' | 'spelling', stem: String(q.stem),
          options: q.options ? (JSON.parse(q.options) as string[]) : undefined, answer: String(q.answer),
          analysis: opt(q.analysis),
        })),
      })),
      };
    }).filter((u) => u.words.length > 0),
  };
}
