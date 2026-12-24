// 1:1 port of official packages/maker-shared/src/prReadSupport.ts (PR #17868):
// caches deterministic per-device PR read channel refusals scoped by link generation,
// stopping repetitive empty polling on hosts that disallow PR read channels.

const PR_REFS_READ_CHANNEL = 'git-context:pr-refs:list';
const PR_STATUS_READ_CHANNEL = 'git-context:pr-status';
const MR_STATUS_READ_CHANNEL = 'git-context:mr-status';
const GITHUB_READ_CHANNEL = 'git-context:github-read';
const MAX_PR_READ_DEVICES = 200;

const PR_READ_CHANNELS = new Set([
  PR_REFS_READ_CHANNEL,
  PR_STATUS_READ_CHANNEL,
  MR_STATUS_READ_CHANNEL,
  GITHUB_READ_CHANNEL,
]);

const REFUSAL_CODES = new Set(['CHANNEL_NOT_ALLOWED', 'DEVICE_LINK_CHANNEL_NOT_ALLOWED']);
const TAGGED_REFUSAL = /\[(?:DEVICE_LINK_)?CHANNEL_NOT_ALLOWED\]\s*channel '([^']+)' not allowed remotely/;
const BARE_REFUSAL = /^channel '([^']+)' not allowed remotely$/;
const GITHUB_READ_UNSUPPORTED = /(?:^|[\s:\]])GITHUB_READ_UNSUPPORTED(?::|$)/;

function isPrReadChannel(channel) {
  return PR_READ_CHANNELS.has(channel);
}

function errorText(error) {
  if (typeof error === 'string') return error;
  if (error && typeof error === 'object') {
    const parts = [error.remoteMessage, error.message].filter(v => typeof v === 'string' && v);
    if (parts.length) return parts.join(' ');
  }
  return '';
}

function errorCode(error) {
  const code = error && typeof error === 'object' ? error.code : undefined;
  return typeof code === 'string' ? code : undefined;
}

export function refusedPrReadChannel(error, fallbackChannel = '') {
  const message = errorText(error).trim();
  if (GITHUB_READ_UNSUPPORTED.test(message)) return GITHUB_READ_CHANNEL;
  const code = errorCode(error);
  const matched = TAGGED_REFUSAL.exec(message)?.[1]
    ?? (code && REFUSAL_CODES.has(code) ? BARE_REFUSAL.exec(message)?.[1] : undefined)
    ?? (code && REFUSAL_CODES.has(code) && isPrReadChannel(fallbackChannel) ? fallbackChannel : undefined);
  return matched && isPrReadChannel(matched) ? matched : null;
}

function refusalFor(channel) {
  return Object.assign(new Error(`[CHANNEL_NOT_ALLOWED] channel '${channel}' not allowed remotely`), {
    code: 'CHANNEL_NOT_ALLOWED',
  });
}

export function createPrReadSupport() {
  const devices = new Map();
  return {
    guard(deviceId, linkGeneration, channel, read) {
      if (!isPrReadChannel(channel)) return read();
      const previous = devices.get(deviceId);
      const state = previous?.linkGeneration === linkGeneration
        ? previous
        : { linkGeneration, refused: new Set() };
      devices.delete(deviceId);
      devices.set(deviceId, state);
      if (devices.size > MAX_PR_READ_DEVICES) {
        const oldest = devices.keys().next().value;
        if (oldest !== undefined) devices.delete(oldest);
      }
      if (state.refused.has(channel)) return Promise.reject(refusalFor(channel));
      return Promise.resolve().then(read).catch(error => {
        if (devices.get(deviceId) === state) {
          const refusedChannel = refusedPrReadChannel(error, channel);
          if (refusedChannel) state.refused.add(refusedChannel);
        }
        throw error;
      });
    },
    forget(deviceId) {
      if (deviceId === undefined) devices.clear();
      else devices.delete(deviceId);
    },
  };
}
