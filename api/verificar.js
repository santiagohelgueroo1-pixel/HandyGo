// HandyGo · el profesional inicia su verificación de identidad o consulta cómo quedó.
const { proteger } = require('./_seguridad');
const { activa, base, didit, resolver } = require('./_verificacion');

module.exports = async (req, res) => {
  res.setHeader('Cache-Control', 'no-store');
  if (req.method !== 'POST') return res.status(405).json({ ok: false, error: 'Usá POST' });
  if (!activa()) return res.status(200).json({ ok: true, activa: false });
  const uid = await proteger(req, res, 'verif'); if (!uid) return;

  let body = req.body;
  if (typeof body === 'string') { try { body = JSON.parse(body); } catch (e) { body = {}; } }
  try {
    if (body && body.accion === 'iniciar') {
      const r = await base('verif_reservar', { p_uid: uid });
      if (r.error) return res.status(r.error === 'limite' ? 429 : 400).json({ ok: false, error: r.error });
      const host = String(req.headers['x-forwarded-host'] || req.headers.host || '');
      const s = await didit('', { method: 'POST', body: JSON.stringify({ workflow_id: process.env.DIDIT_WORKFLOW_ID, vendor_data: r.id, callback: 'https://' + host + '/?verif=1' }) });
      if (!s.session_id || !/^https:\/\/([a-z0-9-]+\.)*didit\.me\//.test(String(s.url || ''))) throw new Error('didit: respuesta inesperada');
      await base('verif_sesion', { p_id: r.id, p_session: s.session_id });
      return res.status(200).json({ ok: true, activa: true, url: s.url });
    }
    const r = await resolver(await base('verif_info', { p_uid: uid }));
    return res.status(200).json({ ok: true, activa: true, estado: r.estado, motivo: r.motivo || null });
  } catch (e) {
    console.error('verificar:', e.message);
    return res.status(502).json({ ok: false, error: 'servicio' });
  }
};
