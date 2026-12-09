'use strict';
/*
 * iCloudStore backend - Node.js thuần, không cần cài thêm package.
 * Chạy:  node server.js
 * Admin: đặt ADMIN_EMAIL và ADMIN_PASSWORD trước khi chạy lần đầu
 *        (nếu không, hệ thống tự tạo admin và in mật khẩu ra màn hình 1 lần).
 */
const http = require('http');
const fs = require('fs');
const path = require('path');
const crypto = require('crypto');

const PORT = Number(process.env.PORT) || 3000;
const TRUST_PROXY = process.env.TRUST_PROXY === '1';
const DATA = path.join(__dirname, 'data');
const REC = path.join(DATA, 'receipts');
const DBF = path.join(DATA, 'db.json');
const PRICE = 35000;
const SESSION_MS = 7 * 24 * 3600 * 1000;
const RESET_MS = 30 * 60 * 1000;
const MAX_BODY = 5 * 1024 * 1024;
const MAX_IMG = 3 * 1000 * 1000;

fs.mkdirSync(REC, { recursive: true });

/* ---------- Database (file JSON) ---------- */
let db = { users: [], orders: [], sessions: [] };
try { db = Object.assign(db, JSON.parse(fs.readFileSync(DBF, 'utf8'))); } catch (e) {}
function save() {
  const tmp = DBF + '.tmp';
  fs.writeFileSync(tmp, JSON.stringify(db));
  fs.renameSync(tmp, DBF);
}

/* ---------- Tiện ích ---------- */
const rid = () => crypto.randomBytes(8).toString('hex');
const sha = s => crypto.createHash('sha256').update(String(s)).digest('hex');
function hashPw(p) {
  const salt = crypto.randomBytes(16);
  return salt.toString('hex') + ':' + crypto.scryptSync(p, salt, 64).toString('hex');
}
function checkPw(p, stored) {
  const [s, h] = String(stored).split(':');
  const x = crypto.scryptSync(p, Buffer.from(s, 'hex'), 64);
  return crypto.timingSafeEqual(x, Buffer.from(h, 'hex'));
}
const DUMMY = hashPw('dummy-password');
const EMAIL_RE = /^[^\s@]{1,64}@[^\s@]+\.[^\s@]{2,}$/;
const clean = s => String(s ?? '').trim();

/* Giới hạn số lần thử (chống dò mật khẩu) */
const hits = new Map();
function limited(key, max, windowMs) {
  const now = Date.now();
  const arr = (hits.get(key) || []).filter(t => now - t < windowMs);
  if (arr.length >= max) { hits.set(key, arr); return true; }
  arr.push(now); hits.set(key, arr);
  return false;
}
setInterval(() => { const n = Date.now(); for (const [k, v] of hits) if (!v.some(t => n - t < 3600e3)) hits.delete(k); }, 600e3).unref();

class HttpError extends Error { constructor(status, msg) { super(msg); this.status = status; } }
const fail = (status, msg) => { throw new HttpError(status, msg); };

function ipOf(req) {
  if (TRUST_PROXY) return String(req.headers['x-forwarded-for'] || '').split(',')[0].trim() || req.socket.remoteAddress;
  return req.socket.remoteAddress;
}
function parseCookies(req) {
  const out = {};
  String(req.headers.cookie || '').split(';').forEach(p => {
    const i = p.indexOf('='); if (i > 0) out[p.slice(0, i).trim()] = decodeURIComponent(p.slice(i + 1).trim());
  });
  return out;
}
function setCookie(req, res, value, maxAgeSec) {
  const secure = (req.headers['x-forwarded-proto'] === 'https' || req.socket.encrypted) ? '; Secure' : '';
  res.setHeader('Set-Cookie', `sid=${value}; HttpOnly; SameSite=Lax; Path=/; Max-Age=${maxAgeSec}${secure}`);
}
function send(res, status, obj) {
  const body = JSON.stringify(obj);
  res.writeHead(status, { 'Content-Type': 'application/json; charset=utf-8', 'Cache-Control': 'no-store' });
  res.end(body);
}
function readBody(req) {
  return new Promise((resolve, reject) => {
    let size = 0; const chunks = [];
    req.on('data', c => {
      size += c.length;
      if (size > MAX_BODY) { reject(new HttpError(413, 'Dữ liệu gửi lên quá lớn')); req.destroy(); return; }
      chunks.push(c);
    });
    req.on('end', () => {
      if (!chunks.length) return resolve({});
      try { resolve(JSON.parse(Buffer.concat(chunks).toString('utf8'))); }
      catch (e) { reject(new HttpError(400, 'Dữ liệu không hợp lệ')); }
    });
    req.on('error', reject);
  });
}

/* ---------- Phiên đăng nhập ---------- */
function currentUser(req) {
  const tok = parseCookies(req).sid; if (!tok) return null;
  const h = sha(tok), now = Date.now();
  const s = db.sessions.find(x => x.h === h && x.exp > now);
  return s ? db.users.find(u => u.id === s.uid) || null : null;
}
function startSession(req, res, user) {
  const tok = crypto.randomBytes(32).toString('hex');
  db.sessions = db.sessions.filter(s => s.exp > Date.now());
  db.sessions.push({ h: sha(tok), uid: user.id, exp: Date.now() + SESSION_MS });
  save();
  setCookie(req, res, tok, SESSION_MS / 1000);
}
const pubUser = u => ({ id: u.id, name: u.name, email: u.email, role: u.role });
const needLogin = req => currentUser(req) || fail(401, 'Vui lòng đăng nhập');
const needAdmin = req => { const u = needLogin(req); if (u.role !== 'admin') fail(403, 'Không có quyền truy cập'); return u; };
const pubOrder = o => ({ id: o.id, code: o.code, amount: o.amount, status: o.status, note: o.note || '', receipt: !!o.receipt, created: o.created, updated: o.updated });

function newOrderCode() {
  const A = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
  for (;;) {
    let c = 'IC';
    for (let i = 0; i < 6; i++) c += A[crypto.randomInt(A.length)];
    if (!db.orders.some(o => o.code === c)) return c;
  }
}

/* ---------- Admin mặc định ---------- */
function ensureAdmin() {
  /* Admin mặc định (có thể ghi đè bằng biến môi trường ADMIN_EMAIL / ADMIN_PASSWORD) */
  const email = clean(process.env.ADMIN_EMAIL || 'nguyentiendung162005@gmail.com').toLowerCase();
  const pw = process.env.ADMIN_PASSWORD || 'Dung162005@@';
  if (email && pw) {
    if (pw.length < 8) { console.error('ADMIN_PASSWORD phải từ 8 ký tự'); process.exit(1); }
    const u = db.users.find(x => x.email === email);
    if (u) { if (u.role !== 'admin') { u.role = 'admin'; save(); console.log('Đã nâng quyền Admin cho', email); } }
    else {
      db.users.push({ id: rid(), name: 'Admin', email, pass: hashPw(pw), role: 'admin', created: Date.now() });
      save(); console.log('Đã tạo tài khoản Admin:', email);
    }
    return;
  }
  if (!db.users.some(u => u.role === 'admin')) {
    const gen = crypto.randomBytes(9).toString('base64url');
    db.users.push({ id: rid(), name: 'Admin', email: 'admin@icloudstore.local', pass: hashPw(gen), role: 'admin', created: Date.now() });
    save();
    console.log('==========================================================');
    console.log(' Đã tạo Admin mặc định (chỉ hiển thị 1 lần, hãy ghi lại):');
    console.log('   Email   : admin@icloudstore.local');
    console.log('   Mật khẩu: ' + gen);
    console.log(' Hoặc đặt ADMIN_EMAIL / ADMIN_PASSWORD để dùng email riêng.');
    console.log('==========================================================');
  }
}

/* ---------- API ---------- */
const MIME = { png: 'image/png', jpg: 'image/jpeg', webp: 'image/webp' };
function detectImage(buf) {
  if (buf.length > 12 && buf.slice(0, 8).equals(Buffer.from([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a]))) return 'png';
  if (buf.length > 3 && buf[0] === 0xff && buf[1] === 0xd8 && buf[2] === 0xff) return 'jpg';
  if (buf.length > 12 && buf.slice(0, 4).toString() === 'RIFF' && buf.slice(8, 12).toString() === 'WEBP') return 'webp';
  return null;
}

async function api(req, res, url) {
  const m = req.method, p = url.pathname, ip = ipOf(req);

  if (m === 'POST') {
    if (!String(req.headers['content-type'] || '').startsWith('application/json')) fail(415, 'Định dạng không hợp lệ');
    const o = req.headers.origin;
    if (o) { try { if (new URL(o).host !== req.headers.host) fail(403, 'Yêu cầu bị từ chối'); } catch (e) { fail(403, 'Yêu cầu bị từ chối'); } }
  }

  if (m === 'GET' && p === '/api/me') {
    const u = currentUser(req);
    return send(res, 200, { user: u ? pubUser(u) : null });
  }

  if (m === 'POST' && p === '/api/register') {
    if (limited('reg:' + ip, 10, 3600e3)) fail(429, 'Bạn thao tác quá nhiều, vui lòng thử lại sau');
    const b = await readBody(req);
    const name = clean(b.name).slice(0, 80), email = clean(b.email).toLowerCase(), pw = String(b.password ?? '');
    if (!name || !email || !pw) fail(400, 'Vui lòng điền đầy đủ thông tin');
    if (!EMAIL_RE.test(email) || email.length > 120) fail(400, 'Địa chỉ email không hợp lệ');
    if (pw.length < 8) fail(400, 'Mật khẩu tối thiểu 8 ký tự');
    if (pw.length > 200) fail(400, 'Mật khẩu quá dài');
    if (db.users.some(u => u.email === email)) fail(409, 'Email này đã được đăng ký');
    const u = { id: rid(), name, email, pass: hashPw(pw), role: 'customer', created: Date.now() };
    db.users.push(u); save();
    startSession(req, res, u);
    return send(res, 200, { user: pubUser(u) });
  }

  if (m === 'POST' && p === '/api/login') {
    const b = await readBody(req);
    const email = clean(b.email).toLowerCase(), pw = String(b.password ?? '');
    if (limited('login:' + ip, 15, 15 * 60e3) || limited('loginE:' + email, 8, 15 * 60e3)) fail(429, 'Đăng nhập sai quá nhiều lần, vui lòng thử lại sau 15 phút');
    const u = db.users.find(x => x.email === email);
    let ok = false;
    try { ok = checkPw(pw.slice(0, 200), u ? u.pass : DUMMY) && !!u; } catch (e) {}
    if (!ok) fail(401, 'Email hoặc mật khẩu không đúng');
    startSession(req, res, u);
    return send(res, 200, { user: pubUser(u) });
  }

  /* Đăng nhập riêng cho Admin: tài khoản khách không vào được */
  if (m === 'POST' && p === '/api/admin/login') {
    const b = await readBody(req);
    const email = clean(b.email).toLowerCase(), pw = String(b.password ?? '');
    if (limited('alogin:' + ip, 10, 15 * 60e3) || limited('aloginE:' + email, 6, 15 * 60e3)) fail(429, 'Đăng nhập sai quá nhiều lần, vui lòng thử lại sau 15 phút');
    const u = db.users.find(x => x.email === email);
    let ok = false;
    try { ok = checkPw(pw.slice(0, 200), u ? u.pass : DUMMY) && !!u && u.role === 'admin'; } catch (e) {}
    if (!ok) fail(401, 'Sai thông tin đăng nhập Admin');
    startSession(req, res, u);
    return send(res, 200, { user: pubUser(u) });
  }

  if (m === 'POST' && p === '/api/logout') {
    const tok = parseCookies(req).sid;
    if (tok) { const h = sha(tok); db.sessions = db.sessions.filter(s => s.h !== h); save(); }
    setCookie(req, res, '', 0);
    return send(res, 200, { ok: true });
  }

  /* Quên mật khẩu: không tiết lộ email có tồn tại hay không */
  if (m === 'POST' && p === '/api/forgot') {
    if (limited('forgot:' + ip, 8, 3600e3)) fail(429, 'Bạn thao tác quá nhiều, vui lòng thử lại sau');
    const b = await readBody(req);
    const u = db.users.find(x => x.email === clean(b.email).toLowerCase());
    if (u && u.role !== 'admin') { u.resetRequested = Date.now(); save(); }
    return send(res, 200, { ok: true });
  }

  if (m === 'POST' && p === '/api/reset') {
    const b = await readBody(req);
    const email = clean(b.email).toLowerCase(), code = clean(b.code), pw = String(b.password ?? '');
    if (limited('reset:' + ip, 10, 3600e3)) fail(429, 'Bạn thao tác quá nhiều, vui lòng thử lại sau');
    if (pw.length < 8) fail(400, 'Mật khẩu mới tối thiểu 8 ký tự');
    if (pw.length > 200) fail(400, 'Mật khẩu quá dài');
    const u = db.users.find(x => x.email === email);
    const bad = () => fail(400, 'Mã đặt lại không đúng hoặc đã hết hạn');
    if (!u || !u.resetHash || u.resetExp < Date.now()) bad();
    if ((u.resetTries = (u.resetTries || 0) + 1) > 5) { u.resetHash = null; save(); bad(); }
    const a = Buffer.from(sha(code)), c = Buffer.from(u.resetHash);
    if (!(a.length === c.length && crypto.timingSafeEqual(a, c))) { save(); bad(); }
    u.pass = hashPw(pw); u.resetHash = null; u.resetExp = 0; u.resetTries = 0; u.resetRequested = 0;
    db.sessions = db.sessions.filter(s => s.uid !== u.id);
    save();
    return send(res, 200, { ok: true });
  }

  /* ----- Đơn hàng của khách ----- */
  if (m === 'GET' && p === '/api/orders') {
    const u = needLogin(req);
    const list = db.orders.filter(o => o.userId === u.id).sort((a, b) => b.created - a.created).map(pubOrder);
    return send(res, 200, { orders: list });
  }

  if (m === 'POST' && p === '/api/orders') {
    const u = needLogin(req);
    await readBody(req);
    const mine = db.orders.filter(o => o.userId === u.id);
    let o = mine.filter(x => x.status === 'pending' && !x.receipt).sort((a, b) => b.created - a.created)[0];
    if (!o) {
      if (mine.filter(x => x.status === 'pending' || x.status === 'submitted').length >= 5) fail(429, 'Bạn có quá nhiều đơn chưa hoàn tất');
      const now = Date.now();
      o = { id: rid(), code: newOrderCode(), userId: u.id, amount: PRICE, status: 'pending', note: '', receipt: null, created: now, updated: now };
      db.orders.push(o); save();
    }
    return send(res, 200, { order: pubOrder(o) });
  }

  if (m === 'POST' && p === '/api/receipt') {
    const u = needLogin(req);
    const b = await readBody(req);
    const o = db.orders.find(x => x.code === clean(b.code) && x.userId === u.id);
    if (!o) fail(404, 'Không tìm thấy đơn hàng');
    if (o.status !== 'pending' && o.status !== 'rejected') fail(400, 'Đơn hàng này không thể gửi thêm biên lai');
    const mt = /^data:image\/(png|jpeg|webp);base64,([A-Za-z0-9+/=]+)$/.exec(String(b.image || ''));
    if (!mt) fail(400, 'Ảnh biên lai không hợp lệ');
    const buf = Buffer.from(mt[2], 'base64');
    if (buf.length > MAX_IMG) fail(400, 'Ảnh tối đa 3MB');
    const ext = detectImage(buf);
    if (!ext) fail(400, 'Tệp không phải ảnh PNG/JPG/WEBP hợp lệ');
    if (o.receipt) fs.rm(path.join(REC, o.receipt), () => {});
    const fname = o.id + '-' + rid() + '.' + ext;
    fs.writeFileSync(path.join(REC, fname), buf);
    o.receipt = fname; o.status = 'submitted'; o.note = ''; o.updated = Date.now();
    save();
    return send(res, 200, { order: pubOrder(o) });
  }

  const rm = /^\/api\/receipt\/([a-f0-9]{16})$/.exec(p);
  if (m === 'GET' && rm) {
    const u = needLogin(req);
    const o = db.orders.find(x => x.id === rm[1]);
    if (!o || !o.receipt || (o.userId !== u.id && u.role !== 'admin')) fail(404, 'Không tìm thấy biên lai');
    const ext = path.extname(o.receipt).slice(1);
    let data; try { data = fs.readFileSync(path.join(REC, o.receipt)); } catch (e) { fail(404, 'Không tìm thấy biên lai'); }
    res.writeHead(200, { 'Content-Type': MIME[ext] || 'application/octet-stream', 'Cache-Control': 'private, no-store', 'X-Content-Type-Options': 'nosniff', 'Content-Disposition': 'inline' });
    return res.end(data);
  }

  /* ----- Admin ----- */
  if (m === 'GET' && p === '/api/admin/data') {
    needAdmin(req);
    const byId = new Map(db.users.map(u => [u.id, u]));
    const orders = db.orders.slice().sort((a, b) => b.created - a.created).map(o => {
      const u = byId.get(o.userId) || {};
      return Object.assign(pubOrder(o), { name: u.name || '?', email: u.email || '?' });
    });
    const users = db.users.slice().sort((a, b) => b.created - a.created).map(u => ({
      id: u.id, name: u.name, email: u.email, role: u.role, created: u.created,
      orders: db.orders.filter(o => o.userId === u.id).length,
      resetRequested: !!u.resetRequested && !u.resetHash
    }));
    const revenue = db.orders.filter(o => o.status === 'approved').reduce((s, o) => s + o.amount, 0);
    return send(res, 200, { users, orders, revenue });
  }

  if (m === 'POST' && p === '/api/admin/order') {
    needAdmin(req);
    const b = await readBody(req);
    const o = db.orders.find(x => x.id === clean(b.id));
    if (!o) fail(404, 'Không tìm thấy đơn hàng');
    const st = clean(b.status);
    if (st !== 'approved' && st !== 'rejected') fail(400, 'Trạng thái không hợp lệ');
    if (o.status === 'approved') fail(400, 'Đơn đã được duyệt, không thể thay đổi');
    if (o.status === 'pending') fail(400, 'Khách chưa gửi biên lai');
    if (st === 'rejected' && o.status !== 'submitted') fail(400, 'Chỉ từ chối được đơn đang chờ xác nhận');
    o.status = st; o.note = st === 'rejected' ? clean(b.note).slice(0, 300) : ''; o.updated = Date.now();
    save();
    return send(res, 200, { order: pubOrder(o) });
  }

  if (m === 'POST' && p === '/api/admin/reset') {
    needAdmin(req);
    const b = await readBody(req);
    const u = db.users.find(x => x.id === clean(b.userId));
    if (!u) fail(404, 'Không tìm thấy khách hàng');
    if (u.role === 'admin') fail(400, 'Không cấp mã cho tài khoản Admin');
    const code = String(crypto.randomInt(0, 1e8)).padStart(8, '0');
    u.resetHash = sha(code); u.resetExp = Date.now() + RESET_MS; u.resetTries = 0; u.resetRequested = 0;
    save();
    return send(res, 200, { code, email: u.email, minutes: RESET_MS / 60000 });
  }

  fail(404, 'Không tìm thấy');
}

/* ---------- Server ---------- */
const HEAD = { 'X-Content-Type-Options': 'nosniff', 'X-Frame-Options': 'DENY', 'Referrer-Policy': 'same-origin' };
const server = http.createServer(async (req, res) => {
  for (const k in HEAD) res.setHeader(k, HEAD[k]);
  try {
    const url = new URL(req.url, 'http://x');
    if (url.pathname.startsWith('/api/')) return await api(req, res, url);
    if ((req.method === 'GET' || req.method === 'HEAD') && (url.pathname === '/' || url.pathname === '/index.html')) {
      const html = fs.readFileSync(path.join(__dirname, 'index.html'));
      res.writeHead(200, { 'Content-Type': 'text/html; charset=utf-8', 'Cache-Control': 'no-cache' });
      return res.end(req.method === 'HEAD' ? undefined : html);
    }
    res.writeHead(404, { 'Content-Type': 'text/plain; charset=utf-8' });
    res.end('404');
  } catch (e) {
    if (e instanceof HttpError) return send(res, e.status, { error: e.message });
    console.error(e);
    send(res, 500, { error: 'Lỗi máy chủ' });
  }
});

ensureAdmin();
server.listen(PORT, () => console.log('iCloudStore đang chạy tại http://localhost:' + PORT));
