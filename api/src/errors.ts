export class HttpError extends Error {
  statusCode: number;
  constructor(statusCode: number, message: string) {
    super(message);
    this.statusCode = statusCode;
  }
}

export function intParam(v: unknown, name: string): number {
  const n = Number(v);
  if (v === null || v === '' || !Number.isInteger(n) || n < 0) throw new HttpError(400, `${name} 无效`);
  return n;
}
