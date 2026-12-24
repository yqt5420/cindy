const reuseMs = 30_000;
const positive = value => Number.isFinite(value) && value > 0 ? value : 0;
const sum = values => values.reduce((n, value) => n + positive(value), 0);
const unsupported = error => [error?.code, error?.message].some(value => String(value).includes('CHANNEL_NOT_ALLOWED'));

function compactTokens(value, locale) {
  const unit = [[1e9, 'B'], [1e6, 'M'], [1e3, 'K']].find(([size]) => value >= size);
  return unit ? (value / unit[0]).toLocaleString(locale, { maximumFractionDigits: 1 }) + unit[1] : value.toLocaleString(locale);
}

const SOURCE_LOGO_KINDS = {
  claude: 'anthropic',
  anthropic: 'anthropic',
  codex: 'openai',
  openai: 'openai',
  grok: 'xai',
  xai: 'xai',
  cindy: 'cindy',
  kimi: 'kimi',
  google: 'google',
  gemini: 'google',
  deepseek: 'deepseek',
  qwen: 'qwen',
  minimax: 'minimax',
  glm: 'glm',
};

export function usageSourceBrand(source) {
  const hay = [source?.id, source?.logo, source?.detail?.title, source?.name].filter(Boolean).join(' ').toLowerCase();
  let kind = '';
  if (/antigravity|gemini|google/.test(hay)) kind = 'google';
  else if (source?.logo && SOURCE_LOGO_KINDS[String(source.logo).toLowerCase()]) kind = SOURCE_LOGO_KINDS[String(source.logo).toLowerCase()];
  else if (/claude|anthropic/.test(hay)) kind = 'anthropic';
  else if (/codex|openai|chatgpt/.test(hay)) kind = 'openai';
  else if (/grok|xai/.test(hay)) kind = 'xai';
  else if (/cindy/.test(hay)) kind = 'cindy';
  else if (/kimi|moonshot/.test(hay)) kind = 'kimi';
  else if (/deepseek/.test(hay)) kind = 'deepseek';
  else if (/qwen/.test(hay)) kind = 'qwen';
  else if (/minimax/.test(hay)) kind = 'minimax';
  else if (/glm|zhipu/.test(hay)) kind = 'glm';
  const raw = String(source?.monogram || source?.name || source?.id || 'C').trim();
  const monogram = Array.from(raw)[0]?.toUpperCase() || 'C';
  return { kind, monogram };
}

function formatResetDuration(source, strings, compact, locale) {
  if (source?.stale || source?.resetsAtMs == null || !Number.isFinite(source.resetsAtMs)) return source?.when || '';
  const left = source.resetsAtMs - Date.now();
  if (left <= 0) return source.when || (/^zh/i.test(locale || '') ? '待刷新' : 'Refreshing');
  const minutes = Math.max(1, Math.floor(left / 60_000));
  const d = Math.floor(minutes / 1440);
  const h = Math.floor((minutes % 1440) / 60);
  const m = minutes % 60;
  let key = 'minutes';
  if (d) key = !compact && h ? 'daysHours' : 'days';
  else if (h) key = !compact && m ? 'hoursMinutes' : 'hours';
  const template = strings?.['durationShort.' + key];
  if (typeof template === 'string' && template) {
    return template.replace('{{d}}', String(d)).replace('{{h}}', String(h)).replace('{{m}}', String(m));
  }
  const zh = /^zh/i.test(locale || '');
  if (d) return !compact && h ? (zh ? `${d}天${h}时` : `${d}d ${h}h`) : (zh ? `${d}天` : `${d}d`);
  if (h) return !compact && m ? (zh ? `${h}时${m}分` : `${h}h ${m}m`) : (zh ? `${h}时` : `${h}h`);
  return zh ? `${m}分` : `${m}m`;
}

function historySeries(usage, days, locale) {
  const zh = /^zh/i.test(locale || '');
  const otherLabel = zh ? '其他' : 'Other';
  const pluginLabel = zh ? '插件引擎' : 'Plugin engine';
  const hasModels = usage.models?.length && usage.daily.every(day =>
    day?.modelTokens?.length === usage.models.length + 1 && day?.models?.length === usage.models.length + 1);
  const palette = ['teal', 'pink', 'purple', 'indigo', 'orange'];
  const rawBuckets = hasModels
    ? [...usage.models.map((m, i) => ({
        label: String(m?.name || m?.id || otherLabel),
        color: palette[i % palette.length],
        indices: [i],
        rest: false,
      })), { label: otherLabel, color: 'gray', indices: [usage.models.length], rest: true }]
    : [
        { label: 'Codex', color: 'blue', indices: [1], rest: false },
        { label: 'Claude Code', color: 'coral', indices: [0], rest: false },
        { label: 'Pi', color: 'teal', indices: [2], rest: false },
        { label: pluginLabel, color: 'purple', indices: [4], rest: false },
        { label: otherLabel, color: 'gray', indices: [3], rest: true },
      ];
  const dayValues = hasModels
    ? days.map(day => (day.modelTokens || []).map(positive))
    : days.map(day => (day?.tokens || []).map(positive));
  let series = rawBuckets.map(bucket => ({
    ...bucket,
    count: sum(dayValues.map(vals => sum(bucket.indices.map(i => vals[i] || 0)))),
  })).filter(bucket => bucket.count > 0);
  let hiddenModels = [];
  if (series.length > 4) {
    const ranked = series.filter(bucket => !bucket.rest).sort((a, b) => b.count - a.count).slice(0, 3);
    const rest = series.filter(bucket => !ranked.includes(bucket));
    hiddenModels = rest.filter(bucket => !bucket.rest).map(bucket => ({ name: bucket.label, count: bucket.count }));
    series = [
      ...series.filter(bucket => ranked.includes(bucket)),
      { label: otherLabel, color: 'gray', indices: rest.flatMap(bucket => bucket.indices), rest: true, count: sum(rest.map(bucket => bucket.count)) },
    ];
  }
  const totals = days.map(day => sum(day?.tokens || []));
  const peak = Math.max(1, ...totals);
  const periodTotal = sum(totals);
  const unavailableLabel = zh ? '未归类' : 'Unavailable';
  const breakdown = [...series]
    .sort((a, b) => (a.rest ? 1 : b.rest ? -1 : b.count - a.count))
    .map(bucket => {
      let details;
      if (bucket.rest) {
        const rows = hiddenModels.map(row => ({ name: row.name, count: row.count }));
        let missing = bucket.count - sum(rows.map(row => row.count));
        const tail = Array.isArray(usage?.otherModels) ? usage.otherModels : [];
        if (tail.length && tail.every(row => typeof row?.name === 'string' && row.name.trim() && Number.isFinite(row.tokens) && row.tokens > 0)) {
          const reported = sum(tail.map(row => row.tokens));
          if (reported <= missing) {
            rows.push(...tail.map(row => ({ name: row.name.trim(), count: row.tokens })));
            missing -= reported;
          }
        }
        rows.sort((a, b) => b.count - a.count);
        if (missing > 0) rows.push({ name: unavailableLabel, count: missing });
        if (rows.length > 0) {
          details = rows.map(row => ({ name: row.name, tokens: compactTokens(row.count, locale) }));
        }
      }
      return {
        label: bucket.label,
        color: bucket.color,
        percent: periodTotal > 0 ? Math.round((bucket.count / periodTotal) * 100) : 0,
        tokens: compactTokens(bucket.count, locale),
        ...(bucket.rest ? { rest: true } : {}),
        ...(details ? { details } : {}),
      };
    });
  return {
    colors: series.map(bucket => bucket.color),
    bars: dayValues.map((values, index) => ({
      fraction: totals[index] / peak,
      segments: series.map(bucket => sum(bucket.indices.map(i => values[i] || 0))),
    })),
    periodTotal,
    peak,
    breakdown,
  };
}

function staleText(snapshot, now, locale) {
  const updated = snapshot.updatedAtMs ?? snapshot.generatedAtMs;
  const age = updated > 0 ? Math.floor((now.getTime() - updated) / 3_600_000) : 0;
  if (age < 1) return '';
  const old = age >= 24 ? snapshot.strings?.updatedDays : snapshot.strings?.updatedHours;
  return old?.replace('{{n}}', String(age >= 24 ? Math.floor(age / 24) : age)) || new Date(updated).toLocaleDateString(locale);
}

function summary(snapshot, host, name, locale) {
  const { usage, strings } = snapshot;
  const sources = (snapshot.sources || []).filter(source => source?.kind === 'subscription');
  const days = usage.daily.slice(-30);
  const lastDay = usage.days.at(-1);
  const now = new Date();
  const localDay = [now.getFullYear(), String(now.getMonth() + 1).padStart(2, '0'), String(now.getDate()).padStart(2, '0')].join('-');
  const chart = historySeries(usage, days, locale);
  return {
    kind: 'snapshot', host, name, local: usage.scope === 'local', day: lastDay && lastDay !== localDay ? lastDay : '',
    tokens: days.length ? compactTokens(sum(days.at(-1)?.tokens || []), locale) : '',
    extra: Math.max(0, sources.length - 4),
    stale: staleText(snapshot, now, locale),
    plans: sources.slice(0, 4).map(source => ({
      id: source.id,
      name: source.name || source.monogram || '',
      value: source.value == null ? source.label || '—' : source.value + (source.unit || ''),
      rawValue: source.value == null ? source.label || '—' : String(source.value),
      unit: source.value == null ? '' : (source.unit || ''),
      fill: Math.min(1, positive(source.fill)),
      level: source.level || 'normal',
      when: formatResetDuration(source, strings, true, locale),
      stale: !!source.stale,
      brand: usageSourceBrand(source),
    })),
    colors: chart.colors,
    bars: chart.bars,
  };
}

export function buildUsageDashboard(snapshot, host, name, locale) {
  const { usage, strings } = snapshot;
  const now = new Date();
  const localDay = [now.getFullYear(), String(now.getMonth() + 1).padStart(2, '0'), String(now.getDate()).padStart(2, '0')].join('-');
  const days = usage.daily.slice(-30);
  const dayLabels = usage.days.slice(-30);
  const lastDay = dayLabels.at(-1) || '';
  const today = days.at(-1);
  const chart = historySeries(usage, days, locale);
  const zh = /^zh/i.test(locale || '');
  const moneySymbol = typeof snapshot.moneySymbol === 'string' && snapshot.moneySymbol ? snapshot.moneySymbol : (zh ? '¥' : '$');
  const formatMoney = amount => moneySymbol + positive(amount).toLocaleString(locale, { minimumFractionDigits: 2, maximumFractionDigits: 2 });
  const average = days.length ? chart.periodTotal / days.length : 0;
  const avgPrefix = strings?.dailyAverage || (zh ? '日均' : 'Daily avg');
  const tokenUnit = zh ? 'token' : 'tokens';
  const subscriptions = (snapshot.sources || []).filter(source => source?.kind === 'subscription');
  const balances = (snapshot.sources || [])
    .filter(source => source?.kind === 'balance' && (source.value != null || source.label != null))
    .map(source => ({
      id: String(source.id || ''),
      title: String(source.detail?.title || source.name || ''),
      value: String(source.value ?? source.label ?? ''),
    }));
  const updatedMs = snapshot.updatedAtMs ?? snapshot.generatedAtMs;
  return {
    host: host || '',
    hostName: name || '',
    local: usage.scope === 'local',
    dayLabel: lastDay && lastDay !== localDay ? lastDay : (strings?.today || (zh ? '今天' : 'Today')),
    stale: staleText(snapshot, now, locale),
    plans: subscriptions.map(source => ({
      id: String(source.id || ''),
      name: String(source.name || source.monogram || ''),
      value: source.value == null ? String(source.label || '—') : String(source.value) + (source.unit || ''),
      rawValue: source.value == null ? String(source.label || '—') : String(source.value),
      unit: source.value == null ? '' : String(source.unit || ''),
      fill: Math.min(1, positive(source.fill)),
      level: String(source.level || 'normal'),
      when: formatResetDuration(source, strings, false, locale),
      stale: !!source.stale,
      emphasized: !!source.emphasized,
      brand: usageSourceBrand(source),
    })),
    balances,
    hasToday: !!today,
    todayTokens: today ? compactTokens(sum(today.tokens || []), locale) : '',
    estimatedValue: today ? formatMoney(sum(today.money || []) + positive(today.acpEstimate)) : '',
    actualCost: today ? formatMoney(today.paid) : '',
    dailyAverageLabel: average > 0 ? `${avgPrefix} ${compactTokens(average, locale)} ${tokenUnit}` : '',
    averageFraction: chart.peak > 0 ? Math.min(1, average / chart.peak) : 0,
    bars: chart.bars,
    colors: chart.colors,
    startDate: dayLabels[0] || '',
    endDate: lastDay,
    totalTokens: compactTokens(chart.periodTotal, locale),
    breakdown: chart.breakdown,
    updatedLabel: updatedMs > 0 ? new Date(updatedMs).toLocaleString(locale) : '',
  };
}

export function extractModelQuotas(snapshot, locale) {
  if (!snapshot || !Array.isArray(snapshot.sources)) return [];
  return snapshot.sources
    .filter(source => source?.kind === 'subscription' && (source.value != null || source.label != null))
    .map(source => {
      const brand = usageSourceBrand(source);
      const valueText = source.value == null ? String(source.label || '') : String(source.value) + (source.unit || '');
      const when = formatResetDuration(source, snapshot.strings, true, locale);
      return {
        id: String(source.id || ''),
        brandKind: brand.kind,
        title: String(source.detail?.title || source.name || ''),
        shortLabel: [when, valueText].filter(Boolean).join(' · '),
        valueText,
        when,
        fill: Math.min(1, positive(source.fill)),
        level: String(source.level || 'normal'),
        stale: !!source.stale,
      };
    });
}

export class HomeDrawerReads {
  constructor(management) {
    this.management = management;
    this.cache = new Map();
  }
  scope() {
    const app = this.management.app;
    if (this.client !== app.client || this.epoch !== app.authEpoch || this.owner !== app.session?.id || this.locale !== app.locale) {
      this.client = app.client; this.epoch = app.authEpoch; this.owner = app.session?.id; this.locale = app.locale;
      this.cache.clear(); this.last = undefined;
      clearTimeout(this.badgeTimer); this.badgeTimer = undefined;
    }
    const entitled = app.state.devices.filter(device => !app.directoryRead?.has(device.id));
    const ids = new Set(entitled.map(host => host.id));
    for (const id of this.cache.keys()) if (!ids.has(id)) this.cache.delete(id);
    if (this.last && !ids.has(this.last.host)) this.last = undefined;
    if (!app.directoryReady || !this.owner || !this.client || app.state.networkUnavailable) return [];
    return entitled.filter(device => app.available(device.id) && app.homePresence?.get(device.id) !== false);
  }
  binding() {
    const hosts = this.scope();
    const app = this.management.app;
    return JSON.stringify([this.epoch, this.owner, this.locale, hosts.map(host => [host.id, host.title]),
      app.state.devices.filter(host => !app.directoryRead?.has(host.id)).map(host => host.id)]);
  }
  invalidatePlugins(host) {
    const slot = this.cache.get(host);
    if (!slot?.plugins) return;
    delete slot.plugins;
    if (this.badgeTimer) return;
    const app = this.management.app, epoch = app.authEpoch, client = app.client;
    this.badgeTimer = setTimeout(() => {
      this.badgeTimer = undefined;
      if (app.authEpoch === epoch && app.client === client) app.show({ drawerBadgeRevision: (app.state.drawerBadgeRevision || 0) + 1 });
    }, 200);
  }
  read(kind, host) {
    let slot = this.cache.get(host);
    if (!slot) this.cache.set(host, slot = {});
    const saved = slot[kind];
    if (saved && saved.until > Date.now()) return saved.promise;
    const view = this.management.open(kind, host);
    const entry = { until: Infinity };
    const request = kind === 'plugins' ? view.hasUnreadPlugins() : view.usageSnapshot();
    entry.promise = request.then(result => {
      entry.until = Date.now() + reuseMs;
      return result;
    }).catch(error => {
      if (unsupported(error)) entry.until = Date.now() + reuseMs;
      else if (slot[kind] === entry) delete slot[kind];
      throw error;
    }).finally(() => view.close());
    slot[kind] = entry;
    return entry.promise;
  }
  async usage(visible) {
    const hosts = this.scope();
    const app = this.management.app, owner = this.owner, epoch = this.epoch, client = this.client;
    const current = () => visible() && app.session?.id === owner && app.authEpoch === epoch && app.client === client;
    const rank = host => host.id === this.last?.host ? 0 : host.platform === 'darwin' ? 1 : 2;
    let tooOld = 0;
    for (const host of hosts.sort((a, b) => rank(a) - rank(b))) {
      if (!current()) break;
      try {
        const snapshot = await this.read('usage', host.id);
        if (snapshot && current() && this.scope().some(candidate => candidate.id === host.id)) {
          this.last = { host: host.id, name: host.title, snapshot };
          return summary(snapshot, host.id, host.title, this.locale);
        }
      } catch (error) { if (unsupported(error)) tooOld++; }
    }
    this.scope();
    if (current() && this.last) return summary(this.last.snapshot, this.last.host, this.last.name, this.locale);
    return { kind: hosts.length && tooOld === hosts.length ? 'update' : 'waiting' };
  }
  async quotas(host) {
    if (!host) return [];
    const hosts = this.scope();
    if (!hosts.some(candidate => candidate.id === host)) return [];
    try {
      const snapshot = await this.read('usage', host);
      return extractModelQuotas(snapshot, this.locale || 'zh-CN');
    } catch {
      return [];
    }
  }
  async unread(visible) {
    const hosts = this.scope();
    const app = this.management.app, owner = this.owner, epoch = this.epoch, client = this.client;
    const current = () => visible() && app.session?.id === owner && app.authEpoch === epoch && app.client === client;
    for (let i = 0; i < hosts.length && current(); i += 3) {
      const group = hosts.slice(i, i + 3);
      const entries = group.map(host => this.read('plugins', host.id));
      const flags = await Promise.all(entries.map(entry => entry.catch(() => false)));
      const allowed = new Set(this.scope().map(host => host.id));
      if (current() && flags.some((flag, j) => flag && allowed.has(group[j].id) && this.cache.get(group[j].id)?.plugins?.promise === entries[j])) return true;
    }
    return false;
  }
}
