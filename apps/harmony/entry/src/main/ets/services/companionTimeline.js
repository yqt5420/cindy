import { chatMessageMentions, collectBotMessageTimeGroups, formatBotMessageGroupTime, readBotGroupTaskCard, readBotGroupThreadShareCard, readBotGroupQuoteCard } from './protocol.generated';
import { messageTimestamp } from './taskModel';

function stripPrivateImages(text) {
  return text.split(/(```[\s\S]*?(?:```|$)|`[^`\n]*`)/).map((part, i) => i % 2 ? part :
    part.replace(/!\[[^\]\n]*\]\((?:cindy-media|xdt-image|xdt-video|file):\/\/[^)\s]*\)/gi, '')).join('').trim();
}

export function serverMessage(message, room, self, names) {
  const blocks = Array.isArray(message.content) ? message.content.filter(Boolean) : [];
  const taskCard = message.author?.kind === 'bot' ? blocks.map(readBotGroupTaskCard).find(Boolean) : null;
  const quote = blocks.map(readBotGroupQuoteCard).find(Boolean);
  const media = blocks.filter(b => b.type === 'media' && b.mediaId).map(b => ({ id: b.mediaId, name: b.caption || '📎' }));
  const role = (room.group ? message.authorId === self : message.authorId !== room.actor) ? 'user' : 'assistant';
  let title = blocks.filter(b => b.type !== 'media' && !readBotGroupQuoteCard(b) && !(taskCard && readBotGroupTaskCard(b)))
    .map(b => b.text || b.fallback || '').filter(Boolean).join('\n');
  if (!room.group && role === 'assistant') title = stripPrivateImages(title);
  if (!title && !media.length && !taskCard && !quote) return null;
  const interactive = message.origin !== 'system' && !readBotGroupThreadShareCard({ ...message, content: blocks });
  const locked = !message.threadRootId && message.locked === true;
  const rawLatest = message.latestReply || message.lastReply || message.threadSummary?.latestReply || null;
  const latestReply = typeof rawLatest === 'string'
    ? rawLatest.trim()
    : typeof rawLatest?.text === 'string'
      ? rawLatest.text.trim()
      : Array.isArray(rawLatest?.content)
        ? rawLatest.content.map(b => b?.text || b?.fallback || b?.caption || '').filter(Boolean).join(' ').trim()
        : '';
  const latestReplyAuthor = typeof rawLatest?.authorName === 'string'
    ? rawLatest.authorName.trim()
    : typeof rawLatest?.author?.name === 'string'
      ? rawLatest.author.name.trim()
      : '';
  const topicRunning = message.running === true || (Number(message.activeRunCount) || 0) > 0 || taskCard?.status === 'running';
  return { id: message.id, seq: message.seq, createdAt: messageTimestamp(message.createdAt), role, title, media, quote, taskCard,
    mentions: room.group && interactive ? chatMessageMentions(message) : undefined,
    author: names?.get(message.authorId) || message.author?.name || '', authorId: message.authorId,
    reactions: Array.isArray(message.reactions) ? message.reactions.filter(r => typeof r?.emoji === 'string' && r.count > 0) : [],
    bot: message.author?.kind === 'bot', interactive, replyCount: message.replyCount || 0,
    ...(locked ? { locked: true } : {}),
    ...(latestReply ? { latestReply } : {}),
    ...(latestReplyAuthor ? { latestReplyAuthor } : {}),
    ...(topicRunning ? { topicRunning: true } : {}) };
}

export function conversationRows(rows, locale, grouped, direct = false) {
  const visible = direct ? rows.filter(row => row.workStep || !['tool_use', 'tool_result', 'thinking'].includes(row.role)) : rows;
  const eligible = direct ? visible.filter(row => row.role === 'assistant' || row.role === 'user' || row.role === 'companion_task' || row.role === 'bot_started_tasks' || !!row.voiceCall) : visible;
  const stamps = grouped ? collectBotMessageTimeGroups(eligible.map(row => ({ clientId: row.id, createdAt: row.createdAt }))) : new Map();
  let previous;
  return visible.map(row => {
    const stamp = stamps.get(row.id);
    const continued = row.role === 'assistant' && previous?.role === 'assistant' && stamp === undefined &&
      (direct || (row.bot && previous.bot && row.interactive && previous.interactive && row.authorId && row.authorId === previous.authorId));
    previous = row;
    return { ...row, continued: !!continued, stamp: stamp === undefined ? '' : formatBotMessageGroupTime(stamp, locale) };
  });
}

export function compareRoomRows(a, b, byTime) {
  const elapsed = byTime ? Date.parse(a.createdAt) - Date.parse(b.createdAt) : 0;
  if (Number.isFinite(elapsed) && elapsed) return elapsed;
  return BigInt(a.seq) < BigInt(b.seq) ? -1 : BigInt(a.seq) > BigInt(b.seq) ? 1 : 0;
}
