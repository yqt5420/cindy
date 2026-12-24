import util from '@ohos.util';
import { openControllerLink } from './controllerLink';
import { managementText } from './homeManagement';
import {
  COMPANION_IMPORT_BOTS_PRIMITIVE,
  COMPANION_IMPORT_CHUNK_PRIMITIVE,
  COMPANION_IMPORT_GROK_BOT_PRIMITIVE,
  REMOTE_RESOURCE_PROTOCOL_VERSION,
  REMOTE_RESOURCE_INVOKE_CHANNEL,
  compactCompanionImportSelection,
  companionImportIssueKey,
  companionImportReasonKey,
  remoteCompanionImportApi,
  resolveRemoteText,
  toggleCompanionImportEntries,
} from './protocol.generated';
import { feedbackError } from './interfaceFeedback';

const TEAMMATES_COLLECTION = 'teammates';
const IMPORT_COLLECTION = 'companion-import';
const VOICE_CALL_CHANNEL = 'device-link:voice:call';
const COMPANION_CLOUD_CAPS_CHANNEL = 'maker:companion-cloud:caps';
const COMPANION_CLOUD_TARGETS_CHANNEL = 'maker:companion-cloud:targets';
const COMPANION_CLOUD_HAND_OVER_CHANNEL = 'maker:companion-cloud:hand-over';
const COMPANION_CLOUD_HAND_OVER_TIMEOUT_MS = 7 * 60_000;
const COMPANION_CLOUD_REMOTE_HAND_OVER_VERSION = 2;
const PROFILE_PRIMITIVES = ['status', 'session-link', 'markdown', 'form', 'action', 'list', 'search'];
const IMPORT_PRIMITIVES = [
  'companion-import',
  COMPANION_IMPORT_CHUNK_PRIMITIVE,
  COMPANION_IMPORT_BOTS_PRIMITIVE,
  COMPANION_IMPORT_GROK_BOT_PRIMITIVE,
];

const textOf = (value, locale) => {
  if (typeof value === 'string') return value;
  if (value && typeof value === 'object' && typeof value.fallback === 'string') {
    return resolveRemoteText(value, locale);
  }
  return '';
};

const safeString = (value) => (typeof value === 'string' ? value : '');

function normalizeField(field, values, locale) {
  if (!field || typeof field !== 'object' || !safeString(field.id)) return null;
  const kind = ['text', 'multiline', 'toggle', 'select'].includes(String(field.kind)) ? String(field.kind) : 'text';
  const rawVal = values?.[field.id] ?? field.defaultValue;
  const options = Array.isArray(field.options)
    ? field.options
        .filter((o) => o && typeof o === 'object' && safeString(o.value))
        .map((o) => ({ value: String(o.value), label: textOf(o.label, locale) || String(o.value) }))
    : [];
  return {
    id: String(field.id),
    label: textOf(field.label, locale) || String(field.id),
    kind,
    required: field.required === true,
    value: typeof rawVal === 'boolean' ? '' : rawVal === undefined || rawVal === null ? '' : String(rawVal),
    checked: rawVal === true,
    options,
  };
}

function normalizeAction(action, values, locale) {
  if (!action || typeof action !== 'object' || !safeString(action.id)) return null;
  const fields = Array.isArray(action.fields)
    ? action.fields.map((f) => normalizeField(f, values, locale)).filter(Boolean)
    : [];
  const confirmRaw = action.confirmation && typeof action.confirmation === 'object' ? action.confirmation : null;
  const confirmation = confirmRaw
    ? {
        title: textOf(confirmRaw.title, locale) || textOf(action.label, locale) || String(action.id),
        body: textOf(confirmRaw.body, locale),
        confirmLabel: textOf(confirmRaw.confirmLabel, locale) || textOf(action.label, locale) || String(action.id),
      }
    : null;
  return {
    id: String(action.id),
    label: textOf(action.label, locale) || String(action.id),
    destructive: action.destructive === true || action.style === 'destructive' || action.tone === 'destructive',
    disabled: action.disabled === true,
    confirmation,
    fields,
  };
}

function normalizeEntries(rawEntries, locale) {
  if (!Array.isArray(rawEntries)) return [];
  return rawEntries
    .filter((item) => item && typeof item === 'object' && safeString(item.id || item.resourceId))
    .map((item) => ({
      id: String(item.id || item.resourceId),
      resourceId: String(item.resourceId || item.id || ''),
      title: textOf(item.title, locale) || safeString(item.name) || String(item.id || ''),
      subtitle: textOf(item.subtitle, locale) || safeString(item.description),
      timestamp: Number.isFinite(item.timestamp) ? Number(item.timestamp) : 0,
    }));
}

function normalizeBlocks(blocks, locale, rawActions) {
  if (!Array.isArray(blocks)) return [];
  const actionMap = new Map();
  if (Array.isArray(rawActions)) {
    for (const item of rawActions) {
      if (item && typeof item === 'object' && safeString(item.id)) actionMap.set(String(item.id), item);
    }
  }
  return blocks
    .filter((b) => b && typeof b === 'object' && safeString(b.id))
    .map((b) => {
      const data = b.data && typeof b.data === 'object' ? b.data : {};
      const values = data.values && typeof data.values === 'object' ? data.values : {};
      const rawAct = data.action || (safeString(data.actionId) ? actionMap.get(String(data.actionId)) : null);
      const act = normalizeAction(rawAct, values, locale);
      const entries = normalizeEntries(data.entries || data.items, locale);
      return {
        id: String(b.id),
        primitive: safeString(b.primitive) || 'text',
        title: textOf(b.title || data.title, locale),
        text: textOf(data.text || data.body || data.summary || b.fallbackMarkdown, locale),
        count: Number.isFinite(data.count) ? Number(data.count) : entries.length,
        action: act,
        entries,
      };
    });
}

function normalizeVoiceSettings(raw) {
  const models = Array.isArray(raw?.models)
    ? raw.models
        .filter((m) => m && typeof m === 'object' && safeString(m.id))
        .map((m) => ({
          id: String(m.id),
          name: safeString(m.name) || String(m.id),
          providerId: safeString(m.providerId) || 'xd',
          providerName: safeString(m.providerName),
          agent: safeString(m.agent),
          protocol: safeString(m.protocol) || 'openai-realtime',
          voices: Array.isArray(m.systemVoices)
            ? m.systemVoices
                .filter((v) => v && typeof v === 'object' && safeString(v.id))
                .map((v) => ({ id: String(v.id), name: safeString(v.name) || String(v.id) }))
            : [],
          estimate: safeString(m.estimatedPerMinute?.rangeLabel),
        }))
    : [];
  const speechModels = Array.isArray(raw?.speechModels)
    ? raw.speechModels
        .filter((m) => m && typeof m === 'object' && safeString(m.id))
        .map((m) => ({
          id: String(m.id),
          name: safeString(m.name) || String(m.id),
          providerId: safeString(m.providerId) || 'xd',
          providerName: safeString(m.providerName),
          agent: safeString(m.agent),
          protocol: safeString(m.protocol) || 'openai',
          voices: Array.isArray(m.voices)
            ? m.voices
                .filter((v) => v && typeof v === 'object' && safeString(v.id))
                .map((v) => ({ id: String(v.id), name: safeString(v.name) || String(v.id) }))
            : [],
          estimate: '',
        }))
    : [];
  const isV2 =
    raw?.globalMode !== undefined ||
    raw?.companionOverride !== undefined ||
    raw?.globalRealtimeSelection !== undefined ||
    raw?.globalSpeechSelection !== undefined;
  const override = raw?.companionOverride && typeof raw.companionOverride === 'object' ? raw.companionOverride : null;
  const globalMode = raw?.globalMode === 'speech' ? 'speech' : 'realtime';
  const effectiveMode =
    raw?.effectiveMode === 'speech'
      ? 'speech'
      : raw?.effectiveMode === 'realtime'
        ? 'realtime'
        : override?.mode === 'speech'
          ? 'speech'
          : override?.mode === 'realtime'
            ? 'realtime'
            : globalMode;
  const activeSelection = isV2
    ? (effectiveMode === 'speech'
        ? (raw?.globalSpeechSelection || raw?.resolvedSpeechDefault || null)
        : (raw?.globalRealtimeSelection || raw?.selection || raw?.resolvedDefault || null))
    : (raw?.selection || raw?.resolvedDefault || null);
  const pool = effectiveMode === 'speech' ? speechModels : models;
  const matchedModel = pool.find(
    (m) => m.id === safeString(activeSelection?.modelId) && (!activeSelection?.providerId || m.providerId === safeString(activeSelection.providerId)),
  ) || pool.find((m) => m.id === safeString(activeSelection?.modelId));
  const overrideVoice = effectiveMode === 'speech'
    ? safeString(override?.speechVoice)
    : safeString(override?.realtimeVoice);
  return {
    isV2,
    models,
    speechModels,
    effectiveMode,
    globalMode,
    selectedModelId: safeString(activeSelection?.modelId),
    selectedProviderId: safeString(activeSelection?.providerId),
    selectedAgent: safeString(activeSelection?.agent),
    selectedProtocol: safeString(activeSelection?.protocol) || safeString(matchedModel?.protocol),
    selectedModelName: safeString(matchedModel?.name) || safeString(activeSelection?.modelId),
    selectedVoice: overrideVoice || safeString(activeSelection?.voice),
    overrideMode: safeString(override?.mode),
    overrideVoice,
    hasOverride: !!override && Object.keys(override).length > 0,
    sentencePlayback: raw?.sentencePlayback === true,
    openingGreeting: raw?.openingGreeting === true,
  };
}

function isHostUpgradeError(error) {
  const code = safeString(error?.code);
  const message = safeString(error?.message);
  const inner = /^(?:Error invoking remote method '[^']+': Error: )?\[([A-Z0-9_]+)\]/.exec(message)?.[1] || '';
  const resolved = code && code !== 'IPC_ERROR' ? code : inner;
  return resolved === 'UNSUPPORTED_CAPABILITY' || resolved === 'CHANNEL_NOT_ALLOWED' || resolved === 'DEVICE_LINK_CHANNEL_NOT_ALLOWED';
}

function normalizeDelegations(raw, botId) {
  const artifacts = [];
  const glanceOutputs = [];
  if (!raw || raw.ok !== true || !Array.isArray(raw.delegations)) {
    return { artifacts, glanceOutputs };
  }
  for (const row of raw.delegations.slice(0, 200)) {
    if (!row || typeof row !== 'object' || row.requestingBotId !== botId || !safeString(row.id)) continue;
    const childSessionId = safeString(row.childSessionId);
    const title = safeString(row.title);
    const rawArtifacts = Array.isArray(row.artifacts) ? row.artifacts.slice(0, 200) : [];
    const files = [];
    for (const file of rawArtifacts) {
      if (!file || typeof file !== 'object') continue;
      if (!['added', 'modified', 'renamed'].includes(String(file.status))) continue;
      const p = safeString(file.path);
      if (!p || p.length > 1024 || /^(?:[/\\]|[A-Za-z]:)/.test(p) || p.split(/[/\\]/).includes('..')) continue;
      files.push(p);
      if (row.status === 'completed' && childSessionId) {
        const name = p.split(/[\\/]/).pop() || p;
        glanceOutputs.push({
          key: `${row.id}:${p}`,
          name,
          childSessionId,
          taskTitle: title,
          at: Number(row.completedAt || row.updatedAt || 0),
        });
      }
    }
    if (files.length) {
      artifacts.push({ id: String(row.id), title, childSessionId, files });
    }
  }
  glanceOutputs.sort((a, b) => b.at - a.at || a.key.localeCompare(b.key));
  return { artifacts, glanceOutputs: glanceOutputs.slice(0, 30) };
}

function parseProfileSnapshot(raw, hostId, resourceId, locale) {
  if (!raw || typeof raw !== 'object') throw feedbackError('room_unavailable');
  const blocks = normalizeBlocks(raw.blocks, locale, raw.actions);
  const memoryPanel = blocks.find((b) => b.id === 'memories');
  const memoryListId = memoryPanel?.entries?.[0]?.resourceId || '';
  const artifacts = blocks
    .filter((b) => b.id === 'artifacts' || b.id === 'deliverables')
    .flatMap((b) => b.entries);
  const memoryTogglePanel = blocks.find((b) => b.id === 'memory' || b.id === 'memories');
  const memoryToggleField = memoryTogglePanel?.action?.fields?.find((f) => f.kind === 'toggle');
  const conversationLink = Array.isArray(raw.links)
    ? raw.links.find((l) => l && l.rel === 'conversation' && l.target?.kind === 'session')
    : null;
  return {
    hostId,
    botId: safeString(raw.ref?.id) || resourceId,
    revision: safeString(raw.revision),
    title: textOf(raw.display?.title, locale) || resourceId,
    subtitle: textOf(raw.display?.subtitle, locale),
    conversationSessionId: safeString(conversationLink?.target?.sessionId),
    memoryListId,
    memoryEnabled: memoryToggleField ? memoryToggleField.checked : true,
    panels: blocks,
    artifacts,
  };
}

export class CompanionDetailsService {
  constructor(ws) {
    this.ws = ws;
    this.importApis = new Map();
    this.importPreviews = new Map();
  }

  async invoke(hostId, channel, args, timeoutMs) {
    const app = this.ws;
    if (!app.session || !app.client || !hostId || !app.available(hostId)) {
      throw feedbackError('action_unavailable');
    }
    const owner = app.session.id;
    const epoch = app.authEpoch;
    const client = app.client;
    const guard = () => {
      if (app.session?.id !== owner || app.authEpoch !== epoch || app.client !== client) {
        throw feedbackError('login_signed_out');
      }
    };
    if (!client.isLinkReady?.(hostId)) await openControllerLink(client, hostId);
    guard();
    const reply = await client.invoke(hostId, { channel, args }, timeoutMs, { beforeDispatch: guard });
    guard();
    if (!reply?.ok) {
      const err = new Error(reply?.error?.message || '请求失败');
      err.code = reply?.error?.code || 'IPC_ERROR';
      throw err;
    }
    return reply.result;
  }

  clientDescriptor(primitives) {
    return {
      protocolVersion: REMOTE_RESOURCE_PROTOCOL_VERSION,
      primitives,
      locale: this.ws.locale || 'zh-CN',
    };
  }

  async profile(hostId, botId) {
    if (!hostId || !botId) throw feedbackError('action_unavailable');
    const locale = this.ws.locale || 'zh-CN';
    const raw = await this.invoke(hostId, 'maker:remote-resources:get', [
      {
        ref: { collectionId: TEAMMATES_COLLECTION, kind: 'bot', id: botId },
        client: this.clientDescriptor(PROFILE_PRIMITIVES),
      },
    ]);
    return parseProfileSnapshot(raw, hostId, botId, locale);
  }

  async loadEditor(hostId, resourceId) {
    if (!hostId || !resourceId) throw feedbackError('action_unavailable');
    const locale = this.ws.locale || 'zh-CN';
    const raw = await this.invoke(hostId, 'maker:remote-resources:get', [
      {
        ref: { collectionId: TEAMMATES_COLLECTION, kind: 'bot', id: resourceId },
        client: this.clientDescriptor(PROFILE_PRIMITIVES),
      },
    ]);
    return parseProfileSnapshot(raw, hostId, resourceId, locale);
  }

  async runProfileAction(hostId, resourceId, actionId, input, expectedRevision, panelId = '') {
    if (!hostId || !resourceId || !actionId) throw feedbackError('action_unavailable');
    const locale = this.ws.locale || 'zh-CN';
    const raw = await this.invoke(hostId, REMOTE_RESOURCE_INVOKE_CHANNEL, [
      {
        collectionId: TEAMMATES_COLLECTION,
        resourceRef: { collectionId: TEAMMATES_COLLECTION, kind: 'bot', id: resourceId },
        actionId,
        input: input || {},
        ...(expectedRevision ? { expectedRevision } : {}),
        client: this.clientDescriptor(PROFILE_PRIMITIVES),
      },
    ]);
    const toast = Array.isArray(raw?.effects)
      ? raw.effects.find((e) => e && (e.kind === 'toast' || e.type === 'toast'))
      : null;
    const ok = raw?.ok !== false;
    return {
      ok,
      message: textOf(toast?.message || raw?.message, locale),
      deleted: ok && panelId === 'delete',
    };
  }

  async delegationArtifacts(hostId, botId, sessionId) {
    if (!hostId || !botId || !sessionId) return { artifacts: [], glanceOutputs: [] };
    const raw = await this.invoke(hostId, 'maker:bot-delegations:list', [sessionId]);
    return normalizeDelegations(raw, botId);
  }

  async channelConnections(hostId, botId) {
    if (!hostId || !botId) throw feedbackError('action_unavailable');
    const request = (op, targetBot, args) => ([{
      client: { protocolVersion: REMOTE_RESOURCE_PROTOCOL_VERSION, primitives: [] },
      collectionId: TEAMMATES_COLLECTION,
      actionId: 'management:settings',
      ...(targetBot ? { resourceRef: { collectionId: TEAMMATES_COLLECTION, kind: 'bot', id: targetBot } } : {}),
      input: { v: 1, op, ...(args ? { args } : {}) },
    }]);
    let caps;
    try {
      caps = await this.invoke(hostId, REMOTE_RESOURCE_INVOKE_CHANNEL, request('caps'));
    } catch (error) {
      if (isHostUpgradeError(error)) return { unsupported: true, connections: [] };
      throw error;
    }
    const ops = Array.isArray(caps?.result?.value?.ops) ? caps.result.value.ops : [];
    const supported = caps?.result?.ok === true && ops.includes('channels.im.list') && ops.includes('channels.im.listLanes');
    if (!supported) return { unsupported: true, connections: [] };
    const listRes = await this.invoke(hostId, REMOTE_RESOURCE_INVOKE_CHANNEL, request('channels.im.list', botId));
    if (listRes?.result?.ok === false) throw feedbackError('action_unavailable');
    const rawRows = Array.isArray(listRes?.result?.value?.connections) ? listRes.result.value.connections : [];
    const connections = rawRows
      .filter((row) => row && typeof row === 'object' && row.botId === botId && safeString(row.id))
      .map((row) => ({
        id: String(row.id),
        botId: String(row.botId),
        channel: safeString(row.channel),
        service: safeString(row.service),
        username: safeString(row.identity?.username),
      }));
    return { unsupported: false, connections };
  }

  async channelLanes(hostId, botId, connectionId) {
    if (!hostId || !botId || !connectionId) return [];
    const res = await this.invoke(hostId, REMOTE_RESOURCE_INVOKE_CHANNEL, [{
      client: { protocolVersion: REMOTE_RESOURCE_PROTOCOL_VERSION, primitives: [] },
      collectionId: TEAMMATES_COLLECTION,
      actionId: 'management:settings',
      resourceRef: { collectionId: TEAMMATES_COLLECTION, kind: 'bot', id: botId },
      input: { v: 1, op: 'channels.im.listLanes', args: { id: connectionId } },
    }]);
    if (res?.result?.ok === false) throw feedbackError('action_unavailable');
    const lanes = Array.isArray(res?.result?.value?.lanes) ? res.result.value.lanes : [];
    return lanes
      .filter((lane) => lane && typeof lane === 'object' && safeString(lane.sessionId))
      .map((lane) => ({
        sessionId: String(lane.sessionId),
        name: safeString(lane.name),
        chatId: safeString(lane.chatId),
        kind: safeString(lane.kind),
      }));
  }

  async cloudHomeTargets(hostId) {
    if (!hostId) return { status: 'unreachable', targets: [] };
    let caps;
    try {
      caps = await this.invoke(hostId, COMPANION_CLOUD_CAPS_CHANNEL, []);
    } catch {
      return { status: 'unreachable', targets: [] };
    }
    const version = Number.isFinite(caps?.companionCloud) ? Number(caps.companionCloud) : 0;
    if (version === 0) return { status: 'unreachable', targets: [] };
    if (version < COMPANION_CLOUD_REMOTE_HAND_OVER_VERSION) return { status: 'outdated', targets: [] };
    const raw = await this.invoke(hostId, COMPANION_CLOUD_TARGETS_CHANNEL, []);
    if (!Array.isArray(raw)) return { status: 'ready', targets: [] };
    const selfId = this.ws.id || '';
    const targets = raw
      .filter((item) => item && typeof item === 'object' && safeString(item.deviceId) && item.online === true && item.deviceId !== hostId && item.deviceId !== selfId)
      .map((item) => ({
        id: String(item.deviceId),
        title: safeString(item.name) || String(item.deviceId),
        outdated: item.outdated === true,
      }));
    return { status: 'ready', targets };
  }

  async cloudHomeHandOver(hostId, botId, targetDeviceId, whenBusy) {
    if (!hostId || !botId || !targetDeviceId) throw feedbackError('action_unavailable');
    const args = whenBusy ? [botId, targetDeviceId, { whenBusy }] : [botId, targetDeviceId];
    const raw = await this.invoke(hostId, COMPANION_CLOUD_HAND_OVER_CHANNEL, args, COMPANION_CLOUD_HAND_OVER_TIMEOUT_MS);
    if (raw && raw.ok === true) return { ok: true, code: '' };
    return { ok: false, code: safeString(raw?.code) || 'FAILED' };
  }

  async memoryList(hostId, listResourceId, query) {
    const locale = this.ws.locale || 'zh-CN';
    if (listResourceId) {
      const raw = await this.invoke(hostId, 'maker:remote-resources:get', [
        {
          ref: { collectionId: TEAMMATES_COLLECTION, kind: 'bot', id: listResourceId },
          ...(query?.trim() ? { query: query.trim() } : {}),
          client: this.clientDescriptor(PROFILE_PRIMITIVES),
        },
      ]);
      const blocks = normalizeBlocks(raw?.blocks, locale, raw?.actions);
      const groups = blocks
        .filter((b) => b.primitive === 'list' && b.entries.length > 0)
        .map((b) => ({
          id: b.id,
          title: b.title || b.id,
          count: b.count || b.entries.length,
          entries: b.entries,
        }));
      return { groups, memoryEnabled: true, usesFallback: false };
    }
    const [memRaw, settingsRaw] = await Promise.all([
      this.invoke(hostId, 'maker:memory:get', [{}]).catch(() => null),
      this.invoke(hostId, 'maker:memory:get-settings', [{}]).catch(() => null),
    ]);
    const items = Array.isArray(memRaw?.items || memRaw?.entries || memRaw)
      ? (memRaw.items || memRaw.entries || memRaw)
      : [];
    const q = (query || '').trim().toLowerCase();
    const entries = items
      .filter((item) => item && typeof item === 'object')
      .map((item, idx) => ({
        id: safeString(item.id) || String(idx),
        resourceId: '',
        title: safeString(item.title || item.key || item.name) || safeString(item.content).slice(0, 48) || `#${idx + 1}`,
        subtitle: safeString(item.body || item.content || item.summary),
        timestamp: Number.isFinite(item.updatedAt || item.createdAt) ? Number(item.updatedAt || item.createdAt) : 0,
      }))
      .filter((e) => !q || e.title.toLowerCase().includes(q) || e.subtitle.toLowerCase().includes(q));
    return {
      groups: entries.length ? [{ id: 'default', title: '', count: entries.length, entries }] : [],
      memoryEnabled: settingsRaw?.enabled !== false,
      usesFallback: true,
    };
  }

  async memoryDetail(hostId, entryResourceId) {
    if (!hostId || !entryResourceId) throw feedbackError('action_unavailable');
    const locale = this.ws.locale || 'zh-CN';
    const raw = await this.invoke(hostId, 'maker:remote-resources:get', [
      {
        ref: { collectionId: TEAMMATES_COLLECTION, kind: 'bot', id: entryResourceId },
        client: this.clientDescriptor(PROFILE_PRIMITIVES),
      },
    ]);
    const blocks = normalizeBlocks(raw?.blocks, locale, raw?.actions);
    const entryBlock = blocks.find((b) => b.id === 'entry') || blocks[0];
    const removeBlock = blocks.find((b) => b.id === 'remove' && b.action);
    const titleField = entryBlock?.action?.fields?.find((f) => f.id === 'title');
    const bodyField = entryBlock?.action?.fields?.find((f) => f.id === 'body');
    const removeConfirm = removeBlock?.action?.confirmation || null;
    return {
      resourceId: safeString(raw?.ref?.id) || entryResourceId,
      revision: safeString(raw?.revision),
      title: titleField?.value || textOf(raw?.display?.title, locale),
      body: bodyField?.value || entryBlock?.text || '',
      subtitle: textOf(raw?.display?.subtitle, locale),
      timestamp: Number.isFinite(raw?.display?.timestamp) ? Number(raw.display.timestamp) : 0,
      editActionId: entryBlock?.action?.id || '',
      deleteActionId: removeBlock?.action?.id || '',
      deleteLabel: removeBlock?.action?.label || '',
      deleteConfirmTitle: removeConfirm?.title || '',
      deleteConfirmBody: removeConfirm?.body || '',
      deleteConfirmLabel: removeConfirm?.confirmLabel || '',
    };
  }

  importApi(hostId) {
    const key = `${this.ws.session?.id || ''}:${this.ws.authEpoch || 0}:${hostId}`;
    let api = this.importApis.get(key);
    if (!api) {
      api = remoteCompanionImportApi(
        (id) => this.invoke(hostId, 'maker:remote-resources:get', [
          {
            ref: { collectionId: IMPORT_COLLECTION, kind: 'import', id },
            client: this.clientDescriptor(IMPORT_PRIMITIVES),
          },
        ]),
        (sourceId, selection) => this.invoke(hostId, REMOTE_RESOURCE_INVOKE_CHANNEL, [
          {
            collectionId: IMPORT_COLLECTION,
            resourceRef: { collectionId: IMPORT_COLLECTION, kind: 'import', id: 'preview:' + sourceId },
            actionId: 'import',
            input: { ...selection },
            client: this.clientDescriptor(IMPORT_PRIMITIVES),
          },
        ]),
      );
      this.importApis.set(key, api);
    }
    return api;
  }

  toggleImportEntries(entries, currentIds, toggleIds, checked) {
    return toggleCompanionImportEntries(
      Array.isArray(entries) ? entries : [],
      Array.isArray(currentIds) ? currentIds : [],
      Array.isArray(toggleIds) ? toggleIds : [],
      checked === true,
    );
  }

  async listImports(hostId) {
    const sources = await this.importApi(hostId).sources();
    return sources.map((s) => ({
      id: String(s.id),
      name: safeString(s.name) || String(s.id),
      kind: safeString(s.kind) || 'agent',
    }));
  }

  async previewImport(hostId, sourceId) {
    const preview = await this.importApi(hostId).preview(sourceId);
    const cacheKey = `${this.ws.session?.id || ''}:${this.ws.authEpoch || 0}:${hostId}:${preview.id}`;
    this.importPreviews.set(cacheKey, preview);
    const entries = preview.entries.map((e) => ({
      id: String(e.id),
      name: safeString(e.name) || String(e.id),
      category: safeString(e.category) || 'general',
      description: safeString(e.description),
      platform: safeString(e.platform),
      selected: e.selected === true,
      enabled: e.enabled !== false,
      exclusiveWith: Array.isArray(e.exclusiveWith) ? e.exclusiveWith.map((x) => String(x)).filter(Boolean) : [],
    }));
    return {
      id: safeString(preview.id) || sourceId,
      sourceId: safeString(preview.source?.id) || sourceId,
      sourceKind: safeString(preview.source?.kind) || 'agent',
      name: safeString(preview.name) || safeString(preview.source?.name) || sourceId,
      entries,
    };
  }

  newImportRequestId() {
    return util.generateRandomUUID(true);
  }

  async executeImport(hostId, sourceId, options) {
    const previewId = safeString(options?.previewId);
    if (!previewId) throw feedbackError('action_unavailable');
    const explicitRequestId = safeString(options?.requestId);
    const requestId = explicitRequestId || util.generateRandomUUID(true);
    const api = this.importApi(hostId);
    const cacheKey = `${this.ws.session?.id || ''}:${this.ws.authEpoch || 0}:${hostId}:${previewId}`;
    const cachedPreview = this.importPreviews.get(cacheKey);
    const entryIds = Array.isArray(options?.entryIds) ? options.entryIds : [];
    const compact = cachedPreview ? compactCompanionImportSelection(cachedPreview, entryIds) : { entryIds };
    const selection = {
      requestId,
      previewId,
      name: safeString(options?.name).trim(),
      ...(safeString(options?.avatar) ? { avatarImageBase64: safeString(options.avatar) } : {}),
      ...compact,
      takeover: options?.takeover !== false,
    };
    let result = explicitRequestId ? await api.status(requestId) : undefined;
    if (!result || result.status === 'needs-attention') result = await api.start(selection);
    const pollIntervalMs = Number.isFinite(options?.pollIntervalMs) ? Math.max(0, Number(options.pollIntervalMs)) : 1000;
    const maxPolls = Number.isFinite(options?.maxPolls) ? Math.max(0, Number(options.maxPolls)) : 60;
    for (let attempt = 0; attempt < maxPolls && result?.status === 'running'; attempt++) {
      if (pollIntervalMs > 0) await new Promise((resolve) => setTimeout(resolve, pollIntervalMs));
      const next = await api.status(requestId);
      if (!next) throw feedbackError('action_unavailable');
      result = next;
    }
    const locale = this.ws.locale || 'zh-CN';
    const status = safeString(result?.status);
    const saved = result?.saved === true || status === 'complete';
    const checks = Array.isArray(result?.checks) ? result.checks : [];
    const issues = [...new Set(checks
      .filter((c) => c && c.status === 'needs-attention')
      .map((c) => {
        const code = safeString(c.message);
        const reasonKey = companionImportReasonKey(code);
        const key = reasonKey !== 'itemFailed' ? reasonKey : companionImportIssueKey(code);
        return managementText(locale, 'companionImport.' + key) || code;
      })
      .filter(Boolean))];
    const botId = safeString(result?.botId);
    const summaryKey = status === 'running'
      ? 'running'
      : status === 'needs-attention'
        ? (saved ? 'attention' : 'partial')
        : 'complete';
    return {
      status,
      saved,
      botId,
      companionKey: botId ? JSON.stringify([hostId, botId]) : '',
      checksCount: checks.length,
      summary: managementText(locale, 'companionImport.' + summaryKey),
      issues,
    };
  }

  async voiceCallSettings(hostId, botId) {
    if (!hostId || !botId) throw feedbackError('action_unavailable');
    const raw = await this.invoke(hostId, VOICE_CALL_CHANNEL, [{ op: 'get-settings', botId }]);
    return normalizeVoiceSettings(raw);
  }

  async saveVoiceCallSettings(hostId, botId, patch) {
    if (!hostId || !botId) throw feedbackError('action_unavailable');
    const payload = { op: 'set-settings', botId };
    if (patch && Object.prototype.hasOwnProperty.call(patch, 'override')) {
      payload.override = patch.override;
    } else if (patch && Object.prototype.hasOwnProperty.call(patch, 'selection')) {
      payload.selection = patch.selection;
    }
    const raw = await this.invoke(hostId, VOICE_CALL_CHANNEL, [payload]);
    return normalizeVoiceSettings(raw);
  }
}
