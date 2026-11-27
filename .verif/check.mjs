
import { parse, parseAllDocuments } from 'yaml';
import fs from 'fs';
const root = '/opt/data/csvps';
const load = f => parse(fs.readFileSync(`${root}/${f}`, 'utf8'));
const base = load('docker-compose.yml');
const dev = load('docker-compose.dev.yml');
const prod = load('docker-compose.prod.yml');

const errs = [];
const svc = base.services;
// 1) variables obligatorias (:? ) declaradas
const txt = fs.readFileSync(`${root}/docker-compose.yml`,'utf8');
const required = [...txt.matchAll(/\$\{([A-Z0-9_]+):\?/g)].map(m=>m[1]);
console.log('SERVICIOS:', Object.keys(svc).join(', '));
console.log('VARS OBLIGATORIAS:', required.join(', '));

// 2) dependencias existen y grafo sin ciclos
for (const [n,s] of Object.entries(svc)) {
  for (const d of Object.keys(s.depends_on||{})) {
    if (!svc[d]) errs.push(`servicio ${n} depende de ${d} inexistente`);
  }
  if (s.build && s.build.context && !fs.existsSync(`${root}/${s.build.dockerfile}`))
    errs.push(`Dockerfile faltante: ${s.build.dockerfile}`);
  for (const v of s.volumes||[]) {
    const src = typeof v === 'string' ? v.split(':')[0] : v.source;
    if (src && src.startsWith('./') && !fs.existsSync(`${root}/${src}`))
      errs.push(`${n}: volumen ${src} no existe`);
  }
}
// 3) ciclos
const state = {};
const visit = (n, path=[]) => {
  if (state[n]==='done') return;
  if (state[n]==='visiting') { errs.push('CICLO: '+[...path,n].join(' -> ')); return; }
  state[n]='visiting';
  for (const d of Object.keys(svc[n].depends_on||{})) visit(d,[...path,n]);
  state[n]='done';
};
Object.keys(svc).forEach(n=>visit(n));

// 4) overrides dev/prod apuntan a servicios existentes
for (const [name,ov] of [['dev',dev],['prod',prod]]) {
  for (const n of Object.keys(ov.services||{})) if (!svc[n]) errs.push(`${name}: override de servicio inexistente ${n}`);
}

// 5) frontend nginx proxy coherente con bi-backend
const nginx = fs.readFileSync(`${root}/dashboard-bi/frontend/nginx.conf`,'utf8');
if (!/bi-backend:4001/.test(nginx)) errs.push('nginx no apunta a bi-backend:4001');
if (svc['bi-backend']?.environment?.PORT !== 4001) errs.push('bi-backend PORT != 4001');

// 6) db-init monta scripts existentes
for (const v of svc['db-init']?.volumes||[]) {
  const src = v.split(':')[0];
  if (!fs.existsSync(`${root}/${src}`)) errs.push(`db-init: falta ${src}`);
}
console.log('ERRORES:', errs.length ? errs.join('\n  - ') : 'ninguno');
