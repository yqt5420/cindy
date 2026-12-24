import { request as httpRequest } from './platform';
import { openControllerLink } from './controllerLink';
import { decodeBase64ToBytes, decodeGzipBase64Text, decodeUtf8Bytes } from './transferCodec';
import { deviceLinkApiBaseUrl, resolveDesktopIceServers, REMOTE_DESKTOP_ICE_CONFIG_PATH, REMOTE_DESKTOP_MAX_CLIPBOARD_CHARS, RemoteDesktopViewerSession, REMOTE_DESKTOP_CHANNEL, REMOTE_DESKTOP_MAX_FRAME_BYTES,
  filterFileNameMatches, FILE_INLINE_MAX_BYTES, DEVICE_LINK_MEDIA_FETCH_CHANNEL, buildLegacyAttachmentOssRef, exportDeviceFile,
  normalizeRemoteOpDirEntries, buildFileBrowserGridItems, PROJECT_ALIASES_GET_CHANNEL, parseHostProjectAliasesSnapshot, projectAliasComparisonKey, resolveProjectIcon,
  PROJECT_AUTO_ICON_CHANNEL, PROJECT_ICON_IMAGE_CHANNEL, isProjectImage, isProjectImageDraft, parseProjectLetters, parseAutomaticProjectIcon,
  defaultProjectLetters, defaultProjectColor, projectDirectoryName } from './protocol.generated';

export function defaultProjectMark(projectName = '') {
  const name = typeof projectName === 'string' ? projectName.trim() : '';
  if (!name) return {};
  return { letters: defaultProjectLetters(name), color: defaultProjectColor(name) };
}

export async function projectMark(invoke, projectKey, owner, fallbackName = '') {
  const directoryName = fallbackName || projectDirectoryName(String(projectKey || '').replace(/^(?:local:|remote:[^:]+:)/, ''));
  const info = parseHostProjectAliasesSnapshot(await invoke(PROJECT_ALIASES_GET_CHANNEL, []));
  if (!info || (info.ownerStamp && info.ownerStamp.dataOwnerId !== owner)) return defaultProjectMark(directoryName);
  const comparison = projectAliasComparisonKey(projectKey, info.platform);
  const alias = info.aliases.find(row => projectAliasComparisonKey(row.projectKey, info.platform) === comparison)?.alias || '';
  const label = alias || directoryName;
  const value = resolveProjectIcon(info, projectKey);
  if (isProjectImage(value)) {
    let image;
    try {
      image = await invoke(PROJECT_ICON_IMAGE_CHANNEL, [{ projectKey, format: 'webp', maxSize: 96 }]);
    } catch (error) {
      if (error?.code !== 'INVALID_PARAMS') throw error;
      image = await invoke(PROJECT_ICON_IMAGE_CHANNEL, [{ projectKey }]);
    }
    if (isProjectImageDraft(image)) return { image };
  } else if (!value && info.settingsVersion >= 4) {
    let rawIcon;
    try {
      rawIcon = await invoke(PROJECT_AUTO_ICON_CHANNEL, [{ projectKey, format: 'webp', maxSize: 96 }]);
    } catch (error) {
      if (error?.code !== 'INVALID_PARAMS') throw error;
      rawIcon = await invoke(PROJECT_AUTO_ICON_CHANNEL, [{ projectKey }]);
    }
    const result = parseAutomaticProjectIcon(rawIcon);
    if (result?.image && !result.candidate) return { image: result.image };
  }
  const parsed = parseProjectLetters(value);
  if (parsed) return { letters: parsed.text, color: parsed.color };
  if (!value || isProjectImage(value) || isProjectImageDraft(value)) return defaultProjectMark(label);
  if (value.startsWith('symbol:')) return {};
  return { emoji: value };
}

export function desktopViewer(workspace, host = workspace.state.device, devicePageCurrent) {
  const { version, client } = workspace;
  const owner = workspace.session?.id;
  const task = workspace.state.task;
  const current = () => workspace.client === client && workspace.session?.id === owner && (devicePageCurrent ? devicePageCurrent() :
    workspace.version === version && workspace.state.device === host && workspace.state.task === task && workspace.state.linked);
  const request = async (operation, beforeSend) => {
    const guard = () => {
      if (workspace.session?.id !== owner || (operation.op !== 'stop' && !current())) throw new Error('DESKTOP_VIDEO_STOPPED');
      beforeSend?.();
    };
    guard();
    const reply = await client.invoke(host, { channel: REMOTE_DESKTOP_CHANNEL, args: [operation] }, undefined, { beforeDispatch: guard });
    if (!reply.ok) {
      const code = reply.error?.message?.match(/\bDESKTOP_[A-Z_]+\b/)?.[0] || reply.error?.code;
      throw new Error(code || 'DESKTOP_UNAVAILABLE');
    }
    return reply.result;
  };
  const session = new RemoteDesktopViewerSession(request);
  let capabilities;
  let sequence = 0;
  let controlEpoch = 0;
  let accepting = false;
  let queue = Promise.resolve();
  const cancelInput = () => { accepting = false; controlEpoch++; };
  return {
    async connect(displayId) {
      cancelInput();
      if (devicePageCurrent && !client.isLinkReady(host)) {
        if (!current()) throw new Error('DESKTOP_VIDEO_STOPPED');
        await openControllerLink(client, host);
        if (!current()) throw new Error('DESKTOP_VIDEO_STOPPED');
      }
      const { caps, lease } = await session.connect({ displayId, isCurrent: current, control: !displayId });
      capabilities=caps;
      accepting = lease.controlling;
      return { canControl: !!caps.canControl, controlling: accepting, width: lease.display.width, height: lease.display.height,
        displays:caps.displays.map(d=>({id:d.id,title:d.name||d.id,detail:d.width&&d.height?`${d.width} × ${d.height}`:''})),
        displayId:lease.display.id||caps.displays[0]?.id,clipboard:caps.clipboardText===true,
        platform:typeof caps.platform==='string'?caps.platform:'',
        switchInputSourceSupported:caps.switchInputSource===true,
        extendedKeys:caps.extendedKeys===true,
        windowActions:caps.windowActions===true,
        videoSettings:caps.videoSettings===true,
        systemAudio:caps.systemAudio===true,
        displayModes:caps.displayModes===true,
        viewerDisplay:caps.viewerDisplay===true,
        liveDisplaySwitch:caps.liveDisplaySwitch===true,
        autoControl:caps.autoControl===true,
        privacyScreen:caps.privacyScreen===true,
        hostMute:caps.hostMute===true,
        lockOnExit:caps.lockOnExit===true };
    },
    async control(enabled) {
      cancelInput();
      const epoch = controlEpoch;
      const reply = await session.control(enabled);
      if (epoch !== controlEpoch || !current()) return false;
      accepting = enabled && reply.controlling;
      return accepting;
    },
    async heartbeat() {
      const result = await session.heartbeat();
      if (!result.controlling && accepting) cancelInput();
      return accepting;
    },
    nextSequence() {
      const lease = session.lease;
      if (!accepting || !lease?.controlling || !current()) return 0;
      return ++sequence;
    },
    input(events) {
      const lease = session.lease;
      if (!accepting || !lease?.controlling || !current()) return Promise.reject(new Error('DESKTOP_VIEW_ONLY'));
      const epoch = controlEpoch;
      const check = () => {
        if (!accepting || epoch !== controlEpoch || session.lease !== lease || !lease.controlling || !current()) throw new Error('DESKTOP_VIEW_ONLY');
      };
      const dispatch = async () => {
        check();
        try { await request({ op: 'input', lease: lease.lease, sequence: ++sequence, events }, check); }
        catch (error) {
          if (epoch === controlEpoch) cancelInput();
          throw error;
        }
      };
      const result = queue.then(dispatch);
      queue = result.catch(() => {});
      return result;
    },
    async switchInputSource() {
      const lease = session.lease, epoch = controlEpoch;
      if (!accepting || !lease?.controlling || !current()) throw new Error('DESKTOP_VIEW_ONLY');
      if (capabilities?.switchInputSource) {
        const switched = await session.switchInputSource().catch(() => false);
        if (epoch !== controlEpoch || !current() || session.lease !== lease) return false;
        if (switched) return true;
      }
      if (!accepting || epoch !== controlEpoch || !current() || session.lease !== lease || !lease.controlling) throw new Error('DESKTOP_VIEW_ONLY');
      const keys = capabilities?.platform === 'win32' ? ['MetaLeft', 'Space'] : ['ControlLeft', 'Space'];
      await this.input([
        ...keys.map(code => ({ kind: 'key', code, down: true })),
        ...[...keys].reverse().map(code => ({ kind: 'key', code, down: false })),
      ]);
      return true;
    },
    async iceServers() {
      const lease=session.lease;
      const servers=await resolveDesktopIceServers(async()=>{
        const token=await workspace.token();
        if(!lease || !current() || session.lease!==lease)throw new Error('DESKTOP_VIDEO_STOPPED');
        return httpRequest(deviceLinkApiBaseUrl+REMOTE_DESKTOP_ICE_CONFIG_PATH,null,token);
      });
      if(!lease || !current() || session.lease!==lease)throw new Error('DESKTOP_VIDEO_STOPPED');
      return JSON.stringify(servers);
    },
    async offer(sdp, settings) {
      const lease=session.lease;
      if(!lease || !current() || typeof sdp!=='string' || !sdp || sdp.length>64000)throw new Error('DESKTOP_VIDEO_STOPPED');
      const payload = { op: 'offer', lease: lease.lease, sdp };
      if (capabilities?.cursorOverlay === true) payload.cursorOverlay = true;
      if (settings && capabilities?.videoSettings === true) {
        const quality = settings.quality === 'saver' || settings.quality === 'hd' ? settings.quality : 'auto';
        const fps = settings.fps === 60 ? 60 : 30;
        const audio = settings.audio === true && capabilities?.systemAudio === true;
        const bitrate = quality === 'saver' ? 2000000 : quality === 'hd' ? 20000000 : 0;
        payload.settings = { fps, quality, audio, bitrate };
      }
      let result;
      try {
        result = await request(payload);
      } catch (error) {
        if (error?.message === 'DESKTOP_LOCK_SCREEN_SERVICE_REQUIRED') throw error;
        if (!payload.settings && !payload.cursorOverlay) throw error;
        result = await request({ op: 'offer', lease: lease.lease, sdp });
      }
      if(lease!==session.lease || !current() || typeof result?.sdp!=='string' || result.sdp.length>64000)throw new Error('DESKTOP_VIDEO_STOPPED');
      return result.sdp;
    },
    async windowAction(action, id) {
      const lease = session.lease;
      if (!lease || !current()) throw new Error('DESKTOP_VIDEO_STOPPED');
      if (capabilities?.windowActions !== true) throw new Error('DESKTOP_UNSUPPORTED');
      return request({ op: 'windowAction', lease: lease.lease, action, ...(id ? { id } : {}) });
    },
    async displayModes() {
      const lease = session.lease;
      if (!lease || !current() || capabilities?.displayModes !== true) return [];
      const res = await request({ op: 'displayModes', lease: lease.lease });
      const items = Array.isArray(res) ? res : Array.isArray(res?.modes) ? res.modes : [];
      return items
        .filter(m => m && typeof m.id === 'string' && Number.isFinite(m.width) && Number.isFinite(m.height))
        .map(m => ({ id: m.id, width: m.width, height: m.height, current: m.current === true, native: m.native === true }));
    },
    async fitDisplay(width, height, restore = false, modeId) {
      const lease = session.lease;
      if (!lease || !current()) throw new Error('DESKTOP_VIDEO_STOPPED');
      const keepVideo = capabilities?.liveDisplaySwitch === true;
      const autoControl = capabilities?.autoControl === true && accepting;
      const next = await session.fitDisplay(width, height, restore, modeId, keepVideo, autoControl);
      accepting = next.controlling === true;
      return {
        width: next.display.width,
        height: next.display.height,
        controlling: accepting,
        videoKept: next.videoKept === true,
      };
    },
    async setPrivacyScreen(enabled) {
      const lease = session.lease;
      if (!lease || !current() || capabilities?.privacyScreen !== true) return;
      await request({ op: 'privacyScreen', lease: lease.lease, enabled: !!enabled });
    },
    async setHostMute(enabled) {
      const lease = session.lease;
      if (!lease || !current() || capabilities?.hostMute !== true) return;
      await request({ op: 'hostMute', lease: lease.lease, enabled: !!enabled });
    },
    async clipboard(action,text) {
      const lease=session.lease,epoch=controlEpoch;
      const guard=()=>{if (!capabilities?.clipboardText || !lease?.controlling || !accepting || epoch!==controlEpoch ||
        !current() || lease!==session.lease)throw new Error('DESKTOP_VIEW_ONLY');};
      guard();
      if(action!=='copy' && (action!=='paste' || typeof text!=='string' || !text.length || text.length>REMOTE_DESKTOP_MAX_CLIPBOARD_CHARS))throw new Error('CLIPBOARD_INVALID');
      const result=await request({op:'clipboard',lease:lease.lease,action,...(action==='paste'?{text}:{})},guard);
      guard();
      if(action==='copy' && (typeof result?.text!=='string' || !result.text.length || result.text.length>REMOTE_DESKTOP_MAX_CLIPBOARD_CHARS)) throw new Error('CLIPBOARD_EMPTY');
      return action==='copy'?result.text:'';
    },
    async frame() {
      const lease = session.lease;
      if (!lease || !current()) throw new Error('DESKTOP_VIDEO_STOPPED');
      const { jpeg } = await request({ op: 'frame', lease: lease.lease });
      if (session.lease !== lease || !current()) return '';
      return typeof jpeg === 'string' && jpeg.length && jpeg.length <= Math.ceil(REMOTE_DESKTOP_MAX_FRAME_BYTES / 3) * 4
        ? 'data:image/jpeg;base64,' + jpeg : '';
    },
    stop() { cancelInput(); return session.stop(); },
  };
}

export function desktopPoint(x, y, width, height, screenWidth, screenHeight) {
  if (![x, y, width, height, screenWidth, screenHeight].every(Number.isFinite) ||
      Math.min(width, height, screenWidth, screenHeight) <= 0) return undefined;
  const scale = Math.min(width / screenWidth, height / screenHeight);
  const w = screenWidth * scale, h = screenHeight * scale;
  const px = (x - (width - w) / 2) / w, py = (y - (height - h) / 2) / h;
  return px >= 0 && py >= 0 && px <= 1 && py <= 1 ? { x: px, y: py } : undefined;
}

export class TaskFileSearch {
  constructor(invoke, workdir) {
    this.invoke = invoke;
    this.workdir = workdir;
    this.revision = 0;
  }
  supersede() { this.revision++; }
  async search(query, content) {
    query = query.trim();
    if (content) {
      if (query.length < 2) return [];
      const revision = ++this.revision;
      const read = async () => revision === this.revision
        ? this.invoke('file-browser:remote-op', [{ op: 'searchCollect', workdir: this.workdir, query, maxMatches: 200 }])
        : { matches: [] };
      const pending = this.pending ? this.pending.then(read) : read();
      this.pending = pending.catch(() => {});
      const res = await pending;
      if (!Array.isArray(res?.matches)) throw new Error('SEARCH_FAILED');
      return res.matches.map(m => ({ relPath: m.relPath, name: m.relPath.split('/').pop(), type: 'file', line: m.lineNumber, excerpt: m.lineText }));
    }
    if (!query) return [];
    this.index ??= this.invoke('file-browser:remote-op', [{ op: 'listAllFiles', workdir: this.workdir, cap: 20000 }])
      .then(res => { if (!Array.isArray(res?.files)) throw new Error('SEARCH_FAILED'); return res.files; })
      .catch(error => { this.index = undefined; throw error; });
    return filterFileNameMatches(await this.index, query).map(m => ({ ...m, type: 'file' }));
  }
}

export async function taskMedia(ws, workdir, relPath, kind, isVisible, onCancel, preview) {
  const version = ws.version;
  const guard = () => {
    ws.guard(version);
    if (!isVisible() || !workdir || !ws.state.task || !ws.state.linked || !ws.state.taskTools || ws.state.taskDirectory !== workdir) throw new Error('PREVIEW_CLOSED');
  };
  const invoke = async (ch, args) => { guard(); const value = await ws.invoke(ch, args, version); guard(); return value; };
  const op = args => invoke('file-browser:remote-op', [args]);
  const readDir = preview?.directory || workdir;
  const caps = await op({ op: 'caps', workdir:readDir });
  let media;
  if (caps?.fileRead) {
    const ref = await op({ op: 'fileUrl', workdir:readDir, relPath });
    if (ref?.ok !== true || !ref.url?.startsWith('xdt-file://open?')) throw new Error('READ_FAILED');
    media = await invoke(DEVICE_LINK_MEDIA_FETCH_CHANNEL, [{ url: ref.url }]);
  } else {
    media = await exportDeviceFile(op, readDir, relPath);
  }
  guard();
  if (preview && (!Number.isSafeInteger(media?.size) || media.size > preview.maxBytes)) throw new Error('PREVIEW_TOO_LARGE');
  let asset;
  if (typeof media?.inlineBase64 === 'string') {
    if (!Number.isSafeInteger(media.size) || media.size < 1 || media.size > FILE_INLINE_MAX_BYTES ||
        media.inlineBase64.length !== 4 * Math.ceil(media.size / 3)) throw new Error('INVALID_PREVIEW');
    asset = await ws.native.stageFilePreview(ws.context, relPath, media.inlineBase64);
  } else {
    if (!media?.ossKey) throw new Error('READ_FAILED');
    const url = await ws.attachmentUrl(buildLegacyAttachmentOssRef({ ossKey: media.ossKey }), guard);
    if (kind !== 'pdf' && kind !== 'document') return { url };
    asset = await ws.native.downloadFilePreview(ws.context, relPath, url, media.size, onCancel);
  }
  try { guard(); return asset; }
  catch (error) { await asset.dispose(); throw error; }
}

export function directoryRows(entries, sort, locale) {
  const dates = new Intl.RelativeTimeFormat(locale, { numeric: 'auto' });
  const localizer = {
    translate: (key, fallback, args) => args?.time ?
      dates.format(key.endsWith('.yesterday') ? -1 : 0, 'day') + ' ' + args.time : fallback,
  };
  return buildFileBrowserGridItems(entries, sort, Date.now(), localizer).map(item => ({
    name: item.name, type: item.kind === 'dir' ? 'directory' : 'file', relPath: item.relPath, meta: item.metaLabel,
  }));
}

export function absFileMediaUrl(absPath, origin) {
  let url = 'xdt-file://open?path=' + encodeURIComponent(absPath);
  if (origin?.baseDir) url += '&baseDir=' + encodeURIComponent(origin.baseDir);
  if (origin?.ssh && origin?.workdir && origin?.task) {
    url += '&sessionId=' + encodeURIComponent(origin.task)
      + '&remoteHostId=' + encodeURIComponent(origin.ssh)
      + '&workdir=' + encodeURIComponent(origin.workdir);
  }
  return url;
}

export async function absMedia(ws, absPath, kind, isVisible, onCancel, maxBytes) {
  const version = ws.version;
  const guard = () => {
    ws.guard(version);
    if (!isVisible() || !absPath || !ws.state.task || !ws.state.linked) throw new Error('PREVIEW_CLOSED');
  };
  const invoke = async (ch, args) => { guard(); const value = await ws.invoke(ch, args, version); guard(); return value; };
  const origin = { ...ws.historyOrigin, task: ws.state.task };
  const url = absFileMediaUrl(absPath, origin) + (maxBytes ? '&maxBytes=' + Math.floor(maxBytes) : '');
  const media = await invoke(DEVICE_LINK_MEDIA_FETCH_CHANNEL, [{ url }]);
  guard();
  let asset;
  if (typeof media?.inlineBase64 === 'string') {
    if (!Number.isSafeInteger(media.size) || media.size < 0 || media.size > FILE_INLINE_MAX_BYTES ||
        media.inlineBase64.length !== 4 * Math.ceil(media.size / 3)) throw new Error('INVALID_PREVIEW');
    asset = await ws.native.stageFilePreview(ws.context, absPath, media.inlineBase64);
  } else {
    if (!media?.ossKey) throw new Error('READ_FAILED');
    const signedUrl = await ws.attachmentUrl(buildLegacyAttachmentOssRef({ ossKey: media.ossKey }), guard);
    if (kind !== 'pdf' && kind !== 'document') return { url: signedUrl, size: media.size };
    asset = await ws.native.downloadFilePreview(ws.context, absPath, signedUrl, media.size, onCancel);
  }
  try { guard(); return asset; }
  catch (error) { await asset.dispose(); throw error; }
}

export const PREVIEW_TEXT_MAX_BYTES = 256 * 1024;
export const PREVIEW_TEXT_FETCH_MAX_BYTES = 2 * 1024 * 1024;

const BINARY_FILE_EXT_RE = /\.(?:hap|hsp|har|app|apk|aab|ipa|zip|tar|gz|tgz|bz2|xz|7z|rar|zst|lz4|cab|iso|dmg|pkg|deb|rpm|exe|msi|dll|so|dylib|o|a|lib|obj|bin|dat|wasm|class|pyc|pyo|jar|war|ear|db|sqlite|sqlite3|mdb|ldb|parquet|arrow|feather|pb|onnx|pt|pth|safetensors|gguf|ckpt|ttf|otf|woff|woff2|eot|pdf|docx?|xlsx?|pptx?|odt|ods|odp|pages|numbers|key|psd|ai|sketch|fig|blend|fbx|glb|gltf|png|jpe?g|gif|webp|bmp|ico|heic|heif|avif|tiff?|mp4|mov|m4v|mkv|avi|webm|flv|wmv|mp3|wav|m4a|aac|ogg|opus|flac|wma|aiff?)$/i;

export function isBinaryFilePath(filePath) {
  return BINARY_FILE_EXT_RE.test(String(filePath || '').trim());
}

export function isBinaryMime(mimeType) {
  const mime = String(mimeType || '').split(';')[0].trim().toLowerCase();
  if (!mime) return false;
  if (mime.startsWith('text/') || mime === 'image/svg+xml' || mime === 'application/json' ||
      mime === 'application/xml' || mime === 'application/javascript' || mime === 'application/typescript' ||
      mime === 'application/yaml' || mime === 'application/toml' || mime.endsWith('+json') || mime.endsWith('+xml')) {
    return false;
  }
  if (/^application\/x-(?:sh|shellscript|python|javascript|yaml|toml|httpd-php|perl|ruby|empty)$/.test(mime)) return false;
  return mime === 'application/octet-stream' || mime === 'application/zip' || mime === 'application/pdf' ||
    mime === 'application/gzip' || mime === 'application/java-archive' || mime === 'application/wasm' ||
    mime.startsWith('image/') || mime.startsWith('audio/') || mime.startsWith('video/') ||
    mime.startsWith('font/') || mime.startsWith('application/vnd.') || mime.startsWith('application/x-');
}

export function isBinaryBytes(input) {
  if (!input) return false;
  const bytes = input instanceof Uint8Array ? input : new Uint8Array(input);
  const sample = Math.min(bytes.byteLength, 8192);
  if (!sample) return false;
  let bad = 0;
  for (let i = 0; i < sample; i++) {
    const b = bytes[i];
    if (b === 0) return true;
    if (b < 0x09 || (b >= 0x0e && b <= 0x1f) || b === 0x7f) bad++;
  }
  return sample >= 32 && (bad / sample) > 0.25;
}

export function isBinaryText(text) {
  if (typeof text !== 'string' || !text.length) return false;
  const sample = Math.min(text.length, 8192);
  let bad = 0;
  for (let i = 0; i < sample; i++) {
    const c = text.charCodeAt(i);
    if (c === 0) return true;
    if (c === 0xfffd || c < 0x09 || (c >= 0x0e && c <= 0x1f)) bad++;
  }
  return sample >= 32 && (bad / sample) > 0.25;
}

export function chunkPreviewText(text, maxLines = 40, maxChars = 3000) {
  if (typeof text !== 'string' || !text.length) return [];
  const lines = text.split('\n');
  const chunks = [];
  let buf = [];
  let chars = 0;
  const flush = () => {
    if (buf.length) {
      chunks.push(buf.join('\n'));
      buf = [];
      chars = 0;
    }
  };
  for (let i = 0; i < lines.length; i++) {
    const line = lines[i];
    if (line.length > maxChars) {
      flush();
      for (let off = 0; off < line.length; off += maxChars) {
        chunks.push(line.slice(off, off + maxChars));
      }
      continue;
    }
    const nextChars = chars + (buf.length ? 1 : 0) + line.length;
    if (buf.length >= maxLines || (buf.length > 0 && nextChars > maxChars)) flush();
    buf.push(line);
    chars += (buf.length > 1 ? 1 : 0) + line.length;
  }
  flush();
  return chunks;
}

export async function readAbsFile(ws, absPath, isVisible) {
  const version = ws.version;
  const guard = () => {
    ws.guard(version);
    if (!isVisible() || !absPath || !ws.state.task || !ws.state.linked) throw new Error('PREVIEW_CLOSED');
  };
  guard();
  if (isBinaryFilePath(absPath)) throw new Error('BINARY_FILE');
  const hasSsh = !!(ws.historyOrigin?.ssh && ws.historyOrigin?.workdir);
  if (!hasSsh) {
    let preview;
    try {
      preview = await ws.invoke('text-file:read-preview', [{ filePath: absPath, allowFileTransfer: true }], version);
    } catch (error) {
      if (error?.code !== 'PAYLOAD_TOO_LARGE') throw error;
    }
    guard();
    if (preview) {
      if (preview.success === true && typeof preview.data === 'string' && !preview.transferRequired) {
        if (isBinaryText(preview.data)) throw new Error('BINARY_FILE');
        if (preview.data.length > PREVIEW_TEXT_MAX_BYTES) {
          return { text: preview.data.slice(0, PREVIEW_TEXT_MAX_BYTES), truncated: true };
        }
        return { text: preview.data, truncated: preview.truncated === true };
      }
      if (preview.success === false && !preview.transferRequired) {
        if (preview.reason === 'oversize') throw new Error('OVERSIZE');
        if (preview.reason === 'not_found') throw new Error('NOT_FOUND');
        if (preview.reason === 'forbidden') throw new Error('FORBIDDEN');
        throw new Error(preview.error || 'READ_FAILED');
      }
    }
  }
  const origin = { ...ws.historyOrigin, task: ws.state.task };
  const url = absFileMediaUrl(absPath, origin) + '&maxBytes=' + PREVIEW_TEXT_FETCH_MAX_BYTES;
  const media = await ws.invoke(DEVICE_LINK_MEDIA_FETCH_CHANNEL, [{ url }], version);
  guard();
  if (isBinaryMime(media?.mimeType)) throw new Error('BINARY_FILE');
  if (!Number.isSafeInteger(media?.size) || media.size < 0) throw new Error('READ_FAILED');
  if (media.size > PREVIEW_TEXT_FETCH_MAX_BYTES) throw new Error('OVERSIZE');
  if (typeof media.inlineBase64 === 'string') {
    const bytes = decodeBase64ToBytes(media.inlineBase64);
    if (bytes.byteLength !== media.size) throw new Error('READ_FAILED');
    if (isBinaryBytes(bytes)) throw new Error('BINARY_FILE');
    const truncated = bytes.byteLength > PREVIEW_TEXT_MAX_BYTES;
    const slice = truncated ? bytes.subarray(0, PREVIEW_TEXT_MAX_BYTES) : bytes;
    return { text: decodeUtf8Bytes(slice, PREVIEW_TEXT_MAX_BYTES), truncated };
  }
  if (!media.ossKey) throw new Error('READ_FAILED');
  const signedUrl = await ws.attachmentUrl(buildLegacyAttachmentOssRef({ ossKey: media.ossKey }), guard);
  const asset = await ws.native.downloadFilePreview(ws.context, absPath, signedUrl, media.size);
  try {
    guard();
    const buf = await ws.native.readPreviewBytes(asset.path, PREVIEW_TEXT_MAX_BYTES, true);
    guard();
    const bytes = buf instanceof Uint8Array ? buf : new Uint8Array(buf);
    if (isBinaryBytes(bytes)) throw new Error('BINARY_FILE');
    const truncated = media.size > PREVIEW_TEXT_MAX_BYTES || bytes.byteLength > PREVIEW_TEXT_MAX_BYTES;
    const slice = bytes.byteLength > PREVIEW_TEXT_MAX_BYTES ? bytes.subarray(0, PREVIEW_TEXT_MAX_BYTES) : bytes;
    return { text: decodeUtf8Bytes(slice, PREVIEW_TEXT_MAX_BYTES), truncated };
  } finally {
    await asset.dispose?.();
  }
}

export async function readTaskFiles(invoke, workdir, relPath, directory) {
  const res = await invoke('file-browser:remote-op', [{ op: directory ? 'listDir' : 'readFile', workdir, relPath }]);
  if (directory) {
    if (!Array.isArray(res) && !Array.isArray(res?.entries)) throw new Error('READ_FAILED');
    return { entries: normalizeRemoteOpDirEntries(res) };
  }
  if (res?.ok !== true || typeof res.data?.content !== 'string') throw new Error(res?.code || 'READ_FAILED');
  const text = res.data.contentEncoding === 'gzip' ? decodeGzipBase64Text(res.data.content) : res.data.content;
  if (isBinaryText(text)) throw new Error('BINARY_FILE');
  if (text.length > PREVIEW_TEXT_MAX_BYTES) {
    return { text: text.slice(0, PREVIEW_TEXT_MAX_BYTES), truncated: true };
  }
  return { text, truncated: res.data.truncated === true };
}

const DL_REMOTE_TERMINAL_CHANNEL = 'device-link:remote-terminal:v1';

export function remoteTerminalClient(workspace, host = workspace.state.device, cwd = '', devicePageCurrent) {
  const { version, client } = workspace;
  const owner = workspace.session?.id;
  const task = workspace.state.task;
  const current = () => workspace.client === client && workspace.session?.id === owner && (devicePageCurrent ? devicePageCurrent() :
    workspace.version === version && workspace.state.device === host && workspace.state.task === task && workspace.state.linked);
  let sessionId = '';
  let generation = '';
  const invokeOp = async (operation) => {
    const guard = () => {
      if (workspace.session?.id !== owner || (operation.op !== 'close' && !current())) throw new Error('REMOTE_TERMINAL_CLOSED');
    };
    guard();
    const reply = await client.invoke(host, { channel: DL_REMOTE_TERMINAL_CHANNEL, args: [operation] }, undefined, { beforeDispatch: guard });
    if (!reply.ok) {
      const code = reply.error?.message?.match(/\bREMOTE_TERMINAL_[A-Z_]+\b/)?.[0] || reply.error?.code;
      throw new Error(code || reply.error?.message || 'REMOTE_TERMINAL_UNAVAILABLE');
    }
    return reply.result;
  };
  return {
    async open(cols = 80, rows = 28) {
      if (devicePageCurrent && !client.isLinkReady(host)) {
        if (!current()) throw new Error('REMOTE_TERMINAL_CLOSED');
        await openControllerLink(client, host);
        if (!current()) throw new Error('REMOTE_TERMINAL_CLOSED');
      }
      const res = await invokeOp({ op: 'open', ...(cwd ? { cwd } : {}), cols, rows });
      sessionId = String(res?.sessionId || '');
      generation = String(res?.generation || '');
      return {
        sessionId,
        generation,
        shellDisplayName: String(res?.shellDisplayName || res?.shellId || 'Shell'),
        cwd: String(res?.cwd || cwd || ''),
        cursor: Number(res?.cursor || 0),
        status: String(res?.status || 'running'),
      };
    },
    async read(cursor) {
      if (!sessionId) return { chunks: [], cursor: 0, hasMore: false, exited: false };
      const res = await invokeOp({ op: 'read', sessionId, cursor, ...(generation ? { generation } : {}) });
      if (res?.generation) generation = String(res.generation);
      const chunks = Array.isArray(res?.chunks) ? res.chunks.map(c => String(c?.data || '')) : [];
      return {
        chunks,
        cursor: Number(res?.cursor ?? cursor),
        hasMore: res?.hasMore === true,
        exited: !!res?.exit,
      };
    },
    async write(data) {
      if (!sessionId || !data) return;
      await invokeOp({ op: 'write', sessionId, data });
    },
    async resize(cols, rows) {
      if (!sessionId) return;
      await invokeOp({ op: 'resize', sessionId, cols, rows }).catch(() => {});
    },
    async ping() {
      if (!sessionId) return { status: 'exited', cursor: 0 };
      const res = await invokeOp({ op: 'ping', sessionId });
      return { status: String(res?.status || 'running'), cursor: Number(res?.cursor ?? 0) };
    },
    async restart(cols = 80, rows = 28) {
      if (!sessionId) return this.open(cols, rows);
      const res = await invokeOp({ op: 'restart', sessionId, cols, rows });
      if (res?.generation) generation = String(res.generation);
      return {
        sessionId,
        generation,
        shellDisplayName: String(res?.shellDisplayName || res?.shellId || 'Shell'),
        cwd: String(res?.cwd || cwd || ''),
        cursor: Number(res?.cursor || 0),
        status: String(res?.status || 'running'),
      };
    },
    async close() {
      const id = sessionId;
      sessionId = '';
      generation = '';
      if (!id) return;
      await invokeOp({ op: 'close', sessionId: id }).catch(() => {});
    },
  };
}
