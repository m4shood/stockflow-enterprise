import mysql, { type RowDataPacket, type ResultSetHeader } from 'mysql2/promise';
import { config } from './config.js';

export const pool = mysql.createPool({
  host: config.DB_HOST,
  port: config.DB_PORT,
  database: config.DB_NAME,
  user: config.DB_USER,
  password: config.password,
  allowPublicKeyRetrieval: config.DB_HOST === '127.0.0.1',
  connectionLimit: 10,
  waitForConnections: true,
  queueLimit: 50,
  supportBigNumbers: true,
  bigNumberStrings: true
});

type Value = string | number | boolean | null;
export async function rows<T extends RowDataPacket = RowDataPacket>(sql: string, values: Value[] = []) {
  const [result] = await pool.execute<T[]>(sql, values);
  return result;
}
export async function write(sql: string, values: Value[] = []) {
  const [result] = await pool.execute<ResultSetHeader>(sql, values);
  return result;
}
