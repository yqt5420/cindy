import fs from '@ohos.file.fs';
import fileUri from '@ohos.file.fileuri';
import hash from '@ohos.file.hash';
import picker from '@ohos.file.picker';
import cameraPicker from '@ohos.multimedia.cameraPicker';
import camera from '@ohos.multimedia.camera';
import image from '@ohos.multimedia.image';
import photo from '@ohos.file.photoAccessHelper';
import util from '@ohos.util';
import rcp from '@hms.collaboration.rcp';
import utd from '@ohos.data.uniformTypeDescriptor';
import { deviceLinkApiBaseUrl, ossApiBaseUrl, uploadPublicAvatar, GROUP_AVATAR_MAX_BYTES } from './protocol.generated';
import { request } from './platform';
import { uploadedFile } from './media';
import { IMAGE_PREPROCESS_MAX_BYTES, planImageUploadPreprocess, renameForImagePreprocess } from './imagePreprocess';

const directory = ctx => ctx.cacheDir + '/attachment-staging';
export const SHARE_RETENTION_MS = 10 * 60 * 1000;
const STAGING_TRANSIENT_FILE = /^(?:[a-f0-9-]{36}|preview-[a-f0-9-]{36}(?:\.[a-z0-9]{1,10})?)$/i;
const SHARE_IMAGE_FILE = /^(?:share-)?[a-f0-9-]{36}\.png$/i;
const TRANSFER_CONNECT_TIMEOUT_MS = 15000;
const TRANSFER_CEILING_TIMEOUT_MS = 3600000;
const TRANSFER_IDLE_TIMEOUT_MS = 60000;
const PRESIGN_MAX_ATTEMPTS = 2;
const UPLOAD_TRANSPORT_ATTEMPTS = 2;
const PUT_RETRY_DELAY_MS = 800;
let shareCleanupTimer = null;
let shareCleanupDueAt = 0;

function isTransientHttpStatus(status) {
  return status === 408 || status === 429 || (status >= 500 && status < 600);
}
function isTransientPresignError(error) {
  return !error?.httpStatus || isTransientHttpStatus(error.httpStatus);
}
function normalizeAccelerateUrl(putUrl, raw) {
  if (typeof raw !== 'string' || !raw || raw === putUrl) return undefined;
  return /^https:\/\/[^\s@/]+\//i.test(raw) ? raw : undefined;
}
function sleepMs(ms) {
  return ms > 0 ? new Promise(resolve => setTimeout(resolve, ms)) : Promise.resolve();
}

async function runRcpTransfer({ createRequest, kind, bindAbort, onProgress, idleTimeoutMs = TRANSFER_IDLE_TIMEOUT_MS }) {
  const session = rcp.createSession();
  let settled = false;
  let idleTimer = null;
  let lastBytes = 0;
  let lastPct = -1;
  let lastNotifyAt = 0;
  let rejectIdle;
  const idlePromise = new Promise((_, reject) => { rejectIdle = reject; });
  const armIdle = () => {
    if (idleTimer) clearTimeout(idleTimer);
    if (!(idleTimeoutMs > 0)) return;
    idleTimer = setTimeout(() => {
      if (settled) return;
      try { session.cancel?.(); } catch { /* ignore */ }
      const err = new Error('传输超时，请检查网络后重试');
      err.code = 'TRANSFER_IDLE_TIMEOUT';
      rejectIdle(err);
    }, idleTimeoutMs);
  };
  const handleProgress = (totalSize, transferredSize) => {
    if (settled) return;
    if (Number.isFinite(transferredSize) && transferredSize > lastBytes) {
      lastBytes = transferredSize;
      armIdle();
    }
    if (onProgress && Number.isFinite(totalSize) && totalSize > 0 && Number.isFinite(transferredSize) && transferredSize >= 0) {
      const pct = Math.min(99, Math.max(0, Math.floor((transferredSize / totalSize) * 100)));
      const now = Date.now();
      if (pct !== lastPct && (pct - lastPct >= 2 || now - lastNotifyAt >= 250)) {
        lastPct = pct;
        lastNotifyAt = now;
        onProgress(pct, transferredSize, totalSize);
      }
    }
  };
  try {
    bindAbort?.(() => { if (!settled) session.cancel?.(); });
    const req = createRequest();
    req.configuration = {
      transfer: { autoRedirect: false, timeout: { connectMs: TRANSFER_CONNECT_TIMEOUT_MS, transferMs: TRANSFER_CEILING_TIMEOUT_MS } },
      tracing: {
        httpEventsHandler: kind === 'download'
          ? { onDownloadProgress: handleProgress }
          : { onUploadProgress: handleProgress },
      },
    };
    armIdle();
    const fetchPromise = session.fetch(req);
    fetchPromise.catch(() => {});
    return await Promise.race([fetchPromise, idlePromise]);
  } finally {
    settled = true;
    if (idleTimer) clearTimeout(idleTimer);
    bindAbort?.(null);
    session.close();
  }
}

// Downsample/compress large photos before upload to match official Android/iOS mobileImagePreprocess.
// Always falls back to the untouched original if anything fails or produces a larger output.
async function maybePreprocessImage(ctx, sourcePath, name, mimeType, size, check) {
  if (!mimeType.startsWith('image/') || mimeType === 'image/gif' || size <= 0 || size > IMAGE_PREPROCESS_MAX_BYTES) return null;
  if (typeof image?.createImageSource !== 'function' || typeof image?.createImagePacker !== 'function') return null;
  let source, pixelMap, packer, outFile, outPath;
  try {
    source = image.createImageSource(sourcePath);
    if (!source) return null;
    const info = await source.getImageInfo();
    check();
    const plan = planImageUploadPreprocess({ mimeType, size, width: info?.size?.width, height: info?.size?.height });
    if (!plan) return null;
    pixelMap = await source.createPixelMap(plan.resize ? { desiredSize: plan.resize } : {});
    check();
    outPath = directory(ctx) + '/' + util.generateRandomUUID(true);
    outFile = await fs.open(outPath, fs.OpenMode.CREATE | fs.OpenMode.WRITE_ONLY);
    packer = image.createImagePacker();
    await packer.packToFile(pixelMap, outFile.fd, { format: plan.mimeType, quality: plan.quality });
    await fs.close(outFile);
    outFile = undefined;
    check();
    const outSize = (await fs.stat(outPath)).size;
    if (Number.isSafeInteger(outSize) && outSize > 0 && outSize < size) {
      return {
        path: outPath,
        size: outSize,
        mimeType: plan.mimeType,
        name: renameForImagePreprocess(name, plan.format),
        ext: plan.format === 'png' ? '.png' : '.jpg',
      };
    }
    await fs.unlink(outPath).catch(() => {});
    return null;
  } catch (error) {
    if (outFile) await fs.close(outFile).catch(() => {});
    if (outPath) await fs.unlink(outPath).catch(() => {});
    if (error?.message === '附件已取消') throw error;
    return null;
  } finally {
    await packer?.release?.().catch?.(() => {});
    await pixelMap?.release?.().catch?.(() => {});
    await source?.release?.().catch?.(() => {});
  }
}

function previewPath(ctx, name) {
  const ext = /\.[a-z0-9]{1,10}$/i.exec(name)?.[0] || '';
  return directory(ctx) + '/preview-' + util.generateRandomUUID(true) + ext;
}
export function newPreviewAsset(ctx, name) { return previewAsset(previewPath(ctx, name)); }
export function newShareImagePath(ctx) {
  return directory(ctx) + '/share-' + util.generateRandomUUID(true) + '.png';
}
function previewAsset(path) {
  return { path, url: fileUri.getUriFromPath(path), dispose: () => fs.unlink(path).catch(() => {}) };
}
export async function readPreviewBytes(path, limit, headOnly = false) {
  const file=await fs.open(path,fs.OpenMode.READ_ONLY);
  try {
    const {size}=await fs.stat(file.fd);
    if (!Number.isSafeInteger(size) || size<0 || (!headOnly && size>limit)) throw Error('PREVIEW_TOO_LARGE');
    const target = headOnly ? Math.min(size, limit) : size;
    const result=new Uint8Array(target);
    let offset=0;
    while(offset<target) {
      const chunk=new ArrayBuffer(Math.min(target-offset,65536));
      const received=await fs.read(file.fd,chunk,{offset,length:chunk.byteLength});
      if(!received) throw Error('READ_FAILED');
      result.set(new Uint8Array(chunk,0,received),offset);
      offset+=received;
    }
    return result.buffer;
  } finally {await fs.close(file);}
}

export async function stageFilePreview(ctx, name, base64) {
  const path = previewPath(ctx, name);
  let file;
  try {
    file = await fs.open(path, fs.OpenMode.CREATE | fs.OpenMode.WRITE_ONLY);
    const bytes = new util.Base64Helper().decodeSync(base64);
    if (await fs.write(file.fd, bytes.buffer) !== bytes.byteLength) throw new Error('INVALID_PREVIEW');
    await fs.close(file); file = undefined;
    return previewAsset(path);
  } catch (error) {
    if (file) await fs.close(file).catch(() => {});
    await fs.unlink(path).catch(() => {});
    throw error;
  }
}
export async function downloadFilePreview(ctx, name, url, expectedSize, onCancel, onProgress) {
  const path = previewPath(ctx, name);
  let cancelled = false;
  let currentAbort = null;
  onCancel?.(() => {
    cancelled = true;
    currentAbort?.();
  });
  let lastError;
  for (let attempt = 0; attempt < UPLOAD_TRANSPORT_ATTEMPTS; attempt++) {
    if (cancelled) throw new Error('下载已取消');
    try {
      const response = await runRcpTransfer({
        kind: 'download',
        bindAbort: fn => { currentAbort = fn; },
        onProgress,
        createRequest: () => {
          const req = new rcp.Request(url, 'GET');
          req.destination = { kind: 'file', file: path };
          return req;
        },
      });
      if (isTransientHttpStatus(response.statusCode) && attempt + 1 < UPLOAD_TRANSPORT_ATTEMPTS && !cancelled) {
        await fs.unlink(path).catch(() => {});
        await sleepMs(PUT_RETRY_DELAY_MS);
        continue;
      }
      if (response.statusCode !== 200 || (Number.isSafeInteger(expectedSize) && (await fs.stat(path)).size !== expectedSize)) {
        throw new Error('INVALID_PREVIEW');
      }
      return previewAsset(path);
    } catch (error) {
      await fs.unlink(path).catch(() => {});
      lastError = error;
      if (!cancelled && error?.code === 'TRANSFER_IDLE_TIMEOUT' && attempt + 1 < UPLOAD_TRANSPORT_ATTEMPTS) {
        await sleepMs(PUT_RETRY_DELAY_MS);
        continue;
      }
      throw error;
    }
  }
  throw lastError;
}

function shareRemainingMs(stat, nowMs, retentionMs) {
  if (retentionMs <= 0) return 0;
  const mtime = stat?.mtime;
  if (!Number.isFinite(mtime) || mtime <= 0) return 0;
  const ageMs = Math.max(0, nowMs - mtime * 1000);
  return ageMs >= retentionMs ? 0 : retentionMs - ageMs + 1000;
}

function clearShareCleanupTimer() {
  if (shareCleanupTimer !== null) {
    clearTimeout(shareCleanupTimer);
    shareCleanupTimer = null;
  }
  shareCleanupDueAt = 0;
}

function armShareCleanup(ctx, delayMs, retentionMs) {
  const dueAt = Date.now() + delayMs;
  if (shareCleanupTimer !== null && shareCleanupDueAt <= dueAt) return;
  clearShareCleanupTimer();
  shareCleanupDueAt = dueAt;
  shareCleanupTimer = setTimeout(() => {
    shareCleanupTimer = null;
    shareCleanupDueAt = 0;
    cleanExpiredShares(ctx, Date.now(), retentionMs).then(({ nextDelayMs }) => {
      if (nextDelayMs > 0) armShareCleanup(ctx, nextDelayMs, retentionMs);
    }).catch(() => {});
  }, delayMs);
}

export function scheduleShareCleanup(ctx, retentionMs = SHARE_RETENTION_MS) {
  armShareCleanup(ctx, Math.max(0, retentionMs) + 1000, retentionMs);
}

export async function cleanExpiredShares(ctx, now = Date.now(), retentionMs = SHARE_RETENTION_MS) {
  const dir = directory(ctx);
  if (!fs.accessSync(dir)) {
    clearShareCleanupTimer();
    return { removed: 0, nextDelayMs: 0 };
  }
  let removed = 0;
  let nextDelayMs = 0;
  for (const name of await fs.listFile(dir)) {
    if (!SHARE_IMAGE_FILE.test(name)) continue;
    const path = dir + '/' + name;
    let remaining = 0;
    try {
      remaining = shareRemainingMs(await fs.stat(path), now, retentionMs);
    } catch {
      continue;
    }
    if (remaining === 0) {
      await fs.unlink(path).catch(() => {});
      removed++;
    } else if (!nextDelayMs || remaining < nextDelayMs) {
      nextDelayMs = remaining;
    }
  }
  if (nextDelayMs === 0) clearShareCleanupTimer();
  return { removed, nextDelayMs };
}

export async function cleanStaging(ctx, now = Date.now(), retentionMs = SHARE_RETENTION_MS) {
  const dir = directory(ctx);
  if (!fs.accessSync(dir)) fs.mkdirSync(dir, true);
  for (const name of await fs.listFile(dir)) {
    if (STAGING_TRANSIENT_FILE.test(name)) await fs.unlink(dir + '/' + name).catch(() => {});
  }
  const { nextDelayMs } = await cleanExpiredShares(ctx, now, retentionMs);
  if (nextDelayMs > 0) armShareCleanup(ctx, nextDelayMs, retentionMs);
}

export async function pickFile(ctx, image, remaining, capture = false) {
  if (capture) {
    const result = await cameraPicker.pick(ctx, [cameraPicker.PickerMediaType.PHOTO], { cameraPosition: camera.CameraPosition.CAMERA_POSITION_BACK });
    return result.resultCode === 0 && result.resultUri ? [result.resultUri] : [];
  }
  if (image) {
    const result = await new photo.PhotoViewPicker().select({ MIMEType: photo.PhotoViewMIMETypes.IMAGE_VIDEO_TYPE, maxSelectNumber: remaining });
    return result.photoUris;
  }
  const result = await new picker.DocumentViewPicker(ctx).select({ maxSelectNumber: 1 });
  return result;
}

export async function uploadFile(ctx, uri, token, transfer, existing, chatApi, displayName, sharedTaskId) {
  const path = directory(ctx) + '/' + util.generateRandomUUID(true);
  let uploadPath = path;
  let processedPath = null;
  let input;
  const check = () => { if (transfer.cancelled) throw new Error('附件已取消'); };
  const idleTimeoutMs = Number.isFinite(transfer.idleTimeoutMs) ? transfer.idleTimeoutMs : TRANSFER_IDLE_TIMEOUT_MS;
  const retryDelayMs = Number.isFinite(transfer.retryDelayMs) ? transfer.retryDelayMs : PUT_RETRY_DELAY_MS;
  try {
    check();
    input = await fs.open(uri, fs.OpenMode.READ_ONLY);
    const stat = await fs.stat(input.fd);
    if (!stat.isFile() || stat.size < 1 || stat.size > 2147483648) throw new Error('请选择 1 字节到 2 GiB 的文件');
    if (chatApi && stat.size > 100 * 1024 * 1024) throw new Error('群附件最大为 100 MiB');
    await fs.copyFile(input.fd, path);
    check();
    let size = (await fs.stat(path)).size;
    if (size !== stat.size) throw new Error('文件已变更，请重新选择');
    let name = (displayName?.split(/[\\/]/).pop() || new fileUri.FileUri(uri).name).replace(/[\u0000-\u001f]/g, '').slice(0,255) || '附件';
    let ext = (/\.[a-z0-9]{1,12}$/i.exec(name)?.[0] || '').toLowerCase();
    let mimeType = 'application/octet-stream';
    if (ext) {
      try {
        const type = utd.getUniformDataTypeByFilenameExtension(ext);
        mimeType = utd.getTypeDescriptor(type)?.mimeTypes?.find(m => m.includes('/') && !m.includes('*')) || mimeType;
      } catch { }
    }
    const preprocessed = await maybePreprocessImage(ctx, path, name, mimeType, size, check);
    if (preprocessed) {
      processedPath = preprocessed.path;
      uploadPath = preprocessed.path;
      size = preprocessed.size;
      name = preprocessed.name;
      ext = preprocessed.ext;
      mimeType = preprocessed.mimeType;
    }
    if (chatApi) {
      const ticket = await chatApi('/media', { operationId: 'media:' + util.generateRandomUUID(true), name, type: mimeType, size });
      if (!/^[a-f0-9-]{36}$/i.test(ticket?.id) || !/^https:\/\/[^\s@/]+\//i.test(ticket?.uploadUrl)) throw new Error('附件上传地址无效');
      check();
      let reply;
      for (let attempt = 0; attempt < UPLOAD_TRANSPORT_ATTEMPTS; attempt++) {
        check();
        try {
          reply = await runRcpTransfer({
            kind: 'upload',
            bindAbort: fn => { transfer.abort = fn; },
            onProgress: transfer.onProgress,
            idleTimeoutMs,
            createRequest: () => new rcp.Request(ticket.uploadUrl, 'PUT', { 'Content-Type': mimeType }, new rcp.UploadFromFile(uploadPath)),
          });
          if (isTransientHttpStatus(reply.statusCode) && attempt + 1 < UPLOAD_TRANSPORT_ATTEMPTS && !transfer.cancelled) {
            await sleepMs(retryDelayMs);
            continue;
          }
          break;
        } catch (error) {
          if (!transfer.cancelled && error?.code === 'TRANSFER_IDLE_TIMEOUT' && attempt + 1 < UPLOAD_TRANSPORT_ATTEMPTS) {
            await sleepMs(retryDelayMs);
            continue;
          }
          throw error;
        }
      }
      if (!reply || reply.statusCode < 200 || reply.statusCode >= 300) throw new Error('群附件上传失败');
      check();
      await chatApi('/media/' + ticket.id + '/complete', { operationId: 'seal:' + ticket.id });
      return { id: ticket.id, name, mimeType, size, ext, category: mimeType.startsWith('image/') ? 'image' : 'file', path: '' };
    }
    const sha256 = (await hash.hash(uploadPath, 'sha256')).toLowerCase();
    check();
    const cached = existing.find(f => f.name === name && f.sha256 === sha256);
    if (cached) return cached;
    const scope = typeof sharedTaskId === 'string' && sharedTaskId ? sharedTaskId : '';
    const fingerprint = (scope ? scope + '/' : '') + sha256 + '/' + name;
    transfer.tickets ??= new Map();
    let target = transfer.tickets.get(fingerprint);
    if (!target || Date.parse(target.expiresAt) <= Date.now() + 15000) {
      const presignBody = { size, ext: ext.slice(1) || 'bin', contentType: mimeType };
      if (scope) presignBody.sharedTaskId = scope;
      let presignError;
      for (let attempt = 0; attempt < PRESIGN_MAX_ATTEMPTS; attempt++) {
        check();
        try {
          const access = await token(); check();
          target = await request(deviceLinkApiBaseUrl + '/api/device-link/media/presign-put', presignBody, access);
          presignError = null;
          break;
        } catch (error) {
          presignError = error;
          if (!transfer.cancelled && isTransientPresignError(error) && attempt + 1 < PRESIGN_MAX_ATTEMPTS) {
            await sleepMs(retryDelayMs);
            continue;
          }
          throw error;
        }
      }
      if (presignError) throw presignError;
      check();
      if (typeof target.key !== 'string' || !target.key || !/^https:\/\//i.test(target.putUrl) ||
          !Number.isFinite(Date.parse(target.expiresAt))) throw new Error('附件服务返回了无效地址');
      const accelerateUrl = normalizeAccelerateUrl(target.putUrl, target.accelerateUrl);
      target = { ...target, ...(accelerateUrl ? { accelerateUrl } : { accelerateUrl: undefined }) };
      if (transfer.tickets.size >= 20) transfer.tickets.delete(transfer.tickets.keys().next().value);
      transfer.tickets.set(fingerprint, target);
    }
    const headers = { 'Content-Type': mimeType, 'x-oss-object-acl': 'private' };
    let reply;
    for (let attempt = 0; attempt < UPLOAD_TRANSPORT_ATTEMPTS; attempt++) {
      check();
      const putUrl = attempt > 0 && target.accelerateUrl ? target.accelerateUrl : target.putUrl;
      try {
        reply = await runRcpTransfer({
          kind: 'upload',
          bindAbort: fn => { transfer.abort = fn; },
          onProgress: transfer.onProgress,
          idleTimeoutMs,
          createRequest: () => new rcp.Request(putUrl, 'PUT', headers, new rcp.UploadFromFile(uploadPath)),
        });
        if (isTransientHttpStatus(reply.statusCode) && attempt + 1 < UPLOAD_TRANSPORT_ATTEMPTS && !transfer.cancelled) {
          await sleepMs(retryDelayMs);
          continue;
        }
        break;
      } catch (error) {
        const canRetry = !transfer.cancelled && attempt + 1 < UPLOAD_TRANSPORT_ATTEMPTS &&
          (error?.code === 'TRANSFER_IDLE_TIMEOUT' || !!target.accelerateUrl);
        if (canRetry) {
          await sleepMs(retryDelayMs);
          continue;
        }
        throw error;
      }
    }
    if (!reply || reply.statusCode < 200 || reply.statusCode >= 300) {
      if (reply?.statusCode === 403) transfer.tickets.delete(fingerprint);
      throw new Error('上传失败，请重新选择该文件（HTTP ' + (reply?.statusCode ?? 0) + '）');
    }
    check();
    return uploadedFile({ name, ext, size, sha256, mimeType }, target.key);
  } finally {
    transfer.abort = null;
    if (input) await fs.close(input);
    if (processedPath && fs.accessSync(processedPath)) await fs.unlink(processedPath).catch(() => {});
    if (fs.accessSync(path)) await fs.unlink(path);
  }
}

export async function uploadPublicAvatarFile(ctx, uri, token, current = () => true) {
  const dir = directory(ctx);
  if (!fs.accessSync(dir)) fs.mkdirSync(dir, true);
  const path = dir + '/' + util.generateRandomUUID(true);
  let input, session;
  try {
    input = await fs.open(uri, fs.OpenMode.READ_ONLY);
    const stat = await fs.stat(input.fd);
    if (!stat.isFile() || stat.size < 1 || stat.size > GROUP_AVATAR_MAX_BYTES) throw new Error('AVATAR_TOO_LARGE');
    await fs.copyFile(input.fd, path);
    const size = (await fs.stat(path)).size;
    if (size !== stat.size) throw new Error('PROFILE_AVATAR_UPLOAD_FAILED');
    const name = new fileUri.FileUri(uri).name || '';
    const ext = (/\.[a-z0-9]{1,12}$/i.exec(name)?.[0] || '').toLowerCase();
    let rawMime = '';
    if (ext) {
      try {
        const type = utd.getUniformDataTypeByFilenameExtension(ext);
        rawMime = utd.getTypeDescriptor(type)?.mimeTypes?.find(m => m === 'image/png' || m === 'image/jpeg') || '';
      } catch { }
    }
    const mimeType = rawMime === 'image/png' || ext === '.png'
      ? 'image/png'
      : (rawMime === 'image/jpeg' || ext === '.jpg' || ext === '.jpeg' ? 'image/jpeg' : '');
    if (!mimeType) throw new Error('PROFILE_AVATAR_UPLOAD_FAILED');
    const base = String(ossApiBaseUrl || '').replace(/\/$/, '');
    if (!/^https:\/\//i.test(base)) throw new Error('PROFILE_AVATAR_UPLOAD_FAILED');
    return await uploadPublicAvatar({
      current,
      presign: async body => request(base + '/api/oss/presign-put', body, await token()),
      put: async (putUrl, stagedPath, headers) => {
        session = rcp.createSession();
        const merged = { 'Content-Type': mimeType, ...headers };
        const req = new rcp.Request(putUrl, 'PUT', merged, new rcp.UploadFromFile(stagedPath));
        req.configuration = { transfer: { autoRedirect: false, timeout: { connectMs: 15000, transferMs: 120000 } } };
        const reply = await session.fetch(req);
        if (reply.statusCode < 200 || reply.statusCode >= 300) throw new Error('PROFILE_AVATAR_UPLOAD_FAILED');
      },
    }, { uri: path, size, mimeType });
  } finally {
    if (session) session.close();
    if (input) await fs.close(input);
    if (fs.accessSync(path)) await fs.unlink(path);
  }
}
