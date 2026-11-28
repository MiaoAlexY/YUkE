// AI 讲解离线预生成与审核（PRD v0.5：P0 不实时调用大模型，讲解经教研审核后展示）。
//
//   npm run pregen -- generate              为没有讲解的原句生成草稿（需 LLM_* 环境变量）
//   npm run pregen -- export review.json    导出全部草稿，交教研审核
//   npm run pregen -- apply review.json     导回审核结果：status 为 approved 的展示给学生
//
// 大模型走 OpenAI 兼容接口（通义千问、文心等均提供），厂商待确认，须使用已备案模型：
//   LLM_BASE_URL  例：https://dashscope.aliyuncs.com/compatible-mode/v1
//   LLM_API_KEY   只放环境变量，不写进代码或仓库
//   LLM_MODEL     例：qwen-plus

import { readFileSync, writeFileSync } from 'node:fs';
import { config } from '../config.ts';
import { openDb } from '../db.ts';
import { parseBlank } from '../domain.ts';

// 教研 Prompt 原文（PRD「教研提供的 Prompt」），只替换占位符
const PROMPT =
  '你是一个幽默风趣的英语老师，请用中文向初中生/高中生解释这句话【句子】，重点讲解【目标单词】的用法、词根词缀或搭配，字数控制在100字以内。';

interface ReviewItem {
  key: string;
  sentence: string;
  word: string;
  explanation: string;
  status: 'draft' | 'approved';
}

const db = openDb(config.dbPath);
const [cmd, file] = process.argv.slice(2);

async function callLlm(prompt: string): Promise<string> {
  const { LLM_BASE_URL, LLM_API_KEY, LLM_MODEL } = process.env;
  if (!LLM_BASE_URL || !LLM_API_KEY || !LLM_MODEL) {
    throw new Error('缺少 LLM_BASE_URL / LLM_API_KEY / LLM_MODEL 环境变量');
  }
  const res = await fetch(`${LLM_BASE_URL.replace(/\/$/, '')}/chat/completions`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json', Authorization: `Bearer ${LLM_API_KEY}` },
    body: JSON.stringify({ model: LLM_MODEL, messages: [{ role: 'user', content: prompt }], temperature: 0.7 }),
    signal: AbortSignal.timeout(60_000),
  });
  if (!res.ok) throw new Error(`大模型接口返回 ${res.status}：${(await res.text()).slice(0, 200)}`);
  const data = (await res.json()) as { choices?: { message?: { content?: string } }[] };
  const text = data.choices?.[0]?.message?.content?.trim();
  if (!text) throw new Error('大模型返回为空');
  return text;
}

async function generate() {
  const rows = db.prepare(
    `SELECT s.id, s.key, s.text, w.headword FROM sentence s JOIN word w ON w.id = s.word_id
     WHERE s.explanation_status = 'none' AND s.archived = 0 AND w.archived = 0 ORDER BY s.id`,
  ).all() as { id: number; key: string; text: string; headword: string }[];
  console.log(`待生成 ${rows.length} 条`);
  const save = db.prepare(`UPDATE sentence SET explanation = ?, explanation_status = 'draft' WHERE id = ?`);
  let ok = 0;
  for (const r of rows) {
    const { before, answer, after } = parseBlank(r.text);
    const prompt = PROMPT.replace('【句子】', `「${before}${answer}${after}」`).replace('【目标单词】', `「${r.headword}」`);
    try {
      save.run(await callLlm(prompt), r.id);
      ok++;
      console.log(`✓ ${r.key}`);
    } catch (e) {
      console.error(`✗ ${r.key}：${(e as Error).message}`);
    }
  }
  console.log(`生成完成 ${ok}/${rows.length}，状态为草稿，须经教研审核后才会展示`);
}

function exportDrafts(path: string) {
  const rows = db.prepare(
    `SELECT s.key, s.text, s.explanation, w.headword FROM sentence s JOIN word w ON w.id = s.word_id
     WHERE s.explanation_status = 'draft' AND s.archived = 0 AND w.archived = 0 ORDER BY s.id`,
  ).all() as { key: string; text: string; explanation: string; headword: string }[];
  const items: ReviewItem[] = rows.map((r) => {
    const { before, answer, after } = parseBlank(r.text);
    return { key: r.key, sentence: before + answer + after, word: r.headword, explanation: r.explanation, status: 'draft' };
  });
  writeFileSync(path, JSON.stringify(items, null, 2), 'utf8');
  console.log(`已导出 ${items.length} 条草稿到 ${path}。教研可直接修改 explanation，通过的把 status 改为 approved。`);
}

function apply(path: string) {
  const items = JSON.parse(readFileSync(path, 'utf8')) as ReviewItem[];
  const save = db.prepare('UPDATE sentence SET explanation = ?, explanation_status = ? WHERE key = ?');
  let approved = 0;
  for (const it of items) {
    if (it.status !== 'approved' && it.status !== 'draft') continue;
    const r = save.run(it.explanation, it.status, it.key);
    if (r.changes === 0) console.error(`✗ 找不到原句 ${it.key}`);
    else if (it.status === 'approved') approved++;
  }
  console.log(`已导回 ${items.length} 条，其中 ${approved} 条审核通过`);
}

if (cmd === 'generate') await generate();
else if (cmd === 'export' && file) exportDrafts(file);
else if (cmd === 'apply' && file) apply(file);
else {
  console.error('用法：npm run pregen -- generate | export <文件> | apply <文件>');
  process.exit(1);
}
