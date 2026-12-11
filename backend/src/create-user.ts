import bcrypt from 'bcryptjs';
import { z } from 'zod';
import { pool, write } from './db.js';

async function main() {
  const email = z.string().trim().email().max(254).parse(process.argv[2]).toLowerCase();
  const role = z.enum(['ADMIN', 'MANAGER', 'VIEWER']).parse(process.argv[3] ?? 'VIEWER');
  const password = process.env.STOCKFLOW_NEW_USER_PASSWORD ?? '';
  if (password.length < 12 || Buffer.byteLength(password, 'utf8') > 72) {
    throw new Error('Use a password of at least 12 characters and at most 72 UTF-8 bytes');
  }
  const hash = await bcrypt.hash(password, 12);
  await write('INSERT INTO app_users (email, password_hash, role) VALUES (?, ?, ?)', [email, hash, role]);
  console.log(`Created ${role} account: ${email}`);
}
main().catch((error: unknown) => {
  const code = (error as { code?: string }).code;
  console.error(code === 'ER_DUP_ENTRY' ? 'That email already exists' : code ?? (error instanceof Error ? error.message : 'User creation failed'));
  process.exitCode = 1;
}).finally(() => pool.end());
