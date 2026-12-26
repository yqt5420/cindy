import { feedbackError } from './interfaceFeedback';
import { REMOTE_RESOURCE_PROTOCOL_VERSION, BOT_GROUP_CLIENT_PRIMITIVES, botGroupResourceRef, resolveRemoteText,
  hasBotGroupCollection, botGroupMemberLinks, botGroupChatDataFromResource, botGroupMessageSummaryText, readBotGroupTaskCard, readBotGroupQuoteCard,
  createConversationListState, botGroupListMessage, botGroupListTaskTitle, botGroupActivityAt, chatGroupMemberName, chatGroupOwnerName, BOT_GROUP_ASSISTANT_AVATAR, isManagedBotAvatarUrl, normalizeBotGroupSlowmodeSeconds } from './protocol.generated';

import { messageTimestamp } from './taskModel';
import { portraitFields, publicAvatar } from './companionAvatar';

export const singleLinePreview = value => typeof value === 'string' ? value.replace(/\s+/gu, ' ').trim().slice(0, 160) : '';
export const chatId = value => typeof value === 'string' && /^[\da-f]{8}-(?:[\da-f]{4}-){3}[\da-f]{12}$/i.test(value);
export const chatCursor = value => typeof value === 'string' && /^\d{1,30}$/.test(value);
export const lostRoom = error => [401, 403, 404, 410].includes(error.httpStatus) ||
  ['NOT_FOUND', 'PERMISSION_DENIED', 'FORBIDDEN', 'ACCESS_REVOKED', 'REMOTE_DISABLED', 'SERVER_OWNED_GROUP'].includes(error.code);
const client = locale => ({ protocolVersion: REMOTE_RESOURCE_PROTOCOL_VERSION, primitives: BOT_GROUP_CLIENT_PRIMITIVES, locale });
const groupKey = (host, id) => JSON.stringify(['group', host, id]);

export async function hostGroups(call, peer, locale) {
  if (peer.hasGroups === undefined) {
    const manifest = await call('maker:remote-resources:manifest', [{ client: client(locale) }]);
    peer.hasGroups = hasBotGroupCollection(manifest);
    const allows = (collection, kind, action) => manifest?.collections?.some(c => c.id === collection &&
      c.resourceKind === kind && c.actions?.some(a => a.id === action && !a.disabled)) === true;
    peer.canCreateBuddy = allows('teammates', 'bot', 'open-create');
    peer.canCreateGroup = allows('bot-groups', 'bot-group', 'create');
  }
  if (!peer.hasGroups) return [];
  const result = await call('maker:remote-resources:list', [{ collectionId: 'bot-groups', limit: 200, client: client(locale) }]);
  if ((result?.collectionId && result.collectionId !== 'bot-groups') || !Array.isArray(result?.items)) throw feedbackError('room_catalog_invalid');
  return result.items.flatMap(({ ref, display, links }) => {
    if (!ref?.id || ref.collectionId !== 'bot-groups' || ref.kind !== 'bot-group' || !display?.title) return [];
    const title = resolveRemoteText(display.title, locale);
    const avatar = display.avatar;
    const avatarImage = avatar?.kind === 'media' && isManagedBotAvatarUrl(avatar.value) ? avatar.value : undefined;
    const cloudImage = avatar?.kind === 'media' || avatar?.kind === 'url' ? (publicAvatar(avatar.value) || undefined) : undefined;
    const glyph = avatar?.kind === 'emoji' ? avatar.value : '';
    return [{ key: groupKey(peer.id, ref.id), host: peer.id, id: ref.id, group: true,
      avatar: glyph || Array.from(title.trim())[0] || 'C',
      ...(avatarImage ? { avatarImage } : {}),
      ...(cloudImage ? { cloudImage } : {}),
      title, searchText: display.subtitle ? resolveRemoteText(display.subtitle, locale) : '',
      preview: display.preview ? singleLinePreview(resolveRemoteText(display.preview, locale)) : '',
      memberLinks: botGroupMemberLinks({ links: links || [] }, locale).slice(0, 5),
      external: display.badges?.some(b => b.tone === 'external'), phase: display.teammateActivity?.phase,
      unreadHint: Number.isFinite(display.lastReadAt) && Number(display.timestamp) > display.lastReadAt,
      localGroup: Number.isFinite(display.lastReadAt), updated: Number(display.timestamp) || 0 }];
  });
}

export async function hostGroupHistory(call, id, locale) {
  const ref = botGroupResourceRef(id);
  const resource = await call('maker:remote-resources:get', [{ ref, client: client(locale) }]);
  const group = resource?.ref?.collectionId === ref.collectionId && resource.ref.kind === ref.kind &&
    resource.ref.id === id && botGroupChatDataFromResource(resource);
  if (group?.serverBacked) throw Object.assign(feedbackError('room_server_owned'), { code: 'SERVER_OWNED_GROUP' });
  if (!group || group.id !== id || group.archived) throw Object.assign(feedbackError('room_unavailable'), { code: 'NOT_FOUND' });
  const messages = group.messages.flatMap(message => {
    if (message.deleted || message.threadRootId) return [];
    const media = message.attachments?.length ? message.attachments : (message.files || []).map(name => ({ name }));
    const title = message.content || (message.task || media.length ? '' : botGroupMessageSummaryText(message));
    const mine = message.isSelf ?? (message.authorKind === 'user' && !group.serverBacked);
    return title || media.length || message.task ? [{ id: message.id, createdAt: messageTimestamp(message.createdAt), title,
      author: message.authorName, authorId: message.authorBotId, bot: message.authorKind === 'bot', media,
      interactive: message.kind === 'message', mentions: message.kind === 'message' && !message.threadShare ? message.mentions : undefined, quote: message.quote, taskCard: message.task, role: mine ? 'user' : 'assistant' }] : [];
  });
  return { messages, profile: {
    serverBacked: !!group.serverBacked,
    title: group.name,
    topic: group.topic || '',
    description: group.description || '',
    members: group.members,
    revision: group.revision,
    replyMode: group.replyMode || 'mentioned',
    speakingMode: group.speakingMode || 'auto',
    singleSpeaker: group.singleSpeaker === true,
    projectDirName: group.projectDirName ?? null,
    archived: group.archived === true,
    dissolvedAt: group.dissolvedAt || '',
    supportsSettingsManagement: group.supportsSettingsManagement === true,
    supportsMemberRemoval: group.supportsMemberRemoval === true,
    supportsOwnBotRemoval: group.supportsOwnBotRemoval === true,
    supportsDissolve: group.supportsDissolve === true,
    supportsListRemoval: group.supportsListRemoval === true,
    supportsGroupLeave: group.supportsGroupLeave === true,
    supportsGroupAssistant: group.supportsGroupAssistant === true,
    supportsAssistantManagement: group.supportsAssistantManagement === true,
    supportsMemberInvites: group.supportsMemberInvites === true,
    supportsMemberMentionAll: group.supportsMemberMentionAll === true,
    supportsMentionAudiences: group.supportsMentionAudiences === true,
    allowMemberInvites: group.allowMemberInvites === true,
    allowMemberMentionAll: group.allowMemberMentionAll === true,
    allowMentionAllBots: group.allowMentionAllBots === true,
    assistantEnabled: group.assistantEnabled === true,
    allowAll: true,
    allowBots: group.supportsMentionAudiences === true && group.allowMentionAllBots === true,
    running: group.round?.status === 'running',
    writable: !group.archived && !group.dissolvedAt,
    attachments: group.supportsAttachments === true,
  } };
}

export const hostGroupSend = (call, id, input, locale) => call('maker:remote-resources:invoke', [{
  client: client(locale), collectionId: 'bot-groups', actionId: 'send', resourceRef: botGroupResourceRef(id), input }]);

export function cloudMessageBody(message) {
  return (Array.isArray(message.content) ? message.content : []).flatMap(block => {
    if (!block) return [];
    const value = block.type === 'media' ? block.caption || '📎' : block.text || block.fallback ||
      (message.author?.kind === 'bot' && readBotGroupTaskCard(block)?.title);
    return typeof value === 'string' && value.trim() ? [value] : [];
  }).join('\n').trim();
}

function lastGroupPost(messages) {
  return botGroupListMessage(messages.filter(message => chatCursor(message?.seq) && Array.isArray(message.content)
    && message.content.every(block => block && typeof block === 'object')));
}

export function topicReplies(messages, names) {
  const latest = new Map();
  for (const message of messages) {
    if (!message?.threadRootId || message.deleted || message.origin === 'system' || !chatCursor(message.seq)) continue;
    const content = Array.isArray(message.content) ? message.content.filter(block => !readBotGroupQuoteCard(block)) : [];
    const text = singleLinePreview(cloudMessageBody({ ...message, content }));
    if (!text) continue;
    const list = latest.get(message.threadRootId) || [];
    list.push({ seq: BigInt(message.seq), id: message.id, authorId: message.authorId, author: names.get(message.authorId) || message.author?.name || '',
      createdAt: messageTimestamp(message.createdAt), text });
    list.sort((a, b) => a.seq < b.seq ? -1 : a.seq > b.seq ? 1 : 0);
    if (list.length > 2) list.shift();
    latest.set(message.threadRootId, list);
  }
  return new Map([...latest].map(([root, list]) => [root, list.map(({ seq, ...reply }) => reply)]));
}

export function compareTopicRoots(group, messages) {
  for (const message of messages) {
    if (!message?.id || message.threadRootId) continue;
    const { id, replyCount = 0, revision } = message, previous = group.topicRoots.get(id);
    if (previous && (previous.replyCount !== replyCount ||
      (previous.revision !== undefined && revision !== undefined && previous.revision !== revision))) group.topicReplies.delete(id);
    group.topicRoots.set(id, { replyCount, revision });
  }
}

export function unreadSequences(snapshot, self) {
  if (!Array.isArray(snapshot.reads)) return;
  const reads = new Map(snapshot.reads.map(read => [read.thread_key, read]));
  const main = reads.get('main');
  const unread = new Map();
  if (main?.muted || snapshot.room.archived || snapshot.room.dissolved_at) return unread;
  for (const message of snapshot.messages) {
    const key = message.threadRootId || 'main', read = reads.get(key);
    if (!chatCursor(message.seq) || message.deleted || message.authorId === self ||
      ['system','import'].includes(message.origin) || read?.muted ||
      (message.threadRootId && !read?.following && !message.mentions?.includes(self))) continue;
    if (BigInt(message.seq) <= BigInt(chatCursor(read?.read_seq) ? read.read_seq : '0')) continue;
    if (!unread.has(key)) unread.set(key, []);
    unread.get(key).push(message.seq);
  }
  return unread;
}
export const unreadCount = threads => threads && [...threads.values()].reduce((count, seqs) => count + seqs.length, 0);

export function hasUnreadMention(row) {
  return !!row.mentionedSeqs?.size && !!row.unreadByThread &&
    [...row.unreadByThread.values()].some(sequences => sequences.some(seq => row.mentionedSeqs.has(seq)));
}

export class ServerGroups {
  constructor() {
    this.rows = new Map();
    this.hiddenRows = new Map();
    this.known = new Set();
    this.directRooms = new Map();
    this.personal = createConversationListState();
    this.ready = false;
  }
  async read(api, me, { publishInitial, savedActivity } = {}) {
    if (!chatId(me?.actor?.id) || me.actor.kind !== 'human') throw feedbackError('room_actor_invalid');
    this.self = me.actor.id;
    const [firstPage] = await Promise.all([
      api('/conversations?limit=100'),
      me.capabilities?.conversationListStateVersion === 1 ? this.personal.sync(path => api(path)) : undefined,
    ]);
    for (const id of this.personal.ids()) this.known.add(id);
    const rooms = new Map(), hiddenRooms = new Map(), directRooms = new Map(), cursors = new Set();
    let after = '';
    do {
      const page = after ? await api('/conversations?limit=100&after=' + after) : firstPage;
      if (!Array.isArray(page)) throw feedbackError('room_catalog_invalid');
      for (const room of page) {
        if (!chatId(room?.id)) continue;
        if (room.kind === 'direct' && room.state === 'joined' && !room.archived && !this.personal.hidden(room.id)) directRooms.set(room.id, room.head);
        if (room.kind !== 'group') continue;
        this.known.add(room.id);
        if (room.state === 'joined' && !room.archived && typeof room.name === 'string') {
          if (this.personal.hidden(room.id)) {
            hiddenRooms.set(room.id, {
              id: room.id,
              title: room.name,
              avatar: Array.from(room.name.trim())[0] || 'C',
              external: room.external === true,
              updated: Date.parse(room.updated_at) || Date.parse(room.created_at) || 0,
            });
          } else {
            rooms.set(room.id, room);
          }
        }
      }
      after = page.length === 100 ? page[99]?.id : '';
      if (page.length === 100 && (!chatId(after) || cursors.has(after))) throw feedbackError('room_catalog_invalid');
      cursors.add(after);
    } while (after);
    this.directRooms = directRooms;
    this.hiddenRows = hiddenRooms;
    const initial = !this.ready;
    const previousRows = this.rows;
    const next = new Map();
    for (const room of rooms.values()) {
      const hint = savedActivity?.get(room.id);
      const previous = previousRows.get(room.id);
      const updated = hint && hint.head === room.head && hint.revision === room.revision ? hint.updated : Date.parse(room.updated_at);
      const roomAvatar = publicAvatar(room.avatar_url ?? room.avatarUrl) || undefined;
      next.set(room.id, { key: groupKey('', room.id), host: '', id: room.id, group: true,
        avatar: Array.from(room.name.trim())[0] || 'C',
        updated: updated || botGroupActivityAt({ createdAt: Date.parse(room.created_at) }),
        ...previous,
        ...(roomAvatar !== undefined ? { cloudImage: roomAvatar } : {}),
        title: room.name, external: room.external ?? previous?.external ?? false });
    }
    if (initial && next.size) {
      this.rows = next;
      publishInitial?.();
    }
    const ordered = [...rooms.values()];
    if (initial) ordered.sort((a, b) => next.get(b.id).updated - next.get(a.id).updated);
    const pending = ordered.values();
    let partial = false;
    const worker = async () => {
      for (const room of pending) {
        const previous = previousRows.get(room.id);
        if (!next.has(room.id)) continue;
        const row = { ...next.get(room.id) };
        if (!previous?.profile || room.head === undefined || room.head !== previous?.head || room.revision !== previous?.revision) {
          try {
            const snapshot = await api('/conversations/' + room.id + '/snapshot');
            if (snapshot?.room?.id !== room.id || snapshot.room.kind !== 'group' || !Array.isArray(snapshot.members) ||
              !Array.isArray(snapshot.messages)) throw feedbackError('room_history_invalid');
            if (snapshot.room.archived || (snapshot.room.state && snapshot.room.state !== 'joined')) {
              if (next.delete(room.id) && initial) publishInitial?.();
              continue;
            }
            const members = snapshot.members.filter(m => m?.state === 'joined' && typeof m.name === 'string');
            const snapshotPost = lastGroupPost(snapshot.messages);
            const needsMainPage = !snapshotPost && snapshot.messages.length > 0;
            let previewReady = true;
            if (!needsMainPage || !previous?.previewFromMainPage) {
              try {
                const last = needsMainPage
                  ? lastGroupPost(await api('/conversations/' + room.id + '/messages?limit=20'))
                  : snapshotPost;
                row.preview = last ? singleLinePreview(botGroupListTaskTitle(last) || cloudMessageBody(last)) : '';
                row.updated = botGroupActivityAt({ createdAt: Date.parse(room.created_at), lastMessage: last ? { createdAt: Date.parse(last.createdAt) } : null });
              } catch (error) {
                if (lostRoom(error)) throw error;
                previewReady = false;
                partial = true;
              }
            }
            row.previewFromMainPage = needsMainPage && previewReady;
            const roster = members.filter(m => chatId(m.id)).map(m => ({
              key: JSON.stringify([row.key, m.id]), id: m.id, host: '', title: chatGroupMemberName(m, members, this.self),
              kind: m.kind, role: m.role, assistant: m.assistant === true, owned: m.ownerActorId === this.self, isSelf: m.id === this.self,
              displayName: m.displayName ?? m.name, nickname: m.nickname, ownerName: chatGroupOwnerName(m, members),
              orgName: m.orgName, showOrgName: m.showOrgName, external: m.external, department: m.department, departmentPath: m.departmentPath,
              groupAvatar: m.groupAvatar ?? undefined, defaultAvatarUrl: m.defaultAvatarUrl ?? undefined,
              guestAccess: m.guestAccess ?? undefined, accessRevision: m.accessRevision,
              status: m.status || 'active',
              ...portraitFields(m.name, m.assistant === true ? BOT_GROUP_ASSISTANT_AVATAR : m.groupAvatar ?? m.avatar ?? m.defaultAvatarUrl),
            }));
            row.unreadByThread = unreadSequences(snapshot, this.self);
            row.unread = unreadCount(row.unreadByThread);
            row.mentionedSeqs = new Set(snapshot.messages.filter(m => m?.mentions?.includes(this.self)).map(m => m.seq));
            row.mentioned = hasUnreadMention(row);
            row.external = snapshot.room.external === true || room.external === true;
            row.cloudImage = publicAvatar(snapshot.room.avatar_url ?? snapshot.room.avatarUrl ?? room.avatar_url ?? room.avatarUrl) || undefined;
            row.avatar = Array.from((snapshot.room.name ?? room.name ?? '').trim())[0] || 'C';
            const managers = roster.filter(m => (m.id === this.self || m.owned) && ['owner','admin'].includes(m.role));
            const manager = managers.find(m => m.role === 'owner') || managers.find(m => m.id === this.self) || managers[0];
            const selfMember = roster.find(m => m.id === this.self);
            const isOwner = roster.some(m => (m.id === this.self || m.owned) && m.role === 'owner');
            const otherOwner = roster.some(m => !m.owned && m.id !== this.self && m.role === 'owner');
            const canLeave = !!selfMember && (!isOwner || otherOwner);
            const mainRead = Array.isArray(snapshot.reads) ? snapshot.reads.find(read => read.thread_key === 'main') : undefined;
            const notificationMode = mainRead?.muted ? 'none'
              : (mainRead?.notification_scope === 'all' || mainRead?.notification_scope === 'mentions' ? mainRead.notification_scope
                : (snapshot.room.default_notification_scope === 'mentions' ? 'mentions' : 'all'));
            row.muted = notificationMode === 'none';
            const notificationModeInherited = !mainRead?.muted && mainRead?.notification_scope == null;
            const publicAddress = !snapshot.room.archived && !snapshot.room.dissolved_at && typeof snapshot.room.public_address === 'string' &&
              /^[a-z0-9][a-z0-9-]{1,22}[a-z0-9]$/.test(snapshot.room.public_address) ? snapshot.room.public_address : '';
            const assistantComputers = Array.isArray(snapshot.assistantComputers)
              ? snapshot.assistantComputers.filter(c => c && typeof c.id === 'string' && typeof c.name === 'string').map(c => ({ id: c.id, name: c.name }))
              : undefined;
            const allowInvites = snapshot.room.allow_member_invites === true && me.capabilities?.groupMemberInvites === 1;
            row.profile = {
              serverBacked: true,
              managerId: manager?.id,
              managerRole: manager?.role,
              title: snapshot.room.name ?? room.name,
              topic: snapshot.room.topic || '',
              description: snapshot.room.description || '',
              self: this.self,
              revision: snapshot.room.revision,
              archived: snapshot.room.archived === true,
              dissolvedAt: snapshot.room.dissolved_at || '',
              publicAddress: publicAddress || undefined,
              canInvite: !snapshot.room.archived && !snapshot.room.dissolved_at && (!!publicAddress || !!manager?.id || allowInvites),
              canLeave,
              allowInvites,
              allowMemberInvites: snapshot.room.allow_member_invites === true,
              allowMemberMentionAll: snapshot.room.allow_member_mention_all === true,
              allowMentionAllBots: snapshot.room.allow_mention_all_bots === true,
              replyMode: snapshot.room.response_mode === 'all' ? 'all' : 'mentioned',
              speakingMode: snapshot.room.speaking_mode === 'sequential' ? 'sequential' : 'auto',
              organizerBotId: snapshot.room.organizer_id || '',
              singleSpeaker: me.capabilities?.groupSingleSpeaker === 1,
              audiences: me.capabilities?.groupMentionAudiences === 1,
              personalMentions: me.capabilities?.personalMentionHistory === 1,
              supportsPersonalMentionHistory: me.capabilities?.personalMentionHistory === 1 && me.capabilities?.personalMask === 1,
              supportsGroupAssistant: me.capabilities?.groupAssistant === 1,
              supportsGroupAvatar: me.capabilities?.groupAvatar === 1,
              supportsMemberAvatar: me.capabilities?.groupMemberAvatar === 1 || me.capabilities?.groupAvatar === 1,
              supportsMemberInvites: me.capabilities?.groupMemberInvites === 1,
              supportsMemberMentionAll: me.capabilities?.groupMemberMentionAll === 1,
              supportsMentionAudiences: me.capabilities?.groupMentionAudiences === 1,
              supportsNotificationSettings: me.capabilities?.groupNotificationSettings === 1,
              supportsDissolve: me.capabilities?.groupLifecycleVersion === 1,
              supportsListRemoval: me.capabilities?.conversationListStateVersion === 1,
              supportsGroupLeave: true,
              supportsSlowmode: me.capabilities?.groupSlowmode === 1,
              supportsTopicLock: me.capabilities?.groupTopicLock === 1,
              chatMode: snapshot.room.chat_mode === 'topic' ? 'topic' : 'chat',
              slowmodeSeconds: normalizeBotGroupSlowmodeSeconds(snapshot.room.slowmode_seconds),
              topicPostSlowmodeSeconds: normalizeBotGroupSlowmodeSeconds(snapshot.room.topic_post_slowmode_seconds),
              topicModeEnabledAt: snapshot.room.topic_mode_enabled_at || '',
              notificationMode,
              notificationModeInherited,
              assistantComputers,
              assistantDeviceId: snapshot.room.assistant_device_id || '',
              assistantEnabled: me.capabilities?.groupAssistant === 1 && chatId(me.groupAssistantActorId) && snapshot.room.assistant !== false,
              allowAll: me.capabilities?.groupMemberMentionAll !== 1 || snapshot.room.allow_member_mention_all === true ||
                members.some(m => m.id === this.self && ['owner','admin'].includes(m.role)),
              allowBots: me.capabilities?.groupMentionAudiences === 1 && snapshot.room.allow_mention_all_bots === true,
              writable: !snapshot.room.archived && !snapshot.room.dissolved_at,
              attachments: true,
              members: roster,
            };
            row.memberNames = new Map(roster.map(member => [member.id, member.title]));
            row.topicReplies = snapshot.room.chat_mode === 'topic' ? topicReplies(snapshot.messages, row.memberNames) : undefined;
            row.topicRoots = new Map();
            if (row.topicReplies) compareTopicRoots(row, snapshot.messages.filter(m => m?.replyCount !== undefined));
            row.searchText = roster.map(member => member.title).join('\n');
            row.faces = roster.slice(0, 5);
            row.head = previewReady ? room.head : undefined;
            row.revision = room.revision;
          } catch (error) {
            if (lostRoom(error)) {
              if (next.delete(room.id) && initial) publishInitial?.();
              continue;
            }
            delete row.profile;
            delete row.topicReplies;
            partial = true;
          }
        }
        if (next.has(room.id) && (!previous || previousRows.has(room.id))) {
          next.set(room.id, row);
          if (initial && room === ordered[0] && ordered.length > 1) publishInitial?.();
        } else next.delete(room.id);
      }
    };
    await Promise.all([worker(), worker()]);
    this.rows = next;
    this.ready = true;
    this.error = partial;
  }
}
