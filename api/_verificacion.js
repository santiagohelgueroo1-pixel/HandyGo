// HandyGo · verificación automática de identidad (lo usan verificar.js y verificar-aviso.js).
// El proveedor es Didit, que puede contrastar el DNI y la cara con RENAPER según cómo se arme el flujo en su panel.
// Variables en Vercel: DIDIT_API_KEY, DIDIT_WORKFLOW_ID (además de SUPABASE_URL, SUPABASE_ANON_KEY y LOGIN_SECRET).
// Sin las claves de Didit la verificación queda apagada: nadie figura como verificado.

const crypto = require('crypto');
const DIDIT = 'https://verification.didit.me/v3/session/';
const activa = () => !!(process.env.DIDIT_API_KEY && process.env.DIDIT_WORKFLOW_ID && process.env.SUPABASE_URL && process.env.SUPABASE_ANON_KEY && process.env.LOGIN_SECRET);

async function base(fn, datos) {
  const anon = process.env.SUPABASE_ANON_KEY;
  const r = await fetch(process.env.SUPABASE_URL + '/rest/v1/rpc/' + fn, {
    method: 'POST', headers: { apikey: anon, Authorization: 'Bearer ' + anon, 'content-type': 'application/json' },
    body: JSON.stringify({ p_secreto: process.env.LOGIN_SECRET, ...datos }), signal: AbortSignal.timeout(6000)
  });
  const t = await r.text();
  if (!r.ok) throw new Error(fn + ' ' + r.status + ' ' + t.slice(0, 200));
  return t ? JSON.parse(t) : null;
}

async function didit(ruta, opt = {}) {
  const r = await fetch(DIDIT + ruta, { ...opt, headers: { 'x-api-key': process.env.DIDIT_API_KEY, 'content-type': 'application/json' }, signal: AbortSignal.timeout(9000) });
  if (!r.ok) throw new Error('didit ' + r.status);
  return r.json();
}

const palabras = t => String(t || '').normalize('NFD').replace(/[\u0300-\u036f]/g, '').toLowerCase().split(/[^a-z]+/).filter(x => x.length > 1);
// El perfil tiene que incluir al menos un nombre y un apellido del documento, y nada que no esté en él
function mismoNombre(perfil, nombre, apellido) {
  const p = palabras(perfil), n = palabras(nombre), a = palabras(apellido);
  return p.length >= 2 && p.some(x => n.includes(x)) && p.some(x => a.includes(x)) && p.every(x => n.includes(x) || a.includes(x) || ['de', 'del', 'la', 'las', 'los'].includes(x));
}

// Traduce la respuesta de Didit. Devuelve null si todavía no hay un resultado final.
function leer(d, nombrePerfil) {
  const st = String((d && d.status) || '').trim().toLowerCase();
  if (['declined', 'expired', 'abandoned', 'kyc expired'].includes(st)) return { ok: false, motivo: st === 'declined' ? 'rechazada' : 'vencida' };
  if (st !== 'approved') return null;
  const ids = Array.isArray(d.id_verifications) ? d.id_verifications : [];
  const doc = ids.find(x => String(x.status || '').toLowerCase() === 'approved');
  const num = doc ? String(doc.document_number || '').replace(/\D/g, '') : '';
  if (!/^\d{7,8}$/.test(num)) return { ok: false, motivo: 'sin_documento' };
  if (!mismoNombre(nombrePerfil, doc.first_name, doc.last_name)) return { ok: false, motivo: 'nombre_distinto' };
  return { ok: true, motivo: null, hash: crypto.createHmac('sha256', process.env.LOGIN_SECRET).update('dni|' + num.replace(/^0+/, '')).digest('hex') };
}

// Le pregunta el resultado directo a Didit y lo guarda
async function resolver(info) {
  if (!info || !info.session) return { estado: 'ninguna' };
  if (info.estado !== 'pendiente') return { estado: info.estado, motivo: info.motivo };
  const r = leer(await didit(encodeURIComponent(info.session) + '/decision/'), info.nombre);
  if (!r) return { estado: 'pendiente' };
  return base('verif_resolver', { p_session: info.session, p_ok: r.ok, p_motivo: r.motivo, p_dni_hash: r.hash || null, p_nombre: info.nombre });
}

module.exports = { activa, base, didit, resolver, leer, mismoNombre };
