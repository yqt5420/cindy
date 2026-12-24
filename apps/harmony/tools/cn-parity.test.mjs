// Consolidated CN HarmonyOS parity regression suite.
// Uses a single esbuild bundle + live-binding port shim so all runtime suites
// run in ~1-2s instead of re-evaluating 1.3MB data-URL modules per test.
import assert from 'node:assert/strict';
import test from 'node:test';
import { existsSync, readFileSync } from 'node:fs';
import { constants as zlibConstants, deflateRawSync, gunzipSync, gzipSync } from 'node:zlib';
import { fileURLToPath } from 'node:url';
import { setTimeout as pause } from 'node:timers/promises';
import { build } from 'esbuild';
if (!existsSync(new URL('../entry/src/main/ets/services/protocol.generated.js', import.meta.url))) {
  await import('./build-protocol.mjs');
}

const bundled = await build({
  stdin: {
    contents: [
      "export { __syncHarmonyPorts } from './platform';",
      "export { __resetTestCache } from './cache';",
      "export { setFeedbackResources } from './interfaceFeedback';",
      "export { Workspace } from './workspace';",
      "export { TaskTextStream } from './taskTextStream';",
      "export { HomeDevices } from './homeDevices';",
      "export { buildUsageDashboard, extractModelQuotas } from './homeDrawer';",
      "export { providerBrand } from './modelBrand';",
      "export { modelControls } from './modelPicker';",
      "export { controllerCapabilitiesFor, CONTROLLER_CAPABILITY_ORCA_WORKER_ACTIVITY_V1 } from './controllerLink';",
      "export { sharedTaskHostPeer, resolveLoginStage } from './protocol.generated';",
      "export { STARTUP_TIMING, STARTUP_EASING, resolveSplashBrandOffset, hasHydratedHomeContent, resolveHomeReleaseDelayMs, resolveLoginHandoffSchedule } from './startupTransition';",
      "export { hostGroups, ServerGroups } from './groupChats';",
      "export { messageBlocks, messageSpans, messageFileTarget, resolveMarkdownImage, taskPage, enrichCompanionRows, mergePage, startedTaskFromTool, hasMessageContent, sanitizeSvgMarkup, isSafetyRefusalError, hasTrailingSafetyRefusal, attachMemoryReceipts, attachSessionLinkTitles, parseSessionLinkTarget, messageActionRows, clearMarkdownCaches, markdownCacheStats, questionField, questionAnswer, presentCards } from './taskModel';",
      "export { queueProjection, TaskInputActions } from './taskInputActions';",
      "export { roomMessageBlocks } from './roomMessageText';",
      "export { taskWorkRows } from './taskWork';",
      "export { subscribeMinuteClock, subscribeSecondClock, setClockForeground, sharedClockStats } from './sharedClock';",
      "export { galleryItems, historyFileReference } from './messageAttachments';",
      "export { Companions, hostCompanions } from './companions';",
      "export { CompanionDetailsService } from './companionDetails';",
      "export { MOBILE_DEVICE_LINK_TIMING, shouldSuppressTransientDisconnect, updateDeliveryEstimateAdaptive, effectivePongMissLimit, effectiveRequestTimeoutMs, hardenDeviceLinkClient } from './deviceLinkStability';",
      "export { groupHomeRows, homeTask, canMarkTaskUnread, inboxGroups, resolveHomeProjectOrder, orderHomeGroups, readHomeDisplay, matchesHomeDisplay, ERROR_BADGE_EXPIRY_MS, activityFields } from './homeList';",
      "export { createPrReadSupport, refusedPrReadChannel } from './prReadSupport';",
      "export { harmonyTransferCodec, gunzipBytesToText } from './transferCodec';",
      "export { readComposerPlugins, invalidateComposerPlugins } from './composerPlugins';",
      "export { projectMark, readTaskFiles, PREVIEW_TEXT_MAX_BYTES, PREVIEW_TEXT_FETCH_MAX_BYTES, isBinaryFilePath, isBinaryMime, isBinaryBytes, isBinaryText, chunkPreviewText } from './taskTools';",
      "export { planImageUploadPreprocess, renameForImagePreprocess } from './imagePreprocess';",
    ].join(' '),
    resolveDir: fileURLToPath(new URL('../entry/src/main/ets/services', import.meta.url)),
  },
  platform: 'node',
  format: 'esm',
  bundle: true,
  write: false,
  plugins: [{
    name: 'cn-parity-test-ports',
    setup(b) {
      b.onResolve({ filter: /^(@ohos\.security\.cryptoFramework|@ohos\.url|@ohos\.systemDateTime|@ohos\.util|\.\/cache|\.\/platform)$/ }, args => ({ path: args.path, namespace: 'port' }));
      b.onLoad({ filter: /.*/, namespace: 'port' }, args => ({
        contents: args.path === './cache'
          ? `const entries=new Map(); export function __resetTestCache(){entries.clear();} export async function openCache() { return {
              read:async k=>entries.get(JSON.stringify(k)), write:async(k,v)=>entries.set(JSON.stringify(k),v),
              forget:async(a,h)=>{for(const k of entries.keys()){const [owner,host]=JSON.parse(k);if(a===owner&&(!h||h===host)) entries.delete(k)}}}; }`
          : args.path === '@ohos.url'
            ? 'export default {URL, URLParams:URLSearchParams}'
            : args.path === '@ohos.security.cryptoFramework'
              ? `import {randomBytes, createHash} from 'node:crypto'; export default {createRandom:()=>({generateRandomSync:n=>({data:randomBytes(n)})}),createMd:()=>{const md=createHash('sha256');return {updateSync:b=>md.update(b.data),digestSync:()=>({data:md.digest()})}}}`
              : args.path === '@ohos.systemDateTime'
                ? 'export default { getUptime:()=>performance.now(), TimeType:{ACTIVE:1} }'
                : args.path === '@ohos.util'
                  ? 'export default {generateRandomUUID:()=>crypto.randomUUID(),TextEncoder:class { encodeInto(s){return Buffer.from(s)} },Base64Helper:class {encodeToStringSync(b){return b.toString("base64")} decodeSync(s){return Buffer.from(s,"base64url")}}, TextDecoder:{create:()=>({decodeWithStream:b=>b.toString()})}}'
                  : `export let accountUrl,directoryUrl,relayUrl,request,patchSelfName,downloadAvatarBytes,deviceIdentity,homeDisplayPreferences,readSession,saveSession,createSocket;
                     export function __syncHarmonyPorts(){const p=globalThis.harmonyPorts||{};accountUrl=p.accountUrl;directoryUrl=p.directoryUrl;relayUrl=p.relayUrl;request=p.request;patchSelfName=p.patchSelfName;downloadAvatarBytes=p.downloadAvatarBytes;deviceIdentity=p.deviceIdentity;homeDisplayPreferences=p.homeDisplayPreferences;readSession=p.readSession;saveSession=p.saveSession;createSocket=p.createSocket;}
                     __syncHarmonyPorts();`,
      }));
    },
  }],
});

const mod = await import('data:text/javascript;base64,' + Buffer.from(bundled.outputFiles[0].text).toString('base64'));
const roomUuid = n => 'aa000000-0000-4000-8000-' + String(n).padStart(12, '0');

function resetEnv(t, ports = {}) {
  globalThis.harmonyPorts = ports;
  mod.__syncHarmonyPorts();
  mod.__resetTestCache();
  mod.clearMarkdownCaches();
  mod.invalidateComposerPlugins();
  mod.setFeedbackResources(undefined);
  t.after(() => {
    globalThis.harmonyPorts = {};
    mod.__syncHarmonyPorts();
    mod.__resetTestCache();
    mod.setFeedbackResources(undefined);
    delete globalThis.harmonyPorts;
  });
  return mod;
}

test('ACP plugin-engine compatibility, provider/model picker normalization, and RPC error diagnostics', async t => {
  const { Workspace } = resetEnv(t);
  let view;
  const app = new Workspace(value => { view = value; });
  app.session = { id: 'owner' };
  app.cache = { read: async () => undefined, write: async () => {}, forget: async () => {} };
  const host = 'desktop-acp';
  const task = 'acp-task-1';
  const acpRow = { id: task, workingDir: 'E:/repo', agentKind: 'acp', model: 'gemini-4-neon', providerId: 'acp-plugin:_root__cindy-antigravity-acp:agy', permissionMode: 'ask' };

  const calls = [];
  app.client = {
    invoke: async (_peer, { channel, args }) => {
      calls.push([channel, args]);
      if (channel === 'local-db:sessions:get') return { ok: true, result: acpRow };
      if (channel === 'maker:input:enqueue') {
        if (args[1]?.createOpts?.agentKind === 'acp') {
          return { ok: false, error: { code: 'IPC_ERROR', message: '[PERMISSION_DENIED] Plugin engine input requires the Worker Lead computer' } };
        }
        return { ok: true, result: { pendingQueue: [], inputDeliveryVersion: 1 } };
      }
      if (channel === 'maker:get-new-maker-defaults') {
        assert.ok(['codex', 'claude-code', 'pi'].includes(args[0]), 'defaults requires built-in agentKind');
        return { ok: true, result: { selectedAgentKind: 'acp', model: 'gpt-5', providerId: 'openai', permissionMode: 'ask' } };
      }
      if (channel === 'maker:list-available-agents') return { ok: true, result: ['codex'] };
      if (channel === 'maker:provider:list') return { ok: true, result: { providers: [] } };
      if (channel === 'maker:list-plugin-engines') return { ok: false, error: { code: 'CHANNEL_NOT_ALLOWED', message: 'unsupported' } };
      if (channel === 'maker:get-capabilities') {
        assert.ok(['codex', 'claude-code', 'pi'].includes(args[0]), 'capabilities requires built-in agentKind');
        return { ok: true, result: { permissionModes: [{ id: 'ask', label: 'Ask' }], availableModels: [] } };
      }
      if (channel === 'maker:scan-at-resources') {
        assert.ok(['codex', 'claude-code', 'pi'].includes(args[0]), 'scan-at-resources requires built-in agentKind');
        return { ok: true, result: { items: [{ type: 'file', name: 'README.md', relPath: 'README.md' }] } };
      }
      if (channel === 'maker:list-agent-commands') throw new Error('maker:list-agent-commands must not be called for acp');
      if (channel === 'maker:list-agent-skills') {
        assert.equal(args[0], 'acp');
        return { ok: true, result: { skills: [{ name: 'plan', description: 'Plan skill' }] } };
      }
      if (channel === 'maker:get-context-usage') {
        assert.equal(args[1].agentKind, 'claude-code');
        return { ok: true, result: { contextTokens: 1000, maxContextTokens: 100000 } };
      }
      if (channel === 'local-db:messages:estimatedSessionValue') return { ok: true, result: {} };
      return { ok: false, error: { code: 'IPC_ERROR', message: '[INVALID_PARAMS] bad fixture' } };
    },
  };

  app.ready = true;
  app.taskRow = acpRow;
  app.show({ device: host, linked: true, task, taskDirectory: 'E:/repo', taskTools: true, agent: 'acp', model: 'gemini-4-neon', provider: acpRow.providerId });

  await app.send('继续排查');
  assert.equal(calls.find(([ch]) => ch === 'maker:input:enqueue')[1][1].createOpts.agentKind, 'claude-code');

  const actions = app.taskActions();
  const pluginCaps = await actions.capabilities();
  assert.equal(pluginCaps.supportsOrcaWorkerPermissionMode, false);
  assert.deepEqual(pluginCaps.planMode, { supported: false });
  assert.deepEqual(pluginCaps.permissionModes.map(mode => mode.id), ['ask', 'bypassPermissions']);
  assert.ok((await actions.usage(true)).context);
  assert.equal((await actions.palette('@READ')).length, 1);
  assert.equal((await actions.palette('/pl')).length, 1);

  assert.deepEqual(await app.readOptions('model', app.version, 'acp'), []);
  assert.deepEqual((await app.readOptions('permission', app.version, 'acp')).map(mode => mode.id), ['ask', 'bypassPermissions']);

  app.show({ task: '' });
  app.beginNew();
  await app.configureNew();
  assert.equal(view.agent, 'codex');

  await assert.rejects(
    app.requestHost(app.client, host, 'maker:set-model', ['x'], () => {}),
    err => err.code === 'INVALID_PARAMS' && err.channel === 'maker:set-model' && err.message.includes('INVALID_PARAMS') && err.message.includes('maker:set-model'),
  );

  // Strict maker:provider:list retainedModel guard & acp <-> built-in switching
  const pApp = new Workspace(() => {});
  pApp.session = { id: 'owner' };
  pApp.cache = { read: async () => null, write: async () => {} };
  const pCalls = [];
  const strictDesktopProviderList = args => {
    const retained = args?.[0]?.retainedModel;
    if (retained !== undefined) {
      const { agent, modelId, providerId } = retained || {};
      if (!['claude-code', 'codex', 'pi'].includes(agent) || typeof modelId !== 'string' || !modelId ||
          (providerId !== null && (typeof providerId !== 'string' || !providerId))) {
        const err = new Error('INVALID_PARAMS');
        err.code = 'INVALID_PARAMS';
        throw err;
      }
    }
    return {
      providers: [{
        id: 'openai', name: 'OpenAI', connected: true, agents: ['codex'], routing: { codex: {} },
        models: { codex: [{ id: 'gpt-5', name: 'GPT-5', efforts: [] }] },
      }],
    };
  };
  pApp.invoke = async (ch, args) => {
    pCalls.push([ch, args]);
    if (ch === 'maker:provider:list') return strictDesktopProviderList(args);
    if (ch === 'maker:list-plugin-engines') return [{ key: 'antigravity', name: 'Antigravity', models: [{ id: 'gemini-3.1-pro', displayName: 'Gemini 3.1 Pro' }] }];
    if (ch === 'maker:get-new-maker-defaults') return { selectedAgentKind: 'codex', providerId: '', model: '' };
    return [];
  };

  pApp.show({ device: 'host', task: 't-acp', linked: true, agent: 'acp', model: 'gemini-3.1-pro', provider: 'acp-plugin:antigravity' });
  const acpOptions = await pApp.preferences('model');
  assert.equal(acpOptions.length, 2);
  assert.equal(acpOptions[0].summary, 'Google Gemini');
  assert.equal(acpOptions[0].targetAgent, 'acp');
  assert.equal(acpOptions[1].targetAgent, 'codex');
  assert.equal(pCalls.find(([ch]) => ch === 'maker:provider:list')[1][0]?.retainedModel, undefined);

  pCalls.length = 0;
  pApp.ready = true;
  await pApp.applyPreference('model', acpOptions[1].id);
  assert.deepEqual(pCalls.find(([ch]) => ch === 'maker:switch-session-agent')[1], ['t-acp', 'codex', 'gpt-5', 'openai', null, false]);
  assert.equal(pApp.state.agent, 'codex');

  pCalls.length = 0;
  pApp.resetTask();
  pApp.show({ device: 'host', task: '', linked: true });
  pApp.beginNew();
  await pApp.configureNew();
  assert.equal(pCalls.find(([ch]) => ch === 'maker:provider:list')[1][0]?.retainedModel, undefined);

  pCalls.length = 0;
  assert.equal(await pApp.canCreateWithModel('codex', 'openai', '', false, pApp.version), false);
  assert.equal(pCalls.find(([ch]) => ch === 'maker:provider:list')[1][0]?.retainedModel, undefined);

  pCalls.length = 0;
  pApp.cancelNew();
  pApp.show({ device: 'host', task: 't-codex', linked: true, agent: 'codex', model: 'gpt-5', provider: '' });
  assert.equal((await pApp.preferences('model')).length, 1);
  assert.equal(pCalls.find(([ch]) => ch === 'maker:provider:list')[1][0]?.retainedModel, undefined);

  pCalls.length = 0;
  const unifiedSnap = await pApp.loadModelPicker();
  assert.equal(unifiedSnap.options.length, 2);
  assert.ok(unifiedSnap.options.some(o => o.kind === 'plugin' && o.agent === 'acp' && o.model === 'gemini-3.1-pro'));
  assert.ok(unifiedSnap.options.some(o => o.kind === 'model' && o.agent === 'codex' && o.model === 'gpt-5'));
});

test('mobile protocol parity: capabilities, event batching, durable enqueue, refusal recovery, and diagnostics redaction', async t => {
  const { Workspace, controllerCapabilitiesFor, sharedTaskHostPeer } = resetEnv(t);
  const sameAccountCaps = controllerCapabilitiesFor('desktop-1');
  assert.ok(sameAccountCaps.includes('background-link-v1'));
  assert.ok(sameAccountCaps.includes('maker-event-batch-v1'));
  assert.ok(sameAccountCaps.includes('session-text-snapshot-v1'));
  assert.ok(sameAccountCaps.includes('unsent-inputs-v1'));
  const scopedCaps = controllerCapabilitiesFor(sharedTaskHostPeer('st1', 'desktop-1'));
  assert.ok(!scopedCaps.includes('background-link-v1'));
  assert.ok(scopedCaps.includes('maker-event-batch-v1'));

  const store = new Map();
  let view;
  const app = new Workspace(next => { view = next; });
  const host = 'desktop-1';
  const task = 'task-dialogue-acp';
  app.session = { id: 'acct-1', name: 'Tester', refresh: 'ref' };
  app.cache = {
    read: async k => store.get(JSON.stringify(k)),
    write: async (k, v) => { if (v === null) store.delete(JSON.stringify(k)); else store.set(JSON.stringify(k), v); },
    forget: async () => store.clear(),
  };
  app.ready = true;
  app.deliverySupported = true;
  app.clearBoundaryMs = 1712345678000;
  app.show({ device: host, task, linked: true, agent: 'acp', provider: 'acp-plugin:cindy-antigravity-acp', model: 'gemini-3.1-pro' });

  const calls = [];
  let refuseNext = false;
  const sessionRow = {
    id: task, status: 'archived', workspaceKind: 'dialogue', workingDir: '',
    agentKind: 'acp', providerId: 'acp-plugin:cindy-antigravity-acp', model: 'gemini-3.1-pro', permissionMode: 'ask',
  };
  app.invoke = async (channel, args) => {
    calls.push([channel, args]);
    if (channel === 'local-db:sessions:get') return { ...sessionRow };
    if (channel === 'local-db:sessions:patch-meta') { Object.assign(sessionRow, args[1]); return { ...sessionRow }; }
    if (channel === 'maker:input:enqueue') {
      if (refuseNext) {
        refuseNext = false;
        throw Object.assign(new Error('PERMISSION_DENIED'), { code: 'PERMISSION_DENIED', inFlight: false });
      }
      return { sessionId: task, inputDeliveryVersion: 1, clearBoundaryMs: 1712345679000, pendingQueue: [{ clientId: args[1].clientId, text: args[1].text }] };
    }
    if (channel === 'maker:list-plugin-engines') {
      return [{
        key: 'cindy-antigravity-acp', providerId: 'acp-plugin:cindy-antigravity-acp', name: 'Antigravity',
        availability: { state: 'available' },
        models: [{ id: 'gemini-3.1-pro', displayName: 'Gemini 3.1 Pro', efforts: ['low', 'medium', 'high'], defaultEffort: 'high' }],
      }];
    }
    return {};
  };

  await app.send('  你好 Antigravity  ');
  assert.ok(calls.some(([ch, args]) => ch === 'local-db:sessions:patch-meta' && args[1].status === 'active'));
  const enq = calls.find(([ch]) => ch === 'maker:input:enqueue');
  assert.equal(enq[1][1].text, '你好 Antigravity');
  assert.equal(enq[1][1].durableDelivery, true);
  assert.equal(enq[1][1].createOpts.agentKind, 'claude-code');
  assert.equal(enq[1][2].expectedClearBoundaryMs, 1712345678000);
  assert.equal(view.queuedInputs, 1);
  assert.equal(app.clearBoundaryMs, 1712345679000);

  refuseNext = true;
  await assert.rejects(app.send('会被拒的一条'), err => err.code === 'PERMISSION_DENIED');
  assert.equal(app.pending, null);
  assert.equal(view.delivery, '');

  app.push('maker:event:batch', {
    sessionId: task,
    events: [
      { persistId: 'msg-live-1', event: { type: 'text', data: { text: '批量流式' } } },
      { persistId: 'msg-live-1', event: { type: 'text', data: { text: '输出正常' } } },
    ],
  });
  assert.equal(view.live, '批量流式输出正常');
  assert.equal(view.running, true);

  const acpModels = await app.readOptions('model', app.version, 'acp');
  assert.equal(acpModels.length, 1);
  assert.equal(acpModels[0].title, 'Gemini 3.1 Pro');

  app.recordDiagnostic('error', 'rpc', 'Bearer eyJhbGciOiJIUzI1NiJ9.eyJleHAiOjF9.sig phone 13812345678');
  const diagRows = app.settings.diagnosticSummary();
  const logRow = diagRows.find(r => r.label.includes('Recent Logs'));
  assert.ok(logRow && !logRow.value.includes('eyJhbGci') && logRow.value.includes('138****5678'));
  assert.ok(diagRows.some(r => r.label === 'Capabilities' && r.value.includes('background-link-v1')));
});

test('markdown rendering: official mobile parser, tables with <br> & colWidths, HTML entities, SVG XSS sanitization, incremental reuse & cache eviction', t => {
  const { messageBlocks, sanitizeSvgMarkup, clearMarkdownCaches, markdownCacheStats } = resetEnv(t);

  // 1. Nested bold-code, lists, headings, dividers, tables, code tokens
  const md = [
    '# 一级标题', '', '1. 已安装到 **`VOL-AL00`**（*测试* ~~旧版~~）', '2. 第二条继续',
    '   - 嵌套子项', '- [x] 已完成任务', '', '---', '', '```ts', 'const ok = true;', '```', '',
    '| 列A | 列B |', '| --- | --- |', '| **粗体** | `code` |',
  ].join('\n');
  const blocks = messageBlocks(md, false, false);
  assert.equal(blocks.find(b => b.kind === 'heading')?.level, 1);
  const lists = blocks.filter(b => b.kind === 'list');
  assert.equal(lists.length, 4);
  const boldCode = lists[0].inlines.find(s => s.text === 'VOL-AL00');
  assert.ok(boldCode && boldCode.bold && boldCode.code && !lists[0].inlines.some(s => s.text.includes('`')));
  assert.ok(lists[0].inlines.some(s => s.text === '测试' && s.italic));
  assert.ok(lists[0].inlines.some(s => s.text === '旧版' && s.strike));
  assert.equal(lists[2].depth, 1);
  assert.equal(lists[3].checked, true);
  assert.ok(blocks.some(b => b.kind === 'divider'));
  assert.ok(blocks.find(b => b.kind === 'code')?.tokens?.some(tok => tok.text === 'const' && tok.kind === 'keyword'));
  const tbl = blocks.find(b => b.kind === 'table');
  assert.ok(tbl?.cellInlines?.[1]?.[0]?.some(s => s.text === '粗体' && s.bold));
  assert.ok(tbl?.cellInlines?.[1]?.[1]?.some(s => s.text === 'code' && s.code));

  // 2. Tables with <br> tags, preserved code `<br>`, row normalization & aligned colWidths
  const brTable = messageBlocks([
    '| 时间节点 | 深圳华强 `000062` (昨收 29.34) | 备注 |',
    '| --- | --- | --- |',
    '| `09:16 → 09:19:29`<br>(可撤单试盘期) | `29.80` **(+1.57%)** <br />匹配 368 手托单 | 保留 `<br>` 代码 |',
    '| `09:24 → 09:25:00`<BR/>(最终定格) | `28.00` **(-4.57%)** |',
  ].join('\n'), false, false)[0];
  assert.equal(brTable.kind, 'table');
  assert.equal(brTable.rows[2].length, 3);
  assert.equal(brTable.rows[1][0], '09:16 → 09:19:29\n(可撤单试盘期)');
  assert.equal(brTable.rows[1][2], '保留 <br> 代码');
  assert.ok(!brTable.text.includes('<br'));
  assert.ok(brTable.colWidths.length === 3 && brTable.colWidths.every(w => w >= 96 && w <= 220));

  // 3. Safe HTML entities decode in prose but stay literal in code
  const entBlocks = messageBlocks('A&nbsp;&amp;&nbsp;&lt;B&gt; &quot;C&quot; &#39;D&#39; `code &amp; &lt;tag&gt;`', false, false);
  assert.equal(entBlocks[0].text, 'A & <B> "C" \'D\' code &amp; &lt;tag&gt;');
  assert.equal(entBlocks[0].inlines.find(s => s.code).text, 'code &amp; &lt;tag&gt;');

  // 4. SVG fence rendering & XSS sanitization; unclosed streaming SVG stays code
  const dirtySvg = '<svg viewBox="0 0 200 100" onload="alert(1)"><script>evil()</script><rect width="200" height="100" fill="#123456" onclick="x()"/><a href="javascript:alert(2)"><text>Hi</text></a></svg>';
  const clean = sanitizeSvgMarkup(dirtySvg);
  assert.ok(clean.includes('xmlns="http://www.w3.org/2000/svg"') && !clean.includes('<script') && !clean.includes('onload=') && !clean.includes('onclick=') && !clean.includes('javascript:'));
  const svgBlock = messageBlocks('Diagram:\n```svg\n' + dirtySvg + '\n```\nDone.', false, false).find(b => b.kind === 'svg');
  assert.ok(svgBlock && svgBlock.aspect === 2 && !svgBlock.svg.includes('<script'));
  const unclosedSvg = messageBlocks('```svg\n<svg viewBox="0 0 100 100"><circle r="10"/>', false, false);
  assert.equal(unclosedSvg[0].kind, 'code');

  // 5. Incremental prefix reuse + cache eviction
  clearMarkdownCaches();
  assert.deepEqual(markdownCacheStats(), { blocks: 0, streams: 0 });
  const first = messageBlocks('# Title\n\nFirst paragraph.\n\nSecond', false, false);
  const second = messageBlocks('# Title\n\nFirst paragraph.\n\nSecond paragraph grows cleanly.', false, false);
  assert.equal(second[0], first[0]);
  assert.equal(second[1], first[1]);
  assert.equal(second[2].text, 'Second paragraph grows cleanly.');
  assert.ok(markdownCacheStats().blocks >= 2 && markdownCacheStats().streams >= 1);
  clearMarkdownCaches();
  assert.deepEqual(markdownCacheStats(), { blocks: 0, streams: 0 });
});

test('companion & home unread green dots: initial baseline, desktop watermark, live activity, read acks, and offline read replay', async t => {
  const { Workspace, Companions, HomeDevices } = resetEnv(t);

  // 1. Initial baseline seeding (lastReadAt=0) vs new reply vs local markCompanionRead & desktop lastReadAt
  const store1 = new Map();
  const invokes = [];
  const botRow = { key: JSON.stringify(['mac', 'bot-1']), host: 'mac', id: 'bot-1', title: '看盘助手', revision: 'r1', phase: 'completed', lastReplyAt: 1000, lastReadAt: 0, updated: 2000 };
  const app1 = {
    session: { id: 'u1' }, locale: 'zh-CN', available: () => true, show: () => {},
    cache: { read: async k => store1.get(JSON.stringify(k)), write: async (k, v) => { store1.set(JSON.stringify(k), v); } },
    home: { peers: new Map([['mac', { id: 'mac', opened: true, bots: { rows: [botRow] }, groups: { rows: [] }, call: async (ch, args) => { invokes.push([ch, args]); return { effects: [] }; } }]]) },
  };
  const comps1 = new Companions(app1);
  app1.companions = comps1;
  comps1.rows();
  await comps1.readStateLoading;
  assert.equal(comps1.rows()[0].badge, 'idle');
  botRow.lastReplyAt = 3000;
  assert.equal(comps1.rows()[0].badge, 'done');
  comps1.markCompanionRead('mac', 'bot-1', 3000);
  assert.equal(comps1.rows()[0].badge, 'idle');
  assert.equal(invokes[0][0], 'maker:remote-resources:invoke');
  assert.equal(invokes[0][1][0].actionId, 'read');
  botRow.lastReplyAt = 4000;
  assert.equal(comps1.rows()[0].badge, 'done');
  botRow.lastReadAt = 4000;
  assert.equal(comps1.rows()[0].badge, 'idle');

  // 2. Preserves desktop unread watermark (lastReadAt > 0 & lastReplyAt > lastReadAt) & refreshes on live activity/patch
  const store2 = new Map();
  let botsRefreshed = 0;
  const bot2 = { key: JSON.stringify(['mac', 'bot-2']), host: 'mac', id: 'bot-2', title: 'Cindy Dev', sessionId: 'sess-bot-2', phase: 'completed', lastReplyAt: 5000, lastReadAt: 2000, updated: 5000 };
  const peer2 = { id: 'mac', owner: 'u1', opened: true, loaded: true, rows: new Map(), signals: new Map(), schedules: new Map(), fetched: new Set(), truncated: new Set(), bots: { rows: [bot2], refresh: () => { botsRefreshed++; } }, groups: { rows: [] } };
  const app2 = {
    session: { id: 'u1' }, locale: 'zh-CN', state: { devices: [] }, available: () => true, show: () => {}, report: () => {},
    cache: { read: async k => store2.get(JSON.stringify(k)), write: async (k, v) => { store2.set(JSON.stringify(k), v); } },
  };
  const home2 = new HomeDevices(app2);
  t.after(() => home2.clear(false));
  home2.peers.set('mac', peer2);
  app2.home = home2;
  const comps2 = new Companions(app2);
  app2.companions = comps2;
  comps2.rows();
  await comps2.readStateLoading;
  assert.equal(comps2.rows()[0].badge, 'done');
  home2.push('mac', 'local-db:sessions:activity', { sessionId: 'sess-bot-2', phase: 'running' });
  assert.equal(comps2.rows()[0].badge, 'running');
  home2.push('mac', 'local-db:sessions:activity', { sessionId: 'sess-bot-2', phase: 'completed' });
  await pause(300);
  assert.equal(botsRefreshed, 1);
  assert.equal(comps2.rows()[0].badge, 'done');
  home2.push('mac', 'local-db:sessions:patched', { sessionId: 'sess-bot-2', patch: { updatedAt: '2026-12-08T10:30:00.000Z' } });
  await pause(300);
  assert.equal(botsRefreshed, 2);

  // 3. Home task green dot clears on explicit markTaskRead, openTask, live viewing completion, and offline read replay
  let state;
  const ws = new Workspace(next => { state = next; }, true);
  ws.session = { id: 'owner' };
  ws.cache = { read: async () => null, write: async () => {} };
  const calls = [];
  const peer = {
    id: 'host', owner: 'owner', loaded: true, filter: 'active',
    rows: new Map([
      ['t1', { id: 't1', title: 'Task One', status: 'active', updatedAt: '2026-12-08T10:00:00Z' }],
      ['t2', { id: 't2', title: 'Task Two', status: 'active', updatedAt: '2026-12-08T10:01:00Z' }],
      ['t9', { id: 't9', title: 'Offline Read Test', status: 'active', updatedAt: '2026-12-08T10:02:00Z' }],
    ]),
    signals: new Map([
      ['t1', { sessionId: 't1', isTurnRunning: false, activityPhase: 'completed', activityAttention: true }],
      ['t2', { sessionId: 't2', isTurnRunning: false, activityPhase: 'completed', activityAttention: true }],
      ['t9', { sessionId: 't9', isTurnRunning: false, activityPhase: 'completed', activityAttention: true }],
    ]),
    schedules: new Map([
      ['t1', { allStopped: false, following: false, running: false, unreadCount: 1, hasUnreadFailedRun: false, unreadRunIds: ['run-1'] }],
      ['t9', { allStopped: false, following: false, running: false, unreadCount: 1, hasUnreadFailedRun: false, unreadRunIds: ['run-9'] }],
    ]),
    fetched: new Set(['active']), truncated: new Set(),
    call: async (channel, args) => { calls.push({ channel, args }); return { ok: true }; },
  };
  ws.home.peers.set('host', peer);
  ws.show({ relay: 'online', device: 'host', linked: true, devices: [{ id: 'host', title: 'Desktop', online: true }], tasks: [{ id: 't1', title: 'Task One' }, { id: 't2', title: 'Task Two' }], liveHosts: ['host'] });
  await ws.home.publish(peer);
  assert.equal(state.homeIndex.find(r => r.id === 't2')?.rightStatus, 'done');

  await ws.markTaskRead('host', 't2');
  assert.equal(state.homeIndex.find(r => r.id === 't2')?.rightStatus, 'time');
  assert.ok(calls.some(c => c.channel === 'notification:clear-session-attention' && c.args[0] === 't2' && c.args[1] === 'explicit'));

  ws.client = {
    isLinkReady: () => true,
    invoke: async (_host, { channel, args }) => {
      calls.push({ channel, args });
      if (channel === 'local-db:sessions:get') return { ok: true, result: { id: 't1', title: 'Task One', status: 'active' } };
      if (channel === 'local-db:messages:list' || channel === 'maker:get-pending-interactions') return { ok: true, result: [] };
      if (channel === 'maker:list-active') return { ok: true, result: { sessions: [{ sessionId: 't1', isTurnRunning: false, activityPhase: 'completed', activityAttention: true }] } };
      return { ok: true, result: { ok: true } };
    },
  };
  await ws.openTask('t1');
  await pause(30);
  assert.equal(state.homeIndex.find(r => r.id === 't1')?.rightStatus, 'time');
  assert.ok(calls.some(c => c.channel === 'maker:schedule:mark-run-read' && c.args[0] === 'run-1'));

  const clearBefore = calls.filter(c => c.channel === 'notification:clear-session-attention' && c.args[0] === 't1').length;
  ws.home.push('host', 'local-db:sessions:activity', { sessionId: 't1', phase: 'completed', attention: true });
  await pause(350);
  assert.equal(state.homeIndex.find(r => r.id === 't1')?.rightStatus, 'time');
  assert.equal(calls.filter(c => c.channel === 'notification:clear-session-attention' && c.args[0] === 't1').length, clearBefore + 1);

  // Offline optimistic read clear + stale activity immunity + reconnect replay
  peer.call = async () => { throw Object.assign(new Error('offline'), { code: 'DEVICE_OFFLINE' }); };
  await ws.home.markSessionRead('host', 't9');
  assert.equal(ws.home.hasSessionUnread('host', 't9'), false);
  const replayed = [];
  peer.call = async (channel, args) => {
    if (channel === 'maker:list-active') return { sessions: [{ sessionId: 't9', isTurnRunning: false, activityPhase: 'completed', activityAttention: true }] };
    replayed.push({ channel, args });
    return { ok: true };
  };
  await ws.home.readActivity(peer, 0);
  assert.equal(ws.home.hasSessionUnread('host', 't9'), false);
  await ws.home.flushPendingReadReceipts('host');
  assert.ok(replayed.some(c => c.channel === 'notification:clear-session-attention' && c.args[0] === 't9'));
  assert.ok(replayed.some(c => c.channel === 'maker:schedule:mark-run-read' && c.args[0] === 'run-9'));
});

test('transfer codec, gzipped file reads, offline formula/diagram/drawio .gz assets, and WebP auto-icon fallback', async t => {
  const { harmonyTransferCodec, gunzipBytesToText, projectMark, readTaskFiles } = resetEnv(t);

  const payload = JSON.stringify({
    items: Array.from({ length: 120 }, (_, i) => ({
      id: 'sess-' + i, title: `弱网压缩测试 🚀🔥 第${i}条消息`, preview: 'Repeated UTF-8 JSON '.repeat(4),
    })),
  });
  for (const opts of [{ level: 0 }, { level: 6, strategy: zlibConstants.Z_FIXED }, { level: 9 }]) {
    const gz = gzipSync(Buffer.from(payload, 'utf8'), opts).toString('base64');
    assert.equal(harmonyTransferCodec.gunzipBase64(gz, payload.length + 16), payload);
  }
  const corrupt = Buffer.from(gzipSync(Buffer.from('hello world', 'utf8')));
  corrupt[corrupt.length - 5] ^= 0xff;
  assert.throws(() => harmonyTransferCodec.gunzipBase64(corrupt.toString('base64'), 1024), /crc/i);
  assert.throws(() => harmonyTransferCodec.gunzipBase64(gzipSync(Buffer.from('A'.repeat(200_000), 'utf8')).toString('base64'), 1024), RangeError);

  const dict = '{"channel":"maker:event:batch","sessionId":"task-1","events":[{"type":"text","data":{"text":"';
  const pushJson = JSON.stringify({ channel: 'maker:event:batch', sessionId: 'task-1', events: [{ type: 'text', data: { text: '增量推送字典压缩测试 ✨' } }] });
  const rawDeflated = deflateRawSync(Buffer.from(pushJson, 'utf8'), { dictionary: Buffer.from(dict, 'utf8') }).toString('base64');
  assert.equal(harmonyTransferCodec.inflateRawBase64(rawDeflated, 65536, dict), pushJson);
  assert.throws(() => harmonyTransferCodec.inflateRawBase64(rawDeflated, 10, dict), RangeError);

  // Real packaged gzipped offline assets inflate cleanly
  const rawBase = new URL('../entry/src/main/resources/rawfile/', import.meta.url);
  for (const [file, marker] of [
    ['answer-math.generated.html.gz', 'window.katex.render'],
    ['answer-diagram.generated.html.gz', 'mermaid.initialize'],
    ['answer-drawio.generated.html.gz', 'GraphViewer.createViewerForElement'],
  ]) {
    const gzBytes = readFileSync(new URL(file, rawBase));
    assert.ok(gzBytes.length > 1000 && gzBytes[0] === 0x1f && gzBytes[1] === 0x8b, `${file} must be valid gzip`);
    const html = gunzipBytesToText(gzBytes, 8 * 1024 * 1024);
    assert.ok(html.includes('window.paint=') && html.includes(marker));
  }

  const fileText = 'export const answer = "鸿蒙端弱网文件预览";\n'.repeat(120);
  const readRes = await readTaskFiles(async () => ({
    ok: true,
    data: { content: gzipSync(Buffer.from(fileText, 'utf8')).toString('base64'), contentEncoding: 'gzip', truncated: false },
  }), '/repo', 'index.ts', false);
  assert.equal(readRes.text, fileText);

  const autoIconArgs = [];
  const mark = await projectMark(async (ch, args) => {
    if (ch === 'sidebar-settings:get-project-aliases') {
      return { settingsSupported: true, settingsVersion: 6, platform: 'darwin', aliases: [], ownerStamp: { dataOwnerId: 'owner-1', ownerGeneration: 1 } };
    }
    if (ch === 'sidebar-settings:get-project-auto-icon') {
      autoIconArgs.push(args[0]);
      if (args[0].format === 'webp') throw Object.assign(new Error('invalid'), { code: 'INVALID_PARAMS' });
      return { image: 'data:image/png;base64,iVBORw0KGgo=', source: 'favicon.png', kind: 'local', candidate: false };
    }
  }, 'local:/repo', 'owner-1');
  assert.deepEqual(autoIconArgs, [{ projectKey: 'local:/repo', format: 'webp', maxSize: 96 }, { projectKey: 'local:/repo' }]);
  assert.equal(mark.image, 'data:image/png;base64,iVBORw0KGgo=');
});

test('weak-network & connection stability: adaptive timeouts, crossed-timeout, HOL suppression, caches, handoff & suspend recovery', async t => {
  const {
    Workspace, MOBILE_DEVICE_LINK_TIMING, shouldSuppressTransientDisconnect, updateDeliveryEstimateAdaptive,
    effectivePongMissLimit, effectiveRequestTimeoutMs, hardenDeviceLinkClient, readComposerPlugins, invalidateComposerPlugins,
  } = resetEnv(t);

  // 1. Adaptive heartbeat, request timeout, slow-bandwidth learning & transient disconnect suppression
  assert.equal(MOBILE_DEVICE_LINK_TIMING.pingIntervalMs, 10_000);
  assert.equal(MOBILE_DEVICE_LINK_TIMING.weakNetRequestTimeoutMs, 30_000);
  const nowMs = Date.now();
  const makeClient = (rttMs, reassembling = false, direct = false) => ({
    timing: { ...MOBILE_DEVICE_LINK_TIMING },
    monotonicNow: () => nowMs,
    getRelayRttMs: () => rttMs,
    usableDirectPath: () => direct,
    peerTransport: new Map([['host-1', {
      lastInboundPath: direct ? 'direct' : 'relay',
      rtt: { srttMs: rttMs },
      receive: new Map([['s1', { assemblies: reassembling ? new Map([['a1', { lastRelayProgressAt: nowMs - 1000, chunks: new Map([[0, 'x']]) }]]) : new Map() }]]),
    }]]),
  });
  assert.equal(effectivePongMissLimit(makeClient(120, false)), 1);
  assert.equal(effectivePongMissLimit(makeClient(650, false)), 3);
  assert.equal(effectivePongMissLimit(makeClient(650, true)), 4);
  assert.equal(effectiveRequestTimeoutMs(makeClient(100, false), 'host-1'), 15_000);
  assert.equal(effectiveRequestTimeoutMs(makeClient(1200, false), 'host-1'), 30_000);
  assert.equal(effectiveRequestTimeoutMs(makeClient(1200, true, true), 'host-1'), 15_000);

  const est = { deliveryBytesPerMs: 256 };
  updateDeliveryEstimateAdaptive(est, 100_000, 10_000, 2);
  assert.ok(est.deliveryBytesPerMs < 256 && est.deliveryBytesPerMs >= 2);
  assert.equal(shouldSuppressTransientDisconnect({ networkUnavailable: false, relay: 'reconnecting', issueKind: 'transport-timeout', confirmedHostOffline: false }), true);
  assert.equal(shouldSuppressTransientDisconnect({ networkUnavailable: true, relay: 'reconnecting', issueKind: 'auth-failed', confirmedHostOffline: false }), false);
  assert.equal(shouldSuppressTransientDisconnect({ networkUnavailable: false, relay: 'online', issueKind: 'peer-offline', confirmedHostOffline: true }), false);

  // 2. Crossed-timeout link-close preserves pendingLinkConfirmation & HOL cooling blocks small retransmits
  const pendingConf = { timer: 42, previousSendPhase: 'ready' };
  const peerState = { reliable: true, sendPhase: 'awaiting-confirm', receiveReady: false, acceptedInboundLinkOpen: { linkRequestId: 'lr-1' }, pendingLinkConfirmation: pendingConf, pending: new Map(), rtt: { srttMs: 120, rttvarMs: 30 }, receive: new Map() };
  let committed = false;
  const retried = [];
  const fakeClient = {
    timing: { ...MOBILE_DEVICE_LINK_TIMING, transportRetryIntervalMs: 2000 },
    peerTransport: new Map([['host-1', peerState]]),
    monotonicNow: () => nowMs,
    isPeerSendReady: () => true,
    commitReliableReceiveReady: (_src, p) => { p.receiveReady = true; committed = true; },
    markPeerLinkDown(p) { p.acceptedInboundLinkOpen = null; p.pendingLinkConfirmation = null; p.sendPhase = 'down'; p.receiveReady = false; },
    dispatchEnvelope(env) { if (env.kind === 'link-close') this.markPeerLinkDown(this.peerTransport.get(env.src)); },
    handleTransportAck() { peerState.pendingLinkConfirmation = null; },
    retryPending(dst) { for (const [seq, item] of this.peerTransport.get(dst).pending) { if (Date.now() - item.lastSentAt >= 2000) retried.push(seq); } },
  };
  hardenDeviceLinkClient(fakeClient);
  fakeClient.dispatchEnvelope({ kind: 'link-close', src: 'host-1', payload: { reason: 'transport-timeout' } });
  assert.equal(peerState.pendingLinkConfirmation, pendingConf);
  fakeClient.handleTransportAck('host-1', 's1', 1);
  assert.equal(committed, true);
  peerState.pending.set(1, { sent: true, path: 'relay', bytes: 80_000, attempts: 1, lastSentAt: Date.now(), envelope: { payload: {} } });
  peerState.pending.set(2, { sent: true, path: 'relay', bytes: 200, attempts: 1, lastSentAt: Date.now() - 30_000, envelope: { payload: {} } });
  fakeClient.retryPending('host-1');
  assert.deepEqual(retried, []);

  // 3. Composer plugin omitIcons cache & fallback, schedule compact cooldown & coalescing, model backoff
  const modernCalls = [];
  const modernList = [{ manifest: { id: 'p1', name: 'P1', command: 'p1' }, enabled: true }];
  await readComposerPlugins(async (ch, args) => { modernCalls.push([ch, args]); return modernList; }, { owner: 'u1', host: 'mac-new', dir: '/proj' });
  await readComposerPlugins(async (ch, args) => { modernCalls.push([ch, args]); return modernList; }, { owner: 'u1', host: 'mac-new', dir: '/proj' });
  assert.equal(modernCalls.length, 1);
  assert.deepEqual(modernCalls[0], ['ghosts:composer-list', ['/proj', { iconRefs: 1, omitIcons: true }]]);
  invalidateComposerPlugins({ owner: 'u1', host: 'mac-new' });
  const legacyCalls = [];
  await readComposerPlugins(async (_ch, args) => {
    legacyCalls.push(args);
    if (args.length > 1) throw Object.assign(new Error('invalid'), { code: 'INVALID_PARAMS' });
    return modernList;
  }, { owner: 'u1', host: 'mac-old', dir: '/proj' });
  assert.deepEqual(legacyCalls, [['/proj', { iconRefs: 1, omitIcons: true }], ['/proj']]);

  const app = new Workspace(() => {}, true);
  app.session = { id: 'u1' };
  app.available = () => true;
  app.cache = { read: async () => undefined, write: async () => {}, draftTasks: async () => new Set() };
  app.home.scheduleEventCoalesceMs = 30;
  app.home.scheduleReconnectCooldownMs = 60_000;
  const scheduleCalls = [];
  let compactRejected = false;
  app.client = {
    openLink: async () => ({ capabilities: [] }),
    closeLink: () => {},
    invoke: async (_host, { channel, args }) => {
      if (channel === 'local-db:sessions:list') return { ok: true, result: [{ id: 's1', title: 'Task 1', status: 'active' }] };
      if (channel === 'maker:schedule:list') return { ok: true, result: [{ id: 'sch-1', name: 'Cron', status: 'active', targetSessionId: 's1' }] };
      if (channel === 'maker:schedule:list-sidebar-index-runs') {
        scheduleCalls.push(args);
        if (args[0]?.compact && !compactRejected) { compactRejected = true; return { ok: false, error: { code: 'INVALID_PARAMS', message: 'unexpected' } }; }
        return { ok: true, result: { runs: [] } };
      }
      if (channel === 'maker:list-active') return { ok: true, result: { sessions: [] } };
      return { ok: true, result: null };
    },
  };
  await app.home.load('mac-1', false, true);
  await pause(30);
  assert.deepEqual(scheduleCalls, [[{ compact: true }], []]);
  app.home.drop('mac-1');
  await app.home.load('mac-1', false, true);
  await pause(30);
  assert.equal(scheduleCalls.length, 2);
  app.home.push('mac-1', 'maker:schedule:event', { type: 'changed' });
  app.home.push('mac-1', 'maker:schedule:event', { type: 'resync' });
  await pause(60);
  assert.equal(scheduleCalls.length, 3);

  let providerCalls = 0, shouldFail = true;
  app.show({ relay: 'online', device: 'mac-1', linked: true, agent: 'claude-code', model: 'sonnet' });
  app.invoke = async ch => {
    if (ch !== 'maker:provider:list') return {};
    providerCalls++;
    if (shouldFail) throw Object.assign(new Error('timeout'), { code: 'INVOKE_TIMEOUT' });
    return { providers: [{ id: 'anthropic', name: 'Anthropic', connected: true, agents: ['claude-code'], routing: { 'claude-code': {} }, models: { 'claude-code': [{ id: 'sonnet', name: 'Sonnet' }] } }] };
  };
  await app.loadComposerModel();
  await app.loadComposerModel();
  assert.equal(providerCalls, 1);
  shouldFail = false;
  assert.ok((await app.readModels({ force: true })).some(o => o.model === 'sonnet'));
  assert.equal(app.modelBackoff.size, 0);

  // 4. Wi-Fi <-> 5G handoff, transient peer disconnect preservation, background grace & OS-suspend zombie recovery
  t.mock.timers.enable({ apis: ['setTimeout', 'Date'] });
  t.mock.timers.tick(1000);
  let urgentCalls = 0;
  const snapshots = [];
  const ws = new Workspace(s => snapshots.push(s), true);
  ws.session = { id: 'owner-1', name: 'Owner' };
  ws.id = 'phone-1';
  ws.cache = { read: async () => null, write: async () => {}, forget: async () => {} };
  ws.directoryReady = true;
  ws.avatarNoticeDelayMs = 3000;
  let status = 'online', restartedReason = '', stoppedOpts = null, connectNowReason = '', notifiedNetwork = 0;
  const bgInvokes = [];
  ws.client = {
    getStatus: () => status,
    getConnectionIssue: () => null,
    openLink: async () => ({ capabilities: [] }),
    closeLink: () => {},
    invoke: async (d, ch, a) => { bgInvokes.push([d, ch, a]); return { ok: true, result: {} }; },
    stop: opts => { stoppedOpts = opts; status = 'offline'; },
    connectNow: r => { connectNowReason = r; },
    restartConnection: r => { restartedReason = r; },
    notifyNetworkChanged: opts => { notifiedNetwork++; if (opts?.urgent) urgentCalls++; },
  };
  ws.setNetworkUnavailable(false);
  ws.notifyNetworkChanged();
  ws.notifyNetworkChanged();
  assert.equal(urgentCalls, 1);

  ws.ready = true;
  ws.show({
    relay: 'online', devices: [{ id: 'host-1', title: 'PC', platform: 'win32', offline: false }],
    device: 'host-1', task: 'task-1', linked: true, running: true,
    cards: [{ id: 'card-1', revision: 1, kind: 'permission', title: 'Approve', detail: '', questions: [] }],
    messages: [{ id: 'u1', clientId: 'u1', role: 'user', title: 'hello', createdAt: '2026-01-01T00:00:00.000Z' }],
  });
  ws.push('maker:event', { sessionId: 'task-1', persistId: 'p1', event: { type: 'text', data: { text: '正在流式回复的内容', isFinal: false } } });
  ws.peerClosed('host-1', 'transport-timeout');
  assert.equal(ws.state.reconnecting, true);
  assert.equal(ws.state.displayedLinkNotice, 'none');
  assert.equal(ws.state.running, true);
  assert.equal(ws.state.cards.length, 1);
  assert.equal(snapshots.at(-1).messages.at(-1).title, '正在流式回复的内容');

  const waitPromise = ws.waitUntilLinked(5000);
  t.mock.timers.tick(3000);
  assert.equal(ws.state.displayedLinkNotice, 'reconnecting');
  ws.ready = true;
  ws.show({ linked: true });
  assert.equal(await waitPromise, true);
  assert.equal(ws.state.displayedLinkNotice, 'none');

  ws.background();
  assert.ok(bgInvokes.some(([d, ch, a]) => d === 'host-1' && ch === 'device-link:unsubscribe' && a[0].topics.includes('session:task-1')));
  t.mock.timers.tick(2000);
  ws.foreground();
  assert.equal(stoppedOpts, null);
  assert.ok(notifiedNetwork >= 2);

  ws.background();
  t.mock.timers.tick(8500);
  assert.deepEqual(stoppedOpts, { retainResultCache: true });
  ws.foreground();
  assert.equal(connectNowReason, 'foreground');

  status = 'online';
  ws.bgStopGraceMs = 60_000;
  ws.background();
  t.mock.timers.tick(15_000);
  ws.foreground();
  assert.equal(restartedReason, 'foreground-suspend');
});

test('streaming coalesce, in-place provisional messageText sync, action-bar suppression, scheduled prompt & safety refusal', async t => {
  const { Workspace, TaskTextStream, messageActionRows, taskPage, isSafetyRefusalError, hasTrailingSafetyRefusal } = resetEnv(t);

  // 1. Batch coalesces 5 consecutive text deltas into 1 render; leading+trailing 50ms coalesce flushes immediately on isFinal
  let renders = 0, view;
  const batchApp = new Workspace(next => { renders++; view = next; });
  batchApp.session = { id: 'owner' };
  batchApp.show({ device: 'host', task: 't1', linked: true });
  renders = 0;
  batchApp.push('maker:event:batch', {
    sessionId: 't1',
    events: ['a', 'b', 'c', 'd', 'e'].map(text => ({ persistId: 'm0', event: { type: 'text', data: { text } } })),
  });
  assert.equal(renders, 1);
  assert.equal(view.live, 'abcde');

  const app = new Workspace(next => { renders++; view = next; }, false, { streamCoalesceMs: 50 });
  app.session = { id: 'owner' };
  app.show({ device: 'host', task: 't1', linked: true });
  renders = 0;
  app.push('maker:event', { sessionId: 't1', persistId: 'm1', event: { type: 'text', data: { text: 'H' } } });
  assert.equal(renders, 1);
  app.push('maker:event', { sessionId: 't1', persistId: 'm1', event: { type: 'text', data: { text: 'e' } } });
  app.push('maker:event', { sessionId: 't1', persistId: 'm1', event: { type: 'text', data: { text: 'llo' } } });
  assert.equal(renders, 1);
  await pause(70);
  assert.equal(renders, 2);
  assert.equal(view.live, 'Hello');
  app.push('maker:event', { sessionId: 't1', persistId: 'm1', event: { type: 'text', data: { text: 'Hello! Done', isFullText: true, isFinal: true } } });
  assert.equal(view.messages.at(-1).title, 'Hello! Done');

  // 2. Provisional history row syncs both title & messageText in place
  const stream = new TaskTextStream();
  const baseRows = [
    { id: 'u1', clientId: 'u1', role: 'user', title: 'hi', createdAt: '2026-01-01T00:00:00.000Z' },
    { id: 'history-live:p1', clientId: 'p1', role: 'assistant', title: 'Hel', messageText: 'Hel', streaming: true, createdAt: '2026-01-01T00:00:01.000Z' },
  ];
  stream.acceptHistory(baseRows);
  stream.update({ persistId: 'p1', event: { type: 'text', data: { text: 'lo world', isFinal: false } } });
  const projected = stream.project(baseRows);
  assert.equal(projected[1].title, 'Hello world');
  assert.equal(projected[1].messageText, 'Hello world');

  // 3. Streaming tail assistant action bar suppression, scheduled prompt & safety refusal
  const rows = [
    { id: 'u1', role: 'user', title: 'hi', messageText: 'hi', realUser: true },
    { id: 'a1', role: 'assistant', title: 'prev answer', messageText: 'prev answer' },
    { id: 'u2', role: 'user', title: 'next', messageText: 'next', realUser: true },
    { id: 'a2', role: 'assistant', title: 'partial reply', messageText: 'partial reply', streaming: true },
  ];
  assert.equal(messageActionRows(rows, true, true, false).find(r => r.id === 'a2')?.actions, undefined);
  assert.equal(messageActionRows(rows.map(r => ({ ...r, streaming: false })), false, true, false).find(r => r.id === 'a2')?.actions, true);

  const schedPage = taskPage([{
    id: 'm1', sessionId: 's1', role: 'user', createdAt: '2026-12-12T01:00:00Z',
    content: JSON.stringify({ text: 'Check morning A-share watchlist\nLine 2' }),
    agentMeta: { scheduledTrigger: true },
  }], 's1');
  assert.equal(schedPage[0].scheduledPrompt, true);
  assert.equal(schedPage[0].scheduledPreview, 'Check morning A-share watchlist');

  assert.equal(isSafetyRefusalError({ role: 'error', title: 'Output blocked by content safety policy' }), true);
  assert.equal(isSafetyRefusalError({ role: 'error', title: 'Network timeout' }), false);
  assert.equal(hasTrailingSafetyRefusal([{ id: 'u1', role: 'user', title: 'p', realUser: true }, { id: 'e1', role: 'error', title: 'safety policy violation' }]), true);
  assert.equal(hasTrailingSafetyRefusal([{ id: 'u1', role: 'user', title: 'p', realUser: true }, { id: 'e1', role: 'error', title: 'safety policy violation' }, { id: 'u2', role: 'user', title: 'r', realUser: true }, { id: 'a2', role: 'assistant', title: 'ok' }]), false);
});

test('agent media & file previews: markdown images, tool_result media dedupe, binary/oversize/chunk guards, image upload preprocess & progress', async t => {
  const {
    Workspace, messageBlocks, messageFileTarget, taskPage, historyFileReference, galleryItems,
    readTaskFiles, PREVIEW_TEXT_MAX_BYTES, PREVIEW_TEXT_FETCH_MAX_BYTES,
    isBinaryFilePath, isBinaryMime, isBinaryBytes, isBinaryText, chunkPreviewText,
    planImageUploadPreprocess, renameForImagePreprocess,
  } = resetEnv(t);

  // 1. Markdown images, outside-workdir targets & companion inline code paths
  const blobUrl = 'cindy-media://blobs/' + 'c'.repeat(64) + '.png';
  const imgBlocks = messageBlocks([
    '![远端图](https://example.invalid/a.png)', `![生成图](${blobUrl})`,
    '![工作区图](./charts/out.png)', '![外部图](file:///C:/Users/aw/Pictures/shot.png)',
  ].join('\n\n'), false, true, { workdir: 'E:\\ai\\proj', task: 'sess-1', cacheKey: 'msg-1' }).filter(b => b.kind === 'image');
  assert.equal(imgBlocks.length, 4);
  assert.equal(imgBlocks[0].imageFile.autoLoad, true);
  assert.equal(imgBlocks[1].imageFile.path, blobUrl);
  assert.equal(new URL(imgBlocks[2].imageFile.previewPath).searchParams.get('baseDir'), 'E:\\ai\\proj');
  assert.equal(imgBlocks[3].imageFile.autoLoad, false);
  assert.equal(new URL(imgBlocks[3].imageFile.path).searchParams.get('path'), 'C:/Users/aw/Pictures/shot.png');

  const winFile = messageFileTarget('file:///E:/ai/cindy/assets/amy4/deploy/install.sh#L11-L64', '', true);
  assert.equal(winFile.outsideWorkdir, true);
  assert.equal(winFile.line, 11);
  assert.equal(messageFileTarget('E:\\ai\\cindy\\assets\\', 'E:\\ai\\proj', true), undefined);
  assert.equal(messageFileTarget('../secret.txt', '/work', true), undefined);
  assert.equal(messageFileTarget('\\\\nas\\share\\secret.txt', 'E:\\ai\\proj', true), undefined);
  assert.equal(historyFileReference('E:\\outside\\report.pdf', 'sess-1', { workdir: 'E:\\ai\\proj' }), 'xdt-file://open?path=' + encodeURIComponent('E:\\outside\\report.pdf'));
  assert.equal(historyFileReference('../escape.txt', 'sess-1', { workdir: '/work' }), undefined);
  const compUrls = messageBlocks('已修改 `E:\\ai\\cindy\\assets\\install.sh` 和 `relative/only.sh`', false, true, { workdir: '', task: 'comp-1', cacheKey: 'm-comp' })
    .flatMap(b => (b.inlines || []).filter(s => s.url).map(s => s.url));
  assert.deepEqual(compUrls, ['E:\\ai\\cindy\\assets\\install.sh']);

  // 2. tool_result media & files surface outside collapsed work group and dedupe against assistant markdown
  const img1 = 'cindy-media://blobs/' + 'd'.repeat(64) + '.png';
  const img2 = 'xdt-image://sess-1/plot.png';
  const fileUrl = 'xdt-file://open?path=' + encodeURIComponent('E:\\ai\\proj\\report.pdf');
  const at = n => new Date(1700000000000 + n * 1000).toISOString();
  let view;
  const ws = new Workspace(v => { view = v; });
  ws.session = { id: 'owner' };
  ws.cache = { read: async () => null, write: async () => {} };
  ws.show({
    device: 'host', task: 'sess-1', linked: true,
    messages: taskPage([
      { id: 'm4', sessionId: 'sess-1', role: 'assistant', content: `已完成：![内嵌图](${img1})`, agentMeta: { turnCompleted: true }, createdAt: at(3) },
      { id: 'm3', sessionId: 'sess-1', role: 'tool_result', toolUseId: 'tu-1', content: JSON.stringify({ xdt_image_urls: [img1, img2], xdt_media_produced: [fileUrl] }), createdAt: at(2) },
      { id: 'm2', sessionId: 'sess-1', role: 'tool_use', toolUseId: 'tu-1', content: JSON.stringify({ toolName: 'draw', input: {} }), createdAt: at(1) },
      { id: 'm1', sessionId: 'sess-1', role: 'user', content: '画图', createdAt: at(0) },
    ], 'sess-1', { workdir: 'E:\\ai\\proj' }),
  });
  const toolMediaRow = view.messages.find(r => r.role === 'tool_media');
  assert.deepEqual(toolMediaRow.media.map(m => [m.path, m.image]), [[img2, true], [fileUrl, false]]);
  assert.equal(galleryItems(view.messages).some(f => f.path === img2), true);

  // 3. Binary/oversize/chunk guards & readAbsFile fallback
  assert.equal(isBinaryFilePath('E:\\build\\app.hap'), true);
  assert.equal(isBinaryFilePath('/tmp/index.ts'), false);
  assert.equal(isBinaryMime('application/octet-stream'), true);
  assert.equal(isBinaryMime('application/json'), false);
  assert.equal(isBinaryBytes(new Uint8Array([0x50, 0x4b, 0x03, 0x04, 0x00, 0x14])), true);
  assert.equal(isBinaryText('hello\u0000world'), true);
  assert.deepEqual(chunkPreviewText('x'.repeat(7500), 40, 3000).map(c => c.length), [3000, 3000, 1500]);

  let wsCalls = 0;
  ws.invoke = async (ch, args) => {
    wsCalls++;
    if (ch === 'text-file:read-preview') {
      if (args[0].filePath.endsWith('small.md')) return { success: true, data: '# Hello\n', size: 8 };
      if (args[0].filePath.endsWith('huge.log')) return { success: true, data: 'A'.repeat(PREVIEW_TEXT_MAX_BYTES + 1000) };
      if (args[0].filePath.endsWith('null.txt')) return { success: true, data: 'abc\u0000def' };
      return { success: true, transferRequired: true };
    }
    if (ch === 'device-link:media:fetch') {
      const url = args[0].url;
      assert.ok(url.includes('maxBytes=' + PREVIEW_TEXT_FETCH_MAX_BYTES));
      if (url.includes('blob.unknown')) return { size: 1024, mimeType: 'application/octet-stream', ossKey: 'k1' };
      if (url.includes('giant.log')) return { size: PREVIEW_TEXT_FETCH_MAX_BYTES + 1, mimeType: 'text/plain', ossKey: 'k2' };
      if (url.includes('stream.log')) return { size: PREVIEW_TEXT_MAX_BYTES + 500, mimeType: 'text/plain', ossKey: 'k3' };
      return { inlineBase64: Buffer.from('world').toString('base64'), size: 5, mimeType: 'text/plain' };
    }
    return {};
  };
  await assert.rejects(ws.readAbsFile('E:\\ai\\app.hap', () => true), /BINARY_FILE/);
  assert.equal(wsCalls, 0);
  assert.equal((await ws.readAbsFile('E:\\outside\\small.md', () => true)).text, '# Hello\n');
  assert.equal((await ws.readAbsFile('E:\\outside\\large.txt', () => true)).text, 'world');
  assert.equal((await ws.readAbsFile('E:\\logs\\huge.log', () => true)).truncated, true);
  await assert.rejects(ws.readAbsFile('E:\\logs\\null.txt', () => true), /BINARY_FILE/);
  await assert.rejects(ws.readAbsFile('E:\\logs\\blob.unknown', () => true), /BINARY_FILE/);
  await assert.rejects(ws.readAbsFile('E:\\logs\\giant.log', () => true), /OVERSIZE/);
  let disposed = false;
  ws.attachmentUrl = async () => 'https://example.invalid/signed';
  ws.native = {
    downloadFilePreview: async () => ({ path: '/tmp/stream.log', dispose: async () => { disposed = true; } }),
    readPreviewBytes: async (_p, limit) => Buffer.from('B'.repeat(limit)).buffer,
  };
  assert.equal((await ws.readAbsFile('E:\\logs\\stream.log', () => true)).truncated, true);
  assert.equal(disposed, true);
  await assert.rejects(readTaskFiles(async () => ({ ok: true, data: { content: 'hi\u0000bin' } }), '/w', 'a.dat', false), /BINARY_FILE/);

  // 4. Image preprocess planner + live upload progress %
  assert.equal(planImageUploadPreprocess({ mimeType: 'image/gif', size: 5_000_000, width: 3000, height: 2000 }), null);
  assert.deepEqual(planImageUploadPreprocess({ mimeType: 'image/jpeg', size: 6_000_000, width: 4000, height: 3000 }), { resize: { width: 2048, height: 1536 }, format: 'jpeg', mimeType: 'image/jpeg', quality: 80 });
  assert.equal(renameForImagePreprocess('IMG_001.HEIC', 'jpeg'), 'IMG_001.jpg');

  let resolveUpload;
  ws.ready = true;
  ws.native = {
    pickFile: async () => ['file://docs/big.zip'],
    uploadFile: (_ctx, _uri, _tok, transfer) => new Promise(resolve => {
      transfer.onProgress?.(42, 420, 1000);
      resolveUpload = () => resolve({ id: 'oss-1', name: 'big.zip', size: 1000, sha256: 'a'.repeat(64), mimeType: 'application/zip' });
    }),
  };
  const addPromise = ws.addFile('file');
  await pause(15);
  assert.ok(view.transfer.includes('42%'));
  resolveUpload();
  await addPromise;
  assert.equal(view.transfer, '');
});

test('companion chat commands, inline queue steer/edit/reorder/anchors, PR read-support cache, non-vision guard & recentProjects cache', async t => {
  const { Workspace, createPrReadSupport, refusedPrReadChannel, modelControls } = resetEnv(t);

  // 1. Companion slash palette (unbounded), @ trigger, /goal /learn /compact /clear, block /side & deleteTask
  const calls = [];
  const ws = new Workspace(() => {});
  ws.session = { id: 'owner' };
  ws.cache = { read: async () => undefined, write: async () => {} };
  ws.ready = true;
  ws.botSession = true;
  ws.companion = { key: 'host-1:bot-1', id: 'bot-1', host: 'host-1', title: '终端工程师' };
  ws.taskRow = { id: 'bot-sess-1', source: 'bot', status: 'active', workingDir: 'E:\\ai\\cindy', agentKind: 'pi' };
  ws.show({ account: 'owner', device: 'host-1', task: 'bot-sess-1', linked: true, running: false, taskTools: false, taskWorkdir: 'E:\\ai\\cindy', agent: 'pi', taskCompanion: ws.companion });

  const hiddenItem = { clientId: 'remote-exec-bg:bg-1', text: '[bg]', persistedContent: JSON.stringify({ text: '[bg]' }), chatMessage: { content: '[bg]' } };
  let hostQueue = [], locked = [], steerUnsupported = false;
  let movedArgs = null, steeredArgs = null, removedArgs = null, resolveEnqueue, workdirCalls = 0, refreshCount = 0;
  const projection = () => ({ pendingQueue: hostQueue.slice(), queueEditLocks: locked.slice(), steerUnsupported });
  ws.requestHost = async (_c, _h, ch, args) => {
    if (ch === 'maker:input:set-edit-lock' && args[2] === false) { locked = locked.filter(id => id !== args[1]); ws.push('maker:input:projection', projection()); return projection(); }
    return {};
  };
  ws.invoke = async (ch, args) => {
    calls.push({ ch, args });
    if (ch === 'maker:remote-resources:get') return { ref: args[0].ref, links: [{ rel: 'conversation', target: { kind: 'session', sessionId: 'bot-sess-1' } }] };
    if (ch === 'local-db:sessions:get') return ws.taskRow;
    if (ch === 'local-db:messages:list') return [];
    if (ch === 'maker:list-agent-commands') return { success: true, commands: [{ kind: 'agent-builtin', name: 'compact', description: '压缩' }] };
    if (ch === 'maker:list-agent-skills') return { success: true, skills: Array.from({ length: 35 }, (_, i) => ({ kind: 'agent-skill', name: i === 0 ? 'code-review' : `skill-${i}`, description: 'd' })) };
    if (ch === 'maker:list-desktop-commands') return { success: true, commands: [{ kind: 'desktop', name: 'learn', description: 'l' }, { kind: 'desktop', name: 'goal', description: 'g' }, { kind: 'desktop', name: 'side', description: 's' }] };
    if (ch === 'maker:scan-at-resources') return { success: true, items: [{ type: 'file', name: 'README.md', relPath: 'README.md' }] };
    if (ch === 'learn:start') return { runId: 'learn-1' };
    if (ch === 'maker:goal:get-status') return null;
    if (ch === 'maker:input:clear-session') return { clearBoundaryMs: 1700000123456, pendingQueue: [] };
    if (ch === 'maker:input:enqueue') {
      return new Promise(resolve => { resolveEnqueue = () => { ws.push('maker:input:projection', { pendingQueue: [] }); hostQueue = [hiddenItem, args[1]]; resolve(projection()); }; });
    }
    if (ch === 'maker:input:get-projection') { refreshCount++; return projection(); }
    if (ch === 'maker:input:set-edit-lock') { locked = args[2] ? [args[1]] : []; ws.push('maker:input:projection', projection()); return projection(); }
    if (ch === 'maker:input:update-content') { hostQueue = hostQueue.map(r => r.clientId === args[1] ? args[2] : r); return projection(); }
    if (ch === 'maker:input:move') {
      movedArgs = args;
      if (args[3]?.afterClientId) throw Object.assign(new Error('shifted'), { code: 'PRECONDITION_FAILED' });
      const idx = hostQueue.findIndex(r => r.clientId === args[1]);
      if (idx >= 0) { const [item] = hostQueue.splice(idx, 1); hostQueue.splice(args[2], 0, item); }
      return projection();
    }
    if (ch === 'maker:input:steer') { steeredArgs = args; hostQueue = hostQueue.filter(r => r.clientId !== args[1].clientId); return true; }
    if (ch === 'maker:input:remove') { removedArgs = args; hostQueue = hostQueue.filter(r => r.clientId !== args[1]); return projection(); }
    if (ch === 'local-db:recent-workdirs:list') { workdirCalls++; return [{ path: '/repo/one' }, { path: '/repo/two' }]; }
    return { ok: true };
  };

  const actions = ws.taskActions();
  const slashItems = await actions.palette('/');
  const names = slashItems.map(i => i.title);
  assert.ok(slashItems.length >= 35 && names.includes('/clear') && names.includes('/compact') && names.includes('/code-review') && names.includes('/learn') && names.includes('/goal'));
  assert.equal(names.includes('/side'), false);
  assert.equal((await actions.palette('@READ'))[0].title, 'README.md');
  assert.equal(await actions.desktopCommand('/learn 规范'), 'learn');
  assert.equal(await actions.desktopCommand('/goal 验证'), 'goal');
  assert.equal(await actions.desktopCommand('/compact 精简'), 'compact');
  assert.equal(await actions.desktopCommand('/clear'), 'clear');
  assert.equal(ws.clearBoundaryMs, 1700000123456);
  await assert.rejects(actions.desktopCommand('/side 追问'));
  await assert.rejects(actions.deleteTask());

  // 2. Inline queue send, edit, anchor-based reorder, steer, steerUnsupported, cancel & worker block
  ws.show({ running: true, agent: 'claude-code' });
  ws.taskRow = { ...ws.taskRow, agentKind: 'claude-code' };
  ws.editDraft('第二条排队消息');
  const sendPromise = ws.send('第二条排队消息');
  await pause(10);
  assert.equal(ws.state.sendingMessage?.title, '第二条排队消息');
  resolveEnqueue();
  await sendPromise;
  const firstId = ws.state.queue[0].id;
  assert.equal(await actions.editQueue(firstId), '第二条排队消息');
  await actions.saveQueue(firstId, '修改后的排队消息');
  assert.equal(ws.state.queue[0].title, '修改后的排队消息');

  hostQueue = [hiddenItem, hostQueue[1], { clientId: 'c3', text: '第三条', persistedContent: JSON.stringify({ text: '第三条' }), chatMessage: { content: '第三条' } }];
  await actions.refreshQueue();
  await actions.moveQueue('c3', 'up');
  assert.deepEqual(movedArgs, ['bot-sess-1', 'c3', 1, { beforeClientId: firstId }]);
  const beforePrecond = refreshCount;
  await actions.moveQueue('c3', 'down');
  assert.ok(refreshCount >= beforePrecond + 1);

  assert.equal(await actions.moveQueue('c3', 'steer'), false);
  assert.equal(steeredArgs[1].clientId, 'c3');
  steerUnsupported = true;
  ws.push('maker:input:projection', { ...projection(), queueInteractionLocks: ['execution-pause'] });
  assert.equal(ws.state.steerUnsupported, true);
  assert.equal(ws.state.paused, true);
  assert.equal(ws.state.queue[0].steer, false);
  await actions.moveQueue(firstId, 'remove');
  assert.deepEqual(removedArgs, ['bot-sess-1', firstId]);
  assert.equal(ws.state.queue.length, 0);

  ws.taskRow = { ...ws.taskRow, orcaRole: 'worker' };
  await assert.rejects(ws.taskActions().refreshQueue());

  // 3. PR read-support cache, non-vision image guard & recentProjects 3s cache
  assert.equal(refusedPrReadChannel({ code: 'DEVICE_LINK_CHANNEL_NOT_ALLOWED' }, 'git-context:pr-refs:list'), 'git-context:pr-refs:list');
  const support = createPrReadSupport();
  let prAttempts = 0;
  await assert.rejects(() => support.guard('dev-1', 'gen-1', 'git-context:pr-refs:list', async () => { prAttempts++; throw Object.assign(new Error('no'), { code: 'CHANNEL_NOT_ALLOWED' }); }));
  await assert.rejects(() => support.guard('dev-1', 'gen-1', 'git-context:pr-refs:list', async () => { prAttempts++; return []; }));
  assert.equal(prAttempts, 1);
  assert.equal((await support.guard('dev-1', 'gen-2', 'git-context:pr-refs:list', async () => { prAttempts++; return [{ url: 'https://github.com/o/r/pull/1' }]; })).length, 1);

  assert.equal(modelControls({ supportsImageInput: false, efforts: ['low'] }).supportsImageInput, false);
  ws.client = {};
  ws.state.attachments = [{ id: 'img-1', name: 'shot.png', image: true }];
  ws.state.modelInfo = { id: 'm1', title: 'TextOnly', model: 'text-only', supportsImageInput: false };
  await assert.rejects(() => ws.sendOnce('check screenshot', false), err => err.feedbackKey === 'image_input_unsupported');

  assert.deepEqual(await ws.recentProjects(), ['/repo/one', '/repo/two']);
  assert.deepEqual(await ws.recentProjects(), ['/repo/one', '/repo/two']);
  assert.equal(workdirCalls, 1);
});

test('companion dispatched sub-tasks, inline session/project deep-link chips, botLetter collapse, V1 botCollaboration, CompanionDetailsService & mergePage', async t => {
  const {
    Workspace, CompanionDetailsService, taskPage, taskWorkRows, messageActionRows,
    enrichCompanionRows, startedTaskFromTool, hasMessageContent, homeTask, mergePage,
    messageBlocks, attachSessionLinkTitles, parseSessionLinkTarget,
  } = resetEnv(t);

  // 1. Inline cindy://session/... & xdt-maker://session/... chips, bare title resolution & non-session cindy://project/... plain-text fallback
  const linkMd = '刚刚在 [coatdesk](cindy://project/E%3A%2Fai%2Fcoatdesk) 启动了 [CoatDesk一期实机后端：SQLite入库](cindy://session/sub-1?device=host-2)，另外见 cindy://session/sub-2 和 xdt-maker://session/sub-1?message=msg-7 与 cindy://project/E%3A%2Fai%2Fautofilm';
  const linkedRows = attachSessionLinkTitles(
    [{ id: 'r-links', role: 'assistant', title: linkMd }],
    [{ id: 'sub-2', title: 'CoatDesk一期内核：单层光谱体检' }],
    [],
  );
  assert.deepEqual(linkedRows[0].sessionLinkTitles, { 'sub-2': 'CoatDesk一期内核：单层光谱体检' });
  const linkSpans = messageBlocks(linkMd, false, true, { sessionTitles: linkedRows[0].sessionLinkTitles })[0].inlines;
  const sessionSpans = linkSpans.filter(s => s.sessionLink);
  assert.equal(sessionSpans.length, 3);
  assert.equal(sessionSpans[0].text, '\u00a0↳\u00a0CoatDesk一期实机后端：SQLite入库\u00a0');
  assert.equal(sessionSpans[0].url, 'cindy://session/sub-1?device=host-2');
  assert.equal(sessionSpans[1].text, '\u00a0↳\u00a0CoatDesk一期内核：单层光谱体检\u00a0');
  assert.equal(sessionSpans[1].url, 'cindy://session/sub-2');
  assert.equal(sessionSpans[2].text, '\u00a0❝\u00a0引用消息\u00a0');
  assert.equal(sessionSpans[2].url, 'xdt-maker://session/sub-1?message=msg-7');
  // Non-session project deep links render clean display names as plain text (no clickable url)
  assert.ok(linkSpans.some(s => s.text === 'coatdesk' && !s.url));
  assert.ok(linkSpans.some(s => s.text === 'autofilm' && !s.url));
  assert.equal(parseSessionLinkTarget('cindycn://session/sub-9?device=h9')?.sessionId, 'sub-9');

  // 2. botLetter auto-collapse, reply target toggle, startedTaskFromTool (direct + Antigravity run_tool nesting + wrapped receipts)
  const nestedReceipt = JSON.stringify({
    tool_use_id: 'tu-1',
    content: [{ type: 'text', text: JSON.stringify({ ok: true, target_session_id: 'child-1', target_title: '光学膜系优化', wake_kind: 'created' }) }],
  });
  assert.deepEqual(startedTaskFromTool('send_to_session', {}, JSON.stringify({ ok: true, target_session_id: 's-9', target_title: 'Deploy', wake_kind: 'woke' })), { sessionId: 's-9', title: 'Deploy', created: false });
  assert.deepEqual(startedTaskFromTool('mcp_cindy_helper_run_tool', { name: 'call_tool', arguments: { name: 'send_to_session', args: { message: '开始' } } }, nestedReceipt), { sessionId: 'child-1', title: '光学膜系优化', created: true });
  assert.deepEqual(
    startedTaskFromTool('mcp__cindy_helper__run_tool', JSON.stringify({ name: 'send_to_session' }), { result: { ok: true, target_session_id: 'child-2', task_link: 'cindy://session/child-2?device=host-2', target_title: '远端校验', wake_kind: 'sent' } }),
    { sessionId: 'cindy://session/child-2?device=host-2', title: '远端校验', created: false },
  );

  const sid = 'buddy-chat';
  const rawDesc = [
    { id: 'r2', sessionId: sid, role: 'assistant', clientId: 'c-r2', createdAt: '2026-12-12T08:02:05Z', content: '已交给终端工程师。', agentMeta: { replyToClientId: 'c-u1', turnCompleted: true } },
    { id: 'tr2', sessionId: sid, role: 'tool_result', createdAt: '2026-12-12T08:02:02Z', toolUseId: 'tu-2', content: JSON.stringify({ tool_use_id: 'tu-2', content: JSON.stringify({ ok: true, target_session_id: 'child-running', target_title: '修复鸿蒙列表', wake_kind: 'created' }) }) },
    { id: 'tu2', sessionId: sid, role: 'tool_use', createdAt: '2026-12-12T08:02:01Z', toolUseId: 'tu-2', content: JSON.stringify({ toolName: 'mcp_cindy_helper_run_tool', input: { name: 'call_tool', arguments: { name: 'send_to_session', args: { message: '修 bug' } } } }) },
    { id: 'u2', sessionId: sid, role: 'user', createdAt: '2026-12-12T08:02:00Z', content: '修一下首页折叠' },
    { id: 'tr1', sessionId: sid, role: 'tool_result', createdAt: '2026-12-12T08:01:02Z', toolUseId: 'tu-1', content: nestedReceipt },
    { id: 'tu1', sessionId: sid, role: 'tool_use', createdAt: '2026-12-12T08:01:01Z', toolUseId: 'tu-1', content: JSON.stringify({ toolName: 'mcp_cindy_helper_run_tool', input: { name: 'send_to_session', arguments: { message: '算膜系' } } }) },
    { id: 'letter1', sessionId: sid, role: 'user', createdAt: '2026-12-12T08:01:00.500Z', content: '【完成汇报】\nBBR 已生效。', agentMeta: { origin: { kind: 'session', senderSessionId: 'term-sess', senderBotName: '终端工程师' } } },
    { id: 'u1', sessionId: sid, role: 'user', clientId: 'c-u1', createdAt: '2026-12-12T08:01:00Z', content: '派发膜系任务' },
  ];
  const parsed = taskPage(rawDesc, sid);
  assert.equal(parsed.find(r => r.id === 'letter1').botLetter, true);
  const worked = taskWorkRows(messageActionRows(parsed, false, false, false), false, new Set(), 'zh-CN', false);
  const enriched = enrichCompanionRows(parsed, worked, {
    showReplyTargets: true,
    companions: [{ key: 'h:bot-term', host: 'h', id: 'bot-term', title: '终端工程师', sessionId: 'term-sess' }],
    tasks: [
      { id: 'child-1', title: '光学膜系优化实时名', running: false, rightStatus: 'awaiting' },
      { id: 'child-running', title: '修复鸿蒙列表', running: true, rightStatus: 'running' },
    ],
  });
  const standaloneIdx = enriched.findIndex(r => r.role === 'bot_started_tasks');
  assert.ok(standaloneIdx >= 0 && standaloneIdx < enriched.findIndex(r => r.id === 'u2'));
  assert.equal(enriched[standaloneIdx].botStartedTasks[0].status, 'needs-action');
  assert.equal(enriched.find(r => r.id === 'letter1').botLetterSender, '终端工程师');
  assert.equal(enriched.find(r => r.id === 'r2').replyTarget?.clientId, 'c-u1');
  assert.equal(enriched.find(r => r.id === 'r2').botStartedTasks[0].status, 'running');

  // 3. V1 botCollaboration delegation cards reorder after intro prose & deduplicate against botTaskResults
  const collabResultMeta = {
    v: 1, role: 'delegation-result', delegationId: 'del-1', fromBotId: 'bot-a', fromBotName: '大总管',
    toBotId: null, toBotName: '后台任务', parentSessionId: sid, childSessionId: 'child-del-1', objective: '巡检资产库',
    result: { title: '资产库巡检', runSequence: 1, status: 'completed', text: '全部通过', artifacts: [] },
  };
  const v1Page = taskPage([
    { id: 'v1-final', sessionId: sid, role: 'assistant', createdAt: '2026-12-12T08:05:05Z', content: '巡检做完了。', agentMeta: { turnCompleted: true, botTaskResults: [collabResultMeta] } },
    { id: 'v1-res', sessionId: sid, role: 'assistant', createdAt: '2026-12-12T08:05:04Z', content: '', agentMeta: { botCollaboration: collabResultMeta } },
    { id: 'v1-intro', sessionId: sid, role: 'assistant', createdAt: '2026-12-12T08:05:02Z', content: '先开后台任务。' },
    { id: 'v1-req', sessionId: sid, role: 'assistant', createdAt: '2026-12-12T08:05:01Z', content: '', agentMeta: { botCollaboration: { v: 1, role: 'delegation-request', delegationId: 'del-1', fromBotId: 'bot-a', fromBotName: '大总管', toBotId: null, toBotName: '后台任务', parentSessionId: sid, childSessionId: 'child-del-1', objective: '巡检资产库' } } },
    { id: 'v1-u', sessionId: sid, role: 'user', createdAt: '2026-12-12T08:05:00Z', content: '巡检一下' },
  ], sid);
  assert.ok(hasMessageContent(v1Page.find(r => r.id === 'v1-req')));
  assert.ok(v1Page.findIndex(r => r.id === 'v1-intro') < v1Page.findIndex(r => r.id === 'v1-req'));
  const v1Enriched = enrichCompanionRows(v1Page, taskWorkRows(messageActionRows(v1Page, false, false, false), false, new Set(), 'zh-CN', false), {
    tasks: [{ id: 'child-del-1', title: '资产库巡检', running: true, rightStatus: 'running' }],
  });
  assert.equal(v1Enriched.some(r => r.id === 'v1-req' && r.companionTask?.status === 'running'), true);
  assert.equal(v1Enriched.some(r => r.id === 'v1-res'), false);

  // 4. companionRecentTasks attribution, openHostTask deep-link & homeIndex host resolution, mergePage chronological guard
  const mappedChild = homeTask({ id: 'child-99', title: '派发子任务', status: 'active', updatedAt: '2026-12-12T08:10:00Z', companion: { id: 'bot-a' }, createdBySession: { sessionId: sid } });
  const app = new Workspace(() => {}, true);
  app.state.device = 'host-1';
  app.state.linked = true;
  app.state.homeIndex = [
    { ...mappedChild, host: 'host-1' },
    { id: 'child-origin-only', host: 'host-3', title: '远端新建', status: 'active', updated: '2026-12-12T08:11:00Z', createdBySessionId: sid },
    { id: 'worker-skip', host: 'host-1', title: 'Worker', status: 'active', botId: 'bot-a', orcaRole: 'worker', updated: '2026-12-12T08:12:00Z' },
  ];
  assert.deepEqual(app.companionRecentTasks('host-1', 'bot-a', sid).map(r => r.id), ['child-origin-only', 'child-99']);
  let enteredId = '', openedDevice = '';
  app.openDevice = async h => { openedDevice = h; app.state.device = h; app.state.linked = true; };
  app.enterTask = async id => { enteredId = id; };
  await app.openHostTask('host-1', 'cindy://session/child-origin-only');
  assert.equal(openedDevice, 'host-3', 'openHostTask resolves listed host from homeIndex when URL omits ?device=');
  assert.equal(enteredId, 'child-origin-only');
  await app.openHostTask('host-1', 'host-2::child-remote-9');
  assert.equal(openedDevice, 'host-2');
  assert.equal(enteredId, 'child-remote-9');

  assert.deepEqual(
    mergePage([{ id: 'b', createdAt: '2026-12-08T10:05:00Z' }], [{ id: 'c', createdAt: '2026-12-08T10:06:00Z' }, { id: 'a', createdAt: '2026-12-08T10:01:00Z' }], true).map(r => r.id),
    ['a', 'b', 'c'],
  );

  // 5. CompanionDetailsService RPC contract
  const svc = new CompanionDetailsService({
    id: 'phone-self', session: { id: 'owner' }, authEpoch: 1, locale: 'zh-CN', available: () => true,
    client: {
      isLinkReady: () => true,
      invoke: async (_host, { channel, args }) => {
        if (channel === 'maker:remote-resources:invoke') {
          const req = args[0];
          if (req.actionId === 'management:settings') {
            if (req.input?.op === 'caps') return { ok: true, result: { result: { ok: true, value: { ops: ['channels.im.list', 'channels.im.listLanes'] } } } };
            if (req.input?.op === 'channels.im.list') return { ok: true, result: { result: { ok: true, value: { connections: [{ id: 'ch-1', botId: 'bot-1', channel: 'telegram', service: 'Telegram', identity: { username: '@ops_bot' } }] } } } };
            if (req.input?.op === 'channels.im.listLanes') return { ok: true, result: { result: { ok: true, value: { lanes: [{ sessionId: 'lane-1', name: '群组运维', chatId: '1001', kind: 'group' }] } } } };
          }
          return { ok: true, result: { ok: true, effects: [{ kind: 'toast', message: { key: 'saved', fallback: '已保存' } }] } };
        }
        if (channel === 'maker:bot-delegations:list') return { ok: true, result: { ok: true, delegations: [{ id: 'del-1', requestingBotId: 'bot-1', childSessionId: 'child-1', title: '脚本', status: 'completed', completedAt: 1700000005000, artifacts: [{ path: 'deploy/install.sh', status: 'added' }] }] } };
        if (channel === 'maker:companion-cloud:caps') return { ok: true, result: { companionCloud: 3 } };
        if (channel === 'maker:companion-cloud:targets') return { ok: true, result: [{ deviceId: 'dev-2', name: 'MacBook Pro', online: true, outdated: false }] };
        return { ok: true, result: {} };
      },
    },
  });
  assert.equal((await svc.runProfileAction('dev-1', 'bot-1', 'edit-profile', { name: '新名' }, 'rev-1')).message, '已保存');
  assert.equal((await svc.delegationArtifacts('dev-1', 'bot-1', 'sess-1')).glanceOutputs[0].name, 'install.sh');
  assert.equal((await svc.channelConnections('dev-1', 'bot-1')).connections[0].username, '@ops_bot');
  assert.equal((await svc.channelLanes('dev-1', 'bot-1', 'ch-1'))[0].name, '群组运维');
  assert.equal((await svc.cloudHomeTargets('dev-1')).targets[0].title, 'MacBook Pro');
});

test('group chats & settings parity: custom avatars, badge rules, cloud & host management, mentions, topics, hidden restore & off-page read ack', async t => {
  const { Workspace, Companions, ServerGroups, hostGroups } = resetEnv(t, { saveSession: async () => {} });

  // 1. Custom avatars on cloud & host groups + 3s transient avatar notice grace
  const groupId = roomUuid(901), selfId = roomUuid(902), botId = roomUuid(903), otherId = roomUuid(904);
  const sg = new ServerGroups();
  await sg.read(async path => {
    if (path.startsWith('/conversations?')) return [{ id: groupId, kind: 'group', state: 'joined', name: 'Ops Team', head: '1', revision: 1, updated_at: '2026-12-08T00:00:00Z', created_at: '2026-12-08T00:00:00Z', avatar_url: 'https://cdn.example.com/group.webp' }];
    if (path.endsWith('/snapshot')) return { room: { id: groupId, kind: 'group', state: 'joined', name: 'Ops Team', revision: 1, avatar_url: 'https://cdn.example.com/group.webp' }, members: [{ id: selfId, kind: 'human', name: 'Alice', role: 'owner', state: 'joined' }], messages: [], reads: [] };
    return [];
  }, { actor: { id: selfId, kind: 'human' }, capabilities: { groupAvatar: 1 } });
  assert.equal(sg.rows.get(groupId).cloudImage, 'https://cdn.example.com/group.webp');
  assert.equal(sg.rows.get(groupId).profile.supportsGroupAvatar, true);

  const hostGroupList = await hostGroups(async ch => ch === 'maker:remote-resources:manifest'
    ? { collections: [{ id: 'bot-groups', resourceKind: 'bot-group' }] }
    : { collectionId: 'bot-groups', items: [{ ref: { collectionId: 'bot-groups', kind: 'bot-group', id: 'g-local' }, display: { title: 'Local', avatar: { kind: 'url', value: 'https://cdn.example.com/local.png' }, teammateActivity: { phase: 'error' }, timestamp: 5000, lastReadAt: 5000 }, links: [] }] }, { id: 'mac' }, 'zh-CN');
  assert.equal(hostGroupList[0].cloudImage, 'https://cdn.example.com/local.png');

  const graceWs = new Workspace(() => {}, true);
  graceWs.session = { id: 'owner' };
  graceWs.avatarNoticeDelayMs = 40;
  graceWs.show({ relay: 'connecting', account: 'Alice', devices: [] });
  assert.equal(graceWs.state.displayedAvatarConnection, 'connected');
  await pause(70);
  assert.equal(graceWs.state.displayedAvatarConnection, 'connecting');
  graceWs.setNetworkUnavailable(true);
  assert.equal(graceWs.state.displayedAvatarConnection, 'offline');

  // 2. Cloud shared group settings, mentions, topics, hidden restore & off-page read ack recovery
  const apiCalls = [], hiddenCalls = [];
  let roomClosed = 0, failFirstAck = true, restoredGroup = '';
  const app = new Workspace(() => {}, true);
  app.session = { id: 'acct-gs', relay: 'https://relay.example.invalid' };
  const comps = new Companions(app);
  const profile = {
    title: 'Core Group', topic: 'V2', description: 'Desc', serverBacked: true, revision: 7, writable: true, archived: false, dissolvedAt: '', publicAddress: 'core-team',
    self: selfId, managerId: selfId, managerRole: 'owner', canInvite: true, canLeave: true, allowInvites: true, allowMemberInvites: true,
    allowMemberMentionAll: false, allowMentionAllBots: false, replyMode: 'mentioned', speakingMode: 'auto',
    supportsGroupAssistant: true, assistantEnabled: true, supportsPersonalMentionHistory: true, supportsMemberAvatar: true,
    supportsMemberInvites: true, supportsMemberMentionAll: true, supportsMentionAudiences: true, supportsNotificationSettings: true,
    supportsDissolve: true, supportsListRemoval: true, supportsGroupLeave: true, notificationMode: 'all',
    assistantComputers: [{ id: 'dev-1', name: 'Work Mac' }, { id: 'dev-2', name: 'Studio' }], assistantDeviceId: 'dev-1',
    members: [
      { id: selfId, kind: 'human', role: 'owner', isSelf: true, title: 'Alice' },
      { id: otherId, kind: 'human', role: 'member', title: 'Bob' },
      { id: botId, kind: 'bot', role: 'member', owned: true, guestAccess: 'chat', accessRevision: 2, title: 'Coder' },
    ],
  };
  const room = {
    group: true, server: true, id: groupId, key: 'group:server:' + groupId, host: '',
    messages: new Map([
      ['root-1', { id: 'root-1', seq: '12', interactive: true, createdAt: '2026-06-01T10:00:00Z', authorId: selfId, author: 'Alice', title: 'Release', replyCount: 2 }],
      ['root-2', { id: 'root-2', seq: '8', interactive: true, createdAt: '2026-06-01T09:50:00Z', authorId: otherId, author: 'Bob', title: 'Design', replyCount: 1 }],
    ]),
  };
  const gidHid = roomUuid(909);
  comps.open = room;
  comps.readStateLoaded = true;
  comps.groupProfile = () => profile;
  comps.groups.ready = true;
  comps.groups.self = selfId;
  comps.groups.rows.set(groupId, { id: groupId, key: room.key, host: '', group: true, title: 'Core Group', phase: 'error', unread: 2, mentioned: true, muted: false, updated: 300, profile, revision: 7, unreadByThread: new Map([['main', ['11', '12']], ['root-1', ['11']]]), mentionedSeqs: new Set(['11']) });
  comps.groups.hiddenRows = new Map([[gidHid, { id: gidHid, title: 'Archived Squad', avatar: '', updated: 100 }]]);
  comps.groups.rooms = new Map([[groupId, room]]);
  comps.groups.personal = { hidden: () => false, setHidden: async (_api, cid, hidden) => { hiddenCalls.push({ cid, hidden }); if (!hidden) restoredGroup = cid; } };
  comps.groups.sync = async () => { comps.groups.hiddenRows.clear(); };
  comps.refresh = async () => {};
  comps.publish = () => {};
  comps.close = () => { roomClosed++; };
  const mentionMsgId = roomUuid(905);
  comps.api = async (p, body, method, actor) => {
    apiCalls.push({ method: method || 'POST', path: p, body, actor });
    if (p.includes('/mentions?')) return { messages: [{ id: mentionMsgId, seq: '42', threadRootId: 'root-1', author: { name: 'Bob' }, content: [{ type: 'text', text: '@Alice review' }], createdAt: '2026-06-01T10:02:00Z' }], hasMore: false };
    if (p.endsWith('/read') && body.readSeq === '12' && failFirstAck) { failFirstAck = false; throw new Error('offline'); }
    return { ok: true };
  };
  app.companions = comps;

  assert.equal(comps.rows().find(r => r.id === groupId)?.badge, 'unread', 'group never shows exterior red error dot; unread @me shows unread');
  assert.equal(await app.groupInvitation(), 'https://share.cindy.com.cn/g/core-team');
  assert.equal(app.roomTopics()[0].mentioned, true);
  assert.equal((await app.groupMentions()).mentions[0].messageId, mentionMsgId);
  await app.markGroupMentionsRead([mentionMsgId]);
  await app.manageGroup('editProfile', '', JSON.stringify({ name: 'Core Team', topic: 'V3', description: 'Updated' }));
  await app.manageGroup('nickname', '', 'Alice (PM)');
  await app.manageGroup('notifications', '', 'mentions');
  await app.manageGroup('assistantDevice', '', 'dev-2');
  await app.manageGroup('botAccess', botId, 'tools');
  await app.manageGroup('removeOwnBot', botId);
  await app.manageGroup('replyMode', '', 'all');
  await app.manageGroup('speakingMode', '', 'sequential');
  await app.manageGroup('archive');
  await app.manageGroup('hide');
  await app.manageGroup('leave');
  await app.manageGroup('dissolve');
  assert.equal(roomClosed, 4);
  assert.ok(apiCalls.some(c => c.path.endsWith('/bot-access') && c.body.access === 'tools'));
  assert.ok(apiCalls.some(c => c.path.endsWith('/dissolve') && c.actor === selfId));
  assert.deepEqual(hiddenCalls, [{ cid: groupId, hidden: true }]);

  assert.equal(await comps.restoreHiddenGroup(gidHid), true);
  assert.equal(restoredGroup, gidHid);
  // Off-page read ack retry queue (re-seed row after dissolve/leave mutations above)
  comps.groups.rows.set(groupId, { id: groupId, key: room.key, host: '', group: true, title: 'Core Group', phase: 'idle', unread: 2, mentioned: true, muted: false, updated: 300, profile, revision: 7, unreadByThread: new Map([['main', ['11', '12']]]), mentionedSeqs: new Set(['11']) });
  comps.open = room;
  comps.seenMessage('root-1', room.key, '');
  comps.close = Companions.prototype.close.bind(comps);
  comps.close();
  await pause(20);
  assert.equal(comps.pendingReadAcks.get(groupId + ':main')?.seq, '12');
  await comps.flushPendingReadAcks();
  assert.equal(comps.pendingReadAcks.size, 0);

  // 3. Host-backed local group management
  const hostCalls = [];
  const hostProfile = { title: 'Local Squad', writable: true, serverBacked: false, replyMode: 'all', speakingMode: 'auto', members: [{ id: 'b1', kind: 'bot', title: 'B1' }, { id: 'b2', kind: 'bot', title: 'B2' }, { id: 'b3', kind: 'bot', title: 'B3' }] };
  app.available = () => true;
  app.home = { peers: new Map([['host-a', { groupAction: async (gid, actionId, input) => { hostCalls.push({ gid, actionId, input }); return { ok: true }; }, groups: { refresh: async () => {} }, bots: { rows: [{ id: 'b1', title: 'B1' }, { id: 'b4', title: 'B4' }] } }]]) };
  comps.open = { group: true, id: 'local-g1', key: 'group:host-a:local-g1', host: 'host-a', messages: new Map() };
  comps.groupProfile = () => hostProfile;
  comps.readRoom = async () => {};
  comps.close = () => {};
  comps.rows = () => [{ id: 'b1', host: 'host-a', title: 'B1', group: false }, { id: 'b4', host: 'host-a', title: 'B4', group: false }];
  await app.manageGroup('rename', '', 'Local Squad 2');
  await app.manageGroup('invite', 'b4');
  await app.manageGroup('remove', 'b3');
  assert.ok(hostCalls.some(c => c.actionId === 'update' && c.input.name === 'Local Squad 2'));
  assert.ok(hostCalls.some(c => c.actionId === 'set-members' && c.input.botIds.includes('b4')));
  hostProfile.members = [{ id: 'b1', kind: 'bot', title: 'B1' }, { id: 'b2', kind: 'bot', title: 'B2' }];
  await assert.rejects(app.manageGroup('remove', 'b2'));
  await app.manageGroup('delete');
  assert.ok(hostCalls.some(c => c.actionId === 'delete'));
});

test('Orca Lead running indicator across local/remote workers & desktop viewer input-v1 monotonic sequence/offer retry', async t => {
  const { Workspace, controllerCapabilitiesFor, CONTROLLER_CAPABILITY_ORCA_WORKER_ACTIVITY_V1, sharedTaskHostPeer } = resetEnv(t);
  assert.ok(controllerCapabilitiesFor('mac-a').includes(CONTROLLER_CAPABILITY_ORCA_WORKER_ACTIVITY_V1));
  assert.ok(!controllerCapabilitiesFor(sharedTaskHostPeer('st1', 'desktop-1')).includes(CONTROLLER_CAPABILITY_ORCA_WORKER_ACTIVITY_V1));

  const app = new Workspace(() => {}, true);
  app.session = { id: 'owner' };
  app.available = () => true;
  app.cache = { read: async () => undefined, write: async () => {}, draftTasks: async () => new Set() };
  const hostRows = {
    'mac-a': [{ id: 'lead-1', title: 'L1', status: 'active', orcaRole: 'lead' }, { id: 'w-local', title: 'WL', status: 'active', orcaRole: 'worker', orcaLeadSessionId: 'lead-1' }, { id: 'lead-remote', title: 'LR', status: 'active', orcaRole: 'lead' }],
    'mac-b': [{ id: 'w-remote', title: 'WR', status: 'active', orcaRole: 'worker', orcaRemoteLead: { leadDeviceId: 'mac-a', leadSessionId: 'lead-remote' } }],
    'mac-legacy': [{ id: 'lead-old', title: 'LO', status: 'active', orcaRole: 'lead' }, { id: 'w-old', title: 'WO', status: 'active', orcaRole: 'worker', orcaLeadSessionId: 'lead-old' }],
  };
  app.client = {
    openLink: async host => ({ capabilities: host === 'mac-legacy' ? [] : [CONTROLLER_CAPABILITY_ORCA_WORKER_ACTIVITY_V1] }),
    closeLink: () => {},
    invoke: async (host, { channel }) => ({ ok: true, result: channel === 'local-db:sessions:list' ? (hostRows[host] || []) : null }),
  };
  await Promise.all([app.home.load('mac-a'), app.home.load('mac-b'), app.home.load('mac-legacy')]);
  const findRow = (h, id) => app.state.homeIndex.find(r => r.host === h && r.id === id);
  app.home.push('mac-a', 'local-db:sessions:activity', { sessionId: 'w-local', phase: 'running' });
  assert.equal(findRow('mac-a', 'lead-1').running, true);
  app.home.push('mac-b', 'local-db:sessions:activity', { sessionId: 'w-remote', phase: 'running' });
  assert.equal(findRow('mac-a', 'lead-remote').running, true);
  app.home.push('mac-legacy', 'local-db:sessions:activity', { sessionId: 'w-old', phase: 'running' });
  assert.equal(findRow('mac-legacy', 'lead-old').running, false);

  // Desktop viewer monotonic input sequence & offer retry without settings
  const desk = new Workspace(() => {});
  desk.session = { id: 'owner' };
  desk.show({ device: 'host', task: 'task', linked: true, taskTools: true });
  const inputSeqs = [], offerPayloads = [];
  desk.client = {
    async invoke(_host, { args: [op] }, _timeout, { beforeDispatch }) {
      beforeDispatch();
      if (op.op === 'capabilities') return { ok: true, result: { version: 1, enabled: true, canControl: true, autoControl: false, videoSettings: true, systemAudio: true, cursorOverlay: true, displays: [{ id: 'd1', name: 'Main', width: 1920, height: 1080 }] } };
      if (op.op === 'start') return { ok: true, result: { lease: 'lease-1', display: { id: 'd1', width: 1920, height: 1080 }, controlling: false } };
      if (op.op === 'control') return { ok: true, result: { controlling: op.enabled === true } };
      if (op.op === 'offer') {
        offerPayloads.push(op);
        if (op.sdp === 'locked-sdp') return { ok: false, error: { message: 'DESKTOP_LOCK_SCREEN_SERVICE_REQUIRED' } };
        return (op.settings || op.cursorOverlay) ? { ok: false, error: { code: 'INVALID_REQUEST' } } : { ok: true, result: { sdp: 'answer-sdp' } };
      }
      if (op.op === 'input') { inputSeqs.push(op.sequence); return { ok: true, result: { ok: true } }; }
      return { ok: true, result: {} };
    },
  };
  const viewer = desk.taskDesktop();
  await viewer.connect();
  assert.equal(await viewer.control(true), true);
  assert.equal(viewer.nextSequence(), 1);
  await viewer.input([{ kind: 'move', x: 0.5, y: 0.5 }]);
  assert.deepEqual(inputSeqs, [2]);
  assert.equal(await viewer.offer('offer-sdp', { fps: 60, quality: 'hd', audio: true }), 'answer-sdp');
  assert.equal(offerPayloads.length, 2);
  assert.equal(offerPayloads[1].settings, undefined);
  await assert.rejects(viewer.offer('locked-sdp', { fps: 30, quality: 'auto' }), /DESKTOP_LOCK_SCREEN_SERVICE_REQUIRED/);
  assert.equal(offerPayloads.length, 3);
  await viewer.stop();
});

test('Windows lock-screen service errors retire the active viewer without mislabeling a timeout or stale offer', async () => {
  const pageSource = readFileSync(new URL('../entry/src/main/ets/pages/TaskDesktopPage.ets', import.meta.url), 'utf8');
  const methods = ['stream', 'frame', 'fail'].map(name => {
    const method = pageSource.match(new RegExp('^  private (?:async )?' + name + '\\([\\s\\S]*?^  }', 'm'));
    assert.ok(method, name);
    return method[0];
  });
  const bundle = await build({
    stdin: {
      contents: 'const $r = key => key; const setTimeout = callback => callback(); export class Page {' + methods.join('\n') + '}',
      loader: 'ts',
    },
    format: 'esm', write: false,
  });
  const { Page } = await import('data:text/javascript;base64,' + Buffer.from(bundle.outputFiles[0].text).toString('base64'));
  const locked = new Error('DESKTOP_LOCK_SCREEN_SERVICE_REQUIRED');
  const makePage = () => Object.assign(new Page(), {
    viewer: { iceServers: async () => '[]', offer: async () => { throw locked; }, frame: async () => { throw locked; } },
    rtcEpoch: 1, webReady: true, web: { runJavaScript: async () => {} },
    syncWebViewLayout() {}, webValue: async expr => expr === 'takeOffer()' ? 'sdp' : 'connecting',
    stop() { this.viewer = undefined; },
  });
  for (const action of ['stream', 'frame']) {
    const page = makePage();
    await page[action](page.viewer);
    assert.equal(page.problem, 'app.string.task_desktop_lock_screen_required', action);
    assert.equal(page.viewer, undefined);
    assert.equal(page.netTransport, undefined);
  }
  const stale = makePage();
  stale.viewer.offer = async () => { stale.rtcEpoch++; throw locked; };
  const active = stale.viewer;
  await stale.stream(active);
  assert.equal(stale.viewer, active);
  assert.equal(stale.problem, undefined);
  const fallback = makePage();
  fallback.viewer.offer = async () => { throw new Error('DESKTOP_VIDEO_TIMEOUT'); };
  fallback.lastFrame = Date.now() - 61_000;
  const firstAttempt = fallback.lastFrame;
  await fallback.stream(fallback.viewer);
  assert.equal(fallback.lastFrame, firstAttempt);
  assert.equal(fallback.netTransport, 'screenshots');
  assert.equal(fallback.problem, undefined);
  fallback.viewer.frame = async () => '';
  await fallback.frame(fallback.viewer);
  assert.equal(fallback.problem, 'app.string.task_desktop_frame_timeout');
  const resources = new URL('../entry/src/main/resources/', import.meta.url);
  for (const locale of ['base', 'de', 'en_US', 'es', 'fr', 'ja', 'ko', 'lzh', 'pt_BR', 'pt_PT', 'zh_TW']) {
    const strings = JSON.parse(readFileSync(new URL(locale + '/element/string.json', resources), 'utf8')).string;
    assert.ok(strings.find(item => item.name === 'task_desktop_lock_screen_required')?.value.includes('Windows'), locale);
    assert.ok(strings.find(item => item.name === 'task_desktop_frame_timeout')?.value.trim(), locale);
  }
});

test('home list & inbox parity, usage dashboard/quotas, chat entry cache coalescing & companion fast-entry', async t => {
  const {
    Workspace, HomeDevices, buildUsageDashboard, extractModelQuotas, providerBrand,
    readHomeDisplay, matchesHomeDisplay, activityFields, ERROR_BADGE_EXPIRY_MS, groupHomeRows, inboxGroups, resolveHomeProjectOrder, orderHomeGroups,
  } = resetEnv(t);

  // 1. Default hideBuddies, projectOrder='custom' (matching Desktop fresh-install default so Dialogue stays at bottom), 4h error expiry, project & inbox grouping
  const defDisplay = readHomeDisplay();
  assert.equal(defDisplay.hideBuddies, true);
  assert.equal(defDisplay.projectOrder, 'custom');
  assert.equal(readHomeDisplay(JSON.stringify({ projectOrder: 'activity' })).projectOrder, 'custom');
  assert.equal(readHomeDisplay(JSON.stringify({ projectOrder: 'activity', projectOrderSet: true })).projectOrder, 'activity');
  assert.equal(matchesHomeDisplay({ id: 't1', teammate: true, status: 'active' }, defDisplay, 'active'), false);
  assert.equal(matchesHomeDisplay({ id: 't1', teammate: true, status: 'active' }, readHomeDisplay(JSON.stringify({ hideBuddies: false })), 'active'), true);

  const now = Date.parse('2026-12-12T10:00:00Z');
  assert.equal(activityFields({ activityPhase: 'error', activityAttention: true, updatedAt: now - 60_000 }, false, undefined, false, now).rightStatus, 'error');
  assert.equal(activityFields({ activityPhase: 'error', activityAttention: true, updatedAt: now - ERROR_BADGE_EXPIRY_MS - 10_000 }, false, undefined, false, now).rightStatus, 'time');
  assert.equal(activityFields({ activityPhase: 'error', activityAttention: true, updatedAt: now - ERROR_BADGE_EXPIRY_MS - 10_000 }, true, undefined, false, now).rightStatus, 'error');

  const sampleRows = [
    { id: 'p1', host: 'h1', project: '/repo/a', title: 'A1', status: 'active', updated: '2026-12-12T08:25:00Z', running: true, rightStatus: 'running' },
    { id: 'p2', host: 'h1', project: '/repo/a', title: 'A2', status: 'active', updated: '2026-12-12T08:20:00Z', rightStatus: 'time' },
    { id: 'd1', host: 'h1', project: '', title: 'Chat 1', status: 'active', updated: '2026-12-12T08:15:00Z', rightStatus: 'time' },
    { id: 'd2', host: 'h1', project: '', title: 'Chat 2', status: 'active', updated: '2026-12-12T08:12:00Z', rightStatus: 'time' },
    { id: 'p3', host: 'h1', project: '/repo/b', title: 'B1', status: 'archived', archivedAt: '2026-12-12T08:10:00Z', updated: '2026-12-12T08:10:00Z', rightStatus: 'time' },
  ];
  assert.deepEqual(inboxGroups(sampleRows, now).find(g => g.key === 'inbox-working')?.rows.map(r => r.id), ['p1']);
  assert.deepEqual(inboxGroups(sampleRows, now).find(g => g.key === 'inbox-archived')?.rows.map(r => r.id), ['p3']);
  // Default 3-tier grouping collects non-project dialogues into a collapsible 'dialogue' group when groupDialogue=true
  const grouped = groupHomeRows(sampleRows.slice(0, 4), true, false, false, ['h1'], [], true, true);
  assert.deepEqual(grouped.map(g => [g.kind, g.total]), [['project', 2], ['dialogue', 2]]);
  assert.equal(grouped[1].key, 'dialogue');
  // Turning groupDialogue off falls back to standalone task rows
  const ungroupedDialogue = groupHomeRows(sampleRows.slice(0, 4), true, false, false, ['h1'], [], true, false);
  assert.deepEqual(ungroupedDialogue.map(g => g.kind), ['project', 'task', 'task']);
  // Custom manual project order always places projects before dialogue group (even with empty manual list or Windows paths)
  const manualOrdered = orderHomeGroups([grouped[1], grouped[0]], []);
  assert.deepEqual(manualOrdered.map(g => g.kind), ['project', 'dialogue']);
  const winRows = [
    { id: 'd1', host: 'h1', title: 'New Dialogue', project: '', updated: '2026-12-12T10:00:00Z' },
    { id: 'p2', host: 'h1', title: 'CoatDesk', project: 'E:\\ai\\cindy\\assets\\coatdesk', updated: '2026-12-12T09:50:00Z' },
    { id: 'p1', host: 'h1', title: 'Amy4', project: 'E:\\ai\\cindy\\assets\\amy4', updated: '2026-12-12T09:00:00Z' },
  ];
  const winGroups = groupHomeRows(winRows, true, false, false, ['h1'], [], true, true);
  assert.equal(winGroups[0].kind, 'dialogue');
  const resolvedHostOrder = resolveHomeProjectOrder('activity', [], {
    h1: { available: true, authoritative: true, projectOrder: 'custom', manualPaths: ['e:/ai/cindy/assets/amy4', 'e:/ai/cindy/assets/coatdesk'] },
  }, 'h1');
  assert.equal(resolvedHostOrder.projectOrder, 'custom');
  const winOrdered = orderHomeGroups(winGroups, resolvedHostOrder.manual);
  assert.deepEqual(winOrdered.map(g => g.kind === 'project' ? g.head.id : g.kind), ['p1', 'p2', 'dialogue']);
  // When Desktop has no project-order.json (authoritative=false), fall back to viewer default ('custom') so Dialogue stays at bottom
  const unauthResolved = resolveHomeProjectOrder('custom', [], {
    h1: { available: true, authoritative: false, projectOrder: 'activity', manualPaths: [] },
  }, 'h1');
  assert.equal(unauthResolved.source, 'viewer');
  assert.equal(unauthResolved.projectOrder, 'custom');
  assert.deepEqual(orderHomeGroups(winGroups, unauthResolved.manual).map(g => g.kind === 'project' ? g.head.id : g.kind), ['p2', 'p1', 'dialogue']);
  // Explicit authoritative host 'activity' is still respected
  const authActivity = resolveHomeProjectOrder('custom', [], {
    h1: { available: true, authoritative: true, projectOrder: 'activity', manualPaths: [] },
  }, 'h1');
  assert.equal(authActivity.source, 'host');
  assert.equal(authActivity.projectOrder, 'activity');
  // HomeDevices live push on sidebar-settings:project-order-changed updates hostProjectOrders
  let latestState = {};
  const hdApp = { session: { id: 'u1' }, state: { devices: [{ id: 'h1' }] }, show: patch => { latestState = { ...latestState, ...patch }; } };
  const hd = new HomeDevices(hdApp);
  let lastApplyRequest = null;
  hd.peers.set('h1', {
    id: 'h1', owner: 'u1', rows: new Map(), signals: new Map(), schedules: new Map(),
    call: async (ch, args) => {
      if (ch === 'sidebar-settings:apply-project-order') {
        lastApplyRequest = args[0];
        return { authoritative: true, available: true, projectOrder: args[0].projectOrder, manualProjectOrder: args[0].manualProjectOrder, ownerStamp: { dataOwnerId: 'u1', ownerGeneration: 1 } };
      }
      throw new Error('unexpected ' + ch);
    },
  });
  hd.push('h1', 'sidebar-settings:project-order-changed', {
    authoritative: true, available: true, projectOrder: 'custom',
    manualProjectOrder: ['local:E:\\ai\\cindy\\assets\\amy4', 'local:E:\\ai\\cindy\\assets\\cindy-hm'],
    ownerStamp: { dataOwnerId: 'u1', ownerGeneration: 1 },
  });
  assert.equal(latestState.hostProjectOrders?.h1?.projectOrder, 'custom');
  assert.deepEqual(latestState.hostProjectOrders?.h1?.manualPaths, ['e:/ai/cindy/assets/amy4', 'e:/ai/cindy/assets/cindy-hm']);
  // applyProjectOrder spreads dataOwnerId & ownerGeneration at top level (matching Desktop isDataOwnerPushStamp)
  const appliedOk = await hd.applyProjectOrder('h1', 'custom', ['E:\\ai\\cindy\\assets\\cindy-hm', 'E:\\ai\\cindy\\assets\\amy4']);
  assert.equal(appliedOk, true);
  assert.equal(lastApplyRequest?.dataOwnerId, 'u1');
  assert.equal(lastApplyRequest?.ownerGeneration, 1);
  assert.equal('ownerStamp' in (lastApplyRequest || {}), false);
  assert.deepEqual(lastApplyRequest?.manualProjectOrder, ['local:E:\\ai\\cindy\\assets\\cindy-hm', 'local:E:\\ai\\cindy\\assets\\amy4']);

  // Light/dark resource color token symmetry (missing dark token crashes HarmonyOS resource lookup)
  const lightColors = new Set(JSON.parse(readFileSync(new URL('../entry/src/main/resources/base/element/color.json', import.meta.url), 'utf8')).color.map(c => c.name));
  const darkColors = new Set(JSON.parse(readFileSync(new URL('../entry/src/main/resources/dark/element/color.json', import.meta.url), 'utf8')).color.map(c => c.name));
  for (const token of lightColors) assert.ok(darkColors.has(token), `dark color.json missing token ${token}`);

  // 2. Usage dashboard & quota extraction
  const snapshot = {
    version: 1, moneySymbol: '¥', updatedAtMs: Date.now() - 10_000, strings: { today: '今天', dailyAverage: '日均' },
    sources: [{ id: 'antigravity:y8', kind: 'subscription', name: 'y•••8', value: 71, unit: '%', fill: 0.71, level: 'normal', when: '4天15时', detail: { title: 'Google Gemini' } }],
    usage: { scope: 'local', days: ['2026-11-09', '2026-12-08'], models: [{ id: 'g4n', name: 'Gemini 4 Neon' }], daily: [{ tokens: [100_000_000], money: [0], paid: 0, models: [1, 0], modelTokens: [100_000_000, 0] }, { tokens: [320_000_000], money: [0], paid: 0, models: [1, 1], modelTokens: [222_200_000, 97_800_000] }] },
  };
  const dash = buildUsageDashboard(snapshot, 'win', 'DESKTOP-3JUE59I', 'zh-CN');
  assert.equal(dash.todayTokens, '320M');
  assert.equal(dash.plans[0].brand.kind, 'google');
  assert.equal(extractModelQuotas(snapshot, 'zh-CN')[0].shortLabel, '4天15时 · 71%');
  assert.equal(providerBrand({ id: 'acp-plugin:antigravity', name: 'Antigravity' }).kind, 'google');

  // 3. changeHomeDisplay inbox toggle triggers sync; chat entry coalesces cache without skeleton flash; companion fast-entry redirects cleanly
  const emissions = [];
  const ws = new Workspace(s => emissions.push({ task: s.task, loadingHistory: s.loadingHistory, taskHydrated: s.taskHydrated, messages: s.messages.map(m => m.id), draft: s.draft, taskTools: s.taskTools }), true);
  ws.session = { id: 'acct-1', name: 'Tester' };
  ws.homePreferences = { putSync: () => {}, flush: async () => {} };
  let syncedInbox = 0;
  ws.home.sync = () => { syncedInbox++; };
  ws.changeHomeDisplay({ inbox: true });
  assert.equal(syncedInbox, 1, 'toggling inbox mode must immediately sync archived tasks');

  const store = new Map();
  ws.cache = { read: async k => store.get(JSON.stringify(k)) ?? null, write: async (k, v) => { store.set(JSON.stringify(k), v); } };
  ws.state.device = 'host-1';
  ws.state.devices = [{ id: 'host-1', title: 'PC', offline: false }];
  ws.state.relay = 'online';
  ws.state.linked = true;
  ws.state.tasks = [{ id: 'task-1', host: 'host-1', title: 'Fix bug', project: '/repo/app' }];
  await ws.cache.write(['acct-1', 'host-1', 'task-1', 'history'], {
    messages: [{ id: 'm1', clientId: 'm1', role: 'user', title: 'hi' }, { id: 'm2', clientId: 'm2', role: 'assistant', title: 'hello' }],
    hasOlder: true, meta: { taskTools: true, taskDirectory: '/repo/app', taskWorkdir: '/repo/app', canEditHistory: true },
  });
  await ws.cache.write(['acct-1', 'host-1', 'task-1', 'draft'], 'wip draft');

  let resolveSessionsGet;
  ws.invoke = async ch => {
    if (ch === 'local-db:sessions:get') return new Promise(r => { resolveSessionsGet = r; });
    if (ch === 'local-db:messages:list') return [{ id: 'm2', clientId: 'm2', sessionId: 'task-1', role: 'assistant', content: 'hello' }, { id: 'm1', clientId: 'm1', sessionId: 'task-1', role: 'user', content: 'hi' }];
    if (ch === 'maker:get-pending-interactions') return [];
    if (ch === 'maker:list-active') return { sessions: [] };
    if (ch === 'maker:input:get-projection') return { pendingQueue: [], paused: false };
    return { ok: true };
  };
  const enterPromise = ws.enterTask('task-1');
  await pause(15);
  const firstEmissions = emissions.filter(e => e.task === 'task-1');
  assert.equal(firstEmissions.length, 1);
  assert.equal(firstEmissions[0].loadingHistory, false);
  assert.deepEqual(firstEmissions[0].messages, ['m1', 'm2']);
  assert.equal(firstEmissions[0].draft, 'wip draft');
  const beforeFg = emissions.length;
  ws.setForeground(false);
  ws.setForeground(true);
  assert.equal(emissions.length, beforeFg);
  resolveSessionsGet({ id: 'task-1', status: 'active', workingDir: '/repo/app', source: 'user' });
  await enterPromise;
  assert.equal(ws.state.taskHydrated, true);

  // Companion fast-entry with seamless redirect
  let resolveBuddyRpc;
  const buddyRow = { key: JSON.stringify(['host-1', 'bot-1']), id: 'bot-1', host: 'host-1', title: 'Terminal', sessionId: 'bot-sess-old' };
  await ws.cache.write(['acct-1', 'host-1', 'bot-sess-old', 'history'], { messages: [{ id: 'bm1', clientId: 'bm1', role: 'assistant', title: 'ready' }], hasOlder: false, meta: { botSession: true } });
  ws.companions = { rows: () => [buddyRow], markCompanionRead: () => {}, open: null };
  ws.invoke = async (ch, args) => {
    if (ch === 'maker:remote-resources:get') return new Promise(r => { resolveBuddyRpc = r; });
    if (ch === 'local-db:sessions:get') return { id: args[0], status: 'active', source: 'bot', workingDir: '/bot' };
    if (ch === 'local-db:messages:list') return [{ id: 'bm2', clientId: 'bm2', sessionId: args[0], role: 'assistant', content: 'canonical' }];
    if (ch === 'maker:get-pending-interactions') return [];
    if (ch === 'maker:list-active') return { sessions: [] };
    if (ch === 'maker:input:get-projection') return { pendingQueue: [], paused: false };
    return { ok: true };
  };
  const openBuddy = ws.openCompanion(buddyRow.key);
  await pause(15);
  assert.equal(ws.state.task, 'bot-sess-old');
  resolveBuddyRpc({ ref: { collectionId: 'teammates', kind: 'bot', id: 'bot-1' }, links: [{ rel: 'conversation', target: { kind: 'session', sessionId: 'bot-sess-new' } }] });
  await openBuddy;
  assert.equal(ws.state.task, 'bot-sess-new');
});

test('Maker Memory receipts, remote CRUD contract, and shared-guest block', async t => {
  const { Workspace, attachMemoryReceipts, sharedTaskHostPeer } = resetEnv(t);
  const rawHistory = [
    { id: 'u1', role: 'user', title: 'Remember', realUser: true },
    { id: 'tc1', role: 'tool_use', toolKey: 'k1', title: 'mcp__cindy_memory__call_tool', workInput: JSON.stringify({ name: 'memory_read', args: { filename: 'user_style.md' } }) },
    { id: 'tr1', role: 'tool_result', toolKey: 'k1', title: JSON.stringify({ ok: true, data: { filename: 'user_style.md', scope: 'user', frontmatter: { title: 'Concise' } } }) },
    { id: 'tc2', role: 'tool_use', toolKey: 'k2', title: 'mcp__cindy_memory__call_tool', workInput: JSON.stringify({ name: 'memory_write', args: { type: 'feedback', name: 'release_style', title: 'Short Notes' } }) },
    { id: 'tr2', role: 'tool_result', toolKey: 'k2', title: JSON.stringify({ ok: true, data: { filename: 'feedback_release_style.md', scope: 'project', title: 'Short Notes' } }) },
    { id: 'a1', role: 'assistant', title: 'Saved.', messageText: 'Saved.' },
  ];
  const receipts = attachMemoryReceipts(rawHistory, [{ id: 'u1', role: 'user', title: 'Remember' }, { id: 'a1', role: 'assistant', title: 'Saved.' }]).find(r => r.id === 'a1').memoryReceipts;
  assert.equal(receipts.length, 2);
  assert.equal(receipts[0].action, 'read');
  assert.equal(receipts[1].action, 'write');

  const app = new Workspace(() => {});
  const calls = [];
  app.state.device = 'host-1';
  app.state.linked = true;
  app.state.taskWorkdir = '/repo/app';
  app.invoke = async (ch, args) => {
    calls.push({ ch, args });
    const req = args[0];
    if (req.actionId === 'read') return { result: { ok: true, value: { scopeKey: 'project:abc', scope: { scopeKey: 'project:abc', kind: 'project', count: 1 }, detail: { filename: req.input.filename, type: 'feedback', title: 'Short Notes', body: 'Keep concise', updatedAt: '2026-12-12T00:00:00Z' } } } };
    if (req.actionId === 'update') return { result: { ok: true, value: { filename: req.input.filename, type: 'feedback', title: req.input.title, body: req.input.body, updatedAt: '2026-12-12T01:00:00Z' } } };
    if (req.actionId === 'delete') return { result: { ok: true, value: { deleted: true } } };
    return { result: { ok: false } };
  };
  assert.equal((await app.readMakerMemory({ action: 'write', filename: 'feedback_release_style.md', title: 'Short Notes', scope: 'project' })).scopeKey, 'project:abc');
  assert.equal((await app.updateMakerMemory('project:abc', 'feedback_release_style.md', 'Updated', 'New body', '2026-12-12T00:00:00Z')).title, 'Updated');
  await app.deleteMakerMemory('project:abc', 'feedback_release_style.md', '2026-12-12T01:00:00Z');
  assert.equal(calls[2].args[0].actionId, 'delete');

  app.state.device = sharedTaskHostPeer('st1', 'host-1');
  assert.equal(app.isSharedGuest(), true);
  await assert.rejects(() => app.readMakerMemory({ action: 'read', filename: 'user_style.md', title: 'x' }));
});

test('startup transition geometry/timing, parallel init without blocking cleanStaging, and shared foreground-aware clocks', async t => {
  const started = [];
  let releaseStaging, resolveDeviceId, resolveSaved, resolveSession;
  const stagingGate = new Promise(r => { releaseStaging = r; });
  const {
    Workspace, subscribeMinuteClock, subscribeSecondClock, setClockForeground, sharedClockStats,
    STARTUP_TIMING, STARTUP_EASING, resolveSplashBrandOffset, hasHydratedHomeContent,
    resolveHomeReleaseDelayMs, resolveLoginHandoffSchedule, resolveLoginStage,
  } = resetEnv(t, {
    homeDisplayPreferences: () => ({ getSync: (_k, d) => d }),
    deviceIdentity: () => { started.push('deviceIdentity'); return new Promise(r => { resolveDeviceId = r; }); },
    readSession: (key = 'cn.session') => {
      started.push('readSession:' + key);
      return new Promise(r => { if (key === 'cn.account-list') resolveSaved = r; else resolveSession = r; });
    },
  });

  // 1. Parallel init & non-blocking cleanStaging
  let listened = false, stagingStarted = false;
  const app = new Workspace(() => {});
  app.start = () => {};
  app.native = { listen: () => { listened = true; }, cleanStaging: () => { stagingStarted = true; return stagingGate; } };
  const initPromise = app.init({ config: { language: 'zh-CN' } });
  await Promise.resolve();
  assert.ok(started.includes('deviceIdentity') && started.includes('readSession:cn.account-list') && started.includes('readSession:cn.session'));
  resolveDeviceId('dev-perf-1');
  resolveSaved([{ id: 'u1', title: 'Alice' }]);
  resolveSession({ id: 'u1', name: 'Alice', refresh: 'tok' });
  await initPromise;
  assert.equal(listened, true);
  assert.equal(app.id, 'dev-perf-1');
  await Promise.resolve();
  assert.equal(stagingStarted, true);
  releaseStaging();

  // 2. Shared foreground-aware clocks pause cleanly in background
  setClockForeground(true);
  const minuteHits = [], secondHits = [];
  const uM1 = subscribeMinuteClock(ts => minuteHits.push(ts));
  const uM2 = subscribeMinuteClock(ts => minuteHits.push(ts));
  const uS1 = subscribeSecondClock(ts => secondHits.push(ts));
  assert.equal(sharedClockStats().minuteTimerActive, true);
  setClockForeground(false);
  assert.equal(sharedClockStats().minuteTimerActive, false);
  assert.equal(sharedClockStats().secondTimerActive, false);
  setClockForeground(true);
  assert.equal(minuteHits.length, 2);
  assert.equal(secondHits.length, 1);
  uM1(); uM2(); uS1();
  assert.equal(sharedClockStats().minuteTimerActive, false);
  assert.equal(sharedClockStats().secondTimerActive, false);

  // 3. Startup transition geometry, hydration release delays & login handoff schedule
  const puraStage = resolveLoginStage(406, 652);
  const puraOffset = resolveSplashBrandOffset(puraStage, 652);
  assert.ok(puraOffset > 80 && puraOffset < 260);
  assert.ok((puraStage.word.y + puraStage.word.h) * puraStage.scale + puraOffset <= 652 - 48);
  assert.ok(resolveSplashBrandOffset(resolveLoginStage(440, 320), 320) >= 0);

  assert.equal(hasHydratedHomeContent({ devices: [], homeIndex: [], companions: [], relay: 'connecting' }), false);
  assert.equal(hasHydratedHomeContent({ homeIndex: [{ id: 't1' }] }), true);
  assert.equal(resolveHomeReleaseDelayMs({ startedAtMs: 1000, initDoneAtMs: -1, nowMs: 1200, hydrated: false, reducedMotion: false }), -1);
  assert.equal(resolveHomeReleaseDelayMs({ startedAtMs: 1000, initDoneAtMs: 1050, nowMs: 1060, hydrated: true, reducedMotion: false }), STARTUP_TIMING.minHomeDisplayMs - 60);
  assert.equal(resolveHomeReleaseDelayMs({ startedAtMs: 1000, initDoneAtMs: 1700, nowMs: 1720, hydrated: false, reducedMotion: false }), STARTUP_TIMING.homeHydrationGraceMs - 20);
  assert.equal(resolveHomeReleaseDelayMs({ startedAtMs: 1000, initDoneAtMs: 1050, nowMs: 1060, hydrated: false, reducedMotion: true }), 0);

  const handoff = resolveLoginHandoffSchedule(false);
  assert.equal(handoff.overlayFadeDelayMs, handoff.moveDelayMs + handoff.moveMs);
  assert.deepEqual(STARTUP_EASING.brandMove, [0.33, 0, 0.18, 1]);
  assert.equal(resolveLoginHandoffSchedule(true).totalMs, 0);
});

test('Android Dec 12-16 parity: manual mark-as-unread, companion pin, glance collapse, done-dot ack, worktree on-demand, Mermaid cards, and group topics/slowmode/lock', async () => {
  const { canMarkTaskUnread, hostCompanions, HomeDevices, Companions, Workspace, __resetTestCache } = mod;
  __resetTestCache();

  // 1. Manual mark-as-unread eligibility + RPC + viewed hold + unsupported error (#19932)
  assert.equal(canMarkTaskUnread({ id: 't1', host: 'h1', status: 'active', rightStatus: 'time' }, false, false), true);
  assert.equal(canMarkTaskUnread({ id: 't1', host: 'h1', status: 'archived', rightStatus: 'time' }, false, false), false);
  assert.equal(canMarkTaskUnread({ id: 't1', host: 'h1', status: 'active', rightStatus: 'done' }, false, false), false);
  assert.equal(canMarkTaskUnread({ id: 't1', host: 'h1', status: 'active', rightStatus: 'time', running: true }, false, false), false);
  assert.equal(canMarkTaskUnread({ id: 't1', host: 'h1', status: 'active', rightStatus: 'time', emptyDraft: true }, false, false), false);
  assert.equal(canMarkTaskUnread({ id: 't1', host: 'h1', status: 'active', rightStatus: 'time', source: 'plugin-page' }, false, false), false);
  assert.equal(canMarkTaskUnread({ id: 't1', host: 'h1', status: 'active', rightStatus: 'time' }, true, false), false);

  const unreadRpcCalls = [];
  let publishedRows = [];
  const fakeApp = {
    session: { id: 'u-unread' },
    state: { devices: [{ id: 'h1' }], homeIndex: [], task: 't1', device: 'h1', linked: true },
    available: (h) => h === 'h1',
    isViewingTask: (h, id) => h === 'h1' && id === 't1',
    scheduleReadAck: () => { unreadRpcCalls.push('auto-read-ack'); },
    putHomeRows: (_h, rows) => { publishedRows = rows; },
    cache: { read: async () => undefined, write: async () => undefined },
    report: () => {},
  };
  const home = new HomeDevices(fakeApp);
  home.peers.set('h1', {
    id: 'h1', owner: 'u-unread', loaded: true,
    rows: new Map([['t1', { id: 't1', title: 'Task 1', status: 'active', updatedAt: '2026-12-15T10:00:00Z' }]]),
    signals: new Map(), schedules: new Map(), fetched: new Set(['active']), truncated: new Set(),
    call: async (ch, args) => {
      unreadRpcCalls.push([ch, args]);
      if (ch === 'notification:mark-session-unread') return { marked: true, completionToken: 'tok-1' };
      return {};
    },
  });
  const marked = await home.markSessionUnread('h1', 't1');
  assert.equal(marked, true);
  assert.equal(home.isManualUnreadHeld('h1', 't1'), true);
  assert.equal(publishedRows[0]?.rightStatus, 'done');
  // Live push with matching token preserves manual unread hold and does NOT fire auto-read-ack
  home.push('h1', 'local-db:sessions:activity', { sessionId: 't1', phase: 'completed', attention: true, completionToken: 'tok-1' });
  assert.equal(home.isManualUnreadHeld('h1', 't1'), true);
  assert.equal(unreadRpcCalls.includes('auto-read-ack'), false);
  // Explicit markSessionRead clears the hold
  await home.markSessionRead('h1', 't1', { force: true });
  assert.equal(home.isManualUnreadHeld('h1', 't1'), false);
  // Unsupported host channel maps to MARK_UNREAD_UNSUPPORTED
  home.peers.get('h1').call = async () => { const e = new Error('No handler registered'); e.code = 'CHANNEL_NOT_ALLOWED'; throw e; };
  await assert.rejects(() => home.markSessionUnread('h1', 't1'), (err) => err.code === 'MARK_UNREAD_UNSUPPORTED');

  // 2. Companion & group pin (#19120) + companion open clears nested done dot (#20507)
  const parsedCompanions = await hostCompanions(async () => ({
    items: [
      { ref: { collectionId: 'teammates', kind: 'bot', id: 'b1' }, revision: 'r1', display: { title: 'Alpha', pinned: false, timestamp: 1000, lastReplyAt: 1500, lastReadAt: 500, teammateActivity: { phase: 'completed' } }, links: [] },
      { ref: { collectionId: 'teammates', kind: 'bot', id: 'b2' }, revision: 'r2', display: { title: 'Beta', pinned: true, pinnedAt: 5000, timestamp: 500 }, links: [] },
    ],
  }), 'h1', 'zh-CN');
  assert.equal(parsedCompanions[0].supportsPin, true);
  assert.equal(parsedCompanions[0].pinned, false);
  assert.equal(parsedCompanions[1].pinned, true);
  assert.equal(parsedCompanions[1].pinnedAt, 5000);

  const pinInvokes = [];
  const cacheStore = new Map();
  const compApp = {
    session: { id: 'u-pin' },
    locale: 'zh-CN',
    state: { devices: [{ id: 'h1' }] },
    available: (h) => h === 'h1',
    cache: {
      read: async (k) => cacheStore.get(JSON.stringify(k)),
      write: async (k, v) => { cacheStore.set(JSON.stringify(k), v); },
    },
    home: {
      peers: new Map([['h1', {
        id: 'h1', opened: true,
        bots: { rows: parsedCompanions },
        groups: { rows: [] },
        signals: new Map(),
        call: async (ch, args) => { pinInvokes.push([ch, args]); return { pinnedAt: 9999 }; },
      }]]),
      ensureLink: async () => {},
      refreshCollectionSoon: () => {},
    },
    show: () => {},
  };
  const comps = new Companions(compApp);
  compApp.companions = comps;
  comps.groups.rows.set('g1', { key: 'group:g1', id: 'g1', host: '', group: true, title: 'Design Group', updated: 2000, avatar: 'D' });
  await Promise.resolve();
  // Beta is pinned by host, so it sorts above Design Group (updated 2000) and Alpha (updated 1000)
  let list = comps.rows();
  assert.deepEqual(list.map(r => r.id), ['b2', 'g1', 'b1']);
  // Pin group g1 locally -> sorts above b2 because monotonic pinnedAt > 5000
  assert.equal(await comps.togglePin('group:g1'), true);
  list = comps.rows();
  assert.equal(list[0].id, 'g1');
  assert.equal(list[0].pinned, true);
  // Pin host-supported bot b1 -> calls remote-resources:invoke pin action
  assert.equal(await comps.togglePin(parsedCompanions[0].key), true);
  assert.equal(pinInvokes[0][0], 'maker:remote-resources:invoke');
  assert.equal(pinInvokes[0][1][0].actionId, 'pin');
  assert.equal(pinInvokes[0][1][0].input.pinned, true);
  // Unpinning group on hide/leave removes it from pinned order
  comps.unpinGroup('g1');
  assert.equal(comps.rows().find(r => r.id === 'g1').pinned, false);
  // PR #20507: acknowledge companion done dot clears aggregated green dot on partner row
  assert.equal(comps.rows().find(r => r.id === 'b1').badge, 'done');
  comps.acknowledgeCompanionTaskDone('h1', 'b1', ['r1']);
  assert.notEqual(comps.rows().find(r => r.id === 'b1').badge, 'done');

  // 3. Companion glance collapsed state persistence (#19145)
  const ws = new Workspace(() => {});
  ws.session = { id: 'u-glance' };
  ws.cache = compApp.cache;
  assert.deepEqual(await ws.readCompanionGlanceCollapsed(), { active: true, snoozed: true, archived: true, outputs: true });
  await ws.setCompanionGlanceCollapsed('active', false);
  assert.deepEqual(await ws.readCompanionGlanceCollapsed(), { active: false, snoozed: true, archived: true, outputs: true });

  // 4. Worktree on-demand default + saved mode persistence (#20706)
  ws.state = { ...ws.state, linked: true, task: '', device: 'h1' };
  ws.invoke = async (ch) => {
    if (ch === 'worktree:detect-cwd') return { supportsRecoveryKeyDiscard: true, gitInstalled: true, isGitRepo: true, isInsideWorktree: false, repoRoot: '/repo/demo', currentBranch: 'main', supportsOnDemand: true };
    if (ch === 'worktree:list-branches') return { branches: ['main', 'dev'] };
    return {};
  };
  const wtChoice = await ws.worktreeChoices('/repo/demo', true);
  assert.equal(wtChoice.canDefer, true);
  assert.equal(wtChoice.onDemand, true);
  assert.deepEqual(wtChoice.branches, ['main', 'dev']);
  await ws.saveWorktreeMode('/repo/demo', 'immediate');
  const wtImmediate = await ws.worktreeChoices('/repo/demo', false);
  assert.equal(wtImmediate.onDemand, false);
  assert.equal(wtImmediate.savedMode, 'immediate');

  // 5. Mermaid flowchart rounded cards + database icons + suppressErrorRendering (#19933)
  const diagramGz = readFileSync(new URL('../entry/src/main/resources/rawfile/answer-diagram.generated.html.gz', import.meta.url));
  const diagramHtml = gunzipSync(diagramGz).toString('utf8');
  assert.ok(diagramHtml.includes('window.paint='));
  assert.ok(diagramHtml.includes('window.__renderStyledMermaid'));
  assert.ok(diagramHtml.includes('cindyDatabaseCard'));
  assert.ok(diagramHtml.includes('database-icon'));
  assert.ok(diagramHtml.includes('suppressErrorRendering:true'));
  assert.ok(diagramHtml.includes('monotoneY'));
  assert.ok(diagramHtml.includes('useWidth:760'));
  assert.ok(diagramHtml.includes('rotate(45)'));

  // 6. Group topics zero-reply/locked/running/latestReply + lockTopic + slowmode cooldown (#18548, #19385, #19147)
  const lockCalls = [];
  ws.companions = {
    open: {
      key: 'group:g-topic', id: 'g-topic', host: '', group: true, thread: '',
      messages: new Map([
        ['m-zero', { id: 'm-zero', seq: 10, interactive: true, replyCount: 0, title: 'Zero-reply topic', author: 'Boss', authorId: 'self-1', locked: true, topicRunning: true, latestReply: 'Checking logs', latestReplyAuthor: 'Cindy', createdAt: '2026-12-15T09:00:00Z' }],
        ['m-replied', { id: 'm-replied', seq: 11, interactive: true, replyCount: 3, title: 'Replied topic', author: 'Other', authorId: 'other-1', mentions: { all: false, botIds: ['self-1'] }, createdAt: '2026-12-15T10:00:00Z' }],
      ]),
    },
    groups: {
      self: 'self-1',
      rows: new Map([['g-topic', {
        profile: { chatMode: 'topic', slowmodeSeconds: 30, topicPostSlowmodeSeconds: 60, supportsTopicLock: true, managerRole: 'owner', managerId: 'self-1' },
        unreadByThread: new Map([['m-replied', ['12']]]),
        mentionedSeqs: new Set(['12']),
      }]]),
    },
    actions: {
      lockTopic: async (room, msgId, locked) => { lockCalls.push([room.id, msgId, locked]); },
      slowmodeRemainingMs: () => 12000,
    },
  };
  const topics = ws.roomTopics();
  assert.equal(topics.length, 2);
  assert.equal(topics[0].id, 'm-replied');
  assert.equal(topics[0].mentioned, true);
  assert.equal(topics[1].id, 'm-zero');
  assert.equal(topics[1].count, 0);
  assert.equal(topics[1].mine, true);
  assert.equal(topics[1].locked, true);
  assert.equal(topics[1].running, true);
  assert.equal(topics[1].latestReply, 'Checking logs');
  assert.equal(topics[1].latestReplyAuthor, 'Cindy');
  await ws.lockRoomTopic('m-zero', false);
  assert.deepEqual(lockCalls, [['g-topic', 'm-zero', false]]);
  assert.equal(ws.roomSlowmodeRemainingMs(), 12000);
});

test('chat snow scene & winter cat: seasonality, flake physics, cat geometry, assets, locales & screen wiring', async () => {
  const snow = await import('../entry/src/main/ets/services/chatSnow.js');
  assert.equal(snow.isSnowSeason(new Date(2026, 10, 30, 23, 59, 59)), false);
  assert.equal(snow.isSnowSeason(new Date(2026, 11, 1, 0, 0, 0)), true);
  assert.equal(snow.isSnowSeason(new Date(2026, 11, 31, 23, 59, 59)), true);
  assert.equal(snow.isSnowSeason(new Date(2027, 0, 1, 0, 0, 0)), false);
  assert.equal(snow.msUntilNextLocalMidnight(new Date(2026, 10, 30, 23, 59, 58)), 2000);

  assert.equal(snow.parseChatSnowPreference(null), true);
  assert.equal(snow.parseChatSnowPreference(undefined), true);
  assert.equal(snow.parseChatSnowPreference('true'), true);
  assert.equal(snow.parseChatSnowPreference('false'), false);
  assert.equal(snow.parseChatSnowPreference(false), false);
  assert.equal(snow.isChatSnowActive(true, new Date(2026, 11, 16)), true);
  assert.equal(snow.isChatSnowActive(false, new Date(2026, 11, 16)), false);
  assert.equal(snow.isChatSnowActive(true, new Date(2026, 5, 16)), false);

  const fieldFlakes = snow.createSnowFlakes('field', 390, 844, false);
  assert.equal(fieldFlakes.length, Math.round((390 * 844) / 11000));
  assert.equal(snow.createSnowFlakes('field', 390, 844, true).length, Math.floor(fieldFlakes.length / 2));
  assert.equal(snow.createSnowFlakes('rim', 400, 100).length, 3);
  assert.equal(snow.createSnowFlakes('rim', 360, 100).length, 2);
  assert.equal(snow.createSnowFlakes('button', 44, 100).length, 1);

  const lightSample = snow.sampleSnowFlake(fieldFlakes[0], 1.25, false);
  const darkSample = snow.sampleSnowFlake(fieldFlakes[0], 1.25, true);
  assert.ok(Number.isFinite(lightSample.x) && Number.isFinite(lightSample.y));
  assert.ok(darkSample.opacity >= lightSample.opacity);

  const centerFace = snow.winterCatFacePoint(snow.WINTER_CAT_WIDTH * 0.42, snow.WINTER_CAT_HEIGHT * 0.35, 0);
  assert.equal(snow.hitsWinterCatFace(centerFace.x, centerFace.y), true);
  assert.equal(snow.hitsWinterCatFace(0, 120), false);
  assert.equal(snow.hitsWinterCatChest(snow.WINTER_CAT_WIDTH * 0.48, snow.WINTER_CAT_HEIGHT * 0.6), true);
  const gaze = snow.computeWinterCatGaze(120, 40);
  assert.ok(gaze.x > 0 && gaze.y > 0 && gaze.turn > 0);

  const mediaDir = new URL('../entry/src/main/resources/base/media/', import.meta.url);
  assert.ok(readFileSync(new URL('chat_snow_rim.png', mediaDir)).length > 1000);
  assert.ok(readFileSync(new URL('chat_snow_button.png', mediaDir)).length > 1000);

  const resDir = new URL('../entry/src/main/resources/', import.meta.url);
  for (const loc of ['base', 'de', 'en_US', 'es', 'fr', 'ja', 'ko', 'lzh', 'pt_BR', 'pt_PT', 'zh_TW']) {
    const strings = JSON.parse(readFileSync(new URL(`${loc}/element/string.json`, resDir), 'utf8')).string;
    for (const key of ['settings_chat_snow', 'settings_chat_snow_save_failed', 'winter_cat_label']) {
      assert.ok(strings.some(entry => entry.name === key && entry.value), `Missing ${loc}/${key}`);
    }
  }

  const indexSrc = readFileSync(new URL('../entry/src/main/ets/pages/Index.ets', import.meta.url), 'utf8');
  const roomSrc = readFileSync(new URL('../entry/src/main/ets/pages/RoomConversation.ets', import.meta.url), 'utf8');
  const settingsSrc = readFileSync(new URL('../entry/src/main/ets/pages/SettingsPage.ets', import.meta.url), 'utf8');
  assert.ok(indexSrc.includes('ChatSnowfall') && indexSrc.includes('ChatSnowcap') && indexSrc.includes('ChatWinterCat'));
  assert.ok(roomSrc.includes('ChatSnowfall') && roomSrc.includes('ChatSnowcap'));
  assert.ok(settingsSrc.includes('settings-chat-snow-switch'));
});

test('CN v0.2.27 parity: snow reduced-motion/visibility gates, clearBoundary createdAt fix, queue per-item hold, async single-select supplement, mention tones, inbox working summary, usage Other details, and shared-task owner badge', async t => {
  const {
    Companions, questionField, questionAnswer, presentCards,
    queueProjection, TaskInputActions, roomMessageBlocks,
    homeTask, inboxGroups, buildUsageDashboard,
  } = resetEnv(t);

  // 1. Codex P1 & P2 gates + #20957 clickable queued links + #21059 shared-task owner badge
  const motionSrc = readFileSync(new URL('../entry/src/main/ets/pages/Motion.ets', import.meta.url), 'utf8');
  const snowSrc = readFileSync(new URL('../entry/src/main/ets/pages/ChatSnow.ets', import.meta.url), 'utf8');
  const catSrc = readFileSync(new URL('../entry/src/main/ets/pages/ChatWinterCat.ets', import.meta.url), 'utf8');
  const roomSrc = readFileSync(new URL('../entry/src/main/ets/pages/RoomConversation.ets', import.meta.url), 'utf8');
  const indexSrc = readFileSync(new URL('../entry/src/main/ets/pages/Index.ets', import.meta.url), 'utf8');
  const bubbleSrc = readFileSync(new URL('../entry/src/main/ets/pages/QueuedMessageBubble.ets', import.meta.url), 'utf8');
  const historySrc = readFileSync(new URL('../entry/src/main/ets/pages/TaskQuestionHistory.ets', import.meta.url), 'utf8');
  assert.ok(motionSrc.includes("AppStorage.setOrCreate('reducedMotion'"));
  assert.ok(snowSrc.includes("@StorageProp('reducedMotion')") && snowSrc.includes('isMotionReduced()'));
  assert.ok(catSrc.includes("@StorageProp('reducedMotion')") && catSrc.includes('isMotionReduced()'));
  assert.ok(roomSrc.includes('@Prop destinationVisible: boolean = true') && roomSrc.includes('this.active && this.destinationVisible'));
  assert.ok(indexSrc.includes('destinationVisible:') && indexSrc.includes('!this.selectedFile'));
  assert.ok(bubbleSrc.includes('ClickableMessageText') && bubbleSrc.includes('queue_pause_send') && bubbleSrc.includes('queue_resume_send'));
  assert.ok(historySrc.includes('@Prop isSharedTask: boolean = false') && historySrc.includes('showResponder()'));

  // 2. #22416/#22439 clearBoundary uses createdAt and preserves room.before for >100 post-clear messages
  const clearedAtMs = Date.parse('2026-12-18T12:00:00.000Z');
  const oldMsg = { id: roomUuid(1), seq: '50', createdAt: '2026-12-18T11:00:00.000Z', senderActorId: 'bot-a', origin: 'bot', body: 'stale pre-clear', deleted: false };
  const page1 = Array.from({ length: 100 }, (_, i) => ({
    id: roomUuid(200 - i),
    seq: String(200 - i),
    createdAt: '2026-12-18T13:00:00.000Z',
    authorId: 'bot-a',
    author: { kind: 'bot', name: 'Writer' },
    content: [{ type: 'text', text: 'post-' + (200 - i) }],
    deleted: false,
  }));
  const roomApp = {
    session: { id: 'me' },
    state: { devices: [] },
    show: () => {},
  };
  const comps = new Companions(roomApp);
  roomApp.companions = comps;
  comps.groups = { self: 'me', rows: new Map() };
  comps.api = async (url) => {
    if (url.startsWith('/preferences')) return [{ key: 'companion.session-clear.v1', value: { clearedAtMs } }];
    if (url.includes('/messages')) return page1;
    return [];
  };
  const room = {
    key: 'bot-a', id: roomUuid(90), actor: 'bot-a', group: false, thread: '',
    messages: new Map([[oldMsg.id, { id: oldMsg.id, seq: '50', createdAt: oldMsg.createdAt, title: 'stale pre-clear' }]]),
    before: '101', loadedOlder: true, gap: { before: '101', previousHead: BigInt(50) },
  };
  comps.open = room;
  await comps.readRoom(false);
  assert.equal(room.messages.has(oldMsg.id), false, 'stale cached row before clear boundary must be purged using createdAt');
  assert.equal(room.messages.size, 100, 'all 100 post-clear rows stay visible');
  assert.equal(room.before, '101', 'room.before must not be wiped prematurely when purging cached stale rows');

  // 3. #21782 per-item queue hold / release wire contract
  const holdCalls = [];
  const fakeWs = {
    state: {},
    queueEpoch: 0,
    queuedItems: [],
    show(patch) { Object.assign(this.state, patch); },
  };
  queueProjection(fakeWs, {
    queueHoldPerMessage: true,
    pendingQueue: [
      { clientId: 'q1', text: 'first', held: false },
      { clientId: 'q2', text: 'second', held: true },
    ],
    steeringQueueClientIds: [],
    queueEditLocks: [],
    queueInteractionLocks: [],
  });
  assert.equal(fakeWs.state.queue[0].held, false);
  assert.equal(fakeWs.state.queue[0].holdAction, 'hold');
  assert.equal(fakeWs.state.queue[0].steer, true);
  assert.equal(fakeWs.state.queue[1].held, true);
  assert.equal(fakeWs.state.queue[1].holdAction, 'release');
  assert.equal(fakeWs.state.queue[1].steer, false);
  const actions = new TaskInputActions();
  actions.ws = fakeWs;
  actions.task = 't1';
  actions.guardComposer = () => {};
  actions.callComposer = async (ch, args) => {
    holdCalls.push([ch, args]);
    return {
      queueHoldPerMessage: true,
      pendingQueue: fakeWs.queuedItems,
      steeringQueueClientIds: [],
      queueEditLocks: [],
      queueInteractionLocks: [],
    };
  };
  await actions.moveQueue('q1', 'hold');
  await actions.moveQueue('q2', 'release');
  assert.deepEqual(holdCalls[0], ['maker:input:set-hold', ['t1', 'q1']]);
  assert.deepEqual(holdCalls[1], ['maker:input:get-projection', ['t1']]);
  assert.deepEqual(holdCalls[2], ['maker:input:set-hold', ['t1', null, { releaseClientId: 'q2' }]]);

  // 4. #21255 live async single-select supplement
  const asyncReq = {
    requestId: 'req-async-1',
    kind: 'ask_user_question',
    delivery: 'async',
    questions: [{ question: 'Pick color', options: [{ label: 'Red' }, { label: 'Blue' }] }],
  };
  const edits = new Map();
  questionAnswer(asyncReq, edits, 'Pick color', 'Red', true);
  questionAnswer(asyncReq, edits, 'Pick color', 'prefer matte', false);
  assert.equal(edits.get('Pick color'), JSON.stringify(['Red', 'prefer matte']));
  const cards = presentCards([{ request: asyncReq, persistId: 'p1' }], new Map([['req-async-1', edits]]), new Map());
  assert.equal(cards[0].questions[0].combineSingle, true);
  assert.equal(cards[0].questions[0].options[0].selected, true);
  assert.equal(cards[0].questions[0].value, 'prefer matte');
  const syncField = questionField(asyncReq.questions[0], 'Red', { allowSingleSelectSupplement: false });
  assert.equal(syncField.combineSingle, false);

  // 5. #21802 / #22133 layered group mention tones
  const members = [
    { id: 'self-1', name: 'Alice', title: 'Alice', kind: 'human', isSelf: true },
    { id: 'bot-2', name: 'Buddy', title: 'Buddy', kind: 'bot' },
  ];
  const blocks = roomMessageBlocks(
    { role: 'assistant', title: '@所有人 @Alice @Buddy hello', mentions: { all: true, allBots: false, botIds: ['self-1', 'bot-2'] } },
    members,
    true,
  );
  const spans = blocks[0].spans.filter(s => s.mention);
  assert.equal(spans.find(s => s.text.includes('所有人'))?.mentionTone, 'all');
  assert.equal(spans.find(s => s.text.includes('Alice'))?.mentionTone, 'self');
  assert.equal(spans.find(s => s.text.includes('Buddy'))?.mentionTone, 'plain');

  // 6. #19718 inbox working section projectSummary
  const groups = inboxGroups([
    { id: 'w1', source: 'project', project: 'E:/repo/Alpha', projectName: 'Alpha', running: true, updated: '2026-12-19T10:00:00Z' },
    { id: 'w2', source: 'project', project: 'E:/repo/Beta', projectName: 'Beta', running: true, updated: '2026-12-19T09:00:00Z' },
    { id: 'w3', source: 'project', project: 'E:/repo/Gamma', projectName: 'Gamma', running: true, updated: '2026-12-19T08:00:00Z' },
    { id: 'w4', source: 'project', project: 'E:/repo/Delta', projectName: 'Delta', running: true, updated: '2026-12-19T07:00:00Z' },
  ], Date.parse('2026-12-19T11:00:00Z'));
  const working = groups.find(g => g.key === 'inbox-working');
  assert.equal(working?.projectSummary, 'Alpha · Beta · Gamma…');
  const desktopTask = homeTask({ id: 'desktop-task', source: 'desktop', title: 'Build', workingDir: 'E:\\repo\\cindy-hm', workspaceKind: 'project', pinnedAt: '2026-12-19T10:00:00Z' });
  const desktopGroup = inboxGroups([
    { ...desktopTask, running: true },
    { ...desktopTask, id: 'second-task', running: true },
    { id: 'chat', running: true, projectName: 'No project', workspaceKind: 'dialogue' },
  ], Date.parse('2026-12-19T11:00:00Z')).find(g => g.key === 'inbox-working');
  assert.equal(desktopGroup?.total, 3);
  assert.equal(desktopGroup?.projectSummary, 'cindy-hm');

  // 7. #22177 expandable Other model breakdown
  const dashboard = buildUsageDashboard({
    usage: {
      scope: 'all',
      days: ['2026-12-19'],
      models: [{ id: 'm1', name: 'M1' }, { id: 'm2', name: 'M2' }, { id: 'm3', name: 'M3' }, { id: 'm4', name: 'M4' }],
      daily: [{ tokens: [1000], modelTokens: [400, 300, 200, 60, 40], models: [0, 0, 0, 0, 0] }],
      otherModels: [{ name: 'TailModel', tokens: 25 }],
    },
    sources: [],
    strings: {},
  }, 'h1', 'Host', 'zh-CN');
  const otherRow = dashboard.breakdown.find(row => row.rest);
  assert.ok(otherRow?.details?.some(d => d.name === 'M4' && d.tokens === '60'));
  assert.ok(otherRow?.details?.some(d => d.name === 'TailModel' && d.tokens === '25'));
  assert.ok(otherRow?.details?.some(d => d.name === '未归类' && d.tokens === '15'));
});
