// 用法：npm run import -- <内容文件>
//   支持 .xlsx（教研 Excel，格式见 data/README.md）和 .json
//   npm run import -- ../data/content/sample.json
// 先校验，全部通过才写库；按编号增量更新，学生进度不丢。

import { readFileSync } from 'node:fs';
import { importContent, validateContent, type ContentFile } from '../content.ts';
import { config } from '../config.ts';
import { openDb } from '../db.ts';
import { xlsxToContent } from '../excel.ts';

const file = process.argv[2];
if (!file) {
  console.error('用法：npm run import -- <内容文件 .xlsx 或 .json>');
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

const stats = importContent(openDb(config.dbPath), content);
console.log(`导入完成：${stats.units} 个单元，${stats.words} 个词，${stats.sentences} 条原句，${stats.questions} 道题，${stats.passages} 篇课文`);
