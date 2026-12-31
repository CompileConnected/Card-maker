import { lookup } from 'node:dns/promises';
import http from 'node:http';
import https from 'node:https';
import net from 'node:net';

// Stay safely below Vercel's 4.5 MB serverless response payload limit.
const MAX_BYTES = 4 * 1024 * 1024;
const MAX_REDIRECTS = 5;
const TIMEOUT_MS = 12_000;

function isPrivateOrBlockedIpv4(ip) {
  const parts = ip.split('.').map(Number);
  if (parts.length !== 4 || parts.some((n) => Number.isNaN(n) || n < 0 || n > 255)) {
    return true;
  }
  const [a, b] = parts;
  if (a === 0 || a === 10 || a === 127) return true;
  if (a === 100 && b >= 64 && b <= 127) return true; // CGNAT
  if (a === 169 && b === 254) return true; // Link-local / cloud metadata
  if (a === 172 && b >= 16 && b <= 31) return true;
  if (a === 192 && b === 168) return true;
  if (a >= 224) return true; // Multicast / reserved
  return false;
}

function isBlockedAddress(address) {
  const normalized = address.toLowerCase();
  const family = net.isIP(normalized);
  if (family === 4) return isPrivateOrBlockedIpv4(normalized);
  if (family === 6) {
    if (normalized === '::' || normalized === '::1') return true;
    // IPv4-mapped IPv6 (e.g. ::ffff:127.0.0.1)
    if (normalized.startsWith('::ffff:')) {
      const mapped = normalized.slice('::ffff:'.length);
      if (net.isIP(mapped) === 4) return isPrivateOrBlockedIpv4(mapped);
    }
    if (normalized.startsWith('fc') || normalized.startsWith('fd')) return true; // ULA
    if (normalized.startsWith('fe8') || normalized.startsWith('fe9') || normalized.startsWith('fea') || normalized.startsWith('feb')) {
      return true; // Link-local
    }
    if (normalized.startsWith('ff')) return true; // Multicast
    return false;
  }
  return true;
}

async function assertPublicHost(url) {
  const host = url.hostname.replace(/^\[|\]$/g, '');
  if (!host) throw new Error('Invalid host.');
  if (host === 'localhost' || host.endsWith('.localhost')) {
    throw new Error('Blocked host.');
  }
  const ipFamily = net.isIP(host);
  if (ipFamily) {
    if (isBlockedAddress(host)) throw new Error('Blocked IP address.');
    return [{ address: host, family: ipFamily }];
  }
  const records = await lookup(host, { all: true });
  if (!records.length) throw new Error('Could not resolve host.');
  for (const record of records) {
    if (isBlockedAddress(record.address)) {
      throw new Error('Blocked IP address.');
    }
  }
  return records.map(({ address, family }) => ({ address, family }));
}

function createPinnedLookup(records) {
  return (_hostname, options, callback) => {
    const opts = typeof options === 'function' ? {} : (options ?? {});
    const cb = typeof options === 'function' ? options : callback;
    const requestedFamily = opts.family === 4 || opts.family === 6 ? opts.family : 0;
    const candidates = requestedFamily
      ? records.filter((record) => record.family === requestedFamily)
      : records;
    if (!candidates.length) {
      const err = new Error('No validated address for requested family.');
      err.code = 'ENOTFOUND';
      cb(err);
      return;
    }
    if (opts.all === true) {
      cb(
        null,
        candidates.map(({ address, family }) => ({ address, family })),
      );
      return;
    }
    cb(null, candidates[0].address, candidates[0].family);
  };
}

function requestPinned(url, records, deadlineMs) {
  const remainingMs = deadlineMs - Date.now();
  if (remainingMs <= 0) {
    const err = new Error('Timed out while loading the image.');
    err.name = 'TimeoutError';
    return Promise.reject(err);
  }
  const isHttps = url.protocol === 'https:';
  const transport = isHttps ? https : http;
  const host = url.hostname.replace(/^\[|\]$/g, '');
  const port = url.port ? Number(url.port) : isHttps ? 443 : 80;
  const path = `${url.pathname}${url.search}`;
  const options = {
    protocol: url.protocol,
    hostname: host,
    port,
    path,
    method: 'GET',
    lookup: createPinnedLookup(records),
    headers: {
      Host: url.host,
      'User-Agent': 'CardmakerImageProxy/1.0',
      Accept: 'image/png,image/jpeg,image/*;q=0.8',
    },
    ...(isHttps && !net.isIP(host) ? { servername: host } : {}),
  };

  return new Promise((resolve, reject) => {
    let settled = false;
    const req = transport.request(options, (response) => {
      if (settled) {
        response.destroy();
        return;
      }
      settled = true;
      resolve({ response, timer });
    });
    const timer = setTimeout(() => {
      const err = new Error('Timed out while loading the image.');
      err.name = 'TimeoutError';
      req.destroy(err);
    }, remainingMs);
    timer.unref?.();
    req.on('error', (error) => {
      clearTimeout(timer);
      if (settled) return;
      settled = true;
      reject(error);
    });
    req.end();
  });
}

function detectImageMime(bytes) {
  if (
    bytes.length >= 8 &&
    bytes[0] === 0x89 &&
    bytes[1] === 0x50 &&
    bytes[2] === 0x4e &&
    bytes[3] === 0x47 &&
    bytes[4] === 0x0d &&
    bytes[5] === 0x0a &&
    bytes[6] === 0x1a &&
    bytes[7] === 0x0a
  ) {
    return 'image/png';
  }
  if (bytes.length >= 3 && bytes[0] === 0xff && bytes[1] === 0xd8 && bytes[2] === 0xff) {
    return 'image/jpeg';
  }
  return null;
}

function applyCors(req, res) {
  const origin = req.headers.origin;
  if (!origin) return;
  try {
    const originUrl = new URL(origin);
    const originHost = originUrl.host.toLowerCase();
    const originHostname = originUrl.hostname.toLowerCase();
    const rawHostHeader = req.headers['x-forwarded-host'] || req.headers.host || '';
    const firstHost = (Array.isArray(rawHostHeader) ? rawHostHeader[0] : String(rawHostHeader))
      .split(',')[0]
      .trim()
      .toLowerCase();
    const isLocal =
      originHostname === 'localhost' ||
      originHostname === '127.0.0.1' ||
      originHostname === '[::1]' ||
      originHostname === '::1';
    if ((firstHost && originHost === firstHost) || isLocal) {
      res.setHeader('Access-Control-Allow-Origin', origin);
      res.setHeader('Vary', 'Origin');
      res.setHeader('Access-Control-Allow-Methods', 'GET, OPTIONS');
    }
  } catch {
    // Ignore malformed Origin header.
  }
}

function readBoundedBytes(response, timer, deadlineMs) {
  const contentLength = response.headers['content-length'];
  if (contentLength) {
    const declared = Number(Array.isArray(contentLength) ? contentLength[0] : contentLength);
    if (Number.isFinite(declared) && declared > MAX_BYTES) {
      clearTimeout(timer);
      response.destroy();
      return Promise.resolve({ tooLarge: true, bytes: null });
    }
  }
  const remainingMs = deadlineMs - Date.now();
  if (remainingMs <= 0) {
    clearTimeout(timer);
    response.destroy();
    const err = new Error('Timed out while loading the image.');
    err.name = 'TimeoutError';
    return Promise.reject(err);
  }

  return new Promise((resolve, reject) => {
    const chunks = [];
    let total = 0;
    let settled = false;
    const bodyTimer = setTimeout(() => {
      if (settled) return;
      settled = true;
      const err = new Error('Timed out while loading the image.');
      err.name = 'TimeoutError';
      response.destroy(err);
      reject(err);
    }, remainingMs);
    bodyTimer.unref?.();

    const finish = (fn, value) => {
      if (settled) return;
      settled = true;
      clearTimeout(timer);
      clearTimeout(bodyTimer);
      fn(value);
    };

    response.on('data', (chunk) => {
      if (settled) return;
      const buf = Buffer.isBuffer(chunk) ? chunk : Buffer.from(chunk);
      total += buf.byteLength;
      if (total > MAX_BYTES) {
        finish(resolve, { tooLarge: true, bytes: null });
        response.destroy();
        return;
      }
      chunks.push(buf);
    });
    response.on('end', () => {
      finish(resolve, { tooLarge: false, bytes: Buffer.concat(chunks, total) });
    });
    response.on('error', (error) => {
      finish(reject, error);
    });
    response.on('aborted', () => {
      finish(reject, new Error('Upstream response aborted.'));
    });
  });
}

export default async function handler(req, res) {
  applyCors(req, res);

  if (req.method === 'OPTIONS') {
    res.statusCode = 204;
    res.end();
    return;
  }
  if (req.method !== 'GET') {
    res.statusCode = 405;
    res.setHeader('Content-Type', 'text/plain; charset=utf-8');
    res.end('Method not allowed.');
    return;
  }

  const rawUrl = Array.isArray(req.query?.url) ? req.query.url[0] : req.query?.url;
  if (!rawUrl || typeof rawUrl !== 'string') {
    res.statusCode = 400;
    res.setHeader('Content-Type', 'text/plain; charset=utf-8');
    res.end('Missing url query parameter.');
    return;
  }

  let currentUrl;
  try {
    currentUrl = new URL(rawUrl);
  } catch {
    res.statusCode = 400;
    res.setHeader('Content-Type', 'text/plain; charset=utf-8');
    res.end('Invalid image URL.');
    return;
  }

  try {
    const deadlineMs = Date.now() + TIMEOUT_MS;
    let response;
    let timer;
    for (let hop = 0; hop <= MAX_REDIRECTS; hop++) {
      if (currentUrl.protocol !== 'http:' && currentUrl.protocol !== 'https:') {
        res.statusCode = 400;
        res.setHeader('Content-Type', 'text/plain; charset=utf-8');
        res.end('Only http:// and https:// URLs are supported.');
        return;
      }

      let records;
      try {
        records = await assertPublicHost(currentUrl);
      } catch {
        res.statusCode = 403;
        res.setHeader('Content-Type', 'text/plain; charset=utf-8');
        res.end('URL host is not allowed.');
        return;
      }

      ({ response, timer } = await requestPinned(currentUrl, records, deadlineMs));
      const status = response.statusCode ?? 502;

      if (status >= 300 && status < 400) {
        const rawLocation = response.headers.location;
        const location = Array.isArray(rawLocation) ? rawLocation[0] : rawLocation;
        clearTimeout(timer);
        response.resume();
        if (!location || hop === MAX_REDIRECTS) {
          res.statusCode = 502;
          res.setHeader('Content-Type', 'text/plain; charset=utf-8');
          res.end('Too many redirects while loading the image.');
          return;
        }
        currentUrl = new URL(location, currentUrl);
        continue;
      }
      break;
    }

    const status = response?.statusCode ?? 502;
    if (!response || status < 200 || status >= 300) {
      if (timer) clearTimeout(timer);
      response?.resume();
      res.statusCode = 502;
      res.setHeader('Content-Type', 'text/plain; charset=utf-8');
      res.end(`Upstream server returned HTTP ${status}.`);
      return;
    }

    const { tooLarge, bytes } = await readBoundedBytes(response, timer, deadlineMs);
    if (tooLarge) {
      res.statusCode = 413;
      res.setHeader('Content-Type', 'text/plain; charset=utf-8');
      res.end(
        'Remote image exceeds the 4 MB proxy limit. Download it and upload via Local file to compress up to 50 MB.',
      );
      return;
    }
    if (!bytes || bytes.byteLength === 0) {
      res.statusCode = 502;
      res.setHeader('Content-Type', 'text/plain; charset=utf-8');
      res.end('The URL returned an empty response.');
      return;
    }

    const mime = detectImageMime(bytes);
    if (!mime) {
      res.statusCode = 415;
      res.setHeader('Content-Type', 'text/plain; charset=utf-8');
      res.end('Only PNG and JPEG images are supported.');
      return;
    }

    res.statusCode = 200;
    res.setHeader('Content-Type', mime);
    res.setHeader('Content-Length', String(bytes.byteLength));
    res.setHeader('Cache-Control', 'public, max-age=3600, s-maxage=3600');
    res.setHeader('X-Content-Type-Options', 'nosniff');
    res.end(bytes);
  } catch (error) {
    const timedOut = error?.name === 'TimeoutError' || error?.name === 'AbortError';
    res.statusCode = timedOut ? 504 : 502;
    res.setHeader('Content-Type', 'text/plain; charset=utf-8');
    res.end(
      timedOut
        ? 'Timed out while loading the image.'
        : 'Could not fetch this image from the remote server.',
    );
  }
}
