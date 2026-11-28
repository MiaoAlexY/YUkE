// 管理页（/admin）：教研上传 Excel 导入内容、下载模板与现有内容；查看试用数据。
// 用 ADMIN_PASSWORD 环境变量设密码，未设置时整个管理功能关闭。

import type { FastifyInstance, FastifyRequest } from 'fastify';
import { createHash, timingSafeEqual } from 'node:crypto';
import { readFileSync } from 'node:fs';
import { setTimeout as sleep } from 'node:timers/promises';
import type { config as defaultConfig } from './config.ts';
import { exportContent, importContent, planImport, validateContent, type ContentFile } from './content.ts';
import type { DB } from './db.ts';
import { HttpError } from './errors.ts';
import { contentToXlsx, xlsxToContent } from './excel.ts';
import { buildReport, eventsCsv } from './report.ts';

const PAGE = new URL('../admin/index.html', import.meta.url);
const SAMPLE = new URL('../../data/content/sample.json', import.meta.url);
const XLSX_TYPE = 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet';

const digest = (s: string) => createHash('sha256').update(s).digest();

function countContent(c: ContentFile) {
  const words = c.units.flatMap((u) => u.words);
  return {
    units: c.units.length,
    words: words.length,
    sentences: words.reduce((n, w) => n + (w.sentences?.length ?? 0), 0),
    questions: words.reduce((n, w) => n + (w.questions?.length ?? 0), 0),
    approvedExplanations: words.flatMap((w) => w.sentences ?? []).filter((s) => s.explanationStatus === 'approved').length,
  };
}

/** 下载文件名含中文，按 RFC 5987 编码 */
const attachment = (name: string) => `attachment; filename="download.xlsx"; filename*=UTF-8''${encodeURIComponent(name)}`;

export function registerAdmin(app: FastifyInstance, db: DB, cfg: typeof defaultConfig) {
  const expected = cfg.adminPassword ? digest(cfg.adminPassword) : null;

  async function requireAdmin(req: FastifyRequest) {
    if (!expected) throw new HttpError(403, '管理功能未开启：请设置环境变量 ADMIN_PASSWORD 后重启服务');
    const given = req.headers['x-admin-password'];
    if (typeof given !== 'string' || !timingSafeEqual(digest(given), expected)) {
      await sleep(500); // 减慢暴力猜密码
      throw new HttpError(401, '管理密码错误');
    }
  }

  // Excel 文件以原始二进制上传，不走 multipart
  app.addContentTypeParser(['application/octet-stream', XLSX_TYPE], { parseAs: 'buffer', bodyLimit: 20 * 1024 * 1024 },
    (_req, body, done) => done(null, body));

  app.get('/admin', async (_req, reply) => {
    reply.type('text/html; charset=utf-8').send(readFileSync(PAGE, 'utf8'));
  });

  app.get('/api/admin/check', async (req) => {
    await requireAdmin(req);
    return { ok: true };
  });

  app.get('/api/admin/textbooks', async (req) => {
    await requireAdmin(req);
    return db.prepare(
      `SELECT t.code, t.name, t.content_version AS version, COUNT(DISTINCT u.id) AS units,
              COUNT(DISTINCT CASE WHEN w.archived = 0 THEN w.id END) AS words
       FROM textbook t LEFT JOIN unit u ON u.textbook_id = t.id LEFT JOIN word w ON w.unit_id = u.id
       GROUP BY t.id ORDER BY t.id`,
    ).all();
  });

  // 上传 Excel：?dryRun=1 只校验不写库
  app.post('/api/admin/import', async (req) => {
    await requireAdmin(req);
    if (!Buffer.isBuffer(req.body) || req.body.length === 0) throw new HttpError(400, '请上传 .xlsx 文件');
    const { content, errors } = await xlsxToContent(req.body);
    if (content && errors.length === 0) errors.push(...validateContent(content));
    if (!content || errors.length) return { ok: false, errors };
    const dryRun = (req.query as { dryRun?: string }).dryRun === '1';
    const confirm = (req.query as { confirm?: string }).confirm === '1';
    const summary = countContent(content);
    const plan = planImport(db, content);
    if (!dryRun && plan.needsConfirm && !confirm) {
      return { ok: true, imported: false, needsConfirm: true, message: plan.message, plan, textbook: content.textbook, summary, errors: [] };
    }
    if (!dryRun) importContent(db, content);
    return {
      ok: true, imported: !dryRun, needsConfirm: plan.needsConfirm, message: plan.message, plan,
      textbook: content.textbook, summary, errors: [],
    };
  });

  app.get('/api/admin/template.xlsx', async (req, reply) => {
    await requireAdmin(req);
    const sample = JSON.parse(readFileSync(SAMPLE, 'utf8')) as ContentFile;
    reply.type(XLSX_TYPE).header('Content-Disposition', attachment('课屿内容模板.xlsx')).send(await contentToXlsx(sample));
  });

  app.get('/api/admin/export.xlsx', async (req, reply) => {
    await requireAdmin(req);
    const code = String((req.query as { code?: string }).code ?? '');
    const content = exportContent(db, code);
    if (!content) throw new HttpError(404, '教材不存在');
    reply.type(XLSX_TYPE).header('Content-Disposition', attachment(`${content.textbook.name}.xlsx`))
      .send(await contentToXlsx(content));
  });

  app.get('/api/admin/report', async (req) => {
    await requireAdmin(req);
    return buildReport(db);
  });

  app.get('/api/admin/events.csv', async (req, reply) => {
    await requireAdmin(req);
    reply.type('text/csv; charset=utf-8')
      .header('Content-Disposition', `attachment; filename="events.csv"; filename*=UTF-8''${encodeURIComponent('试用埋点.csv')}`)
      .send(eventsCsv(db));
  });
}
