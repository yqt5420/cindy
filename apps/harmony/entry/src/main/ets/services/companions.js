import cryptoFramework from '@ohos.security.cryptoFramework';
import util from '@ohos.util';
import { CompanionAvatars, portraitFields, publicAvatar } from './companionAvatar';
import { openControllerLink } from './controllerLink';
import { BOT_GROUP_CLIENT_PRIMITIVES, formatBotMessageGroupTime, resolveTeammateStatus, isManagedBotAvatarUrl, chatApiBaseUrl, REMOTE_RESOURCE_PROTOCOL_VERSION, resolveRemoteText } from './protocol.generated';
import { feedbackText, feedbackError } from './interfaceFeedback';
import { request } from './platform';

import { serverMessage, compareRoomRows, conversationRows } from './companionTimeline';
import { RoomActions } from './roomActions';
import { ServerGroups, hostGroups, hostGroupHistory, hostGroupSend, hasUnreadMention, unreadCount, chatId, chatCursor, cloudMessageBody, singleLinePreview, topicReplies, compareTopicRoots, lostRoom } from './groupChats';
const rowKey = (host, bot) => JSON.stringify([host, bot]);
const collection = 'teammates';
const notificationFocusTimeoutMs = 1000;
const descriptor = locale => ({ protocolVersion: REMOTE_RESOURCE_PROTOCOL_VERSION, primitives: ['session-link', 'status'], locale });
function directRoomKey(self, actor) {
  const hash = cryptoFramework.createMd('SHA256');
  hash.updateSync({ data: new util.TextEncoder().encodeInto('companion-direct:' + self + ':' + actor) });
  const hex = Array.from(hash.digestSync().data, b => b.toString(16).padStart(2, '0')).join('');
  return [hex.slice(0, 8), hex.slice(8, 12), '4' + hex.slice(13, 16), 'a' + hex.slice(17, 20), hex.slice(20, 32)].join('-');
}
const text = (value, locale) => typeof value === 'string' || typeof value?.fallback === 'string' ? resolveRemoteText(value, locale) : '';

export async function hostCompanions(call, host, locale) {
  const result = await call('maker:remote-resources:list', [{ collectionId: collection, limit: 200, client: descriptor(locale) }]);
  if (!Array.isArray(result?.items)) throw feedbackError('room_catalog_invalid');
  return result.items.flatMap(({ ref, display, links, revision }) => {
    if (ref?.collectionId !== collection || ref.kind !== 'bot' || !ref.id || !display) return [];
    const title = text(display.title, locale);
    const avatar = display.avatar;
    const target = links?.find(link => link.rel === 'conversation')?.target;
    const lastReplyAt = Number.isFinite(Number(display.lastReplyAt)) ? Number(display.lastReplyAt) : 0;
    const lastReadAt = typeof display.lastReadAt === 'number' && Number.isFinite(display.lastReadAt) && display.lastReadAt >= 0 ? display.lastReadAt : undefined;
    const supportsPin = typeof display.pinned === 'boolean';
    const pinned = display.pinned === true;
    const pinnedAt = pinned && typeof display.pinnedAt === 'number' && Number.isFinite(display.pinnedAt) && display.pinnedAt > 0 ? display.pinnedAt : 0;
    return [{ key: rowKey(host, ref.id), host, id: ref.id, title, revision, sessionId: target?.kind === 'session' ? target.sessionId : undefined,
      avatar: avatar?.kind === 'emoji' ? avatar.value : avatar?.fallbackText || Array.from(title)[0] || 'C',
      usesGlyph: avatar?.kind === 'emoji', avatarImage: avatar?.kind === 'media' && isManagedBotAvatarUrl(avatar.value) ? avatar.value : undefined,
      phase: display.teammateActivity?.phase,
      lastReplyAt,
      ...(lastReadAt !== undefined ? { lastReadAt } : {}),
      supportsPin,
      pinned,
      pinnedAt,
      unreadHint: false,
      preset: portraitFields(title, avatar?.value).preset, preview: singleLinePreview(text(display.preview, locale)), subtitle: singleLinePreview(text(display.subtitle, locale)), updated: Number(display.timestamp) || 0 }];
  });
}

export async function resolveCompanion(call, id, locale) {
  const ref = { collectionId: collection, kind: 'bot', id };
  const resource = await call('maker:remote-resources:get', [{ ref, client: descriptor(locale) }]);
  if (resource?.ref?.id !== id || resource.ref.kind !== 'bot' || resource.ref.collectionId !== collection) throw Object.assign(feedbackError('room_unavailable'), { code: 'COMPANION_CHANGED' });
  const stage = resource.blocks?.find(block => block.id === 'invitation' && block.primitive === 'status')?.data?.stage;
  if (stage && stage !== 'ready') throw Object.assign(feedbackError('room_unavailable'), { code: 'COMPANION_CHANGED' });
  const target = resource.links?.find(link => link.rel === 'conversation')?.target;
  if (target?.kind !== 'session' || !target.sessionId) throw Object.assign(feedbackError('room_unavailable'), { code: 'COMPANION_CHANGED' });
  return target.sessionId;
}

export class Companions {
  constructor(app) {
    this.app = app; this.actions = new RoomActions(this); this.actors = []; this.visibleBuddies = new Set();
    this.direct = new Map(); this.openedDirectRooms = new Map(); this.hosted = new Map(); this.groups = new ServerGroups(); this.avatars = new CompanionAvatars(app);
    this.readAt = new Map(); this.reportedRead = new Map(); this.seenGroupErrors = new Map();
    this.pendingReadAcks = new Map();
    this.readStateOwner = ''; this.readStateLoaded = !app.cache;
    this.readStateLoading = null; this.savedReadState = '';
    this.localPins = { groups: {}, bots: {} };
    this.optimisticPins = new Map();
    this.inFlightPins = new Set();
    this.pinStateOwner = ''; this.pinStateLoaded = !app.cache;
    this.pinStateLoading = null; this.savedPinState = '';
    this.ackedDoneSessions = new Map();
  }
  forgetHost(host) {
    if (this.hosted.delete(host)) this.publish();
  }
  syncHostedPeers() {
    const allowed = new Set((this.app.state?.devices || []).map(device => device.id));
    for (const host of [...this.hosted.keys()]) {
      if (!allowed.has(host)) this.hosted.delete(host);
    }
    for (const peer of this.app.home.peers.values()) {
      const previous = this.hosted.get(peer.id);
      this.hosted.set(peer.id, {
        id: peer.id,
        bots: peer.bots?.rows || previous?.bots || [],
        groups: peer.groups?.rows || previous?.groups || [],
        callReads: peer.callReads || previous?.callReads,
        signals: peer.signals || previous?.signals,
        canCreateBuddy: peer.opened ? !!peer.canCreateBuddy : !!previous?.canCreateBuddy,
        canCreateGroup: peer.opened ? !!peer.canCreateGroup : !!previous?.canCreateGroup,
      });
    }
    return [...this.hosted.values()];
  }
  ensureReadStateLoaded() {
    const owner = this.app.session?.id || '';
    if (!owner || !this.app.cache) { this.readStateLoaded = true; return; }
    if (this.readStateOwner === owner && (this.readStateLoaded || this.readStateLoading)) return;
    this.readStateOwner = owner;
    this.readStateLoaded = false;
    this.readAt.clear();
    this.reportedRead.clear();
    this.savedReadState = '';
    const key = [owner, '', '', 'companion-read'];
    const pending = Promise.resolve(this.app.cache.read(key)).then(stored => {
      if (this.app.companions !== this || this.readStateOwner !== owner) return;
      if (stored && typeof stored === 'object') {
        for (const [entryKey, value] of Object.entries(stored)) {
          if (typeof value === 'number' && Number.isFinite(value) && value >= 0) {
            this.readAt.set(entryKey, Math.max(this.readAt.get(entryKey) ?? 0, value));
          }
        }
        this.savedReadState = JSON.stringify(Object.fromEntries(this.readAt));
      }
      this.readStateLoaded = true;
      this.readStateLoading = null;
      this.publish();
    }).catch(() => {
      if (this.app.companions !== this || this.readStateOwner !== owner) return;
      this.readStateLoaded = true;
      this.readStateLoading = null;
      this.publish();
    });
    this.readStateLoading = pending;
  }
  saveReadState() {
    const owner = this.app.session?.id || '';
    if (!owner || !this.app.cache || !this.readStateLoaded || this.readStateOwner !== owner) return;
    const entries = [...this.readAt.entries()].slice(-512);
    const payload = Object.fromEntries(entries);
    const signature = JSON.stringify(payload);
    if (signature === this.savedReadState) return;
    this.savedReadState = signature;
    Promise.resolve(this.app.cache.write([owner, '', '', 'companion-read'], payload)).catch(() => {
      if (this.savedReadState === signature) this.savedReadState = '';
    });
  }
  normalizePinBucket(bucket) {
    const out = {};
    if (!bucket || typeof bucket !== 'object' || Array.isArray(bucket)) return out;
    const valid = Object.entries(bucket)
      .filter(([k, v]) => typeof k === 'string' && k && k.length <= 512 && typeof v === 'number' && Number.isFinite(v) && v > 0)
      .sort((a, b) => b[1] - a[1] || a[0].localeCompare(b[0]))
      .slice(0, 500);
    for (const [k, v] of valid) out[k] = v;
    return out;
  }
  ensurePinStateLoaded() {
    const owner = this.app.session?.id || '';
    if (!owner || !this.app.cache) { this.pinStateLoaded = true; return; }
    if (this.pinStateOwner === owner && (this.pinStateLoaded || this.pinStateLoading)) return;
    this.pinStateOwner = owner;
    this.pinStateLoaded = false;
    this.localPins = { groups: {}, bots: {} };
    this.optimisticPins.clear();
    this.inFlightPins.clear();
    this.savedPinState = '';
    const key = [owner, '', '', 'companion-pins'];
    const pending = Promise.resolve(this.app.cache.read(key)).then(stored => {
      if (this.app.companions !== this || this.pinStateOwner !== owner) return;
      if (stored && typeof stored === 'object') {
        const groups = this.normalizePinBucket(stored.groups);
        const bots = this.normalizePinBucket(stored.bots);
        this.localPins = {
          groups: { ...groups, ...this.localPins.groups },
          bots: { ...bots, ...this.localPins.bots },
        };
        this.savedPinState = JSON.stringify(this.localPins);
      }
      this.pinStateLoaded = true;
      this.pinStateLoading = null;
      this.publish();
    }).catch(() => {
      if (this.app.companions !== this || this.pinStateOwner !== owner) return;
      this.pinStateLoaded = true;
      this.pinStateLoading = null;
      this.publish();
    });
    this.pinStateLoading = pending;
  }
  savePinState() {
    const owner = this.app.session?.id || '';
    if (!owner || !this.app.cache || !this.pinStateLoaded || this.pinStateOwner !== owner) return;
    const payload = {
      groups: this.normalizePinBucket(this.localPins.groups),
      bots: this.normalizePinBucket(this.localPins.bots),
    };
    const signature = JSON.stringify(payload);
    if (signature === this.savedPinState) return;
    this.savedPinState = signature;
    Promise.resolve(this.app.cache.write([owner, '', '', 'companion-pins'], payload)).catch(() => {
      if (this.savedPinState === signature) this.savedPinState = '';
    });
  }
  pinStateOf(row) {
    if (!row) return { pinned: false, pinnedAt: 0 };
    if (row.group) {
      const pinnedAt = this.localPins.groups[row.id] || 0;
      return { pinned: pinnedAt > 0, pinnedAt };
    }
    const optimistic = this.optimisticPins.get(row.key);
    if (optimistic) return { pinned: optimistic.pinned, pinnedAt: optimistic.pinnedAt };
    if (row.supportsPin) return { pinned: !!row.pinned, pinnedAt: row.pinned ? (row.pinnedAt || 0) : 0 };
    const pinnedAt = this.localPins.bots[row.key] || 0;
    return { pinned: pinnedAt > 0, pinnedAt };
  }
  canTogglePin(row) {
    if (!row) return false;
    if (row.group) return !!this.app.session?.id;
    if (row.supportsPin) return !!(row.host && this.app.available(row.host));
    return !!this.app.session?.id;
  }
  unpinGroup(groupId) {
    if (!groupId || !(groupId in this.localPins.groups)) return;
    delete this.localPins.groups[groupId];
    this.savePinState();
    this.publish();
  }
  reconcileOptimisticPins(botRowsByKey) {
    for (const [key, expected] of [...this.optimisticPins.entries()]) {
      const row = botRowsByKey.get(key);
      const settled = !this.inFlightPins.has(key);
      if (!row || (settled && row.supportsPin && (!!row.pinned === expected.pinned || (expected.confirmed && row.revision !== expected.baseRevision)))) {
        this.optimisticPins.delete(key);
      }
    }
  }
  async togglePin(key) {
    this.ensurePinStateLoaded();
    const owner = this.app.session?.id || '';
    if (!owner || !key || this.inFlightPins.has(key)) return false;
    const currentRows = this.rows();
    const row = currentRows.find(item => item.key === key);
    if (!row || !this.canTogglePin(row)) return false;
    const currentPin = this.pinStateOf(row);
    const nextPinned = !currentPin.pinned;
    let maxPinnedAt = 0;
    for (const v of Object.values(this.localPins.groups)) if (v > maxPinnedAt) maxPinnedAt = v;
    for (const v of Object.values(this.localPins.bots)) if (v > maxPinnedAt) maxPinnedAt = v;
    for (const item of currentRows) if ((item.pinnedAt || 0) > maxPinnedAt) maxPinnedAt = item.pinnedAt || 0;
    const nextPinnedAt = nextPinned ? Math.max(Date.now(), maxPinnedAt + 1) : 0;

    if (row.group) {
      if (nextPinned) this.localPins.groups[row.id] = nextPinnedAt;
      else delete this.localPins.groups[row.id];
      this.savePinState();
      this.publish();
      return true;
    }
    if (!row.supportsPin) {
      if (nextPinned) this.localPins.bots[row.key] = nextPinnedAt;
      else delete this.localPins.bots[row.key];
      this.savePinState();
      this.publish();
      return true;
    }
    if (!row.host || !this.app.available(row.host)) {
      throw new Error('电脑已离线，无法置顶伙伴');
    }
    this.inFlightPins.add(key);
    const previousOptimistic = this.optimisticPins.get(key);
    this.optimisticPins.set(key, { pinned: nextPinned, pinnedAt: nextPinnedAt, baseRevision: row.revision, confirmed: false });
    this.publish();
    let succeeded = false;
    try {
      await this.app.home.ensureLink(row.host);
      const peer = this.app.home.peers.get(row.host);
      const invoke = peer?.call || ((ch, args) => this.app.requestHost(this.app.client, row.host, ch, args, () => {
        if (this.app.session?.id !== owner) throw new Error('账号已切换');
      }));
      const result = await invoke('maker:remote-resources:invoke', [{
        client: descriptor(this.app.locale),
        collectionId: collection,
        actionId: 'pin',
        resourceRef: { collectionId: collection, kind: 'bot', id: row.id },
        input: { pinned: nextPinned },
      }]);
      if (this.app.session?.id !== owner) return false;
      succeeded = true;
      const serverPinnedAt = typeof result?.pinnedAt === 'number' && Number.isFinite(result.pinnedAt) && result.pinnedAt > 0
        ? result.pinnedAt : nextPinnedAt;
      this.optimisticPins.set(key, { pinned: nextPinned, pinnedAt: nextPinned ? serverPinnedAt : 0, baseRevision: row.revision, confirmed: true });
      this.publish();
      return true;
    } catch (error) {
      if (this.app.session?.id === owner) {
        if (previousOptimistic) this.optimisticPins.set(key, previousOptimistic);
        else this.optimisticPins.delete(key);
        this.publish();
      }
      throw error;
    } finally {
      this.inFlightPins.delete(key);
      if (succeeded && this.app.session?.id === owner) {
        const peer = this.app.home?.peers?.get(row.host);
        if (peer?.bots) this.app.home.refreshCollectionSoon(peer, peer.bots);
      }
    }
  }
  acknowledgeCompanionTaskDone(host, botId, taskTokens) {
    if (!host || !botId) return;
    const key = rowKey(host, botId);
    const set = this.ackedDoneSessions.get(key) || new Set();
    let changed = false;
    for (const token of taskTokens || []) {
      if (token && !set.has(token)) {
        set.add(token);
        changed = true;
      }
    }
    if (changed) {
      this.ackedDoneSessions.set(key, set);
      this.publish();
    }
  }
  isCompanionTaskDoneAcked(host, botId, token) {
    if (!host || !botId || !token) return false;
    return !!this.ackedDoneSessions.get(rowKey(host, botId))?.has(token);
  }
  resolveHostUnread(row) {
    if (!this.readStateLoaded) return false;
    const replyAt = Number.isFinite(row.lastReplyAt) && row.lastReplyAt > 0 ? row.lastReplyAt : 0;
    const hostRead = typeof row.lastReadAt === 'number' && Number.isFinite(row.lastReadAt) && row.lastReadAt >= 0 ? row.lastReadAt : undefined;
    let localRead = this.readAt.get(row.key);
    let changed = false;
    if (localRead === undefined) {
      localRead = hostRead !== undefined && hostRead > 0 ? hostRead : replyAt;
      this.readAt.set(row.key, localRead);
      changed = true;
    }
    if (hostRead !== undefined && hostRead > localRead) {
      localRead = hostRead;
      this.readAt.set(row.key, localRead);
      changed = true;
    }
    if (changed) this.saveReadState();
    return replyAt > 0 && replyAt > localRead;
  }
  markCompanionRead(host, botId, at) {
    if (!host || !botId || !Number.isFinite(at) || at <= 0) return;
    const key = rowKey(host, botId);
    const prev = this.readAt.get(key) ?? 0;
    const nextAt = Math.max(prev, Math.floor(at));
    if (nextAt > prev || !this.readAt.has(key)) {
      this.readAt.set(key, nextAt);
      this.saveReadState();
      this.publish();
    }
    const peer = this.app.home?.peers?.get(host);
    const bot = peer?.bots?.rows?.find(item => item.id === botId);
    const hostRead = typeof bot?.lastReadAt === 'number' ? bot.lastReadAt : undefined;
    const reported = this.reportedRead.get(key) ?? 0;
    if (!peer?.call || hostRead === undefined || nextAt <= reported || nextAt <= hostRead) return;
    this.reportedRead.set(key, nextAt);
    Promise.resolve(peer.call('maker:remote-resources:invoke', [{
      client: descriptor(this.app.locale),
      collectionId: collection,
      actionId: 'read',
      resourceRef: { collectionId: collection, kind: 'bot', id: botId },
      input: { at: nextAt },
    }])).then(() => {
      if (bot && nextAt > (bot.lastReadAt ?? 0)) bot.lastReadAt = nextAt;
    }).catch(() => {
      if (this.reportedRead.get(key) === nextAt) this.reportedRead.delete(key);
    });
  }
  rows() {
    this.ensureReadStateLoaded();
    this.ensurePinStateLoaded();
    const homes = new Map(this.actors.map(a => [a.externalId, a]));
    const rows = new Map();
    const hostedBotsByKey = new Map();
    let fallbackCleaned = false;
    for (const { profile, memberNames, unreadByThread, mentionedSeqs, previewFromMainPage, topicReplies, topicRoots, ...row } of this.groups.rows.values()) {
      if (!this.groups.personal.hidden(row.id)) rows.set(row.key, row);
    }
    const listedGroups = new Set(this.groups.known);
    for (const peer of this.syncHostedPeers()) {
      const botsById = new Map((peer.bots || []).map(bot => [bot.id, bot]));
      for (const row of peer.groups || []) {
        if ((!this.groups.ready && !row.localGroup) || this.groups.personal.hidden(row.id) || listedGroups.has(row.id)) continue;
        listedGroups.add(row.id);
        const faces = row.memberLinks.map(member => {
          const buddy = botsById.get(member.botId);
          const title = member.label || buddy?.title || '';
          return { ...portraitFields(title), ...buddy, id: member.botId, key: JSON.stringify([row.key, member.botId]), host: peer.id, title };
        });
        rows.set(row.key, { ...row, faces });
      }
      for (const row of peer.bots || []) {
        hostedBotsByKey.set(row.key, row);
        if (this.pinStateLoaded && row.supportsPin && (row.key in this.localPins.bots)) {
          delete this.localPins.bots[row.key];
          fallbackCleaned = true;
        }
        const actor = homes.get(row.id);
        if (actor && actor.homeDeviceId !== row.host) continue;
        const cloudImage = publicAvatar(actor?.avatar);
        const unreadHint = this.resolveHostUnread(row);
        const liveSignal = row.sessionId ? peer.signals?.get(row.sessionId) : undefined;
        const livePhase = liveSignal?.isTurnRunning || liveSignal?.activityPhase === 'running' ||
          liveSignal?.activityPhase === 'needs-interaction' || liveSignal?.activityAttention === true
          ? liveSignal.activityPhase : undefined;
        rows.set(row.key, { ...row, unreadHint,
          isCloud: !!actor,
          homed: !!(actor && actor.homeDeviceId === row.host),
          ...(livePhase ? { livePhase } : {}),
          ...(liveSignal?.isTurnRunning ? { liveRunning: true } : {}),
          recentCall: peer.callReads?.get(row.key)?.revision === row.revision && peer.callReads?.get(row.key)?.result === true,
          ...(cloudImage && !row.preset && !row.usesGlyph ? { cloudImage } : {}) });
      }
    }
    if (fallbackCleaned) this.savePinState();
    this.reconcileOptimisticPins(hostedBotsByKey);
    for (const actor of homes.values()) {
      const host = actor.homeDeviceId, id = actor.externalId, key = rowKey(host, id);
      const hosted = rows.get(key);
      const cached = this.direct.get(actor.id);
      const direct = cached && !this.groups.personal.hidden(cached.roomId) ? cached : undefined;
      if (!hosted) rows.set(key, { key, host, id, title: actor.name, actor: actor.id, isCloud: true, homed: true,
        updated: direct?.updated || 0, preview: direct?.preview || '', ...portraitFields(actor.name, actor.avatar) });
    }
    return [...rows.values()].map(row => {
      // Official v0.1.174 & PR #17840: groups never show exterior red error dots from companion failures,
      // and muted groups suppress unread exterior attention.
      // PR #20507: if companion's done dot came from delegated tasks acknowledged by opening the companion,
      // suppress the companion's aggregated green done dot while keeping individual nested task unread dots.
      const effectivePhase = row.group && row.phase === 'error' ? undefined : row.phase;
      const doneToken = row.revision || String(row.updated || '');
      const suppressDoneDot = !row.group && effectivePhase === 'completed' && !row.liveRunning && !row.livePhase &&
        this.isCompanionTaskDoneAcked(row.host, row.id, doneToken);
      const activities = [];
      if (effectivePhase && !suppressDoneDot) activities.push({ phase: effectivePhase });
      if (row.livePhase && !(row.group && row.livePhase === 'error')) activities.push({ phase: row.livePhase });
      const groupUnreadAttention = row.group ? (!row.muted && row.mentioned === true) : !!(row.unread || row.unreadHint);
      const pin = this.pinStateOf(row);
      return { ...row,
        pinned: pin.pinned,
        pinnedAt: pin.pinnedAt,
        canPin: this.canTogglePin(row),
        badge: resolveTeammateStatus({ online: row.host ? this.app.available(row.host) : true,
          quietOffline: !!row.actor, activities,
          unread: groupUnreadAttention, working: Boolean(row.running || row.liveRunning) }) };
    }).sort((a, b) => {
      const pinDiff = Number(!!b.pinned) - Number(!!a.pinned);
      if (pinDiff !== 0) return pinDiff;
      if (a.pinned && b.pinned) {
        const pinAtDiff = (b.pinnedAt || 0) - (a.pinnedAt || 0);
        if (pinAtDiff !== 0) return pinAtDiff;
      }
      return (b.updated || 0) - (a.updated || 0) || a.key.localeCompare(b.key);
    });
  }
  hiddenGroups() {
    return [...(this.groups.hiddenRows?.values() || [])]
      .sort((a, b) => (b.updated || 0) - (a.updated || 0) || a.title.localeCompare(b.title));
  }
  async restoreHiddenGroup(groupId) {
    if (!chatId(groupId)) throw feedbackError('action_unavailable');
    await this.groups.personal.setHidden(
      (path, method, body) => this.api(path, body, method),
      groupId,
      false,
      util.generateRandomUUID(true),
    );
    this.groups.hiddenRows?.delete(groupId);
    await this.refresh();
    this.publish();
    return true;
  }
  queuePendingReadAck(roomId, threadKey, thread, seq) {
    if (!chatId(roomId) || !chatCursor(seq)) return;
    const key = roomId + ':' + (threadKey || 'main');
    const prev = this.pendingReadAcks.get(key);
    if (!prev || BigInt(seq) > BigInt(prev.seq)) {
      this.pendingReadAcks.set(key, { roomId, threadKey: threadKey || 'main', thread: thread || '', seq });
    }
  }
  async flushPendingReadAcks() {
    if (!this.pendingReadAcks.size) return;
    for (const [key, entry] of [...this.pendingReadAcks.entries()]) {
      if (this.app.companions !== this) return;
      try {
        const receipt = await this.api('/conversations/' + entry.roomId + '/read', {
          operationId: 'read-' + entry.roomId + ':' + entry.threadKey + ':' + entry.seq,
          readSeq: entry.seq,
          ...(entry.thread ? { threadRootId: entry.thread } : {}),
        });
        if (this.app.companions !== this) return;
        const current = this.pendingReadAcks.get(key);
        if (current && BigInt(current.seq) <= BigInt(entry.seq)) this.pendingReadAcks.delete(key);
        if (chatCursor(receipt?.readSeq)) {
          const latest = this.groups.rows.get(entry.roomId);
          if (latest?.unreadByThread) {
            const pending = latest.unreadByThread.get(entry.threadKey) || [];
            latest.unreadByThread.set(entry.threadKey, pending.filter(n => BigInt(n) > BigInt(receipt.readSeq)));
            latest.unread = unreadCount(latest.unreadByThread);
            latest.mentioned = hasUnreadMention(latest);
          }
        }
      } catch (error) {
        if (lostRoom(error)) this.pendingReadAcks.delete(key);
      }
    }
  }
  loadCall(key, visible = true) {
    if (!visible) { this.visibleBuddies.delete(key); return; }
    this.visibleBuddies.add(key);
    for (const peer of this.app.home.peers.values()) {
      const row = peer.bots?.rows.find(item => item.key === key);
      if (row?.sessionId) return this.readCall(peer, row);
    }
  }
  refreshVisibleCalls(peer) {
    const keys = new Set(peer.bots?.rows.map(row => row.key));
    for (const key of peer.callReads?.keys() || []) if (!keys.has(key)) peer.callReads.delete(key);
    for (const row of peer.bots?.rows || []) {
      if (row.sessionId && this.visibleBuddies.has(row.key)) this.readCall(peer, row);
    }
  }
  readCall(peer, row) {
    const cache = peer.callReads ??= new Map();
    const existing = cache.get(row.key);
    if (existing && existing.revision === row.revision && existing.sessionId === row.sessionId) return existing.flight;
    const entry = { revision: row.revision, sessionId: row.sessionId };
    cache.set(row.key, entry);
    const current = () => this.app.companions === this && this.app.home.peers.get(peer.id) === peer &&
      this.visibleBuddies.has(row.key) && cache.get(row.key) === entry &&
      peer.bots?.rows.some(item => item.key === row.key && item.sessionId === row.sessionId && item.revision === row.revision);
    entry.flight = this.app.home.pool.run(async () => {
      if (!current()) return;
      const result = await peer.recentCall(row.sessionId);
      if (current()) {
        entry.result = result;
        if (result) this.publish();
      }
    }).catch(() => {}).finally(() => {
      if (entry.result === undefined && cache.get(row.key) === entry) cache.delete(row.key);
    });
    return entry.flight;
  }
  async api(path, body, method, chatActor) {
    const app = this.app;
    const current = () => { if (app.companions !== this || !app.session) throw feedbackError('login_signed_out'); };
    current();
    const url = chatApiBaseUrl + '/v1' + path;
    const token = await app.token();
    current();
    try {
      const result = await request(url, body, token, method, chatActor);
      current();
      return result;
    } catch (error) {
      current();
      if (error.httpStatus !== 401) throw error;
      if (app.access === token) app.expires = 0;
      const fresh = await app.token();
      current();
      const result = await request(url, body, fresh, method, chatActor);
      current();
      return result;
    }
  }
  refresh() {
    if (this.flight) return this.flight;
    this.flight = this.readRoster().finally(() => { this.flight = null; });
    return this.flight;
  }
  async readActors(me, initial) {
    const actors = me?.actor?.kind === 'human' && me.capabilities?.companionHome === true ? await this.api('/actors') : [];
    if (this.app.companions !== this || !Array.isArray(actors)) return;
    this.actors = actors.filter(a => a?.kind === 'bot' && !a.disabled && chatId(a.id) && typeof a.externalId === 'string' && a.externalId && typeof a.homeDeviceId === 'string' && a.homeDeviceId && typeof a.name === 'string');
    if (initial && this.actors.length) this.publish();
  }
  async readGroupActivity(key, activity) {
    try {
      const stored = await this.app.cache.read(key);
      const entries = Array.isArray(stored) ? stored.slice(0, 100).filter(r => chatId(r?.id) && chatCursor(r.head) && Number.isFinite(r.updated)) : [];
      this.savedGroupOrder ??= JSON.stringify(entries);
      for (const row of entries) activity.set(row.id, row);
    } catch { }
  }
  async saveGroupActivity(key) {
    if (!this.app.cache || this.groups.error) return;
    const entries = this.app.state.companions.filter(r => r.group && !r.host && chatCursor(r.head) && r.updated > 0)
      .slice(0, 100).map(({ id, head, revision, updated }) => ({ id, head, revision, updated }));
    const signature = JSON.stringify(entries);
    if (signature === this.savedGroupOrder) return;
    try {
      await this.app.cache.write(key, entries);
      this.savedGroupOrder = signature;
    } catch { }
  }
  async readRoster() {
    const app = this.app;
    let verifiedActor;
    try {
      const key = [app.session.id, '', '', 'group-activity'];
      const savedActivity = !this.groups.ready && app.cache ? new Map() : undefined;
      if (savedActivity) this.readGroupActivity(key, savedActivity);
      const me = await this.api('/me');
      this.independentReplies = me?.capabilities?.independentReplies === 1;
      const [actors, groups] = await Promise.allSettled([
        this.readActors(me, !this.groups.ready),
        this.groups.read(path => this.api(path), me, { savedActivity, publishInitial: () => { if (app.companions === this) this.publish(); } }),
      ]);
      if (app.companions !== this) return;
      if (actors.status === 'rejected' && lostRoom(actors.reason)) this.actors = [];
      this.error = actors.status !== 'fulfilled';
      if (groups.status === 'rejected') this.groupFailure(groups.reason);
      else {
        verifiedActor = me.actor.id;
        for (const [id, cached] of this.direct) {
          if (!this.groups.directRooms.has(cached.roomId) || this.groups.personal.hidden(cached.roomId)) this.direct.delete(id);
        }
        this.publish();
        await Promise.all([
          this.flushPendingReadAcks(),
          this.saveGroupActivity(key),
          actors.status === 'fulfilled' ? this.readDirectPreviews() : undefined,
        ]);
      }
    } catch (error) {
      if (app.companions !== this) return;
      this.groupFailure(error);
      if (lostRoom(error)) this.actors = [];
      this.error = error.httpStatus !== 404;
    }
    if (app.companions === this) this.publish();
    return verifiedActor;
  }
  async readDirectPreviews() {
    const next = new Map();
    const pending = this.actors.values();
    const hosted = new Set(this.syncHostedPeers().flatMap(peer => (peer.bots || []).map(row => row.key)));
    const worker = async () => {
      for (const actor of pending) {
        const id = this.openedDirectRooms.get(actor.id) || directRoomKey(this.groups.self, actor.id);
        if (!this.groups.directRooms.has(id) || this.groups.personal.hidden(id) || hosted.has(rowKey(actor.homeDeviceId, actor.externalId))) continue;
        const head = this.groups.directRooms.get(id), cached = this.direct.get(actor.id);
        const previous = cached?.roomId === id ? cached : undefined;
        const sameHead = head !== undefined && previous && previous.head === head;
        if (sameHead && !previous.before) { next.set(actor.id, previous); continue; }
        try {
          let before = sameHead ? previous.before : '';
          let anchor = sameHead ? previous.anchor : '';
          let preview = '', updated = 0;
          for (let pages = 0; pages < 2; pages++) {
            const limit = before ? 50 : 1;
            const page = await this.api('/conversations/' + id + '/messages?limit=' + limit + (before ? '&before=' + before : ''));
            if (!Array.isArray(page)) throw feedbackError('room_history_invalid');
            const message = page.find(m => m && !m.deleted && !m.threadRootId && m.origin !== 'system' && cloudMessageBody(m));
            if (message) { preview = singleLinePreview(cloudMessageBody(message)); updated = Date.parse(message.createdAt) || 0; before = ''; break; }
            const last = page.length === limit ? page[limit - 1]?.seq : '';
            if (!chatCursor(last) || (before && BigInt(last) >= BigInt(before))) { before = ''; break; }
            if (!before) anchor = last;
            before = head === undefined && !before && previous?.anchor === last && previous.before ? previous.before : last;
          }
          next.set(actor.id, { roomId: id, head, before, anchor, preview, updated });
        } catch (error) {
          if (previous && !lostRoom(error)) next.set(actor.id, previous);
        }
      }
    };
    await Promise.all([worker(), worker()]);
    this.direct = next;
  }
  groupFailure(error) {
    if (lostRoom(error)) { this.groups.rows.clear(); this.direct.clear(); }
    this.groups.ready = error.httpStatus === 404 || (!lostRoom(error) && this.groups.ready);
    this.groups.error = error.httpStatus !== 404;
  }
  groupProfile(room) {
    if (!room?.group) return undefined;
    if (!room.host) {
      const profile = this.groups.rows.get(room.id)?.profile;
      return profile && { ...profile, running: !!room.running };
    }
    const detail = room.hostProfile;
    if (!detail) return undefined;
    const bots = new Map((this.app.home.peers.get(room.host)?.bots?.rows || this.hosted.get(room.host)?.bots || []).map(bot => [bot.id, bot]));
    const members = detail.members.map(member => {
      const buddy = bots.get(member.botId);
      const title = member.name;
      const portrait = member.avatarUrl || member.avatar;
      return { ...portraitFields(title), ...(buddy || {}), ...(portrait ? portraitFields(title, portrait) : {}),
        id: member.botId, key: JSON.stringify([room.key, member.botId]), host: room.host, title, role: member.role,
        kind: member.actorKind, owned: member.isOwned, isSelf: member.isSelf, assistant: member.assistant, status: member.status,
        guestAccess: member.guestAccess, accessRevision: member.accessRevision,
        displayName: member.displayName, nickname: member.nickname, ownerName: member.ownerName,
        orgName: member.orgName, showOrgName: member.showOrgName, external: member.external,
        department: member.department, departmentPath: member.departmentPath };
    });
    return { ...detail, members };
  }
  publish() {
    const rows = this.rows();
    const room = this.open;
    const selected = room && rows.find(row => row.key === room.key);
    if (room && !selected &&
        !(room.moving && this.actors.some(a => a.id === room.actor && a.homeDeviceId === room.moving))) this.close();
    const creationHosts = this.syncHostedPeers().filter(p => this.app.available(p.id) && (p.canCreateGroup || p.canCreateBuddy))
      .map(p => ({ id: p.id, bot: !!p.canCreateBuddy, group: !!p.canCreateGroup }));
    this.app.show({ creationHosts, companions: rows, ...(selected?.group ? { cloudCompanion: selected } : {}),
      cloudProfile: this.groupProfile(this.open), companionError: !!(this.error || this.groups.error) ||
      [...this.app.home.peers.values()].some(peer => peer.bots?.error || peer.groups?.error) });
    if (room && this.open === room && room.group && !room.host && !room.thread && room.topicReplies !== this.groups.rows.get(room.id)?.topicReplies) this.present(room);
    if (room?.waitingForHost && selected && !selected.actor && !selected.group && this.canResumeDirectRoom(room) && this.app.available(selected.host)) {
      room.waitingForHost = false;
      this.app.openCompanion(selected.key, room).catch(error => { if (this.canResumeDirectRoom(room)) this.app.report(error); });
    }
  }
  close() {
    if (this.open) {
      clearTimeout(this.open.readTimer);
      clearTimeout(this.open.focusTimer);
      // PR #17924: preserve un-acknowledged read progress when leaving a group so recovery flushes it.
      if (this.open.group && !this.open.host && this.open.seen) {
        const roomId = this.open.id, thread = this.open.thread || '', threadKey = thread || 'main', seq = this.open.seen;
        this.open.seen = undefined;
        this.queuePendingReadAck(roomId, threadKey, thread, seq);
        this.flushPendingReadAcks().catch(() => {});
      }
    }
    clearTimeout(this.open?.timer);
    if (this.open?.transfer) { this.open.transfer.cancelled = true; this.open.transfer.abort?.(); }
    this.open = null;
    this.app.show({ homeMove: '', homeTarget: '', cloudThread: '', cloudRoot: undefined, cloudPending: undefined, cloudCompanion: undefined, cloudProfile: undefined, cloudMessages: [], cloudOlder: false, cloudLoading: false, cloudError: false });
  }
  async hostCall(host, channel, args, check) {
    const app = this.app, client = app.client;
    const guard = () => {
      check?.();
      if (app.companions !== this) throw feedbackError('room_switched');
      if (!client || app.client !== client || !app.available(host)) throw feedbackError('room_offline');
    };
    guard();
    try {
      if (!app.home.peers.get(host)?.opened && !client.isLinkReady?.(host)) await openControllerLink(client, host);
      return await app.requestHost(client, host, channel, args, guard);
    } catch (error) {
      if (app.companions === this && app.client === client && ['ACCESS_REVOKED', 'REMOTE_DISABLED'].includes(error.code)) await app.forgetHost(host);
      throw error;
    }
  }
  sendHostGroup(room, body) {
    const peer = this.app.home.peers.get(room.host);
    return peer?.groupSend ? peer.groupSend(room.id, body)
      : hostGroupSend((channel, args) => this.hostCall(room.host, channel, args), room.id, body, this.app.locale);
  }
  notificationRow({ conversation, chatActorId, thread }) {
    if (chatActorId !== this.groups.self || this.groups.personal.hidden(conversation)) return;
    const group = this.groups.rows.get(conversation);
    if (group) return this.rows().find(row => row.key === group.key && row.group && !row.host);
    if (thread || this.error || !this.groups.directRooms.has(conversation)) return;
    const actor = this.actors.find(a => (this.openedDirectRooms.get(a.id) || directRoomKey(chatActorId, a.id)) === conversation);
    const row = actor && this.rows().find(item => item.key === rowKey(actor.homeDeviceId, actor.externalId));
    if (row) return { ...row, actor: actor.id };
  }
  async notificationRoot({ conversation, thread }) {
    const raw = await this.api('/conversations/' + conversation + '/messages/' + thread);
    if (raw?.conversationId !== conversation || raw.id !== thread || raw.threadRootId || raw.deleted) throw feedbackError('room_unavailable');
    const root = serverMessage(raw, { group: true }, this.groups.self, this.groups.rows.get(conversation)?.memberNames);
    if (!root?.interactive) throw feedbackError('room_unavailable');
    return root;
  }
  async openRoom(row, target, root) {
    this.close();
    if (row.group) {
      this.seenGroupErrors.set(row.key, Math.max(row.updated || 0, Date.now()));
      if (row.phase === 'error') this.publish();
    }
    const room = { botId: row.id, key: row.key, group: !!row.group, host: row.host, id: row.group ? row.id : target?.conversation || '',
      actor: row.actor, messages: new Map(), focus: target?.message, navigationEpoch: this.app.navigationEpoch };
    room.waitingForHost = !target && !!row.actor && !row.group && (!this.app.directoryReady || this.app.available(row.host));
    this.open = room;
    this.app.show({ cloudCompanion: row, cloudProfile: this.groupProfile(room), cloudMessages: [], cloudOlder: false, cloudLoading: true, cloudError: false });
    if (root) {
      room.messages.set(root.id, root);
      await this.thread(root.id);
      room.focus = '';
    } else await this.loadRoom(room);
    if (!target || !this.canResumeDirectRoom(room)) return;
    if (!room.messages.has(target.message)) return this.resumeDirectRoom(room);
    room.awaitingMessage = target.message;
    room.focusTimer = setTimeout(() => {
      room.awaitingMessage = undefined;
      if (room.readTimer === undefined) this.resumeDirectRoom(room);
    }, notificationFocusTimeoutMs);
  }
  canResumeDirectRoom(room) {
    return this.open === room && this.app.companions === this && !room.group && !room.moving &&
      room.navigationEpoch === this.app.navigationEpoch;
  }
  resumeDirectRoom(room) {
    if (!this.canResumeDirectRoom(room)) return;
    clearTimeout(room.focusTimer);
    room.focusTimer = undefined;
    room.waitingForHost = true;
    this.publish();
  }
  async loadRoom(room) {
    if (room.group) {
      const key = [this.app.session.id, room.host, room.id, 'group-send:' + (room.thread || '')];
      const pending = await this.app.cache.read(key);
      if (this.open !== room) return;
      this.app.show({ cloudPending: pending || room.draft });
    }
    await this.readRoom();
  }
  async thread(id) {
    const main = this.open;
    const root = main?.messages.get(id);
    if (!main?.group || main.host || main.thread || !root?.interactive || !chatId(id)) return;
    const room = { ...main, messages: new Map(), parent: main, thread: id, reading: false, readTimer: undefined, seen: undefined, draft: undefined, gap: undefined, refreshRequested: false, loadedOlder: false, before: null, loading: false };
    this.open = room;
    this.app.show({ cloudThread: id, cloudRoot: root, cloudMessages: [], cloudPending: undefined, cloudOlder: false, cloudLoading: true, cloudError: false });
    await this.loadRoom(room);
  }
  leaveThread() {
    if (!this.open?.parent) return false;
    const main = this.open.parent;
    this.open = main;
    this.app.show({ cloudThread: '', cloudRoot: undefined, cloudOlder: !!main.before, cloudError: false, cloudPending: undefined, cloudLoading: false });
    this.present(main);
    this.loadRoom(main).catch(e => { if (this.open === main) this.app.report(e); });
    return true;
  }
  present(room) {
    const replies = room.group && !room.host && !room.thread ? this.groups.rows.get(room.id)?.topicReplies : undefined;
    room.topicReplies = replies;
    const rows = Array.from(room.messages.values(), row => {
      if (!replies || !(row.replyCount > 0)) return row;
      const latest = replies.get(row.id);
      const topicReplies = latest && row.replyCount >= latest.length ? latest.map(reply => {
        const at = Date.parse(reply.createdAt);
        return Number.isFinite(at) ? { ...reply, time: formatBotMessageGroupTime(at, this.app.locale) } : reply;
      }) : [];
      return { ...row, topicReplies };
    });
    if (!room.host || !room.group) rows.sort((a,b) => compareRoomRows(a,b,!room.group));
    this.app.show({ cloudMessages: conversationRows(rows, this.app.locale, room.group && !room.thread, !room.group), cloudOlder: !!room.before });
  }
  async createOn(host, kind, name, members, portrait, requestId) {
    const app = this.app;
    if (!app.available(host) || !name.trim()) throw new Error(feedbackText('action_unavailable'));
    if (!app.home.peers.get(host)?.call) await app.home.load(host);
    const peer = app.home.peers.get(host);
    if (!peer?.call) throw new Error(feedbackText('action_unavailable'));
    let result;
    if (kind === 'bot' && peer.canCreateBuddy) {
      const client = {...descriptor(app.locale), primitives:['status','session-link','markdown','form','action','list','search']};
      const ref = {collectionId:collection, kind:'bot', id:'create'};
      const form = await peer.call('maker:remote-resources:get', [{client,ref}]);
      const block = form?.blocks?.find(b => b.id === 'create' && b.primitive === 'form');
      const action = form?.actions?.find(a => a.id === block?.data?.actionId && !a.disabled);
      if (form?.ref?.id !== ref.id || form.ref.collectionId !== ref.collectionId || !action || !portrait || !requestId) throw new Error(feedbackText('action_unavailable'));
      result = await peer.call('maker:remote-resources:invoke',[{client, collectionId:collection, resourceRef:ref,
        actionId:action.id, input:{name:name.trim(), avatarImageBase64:portrait, requestId}}]);
    } else if (kind === 'group' && peer.canCreateGroup && Array.isArray(members) && members.length <= 6 && members.every(id => peer.bots?.rows.some(b => b.id === id))) {
      result = await peer.call('maker:remote-resources:invoke',[{client:{...descriptor(app.locale),primitives:BOT_GROUP_CLIENT_PRIMITIVES},
        collectionId:'bot-groups', actionId:'create', input:{name:name.trim(), botIds:members}}]);
    } else throw new Error(feedbackText('action_unavailable'));
    if (result?.ok === false || result?.error) {
      throw Object.assign(new Error(feedbackText('action_unavailable')), { code: 'CREATE_REJECTED' });
    }
    const id = result?.effects?.find(e => e.kind === 'navigate' && e.target?.kind === 'resource' &&
      e.target.ref?.collectionId === (kind === 'group' ? 'bot-groups' : collection) && e.target.ref.kind === (kind === 'group' ? 'bot-group' : 'bot'))?.target.ref.id;
    if (!id) throw new Error(feedbackText('action_unavailable'));
    await (kind === 'group' ? peer.groups : peer.bots)?.refresh();
    if (app.companions !== this) return '';
    const findCreated = () => this.rows().find(row => row.id === id &&
      (row.host === host || (kind === 'group' && !row.host)))?.key || '';
    const key = findCreated();
    if (key || kind !== 'group') return key;
    await this.refresh();
    return app.companions === this ? findCreated() : '';
  }
  seenMessage(id, key, thread) {
    const room = this.open, row = room?.messages.get(id);
    if (!room?.id || (room.group && room.host) || room.key !== key || (room.thread || '') !== thread || !row || !chatCursor(row.seq)) return;
    if (!room.group && (!room.actor || !chatId(room.id) || BigInt(room.acknowledged || 0) >= BigInt(row.seq))) return;
    const directory = this.groups.rows.get(room.id);
    const threadKey = thread || 'main';
    if (room.group && !directory?.unreadByThread?.get(threadKey)?.some(seq => BigInt(seq) <= BigInt(row.seq))) return;
    if (id === room.awaitingMessage) room.awaitingMessage = undefined;
    if (!room.seen || BigInt(row.seq) > BigInt(room.seen)) room.seen = row.seq;
    if (room.readTimer || room.reading) return;
    const ack = async () => {
      room.readTimer = undefined;
      if (this.app.companions !== this || this.open !== room) return;
      const seq = room.seen; room.seen = undefined; room.reading = true;
      if (room.focusTimer !== undefined && !room.awaitingMessage) this.resumeDirectRoom(room);
      try {
        const receipt = await this.api('/conversations/' + room.id + '/read', {
          operationId:'read-' + room.id + ':' + threadKey + ':' + seq, readSeq:seq, ...(thread ? {threadRootId:thread} : {}) });
        if (this.app.companions !== this || !chatCursor(receipt?.readSeq)) return;
        room.acknowledged = receipt.readSeq;
        if (room.seen && BigInt(room.seen) <= BigInt(receipt.readSeq)) room.seen = undefined;
        const latest = this.groups.rows.get(room.id);
        if (latest?.unreadByThread) {
          const pending = latest.unreadByThread.get(threadKey) || [];
          latest.unreadByThread.set(threadKey,pending.filter(n => BigInt(n) > BigInt(receipt.readSeq)));
          latest.unread = unreadCount(latest.unreadByThread);
          latest.mentioned = hasUnreadMention(latest);
          this.publish();
        }
      } catch {
        this.queuePendingReadAck(room.id, threadKey, thread, seq);
      }
      finally {
        room.reading = false;
        if (room.seen && this.open === room) room.readTimer = setTimeout(ack,250);
      }
    };
    room.readTimer = setTimeout(ack,250);
  }
  async readRoom(older = false, quiet = false) {
    const room = this.open;
    if (!room || (older && !room.before)) return;
    if (room.loading) {
      if (!older) room.refreshRequested = true;
      return;
    }
    const current = () => this.app.companions === this && this.open === room;
    const hostCall = (channel, args) => this.hostCall(room.host, channel, args);
    room.loading = true;
    this.app.show({ cloudLoading: !quiet || !room.messages.size, cloudError: false });
    try {
      if (room.group && room.host) {
        const peer = this.app.home.peers.get(room.host);
        const { messages, profile } = peer?.groupHistory
          ? await peer.groupHistory(room.id)
          : await hostGroupHistory(hostCall, room.id, this.app.locale);
        if (current()) {
          room.hostProfile = profile;
          room.messages = new Map(messages.map(m => [m.id, m]));
          this.seenGroupErrors.set(room.key, Math.max(Date.now(), this.seenGroupErrors.get(room.key) || 0));
          this.app.show({ cloudProfile: this.groupProfile(room) });
          this.present(room);
        }
        return;
      }
      if (!room.id) {
        const operationId = 'companion-room:' + room.actor;
        const name = this.app.state.cloudCompanion.title.trim().slice(0, 160) || '伙伴';
        const body = { kind: 'direct', name, participants: [room.actor], sourceId: room.actor };
        let result;
        try { result = await this.api('/conversations', { ...body, operationId }); }
        catch (error) {
          if (!current() || error.httpStatus !== 409 || error.code !== 'OPERATION_CONFLICT') throw error;
          const hash = cryptoFramework.createMd('SHA256');
          hash.updateSync({ data: new util.TextEncoder().encodeInto(name) });
          const suffix = Array.from(hash.digestSync().data).slice(0, 6).map(n => n.toString(16).padStart(2, '0')).join('');
          result = await this.api('/conversations', { ...body, operationId: operationId + ':' + suffix });
        }
        if (!current()) return;
        if (!chatId(result?.id)) throw feedbackError('room_unavailable');
        room.id = result.id;
        this.openedDirectRooms.set(room.actor, result.id);
      }
      const activity = room.group && !room.thread && !older ? this.api('/conversations/' + room.id + '/executions').catch(() => undefined) : undefined;
      const clearBoundaryFetch = !room.group && !older && room.actor
        ? this.api('/preferences?key=' + encodeURIComponent('companion.session-clear.v1'), undefined, 'GET', room.actor).catch(() => undefined)
        : undefined;
      const page = await this.api('/conversations/' + room.id + '/messages?limit=100' + (room.thread ? '&threadRootId=' + room.thread : '') + (older ? '&before=' + room.before : ''));
      if (!current()) return;
      if (!Array.isArray(page)) throw feedbackError('room_history_invalid');
      if (clearBoundaryFetch) {
        const rows = await clearBoundaryFetch;
        if (!current()) return;
        const entry = Array.isArray(rows) ? rows.find(item => item && item.key === 'companion.session-clear.v1') : undefined;
        const ms = entry?.value && typeof entry.value === 'object' ? entry.value.clearedAtMs : null;
        if (typeof ms === 'number' && Number.isSafeInteger(ms) && ms > 0) {
          room.clearedAt = typeof room.clearedAt === 'number' ? Math.max(room.clearedAt, ms) : ms;
        }
      }
      const clearBoundary = !room.group && typeof room.clearedAt === 'number' ? room.clearedAt : null;
      const before = page.length === 100 ? page[99]?.seq : null;
      if (before !== null && (!chatCursor(before) || (older && BigInt(before) >= BigInt(room.before)))) throw feedbackError('room_history_invalid');
      const retain = !older && room.loadedOlder && before;
      const overlaps = retain && page.some(m => room.messages.has(m.id));
      const reachedGap = older && room.gap && page.some(m => chatCursor(m?.seq) && BigInt(m.seq) <= room.gap.previousHead);
      if (retain && !overlaps && !room.gap) {
        let previousHead = BigInt(0);
        for (const row of room.messages.values()) if (BigInt(row.seq) > previousHead) previousHead = BigInt(row.seq);
        room.gap = { before: room.before, previousHead };
      }
      if (!older && !before) room.gap = undefined;
      let hitClearBoundary = false;
      if (!older) {
        let clearedAny = false;
        for (const [id, old] of room.messages) {
          const oldTime = Date.parse(old.createdAt);
          const cleared = clearBoundary !== null && Number.isFinite(oldTime) && oldTime <= clearBoundary;
          if (cleared) clearedAny = true;
          if (!retain || BigInt(old.seq) >= BigInt(before) || cleared) {
            room.messages.delete(id);
          }
        }
        if (clearedAny && room.messages.size === 0) {
          room.gap = undefined;
          room.loadedOlder = false;
        }
        if (!retain) room.loadedOlder = false;
      }
      for (const message of page) {
        if (!message?.id || !chatCursor(message.seq)) continue;
        const messageTime = Date.parse(message.createdAt);
        if (clearBoundary !== null && Number.isFinite(messageTime) && messageTime <= clearBoundary) {
          room.messages.delete(message.id);
          hitClearBoundary = true;
          continue;
        }
        if (message.deleted || (message.threadRootId || '') !== (room.thread || '') || (!room.group && message.origin === 'system')) {
          room.messages.delete(message.id); continue;
        }
        const row = serverMessage(message, room, this.groups.self, this.groups.rows.get(room.id)?.memberNames);
        if (row) room.messages.set(row.id, row);
        else room.messages.delete(message.id);
      }
      const group = room.group ? this.groups.rows.get(room.id) : undefined;
      if (group?.topicReplies) {
        if (!room.thread) compareTopicRoots(group, page);
        else if (!older) {
          const latest = topicReplies(page, group.memberNames).get(room.thread);
          if (latest) group.topicReplies.set(room.thread, latest);
          else group.topicReplies.delete(room.thread);
          group.topicRoots.delete(room.thread);
        }
      }
      if (older) room.loadedOlder = true;
      const nextBefore = hitClearBoundary ? null : before;
      if (hitClearBoundary) {
        room.before = null;
        room.gap = undefined;
      } else if (reachedGap) {
        room.before = room.gap.before;
        room.gap = undefined;
      } else if (!retain || !overlaps) room.before = nextBefore;
      this.present(room);
      if (activity) {
        const executions = await activity;
        if (current() && Array.isArray(executions)) {
          room.running = executions.some(e => ['queued', 'running', 'needs_input', 'stopping'].includes(e?.status));
          this.app.show({ cloudProfile: this.groupProfile(room) });
        }
      }
    } catch (error) {
      if (current()) {
        if (room.group && lostRoom(error)) {
          if (room.host) {
            if (error.code === 'SERVER_OWNED_GROUP') this.groups.known.add(room.id);
            const list = this.app.home.peers.get(room.host)?.groups;
            if (list) list.rows = list.rows.filter(row => row.id !== room.id);
            else if (error.code !== 'SERVER_OWNED_GROUP') {
              const rows = await hostGroups(hostCall, { id: room.host, hasGroups: true }, this.app.locale).catch(() => undefined);
              if (!current()) return;
              const hosted = this.hosted.get(room.host);
              if (rows && hosted) hosted.groups = rows;
              this.app.show({ cloudError: true });
            }
          } else this.groups.rows.delete(room.id);
          this.publish();
          return;
        }
        if (lostRoom(error)) {
          if (room.actor) { this.direct.delete(room.actor); this.publish(); }
          room.messages.clear(); room.before = null; this.app.show({ cloudMessages: [], cloudOlder: false }); }
        this.app.show({ cloudError: true });
      }
    } finally {
      room.loading = false;
      if (current()) {
        this.app.show({ cloudLoading: false });
        if (room.refreshRequested) {
          room.refreshRequested = false;
          await this.readRoom(false, quiet);
        }
      }
    }
  }
}
