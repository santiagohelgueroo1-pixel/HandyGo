// Personas y pedidos inventados. SOLO para las pruebas automáticas: no se publica (ver .vercelignore) ni lo usa la app.
const BASE = {Plomería:18000, Gas:28000, Electricidad:22000, Carpintería:24000, Albañilería:38000};
const PROVS = [
  {id:'p1', n:'Marcelo Ríos', r:'Plomería', m:'', s:4.8, v:127, y:12, z:'Almagro', resp:'Responde en ~1 h', vis:6000, visDesc:true, min:15000, radio:'Hasta 5 km', plus:true, rev:[['Lucía','Llegó a horario y ya sabía qué traer. Impecable.',5,'¡Gracias, Lucía! Con el resumen de la app fue todo más fácil.'],['Diego','Muy prolijo, explicó todo.',5]]},
  {id:'p2', n:'Sergio Paz', r:'Plomería', m:'', s:4.6, v:58, y:7, z:'Caballito', resp:'Responde en ~3 h', vis:5000, min:12000, radio:'Hasta 10 km', rev:[['Ana','Buen precio, tardó un poco en confirmar.',4,'Tenés razón, Ana: esa semana tenía la agenda llena. Ya ajusté los tiempos de respuesta.']]},
  {id:'p3', n:'Hernán Giordano', r:'Gas', m:'Matrícula ENARGAS 8812', s:4.9, v:203, y:18, z:'Palermo', resp:'Responde en ~2 h', vis:9000, visDesc:true, min:25000, radio:'Toda CABA', plus:true, rev:[['Martín','Revisó el calefón y dejó todo firmado.',5],['Sofía','Súper confiable, matriculado de verdad.',5]]},
  {id:'p4', n:'Claudia Ferreyra', r:'Gas', m:'Matrícula ENARGAS 6140', s:4.7, v:84, y:11, z:'Villa Crespo', resp:'Responde en ~4 h', rev:[['Pablo','Muy clara con el presupuesto.',5]]},
  {id:'p5', n:'Paula Sosa', r:'Electricidad', m:'COPIME 3307', s:4.8, v:91, y:9, z:'Almagro', resp:'Responde en ~1 h', vis:7000, visDesc:true, min:18000, radio:'Hasta 5 km', rev:[['Javier','Cambió el tablero en una mañana.',5]]},
  {id:'p6', n:'Gustavo Lema', r:'Electricidad', m:'COPIME 2981', s:4.5, v:47, y:15, z:'Boedo', resp:'Responde en ~5 h', rev:[['Rocío','Buen trabajo, algo caro.',4]]},
  {id:'p7', n:'Tomás Duarte', r:'Carpintería', m:'', s:4.6, v:44, y:7, z:'Colegiales', resp:'Responde en ~2 h', rev:[['Vale','Me dejó la puerta como nueva.',5]]},
  {id:'p8', n:'Nora Acuña', r:'Carpintería', m:'', s:4.4, v:29, y:5, z:'Flores', resp:'Responde en ~6 h', rev:[['Leo','Cumplió con lo acordado.',4]]},
  {id:'p9', n:'Ricardo Benítez', r:'Albañilería', m:'', s:4.5, v:66, y:21, z:'Balvanera', resp:'Responde en ~3 h', rev:[['Carla','Evaluó la grieta con mucho criterio.',5]]},
  {id:'p10', n:'Walter Ibarra', r:'Albañilería', m:'', s:4.3, v:38, y:14, z:'Parque Patricios', resp:'Responde en ~1 día', rev:[['Fer','Bien, aunque demoró en empezar.',4]]}
];
const DEMO_JOBS = {
  Plomería:[['Pérdida en el sifón de la cocina','Pileta de cocina con pérdida debajo del sifón. Ya cerró la llave de paso. Siguió la guía pero la junta está rajada.','Siguió la guía de HandyGo, no pudo resolverlo','Junta del sifón rajada: hay que cambiar la junta o el sifón'],['Ducha que gotea con la canilla cerrada','Ducha que gotea por la flor. Cambió el cuerito y sigue goteando.','Cambió el cuerito','Probable asiento de la canilla gastado o vástago dañado']],
  Gas:[['Calefón que se apaga solo','Calefón que se apaga a los pocos minutos. Derivado por seguridad, sin pasos.','Ninguno · derivado por seguridad','Posible falla del termopar o mal tiraje'],['Revisión de estufa antes del invierno','Pide revisión preventiva de una estufa de tiro balanceado.','Ninguno · derivado por seguridad','Control preventivo, sin falla informada']],
  Electricidad:[['Salta la térmica al usar el horno eléctrico','Salta la térmica de la cocina al prender el horno. Derivado por seguridad.','Ninguno · derivado por seguridad']],
  Carpintería:[['Placard con puertas descolgadas','Puertas corredizas de placard que se salen del riel.','Ajustó los tornillos, sigue igual']],
  Albañilería:[['Grieta en pared del living','Grieta diagonal de unos 40 cm que creció en el último mes. Derivado por seguridad.','Ninguno · derivado por seguridad']]
};
const CLIENTS = ['Camila Rodríguez','Julián Pereyra','Martina López','Nicolás Ferrari'];


const SEED_BIO = {
  p1:['Plomero hace 12 años. Trabajo prolijo y explico qué hice. Llevo los repuestos más comunes.', ['Pérdidas', 'Destapaciones', 'Griferías', 'Mochilas']],
  p2:['Plomería general en Caballito y alrededores. Presupuesto sin cargo con el caso de HandyGo.', ['Pérdidas', 'Cambio de sifones', 'Termotanques eléctricos']],
  p3:['Gasista matriculado ENARGAS. Habilitaciones, revisión de calefones y estufas, pruebas de hermeticidad.', ['Calefones', 'Estufas', 'Habilitaciones', 'Pérdidas de gas']],
  p4:['Gasista matriculada. Mantenimiento preventivo antes del invierno y certificados.', ['Mantenimiento preventivo', 'Calefactores', 'Certificados']],
  p5:['Electricista matriculada COPIME. Tableros, disyuntores y certificación de instalaciones.', ['Tableros', 'Disyuntores', 'Certificaciones', 'Iluminación']],
  p6:['Electricista con 15 años de oficio. Urgencias y reformas eléctricas.', ['Urgencias', 'Cableado', 'Reformas']],
  p7:['Carpintero. Arreglo muebles, puertas, placares y persianas.', ['Puertas', 'Placares', 'Persianas', 'Muebles']],
  p8:['Carpintería a medida y reparaciones.', ['Muebles a medida', 'Reparaciones']],
  p9:['Albañil con 21 años de experiencia. Evaluación de grietas, humedad y revoques.', ['Humedad', 'Grietas', 'Revoques', 'Revestimientos']],
  p10:['Albañilería general y pintura.', ['Pintura', 'Revoques', 'Pisos']]
};
PROVS.forEach(p => { if (SEED_BIO[p.id]) { p.bio = SEED_BIO[p.id][0]; p.esp = SEED_BIO[p.id][1]; p.hor = 'Lunes a sábado, 8 a 19 h'; } });

const DEMO_FIN = {Plomería:[['Cambio de flexible del lavatorio', 16000, 6], ['Destapación de la pileta de la cocina', 21000, 40]],
  Gas:[['Revisión del calefón', 26000, 6], ['Cambio de la llave de paso de la cocina', 30000, 40]]};
function seedProvFin(p) {
  if (CLOUD && !/^(daniel|graciela)\.demo@handygo\.app$/.test(p.mail || '')) return;   // a un profesional real no se le inventan trabajos ni cobros
  if (DB.jobs.some(j => j.prov === p.id && j.seedFin)) return;
  const rev = p.rev || [];
  (DEMO_FIN[p.rubro] || []).forEach(([caso, precio, dias], i) => { const t = Date.now() - dias * 864e5, r = rev[i];
    DB.jobs.push({id:'d' + uid(), uid:'demo', un:(r ? r.from : 'Cliente') + [' Álvarez', ' Suárez'][i], zona:['Almagro', 'Boedo'][i], caso, rubro:p.rubro, hard:false, code:code(), resp:[], desc:caso, intentos:'Ninguno', img:null, f:null,
      estado:'finalizado', prov:p.id, precio, etapa:3, hist:{0:t - 2 * 864e5, 3:t}, fin:t, ts:t - 3 * 864e5, offers:[{pid:p.id, precio, slots:[], when:'', inc:[]}], msgs:[], review:r ? {s:r.s, c:r.c} : null, seedFin:true}); });
}
function seedProvJobs(p) {
  seedProvFin(p);
  (DEMO_JOBS[p.rubro] || []).forEach(([caso, desc, intentos, diag], i) => DB.jobs.push({
    id:'d' + uid(), uid:'demo', un:CLIENTS[i % CLIENTS.length], zona:['Almagro','Caballito','Palermo'][i % 3], caso, rubro:p.rubro,
    hard:/seguridad/.test(intentos), code:code(), resp:[], desc, intentos, diag:diag || '', img:null, f:demoFicha(p.rubro, i), estado:'nuevo', offers:[], msgs:[], ts:Date.now() - (i + 1) * 3600e3}));
}
function demoFicha(r, i) {
  const f = {viv:['Departamento', 'Casa', 'PH'][i % 3], ant:['10 a 30 años', 'Más de 30 años', 'Menos de 10 años'][i % 3], urg:['Es urgente', 'Esta semana', 'Puede esperar'][i % 3]};
  if (r === 'Gas') Object.assign(f, {art:['Calefón', 'Termotanque', 'Estufa'][i % 3], olor:'No', llave:'Sí'});
  if (r === 'Electricidad') Object.assign(f, {salto:['Sí', 'No', 'Sí'][i % 3], quem:'No'});
  if (r === 'Plomería') f.paso = ['Sí', 'No sé', 'Sí'][i % 3];
  return f;
}

function seedSofia(u) {
  const d = 864e5, now = Date.now();
  u.seeded = true; u.resueltos = Math.max(2, u.resueltos || 0);
  u.hist = [{t:'vos', caso:'Canilla que gotea', rubro:'Plomería', ts:now - 96 * d, ahorro:18000}, {t:'vos', caso:'Puerta que roza o no cierra', rubro:'Carpintería', ts:now - 38 * d, ahorro:24000}, ...(u.hist || [])];
  const t0 = now - 182 * d;
  DB.jobs.push({id:'j' + uid(), uid:u.id, un:u.nombre, zona:u.zona, caso:'Revisión del calefón antes del invierno', rubro:'Gas', hard:true, code:code(), desc:'Revisión preventiva del calefón y las estufas', intentos:'Ninguno · derivado por seguridad', img:null,
    estado:'finalizado', etapa:3, hist:{0:t0, 1:t0 + 1.9 * d, 2:t0 + 1.95 * d, 3:t0 + 2 * d}, prov:'p3', precio:28000, turno:null, when:'Sábado · 9 a 12 h', offers:[], ts:t0 - d, fin:t0 + 2 * d,
    msgs:[{f:'s', t:'Presupuesto aceptado'}, {f:'p', t:'¡Gracias por elegirme! Ya leí el resumen del caso.'}, {f:'s', t:'Hernán está en camino'}, {f:'s', t:'Hernán empezó el trabajo'}, {f:'s', t:'Trabajo terminado'}],
    review:{s:5, c:'Revisó todo y dejó el certificado firmado.'}});
}
ACT.demoAs = v => {
  closeSheet();
  if (CLOUD) return cloudDemo(v);
  if (v === 'u') {
    let u = DB.users.find(x => x.mail === 'sofia@demo.com');
    if (!u) { u = {id:uid(), nombre:'Sofía Martínez', mail:'sofia@demo.com', pass:'demo123', zona:'Almagro, CABA', cr:3, resueltos:2}; DB.users.push(u); }
    if (!u.seeded) seedSofia(u);
    DB.cur = {t:'u', id:u.id};
  } else {
    const mail = v === 'Gas' ? 'graciela@demo.com' : 'daniel@demo.com';
    let p = DB.provs.find(x => x.mail === mail);
    if (!p) { p = {id:uid(), nombre:v === 'Gas' ? 'Graciela Paz' : 'Daniel Ortiz', mail, pass:'demo123', zona:'Almagro y alrededores', rubro:v, mat:v === 'Gas' ? 'ENARGAS 7731' : '', anios:v === 'Gas' ? 16 : 9, rev:[{s:5, from:'Inés', c:'Muy responsable.'}, {s:5, from:'Marcos', c:'Llegó con todo lo necesario.'}], on:true, desc:[], agenda:defAgenda(1)}; DB.provs.push(p); seedProvJobs(p); } else seedProvFin(p);
    DB.cur = {t:'p', id:p.id};
  }
  save(); enter();
};

PROVS.forEach((p, i) => { p.agenda = defAgenda(i); const b = SEED_BIO[p.id] || []; p._perfil = {id:p.id, nombre:p.n, rubro:p.r, mat:p.m, rev:Array(3).fill(0).flatMap(() => p.rev.map(([from, c, s, resp]) => ({s, from, c, resp}))), anios:p.y, zona:p.z, vis:p.vis, visDesc:p.visDesc, min:p.min, radio:p.radio, plus:p.plus, bio:b[0], esp:b[1], agenda:p.agenda, verif:{e:'ok'}, on:true, desc:[]}; });
{ const entrar = ACT.demoAs; ACT.demoAs = v => { PROVS.forEach(p => { if (!DB.provs.some(x => x.id === p.id)) DB.provs.push(p._perfil); }); entrar(v); }; }
