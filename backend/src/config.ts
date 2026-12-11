import 'dotenv/config';
import { z } from 'zod';

const env = z.object({
  PORT: z.coerce.number().int().min(1).max(65535).default(4000),
  DB_HOST: z.string().default('127.0.0.1'),
  DB_PORT: z.coerce.number().int().min(1).max(65535).default(3306),
  DB_NAME: z.string().default('stockflow_enterprise'),
  DB_USER: z.string().default('stockflow_app'),
  DB_PASSWORD_B64: z.string().min(1),
  JWT_SECRET: z.string().min(32),
  FRONTEND_ORIGIN: z.string().default('http://localhost:5173')
}).safeParse(process.env);

if (!env.success) {
  throw new Error('Invalid environment settings: ' + env.error.issues.map(i => i.path.join('.')).join(', '));
}
const password = Buffer.from(env.data.DB_PASSWORD_B64, 'base64').toString('utf8');
if (!password) throw new Error('Database password is missing');
export const config = { ...env.data, password };
