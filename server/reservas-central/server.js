/**
 * API de reservas 24/7 — compatible con programa_caja (LocalServer / ApiClient).
 * Sin Flutter ni UI. Pensado para PM2 en VPS.
 * Fase 0: reservas en PostgreSQL; lista compra / productos aún en JSON.
 */
require('./load_env').loadEnv();

const http = require('http');
const { URL } = require('url');
const store = require('./store');
const ventasStore = require('./ventas_store');
const contextoStore = require('./contexto_store');
const marketingStore = require('./marketing_store');
const prediccionStore = require('./prediccion_store');
const clienteStore = require('./cliente_store');
const bonosStore = require('./bonos_store');
const db = require('./db');
const { run: runMigrations } = require('./migrate');

const PORT = Number(process.env.PORT || 8888);
const HOST = process.env.HOST || '0.0.0.0';
/** Límite de body JSON (catálogo con fotos base64 puede superar 2 MB). */
const MAX_BODY_BYTES = Number(process.env.MAX_BODY_BYTES || 32 * 1024 * 1024);

const CORS = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Methods': 'GET, POST, PUT, PATCH, DELETE, OPTIONS',
  'Access-Control-Allow-Headers': 'Content-Type, Accept',
};

function send(res, status, body, extraHeaders = {}) {
  const payload =
    typeof body === 'string' ? body : JSON.stringify(body);
  res.writeHead(status, {
    'Content-Type': 'application/json; charset=utf-8',
    ...CORS,
    ...extraHeaders,
  });
  res.end(payload);
}

function readBody(req) {
  return new Promise((resolve, reject) => {
    const chunks = [];
    let size = 0;
    let settled = false;

    const fail = (err) => {
      if (settled) return;
      settled = true;
      reject(err);
    };

    req.on('data', (chunk) => {
      size += chunk.length;
      if (size > MAX_BODY_BYTES) {
        // No destruir el socket a ciegas: provoca errno 104 en el cliente.
        const err = new Error(
          `Body demasiado grande (máx ${MAX_BODY_BYTES} bytes)`,
        );
        err.statusCode = 413;
        fail(err);
        req.resume();
        return;
      }
      chunks.push(chunk);
    });
    req.on('end', () => {
      if (settled) return;
      settled = true;
      resolve(Buffer.concat(chunks).toString('utf8'));
    });
    req.on('error', fail);
  });
}

async function healthPayload() {
  let dbOk = false;
  try {
    await db.query('SELECT 1 AS ok');
    dbOk = true;
  } catch (_) {
    dbOk = false;
  }
  return {
    status: dbOk ? 'ok' : 'degraded',
    timestamp: new Date().toISOString(),
    service: 'programa-caja-reservas-central',
    database: dbOk ? 'up' : 'down',
    storage: {
      reservas: 'postgresql',
      productos: 'postgresql',
      listaCompra: 'postgresql',
      supermercados: 'postgresql',
      bonosRegalo: 'postgresql',
    },
  };
}

function apiIndexPayload() {
  return {
    mensaje: 'API del Sistema de Restaurante',
    version: '1.1.0',
    endpoints: {
      reservas: '/api/reservas',
      reservasMarcarSincronizadas: '/api/reservas/marcar-sincronizadas',
      productos: '/api/productos',
      listaCompra: '/api/lista-compra',
      listaCompraVaciarCompra: '/api/lista-compra/vaciar-compra',
      listaCompraReordenar: '/api/lista-compra/reordenar',
      listaCompraPrecios: '/api/lista-compra/precios',
      supermercados: '/api/supermercados',
      supermercadosReordenar: '/api/supermercados/reordenar',
      analyticsVenta: '/api/analytics/venta',
      analyticsVentas: '/api/analytics/ventas',
      contextoDia: '/api/analytics/contexto-dia',
      prediccion: '/api/analytics/prediccion',
      campanias: '/api/marketing/campanias',
      eventos: '/api/marketing/eventos',
      bonosRegalo: '/api/bonos-regalo',
      clientes: '/api/clientes',
      clienteFicha: '/api/clientes/:id',
      health: '/health',
      healthApi: '/api/health',
    },
  };
}

async function handle(req, res) {
  const url = new URL(req.url, `http://${req.headers.host || 'localhost'}`);
  const path = url.pathname;
  const method = req.method;

  if (method === 'OPTIONS') {
    res.writeHead(204, CORS);
    res.end();
    return;
  }

  try {
    if (method === 'GET' && (path === '/health' || path === '/api/health')) {
      const health = await healthPayload();
      send(res, health.database === 'up' ? 200 : 503, health);
      return;
    }

    if (method === 'GET' && path === '/api') {
      send(res, 200, apiIndexPayload());
      return;
    }

    if (method === 'GET' && path === '/api/reservas') {
      const incluye = url.searchParams.get('incluye');
      const lista =
        incluye === 'sincronizadas'
          ? await store.getPendientesEditables()
          : await store.getPendientes();
      send(res, 200, lista);
      return;
    }

    // Histórico de ventas (fase 3) — no se purga con RESERVAS_PURGE_MS.
    if (method === 'POST' && path === '/api/analytics/venta') {
      const raw = await readBody(req);
      const data = JSON.parse(raw || '{}');
      const guardada = await ventasStore.registrarVenta(data);
      send(res, guardada.duplicated ? 200 : 201, guardada);
      return;
    }

    if (method === 'GET' && path === '/api/analytics/ventas') {
      const lista = await ventasStore.listarVentas({
        desde: url.searchParams.get('desde'),
        hasta: url.searchParams.get('hasta'),
        limit: url.searchParams.get('limit'),
      });
      send(res, 200, lista);
      return;
    }

    if (method === 'GET' && path === '/api/analytics/contexto-dia') {
      const fecha = url.searchParams.get('fecha');
      if (fecha) {
        send(res, 200, await contextoStore.getContextoDia(fecha));
      } else {
        send(
          res,
          200,
          await contextoStore.listarContextos({
            desde: url.searchParams.get('desde'),
            hasta: url.searchParams.get('hasta'),
            limit: url.searchParams.get('limit'),
          }),
        );
      }
      return;
    }

    if (method === 'POST' && path === '/api/analytics/contexto-dia/sync') {
      const raw = await readBody(req);
      const data = JSON.parse(raw || '{}');
      const fecha = data.fecha || url.searchParams.get('fecha');
      send(res, 200, await contextoStore.asegurarContextoDia(fecha));
      return;
    }

    if (method === 'GET' && path === '/api/analytics/prediccion') {
      const fecha = url.searchParams.get('fecha');
      const servicio = url.searchParams.get('servicio') || 'comida';
      send(res, 200, await prediccionStore.predecir({ fecha, servicio }));
      return;
    }

    // Ficha cliente: GET /api/clientes?telefono=… o /api/clientes/:id
    if (method === 'GET' && path === '/api/clientes') {
      const telefono = url.searchParams.get('telefono');
      if (!telefono) {
        send(res, 400, { error: 'Indica telefono o usa /api/clientes/:id' });
        return;
      }
      const ficha = await clienteStore.obtenerFicha({ telefono });
      if (!ficha) {
        send(res, 404, { error: 'Cliente no encontrado' });
        return;
      }
      send(res, 200, ficha);
      return;
    }

    const clienteMatch = path.match(/^\/api\/clientes\/(\d+)$/);
    if (clienteMatch && method === 'GET') {
      const ficha = await clienteStore.obtenerFicha({ id: clienteMatch[1] });
      if (!ficha) {
        send(res, 404, { error: 'Cliente no encontrado' });
        return;
      }
      send(res, 200, ficha);
      return;
    }
    if (clienteMatch && method === 'PATCH') {
      const raw = await readBody(req);
      const data = JSON.parse(raw || '{}');
      const actualizado = await clienteStore.actualizarNotasCliente(
        clienteMatch[1],
        {
          alergiasNotas: data.alergiasNotas,
          nombre: data.nombre,
        },
      );
      if (!actualizado) {
        send(res, 404, { error: 'Cliente no encontrado' });
        return;
      }
      send(res, 200, actualizado);
      return;
    }

    if (method === 'GET' && path === '/api/marketing/campanias') {
      send(
        res,
        200,
        await marketingStore.listarCampanias({
          soloActivas: url.searchParams.get('activas') === '1',
        }),
      );
      return;
    }

    if (method === 'POST' && path === '/api/marketing/campanias') {
      const raw = await readBody(req);
      const data = JSON.parse(raw || '{}');
      send(res, 200, await marketingStore.upsertCampania(data));
      return;
    }

    const campaniaMatch = path.match(/^\/api\/marketing\/campanias\/(\d+)$/);
    if (method === 'DELETE' && campaniaMatch) {
      const ok = await marketingStore.deleteCampania(campaniaMatch[1]);
      if (!ok) {
        send(res, 404, { error: 'Campaña no encontrada' });
        return;
      }
      send(res, 200, { ok: true, id: Number(campaniaMatch[1]) });
      return;
    }

    if (method === 'GET' && path === '/api/marketing/eventos') {
      send(
        res,
        200,
        await marketingStore.listarEventos({
          soloActivos: url.searchParams.get('activos') === '1',
        }),
      );
      return;
    }

    if (method === 'POST' && path === '/api/marketing/eventos') {
      const raw = await readBody(req);
      const data = JSON.parse(raw || '{}');
      send(res, 200, await marketingStore.upsertEvento(data));
      return;
    }

    const eventoMatch = path.match(/^\/api\/marketing\/eventos\/(\d+)$/);
    if (method === 'DELETE' && eventoMatch) {
      const ok = await marketingStore.deleteEvento(eventoMatch[1]);
      if (!ok) {
        send(res, 404, { error: 'Evento no encontrado' });
        return;
      }
      send(res, 200, { ok: true, id: Number(eventoMatch[1]) });
      return;
    }

    if (method === 'GET' && path === '/api/productos') {
      send(res, 200, await store.readProductos());
      return;
    }

    if (method === 'POST' && path === '/api/productos') {
      const raw = await readBody(req);
      const data = JSON.parse(raw || '[]');
      const guardados = await store.replaceProductos(data);
      send(res, 200, guardados);
      return;
    }

    if (method === 'POST' && path === '/api/reservas') {
      const raw = await readBody(req);
      const data = JSON.parse(raw || '{}');
      const guardada = await store.upsertReserva(data);
      send(res, 200, guardada);
      return;
    }

    if (method === 'POST' && path === '/api/reservas/marcar-sincronizadas') {
      const raw = await readBody(req);
      const data = JSON.parse(raw || '{}');
      const ids = data.ids != null ? data.ids : [];
      const resultado = await store.marcarSincronizadas(ids);
      send(res, 200, resultado);
      return;
    }

    const estadoMatch = path.match(/^\/api\/reservas\/(\d+)\/estado$/);
    if (method === 'PUT' && estadoMatch) {
      const id = estadoMatch[1];
      const raw = await readBody(req);
      const data = JSON.parse(raw || '{}');
      const actualizada = await store.updateEstado(
        id,
        data.estado || 'pendiente',
        data.mesaAsignada,
      );
      if (!actualizada) {
        send(res, 404, { error: 'Reserva no encontrada' });
        return;
      }
      send(res, 200, actualizada);
      return;
    }

    if (method === 'GET' && path === '/api/lista-compra') {
      send(res, 200, await store.getListaCompra());
      return;
    }

    if (method === 'POST' && path === '/api/lista-compra') {
      const raw = await readBody(req);
      const data = JSON.parse(raw || '{}');
      const guardado = await store.upsertItemListaCompra(data);
      send(res, 200, guardado);
      return;
    }

    // Resetea flags de compra; NUNCA borra el catálogo.
    if (method === 'POST' && path === '/api/lista-compra/vaciar-compra') {
      send(res, 200, await store.vaciarCompraListaCompra());
      return;
    }

    if (method === 'POST' && path === '/api/lista-compra/reordenar') {
      const raw = await readBody(req);
      const data = JSON.parse(raw || '{}');
      const ids = data.ids != null ? data.ids : [];
      send(res, 200, await store.reordenarListaCompra(ids));
      return;
    }

    if (method === 'GET' && path === '/api/lista-compra/precios') {
      send(
        res,
        200,
        await store.getPreciosListaCompra({
          productoId: url.searchParams.get('productoId'),
          supermercadoId: url.searchParams.get('supermercadoId'),
        }),
      );
      return;
    }

    if (method === 'POST' && path === '/api/lista-compra/precios') {
      const raw = await readBody(req);
      const data = JSON.parse(raw || '{}');
      send(res, 200, await store.upsertPrecioListaCompra(data));
      return;
    }

    const precioMatch = path.match(/^\/api\/lista-compra\/precios\/(\d+)$/);
    if (method === 'DELETE' && precioMatch) {
      const ok = await store.deletePrecioListaCompra(precioMatch[1]);
      if (!ok) {
        send(res, 404, { error: 'Precio no encontrado' });
        return;
      }
      send(res, 200, { ok: true, id: Number(precioMatch[1]) });
      return;
    }

    const listaCompraMatch = path.match(/^\/api\/lista-compra\/(\d+)$/);
    if (listaCompraMatch) {
      const id = listaCompraMatch[1];
      if (method === 'PUT') {
        const raw = await readBody(req);
        const data = JSON.parse(raw || '{}');
        const actualizado = await store.updateItemListaCompra(id, data);
        if (!actualizado) {
          send(res, 404, { error: 'Ítem no encontrado' });
          return;
        }
        send(res, 200, actualizado);
        return;
      }
      if (method === 'DELETE') {
        const ok = await store.deleteItemListaCompra(id);
        if (!ok) {
          send(res, 404, { error: 'Ítem no encontrado' });
          return;
        }
        send(res, 200, { ok: true, id: Number(id) });
        return;
      }
    }

    if (method === 'GET' && path === '/api/supermercados') {
      send(res, 200, await store.getSupermercados());
      return;
    }

    if (method === 'POST' && path === '/api/supermercados') {
      const raw = await readBody(req);
      const data = JSON.parse(raw || '{}');
      send(res, 200, await store.upsertSupermercado(data));
      return;
    }

    if (method === 'POST' && path === '/api/supermercados/reordenar') {
      const raw = await readBody(req);
      const data = JSON.parse(raw || '{}');
      const ids = data.ids != null ? data.ids : [];
      send(res, 200, await store.reordenarSupermercados(ids));
      return;
    }

    const supermercadoMatch = path.match(/^\/api\/supermercados\/(\d+)$/);
    if (supermercadoMatch) {
      const id = supermercadoMatch[1];
      if (method === 'PUT') {
        const raw = await readBody(req);
        const data = JSON.parse(raw || '{}');
        const actualizado = await store.updateSupermercado(id, data);
        if (!actualizado) {
          send(res, 404, { error: 'Supermercado no encontrado' });
          return;
        }
        send(res, 200, actualizado);
        return;
      }
      if (method === 'DELETE') {
        const ok = await store.deleteSupermercado(id);
        if (!ok) {
          send(res, 404, { error: 'Supermercado no encontrado' });
          return;
        }
        send(res, 200, { ok: true, id: Number(id) });
        return;
      }
    }

    if (method === 'GET' && path === '/api/bonos-regalo') {
      send(
        res,
        200,
        await bonosStore.listar({
          soloDisponibles: url.searchParams.get('disponibles') === '1',
          soloCanjeados: url.searchParams.get('canjeados') === '1',
        }),
      );
      return;
    }

    if (method === 'POST' && path === '/api/bonos-regalo') {
      const raw = await readBody(req);
      const data = JSON.parse(raw || '{}');
      try {
        send(res, 201, await bonosStore.crear(data));
      } catch (err) {
        send(res, 400, { error: String(err.message || err) });
      }
      return;
    }

    const bonoCodigoMatch = path.match(
      /^\/api\/bonos-regalo\/codigo\/([^/]+)$/,
    );
    if (method === 'GET' && bonoCodigoMatch) {
      const bono = await bonosStore.buscarPorCodigo(
        decodeURIComponent(bonoCodigoMatch[1]),
      );
      if (!bono) {
        send(res, 404, { error: 'Bono no encontrado' });
        return;
      }
      send(res, 200, bono);
      return;
    }

    const bonoCanjearMatch = path.match(
      /^\/api\/bonos-regalo\/(\d+)\/canjear$/,
    );
    if (method === 'POST' && bonoCanjearMatch) {
      const raw = await readBody(req);
      const data = JSON.parse(raw || '{}');
      try {
        send(
          res,
          200,
          await bonosStore.marcarCanjeado(bonoCanjearMatch[1], {
            notas: data.notas,
          }),
        );
      } catch (err) {
        const msg = String(err.message || err);
        send(res, msg.includes('no encontrado') ? 404 : 400, { error: msg });
      }
      return;
    }

    const bonoReactivarMatch = path.match(
      /^\/api\/bonos-regalo\/(\d+)\/reactivar$/,
    );
    if (method === 'POST' && bonoReactivarMatch) {
      try {
        send(
          res,
          200,
          await bonosStore.desmarcarCanje(bonoReactivarMatch[1]),
        );
      } catch (err) {
        const msg = String(err.message || err);
        send(res, msg.includes('no encontrado') ? 404 : 400, { error: msg });
      }
      return;
    }

    send(res, 404, { error: 'Not Found', path });
  } catch (e) {
    console.error(e);
    const status = Number(e && e.statusCode) || 500;
    send(res, status, { error: String(e.message || e) });
  }
}

async function start() {
  db.getDatabaseUrl();
  console.log('Aplicando migraciones PostgreSQL…');
  await runMigrations();

  const server = http.createServer((req, res) => {
    handle(req, res);
  });

  server.listen(PORT, HOST, () => {
    console.log(
      `Reservas central: http://${HOST === '0.0.0.0' ? 'localhost' : HOST}:${PORT}`,
    );
    console.log(`  GET  /api`);
    console.log(`  GET  /api/reservas  (PostgreSQL)`);
    console.log(`  POST /api/reservas/marcar-sincronizadas (deprecated no-op)`);
    console.log(`  GET/POST /api/productos  (PostgreSQL)`);
    console.log(`  GET/POST /api/lista-compra  (PostgreSQL)`);
    console.log(`  POST /api/lista-compra/vaciar-compra`);
    console.log(`  POST /api/lista-compra/reordenar`);
    console.log(`  GET/POST /api/lista-compra/precios`);
    console.log(`  PUT/DELETE /api/lista-compra/:id`);
    console.log(`  GET/POST /api/supermercados`);
    console.log(`  POST /api/supermercados/reordenar`);
    console.log(`  PUT/DELETE /api/supermercados/:id`);
    console.log(`  GET/POST /api/bonos-regalo  (PostgreSQL)`);
    console.log(`  POST /api/bonos-regalo/:id/canjear`);
    console.log(`  POST /api/bonos-regalo/:id/reactivar`);
    console.log(
      `  JSON legacy: ${store.PRODUCTOS_FILE}, ${store.LISTA_COMPRA_FILE}, ${store.SUPERMERCADOS_FILE}`,
    );
  });
}

start().catch((e) => {
  console.error('No se pudo arrancar reservas-central:', e);
  process.exit(1);
});
