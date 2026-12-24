import { isScopedPeer } from './protocol.generated';

const HEARTBEAT_HIGH_RTT_THRESHOLD_MS = 500;
const HEARTBEAT_SEVERE_RTT_THRESHOLD_MS = 1_000;
const HEARTBEAT_ADAPTIVE_MAX_EXTRA_MISSES = 2;
const RELIABLE_RETRY_BYTES_PER_INTERVAL = 16 * 1024;
const RELIABLE_RETRY_MAX_SIZE_INTERVALS = 16;
const MIN_RETRANSMIT_DELIVERY_BYTES_PER_MS = 2;

// Aligns 1:1 with official apps/mobile DeviceLinkContext (PR #16222):
// fast 20s half-open detection & 15s default timeout on healthy links,
// adaptively widening to 50s heartbeat / 30s timeout on high-RTT or streaming relay links.
export const MOBILE_DEVICE_LINK_TIMING = {
  pingIntervalMs: 10_000,
  pongMissLimit: 1,
  weakNetPongMissLimit: 4,
  getTokenTimeoutMs: 10_000,
  handshakeTimeoutMs: 12_000,
  requestTimeoutMs: 15_000,
  weakNetRequestTimeoutMs: 30_000,
};

const BLOCKING_CONNECTION_ISSUES = new Set([
  'auth-failed',
  'device-removed',
  'replaced',
  'too-many-connections',
  'version-mismatch',
]);

export function isBlockingConnectionIssue(issueKind) {
  return typeof issueKind === 'string' && BLOCKING_CONNECTION_ISSUES.has(issueKind);
}

// PR #16203: stay optimistically quiet on phone network drop / relay reconnect / transient timeouts;
// only surface blocking issues or confirmed remote host offline while relay is online.
export function shouldSuppressTransientDisconnect({ networkUnavailable, relay, issueKind, confirmedHostOffline }) {
  if (isBlockingConnectionIssue(issueKind)) return false;
  if (networkUnavailable === true) return true;
  if (relay !== 'online') return true;
  return confirmedHostOffline !== true;
}

// PR #16222: conservative slow-bandwidth learning even when large frames needed attempts > 1.
export function updateDeliveryEstimateAdaptive(estimate, bytes, elapsedMs, attempts = 1) {
  if (
    !estimate ||
    bytes < 64 * 1024 ||
    !Number.isFinite(elapsedMs) ||
    elapsedMs <= 0 ||
    !Number.isFinite(attempts) ||
    attempts < 1
  ) {
    return;
  }
  const sample = bytes / elapsedMs;
  const previous = estimate.deliveryBytesPerMs;
  if (attempts <= 1) {
    estimate.deliveryBytesPerMs = previous === undefined ? sample : Math.min(sample, previous * 0.75 + sample * 0.25);
    return;
  }
  const boundedSample = Math.max(MIN_RETRANSMIT_DELIVERY_BYTES_PER_MS, sample);
  if (previous === undefined) {
    estimate.deliveryBytesPerMs = boundedSample;
    return;
  }
  if (boundedSample >= previous) return;
  estimate.deliveryBytesPerMs = 1 / (0.5 / previous + 0.5 / boundedSample);
}

function normalizeRetryBaseMs(estimate, configuredMs) {
  const base = Math.max(250, Number.isFinite(configuredMs) ? configuredMs : 2_000);
  if (!estimate || !Number.isFinite(estimate.srttMs)) return base;
  const rto = estimate.srttMs + 4 * (Number.isFinite(estimate.rttvarMs) ? estimate.rttvarMs : estimate.srttMs / 2);
  return Math.max(base, Math.min(30_000, Math.round(rto)));
}

function computeReliableRetryDelayMs(estimate, configuredMs, sizeIntervals, attempts, bytes) {
  const base = normalizeRetryBaseMs(estimate, configuredMs);
  const exp = Math.min(4, Math.max(0, (attempts || 1) - 1));
  const backoff = Math.min(30_000, base * (2 ** exp));
  const byteWait = sizeIntervals > 1 ? Math.min(60_000, sizeIntervals * base) : 0;
  let deliveryWait = 0;
  if (bytes >= 64 * 1024 && estimate && Number.isFinite(estimate.deliveryBytesPerMs) && estimate.deliveryBytesPerMs > 0) {
    deliveryWait = Math.min(90_000, Math.ceil((bytes / estimate.deliveryBytesPerMs) * 1.35));
  }
  return Math.max(backoff, byteWait, deliveryWait);
}

function isSkipPayload(payload) {
  return !!(payload && typeof payload === 'object' && payload.__cindyTransport?.skip === true);
}

export function hasActiveRelayReassembly(client, dst) {
  if (!client?.peerTransport || !client?.timing) return false;
  const now = typeof client.monotonicNow === 'function' ? client.monotonicNow() : Date.now();
  const pingInterval = Number.isFinite(client.timing.pingIntervalMs) ? client.timing.pingIntervalMs : 10_000;
  const cutoff = now - 2 * pingInterval;
  const peers = dst === undefined ? client.peerTransport.values() : [client.peerTransport.get(dst)];
  for (const peer of peers) {
    if (!peer?.receive) continue;
    for (const stream of peer.receive.values()) {
      if (!stream?.assemblies) continue;
      for (const assembly of stream.assemblies.values()) {
        const progressAt = assembly.lastRelayProgressAt ?? assembly.receivedAt;
        if (typeof progressAt === 'number' && progressAt > cutoff && assembly.chunks?.size > 0) {
          return true;
        }
      }
    }
  }
  return false;
}

export function effectivePongMissLimit(client) {
  const timing = client?.timing || MOBILE_DEVICE_LINK_TIMING;
  const base = Number.isFinite(timing.pongMissLimit) ? timing.pongMissLimit : 1;
  const weakNetCap = typeof timing.weakNetPongMissLimit === 'number' && Number.isFinite(timing.weakNetPongMissLimit)
    ? Math.max(base, Math.floor(timing.weakNetPongMissLimit))
    : base + HEARTBEAT_ADAPTIVE_MAX_EXTRA_MISSES;
  const maxExtra = weakNetCap - base;
  if (maxExtra <= 0) return base;
  const rttMs = typeof client?.getRelayRttMs === 'function' ? client.getRelayRttMs() : null;
  const streaming = hasActiveRelayReassembly(client);
  if (rttMs !== null && rttMs > HEARTBEAT_SEVERE_RTT_THRESHOLD_MS) {
    return base + maxExtra;
  }
  if (rttMs !== null && rttMs > HEARTBEAT_HIGH_RTT_THRESHOLD_MS) {
    return streaming ? base + maxExtra : base + Math.max(1, maxExtra - 1);
  }
  if (streaming) {
    return base + Math.min(maxExtra, 1);
  }
  return base;
}

export function effectiveRequestTimeoutMs(client, dst) {
  const timing = client?.timing || MOBILE_DEVICE_LINK_TIMING;
  const base = Number.isFinite(timing.requestTimeoutMs) ? timing.requestTimeoutMs : 15_000;
  const weakNet = timing.weakNetRequestTimeoutMs;
  if (typeof weakNet !== 'number' || !Number.isFinite(weakNet) || weakNet <= base) return base;
  const peer = dst ? client?.peerTransport?.get(dst) : undefined;
  if (dst && peer?.lastInboundPath === 'direct' && typeof client?.usableDirectPath === 'function' && client.usableDirectPath(dst)) {
    return base;
  }
  const relayRtt = (typeof client?.getRelayRttMs === 'function' ? client.getRelayRttMs() : null) ?? 0;
  const peerSrtt = Number.isFinite(peer?.rtt?.srttMs) ? peer.rtt.srttMs : 0;
  const rttMs = Math.max(relayRtt, peerSrtt);
  if (rttMs > HEARTBEAT_HIGH_RTT_THRESHOLD_MS || (dst !== undefined && hasActiveRelayReassembly(client, dst))) {
    return weakNet;
  }
  return base;
}

// Runtime enhancement applied to a DeviceLinkClient instance inside apps/harmony/ without editing packages/*.
// Ports PR #16222 (adaptive mobile heartbeat/timeout, ordered relay head-of-line suppression,
// conservative slow-bandwidth learning) and PR #16359 (crossed-timeout handshake preservation).
export function hardenDeviceLinkClient(client) {
  if (!client || client.__harmonyStabilityHardened) return client;
  client.__harmonyStabilityHardened = true;

  // Ensure timing carries weakNet ceilings if caller passed MOBILE_DEVICE_LINK_TIMING.
  if (client.timing) {
    if (client.timing.weakNetPongMissLimit === undefined) {
      client.timing.weakNetPongMissLimit = MOBILE_DEVICE_LINK_TIMING.weakNetPongMissLimit;
    }
    if (client.timing.weakNetRequestTimeoutMs === undefined) {
      client.timing.weakNetRequestTimeoutMs = MOBILE_DEVICE_LINK_TIMING.weakNetRequestTimeoutMs;
    }
  }

  // 1. Adaptive heartbeat miss limit (PR #16222).
  if (typeof client.startHeartbeat === 'function') {
    client.startHeartbeat = function patchedStartHeartbeat() {
      if (this.pingTimer) {
        clearInterval(this.pingTimer);
        this.pingTimer = null;
      }
      this.pongMisses = 0;
      this.lastInboundAt = this.monotonicNow();
      this.pingTimer = setInterval(() => {
        if (this.status !== 'online') return;
        const now = this.monotonicNow();
        if (now - this.lastInboundAt <= this.timing.pingIntervalMs) {
          this.pongMisses = 0;
        }
        this.pongMisses++;
        const limit = effectivePongMissLimit(this);
        const idleBudgetMs = this.timing.pingIntervalMs * (limit + 1);
        if (this.pongMisses > limit && now - this.lastInboundAt >= idleBudgetMs) {
          this.log?.warn?.(
            `heartbeat lost, forcing reconnect (misses=${this.pongMisses}, limit=${limit}, idleForMs=${now - this.lastInboundAt})`
          );
          this.dropRelayConnection('heartbeat lost');
          return;
        }
        try {
          this.sendHeartbeatPing(now);
        } catch {
          // Heartbeat write error triggers normal socket lifecycle.
        }
      }, this.timing.pingIntervalMs);
    };
  }

  // 2. Adaptive default invoke timeout on high RTT / active streaming (PR #16222).
  if (typeof client.invoke === 'function') {
    const origInvoke = client.invoke.bind(client);
    client.invoke = function patchedInvoke(dst, payload, timeoutMs, options) {
      const effective = timeoutMs === undefined ? effectiveRequestTimeoutMs(this, dst) : timeoutMs;
      return origInvoke(dst, payload, effective, options);
    };
  }

  // 3. Track relay multi-segment reassembly progress for adaptive heartbeat/timeout (PR #16222).
  if (typeof client.ingestTransportEnvelope === 'function') {
    const origIngest = client.ingestTransportEnvelope.bind(client);
    client.ingestTransportEnvelope = function patchedIngest(env, path = 'relay') {
      const res = origIngest(env, path);
      if (path === 'relay' && env?.src && this.peerTransport) {
        const peer = this.peerTransport.get(env.src);
        if (peer?.receive) {
          const now = typeof this.monotonicNow === 'function' ? this.monotonicNow() : Date.now();
          for (const stream of peer.receive.values()) {
            if (!stream?.assemblies) continue;
            for (const assembly of stream.assemblies.values()) {
              assembly.lastRelayProgressAt = now;
            }
          }
        }
      }
      return res;
    };
  }

  // 4. Preserve crossed-timeout handshake confirmation on non-scoped peers (PR #16359).
  if (typeof client.markPeerLinkDown === 'function') {
    const origMarkDown = client.markPeerLinkDown.bind(client);
    client.markPeerLinkDown = function patchedMarkPeerLinkDown(peer, mode = 'full') {
      if (!peer) return;
      const crossed = mode === 'crossed-timeout' ? peer.pendingLinkConfirmation : null;
      if (!crossed) {
        origMarkDown(peer);
        return;
      }
      const savedAccepted = peer.acceptedInboundLinkOpen;
      const savedPending = peer.pendingLinkConfirmation;
      // Clear pending timer reference temporarily so origMarkDown does not cancel the original deadline.
      const savedTimer = savedPending.timer;
      savedPending.timer = null;
      origMarkDown(peer);
      savedPending.timer = savedTimer;
      savedPending.previousSendPhase = 'down';
      peer.acceptedInboundLinkOpen = savedAccepted;
      peer.pendingLinkConfirmation = savedPending;
      peer.sendPhase = 'awaiting-confirm';
      peer.receiveReady = false;
    };
  }

  // 5. Intercept inbound link-close with reason === 'transport-timeout' to invoke crossed-timeout mode (PR #16359)
  // and ensure receiveReady is committed when confirmation ACK settles.
  if (typeof client.handleTransportAck === 'function') {
    const origHandleAck = client.handleTransportAck.bind(client);
    client.handleTransportAck = function patchedHandleTransportAck(src, streamId, ackSeq, linkRequestId, streamPrefix, delayed) {
      const peer = this.peerTransport?.get(src);
      const pendingBefore = [];
      if (peer?.pending) {
        for (const [seq, item] of peer.pending) {
          if (seq > ackSeq) break;
          pendingBefore.push({ seq, bytes: item.bytes, firstSentAt: item.firstSentAt, attempts: item.attempts });
        }
      }
      const hadPendingConfirmation = !!peer?.pendingLinkConfirmation;
      const acknowledgedAt = typeof this.monotonicNow === 'function' ? this.monotonicNow() : Date.now();
      origHandleAck(src, streamId, ackSeq, linkRequestId, streamPrefix, delayed);
      if (peer && hadPendingConfirmation && !peer.pendingLinkConfirmation && !peer.receiveReady && this.isPeerSendReady?.(peer)) {
        this.commitReliableReceiveReady?.(src, peer);
      }
      // PR #16222: conservatively absorb retransmitted (attempts > 1) large-message delivery timing.
      if (peer && !delayed && pendingBefore.length > 0) {
        let deliveryStartedAt = acknowledgedAt;
        let deliveryBytes = 0;
        let maxAttempts = 0;
        let valid = true;
        for (const item of pendingBefore) {
          if (item.firstSentAt !== undefined && item.attempts >= 1) {
            deliveryStartedAt = Math.min(deliveryStartedAt, item.firstSentAt);
            deliveryBytes += item.bytes;
            maxAttempts = Math.max(maxAttempts, item.attempts);
          } else {
            valid = false;
          }
        }
        if (valid && maxAttempts > 1 && deliveryBytes >= 64 * 1024) {
          updateDeliveryEstimateAdaptive(peer.rtt, deliveryBytes, acknowledgedAt - deliveryStartedAt, maxAttempts);
        }
      }
    };
  }

  // 6. Ordered relay head-of-line protection in retryPending (PR #16222).
  if (typeof client.retryPending === 'function') {
    const origRetryPending = client.retryPending.bind(client);
    client.retryPending = function patchedRetryPending(dst, opts = {}) {
      const peer = this.peerTransport?.get(dst);
      if (
        !opts?.ignoreInterval &&
        !opts?.onlyUnsent &&
        peer?.reliable &&
        peer.pending?.size > 1
      ) {
        const head = peer.pending.values().next().value;
        if (
          head?.sent &&
          head.path === 'relay' &&
          !isSkipPayload(head.envelope?.payload) &&
          head.bytes > RELIABLE_RETRY_BYTES_PER_INTERVAL
        ) {
          const sizeIntervals = Math.min(
            RELIABLE_RETRY_MAX_SIZE_INTERVALS,
            Math.ceil(head.bytes / RELIABLE_RETRY_BYTES_PER_INTERVAL)
          );
          const headDelay = computeReliableRetryDelayMs(
            peer.rtt,
            this.timing?.transportRetryIntervalMs,
            sizeIntervals,
            head.attempts,
            head.bytes
          );
          const now = Date.now();
          if (now - head.lastSentAt < headDelay) {
            // Temporarily hold already-sent relay tails behind the cooling large head while
            // still letting unsent frames and direct-path frames proceed normally.
            const held = [];
            for (const item of peer.pending.values()) {
              if (item !== head && item.sent && item.path === 'relay') {
                held.push([item, item.lastSentAt]);
                item.lastSentAt = now;
              }
            }
            try {
              return origRetryPending(dst, opts);
            } finally {
              for (const [item, savedAt] of held) {
                if (item.lastSentAt === now) item.lastSentAt = savedAt;
              }
            }
          }
        }
      }
      return origRetryPending(dst, opts);
    };
  }

  // Intercept crossed transport-timeout link-close envelopes before default markPeerLinkDown runs.
  if (typeof client.dispatchEnvelope === 'function') {
    const origDispatchEnvelope = client.dispatchEnvelope.bind(client);
    client.dispatchEnvelope = function patchedDispatchEnvelope(env) {
      if (
        env?.kind === 'link-close' &&
        env.src &&
        env.payload?.reason === 'transport-timeout' &&
        !isScopedPeer(env.src)
      ) {
        const peer = this.peerTransport?.get(env.src);
        if (peer?.pendingLinkConfirmation) {
          const origDown = this.markPeerLinkDown;
          let intercepted = false;
          this.markPeerLinkDown = function onceCrossed(targetPeer) {
            if (!intercepted && targetPeer === peer) {
              intercepted = true;
              return origDown.call(this, targetPeer, 'crossed-timeout');
            }
            return origDown.call(this, targetPeer);
          };
          try {
            return origDispatchEnvelope(env);
          } finally {
            this.markPeerLinkDown = origDown;
          }
        }
      }
      return origDispatchEnvelope(env);
    };
  }

  return client;
}
