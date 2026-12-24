import { feedbackError } from './interfaceFeedback';
import rcp from '@hms.collaboration.rcp';
import http from '@ohos.net.http';
import webSocket from '@ohos.net.webSocket';
import asset from '@ohos.security.asset';
import util from '@ohos.util';
import preferences from '@ohos.data.preferences';
import { BOT_AVATAR_MAX_BYTES, authApiBaseUrl, deviceLinkApiBaseUrl } from './protocol.generated';

export const relayUrl = deviceLinkApiBaseUrl.replace(/^https:/, 'wss:') + '/api/device-link/ws';
export const accountUrl = authApiBaseUrl;
export const directoryUrl = deviceLinkApiBaseUrl + '/api/device-link/devices';

export async function request(url, body, token, method, chatActor) {
  const client = http.createHttp();
  try {
    const headers = { 'Content-Type': 'application/json' };
    if (chatActor) headers['X-Chat-Actor'] = chatActor;
    if (token) headers.Authorization = 'Bearer ' + token;
    const response = await client.request(url, {
      method: method || (body ? http.RequestMethod.POST : http.RequestMethod.GET),
      header: headers,
      extraData: body ? JSON.stringify(body) : undefined,
      connectTimeout: 12000, readTimeout: 15000,
      maxRedirects: 0, usingCache: false, maxLimit: 2 * 1024 * 1024
    });
    if (response.responseCode < 200 || response.responseCode >= 300) {
      const error = feedbackError('http_error', String(response.responseCode));
      error.httpStatus = response.responseCode;
      try {
        const body = JSON.parse(response.result);
        const code = body?.error?.code ?? body?.code;
        if (code === 'HOME_DEVICE_CONFLICT') error.homeDeviceId = body?.error?.details?.homeDeviceId ?? body?.details?.homeDeviceId;
        if (typeof code === 'string' && /^[A-Z_]{1,64}$/.test(code)) error.code = code;
      } catch { }
      throw error;
    }
    return response.result ? JSON.parse(response.result) : {};
  } finally {
    client.destroy();
  }
}

export async function downloadAvatarBytes(address) {
  const client = http.createHttp();
  try {
    const response = await client.request(address, {
      expectDataType: http.HttpDataType.ARRAY_BUFFER, maxLimit: BOT_AVATAR_MAX_BYTES,
      maxRedirects: 0, usingCache: false, connectTimeout: 8000, readTimeout: 12000
    });
    if (response.responseCode !== 200) {
      throw Object.assign(new Error('Avatar download failed'), { httpStatus: response.responseCode });
    }
    if (!(response.result instanceof ArrayBuffer)) return null;
    return new Uint8Array(response.result);
  } finally { client.destroy(); }
}

export async function readSession(key = 'cn.session') {
  const alias = new util.TextEncoder().encodeInto(key);
  try {
    const rows = await asset.query(new Map([[asset.Tag.ALIAS, alias], [asset.Tag.RETURN_TYPE, asset.ReturnType.ALL]]));
    return JSON.parse(util.TextDecoder.create('utf-8').decodeWithStream(rows[0].get(asset.Tag.SECRET)));
  } catch (error) {
    if (error.code === asset.ErrorCode.NOT_FOUND) return null;
    throw new Error('无法读取安全存储');
  }
}

export async function saveSession(value, key = 'cn.session') {
  const alias = new util.TextEncoder().encodeInto(key);
  const query = new Map([[asset.Tag.ALIAS, alias]]);
  if (!value) {
    try { await asset.remove(query); }
    catch (error) { if (error.code !== asset.ErrorCode.NOT_FOUND) throw error; }
    return;
  }
  query.set(asset.Tag.SECRET, new util.TextEncoder().encodeInto(JSON.stringify(value)));
  query.set(asset.Tag.ACCESSIBILITY, asset.Accessibility.DEVICE_UNLOCKED);
  query.set(asset.Tag.CONFLICT_RESOLUTION, asset.ConflictResolution.OVERWRITE);
  await asset.add(query);
}

export async function patchSelfName(deviceId, name, token) {
  const session = rcp.createSession();
  try {
    const req = new rcp.Request(directoryUrl + '/' + encodeURIComponent(deviceId), 'PATCH',
      { Authorization: 'Bearer ' + token, 'Content-Type': 'application/json' }, JSON.stringify({ name }));
    req.configuration = { transfer: { autoRedirect: false, timeout: { connectMs: 12000, transferMs: 12000 } } };
    const response = await session.fetch(req);
    if (response.statusCode !== 200) {
      const error = feedbackError('http_error', String(response.statusCode));
      error.httpStatus = response.statusCode;
      throw error;
    }
    return response.toJSON();
  } finally { session.close(); }
}

export function notificationPreferences(context) {
  return preferences.getPreferencesSync(context, { name: 'notification_display' });
}

export function homeDisplayPreferences(context) {
  return preferences.getPreferencesSync(context, { name: 'home_display' });
}

export async function deviceIdentity(context) {
  const prefs = await preferences.getPreferences(context, 'device');
  let id = await prefs.get('id', '');
  if (!id) {
    id = util.generateRandomUUID(true);
    await prefs.put('id', id);
    await prefs.flush();
  }
  return id;
}

export function createSocket(url, headers) {
  const socket = webSocket.createWebSocket();
  const handlers = new Map();
  const emit = (name, ...args) => {
    for (const fn of (handlers.get(name) || []).slice()) {
      try { fn(...args); } catch { /* Listener errors must not break socket teardown. */ }
    }
  };
  let closed = false;
  let errorCloseTimer = null;
  let decoder = null;
  const detach = () => {
    try { socket.off('open'); } catch {}
    try { socket.off('message'); } catch {}
    try { socket.off('close'); } catch {}
    try { socket.off('error'); } catch {}
  };
  const finish = (code, reason) => {
    if (closed) return;
    closed = true;
    if (errorCloseTimer) { clearTimeout(errorCloseTimer); errorCloseTimer = null; }
    detach();
    emit('close', typeof code === 'number' ? code : 1006, typeof reason === 'string' ? reason : '');
  };
  const errorMessage = (err, fallback) => {
    if (!err) return fallback;
    const detail = typeof err.message === 'string' && err.message ? err.message : '';
    const code = err.code !== undefined ? String(err.code) : '';
    return detail && code ? `${detail} (${code})` : (detail || code || fallback);
  };
  socket.on('open', () => {
    if (!closed) emit('open');
  });
  socket.on('message', (_, data) => {
    if (closed) return;
    if (typeof data === 'string') {
      emit('message', data);
    } else if (data instanceof ArrayBuffer) {
      try {
        decoder ||= util.TextDecoder.create('utf-8');
        emit('message', decoder.decodeWithStream(new Uint8Array(data)));
      } catch { /* Ignore non-UTF8 binary frames. */ }
    }
  });
  socket.on('close', (_, result) => finish(result?.code, result?.reason));
  socket.on('error', (err) => {
    if (closed) return;
    const msg = errorMessage(err, 'relay socket error');
    const wrapped = feedbackError('relay_error');
    wrapped.message = msg;
    emit('error', wrapped);
    // HarmonyOS @ohos.net.webSocket can emit 'error' without a matching 'close' on TCP RST /
    // write failure, leaving a half-open zombie socket until the 20s heartbeat watchdog fires.
    if (!errorCloseTimer) {
      errorCloseTimer = setTimeout(() => {
        errorCloseTimer = null;
        if (closed) return;
        socket.close().catch(() => {});
        finish(1006, msg);
      }, 150);
    }
  });
  // Defer connect to a microtask so DeviceLinkClient always attaches open/message/close/error
  // listeners before synchronous failures can emit.
  Promise.resolve().then(() => {
    if (closed) return;
    socket.connect(url, { header: headers }).catch((err) => {
      if (closed) return;
      const msg = errorMessage(err, 'connection failed');
      const wrapped = feedbackError('relay_failed');
      wrapped.message = msg;
      emit('error', wrapped);
      finish(1006, msg);
    });
  });
  const shutdown = (code, reason) => {
    if (closed) return;
    closed = true;
    if (errorCloseTimer) { clearTimeout(errorCloseTimer); errorCloseTimer = null; }
    detach();
    const opts = typeof code === 'number' ? { code, reason: typeof reason === 'string' ? reason : '' } : undefined;
    (opts ? socket.close(opts) : socket.close()).catch(() => {});
  };
  return {
    on(name, fn) { handlers.set(name, [...(handlers.get(name) || []), fn]); },
    send(data) {
      if (closed) return;
      socket.send(data).catch((err) => {
        if (closed) return;
        const msg = errorMessage(err, 'socket send failed');
        socket.close().catch(() => {});
        finish(1006, msg);
      });
    },
    close(code, reason) { shutdown(code, reason); },
    terminate() { shutdown(1006, 'terminated'); }
  };
}
