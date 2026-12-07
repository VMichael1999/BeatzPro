// Proxy CORS para BeatzPro web. Sin dependencias (Node >= 18).
//
//   GET|POST /?url=<url codificada>      reenvío genérico
//   GET      /audio?url=<lista HLS>      audio HLS (AAC empaquetado) como AAC con Content-Length y Range
//
// Reenvía la petición a YouTube desde el servidor, añade las cabeceras CORS y
// reemite el cuerpo en streaming (con soporte de Range para el audio).
// Las cabeceras que el navegador prohíbe (origin, cookie, user-agent...) llegan
// como `x-proxy-<nombre>` y aquí se restauran.
import http from 'node:http';
import { Readable } from 'node:stream';

const PORT = Number(process.env.PORT ?? 8787);
const ALLOWED_ORIGIN = process.env.ALLOWED_ORIGIN ?? '*';
const ALLOWED_HOSTS = (
  process.env.ALLOWED_HOSTS ??
  'youtube.com,googlevideo.com,googleapis.com,lrclib.net'
).split(',');

const FORWARD = new Set([
  'content-type', 'range', 'authorization', 'accept', 'accept-language',
  'if-range', 'referer',
]);

function hostAllowed(host) {
  return ALLOWED_HOSTS.some((h) => host === h || host.endsWith(`.${h}`));
}

function cors(res) {
  res.setHeader('access-control-allow-origin', ALLOWED_ORIGIN);
  res.setHeader('access-control-allow-methods', 'GET, POST, OPTIONS');
  res.setHeader('access-control-allow-headers', '*');
  res.setHeader(
    'access-control-expose-headers',
    'content-length, content-range, accept-ranges, content-type',
  );
}

function fail(res, status, message) {
  cors(res);
  res.writeHead(status, { 'content-type': 'text/plain; charset=utf-8' });
  res.end(message);
}


// --- HLS (audio empaquetado AAC) -> flujo AAC continuo ----------------------
// Chrome no reproduce HLS. El cliente visionOS de YouTube sirve el audio como
// segmentos "packed audio": una cabecera ID3 seguida de frames AAC (ADTS). Se
// descarta la cabecera de cada segmento y se emite todo como un único
// stream `audio/aac`.
const APPLE_UA =
  'Mozilla/5.0 (Macintosh; Intel Mac OS X 15_7_3) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/26.0 Safari/605.1.15';

function stripId3(buf) {
  if (buf.length < 10 || buf.toString('latin1', 0, 3) !== 'ID3') return buf;
  const size =
    (buf[6] << 21) | (buf[7] << 14) | (buf[8] << 7) | buf[9]; // syncsafe
  const footer = buf[5] & 0x10 ? 10 : 0;
  return buf.subarray(10 + size + footer);
}

// El audio completo se descarga una vez y se guarda en memoria: así hay
// Content-Length y se puede atender Range (duración y seek en el navegador).
const AUDIO_TTL_MS = 10 * 60 * 1000;
const AUDIO_MAX_ENTRIES = 8;
const audioCache = new Map(); // url -> { promise, at }

async function mapLimit(items, limit, fn) {
  const out = new Array(items.length);
  let next = 0;
  await Promise.all(
    Array.from({ length: Math.min(limit, items.length) }, async () => {
      while (next < items.length) {
        const i = next++;
        out[i] = await fn(items[i], i);
      }
    }),
  );
  return out;
}

async function buildAudio(playlistUrl) {
  const opts = { headers: { 'user-agent': APPLE_UA } };
  const text = await (await fetch(playlistUrl, opts)).text();
  const segments = text
    .split('\n')
    .map((l) => l.trim())
    .filter((l) => l && !l.startsWith('#'))
    .map((l) => new URL(l, playlistUrl));
  if (!segments.length || segments.some((u) => !hostAllowed(u.hostname))) {
    throw new Error('Lista HLS vacía o con hosts no permitidos');
  }
  const duration = [...text.matchAll(/#EXTINF:([0-9.]+)/g)].reduce(
    (sum, m) => sum + Number(m[1]),
    0,
  );
  const parts = await mapLimit(segments, 6, async (url) => {
    const r = await fetch(url, opts);
    if (!r.ok) throw new Error(`Segmento ${r.status}`);
    return stripId3(Buffer.from(await r.arrayBuffer()));
  });
  return { data: Buffer.concat(parts), duration };
}

function getAudio(url) {
  const key = url.href;
  const now = Date.now();
  for (const [k, v] of audioCache) {
    if (now - v.at > AUDIO_TTL_MS) audioCache.delete(k);
  }
  let entry = audioCache.get(key);
  if (!entry) {
    entry = { at: now, promise: buildAudio(url) };
    entry.promise.catch(() => audioCache.delete(key));
    audioCache.set(key, entry);
    while (audioCache.size > AUDIO_MAX_ENTRIES) {
      audioCache.delete(audioCache.keys().next().value);
    }
  }
  return entry.promise;
}

async function streamAudio(req, res, playlistUrl) {
  let audio;
  try {
    audio = await getAudio(playlistUrl);
  } catch (e) {
    return fail(res, 502, `Error al obtener el audio: ${e.message}`);
  }
  const { data, duration } = audio;
  const total = data.length;
  const headers = {
    'content-type': 'audio/aac',
    'accept-ranges': 'bytes',
    'x-audio-duration': duration.toFixed(3),
  };
  let start = 0;
  let end = total - 1;
  let status = 200;
  const m = /^bytes=(\d*)-(\d*)$/.exec(req.headers.range ?? '');
  if (m && (m[1] || m[2])) {
    if (m[1]) {
      start = Number(m[1]);
      if (m[2]) end = Math.min(Number(m[2]), total - 1);
    } else {
      start = Math.max(total - Number(m[2]), 0);
    }
    if (start >= total || start > end) {
      cors(res);
      res.writeHead(416, { 'content-range': `bytes */${total}` });
      return res.end();
    }
    status = 206;
    headers['content-range'] = `bytes ${start}-${end}/${total}`;
  }
  headers['content-length'] = end - start + 1;
  cors(res);
  res.setHeader('access-control-expose-headers', 'content-length, content-range, accept-ranges, content-type, x-audio-duration');
  res.writeHead(status, headers);
  if (req.method === 'HEAD') return res.end();
  res.end(data.subarray(start, end + 1));
}

const server = http.createServer(async (req, res) => {
  if (req.method === 'OPTIONS') {
    cors(res);
    res.writeHead(204, { 'access-control-max-age': '86400' });
    return res.end();
  }
  if (req.method !== 'GET' && req.method !== 'POST') {
    return fail(res, 405, 'Método no permitido');
  }

  let target;
  let isAudio = false;
  try {
    const parsed = new URL(req.url, 'http://x');
    isAudio = parsed.pathname === '/audio';
    target = new URL(parsed.searchParams.get('url'));
  } catch {
    return fail(res, 400, 'Falta o es inválido el parámetro url');
  }
  if (target.protocol !== 'https:' || !hostAllowed(target.hostname)) {
    return fail(res, 403, `Host no permitido: ${target.hostname}`);
  }

  if (isAudio) return streamAudio(req, res, target);

  const headers = {};
  for (const [name, value] of Object.entries(req.headers)) {
    if (name.startsWith('x-proxy-')) headers[name.slice(8)] = value;
    else if (
      FORWARD.has(name) ||
      name.startsWith('x-goog-') ||
      name.startsWith('x-youtube-')
    ) {
      headers[name] = value;
    }
  }
  // El cuerpo llega sin comprimir aunque el cliente declare gzip.
  delete headers['content-encoding'];
  delete headers['accept-encoding'];

  const abort = new AbortController();
  res.on('close', () => abort.abort());

  try {
    const upstream = await fetch(target, {
      method: req.method,
      headers,
      body: req.method === 'POST' ? Readable.toWeb(req) : undefined,
      duplex: req.method === 'POST' ? 'half' : undefined,
      redirect: 'follow',
      signal: abort.signal,
    });

    cors(res);
    const out = {};
    for (const name of ['content-type', 'accept-ranges', 'content-range']) {
      const v = upstream.headers.get(name);
      if (v) out[name] = v;
    }
    // fetch ya descomprime: el tamaño original dejaría de ser válido.
    if (!upstream.headers.get('content-encoding')) {
      const len = upstream.headers.get('content-length');
      if (len) out['content-length'] = len;
    }
    if (process.env.DEBUG) console.log(req.method, target.host + target.pathname, upstream.status);
    res.writeHead(upstream.status, out);
    if (!upstream.body) return res.end();
    Readable.fromWeb(upstream.body).on('error', () => res.destroy()).pipe(res);
  } catch (e) {
    if (abort.signal.aborted) return;
    fail(res, 502, `Error al contactar con el origen: ${e.message}`);
  }
});

server.listen(PORT, () => {
  console.log(`BeatzPro proxy en http://localhost:${PORT}`);
});
