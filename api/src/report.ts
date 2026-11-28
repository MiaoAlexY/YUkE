// 试用数据统计：回答「一组词学得完吗、要多久、卡在哪一步、哪些词最难」。

import type { DB } from './db.ts';
import { PRACTICE_LABEL } from './domain.ts';

/** 单步用时超过这个值视为离开，不计入平均，求和时按此封顶 */
export const IDLE_MS = 5 * 60 * 1000;

export const KIND_LABEL: Record<string, string> = {
  learn: '学', read: '读', choose: '选', split: '拆', spell: '拼', write: '写', sentence: '课外原句', question: '真题',
};

function median(xs: number[]): number | null {
  if (xs.length === 0) return null;
  const s = [...xs].sort((a, b) => a - b);
  const m = Math.floor(s.length / 2);
  return s.length % 2 ? s[m] : (s[m - 1] + s[m]) / 2;
}

const round1 = (n: number | null) => (n == null ? null : Math.round(n * 10) / 10);

export function buildReport(db: DB) {
  const one = <T>(sql: string, ...p: (string | number)[]) => db.prepare(sql).get(...p) as T;
  const all = <T>(sql: string, ...p: (string | number)[]) => db.prepare(sql).all(...p) as T[];

  const overview = {
    users: one<{ n: number }>('SELECT COUNT(*) AS n FROM app_user').n,
    activeUsers: one<{ n: number }>('SELECT COUNT(DISTINCT user_id) AS n FROM study_event').n,
    startedGroups: one<{ n: number }>(
      `SELECT COUNT(*) AS n FROM (SELECT DISTINCT user_id, unit_id, group_index FROM study_event
       UNION SELECT user_id, unit_id, group_index FROM group_progress)`).n,
    completedGroups: one<{ n: number }>('SELECT COUNT(*) AS n FROM group_progress').n,
    inProgressGroups: one<{ n: number }>('SELECT COUNT(*) AS n FROM group_session').n,
    matchCleared: one<{ n: number }>("SELECT COUNT(*) AS n FROM module_progress WHERE module = 'match'").n,
  };

  // 完成一组的学习时长（分钟）：该组全部步骤用时之和，单步按 IDLE_MS 封顶；重学的组会累加
  const groupMinutes = all<{ ms: number }>(
    `SELECT SUM(MIN(e.duration_ms, ?)) AS ms FROM study_event e
     JOIN group_progress g ON g.user_id = e.user_id AND g.unit_id = e.unit_id AND g.group_index = e.group_index
     GROUP BY e.user_id, e.unit_id, e.group_index`, IDLE_MS,
  ).map((r) => r.ms / 60000);

  const steps = all<{ kind: string; n: number; avg_s: number | null; answered: number; correct: number; idle: number }>(
    `SELECT kind, COUNT(*) AS n,
            AVG(CASE WHEN duration_ms <= ? THEN duration_ms END) / 1000.0 AS avg_s,
            COUNT(correct) AS answered, COALESCE(SUM(correct), 0) AS correct,
            SUM(CASE WHEN duration_ms > ? THEN 1 ELSE 0 END) AS idle
     FROM study_event GROUP BY kind`, IDLE_MS, IDLE_MS,
  );
  const order = Object.keys(KIND_LABEL);
  steps.sort((a, b) => order.indexOf(a.kind) - order.indexOf(b.kind));

  // 没学完就离开的组：停在哪类步骤
  const dropOff = all<{ step: number; step_count: number; unit_id: number; group_index: number; user_id: number }>(
    'SELECT user_id, unit_id, group_index, step, step_count FROM group_session',
  );
  const lastKind = db.prepare(
    `SELECT kind FROM study_event WHERE user_id = ? AND unit_id = ? AND group_index = ? AND step = ?
     ORDER BY id DESC LIMIT 1`,
  );
  const stoppedAfter: Record<string, number> = {};
  for (const s of dropOff) {
    const k = (lastKind.get(s.user_id, s.unit_id, s.group_index, s.step - 1) as { kind: string } | undefined)?.kind ?? 'unknown';
    stoppedAfter[k] = (stoppedAfter[k] ?? 0) + 1;
  }

  const practiceRows = all<{ mode: string; n: number; correct: number; total: number; wrong: number }>(
    `SELECT mode, COUNT(*) AS n, COALESCE(SUM(correct), 0) AS correct, COALESCE(SUM(total), 0) AS total,
            COALESCE(SUM(wrong), 0) AS wrong
     FROM practice_session GROUP BY mode`,
  );
  const practiceOrder = Object.keys(PRACTICE_LABEL);
  practiceRows.sort((a, b) => practiceOrder.indexOf(a.mode) - practiceOrder.indexOf(b.mode));

  const hardWords = all<{ headword: string; meaning: string; answered: number; wrong: number }>(
    `SELECT w.headword, w.meaning, COUNT(e.correct) AS answered, SUM(CASE WHEN e.correct = 0 THEN 1 ELSE 0 END) AS wrong
     FROM study_event e JOIN word w ON w.id = e.word_id WHERE e.correct IS NOT NULL
     GROUP BY w.id HAVING wrong > 0 ORDER BY CAST(wrong AS REAL) / answered DESC, wrong DESC LIMIT 15`,
  );

  const users = all<{ nickname: string; created_at: string; groups: number; ms: number | null; answered: number;
    correct: number | null; last: string | null }>(
    `SELECT u.nickname, u.created_at,
            (SELECT COUNT(*) FROM group_progress g WHERE g.user_id = u.id) AS groups,
            SUM(MIN(e.duration_ms, ?)) AS ms, COUNT(e.correct) AS answered, SUM(e.correct) AS correct,
            MAX(e.created_at) AS last
     FROM app_user u LEFT JOIN study_event e ON e.user_id = u.id GROUP BY u.id ORDER BY last DESC`, IDLE_MS,
  );

  return {
    overview,
    groupMinutes: {
      count: groupMinutes.length,
      median: round1(median(groupMinutes)),
      min: round1(groupMinutes.length ? Math.min(...groupMinutes) : null),
      max: round1(groupMinutes.length ? Math.max(...groupMinutes) : null),
    },
    steps: steps.map((s) => ({
      kind: s.kind, label: KIND_LABEL[s.kind] ?? s.kind, count: s.n, avgSeconds: round1(s.avg_s),
      accuracy: s.answered ? Math.round((s.correct / s.answered) * 100) : null, idleCount: s.idle,
    })),
    stoppedAfter: Object.entries(stoppedAfter).map(([kind, count]) => ({ kind, label: KIND_LABEL[kind] ?? '未知', count })),
    practice: practiceRows.map((p) => ({
      mode: p.mode, label: PRACTICE_LABEL[p.mode] ?? p.mode, count: p.n, wrong: p.wrong,
      accuracy: p.total ? Math.round((p.correct / p.total) * 100) : null,
    })),
    hardWords: hardWords.map((w) => ({ ...w, errorRate: Math.round((w.wrong / w.answered) * 100) })),
    users: users.map((u) => ({
      nickname: u.nickname, createdAt: u.created_at, completedGroups: u.groups,
      minutes: round1((u.ms ?? 0) / 60000),
      accuracy: u.answered ? Math.round(((u.correct ?? 0) / u.answered) * 100) : null, lastActive: u.last,
    })),
  };
}

/** 原始埋点导出为 CSV（带 BOM，Excel 直接打开不乱码） */
export function eventsCsv(db: DB): string {
  const rows = db.prepare(
    `SELECT e.created_at, u.nickname, un.seq AS unit, e.group_index + 1 AS grp, e.step + 1 AS step, e.kind,
            w.headword, e.correct, e.duration_ms
     FROM study_event e JOIN app_user u ON u.id = e.user_id JOIN unit un ON un.id = e.unit_id
     LEFT JOIN word w ON w.id = e.word_id ORDER BY e.id`,
  ).all() as Record<string, string | number | null>[];
  const esc = (v: string | number | null) => {
    let s = v == null ? '' : String(v);
    // 以 = + - @ 开头的单元格会被 Excel 当成公式
    if (/^[=+\-@\t\r]/.test(s)) s = `'${s}`;
    return /[",\n\r]/.test(s) ? `"${s.replace(/"/g, '""')}"` : s;
  };
  const header = '时间,昵称,单元,组,步骤序号,步骤,单词,是否答对,用时(毫秒)';
  const body = rows.map((r) =>
    [r.created_at, r.nickname, r.unit, r.grp, r.step, KIND_LABEL[String(r.kind)] ?? r.kind, r.headword,
      r.correct == null ? '' : r.correct ? '对' : '错', r.duration_ms].map(esc).join(','));
  return '﻿' + [header, ...body].join('\r\n') + '\r\n';
}
