import { isSteerUserRow, isContinuationMessage, isOwnUserBubble, sharedTaskAuthorAccountId, sharedTaskAuthorName, isHookSchedulerOrigin, redactSensitiveText,
  AUTOMATION_USER_MESSAGE_VISUAL_LINE_THRESHOLD, AUTOMATION_USER_MESSAGE_COLLAPSED_LINES,
  LONG_USER_MESSAGE_VISUAL_LINE_THRESHOLD, LONG_USER_MESSAGE_COLLAPSED_LINES, shouldAutoCollapseUserMessageContent,
  readBotCollaborationMeta, readBotTaskResults, botTaskResultKey, placeBotTaskCardsAfterIntroduction,
  parseSessionDeepLinkUrl, isCindyDeepLinkUrl, parseProjectDeepLinkUrl, projectDisplayName, extractSessionLinkIds } from './protocol.generated';
import { toolLabels } from './taskWork';
import { editSource } from './messageEdit';
import { readChatReplyQuote, normalizeAskQuestions, normalizeAskSkippedKeys, classifyAskUserCard, isAsyncQuestionReplyClientId,
  asyncQuestionReplyDisplayText, questionToolImageRefs, answerKey, askQuestionOptions, askAnswerError, encodeSingleSelectAnswer, encodeMultiSelectAnswer,
  selectionFromAnswer, buildPermissionReviewPresentation, readVoiceCallRecord, formatCompactTokens, resolveSessionTotalMoney, messageCostParts, isSyntheticTriggerText, isAnsweredAsyncQuestionClientId,
  parseToolResultCompactionMarker, formatToolResultCompactionBytes } from './protocol.generated';

import { isAgentTaskToolCall, normalizeAgentTaskTerminalStatus, isAgentPlanToolName, isPlanUserBoundary } from './protocol.generated';
import { historyFileReference } from './messageAttachments';

import { splitRichAnswer, classifyChatPathLinkTarget, classifyInlineCodePathCandidate, findBareFilePathMatch, isAbsolutePathShape, isUncPathOutsideWorkdir, pathDisplayName, resolveChatAbsPath, toWorkdirRel,
  parseMobileMarkdown, parseMobileMarkdownIncremental, parseMobileMarkdownInlines, mobileMarkdownTableToTsv, mobileMarkdownImageTitle, tokenizeCode,
  mobileMarkdownImageUrlForWorkdir, mobileMarkdownManagedImagePreviewUrl, parseAttachmentOssRef, getFileVisualKind,
  extractPayloadToolResultMedia, extractPayloadToolResultFiles, managedToolMediaKind } from './protocol.generated';

const IMAGE_MIME_BY_EXT = {
  '.png': 'image/png',
  '.jpg': 'image/jpeg',
  '.jpeg': 'image/jpeg',
  '.gif': 'image/gif',
  '.webp': 'image/webp',
  '.svg': 'image/svg+xml',
  '.bmp': 'image/bmp',
  '.avif': 'image/avif',
  '.ico': 'image/x-icon',
};

function guessImageMime(url, name = '') {
  const probe = (name || url || '').split(/[?#]/, 1)[0];
  const ext = /\.[a-z0-9]{1,8}$/i.exec(probe)?.[0]?.toLowerCase() || '';
  return IMAGE_MIME_BY_EXT[ext] || 'image/*';
}

export function messageFileTarget(url, workdir = '', allowOutside = false) {
  const candidate = classifyChatPathLinkTarget(url);
  if (!candidate) return;
  const rawHref = candidate.href;
  const explicitAbs = isAbsolutePathShape(rawHref) || /^file:\/\//i.test(rawHref) || /^xdt-file:\/\//i.test(url || '');
  if (!workdir && (!allowOutside || !explicitAbs)) return;
  const absPath = resolveChatAbsPath(rawHref, workdir || '');
  if (!absPath) return;
  const relPath = workdir ? toWorkdirRel(workdir, absPath) : null;
  if (relPath !== null) {
    return {
      type: candidate.directoryShape ? 'dir' : 'file',
      relPath,
      absPath,
      name: relPath.split('/').pop() || pathDisplayName(absPath) || workdir,
      line: candidate.line,
    };
  }
  if (!allowOutside || !explicitAbs || candidate.directoryShape || !isAbsolutePathShape(absPath) || absPath.split(/[\\/]/).includes('..')) return;
  if ((workdir && isUncPathOutsideWorkdir(workdir, absPath)) || absPath.startsWith('\\\\')) return;
  return {
    type: 'file',
    relPath: '',
    absPath,
    outsideWorkdir: true,
    name: pathDisplayName(absPath) || absPath,
    line: candidate.line,
  };
}

export function resolveMarkdownImage(rawUrl, alt = '', origin = {}, cacheKey = '', width, height) {
  const url = typeof rawUrl === 'string' ? rawUrl.trim() : '';
  if (!url) return undefined;
  const name = mobileMarkdownImageTitle(url, alt);
  const sizeHint = {
    ...(Number.isFinite(width) && width > 0 ? { width } : {}),
    ...(Number.isFinite(height) && height > 0 ? { height } : {}),
  };
  if (/^https:\/\//i.test(url) || parseAttachmentOssRef(url)) {
    return { name, path: url, previewPath: url, image: true, autoLoad: true, mimeType: guessImageMime(url, name), ...sizeHint };
  }
  if (/^http:\/\//i.test(url)) return undefined;
  if (!origin?.task && !origin?.workdir && !origin?.allowHostMedia) return undefined;
  const workdir = origin?.workdir || '';
  const ssh = origin?.ssh || '';
  const task = origin?.task || '';
  const key = cacheKey || origin?.cacheKey || '';
  const previewPath = mobileMarkdownManagedImagePreviewUrl(url, workdir || undefined, key || undefined, ssh || undefined, task || undefined);
  let path = previewPath || mobileMarkdownImageUrlForWorkdir(url, workdir || undefined, key || undefined, ssh || undefined, task || undefined);
  if (!path && !workdir) {
    const candidate = classifyChatPathLinkTarget(url);
    if (candidate && !candidate.directoryShape && (isAbsolutePathShape(candidate.href) || /^file:\/\//i.test(candidate.href))) {
      const abs = resolveChatAbsPath(candidate.href, '');
      if (isAbsolutePathShape(abs) && !abs.startsWith('\\\\')) {
        path = 'xdt-file://open?path=' + encodeURIComponent(abs) + (key ? '&v=' + encodeURIComponent(key) : '');
      }
    }
  }
  if (!path) return undefined;
  const displayName = name || pathDisplayName(url.split(/[?#]/, 1)[0]) || '图片';
  return {
    name: displayName,
    path,
    ...(previewPath ? { previewPath } : {}),
    image: true,
    autoLoad: !!previewPath,
    mimeType: guessImageMime(url, displayName),
    ...sizeHint,
  };
}
export { formatDuration as workElapsed } from './protocol.generated';
export { tokenizeThinkingText } from './protocol.generated';

function decode(content) {
  if (typeof content !== 'string') return content;
  try { return JSON.parse(content); } catch { return content; }
}

export function approvalKey(request) {
  if (request.kind !== 'permission') return '';
  const p = buildPermissionReviewPresentation(request);
  return p.riskSummary ? JSON.stringify([request.requestId, request.toolName, request.input, p.title, p.description, p.sourceDescription, p.riskSummary, p.code]) : '';
}

function body(content) {
  if (typeof content === 'string') {
    if (/^\s*[[{]/.test(content)) {
      try { return body(JSON.parse(content)) || content; } catch { }
    }
    return content;
  }
  if (typeof content?.text === 'string') {
    const names = [...(Array.isArray(content.images) ? content.images.map(a => a?.originalName || '图片') : []),
      ...(Array.isArray(content.files) ? content.files.map(a => a?.name || '文件') : [])];
    return [content.text, ...names].filter(Boolean).join('\n');
  }
  if (Array.isArray(content)) return content.filter(i => i?.type === 'text').map(i => i.text).join('\n');
  return '';
}

function emptyTextContent(content) {
  if (content == null) return true;
  if (typeof content === 'string') return !content.trim();
  if (Array.isArray(content)) return content.every(part => part?.type === 'text' && typeof part.text === 'string' && !part.text.trim());
  return typeof content.text === 'string' && !content.text.trim() &&
    (content.kind === 'thinking' || Object.keys(content).length === 1);
}

export function redactErrorDetails(text) {
  return typeof text === 'string' && text ? redactSensitiveText(text) : '';
}

export function userMessageCollapseInfo(text, automation = false) {
  const threshold = automation ? AUTOMATION_USER_MESSAGE_VISUAL_LINE_THRESHOLD : LONG_USER_MESSAGE_VISUAL_LINE_THRESHOLD;
  const maxLines = automation ? AUTOMATION_USER_MESSAGE_COLLAPSED_LINES : LONG_USER_MESSAGE_COLLAPSED_LINES;
  return { collapsible: typeof text === 'string' && shouldAutoCollapseUserMessageContent(text, threshold), maxLines };
}

function readAutomationOrigin(row) {
  const origin = row.agentMeta?.origin;
  if (!origin || typeof origin !== 'object' || origin.kind !== 'scheduler' || isHookSchedulerOrigin(origin)) return undefined;
  const scheduleId = typeof origin.scheduleId === 'string' && origin.scheduleId.trim() ? origin.scheduleId.trim() : undefined;
  const scheduleName = typeof origin.scheduleName === 'string' && origin.scheduleName.trim() ? origin.scheduleName.trim() : undefined;
  if (!scheduleId && !scheduleName) return {};
  return { ...(scheduleId ? { scheduleId } : {}), ...(scheduleName ? { scheduleName } : {}) };
}

export function hasMessageContent(row) {
  if (row.role === 'user' && isAnsweredAsyncQuestionClientId(row.clientId)) return false;
  if (row.role === 'error') return true;
  return !!(row.title || row.voiceCall || row.companionTask || row.botStartedTasks?.length || row.botTaskResults?.length || row.media?.length || row.toolMedia?.length || row.quote);
}

function questionReceipt(content) {
  if (!content || typeof content !== 'object') return;
  const { status, question, reply } = content;
  if (!['answered', 'cancelled', 'expired', 'pending'].includes(status) &&
      !(status == null && typeof question === 'string' && typeof reply === 'string')) return;
  const card = classifyAskUserCard({
    status: status === 'answered' || status == null ? 'answered' : 'expired',
    questions: normalizeAskQuestions(content.questions),
    legacyQuestion: typeof question === 'string' ? question : undefined,
    legacyReply: typeof reply === 'string' ? reply : undefined,
    answers: content.answers,
    skippedKeys: normalizeAskSkippedKeys(content.skippedKeys),
    withdrawalReason: status === 'cancelled' ? content.withdrawalReason : undefined,
    answeredBy: content.answeredBy,
  });
  if (!card.items.length) return;
  return { kind: card.kind, canFollowUp: card.canFollowUp, requestId: typeof content.requestId === 'string' ? content.requestId.trim() : undefined, pending: status === 'pending',
    answered: card.answeredCount, reason: card.withdrawalReason, responder: card.answeredBy,
    items: card.items.map(item => ({ key: item.key, definition: item.question, label: item.question.question, status: item.status, answers: item.answerItems })) };
}

function callTranscript(record) {
  const handoffs = new Map(record.handoffs.map(task => [task.inputId, task]));
  const lines = [];
  for (const turn of record.turns) {
    const handoff = handoffs.get(turn.id);
    const status = handoff?.state || (turn.role === 'user' && turn.failed ? 'send-failed' : undefined);
    if (turn.text.trim() || handoff) lines.push({ role: turn.role, text: turn.text, status });
    handoffs.delete(turn.id);
  }
  for (const task of handoffs.values()) lines.push({ role: 'user', text: task.text, status: task.state });
  if (!lines.length) return undefined;
  return { startedAt: record.startedAt, endedAt: record.endedAt, lines };
}

export function messageTimestamp(value) {
  if (typeof value !== 'number' && typeof value !== 'string') return undefined;
  const date = new Date(value);
  return Number.isFinite(date.getTime()) ? date.toISOString() : undefined;
}

const safeTrim = (value) => (typeof value === 'string' ? value.trim() : '');

// Matches official apps/mobile messageNormalize.ts readSessionOrigin + MessageRenderer.tsx isCompanionTaskLetterOrigin.
function readSessionOrigin(row) {
  const meta = row?.agentMeta;
  const origin = meta?.origin;
  if (!origin || typeof origin !== 'object' || Array.isArray(origin)) return undefined;
  if (origin.kind !== 'session') return undefined;
  if (origin.groupRequest || origin.groupThread) return undefined;
  if (meta.sourcePlugin || meta.imSource || meta.hookSource || meta.orcaCard || row.systemCardType) return undefined;
  const senderSessionId = safeTrim(origin.senderSessionId);
  const senderMessageClientId = safeTrim(origin.senderMessageClientId);
  const senderSessionTitle = safeTrim(origin.senderSessionTitle);
  const senderBotId = safeTrim(origin.senderBotId);
  const senderBotName = senderBotId ? (safeTrim(origin.senderBotName) || senderBotId) : safeTrim(origin.senderBotName);
  return {
    ...(senderSessionId ? { senderSessionId } : {}),
    ...(senderMessageClientId ? { senderMessageClientId } : {}),
    ...(senderSessionTitle ? { senderSessionTitle } : {}),
    ...(senderBotName ? { senderBotName } : {}),
  };
}

function isSendToSessionTool(toolName, input) {
  if (typeof toolName !== 'string') return false;
  const lower = toolName.trim().toLowerCase();
  if (/(?:^|[:_./-])send_to_session$/.test(lower)) return true;
  if (!/(?:^|[:_./-])(?:call_tool|run_tool)$/.test(lower)) return false;
  const parsed = parseJsonValue(input);
  if (!parsed || typeof parsed !== 'object') return false;
  const innerName = safeTrim(parsed.name || parsed.tool).toLowerCase();
  if (innerName === 'send_to_session') return true;
  // Antigravity catalog transport forwards call_tool through run_tool({ name: 'call_tool', arguments: { name: 'send_to_session', ... } }).
  if (innerName === 'call_tool' || innerName === 'run_tool') {
    const nested = parseJsonValue(parsed.arguments ?? parsed.args);
    if (nested && typeof nested === 'object' && safeTrim(nested.name || nested.tool).toLowerCase() === 'send_to_session') {
      return true;
    }
  }
  return false;
}

function readSendToSessionReceipt(value, depth = 0) {
  if (value == null || depth > 6) return null;
  if (typeof value === 'string') {
    const trimmed = value.trim();
    if (!trimmed) return null;
    try {
      const parsed = JSON.parse(trimmed);
      if (parsed && typeof parsed === 'object') return readSendToSessionReceipt(parsed, depth + 1);
    } catch {
      if (!trimmed.includes('\n')) return null;
      for (const line of trimmed.split('\n')) {
        const candidate = line.trim();
        if (!candidate.startsWith('{')) continue;
        try {
          const found = readSendToSessionReceipt(JSON.parse(candidate), depth + 1);
          if (found) return found;
        } catch { /* Ignore non-JSON lines. */ }
      }
    }
    return null;
  }
  if (Array.isArray(value)) {
    for (const part of value) {
      const found = readSendToSessionReceipt(part?.text ?? part, depth + 1);
      if (found) return found;
    }
    return null;
  }
  if (typeof value === 'object') {
    if (value.ok === true && (safeTrim(value.target_session_id) || safeTrim(value.task_link))) {
      return value;
    }
    for (const key of ['content', 'result', 'output', 'text', 'data', 'structuredContent']) {
      if (value[key] !== undefined) {
        const found = readSendToSessionReceipt(value[key], depth + 1);
        if (found) return found;
      }
    }
  }
  return null;
}

export function sanitizeSvgMarkup(raw) {
  if (typeof raw !== 'string') return '';
  const trimmed = raw.trim();
  const start = trimmed.search(/<svg\b/i);
  const end = trimmed.search(/<\/svg\s*>/i);
  if (start < 0 || end < 0 || end <= start) return '';
  let xml = trimmed.slice(start, end + trimmed.slice(end).indexOf('>') + 1);
  xml = xml
    .replace(/<script\b[\s\S]*?<\/script\s*>/gi, '')
    .replace(/<foreignObject\b[\s\S]*?<\/foreignObject\s*>/gi, '')
    .replace(/\s+on[a-z]+\s*=\s*(?:"[^"]*"|'[^']*'|[^\s>]+)/gi, '')
    .replace(/(?:href|xlink:href)\s*=\s*(?:"\s*javascript:[^"]*"|'\s*javascript:[^']*')/gi, '');
  if (!/\bxmlns\s*=/i.test(xml.slice(0, xml.indexOf('>') + 1))) {
    xml = xml.replace(/<svg\b/i, '<svg xmlns="http://www.w3.org/2000/svg"');
  }
  return xml;
}

export function svgAspectRatio(xml) {
  if (typeof xml !== 'string') return 1.6;
  const openTag = xml.slice(0, xml.indexOf('>') + 1);
  const vb = /viewBox\s*=\s*["']\s*[-+\d.]+[\s,]+[-+\d.]+[\s,]+([\d.]+)[\s,]+([\d.]+)\s*["']/i.exec(openTag);
  if (vb) {
    const w = parseFloat(vb[1]), h = parseFloat(vb[2]);
    if (Number.isFinite(w) && Number.isFinite(h) && w > 0 && h > 0) {
      return Math.max(0.45, Math.min(3.2, w / h));
    }
  }
  const wm = /\bwidth\s*=\s*["']\s*([\d.]+)/i.exec(openTag);
  const hm = /\bheight\s*=\s*["']\s*([\d.]+)/i.exec(openTag);
  if (wm && hm) {
    const w = parseFloat(wm[1]), h = parseFloat(hm[1]);
    if (Number.isFinite(w) && Number.isFinite(h) && w > 0 && h > 0) {
      return Math.max(0.45, Math.min(3.2, w / h));
    }
  }
  return 1.6;
}

export function isRenderableSvg(raw) {
  return !!sanitizeSvgMarkup(raw);
}

const SAFETY_REFUSAL_PATTERNS = [
  /flagged for possible cybersecurity risk/i,
  /provider-safety-refusal/i,
  /PROVIDER_SAFETY_REFUSAL/,
  /blocked by (?:the )?(?:model )?provider(?:'s)? safety policy/i,
  /content safety polic(?:y|ies)|safety policy violation/i,
  /violates? (?:our )?usage polic(?:y|ies)/i,
];

export function isSafetyRefusalError(value) {
  if (!value) return false;
  if (typeof value === 'object') {
    if (value.errorReason === 'provider-safety-refusal' || value.reason === 'provider-safety-refusal' || value.code === 'PROVIDER_SAFETY_REFUSAL') {
      return true;
    }
    const text = [value.message, value.title, value.detail, value.remoteMessage].filter(v => typeof v === 'string').join(' ');
    return SAFETY_REFUSAL_PATTERNS.some(re => re.test(text));
  }
  return typeof value === 'string' && SAFETY_REFUSAL_PATTERNS.some(re => re.test(value));
}

export function hasTrailingSafetyRefusal(history) {
  if (!Array.isArray(history) || !history.length) return false;
  for (let i = history.length - 1; i >= 0; i--) {
    const row = history[i];
    if (!row) continue;
    if (row.role === 'error') return isSafetyRefusalError(row);
    if (row.role === 'user' && row.realUser !== false && !row.continuation) return false;
    if (row.role === 'assistant' && !row.streaming && !row.failedSampling && (row.messageText || row.title || '').trim()) {
      return false;
    }
  }
  return false;
}

function parseJsonValue(value) {
  if (value && typeof value === 'object') return value;
  if (typeof value !== 'string') return null;
  const trimmed = value.trim();
  if (!trimmed) return null;
  try { return JSON.parse(trimmed); } catch { return null; }
}

export function memoryReceiptsFromTool(toolName, input, rawResult) {
  if (typeof toolName !== 'string') return [];
  const lower = toolName.toLowerCase();
  const parsedInput = parseJsonValue(input) || {};
  let op = '';
  let args = parsedInput;
  if (/(?:^|[:_.])memory_read$/.test(lower)) op = 'read';
  else if (/(?:^|[:_.])memory_write$/.test(lower)) op = 'write';
  else if (/(?:cindy_memory|memory).*(?:call_tool|run_tool)$/.test(lower)) {
    let name = String(parsedInput.name || '').toLowerCase();
    args = parseJsonValue(parsedInput.arguments ?? parsedInput.args) || {};
    if (name === 'call_tool' || name === 'run_tool') {
      name = String(args.name || '').toLowerCase();
      args = parseJsonValue(args.arguments ?? args.args) || {};
    }
    if (name === 'memory_read') op = 'read';
    else if (name === 'memory_write') op = 'write';
  }
  if (!op) return [];
  let parsed = parseJsonValue(rawResult);
  if (Array.isArray(parsed)) {
    for (const part of parsed) {
      const inner = parseJsonValue(part?.text ?? part);
      if (inner) { parsed = inner; break; }
    }
  }
  if (parsed?.ok === false) return [];
  const data = parsed?.data && typeof parsed.data === 'object' ? parsed.data : parsed;
  const filename = safeTrim(data?.filename || args?.filename || (args?.type && args?.name ? `${args.type}_${args.name}.md` : ''));
  if (!filename) return [];
  const title = safeTrim(data?.frontmatter?.title || data?.title || args?.title || filename.replace(/\.md$/i, ''));
  const rawScope = safeTrim(data?.scope || args?.scope || (args?.type === 'user' ? 'user' : ''));
  const scope = rawScope === 'user' || rawScope === 'project' ? rawScope : undefined;
  return [{
    action: op,
    filename,
    title: title || filename,
    ...(scope ? { scope } : {}),
  }];
}

export function attachMemoryReceipts(rawHistory, visibleRows) {
  if (!Array.isArray(rawHistory) || !rawHistory.length || !Array.isArray(visibleRows) || !visibleRows.length) {
    return visibleRows;
  }
  const toolByKey = new Map();
  for (const row of rawHistory) {
    if (row?.role === 'tool_use' && row.toolKey) toolByKey.set(row.toolKey, row);
  }
  const receiptsByReplyId = new Map();
  let turnReceipts = [];
  let lastReplyId = '';
  const flush = () => {
    if (turnReceipts.length && lastReplyId) {
      const dedup = new Map();
      for (const item of turnReceipts) {
        const key = `${item.action}:${item.scope || ''}:${item.filename}`;
        dedup.set(key, item);
      }
      receiptsByReplyId.set(lastReplyId, [...dedup.values()]);
    }
    turnReceipts = [];
    lastReplyId = '';
  };
  for (const row of rawHistory) {
    if (!row) continue;
    if (row.role === 'user' && !row.systemCard && !row.botLetter && !row.steer) {
      flush();
      continue;
    }
    if (row.role === 'tool_result' && row.toolKey) {
      const call = toolByKey.get(row.toolKey);
      if (call) {
        const items = memoryReceiptsFromTool(call.title, call.workInput, row.memoryReceiptRaw ?? row.title);
        if (items.length) turnReceipts.push(...items);
      }
    }
    if (row.role === 'assistant' && !row.systemCard && !row.voiceCall && (row.messageText || row.title || '').trim()) {
      lastReplyId = row.id;
      if (row.turnCompleted) flush();
    }
  }
  flush();
  if (!receiptsByReplyId.size) return visibleRows;
  return visibleRows.map(row => {
    if (!row || row.role !== 'assistant') return row;
    const receipts = receiptsByReplyId.get(row.id);
    return receipts?.length ? { ...row, memoryReceipts: receipts } : row;
  });
}

function normalizeDeepLinkScheme(url) {
  if (typeof url !== 'string') return '';
  return /^cindycn:\/\//i.test(url) ? 'cindy://' + url.slice('cindycn://'.length) : url;
}

export function parseSessionLinkTarget(url) {
  return parseSessionDeepLinkUrl(normalizeDeepLinkScheme(url));
}

export function attachSessionLinkTitles(visibleRows, tasks = [], companions = []) {
  if (!Array.isArray(visibleRows) || !visibleRows.length) return visibleRows;
  let hasAny = false;
  for (const row of visibleRows) {
    const text = row?.messageText ?? row?.title;
    if (typeof text === 'string' && text.includes('://session/')) { hasAny = true; break; }
  }
  if (!hasAny) return visibleRows;
  const titleById = new Map();
  for (const task of tasks || []) {
    if (task?.id && task?.title && !titleById.has(task.id)) titleById.set(task.id, task.title);
  }
  for (const buddy of companions || []) {
    if (buddy?.sessionId && buddy?.title && !titleById.has(buddy.sessionId)) titleById.set(buddy.sessionId, buddy.title);
  }
  if (!titleById.size) return visibleRows;
  let changed = false;
  const next = visibleRows.map(row => {
    const text = row?.messageText ?? row?.title;
    if (typeof text !== 'string' || !text.includes('://session/')) return row;
    const normalized = text.includes('cindycn://session/') ? text.replace(/cindycn:\/\/session\//gi, 'cindy://session/') : text;
    const ids = extractSessionLinkIds(normalized);
    if (!ids.length) return row;
    const map = {};
    let count = 0;
    for (const id of ids) {
      const title = titleById.get(id);
      if (title) { map[id] = title; count++; }
    }
    if (!count) return row;
    changed = true;
    return { ...row, sessionLinkTitles: map };
  });
  return changed ? next : visibleRows;
}

export function startedTaskFromTool(toolName, input, content) {
  const lower = typeof toolName === 'string' ? toolName.trim().toLowerCase() : '';
  const isGatewayWrapper = /(?:^|[:_./-])(?:call_tool|run_tool)$/.test(lower);
  const direct = isSendToSessionTool(toolName, input);
  const receipt = readSendToSessionReceipt(content);
  if (!receipt) return null;
  // Accept explicit send_to_session calls, or gateway/projected calls whose host receipt carries wake_kind.
  if (!direct && !((isGatewayWrapper || !lower) && typeof receipt.wake_kind === 'string')) return null;
  const rawLink = safeTrim(receipt.task_link);
  const parsedLink = rawLink ? parseSessionLinkTarget(rawLink) : null;
  const targetId = safeTrim(receipt.target_session_id);
  const sessionId = parsedLink ? rawLink : targetId;
  if (!sessionId) return null;
  const title = safeTrim(receipt.target_title) || null;
  return {
    sessionId,
    title,
    created: receipt.wake_kind === 'created' || receipt.wake_kind === 'provisioning',
  };
}

function resolveStartedTaskStatus(liveTask) {
  if (!liveTask) return '';
  if (liveTask.interrupted || liveTask.rightStatus === 'error') return 'error';
  if (liveTask.rightStatus === 'awaiting') return 'needs-action';
  if (liveTask.running || liveTask.rightStatus === 'running') return 'running';
  return 'idle';
}

function firstLinePreview(text) {
  if (typeof text !== 'string') return '';
  for (const line of text.split(/\r?\n/)) {
    const trimmed = line.trim();
    if (trimmed) return trimmed.slice(0, 140);
  }
  return '';
}

function resolveSenderTitle(origin, companions, tasks) {
  const sid = origin?.senderSessionId || '';
  if (sid && Array.isArray(companions)) {
    const buddy = companions.find(c => c && !c.group && c.sessionId === sid);
    if (buddy?.title) return buddy.title;
  }
  if (sid && Array.isArray(tasks)) {
    const task = tasks.find(t => t && t.id === sid && t.title);
    if (task?.title) return task.title;
  }
  return origin?.senderBotName || origin?.senderSessionTitle || '未命名任务';
}

function resolveStartedTaskItem(item, companions, tasks) {
  const parsed = parseSessionLinkTarget(item.sessionId);
  const colonIdx = !parsed && typeof item.sessionId === 'string' ? item.sessionId.indexOf('::') : -1;
  const lookupId = parsed?.sessionId || (colonIdx > 0 ? item.sessionId.slice(colonIdx + 2) : item.sessionId);
  const buddy = companions.find(c => c && !c.group && c.sessionId === lookupId);
  const liveTask = tasks.find(t => t && t.id === lookupId);
  const status = resolveStartedTaskStatus(liveTask);
  return {
    sessionId: item.sessionId,
    title: buddy?.title || liveTask?.title || item.title || '未命名任务',
    created: item.created,
    ...(status ? { status } : {}),
  };
}

function flattenRawHistory(rawHistory) {
  const out = [];
  for (const row of rawHistory || []) {
    if (!row) continue;
    if (row.rangeKey && Array.isArray(row.rangeRows) && row.rangeRows.length) {
      out.push(...row.rangeRows);
    } else {
      out.push(row);
    }
  }
  return out;
}

export function enrichCompanionRows(rawHistory, visibleRows, options = {}) {
  const showReplyTargets = options.showReplyTargets === true;
  const companions = Array.isArray(options.companions) ? options.companions : [];
  const tasks = Array.isArray(options.tasks) ? options.tasks : [];
  const ownerName = options.ownerName || '你';

  // Deduplicate standalone V1 delegation-result cards already attached to a sealed reply.
  const attachedResultKeys = new Set();
  for (const row of visibleRows || []) {
    if (row?.role === 'assistant' && row.turnCompleted && (row.messageText || row.title || '').trim() && Array.isArray(row.botTaskResults)) {
      for (const card of row.botTaskResults) {
        if (card?.resultKey) attachedResultKeys.add(card.resultKey);
      }
    }
  }
  const filteredVisible = attachedResultKeys.size
    ? visibleRows.filter(row => !(row?.role === 'companion_task' && row.companionTask?.kind === 'delegation-result' && row.companionTask.resultKey && attachedResultKeys.has(row.companionTask.resultKey)))
    : visibleRows;

  // Map every visible row ID and map folded work children back to their enclosing visible work row.
  const visibleIds = new Set();
  const visibleAssistantIds = new Set();
  const workOwnerByChildId = new Map();
  for (const row of filteredVisible || []) {
    if (!row?.id) continue;
    visibleIds.add(row.id);
    if (row.role === 'assistant' && !row.systemCard && !row.voiceCall && !row.companionTask && (row.messageText || row.title || '').trim()) {
      visibleAssistantIds.add(row.id);
    }
    if (row.role === 'work' && Array.isArray(row.searchChildren)) {
      for (const child of row.searchChildren) {
        if (child?.id) workOwnerByChildId.set(child.id, row.id);
      }
    }
  }

  // Index send_to_session receipts per turn from rawHistory so companion replies show started/handed tasks,
  // and emit standalone cards when a turn dispatched tasks without a visible text reply yet.
  const startedByReplyId = new Map();
  const standaloneAfterId = new Map();
  const flatRaw = flattenRawHistory(rawHistory);
  if (flatRaw.length) {
    const toolByKey = new Map();
    for (const row of flatRaw) {
      if (row?.role === 'tool_use' && row.toolKey) {
        toolByKey.set(row.toolKey, row);
      }
    }
    const turnTasks = new Map();
    let lastVisibleReplyId = '';
    let lastVisibleAnchorId = '';
    let firstTurnKey = '';
    let lastTurnTs = '';
    let lastToolUse = null;
    const recordTask = (started) => {
      if (!started) return;
      const prev = turnTasks.get(started.sessionId);
      turnTasks.set(started.sessionId, prev ? {
        ...started,
        created: started.created || prev.created,
        title: started.title || prev.title,
      } : started);
    };
    const flushTurn = () => {
      if (turnTasks.size) {
        const list = [...turnTasks.values()];
        if (lastVisibleReplyId) {
          const existing = startedByReplyId.get(lastVisibleReplyId) || [];
          const merged = new Map(existing.map(t => [t.sessionId, t]));
          for (const t of list) {
            const prev = merged.get(t.sessionId);
            merged.set(t.sessionId, prev ? { ...t, created: t.created || prev.created, title: t.title || prev.title } : t);
          }
          startedByReplyId.set(lastVisibleReplyId, [...merged.values()]);
        } else {
          const anchor = lastVisibleAnchorId || '__tail__';
          const resolvedTasks = list.map(item => resolveStartedTaskItem(item, companions, tasks));
          const bucket = standaloneAfterId.get(anchor) || [];
          bucket.push({
            id: 'started-tasks:' + (firstTurnKey || anchor) + ':' + bucket.length,
            role: 'bot_started_tasks',
            title: '',
            createdAt: lastTurnTs || '',
            botStartedTasks: resolvedTasks,
          });
          standaloneAfterId.set(anchor, bucket);
        }
      }
      turnTasks.clear();
      lastVisibleReplyId = '';
      lastVisibleAnchorId = '';
      firstTurnKey = '';
      lastTurnTs = '';
      lastToolUse = null;
    };
    for (const row of flatRaw) {
      if (!row) continue;
      if (row.role === 'user' && !row.systemCard && !row.botLetter && !row.steer && !row.continuation) {
        flushTurn();
        if (row.id && visibleIds.has(row.id)) lastVisibleAnchorId = row.id;
        continue;
      }
      if (!firstTurnKey && row.id) firstTurnKey = row.clientId || row.id;
      if (row.createdAt) lastTurnTs = row.createdAt;
      if (row.id && visibleIds.has(row.id)) lastVisibleAnchorId = row.id;
      else if (row.id && workOwnerByChildId.has(row.id)) lastVisibleAnchorId = workOwnerByChildId.get(row.id);

      if (row.role === 'tool_use') {
        lastToolUse = row;
      } else if (row.role === 'tool_result') {
        const call = (row.toolKey && toolByKey.get(row.toolKey)) || lastToolUse;
        const started = startedTaskFromTool(call?.title || '', call?.workInput, row.sendToSessionReceipt ?? row.title);
        recordTask(started);
        lastToolUse = null;
      }
      if (row.role === 'assistant' && !row.systemCard && !row.voiceCall && !row.companionTask && (row.messageText || row.title || '').trim()) {
        if (visibleAssistantIds.has(row.id)) lastVisibleReplyId = row.id;
        if (row.turnCompleted) flushTurn();
      }
    }
    flushTurn();
  }

  // Index owner-typed messages by clientId/id and track the last assistant reply per replyToClientId.
  const ownerByClientId = new Map();
  const lastReplyForTarget = new Map();
  if (showReplyTargets) {
    for (const row of filteredVisible) {
      if (!row) continue;
      if (row.role === 'user' && row.realUser !== false && !row.botLetter && !row.systemCard) {
        const cid = row.clientId || row.id;
        if (cid) ownerByClientId.set(cid, row);
      } else if (row.role === 'assistant' && row.replyToClientId && (row.messageText || row.title || '').trim()) {
        lastReplyForTarget.set(row.replyToClientId, row.clientId || row.id);
      }
    }
  }

  const output = [];
  for (const row of filteredVisible) {
    if (!row) continue;
    let next = row;
    if (row.botLetter && row.sessionOrigin) {
      const senderTitle = resolveSenderTitle(row.sessionOrigin, companions, tasks);
      const preview = firstLinePreview(row.messageText ?? row.title ?? '');
      next = {
        ...next,
        botLetterSender: senderTitle,
        botLetterPreview: preview,
      };
    }
    if (row.role === 'companion_task' && row.companionTask?.childSessionId) {
      const liveTask = tasks.find(t => t && t.id === row.companionTask.childSessionId);
      if (liveTask) {
        const liveStatus = resolveStartedTaskStatus(liveTask);
        next = {
          ...next,
          title: liveTask.title || next.title,
          companionTask: {
            ...row.companionTask,
            title: liveTask.title || row.companionTask.title,
            ...(liveStatus && row.companionTask.kind === 'delegation-request' ? { status: liveStatus } : {}),
          },
        };
      }
    }
    if (row.role === 'assistant') {
      const started = startedByReplyId.get(row.id);
      if (started?.length) {
        const resolvedTasks = started.map(item => resolveStartedTaskItem(item, companions, tasks));
        next = { ...next, botStartedTasks: resolvedTasks };
      }
      if (showReplyTargets && row.replyToClientId) {
        const cid = row.clientId || row.id;
        const target = ownerByClientId.get(row.replyToClientId);
        if (target && lastReplyForTarget.get(row.replyToClientId) === cid) {
          const excerpt = firstLinePreview(target.messageText ?? target.title ?? '');
          if (excerpt) {
            next = {
              ...next,
              replyTarget: {
                clientId: target.clientId || target.id,
                excerpt,
                authorName: ownerName,
              },
            };
          }
        }
      }
    }
    output.push(next);
    const trailingCards = standaloneAfterId.get(row.id);
    if (trailingCards?.length) output.push(...trailingCards);
  }
  const tailCards = standaloneAfterId.get('__tail__');
  if (tailCards?.length) output.push(...tailCards);
  return output;
}

function messageMetadata(row, content, text, hasMedia) {
  if (row.role !== 'user' && row.role !== 'assistant') return {};
  const meta = row.agentMeta || {};
  const assistant = row.role === 'assistant';
  const sessionOrigin = !assistant ? readSessionOrigin(row) : undefined;
  const botLetter = !assistant && !!sessionOrigin;
  const replyToClientId = assistant && typeof meta.replyToClientId === 'string' && meta.replyToClientId.trim()
    ? meta.replyToClientId.trim()
    : undefined;
  const boundary = !assistant && !meta.parentUuid;
  const eligible = !row.systemCardType && !meta.parentUuid && !meta.autoResume && !meta.failedSamplingAttempt && !isAnsweredAsyncQuestionClientId(row.clientId) &&
    !meta.isStreaming && !meta.streaming && !content?.isStreaming && !content?.streaming && !botLetter &&
    (assistant ? !!text.trim() : (!!text.trim() || hasMedia) && !isSyntheticTriggerText(text));
  const streaming = assistant && !!(meta.isStreaming || meta.streaming || content?.isStreaming || content?.streaming);
  const fields = {
    ...(streaming ? { streaming } : {}),
    ...(botLetter ? { botLetter: true, sessionOrigin } : {}),
    ...(replyToClientId ? { replyToClientId } : {}),
    quote: readChatReplyQuote(content?.replyQuote) || undefined,
    createdAt: messageTimestamp(row.createdAt),
    boundary,
    eligible,
  };
  if (!assistant || !eligible) return fields;
  const total = resolveSessionTotalMoney({ totalMoney: meta.userTurnCost, totalCostUsd: meta.userTurnCostUsd });
  const money = total || resolveSessionTotalMoney({ totalMoney: meta.turnCost, totalCostUsd: meta.turnCostUsd });
  let parts;
  if (money) {
    const estimate = total ? meta.userTurnCostIsEstimate : meta.turnCostIsEstimate;
    const projected = estimate ? { ...money, approximate: true, kind: 'value-estimate' } : money;
    const { conversation, additional } = messageCostParts(projected, meta.turnUsageDetails);
    parts = [...conversation, ...additional].map(({ amount, currency, kind }) => {
      const symbol = currency === 'USD' ? '$' : '¥';
      const value = amount >= 1000 ? (amount / 1000).toFixed(1) + 'k' : amount >= 10 ? String(Math.round(amount)) :
        amount >= 0.01 ? amount.toFixed(2) : amount >= 0.001 ? amount.toFixed(3) : '0.001';
      return { value: (amount < 0.001 ? '<' : '') + symbol + value, estimated: kind === 'value-estimate' };
    });
  }
  const tokens = meta.turnUsageDetails?.totalTokens;
  const hasTokens = Number.isFinite(tokens) && tokens > 0;
  return { ...fields, sealed: meta.turnCompleted === true || !!money || hasTokens,
    usage: parts?.length ? parts : hasTokens ? [{ value: formatCompactTokens(tokens) + ' tokens', estimated: false }] : undefined };
}

export function messageActionRows(history, running, forkAllowed, editAllowed = false, pendingQuestions, originId) {
  const rows = history.filter(row => hasMessageContent(row) && (row.id === originId || !row.questionHistory?.pending ||
    (pendingQuestions && !pendingQuestions.has(row.questionHistory.requestId))));
  const finals = new Set();
  let last, latestUser, sealed = false;
  let lastUserBoundaryIndex = -1;
  for (let i = 0; i < rows.length; i++) {
    const row = rows[i];
    if (row.boundary ?? row.role === 'user') {
      if (last && !sealed) finals.add(last);
      last = undefined;
      sealed = false;
      lastUserBoundaryIndex = i;
    }
    if (row.role === 'user' && row.boundary !== false && row.realUser !== false) latestUser = row;
    if (row.role === 'assistant' && !row.voiceCall && !row.streaming && (row.eligible ?? !!row.title)) {
      last = row;
      if (row.sealed) { finals.add(row); sealed = true; }
    }
  }
  if (!running && last && !sealed) finals.add(last);
  // PR #17399: suppress tail action bars while streaming/active turn is running to match desktop.
  if (running) {
    for (let i = Math.max(0, lastUserBoundaryIndex + 1); i < rows.length; i++) {
      if (rows[i].role === 'assistant') finals.delete(rows[i]);
    }
  }
  let priorUser = false;
  let earlierUser = false;
  return rows.map(row => {
    const user = row.role === 'user' && row.eligible !== false;
    const actions = user || finals.has(row);
    const forkable = actions && !!row.clientId && forkAllowed && (!user || priorUser);
    const rewindable = user && !!row.clientId && row.realUser !== false && earlierUser;
    if (row.boundary ?? user) {
      priorUser = true;
      if (row.realUser !== false) earlierUser = true;
    }
    const editPlacement = user && row === latestUser && row.clientId && editAllowed && row.editSource ?
      (running ? 'menu' : 'inline') : undefined;
    return actions ? { ...row, actions: true, rewindable, forkable, editPlacement } : row;
  });
}

export function taskPage(rows, task, viewer = {}) {
  const page = [];
  const seen = new Set();
  for (const row of rows) {
    if (!row?.id || row.sessionId !== task || seen.has(row.id)) continue;
    seen.add(row.id);
    const call = row.role === 'assistant' && readVoiceCallRecord(row.agentMeta?.voiceCall);
    if (call) {
      const voiceCall = callTranscript(call);
      page.push({ id: row.id, clientId: row.clientId || '', role: row.role, title: '', createdAt: messageTimestamp(row.createdAt ?? call.startedAt),
        ...(voiceCall ? { voiceCall } : {}) });
      continue;
    }
    if (row.role === 'assistant' && row.agentMeta?.botCollaboration) {
      const collab = readBotCollaborationMeta(row.agentMeta.botCollaboration);
      if (collab && (collab.role === 'delegation-request' || collab.role === 'delegation-result' || collab.role === 'interjection')) {
        const res = collab.result;
        const cardTitle = safeTrim(res?.title) || firstLinePreview(collab.objective) || '后台任务';
        page.push({
          id: row.id,
          clientId: row.clientId || '',
          role: 'companion_task',
          createdAt: messageTimestamp(row.createdAt),
          title: cardTitle,
          companionTask: {
            kind: collab.role,
            delegationId: collab.delegationId,
            childSessionId: collab.childSessionId || '',
            parentSessionId: collab.parentSessionId || '',
            title: cardTitle,
            objective: collab.objective || '',
            status: res?.status || '',
            text: res?.text || '',
            error: res?.error || '',
            artifacts: Array.isArray(res?.artifacts) ? res.artifacts.map(a => a.absolutePath).filter(Boolean) : [],
            interjectionPreview: collab.interjectionPreview || '',
            resultKey: res ? botTaskResultKey(collab) : '',
          },
        });
        continue;
      }
    }
    if (row.role === 'ask_user' || (row.role === 'user' && isAnsweredAsyncQuestionClientId(row.clientId))) {
      const receipt = row.role === 'ask_user' ? questionReceipt(decode(row.content)) : undefined;
      page.push({ id: row.id, clientId: row.clientId || '', role: row.role, createdAt: messageTimestamp(row.createdAt),
        title: receipt ? receipt.items.flatMap(item => [item.label, ...item.answers]).join('\n') : '',
        ...(receipt ? { questionHistory: receipt } : {}) });
      continue;
    }
    if (row.role === 'error') {
      const parsed = decode(row.content);
      const rawError = typeof parsed?.message === 'string' ? parsed.message : body(row.content);
      const errorReason = typeof parsed?.reason === 'string' && parsed.reason.trim() ? parsed.reason.trim() : undefined;
      page.push({ id: row.id, clientId: row.clientId || '', role: 'error', createdAt: messageTimestamp(row.createdAt),
        title: rawError || 'error', rawError: rawError || '', ...(errorReason ? { errorReason } : {}) });
      continue;
    }
    let title, detail;
    const content = decode(row.content);
    const compactedToolResult = row.role === 'tool_result' ? parseToolResultCompactionMarker(content) : null;
    if (row.role === 'permission' || row.role === 'tool_use' || row.role === 'tool_result') {
      const data = content;
      if (row.role === 'permission') title = data?.title || data?.toolName || '操作审批';
      if (row.role === 'tool_use') {
        title = data?.toolName || data?.name || row.toolName || '调用';
        detail = [data?.input?.description, data?.input?.command, data?.input?.file_path, data?.input?.path]
          .filter(v => typeof v === 'string' && v).join('\n').slice(0, 8192);
      }
      if (row.role === 'tool_result') {
        title = compactedToolResult
          ? `完整工具输出已释放（原始大小 ${formatToolResultCompactionBytes(compactedToolResult.originalBytes)}）`
          : body(data) || body(data?.content) || (typeof data?.result === 'string' && data.result) || data?.output
            || (typeof data?.preview === 'string' && data.preview) || '工具已返回';
      }
    }
    const toolKey = row.toolUseId || content?.toolUseId || content?.tool_use_id || content?.id;
    const planSource = row.role === 'tool_use' && isAgentPlanToolName(title) ? {
      role: 'tool_use', toolUseId: toolKey, toolName: title, toolInput: row.toolInput ?? content?.input,
      clientId: row.clientId || row.id, createdAt: messageTimestamp(row.createdAt),
      parentToolUseId: row.parentToolUseId ?? row.agentMeta?.parentToolUseId ?? row.agentMeta?.parent_tool_use_id,
      agentMeta: row.agentMeta?.parentUuid ? { parentUuid: row.agentMeta.parentUuid } : undefined,
      terminalPlanSnapshot: row.terminalPlanSnapshot ?? content?.terminalPlanSnapshot,
      turnCompleted: row.turnCompleted ?? content?.turnCompleted,
    } : undefined;
    const media = [];
    for (const kind of ['images', 'files']) {
      for (const file of Array.isArray(content?.[kind]) ? content[kind] : []) {
        if (!file || typeof file !== 'object') continue;
        const image = kind === 'images';
        const mime = file.mimeType || file.type || (image ? 'image/png' : '');
        const path = (image ? file.url || file.path : file.path || file.url) || (image && file.base64 ? 'data:' + mime + ';base64,' + file.base64 : '');
        if (image && !path) continue;
        const previewPath = historyFileReference(path, task, viewer);
        media.push({ image, ...(file.annotated === true ? { annotated:true } : {}), ...(previewPath ? { previewPath } : {}), ...(file.sha256 ? { sha256: file.sha256 } : {}), path: typeof path === 'string' ? path : '', name: (image ? file.originalName || file.name : file.name || file.originalName) || (image ? '图片' : '文件'),
          size: Number(file.size) || 0, mimeType: mime });
      }
    }
    const text = body(row.content);
    const messageText = row.role === 'user' && isAsyncQuestionReplyClientId(row.clientId) ? asyncQuestionReplyDisplayText(text) : text;
    const editContent = typeof row.content === 'string' && (content === null || typeof content !== 'object') ? row.content : content;
    const sessionOrigin = row.role === 'user' ? readSessionOrigin(row) : undefined;
    const realUser = row.role === 'user' && !sessionOrigin && !row.agentMeta?.autoResume && !row.systemCardType &&
      !row.agentMeta?.parentUuid && !isAnsweredAsyncQuestionClientId(row.clientId) && !isSyntheticTriggerText(messageText);
    const source = realUser ? editSource(editContent, media) : undefined;
    if (source && source.text === (media.length ? content?.text || '' : messageText)) delete source.text;
    const emptyText = !row.systemCardType && !row.toolName && !media.length &&
      ((row.role === 'assistant' && emptyTextContent(row.content)) || (row.role === 'thinking' && emptyTextContent(content)));
    const automationOrigin = row.role === 'user' ? readAutomationOrigin(row) : undefined;
    const questionImages = row.role === 'tool_result' ? questionToolImageRefs(row.content) : undefined;
    const sendToSessionReceipt = row.role === 'tool_result' ? readSendToSessionReceipt(row.content) : null;
    const memoryReceiptRaw = row.role === 'tool_result' ? (typeof row.content === 'string' ? row.content : JSON.stringify(row.content ?? '')) : '';
    const scheduledPrompt = row.role === 'user' && !row.systemCardType && (
      row.agentMeta?.source === 'scheduler' || row.agentMeta?.scheduledTrigger === true || !!row.agentMeta?.scheduleId || /^\[Schedule\]/i.test(messageText.trim())
    );
    const scheduledPreview = scheduledPrompt
      ? firstLinePreview(messageText.replace(/^\[Schedule\]\s*/i, '')) || '定时任务触发'
      : '';
    const errorReason = row.role === 'error'
      ? (safeTrim(content?.reason || row.agentMeta?.errorReason || '') || (isSafetyRefusalError(content?.message || messageText) ? 'provider-safety-refusal' : ''))
      : '';
    const toolMedia = [];
    if (row.role === 'tool_result') {
      const rawToolText = typeof row.content === 'string'
        ? row.content
        : (typeof content?.content === 'string' ? content.content
          : typeof content?.text === 'string' ? content.text
          : typeof content?.result === 'string' ? content.result
          : JSON.stringify(row.content ?? ''));
      const seenUrls = new Set();
      const pushToolMedia = (entry) => {
        if (!entry?.path || seenUrls.has(entry.path)) return;
        seenUrls.add(entry.path);
        toolMedia.push(entry);
      };
      for (const item of extractPayloadToolResultMedia(rawToolText)) {
        const defaultTitle = item.kind === 'image' ? '图片' : item.kind === 'video' ? '视频' : '音频';
        const name = item.title || pathDisplayName(item.url.split(/[?#]/, 1)[0]) || defaultTitle;
        pushToolMedia({
          image: item.kind === 'image',
          category: item.kind,
          path: item.url,
          name,
          mimeType: item.kind === 'image' ? guessImageMime(item.url, name) : item.kind === 'video' ? 'video/*' : 'audio/*',
        });
      }
      for (const file of extractPayloadToolResultFiles(rawToolText)) {
        const visual = getFileVisualKind({ name: file.title });
        const isImg = visual === 'image';
        pushToolMedia({
          image: isImg,
          ...(isImg ? { category: 'image' } : {}),
          path: file.url,
          name: file.title || pathDisplayName(file.url.split(/[?#]/, 1)[0]) || '文件',
          mimeType: isImg ? guessImageMime(file.url, file.title) : '',
        });
      }
      const trimmedRaw = typeof rawToolText === 'string' ? rawToolText.trim() : '';
      if (/^cindy-media:\/\/\S+$/i.test(trimmedRaw)) {
        const kind = managedToolMediaKind(trimmedRaw);
        if (kind) {
          const name = pathDisplayName(trimmedRaw.split(/[?#]/, 1)[0]) || (kind === 'image' ? '图片' : kind === 'video' ? '视频' : '音频');
          pushToolMedia({
            image: kind === 'image',
            category: kind,
            path: trimmedRaw,
            name,
            mimeType: kind === 'image' ? guessImageMime(trimmedRaw, name) : kind === 'video' ? 'video/*' : 'audio/*',
          });
        }
      }
    }
    const attachedResults = row.role === 'assistant' ? readBotTaskResults(row.agentMeta?.botTaskResults) : [];
    const botTaskResults = attachedResults.length ? attachedResults.map(card => ({
      kind: 'delegation-result',
      delegationId: card.delegationId,
      childSessionId: card.childSessionId || '',
      parentSessionId: card.parentSessionId || '',
      title: safeTrim(card.result?.title) || firstLinePreview(card.objective) || '后台任务',
      objective: card.objective || '',
      status: card.result?.status || 'completed',
      text: card.result?.text || '',
      error: card.result?.error || '',
      artifacts: Array.isArray(card.result?.artifacts) ? card.result.artifacts.map(a => a.absolutePath).filter(Boolean) : [],
      resultKey: botTaskResultKey(card),
    })) : undefined;
    page.push({ createdAt: messageTimestamp(row.createdAt), turnCompleted: row.agentMeta?.turnCompleted === true,
      ...(botTaskResults ? { botTaskResults } : {}),
      ...(row.role === 'tool_use' ? { workInput: row.toolInput ?? content?.input ?? content?.arguments ?? content?.args, workLabels: toolLabels(row, content, title) } : {}),
      ...(questionImages?.length ? { questionImages } : {}),
      ...(sendToSessionReceipt ? { sendToSessionReceipt } : {}),
      ...(memoryReceiptRaw && /"filename"|"frontmatter"|"memory_/i.test(memoryReceiptRaw) ? { memoryReceiptRaw } : {}),
      ...(scheduledPrompt ? { scheduledPrompt: true, scheduledPreview } : {}),
      ...(errorReason ? { errorReason } : {}),
      ...(toolMedia.length ? { toolMedia } : {}),
      ...(row.role === 'tool_result' && (content?.isError === true || content?.is_error === true || compactedToolResult?.diagnostics?.isError === true || content?.diagnostics?.isError === true) ? { toolFailed: true } : {}),
      ...(['tool_use','tool_result'].includes(row.role) ? { toolKey } : {}),
      ...(planSource ? { planSource } : {}),
      ...(row.role === 'user' && !isPlanUserBoundary(row) ? { planBoundary: false } : {}),
      ...(row.role === 'tool_use' && title === 'Agent' && isAgentTaskToolCall(title, { acp:row.acp, mcpToolName:row.mcpToolName, content }) ? { agentCall:true, agentType:content?.input?.subagent_type,
        agentDescription:content?.input?.description, agentStatus:normalizeAgentTaskTerminalStatus(row.agentMeta?.agentTaskStatus) } : {}),
      ...(row.agentMeta?.parentUuid ? { nested: true, parentTool: row.agentMeta.parentUuid } : {}),
      ...(row.role === 'thinking' && Number.isFinite(content?.durationMs) ? { thinkingMs: Math.max(0, content.durationMs) } : {}),
      ...(row.systemCardType ? { systemCard: row.systemCardType } : {}),
      ...(row.agentMeta?.assistantPhase === 'commentary' ? { commentary: true } : {}),
      ...(row.agentMeta?.failedSamplingAttempt ? { failedSampling: true } : {}),
      ...(isSteerUserRow(row) ? { steer: true } : {}), ...(isContinuationMessage(row) ? { continuation: true } : {}),
      ...(automationOrigin ? { automationOrigin } : {}),
      ...(row.role === 'user' ? { realUser, editSource: source, ownBubble: !row.systemCardType && isOwnUserBubble({
      sharedAuthorName: sharedTaskAuthorName(row.agentMeta), sharedAuthorAccountId: sharedTaskAuthorAccountId(row.agentMeta)
    }, viewer) } : {}), ...messageMetadata(row, content, messageText, media.length > 0), ...(detail ? { detail } : {}), ...(media.length ? { media, messageText: content.text || '' } : {}), id: row.id, clientId: row.clientId || '', role: row.role || '',
      title: emptyText || (row.role === 'thinking' && content?.isRedacted) ? '' : (typeof title === 'string' && title) || messageText || row.toolName || '暂不支持显示此消息' });
  }
  const chronological = page.reverse();
  if (!chronological.some(item => item?.companionTask?.kind === 'delegation-request')) {
    return chronological;
  }
  return placeBotTaskCardsAfterIntroduction(chronological, (item) => {
    if (item?.role === 'user') {
      return !item.steer || item.continuation ? 'boundary' : 'other';
    }
    if (item?.role === 'companion_task' && item.companionTask?.kind === 'delegation-request') return 'task';
    if (item?.role === 'assistant' && !item.nested && !item.systemCard && !item.voiceCall && (item.messageText || item.title || '').trim()) {
      return 'prose';
    }
    return 'other';
  });
}

function ensureChronological(rows) {
  if (rows.length <= 1) return rows;
  let inverted = false;
  for (let i = 1; i < rows.length; i++) {
    const prevTs = Date.parse(rows[i - 1]?.createdAt || '');
    const currTs = Date.parse(rows[i]?.createdAt || '');
    if (Number.isFinite(prevTs) && Number.isFinite(currTs) && prevTs > currTs) {
      inverted = true;
      break;
    }
  }
  if (!inverted) return rows;
  return rows
    .map((item, idx) => ({ item, idx, ts: Date.parse(item?.createdAt || '') }))
    .sort((a, b) => {
      const ta = Number.isFinite(a.ts) ? a.ts : 0;
      const tb = Number.isFinite(b.ts) ? b.ts : 0;
      if (ta !== tb) return ta - tb;
      return a.idx - b.idx;
    })
    .map(entry => entry.item);
}

export function mergePage(current, page, older, full) {
  if (older) {
    const ids = new Set(current.map(r => r.id));
    return ensureChronological([...page.filter(r => !ids.has(r.id)), ...current]);
  }
  const index = full && page.length ? current.findIndex(r => r.id === page[0].id) : -1;
  if (index > 0) return ensureChronological([...current.slice(0, index), ...page]);
  return ensureChronological(page);
}

export function questionField(q, saved, { allowSingleSelectSupplement = false } = {}) {
  const answer = saved || '', skipped = saved === null;
  const options = askQuestionOptions(q);
  const combineSingle = !!allowSingleSelectSupplement && !q.multiSelect && options.length > 0 && !q.answerConstraints;
  const { selectedLabels, customInput } = selectionFromAnswer(q, answer, { allowSingleSelectSupplement: combineSingle });
  const valid = !askAnswerError(q, answer) && (skipped || !!q.answerConstraints || (!!answer.trim() && answer !== '[]'));
  return { key: answerKey(q), valid, label: q.question, header: q.header, multi: !!q.multiSelect, free: !q.answerConstraints?.choices,
    combineSingle, skipped, skippable: !askAnswerError(q, ''), value: customInput, options: options.map(opt => ({
      label: opt.label, detail: opt.description || '', preview: opt.preview, selected: selectedLabels.has(opt.label)
    })) };
}

export function presentCards(entries, edits, revisions) {
  return entries.flatMap(({ request: r, persistId }) => {
    if (!r?.requestId) return [];
    const result = { id: r.requestId, revision: revisions.get(r.requestId) || 0, kind: r.kind, title: '', detail: '', questions: [] };
    if (r.kind === 'permission') {
      const p = buildPermissionReviewPresentation(r);
      result.title = p.title || r.toolName || '操作审批';
      result.approvalKey = approvalKey(r);
      result.risk = p.riskSummary || '';
      result.code = p.code || '';
      result.detail = [p.sourceDescription, p.description].filter(Boolean).join('\n');
    } else if (r.kind === 'plan_review') {
      result.title = '审核计划';
      result.detail = r.plan || '';
    } else if (r.kind === 'ask_user_question') {
      let complete = true;
      const questions = normalizeAskQuestions(r.questions);
      const isLiveAsync = r.delivery === 'async' && typeof r.withdrawalReason !== 'string';
      result.persistId = persistId;
      result.closable = r.delivery === 'async' || questions.length === 0;
      result.formIdentity = JSON.stringify(questions);
      result.questions = questions.map(q => {
        const key = answerKey(q);
        const field = questionField(q, edits.get(r.requestId)?.get(key), { allowSingleSelectSupplement: isLiveAsync && !q.answerConstraints });
        if (!field.valid) complete = false;
        return field;
      });
      result.complete = complete && result.questions.length > 0;
    } else { result.title = '请在电脑上处理此请求'; }
    return [result];
  });
}

export function questionAnswer(request, edits, key, value, select) {
  const q = normalizeAskQuestions(request.questions).find(q => answerKey(q) === key);
  if (!q) return;
  if (value === null) {
    if (!askAnswerError(q, '')) edits.set(key, null);
    return;
  }
  if (q.multiSelect) {
    const { selectedLabels, customInput } = selectionFromAnswer(q, edits.get(key));
    if (select) {
      if (selectedLabels.has(value)) selectedLabels.delete(value); else selectedLabels.add(value);
    }
    value = encodeMultiSelectAnswer(askQuestionOptions(q), selectedLabels, select ? customInput : value);
  } else if (request.delivery === 'async' && typeof request.withdrawalReason !== 'string' && !q.answerConstraints && askQuestionOptions(q).length > 0) {
    const { selectedLabels, customInput } = selectionFromAnswer(q, edits.get(key), { allowSingleSelectSupplement: true });
    if (select) {
      value = encodeSingleSelectAnswer(value, customInput.trim());
    } else {
      const selected = [...selectedLabels][0] || '';
      value = encodeSingleSelectAnswer(selected, value.trim() ? value : '');
    }
  }
  edits.set(key, value);
}

export function decisionFor(request, edits, choice) {
  if (request.kind === 'ask_user_question' && choice === 'close' &&
      (request.delivery === 'async' || !normalizeAskQuestions(request.questions).length)) {
    return { kind: request.kind, answers: {} };
  }
  if (request.kind === 'ask_user_question' && choice === 'answer') {
    const answers = Object.create(null);
    const skippedKeys = [];
    const questions = normalizeAskQuestions(request.questions);
    if (!questions.length) throw new Error('请在电脑上查看问题');
    for (const q of questions) {
      const key = answerKey(q);
      const saved = edits?.get(key);
      const value = saved || '';
      if (askAnswerError(q, value) || (saved !== null && !q.answerConstraints && (!value.trim() || (q.multiSelect && value === '[]')))) {
        throw new Error('请检查回答：' + q.question);
      }
      answers[key] = value;
      if (saved === null) skippedKeys.push(key);
    }
    return { kind: request.kind, answers, ...(skippedKeys.length ? { skippedKeys } : {}) };
  }
  if (['permission', 'plan_review'].includes(request.kind) && ['allow', 'deny'].includes(choice)) {
    return { kind: request.kind, behavior: choice };
  }
  throw new Error('请在电脑上处理此请求');
}

const HTML_BR_RE = /[ \t]*<br\s*\/?>[ \t]*/gi;
const SAFE_HTML_ENTITIES = {
  nbsp: ' ',
  amp: '&',
  lt: '<',
  gt: '>',
  quot: '"',
  apos: "'",
  '#39': "'",
  '#x27': "'",
};
const SAFE_HTML_ENTITY_RE = /&(?:nbsp|amp|lt|gt|quot|apos|#39|#x27);/gi;
const TABLE_COL_MIN_WIDTH = 96;
const TABLE_COL_MAX_WIDTH = 220;
const TABLE_CELL_H_PADDING = 22;
const TABLE_TEXT_UNIT_WIDTH = 7.6;

function decodeSafeHtmlEntities(text) {
  if (typeof text !== 'string' || !text.includes('&')) return text || '';
  return text.replace(SAFE_HTML_ENTITY_RE, match => SAFE_HTML_ENTITIES[match.slice(1, -1).toLowerCase()] ?? match);
}

function normalizeInlineText(text) {
  if (typeof text !== 'string' || !text) return '';
  const withBreaks = text.includes('<') ? text.replace(HTML_BR_RE, '\n') : text;
  return decodeSafeHtmlEntities(withBreaks);
}

function inlinePlainText(inlines) {
  return (inlines || []).map(item => {
    if (item.type === 'image') return item.alt || '图片';
    if (item.type === 'code' || item.type === 'math') return item.text || '';
    return normalizeInlineText(item.text || '');
  }).join('');
}

function estimateTableLineWidth(line, isCode = false) {
  let units = 0;
  for (const ch of Array.from(line)) {
    if (/\s/.test(ch)) units += 0.5;
    else if (/[\u1100-\u11ff\u2e80-\u9fff\uf900-\ufaff\uff00-\uffef]/u.test(ch)) units += 1.9;
    else units += isCode ? 1.05 : 1.0;
  }
  return units * TABLE_TEXT_UNIT_WIDTH;
}

function estimateTableCellWidth(spans) {
  let maxLine = 0;
  let currentLine = 0;
  for (const span of spans || []) {
    const parts = String(span.text || '').split('\n');
    for (let i = 0; i < parts.length; i++) {
      if (i > 0) {
        if (currentLine > maxLine) maxLine = currentLine;
        currentLine = 0;
      }
      currentLine += estimateTableLineWidth(parts[i], !!span.code);
    }
  }
  if (currentLine > maxLine) maxLine = currentLine;
  return maxLine;
}

function computeTableColumnWidths(cellInlines, columnCount) {
  return Array.from({ length: columnCount }, (_, colIndex) => {
    let maxContent = 0;
    for (const row of cellInlines) {
      const w = estimateTableCellWidth(row[colIndex]);
      if (w > maxContent) maxContent = w;
    }
    return Math.max(TABLE_COL_MIN_WIDTH, Math.min(TABLE_COL_MAX_WIDTH, Math.ceil(maxContent + TABLE_CELL_H_PADDING)));
  });
}

function canLinkLocalPath(url, files, origin) {
  if (!files) return false;
  if (!origin || !('workdir' in origin)) return !!classifyChatPathLinkTarget(url);
  return !!messageFileTarget(url, origin.workdir || '', true);
}

function isAllowedHref(url, files, origin) {
  if (!url) return false;
  if (/^(?:https?|cindy|cindycn|xdt-maker|xdt-image|xdt-video|xdt-audio|cindy-media):\/\//i.test(url)) return true;
  if (/^xdt-file:\/\//i.test(url)) return !!files && !!classifyChatPathLinkTarget(url);
  return canLinkLocalPath(url, files, origin);
}

function formatSessionLinkChipText(item, session, origin) {
  const rawText = typeof item.text === 'string' ? item.text.trim() : '';
  const explicit = rawText && rawText !== item.url ? normalizeInlineText(rawText) : '';
  const isMessage = !!session.messageClientId;
  const label = isMessage
    ? (explicit || '引用消息')
    : (explicit || origin?.sessionTitles?.[session.sessionId] || '查看任务');
  const prefix = isMessage ? '❝' : '↳';
  const body = label.startsWith(prefix) ? label : `${prefix}\u00a0${label}`;
  return `\u00a0${body}\u00a0`;
}

function convertMobileInlines(inlines, files = false, origin) {
  const spans = [];
  for (const item of inlines || []) {
    const marks = item.marks || [];
    const bold = item.type === 'strong' || marks.includes('strong');
    const italic = item.type === 'emphasis' || marks.includes('emphasis');
    const strike = item.type === 'strikethrough' || marks.includes('strikethrough');
    if (item.type === 'code') {
      const candidate = files && classifyInlineCodePathCandidate(item.text);
      const url = candidate && !candidate.ambiguousShape && canLinkLocalPath(item.text, files, origin) ? item.text : undefined;
      spans.push({
        text: item.text,
        code: true,
        ...(url ? { url } : {}),
        ...(bold ? { bold: true } : {}),
        ...(italic ? { italic: true } : {}),
        ...(strike ? { strike: true } : {}),
      });
    } else if (item.type === 'link') {
      const normalizedUrl = normalizeDeepLinkScheme(item.url);
      const sessionLink = parseSessionDeepLinkUrl(normalizedUrl);
      if (sessionLink) {
        spans.push({
          text: formatSessionLinkChipText(item, sessionLink, origin),
          url: item.url,
          sessionLink: true,
          ...(bold ? { bold: true } : {}),
          ...(italic ? { italic: true } : {}),
          ...(strike ? { strike: true } : {}),
        });
      } else if (isCindyDeepLinkUrl(normalizedUrl)) {
        const rawText = typeof item.text === 'string' ? item.text.trim() : '';
        const explicit = rawText && rawText !== item.url ? normalizeInlineText(rawText) : '';
        const project = explicit ? null : parseProjectDeepLinkUrl(normalizedUrl);
        const display = explicit || (project ? projectDisplayName(project.workingDir) : item.url);
        spans.push({
          text: display,
          ...(bold ? { bold: true } : {}),
          ...(italic ? { italic: true } : {}),
          ...(strike ? { strike: true } : {}),
        });
      } else {
        const barePathBlocked = item.bare === true && !files;
        const url = !barePathBlocked && isAllowedHref(item.url, files, origin) ? item.url : undefined;
        spans.push({
          text: normalizeInlineText(item.text || item.url),
          ...(url ? { url } : {}),
          ...(bold ? { bold: true } : {}),
          ...(italic ? { italic: true } : {}),
          ...(strike ? { strike: true } : {}),
        });
      }
    } else if (item.type === 'image') {
      const resolved = resolveMarkdownImage(item.url, item.alt, { ...origin, allowHostMedia: files }, origin?.cacheKey, item.width, item.height);
      const url = resolved?.path || (/^https?:\/\//i.test(item.url || '') ? item.url : undefined);
      spans.push({
        text: resolved?.name || item.alt || '图片',
        ...(url ? { url } : {}),
        ...(resolved ? { image: true, imageFile: resolved } : {}),
        ...(bold ? { bold: true } : {}),
        ...(italic ? { italic: true } : {}),
      });
    } else if (item.type === 'math') {
      spans.push({
        text: item.text,
        math: true,
        ...(bold ? { bold: true } : {}),
        ...(italic ? { italic: true } : {}),
      });
    } else if (item.text) {
      spans.push({
        text: normalizeInlineText(item.text),
        ...(bold ? { bold: true } : {}),
        ...(italic ? { italic: true } : {}),
        ...(strike ? { strike: true } : {}),
      });
    }
  }
  return spans;
}

function splitInlinesWithImages(inlines, files, origin, makeTextBlock, depth) {
  if (!(inlines || []).some(item => item.type === 'image')) {
    return [makeTextBlock(inlines, true)];
  }
  const out = [];
  let buffer = [];
  let firstText = true;
  const flushText = () => {
    if (!buffer.length) return;
    const plain = inlinePlainText(buffer);
    if (plain.trim()) {
      out.push(makeTextBlock(buffer, firstText));
      firstText = false;
    }
    buffer = [];
  };
  for (const item of inlines || []) {
    if (item.type === 'image') {
      const resolved = resolveMarkdownImage(item.url, item.alt, { ...origin, allowHostMedia: files }, origin?.cacheKey, item.width, item.height);
      if (resolved) {
        flushText();
        out.push({
          kind: 'image',
          text: resolved.name || item.alt || '图片',
          imageFile: resolved,
          ...(depth ? { depth } : {}),
        });
        continue;
      }
    }
    buffer.push(item);
  }
  flushText();
  return out.length ? out : [makeTextBlock(inlines, true)];
}

function convertMobileBlock(block, files, origin) {
  if (block.type === 'svg' || block.type === 'code') {
    const lang = block.type === 'svg' ? 'svg' : (block.language || '').trim().toLowerCase();
    if (lang === 'svg' || lang === 'image/svg+xml') {
      const sanitized = sanitizeSvgMarkup(block.text);
      if (sanitized) {
        return [{
          kind: 'svg',
          language: 'svg',
          text: block.text,
          svg: sanitized,
          aspect: svgAspectRatio(sanitized),
          tokens: tokenizeCode(block.text, 'xml'),
        }];
      }
    }
    return [{
      kind: 'code',
      language: block.language || (block.type === 'svg' ? 'svg' : ''),
      text: block.text,
      tokens: tokenizeCode(block.text, block.language || (block.type === 'svg' ? 'xml' : '')),
    }];
  }
  if (block.type === 'table') {
    const rawRows = [block.header, ...block.rows.map(row => row.cells)];
    const columnCount = Math.max(1, ...rawRows.map(cells => cells.length));
    const paddedRows = rawRows.map(cells => Array.from({ length: columnCount }, (_, i) => cells[i] || []));
    const cellInlines = paddedRows.map(cells => cells.map(cell => convertMobileInlines(cell, files, origin)));
    return [{
      kind: 'table',
      text: decodeSafeHtmlEntities(mobileMarkdownTableToTsv(block).replace(HTML_BR_RE, ' ')),
      rows: paddedRows.map(cells => cells.map(inlinePlainText)),
      cellInlines,
      colWidths: computeTableColumnWidths(cellInlines, columnCount),
    }];
  }
  if (block.type === 'heading') {
    return [{
      kind: 'heading',
      level: block.level || 2,
      text: inlinePlainText(block.inlines),
      inlines: convertMobileInlines(block.inlines, files, origin),
    }];
  }
  if (block.type === 'list_item') {
    const depth = block.depth || 0;
    const marker = block.ordered ? block.marker : ['•', '◦', '▪'][depth % 3];
    return splitInlinesWithImages(block.inlines, files, origin, (chunk, isFirst) => (
      isFirst ? {
        kind: 'list',
        ordered: !!block.ordered,
        marker,
        depth,
        ...(typeof block.checked === 'boolean' ? { checked: block.checked } : {}),
        text: inlinePlainText(chunk),
        inlines: convertMobileInlines(chunk, files, origin),
      } : {
        kind: 'text',
        ...(depth ? { depth } : {}),
        text: inlinePlainText(chunk),
        inlines: convertMobileInlines(chunk, files, origin),
      }
    ), depth);
  }
  if (block.type === 'blockquote') {
    return splitInlinesWithImages(block.inlines, files, origin, (chunk) => ({
      kind: 'quote',
      text: inlinePlainText(chunk),
      inlines: convertMobileInlines(chunk, files, origin),
    }), 0);
  }
  if (block.type === 'math' || block.type === 'mermaid') {
    return [{ kind: block.type, text: block.text }];
  }
  if (block.type === 'carousel') {
    return block.slides.flatMap(slide => slide.flatMap(child => convertMobileBlock(child, files, origin)));
  }
  const plain = inlinePlainText(block.inlines);
  if (block.inlines.length === 1 && block.inlines[0].type === 'text' && /^(?:-{3,}|\*{3,}|_{3,})$/.test(plain.trim())) {
    return [{ kind: 'divider', text: '---' }];
  }
  return splitInlinesWithImages(block.inlines, files, origin, (chunk) => ({
    kind: 'text',
    text: inlinePlainText(chunk),
    inlines: convertMobileInlines(chunk, files, origin),
  }), 0);
}

const BLOCK_CACHE_LIMIT = 256;
const blockCache = new Map();
const streamStateByFlags = new Map();
const convertedBlockCache = new WeakMap();

function originKey(origin) {
  if (!origin) return '';
  let titlesKey = '';
  if (origin.sessionTitles) {
    const entries = Object.entries(origin.sessionTitles);
    if (entries.length) {
      entries.sort((a, b) => a[0].localeCompare(b[0]));
      titlesKey = entries.map(([k, v]) => k + '=' + v).join('\u0001');
    }
  }
  return (origin.workdir || '') + '\u0000' + (origin.ssh || '') + '\u0000' + (origin.task || '') + '\u0000' + (origin.cacheKey || '') + (titlesKey ? '\u0000' + titlesKey : '');
}

function convertMobileBlockCached(block, files, origin) {
  let byKey = convertedBlockCache.get(block);
  if (!byKey) { byKey = new Map(); convertedBlockCache.set(block, byKey); }
  const slot = (files ? '1' : '0') + ':' + originKey(origin);
  let value = byKey.get(slot);
  if (!value) {
    value = convertMobileBlock(block, files, origin);
    if (byKey.size >= 8) byKey.delete(byKey.keys().next().value);
    byKey.set(slot, value);
  }
  return value;
}

function parsePlainMarkdownBlocks(text, files, origin) {
  const flagKey = (files ? '1' : '0') + ':' + originKey(origin);
  const prev = streamStateByFlags.get(flagKey);
  let doc;
  if (prev && text.length > prev.text.length && text.startsWith(prev.text)) {
    doc = parseMobileMarkdownIncremental(text, prev.doc);
  } else {
    doc = parseMobileMarkdownIncremental(text);
  }
  streamStateByFlags.set(flagKey, { text, doc });
  if (streamStateByFlags.size > 16) streamStateByFlags.delete(streamStateByFlags.keys().next().value);
  return doc.blocks.flatMap(block => convertMobileBlockCached(block, files, origin));
}

// Parse Markdown with the same parser shipped on official Android/iOS (`apps/mobile`),
// using incremental prefix reuse + bounded LRU cache to keep streaming CPU and GC low.
export function messageBlocks(text, components = false, files = false, origin = undefined) {
  if (!text) return [];
  const cacheKey = (components ? '1' : '0') + (files ? '1' : '0') + ':' + originKey(origin) + ':' + text;
  const cached = blockCache.get(cacheKey);
  if (cached) {
    blockCache.delete(cacheKey);
    blockCache.set(cacheKey, cached);
    return cached;
  }
  let result;
  if (components && text.includes('cindy-ui')) {
    result = splitRichAnswer(text).flatMap(part =>
      part.kind === 'rich'
        ? [{ kind: 'rich', text: part.source, complete: part.complete, key: part.key }]
        : parsePlainMarkdownBlocks(part.source, files, origin)
    );
  } else {
    result = parsePlainMarkdownBlocks(text, files, origin);
  }
  blockCache.set(cacheKey, result);
  if (blockCache.size > BLOCK_CACHE_LIMIT) blockCache.delete(blockCache.keys().next().value);
  return result;
}

export function clearMarkdownCaches() {
  blockCache.clear();
  streamStateByFlags.clear();
}

export function markdownCacheStats() {
  return { blocks: blockCache.size, streams: streamStateByFlags.size };
}

export function messageSpans(text, files = false, origin = undefined) {
  if (!text) return [];
  return convertMobileInlines(parseMobileMarkdownInlines(text), files, origin);
}
