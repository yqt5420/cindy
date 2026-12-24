import { appendComposerPluginTrigger, filterComposerPlugins, placeComposerPlugin, textComposerDocument, buildQueueRowPresentation, queueItemVisibleText, isHiddenPendingQueueClientId, mapVisibleQueueTargetIndex, isQueueEffectivelyPaused, readChatReplyQuote, detectComposerTrigger, detectComposerPluginTrigger, mergeSlashCommands, filterSlashCommands, filterAtResources,
  insertSlashCommand, insertAtResource, composerSlashInvocationName, filterMobileDesktopCommands, parseMobileDesktopCommand,
  buildLearnStartRequest, parseGoalCommand, prepareMobileQueuedSessionReferences, prepareMobileQueuedSessionReferencesForSteer, composerDocumentFromSerializedMessage, composerDocumentProjectedText,
  reconcileComposerProjectedText, serializeComposerDocument, expandGhostCommand, parseGhostCommandWord, requiresAgentErrorConfigurationChange, dbToMakerAgentKind } from './protocol.generated';
import { feedbackError } from './interfaceFeedback';
import { readComposerPlugins } from './composerPlugins';

const unavailable = () => feedbackError('action_unavailable');
const list = value => Array.isArray(value) ? value : [];
function body(row) {
  try { const value = JSON.parse(row.persistedContent); if (value && typeof value === 'object') return value; } catch {}
  return {text:row.text || ''};
}
export function buildTaskError(projection) {
  const rawError = typeof projection?.error === 'string' ? projection.error.trim() : '';
  if (!rawError) return undefined;
  const reason = typeof projection.errorReason === 'string' && projection.errorReason.trim() ? projection.errorReason.trim() : undefined;
  const hasRetryText = typeof projection.errorRetryText === 'string' && projection.errorRetryText.trim().length > 0;
  const retryable = !requiresAgentErrorConfigurationChange(rawError);
  return { rawError, ...(reason ? { reason } : {}), retryable, hasRetryText };
}
export function queueProjection(ws,projection) {
  if (!projection || typeof projection !== 'object') return;
  const patch = { taskError: buildTaskError(projection) };
  if (Array.isArray(projection.pendingQueue)) {
    ws.queueEpoch = (ws.queueEpoch || 0) + 1;
    ws.queuedItems = projection.pendingQueue;
    ws.queuePaused = isQueueEffectivelyPaused(projection);
    const locks = {
      steeringQueueClientIds:list(projection.steeringQueueClientIds),
      queueEditLocks:list(projection.queueEditLocks),
      queueInteractionLocks:list(projection.queueInteractionLocks),
      steerUnsupported:projection.steerUnsupported === true,
      queueHoldPerMessage:projection.queueHoldPerMessage === true,
    };
    const visibleItems = ws.queuedItems.filter(r => r?.clientId && !isHiddenPendingQueueClientId(r.clientId));
    const rows = visibleItems.map((r,index) => {
      const {actions,held,holdAction,syntheticKind,steering,editLocked,hint} = buildQueueRowPresentation({item:r,originalIndex:index,queueLength:visibleItems.length,projection:locks});
      const saved = body(r);
      const quote = readChatReplyQuote(saved?.replyQuote || r?.chatMessage?.replyQuote) || undefined;
      return {
        id:r.clientId,
        title:syntheticKind ? '' : queueItemVisibleText(r) || r.files?.[0]?.name || '…',
        synthetic:!!syntheticKind,
        syntheticKind:syntheticKind || '',
        detail:list(r.files).map(f => f.name).filter(Boolean).join(', '),
        ...(quote ? { quote } : {}),
        steering:!!steering,
        editLocked:!!editLocked,
        held:!!held,
        holdAction:holdAction && !holdAction.disabled ? holdAction.kind : '',
        hint:hint || '',
        edit:!actions.edit.disabled,
        steer:!actions.steer.disabled,
        remove:!actions.remove.disabled,
        up:!actions.moveUp.disabled,
        down:!actions.moveDown.disabled,
      };
    });
    patch.queue = rows;
    patch.queuedInputs = ws.queuedItems.length;
    patch.paused = isQueueEffectivelyPaused(projection) && rows.length > 0;
    patch.steerUnsupported = projection.steerUnsupported === true;
  }
  ws.show(patch);
}
function triggerOf(text) {
  const basic = detectComposerTrigger(text);
  if (basic.kind !== 'none') return basic;
  const plugin = detectComposerPluginTrigger(text);
  return plugin ? {kind:'plugin',...plugin} : basic;
}
export class TaskInputActions {
  guardComposer() { return this.composerGuard ? this.composerGuard() : this.guard(); }
  callComposer(channel, args) { return this.composerCall ? this.composerCall(channel, args) : this.call(channel, args); }
  pluginTrigger(text) { return composerDocumentProjectedText(appendComposerPluginTrigger(textComposerDocument(text))); }
  paletteKind(text) { return triggerOf(text).kind; }
  async palette(text) {
    this.guardComposer();
    const trigger = triggerOf(text);
    if (trigger.kind === 'none') return [];
    const agent = this.ws.state.agent, dir = this.ws.state.taskDirectory || this.ws.state.taskWorkdir || '';
    const key = JSON.stringify([this.version,this.host,this.task,agent,dir]);
    if (this.ws.paletteCache?.key !== key) this.ws.paletteCache = {key,entries:new Map()};
    const scope = this.ws.paletteCache, cache = scope.entries;
    const read = async (id, fetch) => {
      let hit = cache.get(id);
      if (!hit || hit.until < Date.now()) {
        hit = {value:fetch(),until:Date.now()+30000}; cache.set(id,hit);
        if (cache.size>18) cache.delete(cache.keys().next().value);
      }
      try {
        const value = await hit.value;
        this.guardComposer();
        const curDir = this.ws.state.taskDirectory || this.ws.state.taskWorkdir || '';
        if (this.ws.paletteCache !== scope || this.ws.state.agent !== agent || curDir !== dir) throw unavailable();
        return value;
      }
      catch (e) { if (cache.get(id) === hit) cache.delete(id); throw e; }
    };
    if (trigger.kind === 'plugin') {
      const roster = await read('plugin', async () => list(await readComposerPlugins(
        (ch, args) => this.callComposer(ch, args),
        { owner: this.ws.session?.id, host: this.host, dir },
      ))
        .filter(plugin => plugin?.manifest?.name && plugin.manifest.command && plugin.enabled !== false)
        .map(plugin => ({...plugin,enabled:true})));
      const doc = textComposerDocument(text);
      return filterComposerPlugins(roster,trigger.query).slice(0,8).map(plugin => ({
        id:composerDocumentProjectedText(placeComposerPlugin(doc,plugin,roster)),title:plugin.manifest.name,detail:plugin.manifest.command
      }));
    }
    const isPluginEngine = agent === 'acp' || (!!agent && !['claude-code', 'codex', 'pi'].includes(agent));
    const builtInAgent = dbToMakerAgentKind(agent);
    if (trigger.kind === 'at') {
      if (!dir) return [];
      const scan = query => this.callComposer('maker:scan-at-resources',[builtInAgent,{workingDir:dir,cap:2000,...(query ? {query} : {})}]);
      let data = await read('at',() => scan(''));
      if (data?.truncated && trigger.query.trim()) data = await read('@'+trigger.query,() => scan(trigger.query));
      if (!Array.isArray(data?.items) || data.success === false) throw unavailable();
      return filterAtResources(data.items,trigger.query).map(item => ({id:insertAtResource(text,trigger,item),title:item.name,detail:item.relPath}));
    }
    const commands = await read('slash',async () => {
      const skillParams = { ...(dir ? { workingDir: dir } : {}), sessionId: this.task, forceReload: false };
      const [builtin,skills,desktop] = await Promise.all([
        isPluginEngine ? Promise.resolve(undefined) : this.callComposer('maker:list-agent-commands',[builtInAgent,{sessionId:this.task}]),
        this.callComposer('maker:list-agent-skills',[isPluginEngine ? 'acp' : builtInAgent, skillParams]),
        this.callComposer('maker:list-desktop-commands',[]).catch(() => undefined)]);
      if ((isPluginEngine || builtin?.success === false) && skills?.success === false) throw unavailable();
      const isEn = !!this.ws.locale?.startsWith('en');
      const rawDesktop = list(desktop?.commands);
      if (isPluginEngine && desktop?.success === true && !rawDesktop.length && !list(skills?.skills).length) return [];
      let desktopCommands = filterMobileDesktopCommands(rawDesktop);
      if (!this.sideAllowed?.()) desktopCommands = desktopCommands.filter(c => c.name !== 'side');
      if (!desktopCommands.some(c => c.name === 'clear')) {
        const hostClear = rawDesktop.find(c => c.kind === 'desktop' && c.name === 'clear');
        desktopCommands = [
          { kind: 'desktop', name: 'clear', description: hostClear?.description || (isEn ? 'Clear current conversation context' : '清空当前对话上下文') },
          ...desktopCommands,
        ];
      }
      if (!desktopCommands.some(c => c.name === 'goal')) {
        desktopCommands = [{ kind: 'desktop', name: 'goal', description: isEn ? 'Goal mode' : '目标模式' }, ...desktopCommands];
      }
      const builtinCommands = list(builtin?.commands);
      if (!builtinCommands.some(c => c.name?.toLowerCase() === 'compact')) {
        builtinCommands.push({ kind: 'agent-builtin', name: 'compact', description: isEn ? 'Compact conversation context' : '压缩当前对话上下文' });
      }
      return mergeSlashCommands(builtinCommands,list(skills?.skills),desktopCommands);
    });
    this.ws.slashCommands = commands;
    // PR #18052: keep all loaded matching skills reachable via scrollable palette.
    return filterSlashCommands(commands,trigger.query,Math.max(200, commands.length)).map(command => ({id:insertSlashCommand(text,trigger,{name:composerSlashInvocationName(command)}),
      title:'/'+command.name,detail:command.description || ''}));
  }
  async desktopCommand(text) {
    const trimmed = String(text || '').trim();
    const loaded = this.ws.slashCommands || [];
    const shadowedBySkill = name => loaded.some(c => c.kind === 'agent-skill' && c.name?.toLowerCase() === name);
    if (/^\/clear(?:\s*)$/i.test(trimmed) && !shadowedBySkill('clear')) {
      this.guardComposer();
      if (this.ws.state.attachments.length || this.ws.transfer || this.ws.pending) throw unavailable();
      await this.clearSession();
      return 'clear';
    }
    const compactMatch = /^\/compact(?:\s+([\s\S]*))?$/i.exec(trimmed);
    const agent = this.ws.state.agent || this.row?.agentKind || '';
    const isPluginOrPi = agent === 'pi' || agent === 'acp' || (!!agent && !['claude-code', 'codex'].includes(agent));
    if (compactMatch && isPluginOrPi && !shadowedBySkill('compact')) {
      this.guardComposer();
      if (this.ws.state.attachments.length || this.ws.transfer || this.ws.pending) throw unavailable();
      await this.compact((compactMatch[1] || '').trim());
      return 'compact';
    }
    const cmd = parseMobileDesktopCommand(text, loaded);
    if (!cmd) return '';
    this.guardComposer();
    if (this.ws.state.attachments.length || this.ws.transfer || this.ws.pending) throw unavailable();
    if (cmd.name === 'side') {
      if (!this.sideAllowed?.()) throw unavailable();
      await this.openSide('','',text);
      if (this.ws.version === this.version+1 && this.ws.state.sideParent === this.parent && cmd.args) {
        this.ws.editDraft([this.ws.state.draft,cmd.args].filter(Boolean).join('\n'));
      }
      return 'side';
    }
    if (cmd.name === 'goal') {
      const goal = parseGoalCommand(cmd.args);
      if (goal.action === 'open-dialog') return 'goal';
      await this.goal(goal.action,'objective' in goal ? goal.objective : '');
    } else if (cmd.name === 'learn') {
      const learned = await this.callComposer('learn:start',[buildLearnStartRequest(cmd.args,this.task)]);
      if (!learned?.runId) throw unavailable();
    }
    return cmd.name;
  }
  queueAllowed(id,action) {
    const row = this.ws.state.queue?.find(item => item.id === id);
    if (!row) throw unavailable();
    if (action === 'hold' || action === 'release') {
      if (row.holdAction !== action) throw unavailable();
      return;
    }
    if (!row[action]) throw unavailable();
  }
  async refreshQueue() {
    const epoch = this.ws.queueEpoch;
    const result = await this.callComposer('maker:input:get-projection',[this.task]);
    if (epoch === this.ws.queueEpoch) queueProjection(this.ws,result);
  }
  queued(id) {
    this.guardComposer();
    const row = this.ws.queuedItems?.find(r => r.clientId === id);
    if (!row) throw unavailable();
    return row;
  }
  prepareReferences(item,steer) {
    const prepare = steer ? prepareMobileQueuedSessionReferencesForSteer : prepareMobileQueuedSessionReferences;
    const source = id => {
      if (this.ws.state.tasks.some(row => row.id === id)) return this.host;
      const hosts = new Set(list(this.ws.state.homeIndex).filter(row => row.id === id).map(row => row.host));
      return hosts.size === 1 ? [...hosts][0] : undefined;
    };
    return prepare(item,(device,channel,args) => this.ws.requestHost(this.ws.client,device,channel,args || [],() => this.guardComposer()),source,this.host);
  }
  async editQueue(id) {
    this.queueAllowed(id,'edit');
    const before = this.queued(id);
    const client = this.ws.client, owner = this.ws.state.account;
    if (this.queueEdit || this.editStarting) throw unavailable();
    const release = () => this.ws.requestHost(client,this.host,'maker:input:set-edit-lock',[this.task,id,false],() => {
      if (this.ws.client !== client || this.ws.state.account !== owner) throw unavailable();
    });
    this.editStarting = true;
    const serial = this.editSerial || 0;
    try {
      await this.callComposer('maker:input:set-edit-lock',[this.task,id,true]);
      if ((this.editSerial || 0) !== serial) throw unavailable();
      const row = this.queued(id), saved = body(row);
      const doc = composerDocumentFromSerializedMessage(saved.text ?? row.text,saved);
      if (before.persistedContent !== row.persistedContent) throw unavailable();
      this.queueEdit = {id,source:row.persistedContent,doc,release};
      return composerDocumentProjectedText(doc);
    } catch (e) { await release().catch(() => {}); throw e; }
    finally { this.editStarting = false; }
  }
  async endQueueEdit() {
    this.editSerial = (this.editSerial || 0)+1;
    if (this.queueSaving) await this.queueSaving.catch(() => {});
    const edit = this.queueEdit;
    if (edit) { this.queueEdit = undefined; await edit.release(); }
  }
  async saveQueue(id,text) {
    if (this.queueSaving) throw unavailable();
    const edit = this.queueEdit, row = this.queued(id);
    if (!edit || edit.id !== id || edit.source !== row.persistedContent || (!text.trim() && !row.files?.length)) throw unavailable();
    const save = async () => {
      if (composerDocumentProjectedText(edit.doc) !== text) {
        const {text:content,...meta} = serializeComposerDocument(reconcileComposerProjectedText(edit.doc,text));
        const saved = {...body(row),...meta,text:content};
        const chatMessage = {...row.chatMessage,...meta,content};
        let agentText = content;
        if (parseGhostCommandWord(content)) {
          const plugins = await readComposerPlugins(
            (ch, args) => this.callComposer(ch, args),
            { owner: this.ws.session?.id, host: this.host, dir: this.row.workingDir || this.ws.state.taskWorkdir || '' },
          );
          agentText = expandGhostCommand(content,list(plugins));
        }
        if (this.queued(id).persistedContent !== edit.source) throw unavailable();
        const updated = {...row,agentReferences:meta.agentReferences,text:agentText,chatMessage,persistedContent:JSON.stringify(saved)};
        const prepared = await this.prepareReferences(updated,false);
        if (this.queued(id).persistedContent !== edit.source) throw unavailable();
        let result;
        try { result = await this.callComposer('maker:input:update-content',[this.task,id,prepared]); }
        catch (error) {
          if (!['CHANNEL_NOT_ALLOWED','DEVICE_LINK_CHANNEL_NOT_ALLOWED'].includes(error.code) || content !== agentText || !content ||
              meta.quotesEncoded || meta.agentReferences?.length || meta.pastedTextRanges?.length || meta.slashCommandRanges?.length) throw error;
          const args = [this.task,id,content];
          if (prepared.sessionRefs?.length) args.push(prepared.sessionRefs,prepared.trustedSessionReferenceContexts);
          result = await this.callComposer('maker:input:update-text',args);
        }
        if (!result?.pendingQueue?.some(r => r.clientId === id && body(r).text === content)) throw unavailable();
      }
      await this.refreshQueue();
    };
    this.queueSaving = save();
    try { await this.queueSaving; } finally { this.queueSaving = undefined; }
    await this.endQueueEdit();
  }
  async moveQueue(id,action) {
    this.queueAllowed(id,action);
    const row = this.queued(id);
    if (action === 'up' || action === 'down') {
      const visible = this.ws.queuedItems.filter(r => r?.clientId && !isHiddenPendingQueueClientId(r.clientId));
      const visibleIdx = visible.findIndex(r => r.clientId === id);
      const visibleTarget = visibleIdx + (action === 'up' ? -1 : 1);
      if (visibleIdx < 0 || visibleTarget < 0 || visibleTarget >= visible.length) throw unavailable();
      const target = mapVisibleQueueTargetIndex(this.ws.queuedItems, visible, visibleTarget);
      // PR #17028: send bypassed neighbor anchor so Host resolves position against live queue.
      const neighborId = visible[visibleTarget]?.clientId;
      const moveOpts = neighborId
        ? (action === 'up' ? { beforeClientId: neighborId } : { afterClientId: neighborId })
        : undefined;
      try {
        await this.callComposer('maker:input:move', moveOpts ? [this.task, id, target, moveOpts] : [this.task, id, target]);
      } catch (error) {
        if (error?.code === 'PRECONDITION_FAILED') {
          await this.refreshQueue();
          return this.ws.queuedItems.some(r => r.clientId === id);
        }
        throw error;
      }
    } else if (action === 'remove') await this.callComposer('maker:input:remove',[this.task,id]);
    else if (action === 'hold') await this.callComposer('maker:input:set-hold',[this.task,id]);
    else if (action === 'release') await this.callComposer('maker:input:set-hold',[this.task,null,{releaseClientId:id}]);
    else if (action === 'steer') {
      if (!this.ws.state.running) throw unavailable();
      const ready = await this.prepareReferences(row,true);
      if (this.queued(id).persistedContent !== row.persistedContent) throw unavailable();
      await this.callComposer('maker:input:steer',[this.task,ready,{removeFromQueue:true,touchUserSend:true}]);
    } else throw unavailable();
    await this.refreshQueue();
    const stillQueued = this.ws.queuedItems.some(r => r.clientId === id);
    if (action === 'steer' && !stillQueued) this.ws.scheduleHistory?.();
    return stillQueued;
  }
}
