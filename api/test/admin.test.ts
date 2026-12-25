import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import ExcelJS from 'exceljs';
import { buildApp } from '../src/app.ts';
import { importContent, validateContent, type ContentFile } from '../src/content.ts';
import { config } from '../src/config.ts';
import { openDb } from '../src/db.ts';
import { contentToXlsx, xlsxToContent } from '../src/excel.ts';

process.env.NODE_ENV = 'test';
const sample = JSON.parse(readFileSync(new URL('../../data/content/sample.json', import.meta.url), 'utf8')) as ContentFile;
const ADMIN = { 'x-admin-password': 'secret-pw' };

function setup(adminPassword = 'secret-pw') {
  const db = openDb(':memory:');
  const app = buildApp(db, { ...config, webDir: '/nonexistent', adminPassword }, () => new Date('2026-11-20T02:00:00Z'));
  return { app, db };
}

/** 把示例内容转成 Excel，再用 fn 修改某些单元格 */
async function sampleXlsx(fn?: (wb: ExcelJS.Workbook) => void): Promise<Buffer> {
  const buf = await contentToXlsx(sample);
  if (!fn) return buf;
  const wb = new ExcelJS.Workbook();
  await wb.xlsx.load(buf as unknown as ArrayBuffer);
  fn(wb);
  return Buffer.from(await wb.xlsx.writeBuffer());
}

test('Excel 往返：导出再读回与原内容一致', async () => {
  const { content, errors } = await xlsxToContent(await sampleXlsx());
  assert.deepEqual(errors, []);
  // 读回时空字段为 undefined、数组为空，与 JSON 原文对比前做规整
  const norm = (c: ContentFile) => JSON.parse(JSON.stringify(c));
  assert.deepEqual(norm(content!), norm(sample));
});

test('Excel 校验：逐行指出问题', async () => {
  const buf = await sampleXlsx((wb) => {
    wb.getWorksheet('单词')!.getRow(2).getCell(7).value = null;              // 释义清空
    wb.getWorksheet('课外原句')!.getRow(2).getCell(4).value = 'no blank here'; // 去掉挖空标记
    wb.getWorksheet('真题')!.getRow(2).getCell(10).value = 'E';                 // 答案不在选项中
    wb.getWorksheet('真题')!.getRow(3).getCell(2).value = 'nonexistent';       // 引用不存在的单词
  });
  const { errors } = await xlsxToContent(buf);
  assert.ok(errors.some((e) => e.includes('「单词」第 2 行') && e.includes('释义')), errors.join('\n'));
  assert.ok(errors.some((e) => e.includes('「课外原句」第 2 行') && e.includes('[[ ]]')));
  assert.ok(errors.some((e) => e.includes('「真题」第 2 行') && e.includes('答案')));
  assert.ok(errors.some((e) => e.includes('「真题」第 3 行') && e.includes('nonexistent')));
});

test('Excel：编号留空时自动生成，选择题答案可填字母', async () => {
  const buf = await sampleXlsx((wb) => {
    wb.getWorksheet('单词')!.getRow(2).getCell(3).value = null;
    wb.getWorksheet('真题')!.getRow(2).getCell(3).value = null;
  });
  const { content, errors } = await xlsxToContent(buf);
  assert.deepEqual(errors, []);
  const w = content!.units[0].words[0];
  assert.equal(w.key, 'sample-u1-curious');
  assert.equal(w.questions![0].key, 'sample-u1-curious-q1');
  assert.equal(w.questions![0].answer, 'curious'); // 导出时写成字母 A，读回为选项原文
});

test('旧单词表没有音节音频列仍可导入', async () => {
  const buf = await sampleXlsx((wb) => {
    const header = wb.getWorksheet('单词')!.getRow(1);
    header.eachCell((cell) => {
      if (String(cell.text ?? '').trim() === '音节音频') cell.value = '忽略';
    });
  });
  const parsed = await xlsxToContent(buf);
  assert.deepEqual(parsed.errors, []);
  assert.equal(parsed.content!.units[0].words[0].syllableAudio, undefined);
});

test('音节音频按竖线读回，并与原文段数对齐', async () => {
  const buf = await sampleXlsx((wb) => {
    const ws = wb.getWorksheet('单词')!;
    let col = 0;
    ws.getRow(1).eachCell((cell, i) => {
      if (String(cell.text ?? '').trim() === '音节音频') col = i;
    });
    assert.ok(col > 0);
    ws.getRow(2).getCell(col).value = 'https://example.com/cu.mp3||https://example.com/ous.mp3';
  });
  const parsed = await xlsxToContent(buf);
  assert.deepEqual(parsed.errors, []);
  assert.deepEqual(parsed.content!.units[0].words[0].syllableAudio,
    ['https://example.com/cu.mp3', '', 'https://example.com/ous.mp3']);
});

test('非 xlsx 文件给出明确提示', async () => {
  const { errors } = await xlsxToContent(Buffer.from('hello'));
  assert.match(errors[0], /xlsx/);
});

test('原句文本改动后旧讲解清空，未改动则保留', () => {
  const db = openDb(':memory:');
  importContent(db, sample);
  const changed = structuredClone(sample);
  const w0 = changed.units[0].words[0];
  w0.sentences![0] = { key: w0.sentences![0].key, text: 'A new [[curious]] sentence.' };
  const w1 = changed.units[0].words[1];
  w1.sentences![0] = { key: w1.sentences![0].key, text: w1.sentences![0].text };
  importContent(db, changed);
  const get = (key: string) => db.prepare('SELECT explanation, explanation_status AS s FROM sentence WHERE key = ?').get(key) as
    { explanation: string | null; s: string };
  assert.deepEqual({ ...get(w0.sentences![0].key) }, { explanation: null, s: 'none' });
  assert.equal(get(w1.sentences![0].key).s, 'approved');
});

test('管理接口：未设密码时关闭，密码错误 401', async () => {
  const off = setup('');
  assert.equal((await off.app.inject({ method: 'GET', url: '/api/admin/check', headers: ADMIN })).statusCode, 403);
  const { app } = setup();
  assert.equal((await app.inject({ method: 'GET', url: '/api/admin/check' })).statusCode, 401);
  assert.equal((await app.inject({ method: 'GET', url: '/api/admin/check', headers: { 'x-admin-password': 'wrong' } })).statusCode, 401);
  assert.equal((await app.inject({ method: 'GET', url: '/api/admin/check', headers: ADMIN })).statusCode, 200);
  const page = await app.inject({ method: 'GET', url: '/admin' });
  assert.equal(page.statusCode, 200);
  assert.match(page.body, /课屿 管理/);
});

test('管理接口：上传 Excel 先校验再导入，可导出', async () => {
  const { app, db } = setup();
  const file = await sampleXlsx();
  const upload = (url: string, body: Buffer) => app.inject({ method: 'POST', url, headers: { ...ADMIN, 'content-type': 'application/octet-stream' }, payload: body });

  const dry = (await upload('/api/admin/import?dryRun=1', file)).json();
  assert.equal(dry.ok, true);
  assert.equal(dry.imported, false);
  assert.equal(dry.needsConfirm, true);
  assert.match(dry.message, /下架 0 个旧词、新增 20 个新词/);
  assert.match(dry.message, /请确认是否继续/);
  assert.equal(dry.summary.words, 20);
  assert.equal((db.prepare('SELECT COUNT(*) AS n FROM word').get() as { n: number }).n, 0, '校验不写库');

  const held = (await upload('/api/admin/import', file)).json();
  assert.equal(held.imported, false);
  assert.equal(held.needsConfirm, true);
  assert.equal((db.prepare('SELECT COUNT(*) AS n FROM word').get() as { n: number }).n, 0, '未确认不写库');

  const real = (await upload('/api/admin/import?confirm=1', file)).json();
  assert.equal(real.imported, true);
  assert.equal((db.prepare('SELECT COUNT(*) AS n FROM word').get() as { n: number }).n, 20);

  const bad = (await upload('/api/admin/import', Buffer.from('not excel'))).json();
  assert.equal(bad.ok, false);

  const books = (await app.inject({ method: 'GET', url: '/api/admin/textbooks', headers: ADMIN })).json();
  assert.equal(books[0].words, 20);
  const exp = await app.inject({ method: 'GET', url: '/api/admin/export.xlsx?code=sample', headers: ADMIN });
  assert.equal(exp.statusCode, 200);
  const back = await xlsxToContent(exp.rawPayload);
  assert.deepEqual(back.errors, []);
  assert.equal(back.content!.units[0].words.length, 20);
  const tpl = await app.inject({ method: 'GET', url: '/api/admin/template.xlsx', headers: ADMIN });
  assert.equal(tpl.statusCode, 200);
});

test('埋点上报与试用统计', async () => {
  const { app, db } = setup();
  importContent(db, sample);
  const reg = (await app.inject({ method: 'POST', url: '/api/users', payload: { nickname: '<b>小红</b>' } })).json();
  const auth = { authorization: `Bearer ${reg.token}` };
  const wordId = (db.prepare("SELECT id FROM word WHERE key = 's1-curious'").get() as { id: number }).id;
  const send = (payload: object) => app.inject({ method: 'POST', url: '/api/events', headers: auth, payload });

  assert.equal((await send({ unitId: 1, groupIndex: 0, step: 0, kind: 'learn', wordId, correct: null, durationMs: 8000 })).statusCode, 200);
  await send({ unitId: 1, groupIndex: 0, step: 1, kind: 'choose', wordId, correct: false, durationMs: 4000 });
  await send({ unitId: 1, groupIndex: 0, step: 2, kind: 'choose', wordId, correct: true, durationMs: 6000 });
  await send({ unitId: 1, groupIndex: 0, step: 3, kind: 'write', wordId, correct: true, durationMs: 20 * 60 * 1000 }); // 离开
  assert.equal((await send({ unitId: 1, groupIndex: 0, step: 4, kind: 'dance', durationMs: 1 })).statusCode, 400);
  assert.equal((await send({ unitId: 1, groupIndex: 0, step: 4, kind: 'learn', durationMs: -1 })).statusCode, 400);
  assert.equal((await send({ unitId: 1, groupIndex: 0, step: 4, kind: 'learn', wordId: 99999, durationMs: 1 })).statusCode, 400);
  assert.equal((await app.inject({ method: 'POST', url: '/api/events', payload: {} })).statusCode, 401);

  await app.inject({ method: 'POST', url: '/api/units/1/groups/0/complete', headers: auth });
  const r = (await app.inject({ method: 'GET', url: '/api/admin/report', headers: ADMIN })).json();
  assert.equal(r.overview.completedGroups, 1);
  // 8 + 4 + 6 秒 + 封顶 5 分钟 = 318 秒 = 5.3 分钟
  assert.equal(r.groupMinutes.median, 5.3);
  const choose = r.steps.find((s: { kind: string }) => s.kind === 'choose');
  assert.deepEqual({ count: choose.count, avg: choose.avgSeconds, acc: choose.accuracy }, { count: 2, avg: 5, acc: 50 });
  const write = r.steps.find((s: { kind: string }) => s.kind === 'write');
  assert.equal(write.avgSeconds, null, '离开的记录不计入平均');
  assert.equal(write.idleCount, 1);
  assert.equal(r.hardWords[0].headword, 'curious');
  assert.equal(r.users[0].nickname, '<b>小红</b>');

  const csv = await app.inject({ method: 'GET', url: '/api/admin/events.csv', headers: ADMIN });
  assert.ok(csv.body.startsWith('﻿时间,昵称'));
  assert.equal(csv.body.trim().split('\r\n').length, 5);

  // 注销账号后埋点一并删除
  await app.inject({ method: 'DELETE', url: '/api/me', headers: auth });
  assert.equal((db.prepare('SELECT COUNT(*) AS n FROM study_event').get() as { n: number }).n, 0);
});

test('试用 CSV 不把等号开头的昵称当成公式', async () => {
  const { app, db } = setup();
  importContent(db, sample);
  const nick = "=cmd|'/c calc'!A0";
  const reg = (await app.inject({ method: 'POST', url: '/api/users', payload: { nickname: nick } })).json();
  const auth = { authorization: `Bearer ${reg.token}` };
  const wordId = (db.prepare("SELECT id FROM word WHERE key = 's1-curious'").get() as { id: number }).id;
  assert.equal((await app.inject({
    method: 'POST', url: '/api/events', headers: auth,
    payload: { unitId: 1, groupIndex: 0, step: 0, kind: 'learn', wordId, durationMs: 10 },
  })).statusCode, 200);
  const csv = await app.inject({ method: 'GET', url: '/api/admin/events.csv', headers: ADMIN });
  assert.equal(csv.body.includes(`,${nick},`), false);
  assert.ok(csv.body.includes(`'${nick}`));
});

test('课文编号留空续上一篇，跨单元重复编号报错', async () => {
  const buf = await contentToXlsx(sample);
  const wb = new ExcelJS.Workbook();
  await wb.xlsx.load(buf as unknown as ArrayBuffer);
  const ws = wb.getWorksheet('课文')!;
  ws.eachRow((row, n) => { if (n > 1) row.getCell(2).value = null; });
  // 编号被清掉后，标注表里的旧编号对不上，这则测试只看续篇
  const markSheet = wb.getWorksheet('课文标注');
  if (markSheet) wb.removeWorksheet(markSheet.id);
  const parsed = await xlsxToContent(Buffer.from(await wb.xlsx.writeBuffer()));
  assert.deepEqual(parsed.errors, []);
  assert.equal(parsed.content!.units[0].passages!.length, 1);
  assert.equal(parsed.content!.units[0].passages![0].lines.length, 6);

  const two: ContentFile = {
    textbook: { code: 't', name: 't' },
    units: [1, 2].map((seq) => ({
      seq, title: `U${seq}`,
      words: [{ key: `w${seq}`, headword: 'cat', meaning: '猫' }],
      passages: [{ key: 'same', title: '短文', note: '原创示例，非教材原文', lines: [{ en: 'A cat.', cn: '一只猫。' }] }],
    })),
  };
  const dup = await xlsxToContent(await contentToXlsx(two));
  assert.ok(dup.errors.some((e) => e.includes('已用于单元')), dup.errors.join('\n'));
});

test('金句表能随模板往返，没有这张表的旧 Excel 仍能读单词', async () => {
  const parsed = await xlsxToContent(await contentToXlsx(sample));
  assert.deepEqual(parsed.errors, []);
  const quotes = parsed.content!.units[0].quotes!;
  assert.equal(quotes.length, 4);
  assert.equal(quotes[0].text, sample.units[0].quotes![0].text);
  assert.match(quotes[0].note ?? '', /非教材原文/);
  assert.deepEqual(quotes[0].words, sample.units[0].quotes![0].words);
  assert.deepEqual(quotes[1].words, ['s1-practice', 's1-wisdom', 's1-grammar']);

  const buf = await contentToXlsx(sample);
  const wb = new ExcelJS.Workbook();
  await wb.xlsx.load(buf as unknown as ArrayBuffer);
  const sheet = wb.getWorksheet('金句');
  assert.ok(sheet);
  wb.removeWorksheet(sheet!.id);
  const oldBook = await xlsxToContent(Buffer.from(await wb.xlsx.writeBuffer()));
  assert.deepEqual(oldBook.errors, []);
  assert.equal(oldBook.content!.units[0].quotes, undefined);
  assert.ok(oldBook.content!.units[0].words.length > 0);
});

test('pep-g9a 词卡例句写入课本短句，说明不必含原创字样', async () => {
  const buf = readFileSync(new URL('../../data/content/pep-g9a.xlsx', import.meta.url));
  const parsed = await xlsxToContent(buf);
  assert.deepEqual(parsed.errors, []);
  const expected = [53, 76, 56, 64, 74, 45, 61, 57];
  assert.equal(parsed.content!.units.length, 8);
  assert.deepEqual(parsed.content!.units.map((unit) => unit.shortSentences?.length ?? 0), expected);
  const lines = parsed.content!.units[0].shortSentences!;
  assert.equal(lines.length, 53);
  assert.equal(lines[0].text, 'The rain [[brought about]] the growth of the plants.');
  assert.equal(lines[0].translation, '这场雨带来了植物的生长。');
  assert.equal(lines[7].text, 'A bird is hiding in the [[bush]].');
  assert.equal(lines[37].text, 'Learning English will become [[easier]] with practice.');
  assert.equal(parsed.content!.units[1].shortSentences![0].text, 'Her story is [[inspiring]].');
  assert.equal(parsed.content!.units[2].shortSentences![43].translation, '点击按钮提交份的答案。');
  const all = parsed.content!.units.flatMap((unit) => unit.shortSentences ?? []);
  assert.equal(all.length, 486);
  assert.ok(all.every((line) => line.text.includes('[[') && line.translation));
  assert.ok(parsed.content!.units.every((unit, i) => (unit.shortSentences ?? []).every((line) => (line.note ?? '').includes(`Unit ${i + 1}`))));
  assert.deepEqual(validateContent(parsed.content!), []);
});

test('课本短句表能随模板往返，没有这张表的旧 Excel 仍能读单词', async () => {
  const parsed = await xlsxToContent(await contentToXlsx(sample));
  assert.deepEqual(parsed.errors, []);
  const lines = parsed.content!.units[0].shortSentences!;
  assert.equal(lines.length, 4);
  assert.equal(lines[0].text, sample.units[0].shortSentences![0].text);
  assert.match(lines[0].note ?? '', /非教材原文/);

  const buf = await contentToXlsx(sample);
  const wb = new ExcelJS.Workbook();
  await wb.xlsx.load(buf as unknown as ArrayBuffer);
  const sheet = wb.getWorksheet('课本短句');
  assert.ok(sheet);
  wb.removeWorksheet(sheet!.id);
  const oldBook = await xlsxToContent(Buffer.from(await wb.xlsx.writeBuffer()));
  assert.deepEqual(oldBook.errors, []);
  assert.equal(oldBook.content!.units[0].shortSentences, undefined);
  assert.ok(oldBook.content!.units[0].words.length > 0);
});
