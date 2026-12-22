// 用法：npm run import -- <内容文件> [--yes]
//   支持 .xlsx（教研 Excel，格式见 data/README.md）和 .json
//   npm run import -- ../data/content/sample.json
// 先校验，全部通过才写库。按 key 更新；文件里没有的词、原句、真题、课文只下架，不删除。
// 有下架或新增时必须加 --yes，避免编号被改掉后静默换成另一批内容。

import { readFileSync } from 'node:fs';
import { importContent, planImport, validateContent, type ContentFile } from '../content.ts';
import { config } from '../config.ts';
import { openDb } from '../db.ts';
import { xlsxToContent } from '../excel.ts';

const args = process.argv.slice(2);
const yes = args.includes('--yes');
const file = args.find((a) => a !== '--yes');
if (!file) {
  console.error('用法：npm run import -- <内容文件 .xlsx 或 .json> [--yes]');
  process.exit(1);
}

let content: ContentFile | null;
let errors: string[];
if (/\.xlsx$/i.test(file)) {
  ({ content, errors } = await xlsxToContent(readFileSync(file)));
} else {
  content = JSON.parse(readFileSync(file, 'utf8')) as ContentFile;
  errors = [];
}
if (content && errors.length === 0) errors = validateContent(content);
if (!content || errors.length) {
  console.error(`校验未通过，共 ${errors.length} 处问题：`);
  for (const e of errors) console.error(`- ${e}`);
  process.exit(1);
}

const db = openDb(config.dbPath);
const plan = planImport(db, content);
console.log(plan.message);
if (plan.needsConfirm && !yes) {
  console.error('有下架或新增，未写入。确认无误后加上 --yes 再执行。');
  process.exit(1);
}

const stats = importContent(db, content);
console.log(`导入完成：${stats.units} 个单元，${stats.words} 个词，${stats.sentences} 条原句，${stats.questions} 道题，${stats.passages} 篇课文，${stats.quotes} 条金句，${stats.shortSentences} 条课本短句`);
