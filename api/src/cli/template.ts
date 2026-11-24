// 生成 Excel 内容模板（含示例数据）：npm run template
// 输出到 data/templates/课屿内容模板.xlsx，也可在管理页下载。

import { mkdirSync, readFileSync, writeFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import type { ContentFile } from '../content.ts';
import { contentToXlsx } from '../excel.ts';

const sample = JSON.parse(readFileSync(new URL('../../../data/content/sample.json', import.meta.url), 'utf8')) as ContentFile;
const dir = new URL('../../../data/templates/', import.meta.url);
mkdirSync(dir, { recursive: true });
const out = new URL('课屿内容模板.xlsx', dir);
writeFileSync(out, await contentToXlsx(sample));
console.log(`已生成：${fileURLToPath(out)}`);
