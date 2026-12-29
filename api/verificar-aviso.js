// HandyGo · Didit avisa acá cuando termina una verificación (webhook).
// Del aviso solo se usa el número de sesión: el resultado se le pregunta directo a Didit, así un aviso falso no sirve de nada.
const { activa, base, resolver } = require('./_verificacion');

module.exports = async (req, res) => {
  res.setHeader('Cache-Control', 'no-store');
  if (req.method !== 'POST') return res.status(405).json({ ok: false });
  if (!activa()) return res.status(503).json({ ok: false });
  let body = req.body;
  if (typeof body === 'string') { try { body = JSON.parse(body); } catch (e) { body = {}; } }
  const id = String((body && body.session_id) || '');
  if (!/^[\w-]{8,80}$/.test(id)) return res.status(200).json({ ok: true });
  try {
    const info = await base('verif_info', { p_session: id });
    if (info) await resolver(info);
    return res.status(200).json({ ok: true });
  } catch (e) {
    console.error('verificar-aviso:', e.message);
    return res.status(502).json({ ok: false }); // Didit lo vuelve a intentar
  }
};
