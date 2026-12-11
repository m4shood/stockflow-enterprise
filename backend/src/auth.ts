import type { Request, Response, NextFunction, RequestHandler } from 'express';
import jwt from 'jsonwebtoken';
import type { RowDataPacket } from 'mysql2/promise';
import { config } from './config.js';
import { rows } from './db.js';

export type Role = 'ADMIN' | 'MANAGER' | 'VIEWER';
export interface UserRow extends RowDataPacket {
  id: number;
  email: string;
  role: Role;
  password_hash: string;
}
export type PublicUser = Pick<UserRow, 'id' | 'email' | 'role'>;
export const publicUser = (user: UserRow): PublicUser => ({ id: user.id, email: user.email, role: user.role });

export class HttpError extends Error {
  constructor(public status: number, message: string) { super(message); }
}
export const route = (fn: (req: Request, res: Response, next: NextFunction) => Promise<unknown>): RequestHandler =>
  (req, res, next) => { void fn(req, res, next).catch(next); };

export function tokenFor(user: PublicUser) {
  return jwt.sign({}, config.JWT_SECRET, {
    subject: String(user.id), algorithm: 'HS256', expiresIn: '1h',
    issuer: 'stockflow', audience: 'stockflow-web'
  });
}

export const authenticate = route(async (req, res, next) => {
  const header = req.get('authorization');
  if (!header?.startsWith('Bearer ')) throw new HttpError(401, 'Login required');
  let id: number;
  try {
    const claims = jwt.verify(header.slice(7), config.JWT_SECRET, {
      algorithms: ['HS256'], issuer: 'stockflow', audience: 'stockflow-web'
    });
    if (typeof claims === 'string') throw new Error('Invalid token');
    id = Number(claims.sub);
    if (!Number.isSafeInteger(id) || id <= 0) throw new Error('Invalid token');
  } catch {
    throw new HttpError(401, 'Invalid or expired token');
  }
  const [user] = await rows<UserRow>('SELECT id, email, role FROM app_users WHERE id = ? AND is_active = TRUE', [id]);
  if (!user) throw new HttpError(401, 'Account unavailable');
  res.locals.user = publicUser(user);
  next();
});

export const allow = (...roles: Role[]): RequestHandler => (_req, res, next) => {
  const user = res.locals.user as PublicUser | undefined;
  if (!user || !roles.includes(user.role)) return next(new HttpError(403, 'Permission denied'));
  next();
};
