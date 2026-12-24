import { orderEffortsForDisplay } from './protocol.generated';

export function missingPickerChannel(error) {
  return ['NOT_FOUND', 'CHANNEL_NOT_ALLOWED', 'DEVICE_LINK_CHANNEL_NOT_ALLOWED'].includes(error?.code);
}

export function selectedModel(option, model, provider, agent = '', remoteDeviceId = '', modelGroupId = '') {
  if (!option) return false;
  if (option.kind === 'group') return !!modelGroupId && option.modelGroupId === modelGroupId;
  if (modelGroupId) return false;
  if ((option.remoteDeviceId || '') !== (remoteDeviceId || '')) return false;
  if (option.kind === 'plugin') return agent === 'acp' && option.provider === provider && option.model === model;
  if (agent === 'acp') return false;
  return option.model === model && (!option.provider ||
    (provider ? option.provider === provider : !!option.activeSource));
}

export function modelControls(model) {
  const raw = Array.isArray(model.efforts) ? model.efforts.filter(value => typeof value === 'string' && value) : [];
  const efforts = orderEffortsForDisplay(raw);
  const defaultEffort = efforts.includes(model.defaultEffort) ? model.defaultEffort :
    efforts.includes('medium') ? 'medium' : efforts[0] || '';
  return {
    efforts, defaultEffort, effortNames: model.effortDisplayNames,
    supportsFast: !!(model.supportsFastMode || model.supportsUltrafastMode),
    supportsUltrafast: !!model.supportsUltrafastMode, contextWindow: model.contextWindow,
    ...(typeof model.supportsImageInput === 'boolean' ? { supportsImageInput: model.supportsImageInput } : {}),
  };
}

export function modelParameters(option, saved, current) {
  const efforts = option.efforts || [];
  const allowsEffort = value => !!value && efforts.includes(value);
  const allowsSpeed = value => value === false || (value === true && option.supportsFast) ||
    (value === 'ultrafast' && option.supportsUltrafast);
  const preset = {};
  if (allowsEffort(saved?.effort)) preset.effort = saved.effort;
  if (allowsSpeed(saved?.fastMode) && option.supportsFast) preset.fastMode = saved.fastMode;
  const effort = allowsEffort(current?.effort) ? current.effort :
    preset.effort ?? (allowsEffort(option.defaultEffort) ? option.defaultEffort : efforts[0] || '');
  const fastMode = allowsSpeed(current?.fastMode) ? current.fastMode : preset.fastMode ?? false;
  return { effort, fastMode, preset };
}
export function orderProviderCatalog(catalog) {
  if (!Array.isArray(catalog?.providerOrder) || !Array.isArray(catalog?.providers)) return catalog;
  const byId = new Map(catalog.providers.map(provider => [provider.id, provider]));
  const providers = [];
  const seen = new Set();
  for (const id of catalog.providerOrder) {
    const provider = byId.get(id);
    if (!provider || seen.has(id)) continue;
    seen.add(id);
    providers.push(provider);
  }
  for (const provider of catalog.providers) {
    if (seen.has(provider.id)) continue;
    seen.add(provider.id);
    providers.push(provider);
  }
  return { ...catalog, providers };
}

export function retainedRoute(agent, providerId, modelId) {
  if (!['claude-code', 'codex', 'pi'].includes(agent) || typeof modelId !== 'string' || !modelId) return null;
  return { agent, providerId: typeof providerId === 'string' && providerId ? providerId : null, modelId };
}

export function needsRetainedModel(base, route, resolveActualSource, resolveNativeDefault) {
  const deferred = base?.deferredProviderIds;
  if (!route?.modelId || !Array.isArray(deferred) || !deferred.length) return false;
  if (route.providerId !== null) return deferred.includes(route.providerId);
  const source = resolveActualSource(base.providers || [], null, route.modelId, route.agent);
  if (!source) return true;
  const candidates = new Set([...deferred, source]);
  const ordered = new Set(Array.isArray(base.providerOrder) ? base.providerOrder.filter(id => candidates.has(id)) : []);
  const ids = ordered.size === candidates.size ? [...ordered] : [...candidates];
  return resolveNativeDefault(ids.map(id => ({ id })), route.agent) !== source;
}

export function mergeRetainedCatalog(base, extra, route) {
  const deferred = base?.deferredProviderIds || [];
  const kept = new Map();
  for (const provider of extra?.providers || []) {
    if (!provider?.suspended || !deferred.includes(provider.id) || (route.providerId !== null && provider.id !== route.providerId)) continue;
    const model = provider.models?.[route.agent]?.find(item => item.id === route.modelId);
    if (model) kept.set(provider.id, { ...provider, models: { [route.agent]: [model] } });
  }
  const visibility = { ...base.modelVisibilityOverrides };
  let visibilityChanged = false;
  for (const id of deferred) {
    if (route.providerId !== null && id !== route.providerId) continue;
    const key = `${route.agent}:${id}:${route.modelId}`;
    const visible = extra?.modelVisibilityOverrides?.[key];
    if (visible !== undefined) {
      visibility[key] = visible;
      visibilityChanged = true;
    }
  }
  if (!kept.size && !visibilityChanged) return base;
  return orderProviderCatalog({
    ...base,
    providers: [...base.providers.filter(provider => !kept.has(provider.id)), ...kept.values()],
    modelVisibilityOverrides: visibility,
  });
}

export function normalizePluginEngineOptions(raw, activeProviderId, activeModelId, brandResolver) {
  const list = Array.isArray(raw) ? raw : Array.isArray(raw?.engines) ? raw.engines : [];
  const options = [];
  for (const engine of list) {
    if (!engine || typeof engine !== 'object') continue;
    const providerId = typeof engine.providerId === 'string' && engine.providerId
      ? engine.providerId
      : (typeof engine.key === 'string' && engine.key ? `acp-plugin:${engine.key}` : '');
    if (!providerId) continue;
    const isCurrentEngine = !!(activeProviderId && providerId === activeProviderId);
    if (engine.hidden === true && !isCurrentEngine) continue;
    if (engine.availability?.state === 'unavailable' && !isCurrentEngine) continue;
    if (engine.hostModelRouting?.protocols?.length && (!Array.isArray(engine.models) || !engine.models.length) && !isCurrentEngine) continue;
    const rawName = String(engine.name || engine.key || '插件引擎');
    const isAntigravity = /antigravity/i.test([engine.ghostId, providerId, rawName, engine.harnessBrand].filter(Boolean).join(' '));
    const engineName = isAntigravity && !/google|gemini/i.test(rawName)
      ? rawName.replace(/antigravity/i, 'Google Gemini')
      : rawName;
    const rawModels = Array.isArray(engine.models) && engine.models.length
      ? engine.models
      : [{ id: 'default', displayName: engineName, efforts: [] }];
    const sourceBrand = brandResolver ? brandResolver({
      id: providerId,
      name: engineName,
      logoKind: isAntigravity ? 'google' : engine.logoKind,
      customIcon: isAntigravity ? undefined : (engine.iconDataUrl || engine.customIcon),
    }) : undefined;
    rawModels.forEach((m, index) => {
      const modelId = typeof m === 'string' ? m : String(m?.id || 'default');
      const displayName = typeof m === 'string' ? m : String(m?.displayName || m?.name || modelId);
      const controls = modelControls(typeof m === 'object' && m ? m : {});
      options.push({
        id: JSON.stringify([providerId, modelId]),
        title: displayName,
        summary: engineName,
        model: modelId,
        provider: providerId,
        agentKind: 'acp',
        targetAgent: 'acp',
        ...controls,
        supportsFast: false,
        supportsUltrafast: false,
        brand: sourceBrand,
        sectionBrand: index === 0 ? sourceBrand : undefined,
        activeSource: Boolean(isCurrentEngine || (activeModelId && modelId === activeModelId && !activeProviderId)),
      });
    });
  }
  return options;
}
