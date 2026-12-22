// Excel ↔ 内容格式。教研用 Excel 编辑词书，导入前转成 ContentFile 再走统一校验。
//
// 工作表：
//   教材：     代码 | 名称（第 2 行）
//   单词：     单元序号 | 单元名称 | 词条编号 | 单词 | 音标 | 词性 | 释义 | 音节 | 例句 | 例句翻译 | 图片
//   课外原句： 单元序号 | 单词 | 原句编号 | 原句 | 翻译 | AI讲解 | 审核状态
//   真题：     单元序号 | 单词 | 题目编号 | 题型 | 题干 | 选项A | 选项B | 选项C | 选项D | 答案 | 解析
//   课文、课文标注、金句、课本短句：可选。没有这些表的旧 Excel 仍可导入
// 编号列可留空，留空时按顺序自动生成；已有学生使用后，建议保留编号不要改，否则进度和错题可能对不上。

import ExcelJS from 'exceljs';
import type { ContentFile, PassageInput, QuestionInput, QuoteInput, SentenceInput, ShortSentenceInput, WordInput } from './content.ts';
import { joinSyllableAudio, locateForm, splitSyllableAudio } from './domain.ts';

const SHEETS = {
  textbook: { name: '教材', columns: ['代码', '名称'] },
  words: { name: '单词', columns: ['单元序号', '单元名称', '词条编号', '单词', '音标', '词性', '释义', '音节', '音节音频', '例句', '例句翻译', '图片'] },
  sentences: { name: '课外原句', columns: ['单元序号', '单词', '原句编号', '原句', '翻译', 'AI讲解', '审核状态'] },
  questions: { name: '真题', columns: ['单元序号', '单词', '题目编号', '题型', '题干', '选项A', '选项B', '选项C', '选项D', '答案', '解析'] },
  passages: { name: '课文', columns: ['单元序号', '课文编号', '课文标题', '说明', '句序', '英文', '中文'] },
  marks: { name: '课文标注', columns: ['单元序号', '课文编号', '句序', '单词', '词形', '起始位置'] },
  quotes: { name: '金句', columns: ['单元序号', '金句编号', '金句', '翻译', '说明', '目标词'] },
  shorts: { name: '课本短句', columns: ['单元序号', '短句编号', '英文', '中文', '说明'] },
} as const;

const NOTES: Record<string, string> = {
  '词条编号': '可留空自动生成；学生开始使用后不要再改',
  '音节': '用连字符分隔，例：com-pu-ter；去掉连字符须与单词一致',
  '音节音频': '与音节一一对应，用 | 分开。空段表示这一段用系统朗读。须为原创或已授权的 http(s) 地址，不要放教材原音',
  '原句': '用 [[ ]] 标出目标词在句中的实际词形，即挖空处，例：We [[used]] it.',
  '审核状态': '通过 / 草稿；只有「通过」的 AI 讲解展示给学生',
  '题型': '选择 / 拼写',
  '答案': '选择题填 A–D 或选项原文；拼写题填单词',
  '单词': '与「单词」表中同一单元的单词一致',
  '图片': '图片网址，须原创或已授权',
  '说明': '未获教材授权前只填原创示例，并在这里写明「原创示例，非教材原文」',
  '英文': '一句一行。不要粘贴未授权的课文原文',
  '中文': '这一句的中文，供对照和遮盖',
  '词形': '这一句里实际写出的样子，如 discovered。不要只填原形，程序不会按原形自动去配',
  '起始位置': '词形在这句英文里的第几个字符，从 1 开始。只出现一次可以留空',
  '金句编号': '可留空自动生成。学生开始闯关后不要再改',
  '金句': '用 [[ ]] 标出要抠掉的实际词形，例：She [[discovered]] a way. 不要粘贴未授权的课文原文',
  '目标词': '与挖空一一对应的单词原形，用 | 分开。和原形一致时可以留空。变形不要指望按原形自动匹配',
  '短句编号': '可留空自动生成。学生开始练习后不要再改',
};

// ---------- 导出 ----------

export async function contentToXlsx(c: ContentFile): Promise<Buffer> {
  const wb = new ExcelJS.Workbook();
  wb.creator = '课屿';

  const sheet = (def: { name: string; columns: readonly string[] }, widths: number[]) => {
    const ws = wb.addWorksheet(def.name, { views: [{ state: 'frozen', ySplit: 1 }] });
    ws.columns = def.columns.map((header, i) => ({ header, width: widths[i] ?? 14 }));
    const head = ws.getRow(1);
    head.font = { bold: true };
    head.fill = { type: 'pattern', pattern: 'solid', fgColor: { argb: 'FFD9F2EE' } };
    def.columns.forEach((h, i) => {
      if (NOTES[h]) head.getCell(i + 1).note = NOTES[h];
    });
    return ws;
  };

  sheet(SHEETS.textbook, [20, 40]).addRow([c.textbook.code, c.textbook.name]);

  const ws = sheet(SHEETS.words, [9, 24, 22, 16, 18, 8, 18, 16, 36, 40, 30, 30]);
  const ss = sheet(SHEETS.sentences, [9, 16, 24, 50, 36, 60, 10]);
  const qs = sheet(SHEETS.questions, [9, 16, 24, 8, 50, 14, 14, 14, 14, 10, 40]);
  const ps = sheet(SHEETS.passages, [9, 24, 28, 36, 8, 56, 36]);
  const ms = sheet(SHEETS.marks, [9, 24, 8, 16, 18, 12]);
  const gs = sheet(SHEETS.quotes, [9, 24, 56, 36, 36, 28]);
  const ls = sheet(SHEETS.shorts, [9, 24, 56, 36, 36]);
  for (const u of c.units) {
    for (const q of u.quotes ?? []) {
      const heads = (q.words ?? []).map((key) => u.words.find((w) => w.key === key)?.headword ?? key);
      gs.addRow([u.seq, q.key, q.text, q.translation, q.note, heads.length ? heads.join('|') : undefined]);
    }
    for (const line of u.shortSentences ?? []) {
      ls.addRow([u.seq, line.key, line.text, line.translation, line.note]);
    }
    for (const p of u.passages ?? []) {
      p.lines.forEach((line, n) => ps.addRow([u.seq, p.key, p.title, n === 0 ? p.note : undefined, n + 1, line.en, line.cn]));
      for (const m of p.marks ?? []) {
        const word = u.words.find((w) => w.key === m.wordKey);
        ms.addRow([u.seq, p.key, m.line, word?.headword ?? m.wordKey, m.form, m.start]);
      }
    }
    for (const w of u.words) {
      ws.addRow([u.seq, u.title, w.key, w.headword, w.phonetic, w.pos, w.meaning, w.syllables,
        joinSyllableAudio(w.syllableAudio), w.exampleEn, w.exampleCn, w.image]);
      for (const s of w.sentences ?? []) {
        ss.addRow([u.seq, w.headword, s.key, s.text, s.translation, s.explanation,
          s.explanation ? (s.explanationStatus === 'approved' ? '通过' : '草稿') : undefined]);
      }
      for (const q of w.questions ?? []) {
        const opts = q.options ?? [];
        const letter = q.type === 'choice' ? 'ABCDEFGH'[opts.indexOf(q.answer)] : undefined;
        qs.addRow([u.seq, w.headword, q.key, q.type === 'choice' ? '选择' : '拼写', q.stem,
          opts[0], opts[1], opts[2], opts[3], letter ?? q.answer, q.analysis]);
      }
    }
  }
  for (const s of [ss, qs, ws, ps, ms, gs, ls]) s.eachRow((row) => (row.alignment = { wrapText: true, vertical: 'top' }));
  return Buffer.from(await wb.xlsx.writeBuffer());
}

// ---------- 导入 ----------

export interface XlsxParseResult {
  content: ContentFile | null;
  errors: string[];
}

function cellText(row: ExcelJS.Row, col: number): string {
  const cell = row.getCell(col);
  if (cell.value == null) return '';
  return (cell.text ?? '').trim();
}

/** 按表头名称取列，列顺序可以调整。optional 里的列可以不存在（旧表仍能导入）。 */
function readSheet(wb: ExcelJS.Workbook, def: { name: string; columns: readonly string[] }, errors: string[], required: boolean, optional: readonly string[] = []) {
  const ws = wb.getWorksheet(def.name);
  if (!ws) {
    if (required) errors.push(`缺少工作表「${def.name}」`);
    return [];
  }
  const header = ws.getRow(1);
  const colOf = new Map<string, number>();
  header.eachCell((cell, col) => colOf.set(String(cell.text ?? '').trim(), col));
  const missing = def.columns.filter((c) => !colOf.has(c) && !optional.includes(c));
  if (missing.length) {
    errors.push(`工作表「${def.name}」缺少列：${missing.join('、')}`);
    return [];
  }
  const rows: { line: number; get: (col: string) => string }[] = [];
  ws.eachRow((row, line) => {
    if (line === 1) return;
    const get = (col: string) => {
      const at = colOf.get(col);
      return at == null ? '' : cellText(row, at);
    };
    if (def.columns.every((c) => get(c) === '')) return; // 跳过空行
    rows.push({ line, get });
  });
  return rows;
}

const slug = (s: string) => s.toLowerCase().trim().replace(/\s+/g, '_');

export async function xlsxToContent(buf: Buffer): Promise<XlsxParseResult> {
  const errors: string[] = [];
  const wb = new ExcelJS.Workbook();
  try {
    await wb.xlsx.load(buf as unknown as ArrayBuffer);
  } catch {
    return { content: null, errors: ['无法读取文件，请确认是 .xlsx 格式（Excel 2007 及以上）'] };
  }

  const tbRows = readSheet(wb, SHEETS.textbook, errors, true);
  const code = tbRows[0]?.get('代码') ?? '';
  const name = tbRows[0]?.get('名称') ?? '';
  if (tbRows.length && (!code || !name)) errors.push('「教材」表第 2 行须填写代码和名称');
  if (code && !/^[a-z0-9-]+$/i.test(code)) errors.push('教材代码只能用字母、数字和连字符，例：pep-g9a');

  // 单词
  const units = new Map<number, { title: string; words: WordInput[] }>();
  const wordIndex = new Map<string, WordInput>(); // 「单元序号|单词」→ 词条
  for (const r of readSheet(wb, SHEETS.words, errors, true, ['音节音频'])) {
    const where = `「单词」第 ${r.line} 行`;
    const seq = Number(r.get('单元序号'));
    if (!Number.isInteger(seq) || seq <= 0) {
      errors.push(`${where}：单元序号须为正整数`);
      continue;
    }
    const title = r.get('单元名称');
    let unit = units.get(seq);
    if (!unit) {
      unit = { title: title || `Unit ${seq}`, words: [] };
      units.set(seq, unit);
    } else if (title && title !== unit.title) {
      errors.push(`${where}：单元 ${seq} 的单元名称与前面不一致（${title} / ${unit.title}）`);
    }
    const headword = r.get('单词');
    const word: WordInput = {
      key: r.get('词条编号') || `${code}-u${seq}-${slug(headword)}`,
      headword,
      phonetic: r.get('音标') || undefined,
      pos: r.get('词性') || undefined,
      meaning: r.get('释义'),
      syllables: r.get('音节') || undefined,
      syllableAudio: splitSyllableAudio(r.get('音节音频')),
      exampleEn: r.get('例句') || undefined,
      exampleCn: r.get('例句翻译') || undefined,
      image: r.get('图片') || undefined,
      sentences: [],
      questions: [],
    };
    if (!headword) errors.push(`${where}：缺少单词`);
    if (!word.meaning) errors.push(`${where}：缺少释义`);
    const ref = `${seq}|${headword.toLowerCase()}`;
    if (headword && wordIndex.has(ref)) errors.push(`${where}：单元 ${seq} 中单词 ${headword} 重复`);
    wordIndex.set(ref, word);
    unit.words.push(word);
  }

  const findWord = (r: { get: (c: string) => string }, where: string): WordInput | undefined => {
    const w = wordIndex.get(`${Number(r.get('单元序号'))}|${r.get('单词').toLowerCase()}`);
    if (!w) errors.push(`${where}：在「单词」表的单元 ${r.get('单元序号')} 中找不到单词 ${r.get('单词')}`);
    return w;
  };

  // 课外原句
  for (const r of readSheet(wb, SHEETS.sentences, errors, false)) {
    const where = `「课外原句」第 ${r.line} 行`;
    const w = findWord(r, where);
    if (!w) continue;
    const explanation = r.get('AI讲解') || undefined;
    const status = r.get('审核状态');
    if (status && status !== '通过' && status !== '草稿') errors.push(`${where}：审核状态只能填「通过」或「草稿」`);
    const s: SentenceInput = {
      key: r.get('原句编号') || `${w.key}-s${w.sentences!.length + 1}`,
      text: r.get('原句'),
      translation: r.get('翻译') || undefined,
      explanation,
      explanationStatus: explanation ? (status === '通过' ? 'approved' : 'draft') : undefined,
    };
    if (!/\[\[.+?\]\]/.test(s.text)) errors.push(`${where}：原句须用 [[ ]] 标出挖空的目标词`);
    w.sentences!.push(s);
  }

  // 真题
  for (const r of readSheet(wb, SHEETS.questions, errors, false)) {
    const where = `「真题」第 ${r.line} 行`;
    const w = findWord(r, where);
    if (!w) continue;
    const typeText = r.get('题型');
    const type = typeText === '选择' ? 'choice' : typeText === '拼写' ? 'spelling' : null;
    if (!type) {
      errors.push(`${where}：题型只能填「选择」或「拼写」`);
      continue;
    }
    const q: QuestionInput = {
      key: r.get('题目编号') || `${w.key}-q${w.questions!.length + 1}`,
      type,
      stem: r.get('题干'),
      answer: r.get('答案'),
      analysis: r.get('解析') || undefined,
    };
    if (!q.stem) errors.push(`${where}：缺少题干`);
    if (type === 'choice') {
      q.options = ['选项A', '选项B', '选项C', '选项D'].map((c) => r.get(c)).filter(Boolean);
      const letter = /^[A-Da-d]$/.test(q.answer) ? 'ABCD'.indexOf(q.answer.toUpperCase()) : -1;
      if (letter >= 0) q.answer = q.options[letter] ?? '';
      if (q.options.length < 2) errors.push(`${where}：选择题至少要两个选项`);
      else if (!q.options.includes(q.answer)) errors.push(`${where}：答案须为 A–D 或与某个选项原文一致`);
    } else if (!q.answer) {
      errors.push(`${where}：缺少答案`);
    }
    w.questions!.push(q);
  }

  if (units.size === 0 && !errors.some((e) => e.includes('「单词」'))) errors.push('「单词」表没有内容');

  // 课文：一句一行。编号留空时续上一行（同一单元、标题相同或本行标题为空）。没有这张表时跳过。
  const passageDraft = new Map<number, PassageInput[]>();
  const passageByKey = new Map<string, { unit: number; passage: PassageInput }>();
  const lastInUnit = new Map<number, PassageInput>();
  for (const r of readSheet(wb, SHEETS.passages, errors, false)) {
    const where = `「课文」第 ${r.line} 行`;
    const seq = Number(r.get('单元序号'));
    if (!units.has(seq)) {
      errors.push(`${where}：单元 ${r.get('单元序号')} 在「单词」表中不存在`);
      continue;
    }
    const title = r.get('课文标题');
    const note = r.get('说明') || undefined;
    const explicit = r.get('课文编号');
    let passage: PassageInput | undefined;
    if (explicit) {
      const hit = passageByKey.get(explicit);
      if (hit && hit.unit !== seq) {
        errors.push(`${where}：课文编号 ${explicit} 已用于单元 ${hit.unit}`);
        continue;
      }
      passage = hit?.passage;
    } else {
      const prev = lastInUnit.get(seq);
      if (prev && (!title || title === prev.title)) passage = prev;
    }
    if (!passage) {
      const key = explicit || `${code}-u${seq}-p${(passageDraft.get(seq)?.length ?? 0) + 1}`;
      passage = { key, title, note, lines: [] };
      passageByKey.set(key, { unit: seq, passage });
      const list = passageDraft.get(seq) ?? [];
      list.push(passage);
      passageDraft.set(seq, list);
    } else {
      if (title && passage.title && title !== passage.title) {
        errors.push(`${where}：课文 ${passage.key} 的标题与前面不一致`);
      } else if (title && !passage.title) {
        passage.title = title;
      }
      if (note && !passage.note) passage.note = note;
    }
    lastInUnit.set(seq, passage);
    const en = r.get('英文');
    const cn = r.get('中文');
    if (!passage.title) errors.push(`${where}：缺少课文标题`);
    if (!en || !cn) errors.push(`${where}：英文和中文都要填`);
    const n = Number(r.get('句序'));
    passage.lines.push({ en, cn, seq: Number.isInteger(n) && n > 0 ? n : passage.lines.length + 1 } as PassageInput['lines'][number] & { seq: number });
  }

  // 课文标注：没有这张表时不改已有标注。有表时，没写到的课文清空标注。
  const markSheet = wb.getWorksheet(SHEETS.marks.name);
  if (markSheet) {
    for (const list of passageDraft.values()) for (const p of list) p.marks = [];
    for (const r of readSheet(wb, SHEETS.marks, errors, false)) {
      const where = `「课文标注」第 ${r.line} 行`;
      const seq = Number(r.get('单元序号'));
      const list = passageDraft.get(seq);
      const passage = list?.find((p) => p.key === r.get('课文编号'));
      if (!passage) {
        errors.push(`${where}：课文编号 ${r.get('课文编号') || '（空）'} 在单元 ${r.get('单元序号')} 中不存在`);
        continue;
      }
      const word = findWord(r, where);
      if (!word) continue;
      const form = r.get('词形');
      const n = Number(r.get('句序'));
      const lines = passage.lines as (PassageInput['lines'][number] & { seq: number })[];
      const line = lines.find((l) => l.seq === n);
      if (!line) {
        errors.push(`${where}：句序 ${r.get('句序')} 在课文 ${passage.key} 中不存在`);
        continue;
      }
      const startText = r.get('起始位置');
      const start = startText ? Number(startText) : undefined;
      if (startText && !Number.isInteger(start)) {
        errors.push(`${where}：起始位置须为正整数`);
        continue;
      }
      try {
        locateForm(line.en, form, start);
      } catch (e) {
        errors.push(`${where}：${e instanceof Error ? e.message : '词形无法定位'}`);
        continue;
      }
      (passage.marks ??= []).push({ line: n, wordKey: word.key, form, ...(start ? { start } : {}) });
    }
  }

  for (const list of passageDraft.values()) {
    for (const p of list) {
      const lines = p.lines as (PassageInput['lines'][number] & { seq: number })[];
      lines.sort((a, b) => a.seq - b.seq);
      const seqToPos = new Map(lines.map((l, i) => [l.seq, i + 1]));
      for (const m of p.marks ?? []) {
        const pos = seqToPos.get(m.line);
        if (pos) m.line = pos;
      }
      p.lines = lines.map(({ en, cn }) => ({ en, cn }));
    }
  }

  const quoteDraft = new Map<number, QuoteInput[]>();
  for (const r of readSheet(wb, SHEETS.quotes, errors, false, ['目标词'])) {
    const where = `「金句」第 ${r.line} 行`;
    const seq = Number(r.get('单元序号'));
    if (!units.has(seq)) {
      errors.push(`${where}：单元 ${r.get('单元序号')} 在「单词」表中不存在`);
      continue;
    }
    const text = r.get('金句');
    const translation = r.get('翻译');
    const note = r.get('说明') || undefined;
    if (!text || !translation) {
      errors.push(`${where}：金句和翻译都要填`);
      continue;
    }
    if (!/\[\[.+?\]\]/.test(text)) errors.push(`${where}：须用 [[ ]] 标出要抠掉的词`);
    const list = quoteDraft.get(seq) ?? [];
    const key = r.get('金句编号') || `${code}-u${seq}-q${list.length + 1}`;
    const heads = r.get('目标词').split(/[|｜]/).map((s) => s.trim()).filter(Boolean);
    const words: string[] = [];
    let bad = false;
    for (const head of heads) {
      const w = wordIndex.get(`${seq}|${head.toLowerCase()}`);
      if (!w) {
        errors.push(`${where}：在「单词」表的单元 ${seq} 中找不到单词 ${head}`);
        bad = true;
        continue;
      }
      words.push(w.key);
    }
    if (bad) continue;
    list.push({ key, text, translation, note, ...(words.length ? { words } : {}) });
    quoteDraft.set(seq, list);
  }

  const shortDraft = new Map<number, ShortSentenceInput[]>();
  for (const r of readSheet(wb, SHEETS.shorts, errors, false)) {
    const where = `「课本短句」第 ${r.line} 行`;
    const seq = Number(r.get('单元序号'));
    if (!units.has(seq)) {
      errors.push(`${where}：单元 ${r.get('单元序号')} 在「单词」表中不存在`);
      continue;
    }
    const text = r.get('英文');
    const translation = r.get('中文');
    const note = r.get('说明') || undefined;
    if (!text || !translation) {
      errors.push(`${where}：英文和中文都要填`);
      continue;
    }
    if (!/\[\[.+?\]\]/.test(text)) errors.push(`${where}：须用 [[ ]] 标出挖空`);
    const list = shortDraft.get(seq) ?? [];
    const key = r.get('短句编号') || `${code}-u${seq}-l${list.length + 1}`;
    list.push({ key, text, translation, note });
    shortDraft.set(seq, list);
  }

  const content: ContentFile = {
    textbook: { code, name },
    units: [...units.entries()].sort(([a], [b]) => a - b).map(([seq, u]) => ({
      seq, title: u.title, words: u.words,
      ...(passageDraft.get(seq)?.length ? { passages: passageDraft.get(seq) } : {}),
      ...(quoteDraft.get(seq)?.length ? { quotes: quoteDraft.get(seq) } : {}),
      ...(shortDraft.get(seq)?.length ? { shortSentences: shortDraft.get(seq) } : {}),
    })),
  };
  return { content, errors };
}
