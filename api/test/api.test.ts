import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { DatabaseSync } from 'node:sqlite';
import { ensureArchivedColumns } from '../src/db.ts';
import { buildApp } from '../src/app.ts';
import { exportContent, importContent, planImport, validateContent, type ContentFile } from '../src/content.ts';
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

test('音节切片须与音节段数对齐，学生端只拿到填了的地址', async () => {
  const bad = structuredClone(sample);
  bad.units[0].words[0].syllableAudio = ['https://example.com/only.mp3'];
  assert.ok(validateContent(bad).some((e) => e.includes('音节音频')));
  const notUrl = structuredClone(sample);
  notUrl.units[0].words[0].syllableAudio = ['com.mp3', '', ''];
  assert.ok(validateContent(notUrl).some((e) => e.includes('http')));

  const ok = structuredClone(sample);
  ok.units[0].words[0].syllableAudio = ['https://example.com/cu.mp3', '', 'https://example.com/ous.mp3'];
  assert.deepEqual(validateContent(ok), []);
  const db = openDb(':memory:');
  importContent(db, ok);
  const app = buildApp(db, { ...config, webDir: '/nonexistent' }, () => new Date('2026-11-19T02:00:00Z'));
  const auth = await login(app);
  const unitId = (await app.inject({ method: 'GET', url: '/api/textbooks', headers: auth })).json()[0].units[0].id;
  const group = (await app.inject({ method: 'GET', url: `/api/units/${unitId}/groups/0`, headers: auth })).json();
  assert.deepEqual(group.words[0].syllableAudio, ['https://example.com/cu.mp3', '', 'https://example.com/ous.mp3']);
  assert.equal(group.words[1].syllableAudio, undefined);
});

test('重新导入去掉课文后只下架，说明仍须标明原创', async () => {
  const db = openDb(':memory:');
  importContent(db, sample);
  assert.equal((db.prepare('SELECT COUNT(*) AS n FROM passage').get() as { n: number }).n, 1);
  const linesBefore = (db.prepare('SELECT COUNT(*) AS n FROM passage_line').get() as { n: number }).n;
  const stripped: ContentFile = { ...sample, units: sample.units.map((u) => ({ ...u, passages: undefined })) };
  const plan = planImport(db, stripped);
  assert.match(plan.message, /下架 1 篇旧课文、新增 0 篇新课文/);
  assert.equal(plan.needsConfirm, true);
  importContent(db, stripped);
  assert.equal((db.prepare('SELECT COUNT(*) AS n FROM passage').get() as { n: number }).n, 1);
  assert.equal((db.prepare('SELECT archived FROM passage').get() as { archived: number }).archived, 1);
  assert.equal((db.prepare('SELECT COUNT(*) AS n FROM passage_line').get() as { n: number }).n, linesBefore);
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
  const highlights = () => app.inject({ method: 'GET', url: `/api/units/${unitId}/groups/0/highlights`, headers: auth });
  assert.equal((await highlights()).statusCode, 403);

  await studied(app, auth, unitId);
  assert.equal((await app.inject({ method: 'POST', url: `/api/units/${unitId}/groups/0/complete`, headers: auth })).statusCode, 200);
  const body = (await highlights()).json();
  const formsOf = (payload: { passages: { lines: { en?: string; marks: { form: string }[] }[] }[] }) =>
    payload.passages.flatMap((p) => p.lines.flatMap((l) => l.marks.map((m) => m.form))).sort();
  assert.deepEqual(formsOf(body), ['discovered', 'improve', 'memory', 'patient', 'practice']);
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

  const marksBefore = (db.prepare('SELECT COUNT(*) AS n FROM passage_mark').get() as { n: number }).n;
  db.prepare('UPDATE passage SET archived = 1').run();
  assert.equal((await highlights()).json().passages.length, 0);
  assert.equal((db.prepare('SELECT COUNT(*) AS n FROM passage_mark').get() as { n: number }).n, marksBefore);
  db.prepare('UPDATE passage SET archived = 0').run();
  db.prepare("UPDATE word SET archived = 1 WHERE key = 's1-practice'").run();
  const afterWord = formsOf((await highlights()).json());
  assert.equal(afterWord.includes('practice'), false);
  assert.equal(afterWord.includes('discovered'), true);
  assert.ok((db.prepare("SELECT COUNT(*) AS n FROM passage_mark pm JOIN word w ON w.id = pm.word_id WHERE w.key = 's1-practice'").get() as { n: number }).n >= 1);

  const bad: ContentFile = structuredClone(sample);
  bad.units[0].passages![0].marks = [{ line: 5, wordKey: 's1-discover', form: 'discover' }];
  assert.ok(validateContent(bad).some((e) => e.includes('discover') && e.includes('不在这一句里')));

  assert.ok(marksBefore >= 6);
  const cleared: ContentFile = structuredClone(sample);
  cleared.units[0].passages![0].marks = [];
  importContent(db, cleared);
  assert.equal((db.prepare('SELECT COUNT(*) AS n FROM passage_mark').get() as { n: number }).n, 0);
});

test('旧库补 archived 列，已有行仍算在用', () => {
  const db = new DatabaseSync(':memory:');
  db.exec(`
    CREATE TABLE word (id INTEGER PRIMARY KEY, key TEXT, headword TEXT, meaning TEXT);
    CREATE TABLE sentence (id INTEGER PRIMARY KEY, key TEXT, word_id INTEGER, text TEXT);
    CREATE TABLE question (id INTEGER PRIMARY KEY, key TEXT, word_id INTEGER, type TEXT, stem TEXT, answer TEXT);
    CREATE TABLE passage (id INTEGER PRIMARY KEY, key TEXT, unit_id INTEGER, seq INTEGER, title TEXT);
  `);
  db.prepare('INSERT INTO word (key, headword, meaning) VALUES (?, ?, ?)').run('old', 'cat', '猫');
  ensureArchivedColumns(db);
  assert.equal((db.prepare("SELECT archived FROM word WHERE key = 'old'").get() as { archived: number }).archived, 0);
  ensureArchivedColumns(db);
  for (const table of ['word', 'sentence', 'question', 'passage']) {
    const cols = db.prepare(`PRAGMA table_info(${table})`).all() as { name: string }[];
    assert.ok(cols.some((c) => c.name === 'archived'), table);
  }
});

test('按 key 下架不删除，学生端隐藏，试用记录仍能对上', async () => {
  const db = openDb(':memory:');
  importContent(db, sample);
  const app = buildApp(db, { ...config, webDir: '/nonexistent', adminPassword: 'secret-pw' }, () => new Date('2026-11-19T02:00:00Z'));
  const auth = await login(app);
  const unitId = (await app.inject({ method: 'GET', url: '/api/textbooks', headers: auth })).json()[0].units[0].id;
  const same = planImport(db, sample);
  assert.equal(same.needsConfirm, false);
  assert.match(same.message, /下架 0 个旧词、新增 0 个新词/);

  const word = db.prepare("SELECT id FROM word WHERE key = 's1-curious'").get() as { id: number };
  const question = db.prepare("SELECT id, analysis FROM question WHERE word_id = ?").get(word.id) as { id: number; analysis: string };
  assert.equal((await app.inject({
    method: 'POST', url: '/api/events', headers: auth,
    payload: { unitId, groupIndex: 0, step: 0, kind: 'learn', wordId: word.id, correct: false, durationMs: 10 },
  })).statusCode, 200);
  const userId = (db.prepare('SELECT id FROM app_user').get() as { id: number }).id;
  db.prepare('INSERT INTO user_word (user_id, word_id, learned_at, stage, due_date, wrong_count) VALUES (?, ?, ?, 0, ?, 1)')
    .run(userId, word.id, '2026-11-19T01:00:00.000Z', '2026-11-19');

  const renamed = structuredClone(sample);
  renamed.units[0].words[0] = { ...renamed.units[0].words[0], key: 's1-curious-2' };
  const renamedPlan = planImport(db, renamed);
  assert.deepEqual(renamedPlan.words, { retire: 1, add: 1, restore: 0 });
  assert.match(renamedPlan.message, /下架 1 个旧词、新增 1 个新词/);
  assert.match(renamedPlan.message, /请确认是否继续/);

  const dropped = structuredClone(sample);
  const removed = dropped.units[0].words.shift()!;
  // 被拿掉的词是金句目标词。这一则测的是词下架，金句留在完整样本里，避免校验把整次导入拦住。
  dropped.units[0].quotes = undefined;
  const dropPlan = planImport(db, dropped);
  assert.equal(dropPlan.words.retire, 1);
  assert.equal(dropPlan.words.add, 0);
  assert.equal(dropPlan.sentences.retire, removed.sentences?.length ?? 0);
  assert.equal(dropPlan.questions.retire, removed.questions?.length ?? 0);
  importContent(db, dropped);

  assert.equal((db.prepare('SELECT COUNT(*) AS n FROM word').get() as { n: number }).n, 20);
  assert.equal((db.prepare("SELECT archived FROM word WHERE key = 's1-curious'").get() as { archived: number }).archived, 1);
  assert.equal((db.prepare('SELECT COUNT(*) AS n FROM study_event WHERE word_id = ?').get(word.id) as { n: number }).n, 1);
  const books = (await app.inject({ method: 'GET', url: '/api/textbooks', headers: auth })).json();
  assert.equal(books[0].units[0].wordCount, 19);
  const groups = (await app.inject({ method: 'GET', url: `/api/units/${unitId}/groups`, headers: auth })).json();
  assert.equal(groups.groups[0].preview.includes('curious'), false);
  const review = (await app.inject({ method: 'GET', url: '/api/review/today', headers: auth })).json();
  assert.equal(review.words.some((w: { headword: string }) => w.headword === 'curious'), false);
  const answer = await app.inject({
    method: 'POST', url: `/api/questions/${question.id}/answer`, headers: auth, payload: { answer: 'x' },
  });
  assert.equal(answer.statusCode, 404);
  assert.equal(answer.body.includes(question.analysis), false);
  const report = (await app.inject({ method: 'GET', url: '/api/admin/report', headers: { 'x-admin-password': 'secret-pw' } })).json();
  assert.equal(report.hardWords.some((w: { headword: string }) => w.headword === 'curious'), true);
  const csv = await app.inject({ method: 'GET', url: '/api/admin/events.csv', headers: { 'x-admin-password': 'secret-pw' } });
  assert.equal(csv.body.includes('curious'), true);
  const exported = exportContent(db, 'sample');
  assert.equal(exported!.units[0].words.some((w) => w.key === 's1-curious'), false);

  const noPassage: ContentFile = { ...dropped, units: dropped.units.map((u) => ({ ...u, passages: undefined })) };
  importContent(db, noPassage);
  const passages = (await app.inject({ method: 'GET', url: `/api/units/${unitId}/passages`, headers: auth })).json();
  assert.equal(passages.passages.length, 0);
  assert.equal((db.prepare('SELECT COUNT(*) AS n FROM passage').get() as { n: number }).n, 1);
  assert.equal((await app.inject({
    method: 'POST', url: `/api/units/${unitId}/follow`, headers: auth,
    payload: { key: 'sample-u1-demo', seq: 1 },
  })).statusCode, 404);

  const back = planImport(db, sample);
  assert.equal(back.words.restore, 1);
  assert.equal(back.words.add, 0);
  assert.equal(back.passages.restore, 1);
  assert.equal(back.needsConfirm, false);
  importContent(db, sample);
  assert.equal((db.prepare("SELECT id, archived FROM word WHERE key = 's1-curious'").get() as { id: number; archived: number }).id, word.id);
  assert.equal((db.prepare("SELECT archived FROM word WHERE key = 's1-curious'").get() as { archived: number }).archived, 0);
  assert.equal((await app.inject({ method: 'GET', url: `/api/units/${unitId}/passages`, headers: auth })).json().passages.length, 1);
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

test('金句闯关：学完一组才能进，三关和降级都标暂定，不解锁、不发学币', async () => {
  const few: ContentFile = structuredClone(sample);
  few.units[0].quotes = few.units[0].quotes!.slice(0, 2);
  assert.ok(validateContent(few).some((e) => e.includes('3–5')));
  const bare: ContentFile = structuredClone(sample);
  bare.units[0].quotes![0] = { ...bare.units[0].quotes![0], note: '示例' };
  assert.ok(validateContent(bare).some((e) => e.includes('原创')));
  const inflected: ContentFile = structuredClone(sample);
  delete inflected.units[0].quotes![0].words;
  assert.ok(validateContent(inflected).some((e) => e.includes('discovered')));

  const { app, db } = setup();
  const auth = await login(app);
  const unitId = (await app.inject({ method: 'GET', url: '/api/textbooks', headers: auth })).json()[0].units[0].id;
  const locked = await app.inject({ method: 'GET', url: `/api/units/${unitId}/quotes`, headers: auth });
  assert.equal(locked.statusCode, 403);

  await studied(app, auth, unitId);
  assert.equal((await app.inject({ method: 'POST', url: `/api/units/${unitId}/groups/0/complete`, headers: auth })).statusCode, 200);
  const opened = await app.inject({ method: 'GET', url: `/api/units/${unitId}/quotes`, headers: auth });
  assert.equal(opened.statusCode, 200);
  const body = opened.json();
  assert.equal(body.provisional, true);
  assert.equal(body.official, false);
  assert.match(body.notice, /不是教材原文/);
  assert.match(body.notice, /暂代/);
  assert.match(body.unlockNote, /不发学币/);
  assert.match(body.unlockNote, /模块四/);
  assert.equal(body.quotes.length, 4);
  assert.equal(body.progress.length, 0);
  assert.equal(body.quotes[0].text.includes('[['), true);
  assert.equal(body.quotes[0].plain.includes('[['), false);
  assert.match(body.quotes[0].note, /非教材原文/);
  const modulesBefore = (db.prepare('SELECT COUNT(*) AS n FROM module_progress').get() as { n: number }).n;

  const post = (key: string, payload: Record<string, unknown>) => app.inject({
    method: 'POST', url: `/api/units/${unitId}/quotes/${key}`, headers: auth, payload,
  });
  const q1 = 'sample-u1-q1';
  const plain = 'She discovered a patient way to improve her memory.';
  const blanks = ['discovered', 'patient', 'improve', 'memory'];

  const audio = await post(q1, { stage: 'shadow', audio: 'abc', localScore: 90 });
  assert.equal(audio.statusCode, 400);
  assert.match(audio.json().error, /不上传/);

  const low = await post(q1, { stage: 'shadow', localScore: 40 });
  assert.equal(low.statusCode, 200);
  assert.equal(low.json().advance, false);
  assert.equal(low.json().outcome, 'retry');
  assert.equal(low.json().message, '再试一次');
  assert.equal(low.json().coins, null);
  assert.equal(low.json().unlocksModule4, false);
  assert.equal((db.prepare('SELECT COUNT(*) AS n FROM quote_attempt').get() as { n: number }).n, 0);

  const mid = await post(q1, { stage: 'shadow', localScore: 70 });
  assert.equal(mid.json().outcome, 'choose');
  assert.equal(mid.json().advance, false);
  assert.match(mid.json().message, /先过/);

  const skipped = await post(q1, { stage: 'shadow', localScore: 70, midChoice: 'skip' });
  assert.equal(skipped.json().advance, true);
  assert.equal(skipped.json().outcome, 'provisional_skip');
  assert.equal(skipped.json().provisional, true);
  assert.equal(skipped.json().official, false);
  assert.equal(skipped.json().coins, null);
  assert.equal(skipped.json().scoreSource, 'local-energy');

  assert.equal((await post(q1, { stage: 'recite', text: plain })).statusCode, 409);

  const wrongBlank = await post(q1, { stage: 'cloze', blanks: ['discover', 'patient', 'improve', 'memory'] });
  assert.equal(wrongBlank.json().advance, false);
  assert.equal(wrongBlank.json().outcome, 'text_wrong');
  const cloze = await post(q1, { stage: 'cloze', blanks });
  assert.equal(cloze.json().advance, true);
  assert.equal(cloze.json().outcome, 'text_ok');
  assert.match(cloze.json().message, /打字比对/);
  assert.equal(cloze.json().scoreSource, null);

  const wrongLine = await post(q1, { stage: 'recite', text: 'hello' });
  assert.equal(wrongLine.json().advance, false);
  const recited = await post(q1, { stage: 'recite', text: `  ${plain.toUpperCase()} ` });
  assert.equal(recited.json().advance, true);
  assert.equal(recited.json().outcome, 'text_ok');
  assert.match(recited.json().message, /原句打对了/);

  const q2 = 'sample-u1-q2';
  const high = await post(q2, { stage: 'shadow', localScore: 90 });
  assert.equal(high.json().outcome, 'provisional_high');
  assert.match(high.json().message, /通关成功/);
  assert.match(high.json().message, /不发学币/);
  assert.equal(high.json().unlocksModule4, false);

  const q3 = 'sample-u1-q3';
  const degraded = await post(q3, {
    stage: 'shadow', degraded: true, localScore: 99,
    blanks: ['curious', 'notice', 'secret', 'journey'],
  });
  assert.equal(degraded.json().advance, true);
  assert.equal(degraded.json().outcome, 'degraded');
  assert.match(degraded.json().message, /降级完成/);
  assert.match(degraded.json().message, /暂定/);
  const row = db.prepare(
    `SELECT a.outcome, a.degraded, a.provisional FROM quote_attempt a JOIN quote q ON q.id = a.quote_id
     WHERE q.key = ? AND a.stage = 'shadow'`,
  ).get(q3) as { outcome: string; degraded: number; provisional: number };
  assert.equal(row.outcome, 'degraded');
  assert.equal(row.degraded, 1);
  assert.equal(row.provisional, 1);
  assert.equal((db.prepare('SELECT COUNT(*) AS n FROM module_progress').get() as { n: number }).n, modulesBefore);

  const again = (await app.inject({ method: 'GET', url: `/api/units/${unitId}/quotes`, headers: auth })).json();
  const done = new Set(again.progress.map((p: { key: string; stage: string }) => `${p.key}/${p.stage}`));
  assert.equal(done.has(`${q1}/shadow`), true);
  assert.equal(done.has(`${q1}/cloze`), true);
  assert.equal(done.has(`${q1}/recite`), true);
  assert.equal(done.has(`${q3}/shadow`), true);
});

test('课本短句：打开单元就能练，三种练法都按模糊匹配，旧文件没有这批句子也能导入', async () => {
  const bare: ContentFile = structuredClone(sample);
  bare.units[0].shortSentences![0] = { ...bare.units[0].shortSentences![0], note: '示例' };
  assert.deepEqual(validateContent(bare), []);
  const noNote: ContentFile = structuredClone(sample);
  delete noNote.units[0].shortSentences![0].note;
  assert.deepEqual(validateContent(noNote), []);
  const passageBare: ContentFile = structuredClone(sample);
  passageBare.units[0].passages![0] = { ...passageBare.units[0].passages![0], note: '示例' };
  assert.ok(validateContent(passageBare).some((e) => e.includes('原创')));
  const quoteBare: ContentFile = structuredClone(sample);
  quoteBare.units[0].quotes![0] = { ...quoteBare.units[0].quotes![0], note: '示例' };
  assert.ok(validateContent(quoteBare).some((e) => e.includes('原创')));
  const noBlank: ContentFile = structuredClone(sample);
  noBlank.units[0].shortSentences![0] = { ...noBlank.units[0].shortSentences![0], text: 'Please listen.' };
  assert.ok(validateContent(noBlank).some((e) => e.includes('挖空')));

  const old: ContentFile = structuredClone(sample);
  old.units[0].shortSentences = undefined;
  assert.deepEqual(validateContent(old), []);

  const { app } = setup();
  const auth = await login(app);
  const unitId = (await app.inject({ method: 'GET', url: '/api/textbooks', headers: auth })).json()[0].units[0].id;
  const opened = await app.inject({ method: 'GET', url: `/api/units/${unitId}/short-sentences`, headers: auth });
  assert.equal(opened.statusCode, 200);
  const body = opened.json();
  assert.match(body.notice, /当前导入的内容/);
  assert.match(body.notice, /纸笔听写/);
  assert.match(body.unlockNote, /还待确认/);
  assert.equal(body.sentences.length, 4);
  assert.equal(body.sentences[0].text.includes('[['), true);
  assert.equal(body.sentences[0].plain.includes('[['), false);
  assert.match(body.sentences[0].note, /非教材原文/);

  const key = body.sentences[0].key as string;
  const plain = body.sentences[0].plain as string;
  const post = (payload: Record<string, unknown>) => app.inject({
    method: 'POST', url: `/api/units/${unitId}/short-sentences/${key}`, headers: auth, payload,
  });
  const dictation = await post({ mode: 'dictation', text: `  ${plain.toUpperCase()} ` });
  assert.equal(dictation.statusCode, 200);
  assert.equal(dictation.json().correct, true);
  const translate = await post({ mode: 'translate', text: plain.toLowerCase() });
  assert.equal(translate.json().correct, true);
  const cloze = await post({ mode: 'cloze', blanks: ['Listen'] });
  assert.equal(cloze.json().correct, true);
  const wrong = await post({ mode: 'dictation', text: 'hello' });
  assert.equal(wrong.json().correct, false);
  assert.equal(wrong.json().expected, plain);
  assert.equal((await post({ mode: 'spell', text: plain })).statusCode, 400);

  const quotes = await app.inject({ method: 'GET', url: `/api/units/${unitId}/quotes`, headers: auth });
  assert.equal(quotes.statusCode, 403);
  const passages = await app.inject({ method: 'GET', url: `/api/units/${unitId}/passages`, headers: auth });
  assert.equal(passages.statusCode, 200);
});

test('重新导入去掉课本短句后只下架', async () => {
  const db = openDb(':memory:');
  importContent(db, sample);
  assert.equal((db.prepare('SELECT COUNT(*) AS n FROM short_sentence').get() as { n: number }).n, 4);
  const stripped: ContentFile = { ...sample, units: sample.units.map((u) => ({ ...u, shortSentences: undefined })) };
  const plan = planImport(db, stripped);
  assert.match(plan.message, /下架 4 条旧课本短句、新增 0 条新课本短句/);
  importContent(db, stripped);
  assert.equal((db.prepare('SELECT COUNT(*) AS n FROM short_sentence').get() as { n: number }).n, 4);
  assert.equal((db.prepare('SELECT archived FROM short_sentence').get() as { archived: number }).archived, 1);
});
