/**
 * Bonos regalo (códigos + canje) en PostgreSQL.
 */
const crypto = require('crypto');
const db = require('./db');

const ALFABETO = 'ABCDEFGHJKMNPQRSTUVWXYZ23456789';

function toIso(value) {
  if (value == null) return null;
  if (value instanceof Date) return value.toISOString();
  const d = new Date(value);
  if (Number.isNaN(d.getTime())) return null;
  return d.toISOString();
}

function mapBono(row) {
  return {
    id: String(row.id),
    codigo: row.codigo,
    contenido: row.contenido,
    canjeado: Boolean(row.canjeado),
    creadoEn: toIso(row.creado_en),
    canjeadoEn: toIso(row.canjeado_en),
    notasCanje: row.notas_canje || null,
  };
}

function bloque(longitud) {
  let out = '';
  const bytes = crypto.randomBytes(longitud);
  for (let i = 0; i < longitud; i++) {
    out += ALFABETO[bytes[i] % ALFABETO.length];
  }
  return out;
}

function generarCodigo() {
  return `DQ-${bloque(4)}-${bloque(4)}`;
}

async function listar({ soloDisponibles, soloCanjeados } = {}) {
  let sql = 'SELECT * FROM bono_regalo';
  if (soloDisponibles) sql += ' WHERE canjeado = false';
  else if (soloCanjeados) sql += ' WHERE canjeado = true';
  sql += ' ORDER BY creado_en DESC, id DESC';
  const res = await db.query(sql);
  return res.rows.map(mapBono);
}

async function buscarPorCodigo(codigo) {
  const normalizado = String(codigo || '')
    .trim()
    .toUpperCase();
  if (!normalizado) return null;
  const res = await db.query(
    'SELECT * FROM bono_regalo WHERE codigo = $1',
    [normalizado],
  );
  if (res.rowCount === 0) return null;
  return mapBono(res.rows[0]);
}

async function crear(body) {
  const contenido = String(body.contenido || '').trim();
  if (!contenido) throw new Error('El contenido del bono no puede estar vacío');

  let codigo = String(body.codigo || '')
    .trim()
    .toUpperCase();
  if (!codigo) {
    codigo = generarCodigo();
  }

  const canjeado = Boolean(body.canjeado);
  const creadoEn = body.creadoEn ? new Date(body.creadoEn) : new Date();
  if (Number.isNaN(creadoEn.getTime())) {
    throw new Error('fecha creadoEn inválida');
  }
  let canjeadoEn = null;
  if (body.canjeadoEn) {
    canjeadoEn = new Date(body.canjeadoEn);
    if (Number.isNaN(canjeadoEn.getTime())) canjeadoEn = null;
  } else if (canjeado) {
    canjeadoEn = new Date();
  }
  const notasCanje =
    body.notasCanje != null && String(body.notasCanje).trim()
      ? String(body.notasCanje).trim()
      : null;

  for (let intento = 0; intento < 40; intento++) {
    try {
      const res = await db.query(
        `INSERT INTO bono_regalo (
           codigo, contenido, canjeado, creado_en, canjeado_en, notas_canje
         ) VALUES ($1,$2,$3,$4,$5,$6)
         RETURNING *`,
        [codigo, contenido, canjeado, creadoEn.toISOString(), canjeadoEn, notasCanje],
      );
      return mapBono(res.rows[0]);
    } catch (err) {
      // Código duplicado: si venía del cliente, fallar; si lo generamos, reintentar.
      if (err && err.code === '23505') {
        if (body.codigo) {
          throw new Error(`Ya existe un bono con código ${codigo}`);
        }
        codigo = generarCodigo();
        continue;
      }
      throw err;
    }
  }
  throw new Error('No se pudo generar un código único');
}

async function marcarCanjeado(id, { notas } = {}) {
  const notasCanje =
    notas != null && String(notas).trim() ? String(notas).trim() : null;
  const res = await db.query(
    `UPDATE bono_regalo
     SET canjeado = true,
         canjeado_en = COALESCE(canjeado_en, now()),
         notas_canje = COALESCE($2, notas_canje)
     WHERE id = $1 AND canjeado = false
     RETURNING *`,
    [Number(id), notasCanje],
  );
  if (res.rowCount === 0) {
    const existe = await db.query('SELECT canjeado FROM bono_regalo WHERE id = $1', [
      Number(id),
    ]);
    if (existe.rowCount === 0) throw new Error('Bono no encontrado');
    throw new Error('Este bono ya está canjeado');
  }
  return mapBono(res.rows[0]);
}

async function desmarcarCanje(id) {
  const res = await db.query(
    `UPDATE bono_regalo
     SET canjeado = false,
         canjeado_en = NULL,
         notas_canje = NULL
     WHERE id = $1
     RETURNING *`,
    [Number(id)],
  );
  if (res.rowCount === 0) throw new Error('Bono no encontrado');
  return mapBono(res.rows[0]);
}

module.exports = {
  listar,
  buscarPorCodigo,
  crear,
  marcarCanjeado,
  desmarcarCanje,
};
