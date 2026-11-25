// 词卡转写文件 → 导入用 Excel：npm run cards -- <词库 json>
//   npm run cards -- ../docs/课屿-词库-新人教版九上-Unit1.json
// 输出到 data/content/：<教材代码>.xlsx（可直接导入）和 <教材代码>-待补清单.md（交给教研）。
// 词条编号沿用词库 id，以后 Unit 2–8 转写好后重跑，已有编号不变，学生进度不受影响。

import { mkdirSync, readFileSync, writeFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { validateContent, type ContentFile, type WordInput } from '../content.ts';
import { contentToXlsx } from '../excel.ts';

interface CardEntry {
  id: string;
  unit: number;
  headword: string;
  entry_type: 'word' | 'phrase';
  ipa: string | null;
  pos: string;
  meaning_zh: string;
  example_en: string;
  example_zh: string;
  extra: string;
  source_notes: string;
  has_illustration_on_card: boolean;
  syllables: string;
}

interface CardFile {
  meta: { textbook: string; grade: string; volume: string };
  entries: CardEntry[];
}

// 卡面原文的明显笔误。词库按原文转写不改正文，修正放在这里，并写进待补清单请教研确认。
const FIXES: Record<string, { field: 'example_en' | 'example_zh' | 'ipa'; from: string; to: string }[]> = {
  'pep-g9a-u1-008': [{ field: 'example_en', from: 'in bush the bush', to: 'in the bush' }],
  'pep-g9a-u1-051': [{ field: 'example_zh', from: '城个', to: '这个' }],
  'pep-g9a-u1-053': [{ field: 'ipa', from: '/mɒˈmˈbæsə/', to: '/mɒmˈbæsə/' }],
};

// 教材代码与名称（目前只有这一册）
const BOOKS: Record<string, { code: string; name: string }> = {
  '新人教版|九年级|上册': { code: 'pep-g9a', name: '新人教版 九年级上册' },
};

const file = process.argv[2];
if (!file) {
  console.error('用法：npm run cards -- <词库 json>');
  process.exit(1);
}
const src = JSON.parse(readFileSync(file, 'utf8')) as CardFile;
const book = BOOKS[`${src.meta.textbook}|${src.meta.grade}|${src.meta.volume}`];
if (!book) {
  console.error(`未知教材：${src.meta.textbook} ${src.meta.grade} ${src.meta.volume}，请在 cards.ts 的 BOOKS 里补上代码`);
  process.exit(1);
}

const todo: string[] = [];
const fixed: string[] = [];
const units = new Map<number, WordInput[]>();

for (const e of src.entries) {
  const card = { ...e };
  for (const f of FIXES[e.id] ?? []) {
    const before = String(card[f.field] ?? '');
    if (!before.includes(f.from)) continue; // 原文已改过就跳过
    card[f.field] = before.replace(f.from, f.to);
    fixed.push(`${e.id} ${e.headword}：${f.field === 'ipa' ? '音标' : f.field === 'example_en' ? '英文例句' : '例句翻译'}「${f.from}」改为「${f.to}」`);
  }
  // 补充说明（如过去式、全称）并入释义，学生能看到
  const meaning = card.extra ? `${card.meaning_zh}（${card.extra.replace(/^\(|\)$/g, '').trim()}）` : card.meaning_zh;
  const w: WordInput = {
    key: e.id,
    headword: card.headword.trim(),
    meaning,
    phonetic: card.ipa ?? undefined,
    pos: card.pos || undefined,
    syllables: card.syllables || undefined,
    exampleEn: card.example_en || undefined,
    exampleCn: card.example_zh || undefined,
  };
  if (!units.has(e.unit)) units.set(e.unit, []);
  units.get(e.unit)!.push(w);

  const miss: string[] = [];
  if (e.entry_type === 'word') {
    if (!w.phonetic) miss.push('音标');
    if (!w.pos) miss.push('词性');
    if (!w.syllables) miss.push('音节');
  }
  if (e.source_notes && !FIXES[e.id]) miss.push(`核对：${e.source_notes}`);
  if (miss.length) todo.push(`| ${e.id} | ${w.headword} | ${miss.join('；')} |`);
}

const content: ContentFile = {
  textbook: book,
  units: [...units].sort(([a], [b]) => a - b).map(([seq, words]) => ({ seq, title: `Unit ${seq}`, words })),
};
const errors = validateContent(content);
if (errors.length) {
  console.error(`转换结果校验未通过：\n- ${errors.join('\n- ')}`);
  process.exit(1);
}

const dir = new URL('../../../data/content/', import.meta.url);
mkdirSync(dir, { recursive: true });
const xlsx = new URL(`${book.code}.xlsx`, dir);
writeFileSync(xlsx, await contentToXlsx(content));

const total = src.entries.length;
const phrases = src.entries.filter((e) => e.entry_type === 'phrase').length;
const md = `# ${book.name} 待补清单

由 \`npm run cards\` 从 \`${file.replace(/\\/g, '/').split('/').pop()}\` 生成，共 ${total} 条（短语 ${phrases} 条）。补好后在 \`${book.code}.xlsx\` 里改，再从管理页上传。

## 上线前必须处理

- **例句全部来自词卡**，按 PRD「合规与版权」不能照搬，需教研改写成原创例句（「单词」表的「例句」「例句翻译」两列）。目前只适合内部试用。
- **单元名称**目前都是「Unit 1」这样的占位，请在「单词」表的「单元名称」列填正式名称。
- **课外原句**、**真题**两张表是空的。没有它们时，一组只有「学、选、拆、拼、写」，没有原句和真题两步。
- 词卡插图没有收录。「图片」列要填原创或已授权的图片网址。

## 转换时修正的卡面笔误（请教研确认）

${fixed.map((s) => `- ${s}`).join('\n') || '- 无'}

## 逐条待补

音节用连字符分隔，如 \`gov-ern-ment\`；单音节词填原词即可（如 \`rough\`），不出「拆」练习。音节为空时也不出「拆」。短语不要求音标、词性和音节。

| 词条编号 | 单词 | 待补 |
| --- | --- | --- |
${todo.join('\n')}
`;
const mdUrl = new URL(`${book.code}-待补清单.md`, dir);
writeFileSync(mdUrl, md);

console.log(`已生成：${fileURLToPath(xlsx)}`);
console.log(`待补清单：${fileURLToPath(mdUrl)}（${todo.length} 条待补，修正笔误 ${fixed.length} 处）`);
