import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { buildApp } from '../src/app.ts';
import { importContent, validateContent, type ContentFile } from '../src/content.ts';
import { config, parsePlanTier } from '../src/config.ts';
import { openDb } from '../src/db.ts';
import { buildReport } from '../src/report.ts';

process.env.NODE_ENV = 'test';
const sample = JSON.parse(readFileSync(new URL('../../data/content/sample.json', import.meta.url), 'utf8')) as ContentFile;

function setup(start = '2026-11-19T02:00:00Z', groupSize = config.groupSize) {
  const db = openDb(':memory:');
  importContent(db, sample);
  let clock = new Date(start);
  const app = buildApp(db, { ...config, webDir: '/nonexistent', groupSize }, () => clock);
  return { app, db, setClock: (iso: string) => { clock = new Date(iso); } };
}

async function studied(app: ReturnType<typeof setup>['app'], auth: { authorization: string }, unitId: number, groupIndex = 0) {
  const r = await app.inject({
    method: 'POST', url: '/api/events', headers: auth,
    payload: { unitId, groupIndex, step: 0, kind: 'learn', durationMs: 500 },
  });
  assert.equal(r.statusCode, 200);
}

async function login(app: ReturnType<typeof setup>['app']) {
  const r = await app.inject({ method: 'POST', url: '/api/users', payload: { nickname: '小明' } });
  assert.equal(r.statusCode, 200);
  const auth = { authorization: `Bearer ${r.json().token}` };
  return auth;
}

test('示例数据通过校验，重复导入不报错', () => {
  assert.deepEqual(validateContent(sample), []);
  const db = openDb(':memory:');
  importContent(db, sample);
  importContent(db, sample);
  const n = db.prepare('SELECT COUNT(*) AS n FROM word').get() as { n: number };
  assert.equal(n.n, 20);
});

test('校验能发现缺挖空标记、音节不一致与 key 重复', () => {
  const bad: ContentFile = {
    textbook: { code: 't', name: 't' },
    units: [{ seq: 1, title: 'U1', words: [
      { key: 'a', headword: 'computer', meaning: '电脑', syllables: 'com-pu-tor', sentences: [{ key: 'a', text: 'no blank' }] },
    ] }],
  };
  const errs = validateContent(bad);
  assert.equal(errs.length, 3, errs.join('\n'));
});

test('带连字符和空格的词，音节只比对字母', () => {
  const ok: ContentFile = {
    textbook: { code: 't', name: 't' },
    units: [{ seq: 1, title: 'U1', words: [
      { key: 'a', headword: 'high-tech', meaning: '高科技的', syllables: 'high-tech' },
      { key: 'b', headword: 'the Olympics', meaning: '奥运会', syllables: 'the-O-lym-pics' },
    ] }],
  };
  assert.deepEqual(validateContent(ok), []);
});

test('未登录访问返回 401', async () => {
  const { app } = setup();
  const r = await app.inject({ method: 'GET', url: '/api/me' });
  assert.equal(r.statusCode, 401);
});

test('主路径：分组 → 学习 → 真题与错题本 → 打卡 → 复习', async () => {
  const { app, setClock } = setup();
  const auth = await login(app);

  const books = (await app.inject({ method: 'GET', url: '/api/textbooks', headers: auth })).json();
  const unitId = books[0].units[0].id;
  assert.equal(books[0].units[0].groupCount, 2); // 20 词 = 14 + 6

  const groups = (await app.inject({ method: 'GET', url: `/api/units/${unitId}/groups`, headers: auth })).json();
  assert.deepEqual(groups.groups.map((g: { size: number }) => g.size), [14, 6]);
  assert.equal(groups.groups[1].unlocked, false);

  // 第二组未解锁
  const locked = await app.inject({ method: 'GET', url: `/api/units/${unitId}/groups/1`, headers: auth });
  assert.equal(locked.statusCode, 403);

  const g0 = (await app.inject({ method: 'GET', url: `/api/units/${unitId}/groups/0`, headers: auth })).json();
  assert.equal(g0.words.length, 14);
  assert.equal(g0.words[0].choices.length, 4);
  assert.ok(g0.words[0].choices.includes(g0.words[0].meaning));
  assert.deepEqual(g0.words[0].syllables, ['cu', 'ri', 'ous']);
  assert.equal(g0.sentences[0].answer, 'curious');
  assert.ok(g0.sentences[0].explanation);
  assert.ok(!('answer' in g0.questions[0]), '真题不下发答案');

  // 答错一道真题进入错题本，答对后移出
  const q = g0.questions[0];
  const wrong = (await app.inject({ method: 'POST', url: `/api/questions/${q.id}/answer`, headers: auth, payload: { answer: 'angry' } })).json();
  assert.equal(wrong.correct, false);
  assert.equal(wrong.answer, 'curious');
  let wb = (await app.inject({ method: 'GET', url: '/api/wrong-questions', headers: auth })).json();
  assert.equal(wb.questions.length, 1);
  await app.inject({ method: 'POST', url: `/api/questions/${q.id}/answer`, headers: auth, payload: { answer: 'curious' } });
  wb = (await app.inject({ method: 'GET', url: '/api/wrong-questions', headers: auth })).json();
  assert.equal(wb.questions.length, 0);

  // 拼写题大小写不敏感
  const spell = g0.questions.find((x: { type: string }) => x.type === 'spelling');
  const sr = (await app.inject({ method: 'POST', url: `/api/questions/${spell.id}/answer`, headers: auth, payload: { answer: ' JOURNEY ' } })).json();
  assert.equal(sr.correct, true);

  // 完成第一组：打卡、解锁第二组。须先有学习记录，不能空提交
  await studied(app, auth, unitId);
  const done = (await app.inject({ method: 'POST', url: `/api/units/${unitId}/groups/0/complete`, headers: auth })).json();
  assert.deepEqual(done, { streak: 1, nextIndex: 1 });
  const g1 = await app.inject({ method: 'GET', url: `/api/units/${unitId}/groups/1`, headers: auth });
  assert.equal(g1.statusCode, 200);
  assert.equal(g1.json().words[0].choices.length, 4, '小组不足 4 词时从单元取干扰项');

  let me = (await app.inject({ method: 'GET', url: '/api/me', headers: auth })).json();
  assert.equal(me.stats.learnedWords, 14);
  assert.equal(me.stats.dueReviews, 0);
  assert.equal(me.stats.checkedInToday, true);

  // 第二天：14 个词到期复习
  setClock('2026-11-20T02:00:00Z');
  const review = (await app.inject({ method: 'GET', url: '/api/review/today', headers: auth })).json();
  assert.equal(review.words.length, 14);
  const next = (await app.inject({ method: 'POST', url: `/api/review/${review.words[0].id}`, headers: auth, payload: { correct: true } })).json();
  assert.deepEqual(next, { stage: 1, dueDate: '2026-11-22' });
  me = (await app.inject({ method: 'GET', url: '/api/me', headers: auth })).json();
  assert.equal(me.stats.dueReviews, 13);
  assert.equal(me.stats.streak, 1, '今天未打卡不断签');

  // 重新完成第一组不重置复习进度
  await studied(app, auth, unitId);
  await app.inject({ method: 'POST', url: `/api/units/${unitId}/groups/0/complete`, headers: auth });
  me = (await app.inject({ method: 'GET', url: '/api/me', headers: auth })).json();
  assert.equal(me.stats.dueReviews, 13);
  assert.equal(me.stats.streak, 2);
});

test('中途退出：进度保存、恢复，完成后清除', async () => {
  const { app } = setup();
  const auth = await login(app);
  const unitId = (await app.inject({ method: 'GET', url: '/api/textbooks', headers: auth })).json()[0].units[0].id;
  const url = `/api/units/${unitId}/groups/0`;

  assert.equal((await app.inject({ method: 'GET', url, headers: auth })).json().resume, null);

  const save = (payload: object) => app.inject({ method: 'PUT', url: `${url}/progress`, headers: auth, payload });
  assert.equal((await save({ step: 10, stepCount: 98, correct: 6, answered: 8 })).statusCode, 200);
  assert.equal((await save({ step: 25, stepCount: 98, correct: 15, answered: 20 })).statusCode, 200);
  assert.deepEqual((await app.inject({ method: 'GET', url, headers: auth })).json().resume,
    { step: 25, stepCount: 98, correct: 15, answered: 20 });

  const groups = (await app.inject({ method: 'GET', url: `/api/units/${unitId}/groups`, headers: auth })).json();
  assert.equal(groups.groups[0].percent, 26);
  assert.equal(groups.groups[1].percent, null);

  // 非法数据与未解锁分组
  assert.equal((await save({ step: 98, stepCount: 98, correct: 0, answered: 0 })).statusCode, 400);
  assert.equal((await save({ step: 1, stepCount: 9, correct: 3, answered: 2 })).statusCode, 400);
  const locked = await app.inject({ method: 'PUT', url: `/api/units/${unitId}/groups/1/progress`, headers: auth,
    payload: { step: 1, stepCount: 9, correct: 0, answered: 0 } });
  assert.equal(locked.statusCode, 403);

  // 进度只属于本人
  const other = await login(app);
  assert.equal((await app.inject({ method: 'GET', url, headers: other })).json().resume, null);

  // 完成后清除
  await app.inject({ method: 'POST', url: `${url}/complete`, headers: auth });
  assert.equal((await app.inject({ method: 'GET', url, headers: auth })).json().resume, null);

  // 放弃进度
  await save({ step: 3, stepCount: 98, correct: 1, answered: 2 });
  assert.equal((await app.inject({ method: 'DELETE', url: `${url}/progress`, headers: auth })).statusCode, 204);
  assert.equal((await app.inject({ method: 'GET', url, headers: auth })).json().resume, null);
});

test('切换英音 / 美音与注销账号', async () => {
  const { app } = setup();
  const auth = await login(app);
  const r = await app.inject({ method: 'PATCH', url: '/api/me', headers: auth, payload: { accent: 'uk' } });
  assert.equal(r.json().user.accent, 'uk');
  const bad = await app.inject({ method: 'PATCH', url: '/api/me', headers: auth, payload: { accent: 'fr' } });
  assert.equal(bad.statusCode, 400);
  const del = await app.inject({ method: 'DELETE', url: '/api/me', headers: auth });
  assert.equal(del.statusCode, 204);
  const after = await app.inject({ method: 'GET', url: '/api/me', headers: auth });
  assert.equal(after.statusCode, 401);
});

test('词表、专项练习与消消乐', async () => {
  const { app, db, setClock } = setup();
  const auth = await login(app);
  const unitId = (await app.inject({ method: 'GET', url: '/api/textbooks', headers: auth })).json()[0].units[0].id;
  const post = (payload: object) => app.inject({
    method: 'POST', url: `/api/units/${unitId}/practice`, headers: auth, payload,
  });

  const lex = (await app.inject({ method: 'GET', url: `/api/units/${unitId}/words`, headers: auth })).json();
  const open = lex.words.filter((w: { unlocked: boolean }) => w.unlocked);
  const locked = lex.words.filter((w: { unlocked: boolean }) => !w.unlocked);
  assert.equal(open.length, 14);
  assert.equal(locked.length, 6);
  assert.equal(locked[0].groupIndex, 1);
  assert.equal(locked[0].meaning, undefined);
  assert.equal(open[0].learned, false);
  const choices = open[0].headwordChoices as string[];
  assert.ok(choices.includes(open[0].headword));
  assert.equal(new Set(choices).size, choices.length);
  assert.ok(choices.length >= 2 && choices.length <= 4);
  assert.ok((open[0].choices as string[]).includes(open[0].meaning));
  const lockedHeads = new Set(locked.map((w: { headword: string }) => w.headword));
  const laterMeanings = (db.prepare('SELECT meaning FROM word WHERE unit_id = ? ORDER BY seq LIMIT 6 OFFSET 14')
    .all(unitId) as { meaning: string }[]).map((r) => r.meaning);
  for (const w of open) {
    for (const c of w.headwordChoices as string[]) assert.equal(lockedHeads.has(c), false);
    for (const c of w.choices as string[]) assert.equal(laterMeanings.includes(c), false);
  }

  // 没学完也可以练当前组；未解锁的组不行；消消乐要等学完
  assert.equal((await post({ mode: 'en2cn', groupIndex: 0, correct: 10, total: 14, wrong: 4, durationMs: 1000 })).statusCode, 200);
  assert.equal((await post({ mode: 'en2cn', groupIndex: 0, correct: 15, total: 14, wrong: 0, durationMs: 1 })).statusCode, 400);
  assert.equal((await post({ mode: 'spell', groupIndex: 1, correct: 1, total: 1, wrong: 0, durationMs: 1 })).statusCode, 403);
  assert.equal((await post({ mode: 'nope', groupIndex: 0, correct: 1, total: 1, wrong: 0, durationMs: 1 })).statusCode, 400);
  assert.equal((await post({ mode: 'link', groupIndex: null, correct: 14, total: 15, wrong: 0, durationMs: 1 })).statusCode, 400);
  const early = await post({ mode: 'match', groupIndex: 0, correct: 14, total: 14, wrong: 0, durationMs: 1, cleared: true });
  assert.equal(early.statusCode, 403);

  await studied(app, auth, unitId);
  await app.inject({ method: 'POST', url: `/api/units/${unitId}/groups/0/complete`, headers: auth });
  const after = (await app.inject({ method: 'GET', url: `/api/units/${unitId}/words`, headers: auth })).json();
  const learned = after.words.filter((w: { learnedToday: boolean }) => w.learnedToday);
  assert.equal(learned.length, 14);
  assert.equal(after.words.filter((w: { unlocked: boolean }) => w.unlocked).length, 20);
  assert.equal(after.words.filter((w: { due: boolean }) => w.due).length, 0);

  const short = await post({ mode: 'match', groupIndex: 0, correct: 13, total: 13, wrong: 1, durationMs: 1, cleared: true });
  assert.equal(short.statusCode, 400);
  const done = await post({ mode: 'match', groupIndex: 0, correct: 14, total: 14, wrong: 3, durationMs: 5000, cleared: true });
  assert.equal(done.statusCode, 200);
  assert.equal(done.json().matchCompleted, true);
  // 再玩一局不重复记完成
  await post({ mode: 'match', groupIndex: 0, correct: 14, total: 14, wrong: 0, durationMs: 1000, cleared: true });
  const groups = (await app.inject({ method: 'GET', url: `/api/units/${unitId}/groups`, headers: auth })).json();
  assert.equal(groups.groups[0].matchCompleted, true);
  assert.equal(groups.groups[1].matchCompleted, false);
  assert.equal((db.prepare("SELECT COUNT(*) AS n FROM module_progress WHERE module = 'match'").get() as { n: number }).n, 1);

  const report = buildReport(db);
  const match = report.practice.find((p) => p.mode === 'match');
  assert.equal(match?.count, 2);
  assert.equal(match?.wrong, 3);
  assert.equal(report.overview.matchCleared, 1);

  setClock('2026-11-20T02:00:00Z');
  const next = (await app.inject({ method: 'GET', url: `/api/units/${unitId}/words`, headers: auth })).json();
  assert.equal(next.words.filter((w: { learnedToday: boolean }) => w.learnedToday).length, 0);
  assert.equal(next.words.filter((w: { due: boolean }) => w.due).length, 14);

  await app.inject({ method: 'DELETE', url: '/api/me', headers: auth });
  assert.equal((db.prepare('SELECT COUNT(*) AS n FROM practice_session').get() as { n: number }).n, 0);
  assert.equal((db.prepare('SELECT COUNT(*) AS n FROM module_progress').get() as { n: number }).n, 0);
});

test('学习计划档位可配，课文跟读只记原创示例句', async () => {
  assert.deepEqual(parsePlanTier('easy', '轻松', undefined, 7, 2), { id: 'easy', label: '轻松', words: 7, lines: 2 });
  assert.throws(() => parsePlanTier('easy', '轻松', 'nope', 7, 2));

  const { app, db } = setup();
  const auth = await login(app);
  const unitId = (await app.inject({ method: 'GET', url: '/api/textbooks', headers: auth })).json()[0].units[0].id;

  let plan = (await app.inject({ method: 'GET', url: '/api/plan', headers: auth })).json();
  assert.equal(plan.tier, 'standard');
  assert.equal(plan.provisional, true);
  assert.equal(plan.today.wordsTarget, 14);
  assert.equal(plan.today.linesTarget, 4);
  assert.equal(plan.today.wordsLearned, 0);

  const easy = await app.inject({ method: 'PATCH', url: '/api/plan', headers: auth, payload: { tier: 'easy' } });
  assert.equal(easy.json().today.wordsTarget, 7);
  assert.equal(easy.json().today.linesTarget, 2);
  assert.equal((await app.inject({ method: 'PATCH', url: '/api/plan', headers: auth, payload: { tier: 'hard' } })).statusCode, 400);

  const passages = (await app.inject({ method: 'GET', url: `/api/units/${unitId}/passages`, headers: auth })).json();
  assert.match(passages.notice, /原创示例/);
  assert.equal(passages.passages.length, 1);
  assert.match(passages.passages[0].note, /非教材原文/);
  assert.equal(passages.passages[0].lines.length, 6);
  assert.equal(passages.passages[0].lines[0].marks, undefined);
  assert.equal(passages.passages[0].lines[0].seq, 1);

  const follow = (seq: number) => app.inject({
    method: 'POST', url: `/api/units/${unitId}/follow`, headers: auth,
    payload: { key: 'sample-u1-demo', seq },
  });
  assert.equal((await follow(1)).statusCode, 200);
  assert.equal((await follow(1)).statusCode, 200);
  assert.equal((await follow(9)).statusCode, 404);
  plan = (await app.inject({ method: 'GET', url: '/api/plan', headers: auth })).json();
  assert.equal(plan.today.linesFollowed, 1);
  assert.equal(plan.tier, 'easy');

  await studied(app, auth, unitId);
  await app.inject({ method: 'POST', url: `/api/units/${unitId}/groups/0/complete`, headers: auth });
  plan = (await app.inject({ method: 'GET', url: '/api/plan', headers: auth })).json();
  assert.equal(plan.today.wordsLearned, 14);

  const wordId = (db.prepare("SELECT id FROM word WHERE key = 's1-curious'").get() as { id: number }).id;
  assert.equal((await app.inject({
    method: 'POST', url: '/api/events', headers: auth,
    payload: { unitId, groupIndex: 0, step: 1, kind: 'read', wordId, durationMs: 1000 },
  })).statusCode, 200);

  await app.inject({ method: 'DELETE', url: '/api/me', headers: auth });
  assert.equal((db.prepare('SELECT COUNT(*) AS n FROM follow_log').get() as { n: number }).n, 0);
});

test('没学过不能直接完成一组', async () => {
  const { app } = setup();
  const auth = await login(app);
  const unitId = (await app.inject({ method: 'GET', url: '/api/textbooks', headers: auth })).json()[0].units[0].id;
  const res = await app.inject({ method: 'POST', url: `/api/units/${unitId}/groups/0/complete`, headers: auth });
  assert.equal(res.statusCode, 403);
  const groups = (await app.inject({ method: 'GET', url: `/api/units/${unitId}/groups`, headers: auth })).json();
  assert.equal(groups.groups[1].unlocked, false);
});

test('重新导入去掉课文后，旧课文删除；说明须标明原创', async () => {
  const db = openDb(':memory:');
  importContent(db, sample);
  assert.equal((db.prepare('SELECT COUNT(*) AS n FROM passage').get() as { n: number }).n, 1);
  const stripped: ContentFile = { ...sample, units: sample.units.map((u) => ({ ...u, passages: undefined })) };
  importContent(db, stripped);
  assert.equal((db.prepare('SELECT COUNT(*) AS n FROM passage').get() as { n: number }).n, 0);
  const bare: ContentFile = {
    textbook: { code: 't', name: 't' },
    units: [{ seq: 1, title: 'U', words: [{ key: 'a', headword: 'cat', meaning: '猫' }],
      passages: [{ key: 'p', title: '课文', lines: [{ en: 'A cat.', cn: '一只猫。' }] }] }],
  };
  assert.ok(validateContent(bare).some((e) => e.includes('原创')));
});

test('课文高亮只标出本组词的实际词形', async () => {
  const { app, db } = setup();
  const auth = await login(app);
  const unitId = (await app.inject({ method: 'GET', url: '/api/textbooks', headers: auth })).json()[0].units[0].id;
  assert.equal((await app.inject({ method: 'GET', url: `/api/units/${unitId}/groups/0/highlights`, headers: auth })).statusCode, 403);

  await studied(app, auth, unitId);
  assert.equal((await app.inject({ method: 'POST', url: `/api/units/${unitId}/groups/0/complete`, headers: auth })).statusCode, 200);
  const body = (await app.inject({ method: 'GET', url: `/api/units/${unitId}/groups/0/highlights`, headers: auth })).json();
  const forms = body.passages.flatMap((p: { lines: { marks: { form: string }[] }[] }) =>
    p.lines.flatMap((l) => l.marks.map((m) => m.form))).sort();
  assert.deepEqual(forms, ['discovered', 'improve', 'memory', 'patient', 'practice']);
  const practices = body.passages[0].lines.find((l: { en: string }) => l.en.includes('practices'));
  assert.equal(practices.marks.length, 0);
  const discovered = body.passages[0].lines.flatMap((l: { marks: { form: string; headword: string; meaning: string; start: number }[] }) => l.marks)
    .find((m: { form: string }) => m.form === 'discovered');
  assert.equal(discovered.headword, 'discover');
  assert.equal(discovered.meaning, '发现');
  assert.equal(discovered.start, 'She discovered a patient way to improve her memory.'.indexOf('discovered'));

  assert.equal((await app.inject({ method: 'GET', url: `/api/units/${unitId}/groups/1/highlights`, headers: auth })).statusCode, 403);
  await studied(app, auth, unitId, 1);
  assert.equal((await app.inject({ method: 'POST', url: `/api/units/${unitId}/groups/1/complete`, headers: auth })).statusCode, 200);
  const g1 = (await app.inject({ method: 'GET', url: `/api/units/${unitId}/groups/1/highlights`, headers: auth })).json();
  const forms1 = g1.passages.flatMap((p: { lines: { marks: { form: string }[] }[] }) =>
    p.lines.flatMap((l) => l.marks.map((m) => m.form)));
  assert.deepEqual(forms1, ['increase']);

  const bad: ContentFile = structuredClone(sample);
  bad.units[0].passages![0].marks = [{ line: 5, wordKey: 's1-discover', form: 'discover' }];
  assert.ok(validateContent(bad).some((e) => e.includes('discover') && e.includes('不在这一句里')));

  assert.ok((db.prepare('SELECT COUNT(*) AS n FROM passage_mark').get() as { n: number }).n >= 6);
  const cleared: ContentFile = structuredClone(sample);
  cleared.units[0].passages![0].marks = [];
  importContent(db, cleared);
  assert.equal((db.prepare('SELECT COUNT(*) AS n FROM passage_mark').get() as { n: number }).n, 0);
});

test('未解锁分组的真题不能作答，也不泄答案', async () => {
  const { app, db } = setup();
  const auth = await login(app);
  const q = db.prepare(
    `SELECT q.id, q.answer, q.analysis FROM question q JOIN word w ON w.id = q.word_id WHERE w.key = 's1-increase'`,
  ).get() as { id: number; answer: string; analysis: string };
  const res = await app.inject({
    method: 'POST', url: `/api/questions/${q.id}/answer`, headers: auth, payload: { answer: 'include' },
  });
  assert.equal(res.statusCode, 403);
  assert.equal(res.json().answer, undefined);
  assert.equal(res.json().analysis, undefined);
  assert.equal(res.body.includes(q.answer), false);
  assert.equal(res.body.includes('增加'), false);
  const wb = (await app.inject({ method: 'GET', url: '/api/wrong-questions', headers: auth })).json();
  assert.equal(wb.questions.length, 0);
});

test('复习和小组练习的干扰项不含未解锁组', async () => {
  const { app, db, setClock } = setup('2026-11-19T02:00:00Z', 7);
  const auth = await login(app);
  const unitId = (await app.inject({ method: 'GET', url: '/api/textbooks', headers: auth })).json()[0].units[0].id;
  // 20 词、每组 7：7+7+6。学完第 0 组后第 2 组（序号 15 起）仍锁着
  await studied(app, auth, unitId);
  await app.inject({ method: 'POST', url: `/api/units/${unitId}/groups/0/complete`, headers: auth });
  const locked = db.prepare('SELECT headword, meaning FROM word ORDER BY seq LIMIT 6 OFFSET 14').all() as
    { headword: string; meaning: string }[];
  assert.equal(locked.length, 6);

  setClock('2026-11-20T02:00:00Z');
  const review = (await app.inject({ method: 'GET', url: '/api/review/today', headers: auth })).json();
  assert.equal(review.words.length, 7);
  for (const w of review.words as { choices: string[]; headwordChoices: string[] }[]) {
    for (const row of locked) {
      assert.equal(w.choices.includes(row.meaning), false, row.meaning);
      assert.equal(w.headwordChoices.includes(row.headword), false, row.headword);
    }
  }

  const tiny = setup('2026-11-19T02:00:00Z', 3);
  const auth2 = await login(tiny.app);
  const unit2 = (await tiny.app.inject({ method: 'GET', url: '/api/textbooks', headers: auth2 })).json()[0].units[0].id;
  const later = tiny.db.prepare('SELECT headword, meaning FROM word ORDER BY seq LIMIT 17 OFFSET 3').all() as
    { headword: string; meaning: string }[];
  const g0 = (await tiny.app.inject({ method: 'GET', url: `/api/units/${unit2}/groups/0`, headers: auth2 })).json();
  assert.equal(g0.words.length, 3);
  for (const w of g0.words as { choices: string[]; headwordChoices: string[] }[]) {
    for (const row of later) {
      assert.equal(w.choices.includes(row.meaning), false, row.meaning);
      assert.equal(w.headwordChoices.includes(row.headword), false, row.headword);
    }
  }
});
