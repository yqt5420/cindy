import { CONTROLLER_CAPABILITY_ORCA_WORKER_ACTIVITY_V1, controllerCapabilitiesFor, openControllerLink } from './controllerLink';
import { botGroupResourceRef, REMOTE_RESOURCE_PROTOCOL_VERSION, BOT_GROUP_CLIENT_PRIMITIVES } from './protocol.generated';
import { HomeDeviceSyncLimiter, readHomeSessionList, isTransientRemoteError, isOptimisticConnectionError, buildSessionScheduleIndex, normalizeScheduleList, normalizeScheduleRuns, CINDY_MAKE_ENABLED, isCindyMakeSource, isTeammateTask, indexActiveOrcaWorkersByLead, getActiveOrcaWorkersForLead, parseAutoRunStartedAt } from './protocol.generated';
import { hostGroups, hostGroupHistory, hostGroupSend } from './groupChats';
import { hostCompanions } from './companions';
import { hasMessageContent, taskPage } from './taskModel';
import { buildMobileVoiceDictionaryEntryViews, isFresherSameHostMobileVoiceDictionarySnapshot, DEVICE_LINK_VOICE_DICTIONARY_GET_CHANNEL, normalizeRemoteMoney, PROJECT_EMOJIS, parseProjectLetters, prNumberLabel, remotePrStatuses, prStatusQuery, PROJECT_ALIASES_GET_CHANNEL, parseHostProjectAliasesSnapshot, projectAliasComparisonKey, resolveProjectIcon, resolveProjectNotificationsMuted, PROJECT_ICON_IMAGE_CHANNEL, PROJECT_AUTO_ICON_CHANNEL, isProjectImage, isProjectImageDraft, parseAutomaticProjectIcon, SIDEBAR_GET_PROJECT_ORDER_CHANNEL, SIDEBAR_APPLY_PROJECT_ORDER_CHANNEL, SIDEBAR_PROJECT_ORDER_CHANGED_CHANNEL, parseSyncedProjectOrderSnapshot, normalizeProjectOrderPath, isHostLocalProjectKey } from './protocol.generated';
import { ProjectSettings } from './taskActions';
import { isHomeTaskListSession, homeTask, matchesHomeDisplay } from './homeList';
import { invalidateComposerPlugins } from './composerPlugins';

function scheduleIndex(bindings, snapshot) {
  const schedules = new Map(normalizeScheduleList(bindings).map(row => [row.id, row]));
  const runs = new Map();
  const inflight = new Map((snapshot?.inflightPolicies || []).map(row => [row.runId, row.sessionId]));
  for (const row of snapshot?.runs || []) {
    if (!row?.scheduleId || !row.runId) continue;
    if (!schedules.has(row.scheduleId)) schedules.set(row.scheduleId, { id: row.scheduleId, name: row.scheduleName, status: row.scheduleStatus });
    const sessionId = row.sessionId || (row.status === 'running' ? inflight.get(row.runId) : undefined);
    const [run] = normalizeScheduleRuns([{ ...row, id: row.runId, sessionId }]);
    if (!run) continue;
    if (!runs.has(row.scheduleId)) runs.set(row.scheduleId, []);
    runs.get(row.scheduleId).push(run);
  }
  const index = buildSessionScheduleIndex([...schedules.values()], runs);
  return new Map([...index].map(([id, info]) => [id, {
    scheduleId: info.scheduleId || '',
    scheduleName: info.scheduleName || '',
    scheduleStatus: info.scheduleStatus || '',
    nextFireAt: typeof info.nextFireAt === 'number' && Number.isFinite(info.nextFireAt) ? info.nextFireAt : undefined,
    latestRunAt: typeof info.latestRunAt === 'number' && Number.isFinite(info.latestRunAt) ? info.latestRunAt : 0,
    allStopped: info.allSchedulesStopped === true,
    following: info.hasActiveFollowUp === true,
    running: info.running === true,
    unreadCount: info.unreadCount || 0,
    hasUnreadFailedRun: info.hasUnreadFailedRun === true,
    unreadRunIds: Array.isArray(info.unreadRunIds) ? info.unreadRunIds.slice() : [],
  }]));
}

const sameScheduleInfo = (a, b) => a === b || (!!a && !!b &&
  a.scheduleId === b.scheduleId && a.scheduleName === b.scheduleName &&
  a.scheduleStatus === b.scheduleStatus && a.nextFireAt === b.nextFireAt &&
  a.latestRunAt === b.latestRunAt && a.allStopped === b.allStopped &&
  a.following === b.following && a.running === b.running &&
  a.unreadCount === b.unreadCount && a.hasUnreadFailedRun === b.hasUnreadFailedRun &&
  (a.unreadRunIds?.length || 0) === (b.unreadRunIds?.length || 0) &&
  (a.unreadRunIds || []).every((id, index) => id === b.unreadRunIds?.[index]));

const isDetailOnlyRow = row => row.source === 'side-chat' || (row.source === 'bot' && !isTeammateTask(row));
const isExcludedHomeRow = row => !row?.id || row.status === 'deleted' || !!row.hiddenAt ||
  isDetailOnlyRow(row) || (!CINDY_MAKE_ENABLED && isCindyMakeSource(row.source));

const LIST_LIMIT = 200;
const rowStatus = row => row.status === 'archived' ? 'archived' : 'active';
const VOICE_DICTIONARY_WAIT_MS = 5000;

function waitAtMost(work, ms) {
  let timer;
  return Promise.race([work, new Promise(resolve => { timer = setTimeout(resolve, ms); })]).finally(() => clearTimeout(timer));
}

function normalizeVoiceDictionarySnapshot(reply) {
  if (!reply?.ok || !Array.isArray(reply.entries)) return undefined;
  const entries = reply.entries.filter(entry => typeof entry?.text === 'string' && entry.text.trim()).slice(0, 1000)
    .map(entry => ({
      text: entry.text.trim(),
      frequency: entry.frequency,
      aliases: Array.isArray(entry.aliases) ? entry.aliases.filter(alias => typeof alias?.text === 'string').slice(0, 8) : [],
    }));
  return { entries, stateVector: reply.stateVector, emittedAt: reply.emittedAt, fetchedAt: Date.now() };
}

const isRetryableReadReceiptError = (error) =>
  isTransientRemoteError(error) ||
  ['NOT_CONNECTED', 'DEVICE_OFFLINE', 'LINK_NOT_OPEN', 'TIMEOUT', 'LINK_CLOSED', 'PEER_DISCONNECTED'].includes(error?.code);

const isProjectOrderMissingCode = (code) =>
  ['CHANNEL_NOT_ALLOWED', 'DEVICE_LINK_CHANNEL_NOT_ALLOWED', 'NOT_FOUND', 'UNKNOWN_CHANNEL', 'REMOTE_DISABLED', 'DEVICE_LINK_REMOTE_DISABLED'].includes(code);

function toSyncedProjectOrder(snap) {
  if (!snap) return undefined;
  const manualHostKeys = Array.isArray(snap.manualProjectOrder) ? snap.manualProjectOrder : [];
  const manualPaths = [];
  const seen = new Set();
  for (const key of manualHostKeys) {
    if (!isHostLocalProjectKey(key)) continue;
    const norm = normalizeProjectOrderPath(key.slice('local:'.length));
    if (norm && !seen.has(norm)) {
      seen.add(norm);
      manualPaths.push(norm);
    }
  }
  return {
    available: snap.available !== false,
    authoritative: snap.authoritative === true,
    projectOrder: snap.projectOrder === 'custom' ? 'custom' : 'activity',
    manualPaths,
    manualHostKeys,
    ...(snap.ownerStamp ? { ownerStamp: snap.ownerStamp } : {}),
  };
}

export class HomeDevices {
  constructor(workspace) {
    this.app = workspace;
    this.peers = new Map();
    this.dictionaryReads = new Map();
    this.dictionarySaves = new Map();
    this.pool = new HomeDeviceSyncLimiter();
    this.scope = '';
    this.status = 'active';
    this.scheduleEventCoalesceMs = 15000;
    this.scheduleReconnectCooldownMs = 15000;
    this.scheduleSyncedAt = new Map();
    this.cachedSchedules = new Map();
    this.pendingReadReceipts = new Map();
    this.replayingReadHosts = new Set();
    this.manualUnreadHolds = new Map();
  }
  manualUnreadKey(owner, host, id) {
    return `${owner || ''}\0${host || ''}\0${id || ''}`;
  }
  normalizeManualUnreadToken(token) {
    return typeof token === 'string' && token.trim() ? token.trim() : undefined;
  }
  clearManualUnreadHold(owner, host, id) {
    if (!owner) {
      this.manualUnreadHolds.clear();
      return;
    }
    if (host && id) {
      this.manualUnreadHolds.delete(this.manualUnreadKey(owner, host, id));
      return;
    }
    const prefix = host ? `${owner}\0${host}\0` : `${owner}\0`;
    for (const key of this.manualUnreadHolds.keys()) {
      if (key.startsWith(prefix)) this.manualUnreadHolds.delete(key);
    }
  }
  reconcileManualUnreadHold(owner, host, id, signal) {
    const key = this.manualUnreadKey(owner, host, id);
    const hold = this.manualUnreadHolds.get(key);
    if (!hold || hold.state !== 'bound') return;
    const isManualUnread = !!signal && !signal.isTurnRunning && signal.activityPhase === 'completed' && signal.activityAttention === true;
    const tokenMatches = !hold.completionToken || !signal?.completionToken || signal.completionToken === hold.completionToken;
    if (!isManualUnread || !tokenMatches) {
      this.manualUnreadHolds.delete(key);
    }
  }
  isManualUnreadHeld(host, id) {
    const owner = this.app.session?.id || '';
    if (!owner || !host || !id) return false;
    const key = this.manualUnreadKey(owner, host, id);
    const hold = this.manualUnreadHolds.get(key);
    if (!hold) return false;
    if (hold.state === 'pending') return true;
    const sig = this.peers.get(host)?.signals?.get(id);
    const matches = !!sig && !sig.isTurnRunning && sig.activityPhase === 'completed' && sig.activityAttention === true &&
      (!hold.completionToken || !sig.completionToken || sig.completionToken === hold.completionToken);
    if (!matches) {
      this.manualUnreadHolds.delete(key);
      return false;
    }
    return true;
  }
  clearPendingReadReceipts(owner) {
    if (!owner) {
      this.pendingReadReceipts.clear();
      return;
    }
    const prefix = owner + '\0';
    for (const key of this.pendingReadReceipts.keys()) {
      if (key.startsWith(prefix)) this.pendingReadReceipts.delete(key);
    }
  }
  readReceiptKey(owner, host, id) {
    return `${owner || ''}\0${host || ''}\0${id || ''}`;
  }
  hasPendingReadReceipt(owner, host, id) {
    return this.pendingReadReceipts.has(this.readReceiptKey(owner, host, id));
  }
  queuePendingReadReceipt(owner, host, id, clearAttention, runIds) {
    if (!owner || !host || !id) return;
    const key = this.readReceiptKey(owner, host, id);
    const existing = this.pendingReadReceipts.get(key);
    const mergedRuns = new Set(existing?.runIds || []);
    for (const runId of runIds || []) if (runId) mergedRuns.add(runId);
    this.pendingReadReceipts.set(key, {
      owner,
      host,
      id,
      clearAttention: !!(existing?.clearAttention || clearAttention),
      runIds: mergedRuns,
      updatedAt: Date.now(),
    });
  }
  async flushPendingReadReceipts(host) {
    const owner = this.app.session?.id;
    const peer = this.peers.get(host);
    if (!owner || !host || !peer?.call || !this.app.available(host) || this.replayingReadHosts.has(host)) return;
    const prefix = `${owner}\0${host}\0`;
    const entries = [...this.pendingReadReceipts.entries()].filter(([key]) => key.startsWith(prefix));
    if (!entries.length) return;
    this.replayingReadHosts.add(host);
    try {
      for (const [key, item] of entries) {
        if (this.peers.get(host) !== peer || this.app.session?.id !== owner || !this.app.available(host)) break;
        const remainingRuns = new Set(item.runIds);
        for (const runId of item.runIds) {
          try {
            await peer.call('maker:schedule:mark-run-read', [runId]);
            remainingRuns.delete(runId);
          } catch (error) {
            if (!isRetryableReadReceiptError(error)) {
              remainingRuns.delete(runId);
            }
          }
        }
        let attentionRemaining = item.clearAttention;
        if (attentionRemaining) {
          try {
            await peer.call('notification:clear-session-attention', [item.id, 'explicit']);
            attentionRemaining = false;
          } catch (error) {
            if (!isRetryableReadReceiptError(error)) {
              attentionRemaining = false;
            }
          }
        }
        if (this.pendingReadReceipts.get(key) === item) {
          if (!attentionRemaining && remainingRuns.size === 0) {
            this.pendingReadReceipts.delete(key);
          } else {
            item.clearAttention = attentionRemaining;
            item.runIds = remainingRuns;
          }
        }
      }
    } finally {
      this.replayingReadHosts.delete(host);
    }
  }
  clearScheduleCache(owner, host) {
    if (!owner && !host) {
      this.scheduleSyncedAt.clear();
      this.cachedSchedules.clear();
      return;
    }
    const key = (owner || '') + '\0' + (host || '');
    this.scheduleSyncedAt.delete(key);
    this.cachedSchedules.delete(key);
  }
  get listStatus() {
    if (this.app.state.shareLabel) return 'active';
    return this.app.state.homeDisplay?.inbox ? 'all' : this.status;
  }
  includes(id) {
    return !this.scope || this.scope === id || this.app.state.device === id || !!this.app.state.shareLabel;
  }
  drop(id, close = false) {
    const peer = this.peers.get(id);
    if (!peer) return;
    this.peers.delete(id);
    clearTimeout(peer.timer);
    if (peer.cacheTimer) this.flushRowCache(peer);
    clearTimeout(peer.scheduleTimer);
    for (const list of [peer.bots, peer.groups]) clearTimeout(list?.timer);
    if (peer.bots || peer.groups) this.app.companions?.publish();
    if (peer.projectOrder) this.publishProjectOrders();
    invalidateComposerPlugins({ owner: peer.owner, host: id });
    if (close && peer.opened) peer.client.closeLink(id, 'user');
    this.refreshRemoteWorkersForLeadDevice(id);
  }
  clear(close) {
    for (const id of this.peers.keys()) this.drop(id, close);
    this.clearScheduleCache();
  }
  sync(refresh = false, details = refresh) {
    const app = this.app;
    const owner = app.session?.id;
    const request = this.syncRequest = (this.syncRequest || 0) + 1;
    const ids = app.state.devices.filter(d => app.available(d.id) && this.includes(d.id)).map(d => d.id);
    const removed = [...this.peers.keys()].filter(id => !ids.includes(id));
    for (const id of removed) this.drop(id, true);
    if (removed.length) app.show({});
    return Promise.allSettled(ids.map(id => this.load(id, refresh, details))).then(results => {
      if (app.home !== this || app.session?.id !== owner || this.syncRequest !== request) return;
      results.forEach((result, i) => {
        const id = ids[i];
        if (result.status === 'rejected' && this.peers.has(id) && isTransientRemoteError(result.reason) &&
            app.peerRecovery?.getSnapshot(id).phase === 'idle') app.requestPeerRecovery(id);
      });
      const unsyncedHosts = ids.filter((id, i) => results[i].status === 'rejected' && this.peers.has(id));
      const manualUnsyncedHosts = ids.filter((id, i) => {
        if (results[i].status !== 'rejected' || !this.peers.has(id)) return false;
        const reason = results[i].reason;
        const phase = app.peerRecovery?.getSnapshot(id).phase;
        if (phase && phase !== 'idle') return false;
        const text = (reason?.code ? '[' + reason.code + '] ' : '') + (reason?.message || String(reason || ''));
        return !isTransientRemoteError(reason) && !isOptimisticConnectionError(text);
      });
      if (unsyncedHosts.length || app.state.unsyncedHosts?.length || manualUnsyncedHosts.length || app.state.manualUnsyncedHosts?.length) {
        const affected = new Set([...unsyncedHosts, ...(app.state.unsyncedHosts || [])]);
        app.show({ unsyncedHosts, manualUnsyncedHosts });
        for (const id of affected) this.refreshRemoteWorkersForLeadDevice(id);
      }
    });
  }
  openPeer(peer, id, guard) {
    if (peer.opened) return Promise.resolve();
    if (peer.openFlight) return peer.openFlight;
    const app = this.app;
    peer.openFlight = (async () => {
      const accepted = await openControllerLink(peer.client, id);
      // A scope change can overtake the handshake. A replacement reader owns
      // its link, otherwise release the late handshake immediately.
      if (this.peers.get(id) !== peer && !this.peers.has(id)) peer.client.closeLink(id, 'user');
      guard();
      peer.capabilities = accepted?.capabilities || [];
      peer.opened = true;
      app.suppressedPeers?.delete(id);
    })().finally(() => { peer.openFlight = null; });
    return peer.openFlight;
  }
  ensureLink(id) {
    const app = this.app;
    let peer = this.peers.get(id);
    if (!peer) {
      peer = { id, owner: app.session.id, client: app.client, rows: new Map(), signals: new Map(), schedules: new Map(), fetched: new Set(), truncated: new Set() };
      this.peers.set(id, peer);
    }
    const guard = () => {
      if (this.peers.get(id) !== peer || app.client !== peer.client || app.session?.id !== peer.owner || !app.available(id)) {
        throw new Error('电脑连接已变更');
      }
    };
    return this.openPeer(peer, id, guard).catch(async error => {
      if (this.peers.get(id) === peer && ['ACCESS_REVOKED','REMOTE_DISABLED'].includes(error.code)) await app.forgetHost(id);
      throw error;
    });
  }
  load(id, refresh = false, details = false) {
    const app = this.app;
    const status = this.listStatus;
    let peer = this.peers.get(id);
    if (!peer) {
      peer = { id, owner: app.session.id, client: app.client, rows: new Map(), signals: new Map(), schedules: new Map(), fetched: new Set(), truncated: new Set() };
      this.peers.set(id, peer);
    }
    if (peer.flight) {
      if (peer.reading === status && !refresh) return peer.flight;
      peer.forceNext ||= refresh;
      peer.detailsNext ||= details;
      peer.nextRead ??= peer.flight.catch(() => {}).then(() => {
        const force = peer.forceNext, withDetails = peer.detailsNext;
        peer.nextRead = null;
        peer.forceNext = peer.detailsNext = false;
        if (this.peers.get(id) === peer) return this.load(id, force, withDetails);
      });
      return peer.nextRead;
    }
    if (peer.loaded && peer.filter === status && !refresh) return Promise.resolve();
    const guard = () => {
      if (this.peers.get(id) !== peer || app.client !== peer.client || app.session?.id !== peer.owner || !app.available(id)) {
        throw new Error('电脑连接已变更');
      }
    };
    const call = (channel, args) => app.requestHost(peer.client, id, channel, args, guard);
    const optional = async (channel, args) => {
      try { return await call(channel, args); }
      catch (error) {
        guard();
        if (!['CHANNEL_NOT_ALLOWED','NOT_FOUND'].includes(error.code)) throw error;
      }
    };
    peer.reading = status;
    peer.flight = this.pool.run(async () => {
      guard();
      peer.deltas = new Map();
      await this.openPeer(peer, id, guard);
      if (!peer.subscribed) {
        await optional('device-link:subscribe', [{ topics: ['sessions'], controllerName: 'Cindy HarmonyOS', capabilities: controllerCapabilitiesFor(id) }]);
        peer.subscribed = true;
      }
      const windows = new Map();
      const rows = await readHomeSessionList(status, async filter => {
        const list = await call('local-db:sessions:list', [LIST_LIMIT, filter, { includePinned: true, fresh: true }]);
        windows.set(filter, list.length >= LIST_LIMIT);
        return list;
      });
      const first = !peer.loaded;
      const drafts = await app.cache.draftTasks?.(peer.owner, id);
      guard();
      if (this.listStatus !== status) return;
      for (const [key, row] of peer.rows) if (windows.has(rowStatus(row))) peer.rows.delete(key);
      for (const [filter, truncated] of windows) {
        peer.fetched.add(filter);
        if (truncated) peer.truncated.add(filter);
        else peer.truncated.delete(filter);
      }
      for (const row of rows) if (row?.id) peer.rows.set(row.id, row);
      for (const [key, patch] of peer.deltas) this.patchRow(peer, key, patch);
      peer.deltas = null;
      peer.drafts = drafts || new Set();
      peer.filter = status;
      peer.loaded = true;
      await this.publish(peer);
      guard();
      this.flushPendingReadReceipts(id).catch(() => {});
      if (first || refresh) this.readActivity(peer, optional, guard);
      if (first || details) {
        this.readSchedules(peer, optional, guard, refresh);
        peer.refreshProjects = () => {
          if (peer.projectFlight) return peer.projectFlight;
          peer.projectFlight = this.pool.run(async () => {
            const snap = parseHostProjectAliasesSnapshot(await optional(PROJECT_ALIASES_GET_CHANNEL, []));
            guard();
            peer.projects = snap?.ownerStamp?.dataOwnerId === peer.owner ? snap : undefined;
            peer.projectImages?.clear();
            await this.publish(peer);
          }).catch(() => {}).finally(() => { peer.projectFlight = undefined; });
          return peer.projectFlight;
        };
        peer.refreshProjects();
        peer.refreshProjectOrder = () => {
          if (peer.projectOrderFlight) return peer.projectOrderFlight;
          peer.projectOrderFlight = this.pool.run(async () => {
            let raw;
            try {
              raw = await call(SIDEBAR_GET_PROJECT_ORDER_CHANNEL, []);
            } catch (error) {
              guard();
              if (!isProjectOrderMissingCode(error?.code)) throw error;
            }
            guard();
            if (raw === undefined) {
              peer.projectOrder = { available: false, authoritative: false, projectOrder: 'activity', manualPaths: [], manualHostKeys: [] };
            } else {
              const snap = parseSyncedProjectOrderSnapshot(raw);
              if (snap.ownerStamp && snap.ownerStamp.dataOwnerId !== peer.owner) return;
              peer.projectOrder = toSyncedProjectOrder(snap);
            }
            this.publishProjectOrders();
          }).catch(() => {}).finally(() => { peer.projectOrderFlight = undefined; });
          return peer.projectOrderFlight;
        };
        peer.refreshProjectOrder();
        peer.call = call;
        peer.bots ??= this.collectionReader(peer, guard, () => hostCompanions(call, id, app.locale),
          app.companions?.hosted.get(id)?.bots);
        peer.groups ??= this.collectionReader(peer, guard, () => hostGroups(call, peer, app.locale),
          app.companions?.hosted.get(id)?.groups);
        peer.recentCall = async sessionId => {
          const rows = await call('local-db:messages:list', [sessionId, { limit: 8 }]);
          const visible = rows.filter(row => row?.sessionId === sessionId && !row.rewindAt && !row.agentMeta?.autoResume &&
            !row.agentMeta?.botPrivateReply && !row.agentMeta?.parentUuid && !row.agentMeta?.botDirectMessage &&
            (row.role === 'user' || row.role === 'assistant'));
          const last = taskPage(visible, sessionId).reverse().find(hasMessageContent);
          return !!last?.voiceCall;
        };
        peer.groupAction = (groupId, actionId, input = {}) => call('maker:remote-resources:invoke', [{ client: { protocolVersion: REMOTE_RESOURCE_PROTOCOL_VERSION,
          primitives: BOT_GROUP_CLIENT_PRIMITIVES, locale: app.locale }, collectionId: 'bot-groups', actionId, resourceRef: botGroupResourceRef(groupId), input }]);
        peer.groupSend = (groupId, input) => hostGroupSend(call, groupId, input, app.locale);
        peer.groupHistory = groupId => hostGroupHistory(call, groupId, app.locale);
        peer.bots.refresh();
        peer.groups.refresh().then(() => {
          const room = app.companions?.open;
          if (first && this.peers.get(id) === peer && room?.group && room.host === id) app.companions.readRoom();
        });
      }
    }, id === app.state.device ? 'foreground' : 'background').catch(async error => {
      if (this.peers.get(id) === peer && ['ACCESS_REVOKED','REMOTE_DISABLED'].includes(error.code)) await app.forgetHost(id);
      throw error;
    }).finally(() => { peer.flight = null; peer.deltas = null; });
    return peer.flight;
  }
  readActivity(peer, optional, guard) {
    if (peer.activityFlight) return;
    peer.activityFlight = this.pool.run(async () => {
      guard();
      peer.activity = new Map();
      const snapshot = await optional('maker:list-active', [{ summary: true, snapshotVersion: 2 }]);
      guard();
      if (!snapshot) return;
      const active = Array.isArray(snapshot) ? snapshot : snapshot.sessions || [];
      const signals = new Map();
      for (const s of active) {
        if (!s?.sessionId) continue;
        const running = s.isTurnRunning !== false;
        const phase = ['running', 'needs-interaction', 'completed', 'error'].includes(s.activityPhase) ? s.activityPhase : undefined;
        const pendingReceipt = this.pendingReadReceipts.get(this.readReceiptKey(peer.owner, peer.id, s.sessionId));
        const attention = s.activityAttention === true && !(pendingReceipt?.clearAttention && !running && phase !== 'running' && phase !== 'needs-interaction');
        const previous = peer.signals.get(s.sessionId);
        const rawKind = typeof s.interactionKind === 'string' && s.interactionKind
          ? s.interactionKind
          : typeof s.activityInteractionKind === 'string' && s.activityInteractionKind ? s.activityInteractionKind : undefined;
        const interactionKind = phase === 'needs-interaction'
          ? rawKind ?? (previous?.activityPhase === 'needs-interaction' ? previous.interactionKind : undefined)
          : undefined;
        const turnInboxPolicy = phase === 'completed' && (s.turnInboxPolicy === 'silent' || s.turnInboxPolicy === 'notify')
          ? s.turnInboxPolicy
          : phase === 'completed' && previous?.activityPhase === 'completed' ? previous.turnInboxPolicy : undefined;
        const completionToken = this.normalizeManualUnreadToken(s.completionToken) || (phase === 'completed' ? previous?.completionToken : undefined);
        if (running || phase === 'running' || phase === 'needs-interaction' || (phase && (attention || turnInboxPolicy))) {
          signals.set(s.sessionId, { ...s, isTurnRunning: running, activityPhase: phase, activityAttention: attention,
            autoRunStartedAtMs: phase === 'running' ? parseAutoRunStartedAt(s.activityAutoRunStartedAtMs) : undefined,
            ...(interactionKind ? { interactionKind } : {}),
            ...(turnInboxPolicy ? { turnInboxPolicy } : {}),
            ...(completionToken ? { completionToken } : {}) });
        }
      }
      for (const [key, signal] of peer.activity) {
        if (signal) signals.set(key, signal);
        else signals.delete(key);
      }
      if (!signals.size && !peer.signals.size) return;
      peer.signals = signals;
      for (const sessionId of new Set([...peer.signals.keys(), ...peer.rows.keys()])) {
        this.reconcileManualUnreadHold(peer.owner, peer.id, sessionId, peer.signals.get(sessionId));
      }
      await this.publish(peer);
      if (peer.bots?.rows?.length) this.app.companions?.publish();
      if (peer.capabilities?.includes(CONTROLLER_CAPABILITY_ORCA_WORKER_ACTIVITY_V1)) {
        this.publishRemoteLeadsForPeer(peer);
      }
      if (this.app.state.task && this.app.isViewingTask?.(peer.id, this.app.state.task) && this.hasSessionUnread(peer.id, this.app.state.task) && !this.isManualUnreadHeld(peer.id, this.app.state.task)) {
        this.app.scheduleReadAck?.(peer.id, this.app.state.task);
      }
    }).catch(async error => {
      if (this.peers.get(peer.id) === peer && ['ACCESS_REVOKED','REMOTE_DISABLED'].includes(error.code)) await this.app.forgetHost(peer.id);
    }).finally(() => { peer.activity = peer.activityFlight = null; });
  }
  collectionReader(peer, guard, read, rows = []) {
    const list = { rows, error: false, dirty: false };
    list.refresh = () => {
      if (list.flight) return list.flight;
      list.flight = this.pool.run(async () => {
        guard();
        const rows = await read();
        guard();
        list.rows = rows;
        list.error = false;
      }).catch(async error => {
        if (this.peers.get(peer.id) !== peer) return;
        if (['ACCESS_REVOKED', 'REMOTE_DISABLED'].includes(error.code)) return this.app.forgetHost(peer.id);
        const absent = ['NOT_FOUND', 'CHANNEL_NOT_ALLOWED', 'PERMISSION_DENIED', 'FORBIDDEN'].includes(error.code);
        if (absent) list.rows = [];
        list.error = !absent;
      }).finally(() => {
        list.flight = null;
        if (this.peers.get(peer.id) !== peer) return;
        this.app.companions?.publish();
        if (list === peer.bots) this.app.companions?.refreshVisibleCalls(peer);
        if (list.dirty) { list.dirty = false; list.refresh(); }
      });
      return list.flight;
    };
    return list;
  }
  readSchedules(peer, optional, guard, force = false) {
    peer.refreshSchedules = (refreshForce = false) => this.readSchedules(peer, optional, guard, refreshForce);
    const cacheKey = (peer.owner || '') + '\0' + peer.id;
    if (!force) {
      const lastSynced = this.scheduleSyncedAt.get(cacheKey);
      if (lastSynced && Date.now() - lastSynced < this.scheduleReconnectCooldownMs && this.cachedSchedules.has(cacheKey)) {
        if (!peer.schedulesLoaded) {
          peer.schedules = new Map(this.cachedSchedules.get(cacheKey));
          peer.schedulesLoaded = true;
          if (peer.schedules.size) this.publish(peer).catch(() => {});
        }
        return;
      }
    }
    if (peer.scheduleFlight) {
      peer.scheduleDirty = true;
      peer.scheduleDirtyForce ||= force;
      return;
    }
    peer.scheduleFlight = this.pool.run(async () => {
      guard();
      const bindings = await optional('maker:schedule:list', [null, { summaryOnly: true }]);
      let snapshot;
      if (peer.scheduleCompactUnsupported) {
        snapshot = await optional('maker:schedule:list-sidebar-index-runs', []);
      } else {
        try {
          snapshot = await optional('maker:schedule:list-sidebar-index-runs', [{ compact: true }]);
        } catch (error) {
          if (error?.code !== 'INVALID_PARAMS') throw error;
          peer.scheduleCompactUnsupported = true;
          snapshot = await optional('maker:schedule:list-sidebar-index-runs', []);
        }
      }
      guard();
      if (!bindings && !snapshot) return;
      const next = scheduleIndex(bindings, snapshot);
      for (const [sessId, info] of next) {
        const pendingReceipt = this.pendingReadReceipts.get(this.readReceiptKey(peer.owner, peer.id, sessId));
        if (pendingReceipt?.runIds?.size && Array.isArray(info.unreadRunIds) && info.unreadRunIds.length) {
          const kept = info.unreadRunIds.filter(runId => !pendingReceipt.runIds.has(runId));
          if (kept.length !== info.unreadRunIds.length) {
            next.set(sessId, {
              ...info,
              unreadRunIds: kept,
              unreadCount: kept.length,
              hasUnreadFailedRun: kept.length > 0 ? info.hasUnreadFailedRun : false,
            });
          }
        }
      }
      this.scheduleSyncedAt.set(cacheKey, Date.now());
      this.cachedSchedules.set(cacheKey, new Map(next));
      peer.schedulesLoaded = true;
      if (next.size === peer.schedules.size && [...next].every(([id, info]) => sameScheduleInfo(peer.schedules.get(id), info))) return;
      peer.schedules = next;
      await this.publish(peer);
      if (this.app.state.task && this.app.isViewingTask?.(peer.id, this.app.state.task) && this.hasSessionUnread(peer.id, this.app.state.task)) {
        this.app.scheduleReadAck?.(peer.id, this.app.state.task);
      }
    }).catch(async error => {
      if (this.peers.get(peer.id) === peer && ['ACCESS_REVOKED','REMOTE_DISABLED'].includes(error.code)) await this.app.forgetHost(peer.id);
    }).finally(() => {
      peer.scheduleFlight = null;
      if (peer.scheduleDirty && this.peers.get(peer.id) === peer) {
        const nextForce = !!peer.scheduleDirtyForce;
        peer.scheduleDirty = false;
        peer.scheduleDirtyForce = false;
        peer.refreshSchedules(nextForce);
      }
    });
  }
  patchRow(peer, id, patch) {
    const row = peer.rows.get(id);
    if (row || patch.id === id) peer.rows.set(id, { ...row, ...patch });
  }
  refreshSoon(peer) {
    if (peer.timer) return;
    peer.timer = setTimeout(async () => {
      try {
        await peer.flight?.catch(() => {});
        peer.timer = null;
        if (this.peers.get(peer.id) === peer) await this.load(peer.id, true);
      } catch (error) { if (this.peers.get(peer.id) === peer) this.app.report(error); }
    }, 200);
  }
  refreshCollectionSoon(peer, list) {
    if (!list || list.timer) return;
    list.timer = setTimeout(() => {
      const changed = list.changedRoom;
      list.changedRoom = undefined;
      list.timer = null;
      if (this.peers.get(peer.id) !== peer) return;
      if (list.flight) list.dirty = true;
      else list.refresh();
      const roster = this.app.companions;
      if (changed && roster?.open === changed && !this.app.backgrounded) roster.readRoom(false, true);
    }, 250);
  }
  publishProjectOrders() {
    const orders = {};
    for (const peer of this.peers.values()) {
      if (peer.projectOrder) orders[peer.id] = peer.projectOrder;
    }
    this.app.show({ hostProjectOrders: orders });
  }
  async applyProjectOrder(host, projectOrder, manualProjects) {
    const peer = this.peers.get(host);
    if (!peer?.call || !peer.projectOrder || peer.projectOrder.available === false || !peer.projectOrder.ownerStamp) return false;
    const knownHostKeys = peer.projectOrder.manualHostKeys || [];
    const byFold = new Map();
    for (const key of knownHostKeys) {
      if (!isHostLocalProjectKey(key)) continue;
      const norm = normalizeProjectOrderPath(key.slice('local:'.length));
      if (norm && !byFold.has(norm)) byFold.set(norm, key);
    }
    const manualProjectOrder = [];
    const seen = new Set();
    for (const project of manualProjects || []) {
      const trimmed = typeof project === 'string' ? project.trim() : '';
      if (!trimmed) continue;
      const norm = normalizeProjectOrderPath(trimmed);
      const hostKey = (norm && byFold.get(norm)) || ('local:' + trimmed);
      const dedupeKey = norm || hostKey;
      if (seen.has(dedupeKey)) continue;
      seen.add(dedupeKey);
      manualProjectOrder.push(hostKey);
    }
    const mode = projectOrder === 'custom' ? 'custom' : 'activity';
    const request = {
      ...peer.projectOrder.ownerStamp,
      projectOrder: mode,
      manualProjectOrder,
    };
    let raw;
    try {
      raw = await peer.call(SIDEBAR_APPLY_PROJECT_ORDER_CHANNEL, [request]);
    } catch (error) {
      if (isProjectOrderMissingCode(error?.code)) {
        if (this.peers.get(host) === peer) {
          peer.projectOrder = { available: false, authoritative: false, projectOrder: 'activity', manualPaths: [], manualHostKeys: [] };
          this.publishProjectOrders();
        }
        return false;
      }
      throw error;
    }
    if (this.peers.get(host) !== peer) return true;
    const snap = parseSyncedProjectOrderSnapshot(raw);
    peer.projectOrder = toSyncedProjectOrder({ ...snap, available: true, authoritative: true });
    this.publishProjectOrders();
    return true;
  }
  push(host, channel, payload, envelope) {
    const peer = this.peers.get(host);
    if (!peer) return;
    if (channel === SIDEBAR_PROJECT_ORDER_CHANGED_CHANNEL) {
      const snap = parseSyncedProjectOrderSnapshot(envelope?.ownerStamp && !payload?.ownerStamp
        ? { ...(payload || {}), ownerStamp: envelope.ownerStamp } : payload);
      if (snap.ownerStamp && snap.ownerStamp.dataOwnerId !== peer.owner) return;
      peer.projectOrder = toSyncedProjectOrder(snap);
      this.publishProjectOrders();
      return;
    }
    const id = payload?.sessionId;
    if (channel === 'maker:remote-resources:changed') {
      if (payload?.collectionId === 'plugins') invalidateComposerPlugins({ owner: peer.owner, host });
      const list = payload?.collectionId === 'teammates' ? peer.bots : payload?.collectionId === 'bot-groups' ? peer.groups : null;
      if (list && list === peer.bots && peer.callReads) {
        if (payload.resourceRefs?.length) {
          for (const ref of payload.resourceRefs) peer.callReads.delete(JSON.stringify([peer.id, ref.id]));
        } else peer.callReads.clear();
      }
      const room = this.app.companions?.open;
      if (list && list === peer.groups && room?.group && room.host === host &&
          (!payload.resourceRefs?.length || payload.resourceRefs.some(ref => ref?.id === room.id))) list.changedRoom = room;
      this.refreshCollectionSoon(peer, list);
    } else if (channel === 'local-db:sessions:activity' && id && ['running','needs-interaction','completed','error','idle'].includes(payload.phase)) {
      const phase = payload.phase;
      const interactionKind = phase === 'needs-interaction' && typeof payload.interactionKind === 'string' && payload.interactionKind
        ? payload.interactionKind : undefined;
      const turnInboxPolicy = phase === 'completed' && (payload.turnInboxPolicy === 'silent' || payload.turnInboxPolicy === 'notify')
        ? payload.turnInboxPolicy : undefined;
      const keep = phase === 'running' || phase === 'needs-interaction' || (phase !== 'idle' && (payload.attention === true || turnInboxPolicy !== undefined));
      const completionToken = this.normalizeManualUnreadToken(payload.completionToken);
      const signal = keep ? {
        activityPhase: phase,
        activityAttention: payload.attention === true,
        isTurnRunning: ['running', 'needs-interaction'].includes(phase),
        ...(phase === 'running' ? { autoRunStartedAtMs: parseAutoRunStartedAt(payload.autoRunStartedAtMs) } : {}),
        ...(interactionKind ? { interactionKind } : {}),
        ...(turnInboxPolicy ? { turnInboxPolicy } : {}),
        ...(completionToken ? { completionToken } : {}),
      } : null;
      const previous = peer.signals.get(id);
      if (signal) peer.signals.set(id, signal);
      else peer.signals.delete(id);
      peer.activity?.set(id, signal);
      this.reconcileManualUnreadHold(peer.owner, peer.id, id, signal);
      const isBotSession = !!peer.bots?.rows?.some(bot => bot.sessionId === id);
      if (peer.loaded && peer.rows.has(id)) this.publishRow(peer, id);
      else if (!isBotSession && signal?.isTurnRunning && !previous?.isTurnRunning && this.listStatus !== 'archived') this.refreshSoon(peer);
      if (signal?.activityAttention === true && !signal.isTurnRunning && this.app.isViewingTask?.(peer.id, id) && !this.isManualUnreadHeld(peer.id, id)) {
        this.app.scheduleReadAck?.(peer.id, id);
      }
      if (isBotSession) {
        this.app.companions?.publish();
        if (phase === 'completed' || phase === 'error' || phase === 'idle') {
          this.refreshCollectionSoon(peer, peer.bots);
        }
      }
    } else if (id && channel === 'usage:session-tokens-changed' && Number.isFinite(payload.totalTokens) && payload.totalTokens >= 0) {
      this.metadata(host, id, { totalTokenUsage: payload.totalTokens });
    } else if (id && channel === 'usage:session-spend-changed') {
      const money = normalizeRemoteMoney(payload.totalMoney);
      const usd = Number.isFinite(payload.totalCostUsd) && payload.totalCostUsd >= 0;
      if (money || usd) this.metadata(host, id, {
        ...(money ? { totalMoney: money } : {}),
        ...(money?.currency === 'USD' || usd ? { totalCostUsd: money?.currency === 'USD' ? money.amount : payload.totalCostUsd } : {}),
        ...(typeof payload.totalCostUsdIsApproximate === 'boolean' ? { totalCostUsdIsApproximate: payload.totalCostUsdIsApproximate } : {}),
      });
    } else if (channel === 'local-db:sessions:patched' && id && payload.patch) {
      const row = peer.rows.get(id);
      const patch = payload.patch;
      this.metadata(host, id, patch);
      if (row) this.cacheSoon(peer);
      if (peer.bots?.rows?.some(bot => bot.sessionId === id) && (patch.updatedAt || patch.lastMessageAt || patch.lastMessagePreview || patch.title)) {
        this.refreshCollectionSoon(peer, peer.bots);
      }
      const mayEnter = !row && !patch.hiddenAt && patch.status !== 'deleted' && isHomeTaskListSession(patch) &&
        !isDetailOnlyRow(patch) && (CINDY_MAKE_ENABLED || !isCindyMakeSource(patch.source)) &&
        (!patch.status || this.listStatus === 'all' || this.listStatus === patch.status) &&
        (patch.status || patch.updatedAt || patch.pinnedAt);
      if (mayEnter ||
          (row && peer.truncated.has(rowStatus(row)) && (patch.hiddenAt || patch.status && patch.status !== row.status || 'pinnedAt' in patch))) {
        this.refreshSoon(peer);
      }
    } else if (channel === 'maker:schedule:event' && ['changed', 'session-bound', 'resync'].includes(payload?.type) && !payload.skippedRunId) {
      if (!peer.scheduleTimer) peer.scheduleTimer = setTimeout(() => {
        peer.scheduleTimer = null;
        if (this.peers.get(host) === peer) peer.refreshSchedules?.(true);
      }, this.scheduleEventCoalesceMs);
    } else if (channel === 'local-db:sessions:created') {
      this.refreshSoon(peer);
    }
  }
  metadata(host, id, patch) {
    const peer = this.peers.get(host);
    if (!peer) return;
    peer.deltas?.set(id, { ...peer.deltas.get(id), ...patch });
    this.patchRow(peer, id, patch);
    if (peer.loaded && peer.rows.has(id)) this.publishRow(peer, id);
  }
  readVoiceDictionary(owner, id) {
    const app = this.app;
    if (!app.available(id)) return;
    const peer = this.peers.get(id);
    const source = peer?.call ? peer : app.client;
    const answer = flight => peer?.call ? flight : waitAtMost(flight, VOICE_DICTIONARY_WAIT_MS);
    const running = this.dictionaryReads.get(id);
    if (running?.owner === owner && running.source === source) return answer(running.flight);
    const read = { owner, source };
    this.dictionaryReads.set(id, read);
    const load = async () => {
      if (app.session?.id !== owner) return;
      const args = [DEVICE_LINK_VOICE_DICTIONARY_GET_CHANNEL, []];
      await this.saveVoiceDictionary(owner, id, await (peer?.call ? peer.call(...args) : app.settings.invokePeer(id, ...args)));
    };
    read.flight = (peer?.call ? this.pool.run(load) : load()).catch(() => {})
      .finally(() => { if (this.dictionaryReads.get(id) === read) this.dictionaryReads.delete(id); });
    return answer(read.flight);
  }
  async saveVoiceDictionary(owner, id, reply) {
    const app = this.app;
    const key = [owner, id, '', 'voice-dictionary'];
    const fresh = normalizeVoiceDictionarySnapshot(reply);
    const queue = JSON.stringify(key);
    const save = (this.dictionarySaves.get(queue) ?? Promise.resolve()).catch(() => {}).then(async () => {
      const cached = await app.cache.read(key).catch(() => undefined);
      if (!fresh || app.session?.id !== owner || !app.state.devices.some(device => device.id === id)) return;
      if (!cached || isFresherSameHostMobileVoiceDictionarySnapshot(fresh, cached)) await app.cache.write(key, fresh);
    });
    this.dictionarySaves.set(queue, save);
    try { await save; }
    finally { if (this.dictionarySaves.get(queue) === save) this.dictionarySaves.delete(queue); }
  }
  async voiceDictionary(updated) {
    const app = this.app;
    const owner = app.session?.id;
    if (!owner) return { rows: [], available: false };
    if (updated) await this.saveVoiceDictionary(owner, updated.id, updated.snapshot).catch(() => {});
    else await Promise.all(app.state.devices.map(device => this.readVoiceDictionary(owner, device.id)));
    const snapshots = await Promise.all(app.state.devices.map(device =>
      app.cache.read([owner, device.id, '', 'voice-dictionary']).catch(() => undefined)));
    if (app.session?.id !== owner) return { rows: [], available: false };
    const current = snapshots.filter(Boolean);
    return { rows: buildMobileVoiceDictionaryEntryViews(current), available: current.length > 0 };
  }
  projectEditor(host, id) {
    const peer = this.peers.get(host);
    const row = peer?.rows.get(id);
    const path = row && homeTask(row).project;
    if (!path || !peer.projects?.settingsSupported || !peer.call) throw new Error('项目设置不可用');
    return new ProjectSettings(path, row.remoteHostId, peer.owner, peer.call, () => peer.refreshProjects());
  }
  activeWorkerIndex() {
    const sessions = [];
    for (const peer of this.peers.values()) {
      for (const row of peer.rows.values()) {
        if (row.status === 'active' && (row.orcaRole === 'worker' || row.orcaRemoteLead)) {
          sessions.push({ ...row, deviceLinkDeviceId: peer.id });
        }
      }
    }
    return sessions.length ? indexActiveOrcaWorkersByLead(sessions) : new Map();
  }
  publishRemoteLeadsForPeer(peer) {
    const notified = new Set();
    for (const row of peer.rows.values()) {
      const remoteLead = row?.orcaRemoteLead;
      if (!remoteLead || remoteLead.releasedAt != null || !remoteLead.leadDeviceId || !remoteLead.leadSessionId || remoteLead.leadDeviceId === peer.id) continue;
      const key = remoteLead.leadDeviceId + '\0' + remoteLead.leadSessionId;
      if (notified.has(key)) continue;
      notified.add(key);
      const leadPeer = this.peers.get(remoteLead.leadDeviceId);
      if (leadPeer?.loaded && leadPeer.rows.has(remoteLead.leadSessionId)) {
        this.publishRow(leadPeer, remoteLead.leadSessionId);
      }
    }
  }
  item(peer, row, workerIndex) {
    const schedule = peer.schedules.get(row.id);
    let following = schedule?.following === true;
    let workerRunning = false;
    if (row.orcaRole === 'lead' && row.status === 'active') {
      const index = workerIndex ?? this.activeWorkerIndex();
      for (const worker of getActiveOrcaWorkersForLead(index, { id: row.id, deviceLinkDeviceId: peer.id })) {
        const workerPeer = worker.deviceId ? this.peers.get(worker.deviceId) : peer;
        if (!following && workerPeer?.schedules.get(worker.sessionId)?.following === true) following = true;
        if (!workerRunning && workerPeer?.capabilities?.includes(CONTROLLER_CAPABILITY_ORCA_WORKER_ACTIVITY_V1)) {
          const workerSignal = workerPeer.signals.get(worker.sessionId);
          if (workerSignal?.isTurnRunning === true || workerSignal?.activityPhase === 'running') workerRunning = true;
        }
        if (following && workerRunning) break;
      }
    }
    const item = homeTask(row, peer.signals.get(row.id), schedule, workerRunning);
    const snap = peer.projects;
    if (item.project && snap) {
      const key = row.remoteHostId ? 'remote:' + encodeURIComponent(row.remoteHostId) + ':' + item.project : 'local:' + item.project;
      const comparison = projectAliasComparisonKey(key, snap.platform);
      item.projectName = snap.aliases.find(a => projectAliasComparisonKey(a.projectKey, snap.platform) === comparison)?.alias;
      const icon = resolveProjectIcon(snap, key);
      item.projectIcon = PROJECT_EMOJIS.includes(icon) ? icon : parseProjectLetters(icon)?.text;
      if (isProjectImage(icon) || (!icon && snap.settingsVersion >= 4)) {
        peer.projectImages ??= new Map();
        peer.projectImageFlights ??= new Set();
        const cachedImage = peer.projectImages.get(key);
        if (cachedImage) {
          item.projectImage = cachedImage;
        } else if (cachedImage === undefined && peer.call && !peer.projectImageFlights.has(key)) {
          peer.projectImageFlights.add(key);
          const custom = isProjectImage(icon);
          const owner = peer.owner;
          const call = peer.call;
          this.pool.run(async () => {
            const channel = custom ? PROJECT_ICON_IMAGE_CHANNEL : PROJECT_AUTO_ICON_CHANNEL;
            let raw;
            try {
              raw = await call(channel, [{ projectKey: key, format: 'webp', maxSize: 96 }]);
            } catch (error) {
              if (error?.code !== 'INVALID_PARAMS') throw error;
              raw = await call(channel, [{ projectKey: key }]);
            }
            if (peer.owner !== owner) return;
            const img = custom
              ? (isProjectImageDraft(raw) ? raw : '')
              : (() => { const parsed = parseAutomaticProjectIcon(raw); return parsed?.image && !parsed.candidate ? parsed.image : ''; })();
            peer.projectImages.set(key, img);
            if (img) await this.publish(peer);
          }, 'background').catch(() => {
            if (peer.owner === owner) peer.projectImages?.set(key, '');
          }).finally(() => {
            peer.projectImageFlights?.delete(key);
          });
        }
      }
      item.projectSettings = !!snap.settingsSupported;
      if (row.workspaceKind !== 'dialogue' && resolveProjectNotificationsMuted(snap, key)) item.projectMuted = true;
    }
    item.localDraft = peer.drafts?.has(row.id) || false;
    item.scheduled = item.scheduled || !!schedule;
    item.followingSchedule = following;
    item.scheduleStopped = schedule?.allStopped === true;
    item.prLabel = peer.prs?.get(row.id)?.label || '';
    return item;
  }
  visiblePr(host,id,on) {
    const peer = this.peers.get(host);
    if (!peer?.call) return;
    peer.visiblePrs ??= new Set();
    if (!on) { peer.visiblePrs.delete(id); return; }
    peer.visiblePrs.add(id);
    const revision = peer.rows.get(id)?.updatedAt;
    if (!revision) return;
    const cache = peer.prs ??= new Map(), old = cache.get(id);
    if (old?.flight || (old?.revision === revision && Date.now() - old.checked < 60000)) return;
    const entry = {revision, label:old?.label || '', checked:Date.now()};
    cache.set(id,entry);
    const current = () => this.peers.get(host) === peer && peer.visiblePrs.has(id) && peer.rows.has(id) &&
      this.app.state.homeDisplay?.fields.includes('pr');
    entry.flight = this.pool.run(async () => {
      if (!current()) return;
      const guardedCall = (ch, args) => this.app.guardPrRead
        ? this.app.guardPrRead(host, ch, () => peer.call(ch, args))
        : peer.call(ch, args);
      const refs = await guardedCall('git-context:pr-refs:list',[id]);
      if (!current()) return;
      const ref = Array.isArray(refs) && refs.filter(r => !r.removedAt && r.owner && r.repo && Number.isSafeInteger(r.prNumber) && r.prNumber>0)
        .sort((a,b) => (b.lastSeenAt || 0)-(a.lastSeenAt || 0))[0];
      let label = ref ? prNumberLabel(ref) : '';
      if (ref) {
        try {
          const result = await remotePrStatuses([prStatusQuery(ref)],id,(ch,args) => {
            if (!current()) throw new Error('inactive');
            return guardedCall(ch,args);
          });
          const status = result?.find(r=>r.ok)?.status;
          if (status) label += ' · '+status;
        } catch { if (old?.label?.startsWith(label+' · ')) label=old.label; }
      }
      if (current() && label!==entry.label) { entry.label=label; this.publishRow(peer,id); }
    }).catch(()=>{}).finally(()=>{ entry.flight=undefined; if (!current()) entry.checked=0; });
  }
  remoteWorkerVisibility(peer, row) {
    if (!row || isExcludedHomeRow(row) || row.status !== 'active') return 'hidden';
    if (row.orcaRole === 'worker' || !row.orcaRemoteLead || row.orcaRemoteLead.releasedAt != null) return 'hidden';
    const signal = peer.signals?.get(row.id);
    if (signal?.activityPhase === 'error') return signal.activityAttention === true ? 'always' : 'hidden';
    if (signal?.activityPhase === 'needs-interaction') {
      if (signal.interactionKind === 'permission' || signal.interactionKind === 'plan_review' || signal.interactionKind === 'input_handoff') {
        return 'always';
      }
      if (signal.interactionKind === 'ask_user_question' || !signal.interactionKind) return 'when-lead-unreachable';
      return 'hidden';
    }
    return (!signal || signal.activityPhase === 'idle') && row.orcaHasPendingQuestion === true
      ? 'when-lead-unreachable' : 'hidden';
  }
  isRemoteLeadReachable(remoteLead) {
    const leadDeviceId = remoteLead?.leadDeviceId;
    const leadSessionId = remoteLead?.leadSessionId;
    if (!leadDeviceId || !leadSessionId) return false;
    if (this.scope && this.scope !== leadDeviceId) return false;
    if (!this.app.available(leadDeviceId)) return false;
    const leadPeer = this.peers.get(leadDeviceId);
    if (!leadPeer) return false;
    if (!leadPeer.loaded) return !this.app.state.unsyncedHosts?.includes(leadDeviceId);
    const leadRow = leadPeer.rows?.get(leadSessionId);
    if (!leadRow || isExcludedHomeRow(leadRow) || leadRow.status !== 'active' || leadRow.orcaRole !== 'lead') return false;
    const display = this.app.state.homeDisplay;
    return !display || matchesHomeDisplay({ ...this.item(leadPeer, leadRow), host: leadDeviceId }, display, Date.now());
  }
  isHiddenRow(peer, row) {
    if (!row || isExcludedHomeRow(row)) return true;
    if (isHomeTaskListSession(row)) return false;
    const visibility = this.remoteWorkerVisibility(peer, row);
    if (visibility === 'always') return false;
    return !(visibility === 'when-lead-unreachable' && !this.isRemoteLeadReachable(row.orcaRemoteLead));
  }
  canOpenRow(host, id) {
    if (!host || !id) return false;
    const peer = this.peers.get(host);
    if (!peer || peer.owner !== this.app.session?.id) return false;
    const row = peer.rows.get(id);
    return !!row && !isExcludedHomeRow(row);
  }
  refreshRemoteWorkersForLeadDevice(leadDeviceId, leadSessionId) {
    for (const peer of this.peers.values()) {
      if (!peer.loaded || !peer.rows) continue;
      for (const row of peer.rows.values()) {
        const remoteLead = row.orcaRemoteLead;
        if (!remoteLead || remoteLead.releasedAt != null) continue;
        if (leadDeviceId && remoteLead.leadDeviceId !== leadDeviceId) continue;
        if (leadSessionId && remoteLead.leadSessionId !== leadSessionId) continue;
        this.publishRow(peer, row.id, false);
      }
    }
  }
  cacheableRows(peer, tasks) {
    return tasks.filter(row => !peer.rows.has(row.id) || isHomeTaskListSession(peer.rows.get(row.id)));
  }
  publishRow(peer, id, notifyLead = true) {
    const raw = peer.rows.get(id);
    const previous = (this.app.state.homeIndex || []).filter(row => row.host === peer.id);
    const index = previous.findIndex(row => row.id === id);
    if (this.isHiddenRow(peer, raw)) {
      if (index >= 0) {
        previous.splice(index, 1);
        this.app.putHomeRows(peer.id, previous);
      }
      if (notifyLead && raw?.orcaLeadSessionId && raw.orcaLeadSessionId !== id && peer.rows.has(raw.orcaLeadSessionId)) {
        this.publishRow(peer, raw.orcaLeadSessionId);
      }
      if (raw?.orcaRole === 'lead' || index >= 0) this.refreshRemoteWorkersForLeadDevice(peer.id, id);
      if (notifyLead && raw?.orcaRemoteLead && raw.orcaRemoteLead.releasedAt == null && raw.orcaRemoteLead.leadDeviceId && raw.orcaRemoteLead.leadSessionId) {
        const leadPeer = this.peers.get(raw.orcaRemoteLead.leadDeviceId);
        if (leadPeer?.loaded && leadPeer.rows.has(raw.orcaRemoteLead.leadSessionId)) {
          this.publishRow(leadPeer, raw.orcaRemoteLead.leadSessionId);
        }
      }
      return;
    }
    const mapped = this.item(peer, raw);
    if (index >= 0) previous[index] = mapped;
    else previous.push(mapped);
    this.app.putHomeRows(peer.id, previous);
    if (raw?.orcaRole === 'lead') this.refreshRemoteWorkersForLeadDevice(peer.id, id);
  }
  historicalWorkerRows(status, query, scope) {
    if (status !== 'all' || !query.trim()) return [];
    const rows = [];
    for (const { id } of this.app.state.devices) {
      if (scope && scope !== id) continue;
      const peer = this.peers.get(id);
      if (!peer) continue;
      for (const row of peer.rows.values()) {
        if (isExcludedHomeRow(row) || isHomeTaskListSession(row)) continue;
        if (row.status === 'archived' || (row.orcaRole !== 'worker' && row.orcaRemoteLead?.releasedAt != null)) {
          rows.push({ ...this.item(peer, row), host: id });
        }
      }
    }
    return rows;
  }
  mergeCached(peer, rows) {
    const other = rows.filter(row => !peer.fetched.has(rowStatus(row)) && !peer.rows.has(row.id));
    const workerIndex = this.activeWorkerIndex();
    const current = [...peer.rows.values()].filter(row => !this.isHiddenRow(peer, row)).map(row => this.item(peer, row, workerIndex));
    return other.concat(current);
  }
  cacheSoon(peer) {
    if (!peer.cacheTimer) peer.cacheTimer = setTimeout(() => this.flushRowCache(peer), 400);
  }
  flushRowCache(peer) {
    clearTimeout(peer.cacheTimer);
    peer.cacheTimer = null;
    const tasks = this.cacheableRows(peer, this.app.state.homeIndex.filter(row => row.host === peer.id));
    this.app.cache.write([peer.owner, peer.id, '', 'tasks-v2'], tasks).catch(error => {
      if (this.peers.get(peer.id) === peer) this.app.report(error);
    });
  }
  hasSessionUnread(host, id) {
    const peer = this.peers.get(host);
    if (!peer || !id) return false;
    const sig = peer.signals.get(id);
    if (sig && !sig.isTurnRunning && sig.activityPhase !== 'running' && sig.activityPhase !== 'needs-interaction' && sig.activityAttention === true) {
      return true;
    }
    const sched = peer.schedules.get(id);
    return !!(sched && (sched.unreadCount > 0 || sched.hasUnreadFailedRun));
  }
  clearSessionReadState(host, id, expectedSignal = undefined, markedRunIds = null) {
    const peer = this.peers.get(host);
    if (!peer || !id) return false;
    let changed = false;
    const current = peer.signals.get(id);
    if (current && !current.isTurnRunning && current.activityPhase !== 'running' && current.activityPhase !== 'needs-interaction') {
      if (expectedSignal === undefined || current === expectedSignal) {
        if (current.turnInboxPolicy) {
          if (current.activityAttention) {
            const cleared = { ...current, activityAttention: false };
            peer.signals.set(id, cleared);
            peer.activity?.set(id, cleared);
            changed = true;
          }
        } else {
          peer.signals.delete(id);
          peer.activity?.delete(id);
          changed = true;
        }
      }
    }
    const sched = peer.schedules.get(id);
    if (sched && (sched.unreadCount > 0 || sched.hasUnreadFailedRun)) {
      let nextRunIds = Array.isArray(sched.unreadRunIds) ? sched.unreadRunIds.slice() : [];
      let nextUnread = sched.unreadCount || 0;
      let nextFailed = sched.hasUnreadFailedRun === true;
      if (markedRunIds === null) {
        nextRunIds = [];
        nextUnread = 0;
        nextFailed = false;
      } else if (Array.isArray(markedRunIds) && markedRunIds.length > 0) {
        const clearedSet = new Set(markedRunIds);
        nextRunIds = nextRunIds.filter(runId => !clearedSet.has(runId));
        nextUnread = nextRunIds.length;
        if (nextUnread === 0) nextFailed = false;
      }
      if (nextUnread !== sched.unreadCount || nextFailed !== sched.hasUnreadFailedRun || nextRunIds.length !== (sched.unreadRunIds?.length || 0)) {
        const nextSched = { ...sched, unreadCount: nextUnread, hasUnreadFailedRun: nextFailed, unreadRunIds: nextRunIds };
        peer.schedules.set(id, nextSched);
        const cacheKey = (peer.owner || '') + '\0' + peer.id;
        if (this.cachedSchedules.has(cacheKey)) {
          this.cachedSchedules.get(cacheKey).set(id, nextSched);
        }
        changed = true;
      }
    }
    if (changed) {
      if (peer.loaded && peer.rows.has(id)) {
        this.publishRow(peer, id);
        this.cacheSoon(peer);
      }
      if (peer.bots?.rows?.some(bot => bot.sessionId === id)) {
        this.app.companions?.publish();
      }
    }
    return changed;
  }
  async markSessionRead(host, id, options = {}) {
    if (!host || !id) return false;
    const owner = this.app.session?.id || '';
    const peer = this.peers.get(host);
    const force = options.force === true;
    this.clearManualUnreadHold(owner, host, id);
    if (!force && !this.hasSessionUnread(host, id)) return false;
    const signalAtStart = peer?.signals?.get(id);
    const scheduleAtStart = peer?.schedules?.get(id);
    const call = options.invoke || peer?.call;
    const unreadRunIds = Array.isArray(scheduleAtStart?.unreadRunIds) ? scheduleAtStart.unreadRunIds.slice() : [];
    // PR #16217: apply optimistic local read immediately so the green dot clears with zero wait,
    // and queue a reconnect replay receipt if offline or if the host RPC hits a transient error.
    this.clearSessionReadState(host, id, signalAtStart, null);
    if (!call || !this.app.available(host)) {
      this.queuePendingReadReceipt(owner, host, id, true, unreadRunIds);
      return true;
    }
    const failedRunIds = [];
    if (unreadRunIds.length > 0) {
      const settled = await Promise.allSettled(unreadRunIds.map(runId => call('maker:schedule:mark-run-read', [runId])));
      settled.forEach((res, idx) => {
        if (res.status === 'rejected' && isRetryableReadReceiptError(res.reason)) {
          failedRunIds.push(unreadRunIds[idx]);
        }
      });
    }
    let attentionFailed = false;
    try {
      await call('notification:clear-session-attention', [id, 'explicit']);
    } catch (error) {
      if (isRetryableReadReceiptError(error)) {
        attentionFailed = true;
      } else if (options.throwOnError && !['CHANNEL_NOT_ALLOWED', 'NOT_FOUND', 'UNKNOWN_CHANNEL', 'PERMISSION_DENIED'].includes(error?.code)) {
        throw error;
      }
    }
    if (attentionFailed || failedRunIds.length > 0) {
      this.queuePendingReadReceipt(owner, host, id, attentionFailed, failedRunIds);
    } else {
      const key = this.readReceiptKey(owner, host, id);
      this.pendingReadReceipts.delete(key);
    }
    return true;
  }
  async markSessionUnread(host, id, options = {}) {
    if (!host || !id) return false;
    const owner = this.app.session?.id || '';
    if (!owner) return false;
    const peer = this.peers.get(host);
    const call = options.invoke || peer?.call;
    if (!call || !this.app.available(host)) {
      throw new Error('电脑已离线，无法标为未读');
    }
    const holdKey = this.manualUnreadKey(owner, host, id);
    const hold = { state: 'pending', completionToken: undefined };
    this.manualUnreadHolds.set(holdKey, hold);
    try {
      const result = await call('notification:mark-session-unread', [id]);
      if (this.app.session?.id !== owner) {
        if (this.manualUnreadHolds.get(holdKey) === hold) this.manualUnreadHolds.delete(holdKey);
        return false;
      }
      if (!result?.marked) {
        if (this.manualUnreadHolds.get(holdKey) === hold) this.manualUnreadHolds.delete(holdKey);
        return false;
      }
      const completionToken = this.normalizeManualUnreadToken(result.completionToken);
      const currentPeer = this.peers.get(host);
      this.pendingReadReceipts.delete(this.readReceiptKey(owner, host, id));
      if (currentPeer) {
        const previous = currentPeer.signals.get(id);
        const nextSignal = {
          ...(previous && !previous.isTurnRunning ? previous : {}),
          activityPhase: 'completed',
          activityAttention: true,
          isTurnRunning: false,
          ...(completionToken ? { completionToken } : {}),
        };
        currentPeer.signals.set(id, nextSignal);
        currentPeer.activity?.set(id, nextSignal);
        if (this.manualUnreadHolds.get(holdKey) === hold) {
          hold.state = 'bound';
          hold.completionToken = completionToken;
        }
        if (currentPeer.loaded && currentPeer.rows.has(id)) {
          this.publishRow(currentPeer, id);
          this.cacheSoon(currentPeer);
        }
        if (currentPeer.bots?.rows?.some(bot => bot.sessionId === id)) {
          this.app.companions?.publish();
        }
      } else if (this.manualUnreadHolds.get(holdKey) === hold) {
        hold.state = 'bound';
        hold.completionToken = completionToken;
      }
      return true;
    } catch (error) {
      if (this.manualUnreadHolds.get(holdKey) === hold) this.manualUnreadHolds.delete(holdKey);
      const code = String(error?.code || '');
      const message = error instanceof Error ? error.message : String(error || '');
      if (
        isProjectOrderMissingCode(code) ||
        /CHANNEL_NOT_ALLOWED|CHANNEL_UNSUPPORTED|UNSUPPORTED_CHANNEL|UNKNOWN_CHANNEL|NOT_FOUND|No handler registered/i.test(`${code} ${message}`)
      ) {
        const unsupported = new Error('当前电脑版 Cindy 暂不支持标为未读，请升级电脑客户端');
        unsupported.code = 'MARK_UNREAD_UNSUPPORTED';
        throw unsupported;
      }
      throw error;
    }
  }
  publish(peer) {
    const cached = (this.app.state.homeIndex || []).filter(row => row.host === peer.id);
    const tasks = this.mergeCached(peer, cached);
    this.app.putHomeRows(peer.id, tasks);
    this.refreshRemoteWorkersForLeadDevice(peer.id);
    return this.app.cache.write([peer.owner, peer.id, '', 'tasks-v2'], this.cacheableRows(peer, tasks));
  }
}
