import express, { type ErrorRequestHandler } from 'express';
import cors from 'cors';
import helmet from 'helmet';
import rateLimit from 'express-rate-limit';
import bcrypt from 'bcryptjs';
import { z } from 'zod';
import { config } from './config.js';
import { pool, rows, write } from './db.js';
import { authenticate, allow, route, HttpError, publicUser, tokenFor, type UserRow, type PublicUser } from './auth.js';
import type { RowDataPacket } from 'mysql2/promise';

const app = express();
app.disable('x-powered-by');
app.use(helmet());
app.use(cors({ origin: config.FRONTEND_ORIGIN }));
app.use(express.json({ limit: '100kb' }));
app.use('/api', rateLimit({ windowMs: 60_000, limit: 300, standardHeaders: true, legacyHeaders: false }));
const api = express.Router();
app.use('/api', api);
const id = z.coerce.number().int().positive().max(2147483647);
const qty = z.number().int().positive().max(2147483647);
const money = z.number().min(0).max(9999999999.99).refine(n => Math.abs(n * 100 - Math.round(n * 100)) < 0.001, 'Use at most two decimal places');
const name = (max: number) => z.string().trim().min(1).max(max);
const optionalText = (max: number) => z.string().trim().max(max).nullable().optional();
const edit = allow('ADMIN', 'MANAGER');
const readLimit = (value: unknown) => z.coerce.number().int().min(1).max(500).default(100).parse(value);

api.get('/health', route(async (_req, res) => {
  await rows('SELECT 1 AS ok');
  res.json({ status: 'ok', database: 'connected' });
}));
api.post('/auth/login', rateLimit({ windowMs: 15 * 60_000, limit: 15, standardHeaders: true, legacyHeaders: false, message: { error: 'Too many login attempts' } }), route(async (req, res) => {
  const body = z.object({ email: z.string().trim().email().max(254), password: z.string().min(1).max(200) }).parse(req.body);
  const [user] = await rows<UserRow>('SELECT id, email, role, password_hash FROM app_users WHERE email = ? AND is_active = TRUE', [body.email.toLowerCase()]);
  if (!user || Buffer.byteLength(body.password, 'utf8') > 72 || !(await bcrypt.compare(body.password, user.password_hash))) {
    throw new HttpError(401, 'Incorrect email or password');
  }
  res.json({ token: tokenFor(publicUser(user)), user: publicUser(user) });
}));
api.use(authenticate);
api.get('/auth/me', (_req, res) => { res.json(res.locals.user); });

// Dashboard and reporting
api.get('/dashboard', route(async (_req, res) => {
  const [totals, warehouses, lowStock, orders] = await Promise.all([
    rows(`SELECT (SELECT COUNT(*) FROM products WHERE is_active = TRUE) AS products,
      (SELECT COUNT(*) FROM warehouses) AS warehouses,
      (SELECT COUNT(*) FROM suppliers) AS suppliers,
      (SELECT COALESCE(SUM(quantity), 0) FROM inventory) AS total_units,
      (SELECT COALESCE(SUM(stock_value), 0) FROM v_inventory_details) AS stock_value,
      (SELECT COUNT(*) FROM v_low_stock) AS low_stock_count,
      (SELECT COUNT(*) FROM purchase_orders WHERE status = 'ORDERED') AS open_orders`),
    rows('SELECT * FROM v_warehouse_summary ORDER BY stock_value DESC'),
    rows('SELECT * FROM v_low_stock ORDER BY quantity LIMIT 10'),
    rows('SELECT * FROM v_purchase_order_summary ORDER BY order_id DESC LIMIT 5')
  ]);
  res.json({ totals: totals[0], warehouses, lowStock, recentOrders: orders });
}));
api.get('/reports/rankings', route(async (_req, res) => {
  res.json(await rows(`WITH product_stock AS (
    SELECT p.id, p.sku, p.name AS product, COALESCE(SUM(i.quantity),0) AS total_stock
    FROM products p LEFT JOIN inventory i ON p.id=i.product_id GROUP BY p.id,p.sku,p.name
  ) SELECT *, DENSE_RANK() OVER (ORDER BY total_stock DESC) AS stock_rank FROM product_stock ORDER BY stock_rank,id`));
}));
api.get('/reports/warehouse-values', route(async (_req, res) => {
  res.json(await rows(`SELECT warehouse, stock_value, ROUND(100 * stock_value / NULLIF(SUM(stock_value) OVER (),0),2) AS value_percent FROM v_warehouse_summary ORDER BY stock_value DESC`));
}));
api.get('/reports/supplier-spending', route(async (_req, res) => {
  res.json(await rows(`SELECT po.supplier_id, s.name AS supplier, SUM(poi.quantity * poi.unit_cost) AS total_spent
    FROM purchase_orders po JOIN suppliers s ON s.id=po.supplier_id JOIN purchase_order_items poi ON poi.order_id=po.id
    WHERE po.status='RECEIVED' GROUP BY po.supplier_id,s.name ORDER BY total_spent DESC`));
}));

// Master data
const categorySchema = z.object({ name: name(100), description: optionalText(2000) });
const supplierSchema = z.object({ name: name(150), email: z.string().trim().email().max(150).nullable().optional(), phone: optionalText(30), address: optionalText(2000) });
const warehouseSchema = z.object({ name: name(100), location: name(200) });
api.get('/categories', route(async (_req, res) => { res.json(await rows('SELECT * FROM categories ORDER BY name')); }));
api.post('/categories', edit, route(async (req, res) => {
  const b = categorySchema.parse(req.body);
  const r = await write('INSERT INTO categories (name,description) VALUES (?,?)', [b.name,b.description ?? null]);
  res.status(201).json({ id:r.insertId });
}));
api.put('/categories/:id', edit, route(async (req, res) => {
  const b=categorySchema.parse(req.body);
  const r=await write('UPDATE categories SET name=?,description=? WHERE id=?',[b.name,b.description??null,id.parse(req.params.id)]);
  if (!r.affectedRows) throw new HttpError(404,'Category not found');
  res.json({ message:'Category updated' });
}));
api.get('/suppliers', route(async (_req, res) => { res.json(await rows('SELECT * FROM suppliers ORDER BY name')); }));
api.post('/suppliers', edit, route(async (req, res) => {
  const b=supplierSchema.parse(req.body);
  const r=await write('INSERT INTO suppliers (name,email,phone,address) VALUES (?,?,?,?)',[b.name,b.email??null,b.phone??null,b.address??null]);
  res.status(201).json({ id:r.insertId });
}));
api.put('/suppliers/:id', edit, route(async (req, res) => {
  const b=supplierSchema.parse(req.body);
  const r=await write('UPDATE suppliers SET name=?,email=?,phone=?,address=? WHERE id=?',[b.name,b.email??null,b.phone??null,b.address??null,id.parse(req.params.id)]);
  if (!r.affectedRows) throw new HttpError(404,'Supplier not found');
  res.json({ message:'Supplier updated' });
}));
api.get('/warehouses', route(async (_req, res) => { res.json(await rows('SELECT * FROM v_warehouse_summary ORDER BY warehouse')); }));
api.post('/warehouses', edit, route(async (req, res) => {
  const b=warehouseSchema.parse(req.body);
  const r=await write('INSERT INTO warehouses (name,location) VALUES (?,?)',[b.name,b.location]);
  res.status(201).json({ id:r.insertId });
}));
api.put('/warehouses/:id', edit, route(async (req, res) => {
  const b=warehouseSchema.parse(req.body);
  const r=await write('UPDATE warehouses SET name=?,location=? WHERE id=?',[b.name,b.location,id.parse(req.params.id)]);
  if (!r.affectedRows) throw new HttpError(404,'Warehouse not found');
  res.json({ message:'Warehouse updated' });
}));
const productSchema=z.object({ sku:name(50), name:name(150), description:optionalText(2000), category_id:id, unit_cost:money, selling_price:money, reorder_level:z.number().int().min(0).max(2147483647), is_active:z.boolean().default(true) });
api.get('/products', route(async (req,res)=>{
  const q=z.string().trim().max(150).default('').parse(req.query.q);
  const search=`%${q}%`;
  res.json(await rows(`SELECT p.*,c.name AS category FROM products p JOIN categories c ON c.id=p.category_id WHERE p.name LIKE ? OR p.sku LIKE ? ORDER BY p.id DESC LIMIT ?`,[search,search,readLimit(req.query.limit)]));
}));
api.post('/products',edit,route(async(req,res)=>{
  const b=productSchema.parse(req.body);
  const r=await write('INSERT INTO products (sku,name,description,category_id,unit_cost,selling_price,reorder_level,is_active) VALUES (?,?,?,?,?,?,?,?)',[b.sku,b.name,b.description??null,b.category_id,b.unit_cost,b.selling_price,b.reorder_level,b.is_active]);
  res.status(201).json({id:r.insertId});
}));
api.put('/products/:id',edit,route(async(req,res)=>{
  const b=productSchema.parse(req.body);
  const r=await write('UPDATE products SET sku=?,name=?,description=?,category_id=?,unit_cost=?,selling_price=?,reorder_level=?,is_active=? WHERE id=?',[b.sku,b.name,b.description??null,b.category_id,b.unit_cost,b.selling_price,b.reorder_level,b.is_active,id.parse(req.params.id)]);
  if(!r.affectedRows) throw new HttpError(404,'Product not found');
  res.json({message:'Product updated'});
}));
api.patch('/products/:id/active',edit,route(async(req,res)=>{
  const b=z.object({is_active:z.boolean()}).parse(req.body);
  const r=await write('UPDATE products SET is_active=? WHERE id=?',[b.is_active,id.parse(req.params.id)]);
  if(!r.affectedRows) throw new HttpError(404,'Product not found');
  res.json({message:'Product status updated'});
}));

// Stock changes go through stored procedures.
api.get('/inventory',route(async(req,res)=>{
  const warehouse=req.query.warehouse_id===undefined?null:id.parse(req.query.warehouse_id);
  const product=req.query.product_id===undefined?null:id.parse(req.query.product_id);
  const low=z.enum(['true','false']).default('false').parse(req.query.low_stock);
  res.json(await rows(`SELECT * FROM v_inventory_details WHERE (? IS NULL OR warehouse_id=?) AND (? IS NULL OR product_id=?) AND (?=0 OR quantity<=reorder_level) ORDER BY product,warehouse LIMIT ?`,[warehouse,warehouse,product,product,low==='true'?1:0,readLimit(req.query.limit)]));
}));
api.get('/inventory/adjustments',route(async(req,res)=>{
  res.json(await rows(`SELECT a.*,p.name AS product,w.name AS warehouse,u.email AS actor FROM stock_adjustments a JOIN products p ON p.id=a.product_id JOIN warehouses w ON w.id=a.warehouse_id JOIN app_users u ON u.id=a.user_id ORDER BY a.id DESC LIMIT ?`,[readLimit(req.query.limit)]));
}));
api.post('/inventory/adjustments',edit,route(async(req,res)=>{
  const b=z.object({product_id:id,warehouse_id:id,direction:z.enum(['IN','OUT']),quantity:qty,reason:name(255)}).parse(req.body);
  const user=res.locals.user as PublicUser;
  await pool.execute('CALL adjust_stock(?,?,?,?,?,?)',[b.product_id,b.warehouse_id,b.direction,b.quantity,b.reason,user.id]);
  res.status(201).json({message:'Stock updated'});
}));
api.get('/transfers',route(async(req,res)=>{
  res.json(await rows(`SELECT t.*,p.name AS product,f.name AS source_warehouse,d.name AS destination_warehouse FROM stock_transfers t JOIN products p ON p.id=t.product_id JOIN warehouses f ON f.id=t.from_warehouse JOIN warehouses d ON d.id=t.to_warehouse ORDER BY t.id DESC LIMIT ?`,[readLimit(req.query.limit)]));
}));
api.post('/transfers',edit,route(async(req,res)=>{
  const b=z.object({product_id:id,from_warehouse:id,to_warehouse:id,quantity:qty}).parse(req.body);
  if(b.from_warehouse===b.to_warehouse) throw new HttpError(400,'Choose different warehouses');
  await pool.execute('CALL transfer_stock(?,?,?,?)',[b.product_id,b.from_warehouse,b.to_warehouse,b.quantity]);
  res.status(201).json({message:'Stock transferred'});
}));

// Purchase orders
api.get('/purchase-orders',route(async(req,res)=>{
  const status=z.enum(['DRAFT','ORDERED','RECEIVED','CANCELLED']).optional().parse(req.query.status)??null;
  res.json(await rows('SELECT * FROM v_purchase_order_summary WHERE (? IS NULL OR status=?) ORDER BY order_id DESC LIMIT ?',[status,status,readLimit(req.query.limit)]));
}));
api.get('/purchase-orders/:id',route(async(req,res)=>{
  const key=id.parse(req.params.id);
  const [order]=await rows('SELECT po.*,s.name AS supplier,w.name AS warehouse FROM purchase_orders po JOIN suppliers s ON s.id=po.supplier_id JOIN warehouses w ON w.id=po.warehouse_id WHERE po.id=?',[key]);
  if(!order) throw new HttpError(404,'Order not found');
  const items=await rows('SELECT poi.*,p.name AS product,p.sku FROM purchase_order_items poi JOIN products p ON p.id=poi.product_id WHERE poi.order_id=? ORDER BY p.name',[key]);
  const history=await rows('SELECT * FROM purchase_order_status_history WHERE order_id=? ORDER BY id',[key]);
  res.json({order,items,history});
}));
api.post('/purchase-orders',edit,route(async(req,res)=>{
  const b=z.object({supplier_id:id,warehouse_id:id}).parse(req.body);
  const conn=await pool.getConnection();
  try {
    // OUT variables belong to the connection, not the pool.
    await conn.query('SET @stockflow_order_id = NULL');
    await conn.execute('CALL create_purchase_order(?,?,@stockflow_order_id)',[b.supplier_id,b.warehouse_id]);
    const [result]=await conn.query<RowDataPacket[]>('SELECT @stockflow_order_id AS id');
    res.status(201).json({id:result[0].id});
  } finally { conn.release(); }
}));
api.put('/purchase-orders/:id/items/:productId',edit,route(async(req,res)=>{
  const b=z.object({quantity:qty,unit_cost:money}).parse(req.body);
  await pool.execute('CALL set_purchase_order_item(?,?,?,?)',[id.parse(req.params.id),id.parse(req.params.productId),b.quantity,b.unit_cost]);
  res.json({message:'Order item saved'});
}));
api.post('/purchase-orders/:id/status',edit,route(async(req,res)=>{
  const b=z.object({action:z.enum(['ORDER','RECEIVE','CANCEL'])}).parse(req.body);
  await pool.execute('CALL change_purchase_order_status(?,?)',[id.parse(req.params.id),b.action]);
  res.json({message:'Order status updated'});
}));
api.get('/audit',allow('ADMIN','MANAGER'),route(async(req,res)=>{
  res.json(await rows(`SELECT a.*,p.name AS product,w.name AS warehouse,a.new_quantity-a.old_quantity AS quantity_change FROM inventory_audit a JOIN products p ON p.id=a.product_id JOIN warehouses w ON w.id=a.warehouse_id ORDER BY a.id DESC LIMIT ?`,[readLimit(req.query.limit)]));
}));

app.use((_req,res)=>{res.status(404).json({error:'Route not found'});});
const errorHandler: ErrorRequestHandler = (err,_req,res,next)=>{
  if(res.headersSent) {next(err);return;}
  if(err instanceof HttpError){res.status(err.status).json({error:err.message});return;}
  if(err instanceof z.ZodError){res.status(400).json({error:'Invalid input',details:err.issues.map(i=>({field:i.path.join('.'),message:i.message}))});return;}
  if(err.type==='entity.parse.failed'){res.status(400).json({error:'Invalid JSON'});return;}
  if(err.type==='entity.too.large'){res.status(413).json({error:'Request too large'});return;}
  if(err.code==='ER_SIGNAL_EXCEPTION'){res.status(409).json({error:err.sqlMessage??'Operation rejected'});return;}
  if(['ER_DUP_ENTRY','ER_NO_REFERENCED_ROW_2','ER_ROW_IS_REFERENCED_2','ER_CHECK_CONSTRAINT_VIOLATED','ER_LOCK_DEADLOCK','ER_LOCK_WAIT_TIMEOUT'].includes(err.code)){
    res.status(409).json({error:err.code==='ER_DUP_ENTRY'?'Record already exists':err.code==='ER_LOCK_DEADLOCK'||err.code==='ER_LOCK_WAIT_TIMEOUT'?'Stock is busy; try again':'Operation conflicts with database rules'});return;
  }
  console.error('Request failed:',err.code??err.name??'Unknown error');
  res.status(500).json({error:'Internal server error'});
};
app.use(errorHandler);

async function main(){
  await rows('SELECT 1 AS ok');
  const server=app.listen(config.PORT,'127.0.0.1',()=>console.log(`StockFlow API running at http://127.0.0.1:${config.PORT}/api`));
  const stop=()=>server.close(()=>{void pool.end().finally(()=>process.exit(0));});
  process.once('SIGINT',stop);process.once('SIGTERM',stop);
}
main().catch((err:unknown)=>{console.error('Database connection failed:',(err as {code?:string}).code??'Check .env and MySQL');void pool.end().finally(()=>{process.exitCode=1;});});
