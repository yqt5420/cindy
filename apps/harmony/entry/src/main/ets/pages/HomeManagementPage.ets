import { Workspace, Row as DeviceRow } from '../services/workspace';
import {
  DeviceLiveCardState,
  MachineStatusInfo,
  ManagementView,
  ManageRow,
  ManagedField,
  PeerUpdateStatus,
  ResourceAction,
  ResourceDetail,
  ScheduleRunInfo,
  UsageDashboardData,
  managementText,
} from '../services/homeManagement';
import { UsageDashboardView } from './UsageDashboardView';
import { IconAction, PillAction } from './Controls';
import { DeviceManagementList, ManagementListRow } from './ManagementRows';
import { DeviceMachineStatusCard, PeerUpdateSheet, ScheduleRunDetailSheet, SessionImportSheet } from './HomeManagementSubsheets';
import { PluginDetailSheet } from './PluginSubsheets';
import { ProviderSharesSheet } from './SettingsSubpages';
import { titleTypography } from './titleTypography';
import { hapticTick } from './Motion';

@Component
export struct HomeManagementPage {
  @StorageProp('uiTypeScale') private uiScale: number = 1;
  workspace?: Workspace;
  @Prop locale: string = 'zh-CN';
  @Prop kind: string = '';
  @Prop initialHost: string = '';
  @Prop devices: DeviceRow[] = [];
  close: () => void = () => {};
  @State private host: string = '';
  @State private layer: string = 'main';
  @State private busy: boolean = false;
  @State private problem: string = '';
  @State private rows: ManageRow[] = [];
  @State private selected?: ManageRow = undefined;
  @State private collection?: ManageRow = undefined;
  @State private collectionActions: ResourceAction[] = [];
  openTask: (host: string, id: string) => Promise<void> = async () => {};
  openUrl: (url: string) => void = () => {};
  showDeviceTasks: (id: string) => void = () => {};
  openDesktop: (id: string) => void = () => {};
  openTerminal: (id: string) => void = () => {};

  @State private offlineExpanded: boolean = false;
  @State private otherExpanded: boolean = false;
  @State private query: string = '';
  @State private statusFilter: string = 'all';
  @State private pluginTab: string = 'installed';
  @State private togglingScheduleId: string = '';
  @State private peerUpdates: Record<string, PeerUpdateStatus> = {};
  @State private liveStates: Record<string, DeviceLiveCardState> = {};
  @State private detailMachine?: MachineStatusInfo = undefined;
  private listScroller: ListScroller = new ListScroller();
  private renameOrigin: string = 'main';
  @State private cursor: string = '';
  @State private detail?: ResourceDetail = undefined;
  @State private action?: ResourceAction = undefined;
  @State private values: Record<string, string> = {};
  @State private name: string = '';
  @State private prompt: string = '';
  @State private cron: string = '';
  @State private zone: string = '';
  @State private scheduleDir: string = '';
  @State private scheduleModel: string = '';
  @State private subsheet: string = '';
  @State private selectedRun?: ScheduleRunInfo = undefined;
  @State private usageData?: UsageDashboardData = undefined;
  private session?: ManagementView;
  private updateProbeEpoch: number = 0;

  private isZh(): boolean { return !this.locale || this.locale.toLowerCase().startsWith('zh'); }
  private labels(k: string): string { return this.getUIContext().getHostContext()!.resourceManager.getStringByNameSync('manage_' + k); }
  private copy(key: string): string { return managementText(this.locale, key); }
  private chooseHost(): boolean { return this.kind !== 'devices'; }
  private onlineHosts(): DeviceRow[] { return this.devices.filter((d: DeviceRow) => !d.offline); }
  private hostTitle(id: string): string {
    return this.devices.find((d: DeviceRow) => d.id === id)?.title || (this.isZh() ? '所有电脑' : 'All computers');
  }
  private canOpenComputer(row: ManageRow): boolean {
    return !!row.device?.ready && this.devices.some((d: DeviceRow) => d.id === row.id && !d.offline);
  }
  private shortDeviceId(id: string): string {
    if (id.length <= 24) return id;
    return id.slice(0, 11) + '...' + id.slice(-11);
  }

  aboutToAppear(): void {
    if (!this.chooseHost()) {
      this.selectHost('');
      return;
    }
    if (this.initialHost && this.devices.some((d: DeviceRow) => d.id === this.initialHost && !d.offline)) {
      this.selectHost(this.initialHost);
      return;
    }
    // Auto-select the first online computer for Automations / Plugins / Usage / Resources so we never trap the user on an empty host picker.
    const firstOnline = this.onlineHosts()[0];
    if (firstOnline) {
      this.selectHost(firstOnline.id);
    }
  }

  aboutToDisappear(): void {
    ++this.updateProbeEpoch;
    this.session?.close();
    this.session = undefined;
  }

  private probePeerUpdates(rows: ManageRow[]): void {
    if (this.kind !== 'devices' || !this.session) return;
    const epoch = ++this.updateProbeEpoch;
    const s = this.session;
    const candidates = rows.filter((r: ManageRow) => this.canOpenComputer(r));
    for (const r of candidates) {
      s.probeDeviceLive(r.id).then((live: DeviceLiveCardState | null) => {
        if (epoch !== this.updateProbeEpoch || s !== this.session || !live) return;
        const next: Record<string, DeviceLiveCardState> = {};
        for (const key of Object.keys(this.liveStates)) next[key] = this.liveStates[key];
        next[r.id] = live;
        this.liveStates = next;
      }).catch(() => {});
      s.peerUpdateStatus(r.id, false).then((status: PeerUpdateStatus) => {
        if (epoch !== this.updateProbeEpoch || s !== this.session) return;
        const next: Record<string, PeerUpdateStatus> = {};
        for (const key of Object.keys(this.peerUpdates)) next[key] = this.peerUpdates[key];
        next[r.id] = status;
        this.peerUpdates = next;
      }).catch(() => {});
    }
  }

  private selectHost(id: string): void {
    this.session?.close();
    this.host = id;
    this.busy = false;
    this.rows = [];
    this.usageData = undefined;
    this.problem = '';
    this.layer = 'main';
    this.selected = undefined;
    this.detailMachine = undefined;
    this.query = '';
    this.statusFilter = 'all';
    this.session = this.workspace!.management.open(this.kind, id);
    this.run(async (s: ManagementView) => {
      if (this.kind === 'usage') {
        const hostTitle = this.devices.find((d: DeviceRow) => d.id === id)?.title || '';
        this.usageData = await s.usageDashboard(hostTitle) || undefined;
      } else {
        const next = await s.list();
        this.rows = next;
        if (this.kind === 'devices') this.probePeerUpdates(next);
      }
    });
  }

  private async run(work: (s: ManagementView) => Promise<void>): Promise<void> {
    const s = this.session;
    if (!s || this.busy) return;
    this.busy = true;
    this.problem = '';
    try { await work(s); }
    catch (e) { if (s === this.session) this.problem = (e as Error).message; }
    finally { if (s === this.session) this.busy = false; }
  }

  private confirm(title: string, message: string): Promise<boolean> {
    return new Promise<boolean>((resolve: (value: boolean) => void): void => {
      AlertDialog.show({
        title, message,
        primaryButton: { value: $r('app.string.cancel'), action: () => resolve(false) },
        secondaryButton: { value: $r('app.string.manage_allow'), action: () => resolve(true) },
        cancel: () => resolve(false),
      });
    });
  }

  private async loadCollection(s: ManagementView, append: boolean): Promise<void> {
    if (!this.collection) return;
    const page = await s.collection(this.collection.id, append ? this.cursor : undefined);
    this.collectionActions = s.collectionActions();
    this.rows = append ? [...this.rows, ...page.rows] : page.rows;
    this.cursor = page.cursor;
    this.layer = 'collection';
  }

  private async toggleScheduleSwitch(r: ManageRow, nextActive: boolean): Promise<void> {
    const s = this.session;
    if (!s || this.togglingScheduleId) return;
    const action = nextActive ? 'resume' : 'pause';
    this.togglingScheduleId = r.id;
    try {
      await s.scheduleAction(action, r.id);
      if (s === this.session) {
        this.rows = await s.list();
      }
    } catch (e) {
      if (s === this.session) this.problem = (e as Error).message;
    } finally {
      if (this.togglingScheduleId === r.id) this.togglingScheduleId = '';
    }
  }

  private async perform(s: ManagementView, r: ManageRow, action: string): Promise<void> {
    this.selected = r;
    if (this.kind === 'resources') {
      if (this.layer === 'main') { this.collection = r; await this.loadCollection(s, false); }
      else { this.detail = await s.detail(r.id); this.layer = 'resource'; }
      return;
    }
    if (this.kind === 'devices') {
      if (action === 'rename') { this.renameOrigin = this.layer; this.name = r.device?.rawName || ''; this.layer = 'rename'; }
      else if (action === 'remove' && await this.confirm(r.title, this.labels('remove_explain'))) {
        await s.device('remove', r.id);
        this.rows = await s.list();
        this.layer = 'main';
        this.selected = undefined;
      }
      return;
    }
    if (this.kind === 'schedules') {
      if (action === 'add' || action === 'edit') {
        const f = action === 'add' ? undefined : await s.schedule(r.id);
        this.name = f?.name || '';
        this.prompt = f?.prompt || '';
        this.cron = f?.cron || '0 9 * * *';
        this.zone = f?.zone || Intl.DateTimeFormat().resolvedOptions().timeZone || 'UTC';
        this.scheduleDir = f?.workingDir || '';
        this.scheduleModel = f?.model || '';
        this.layer = 'schedule';
      } else if (action === 'history') {
        this.rows = await s.scheduleAction(action, r.id);
        this.layer = 'history';
      } else if (await this.confirm(this.labels(action), r.title)) {
        await s.scheduleAction(action, r.id);
        this.rows = await s.list();
      }
      return;
    }
    if (this.kind === 'plugins' && await this.confirm(this.labels(action), r.title)) {
      await s.plugin(action, r.id, (message: string) => this.confirm(r.title, message));
      this.rows = await s.list();
    }
  }

  private async save(s: ManagementView): Promise<void> {
    if (this.layer === 'rename') {
      const id = this.selected!.id;
      await s.device('rename', id, this.name);
      this.rows = await s.list();
      this.selected = this.rows.find((item: ManageRow) => item.id === id);
      this.layer = this.selected ? this.renameOrigin : 'main';
      return;
    } else {
      await s.writeSchedule(this.selected?.id || '', {
        name: this.name, prompt: this.prompt, cron: this.cron, zone: this.zone,
        workingDir: this.scheduleDir, model: this.scheduleModel,
      });
    }
    this.layer = 'main';
    this.selected = undefined;
    this.rows = await s.list();
  }

  private back(): boolean {
    if (this.busy) { this.session?.close(); this.close(); return true; }
    if (this.layer === 'rename') { this.layer = this.renameOrigin; return true; }
    if (this.layer === 'device') { this.layer = 'main'; this.selected = undefined; this.detailMachine = undefined; return true; }
    if (this.layer === 'fields') { this.layer = this.selected ? 'resource' : 'collection'; return true; }
    if (this.layer === 'resource') { this.run((s: ManagementView) => this.loadCollection(s, false)); return true; }
    if (this.layer !== 'main') {
      this.layer = 'main';
      this.selected = undefined;
      this.run(async (s: ManagementView) => { this.rows = await s.list(); });
      return true;
    }
    this.close();
    return true;
  }

  private updateField(id: string, value: string): void {
    const next: Record<string, string> = {};
    for (const key of Object.keys(this.values)) next[key] = this.values[key];
    next[id] = value;
    this.values = next;
  }

  @Builder fields(f: ManagedField) {
    Column() {
      Text(f.title).fontColor($r('app.color.ink'))
      if (f.kind === 'toggle') {
        Toggle({ type: ToggleType.Switch, isOn: this.values[f.id] === 'true' })
          .onChange((on: boolean) => this.updateField(f.id, String(on)))
      } else if (f.kind === 'select') {
        Select(f.options.map((o: DeviceRow): SelectOption => ({ value: o.title })))
          .onSelect((i: number) => this.updateField(f.id, f.options[i].id))
      } else {
        TextInput({ text: this.values[f.id] || '' }).onChange((v: string) => this.updateField(f.id, v))
      }
    }.alignItems(HorizontalAlign.Start).width('100%')
  }

  private title(): string {
    if (this.layer === 'device') return this.isZh() ? '设备详情' : this.copy('details');
    if (this.layer === 'rename') return this.labels('rename');
    if (this.layer === 'schedule') return this.labels(this.selected?.id ? 'edit' : 'add');
    if (this.layer === 'history') return this.labels('history');
    if (this.layer === 'fields') return this.action?.title || this.labels(this.kind);
    if (this.layer === 'resource') return this.detail?.title || this.labels(this.kind);
    if (this.layer === 'collection') return this.collection?.title || this.labels(this.kind);
    return this.labels(this.kind);
  }

  private scheduleCount(filter: string): number {
    if (filter === 'all') return this.rows.length;
    if (filter === 'active') return this.rows.filter((r: ManageRow) => r.detail === 'active' || r.detail === 'expired').length;
    return this.rows.filter((r: ManageRow) => r.detail === filter).length;
  }

  private filtered(): ManageRow[] {
    if (this.layer !== 'main' || (this.kind !== 'schedules' && this.kind !== 'plugins')) return this.rows;
    const query = this.query.trim().toLocaleLowerCase();
    return this.rows.filter((r: ManageRow) => {
      const hay = (r.title + ' ' + (r.plugin?.description || '')).toLocaleLowerCase();
      if (query && !hay.includes(query)) return false;
      if (this.kind === 'schedules') {
        if (this.statusFilter === 'all') return true;
        if (this.statusFilter === 'active') return r.detail === 'active' || r.detail === 'expired';
        return r.detail === this.statusFilter;
      }
      return true;
    });
  }

  private act(row: ManageRow, action: string): void {
    this.run((s: ManagementView) => this.perform(s, row, action));
  }

  private menu(row: ManageRow): MenuElement[] {
    return row.actions.map((key: string): MenuElement => ({ value: this.labels(key), action: () => this.act(row, key) }));
  }

  private sectionRows(prefix: string): ManageRow[] {
    const rows = this.filtered();
    return prefix ? rows.filter((row: ManageRow) => row.id.startsWith(prefix)) : rows;
  }

  @Builder hostPickerMenu() {
    Menu() {
      ForEach(this.onlineHosts(), (d: DeviceRow) => {
        MenuItem({ content: d.title }).selected(this.host === d.id).selectIcon(true)
          .onClick(() => { if (this.host !== d.id) this.selectHost(d.id); })
      }, (d: DeviceRow) => d.id)
    }
  }

  @Builder scheduleSwipeEnd(r: ManageRow) {
    Row() {
      Button(this.labels('run')).height('100%').fontSize(13 * this.uiScale)
        .backgroundColor($r('app.color.chip')).fontColor($r('app.color.ink')).borderRadius(0)
        .onClick(() => { hapticTick(); this.act(r, 'run'); })
      Button(this.labels('edit')).height('100%').fontSize(13 * this.uiScale)
        .backgroundColor($r('app.color.line')).fontColor($r('app.color.ink')).borderRadius(0)
        .onClick(() => { hapticTick(); this.act(r, 'edit'); })
      Button(this.labels('delete')).height('100%').fontSize(13 * this.uiScale)
        .backgroundColor($r('app.color.danger')).fontColor($r('app.color.on_action')).borderRadius(0)
        .onClick(() => { hapticTick(); this.act(r, 'delete'); })
    }
  }

  @Builder schedulesScreen() {
    Column() {
      if (this.onlineHosts().length > 1) {
        Row({ space: 6 }) {
          SymbolGlyph($r('sys.symbol.desktop')).fontSize(15).fontColor([$r('app.color.muted')])
          Text(this.hostTitle(this.host)).fontSize(14 * this.uiScale).fontWeight(FontWeight.Medium).fontColor($r('app.color.ink'))
          SymbolGlyph($r('sys.symbol.chevron_down')).fontSize(11).fontColor([$r('app.color.muted')])
        }.padding({ left: 16, right: 16, top: 8, bottom: 4 }).alignSelf(ItemAlign.Start).bindMenu(this.hostPickerMenu)
      }
      // Search bar (soft rounded rectangle, matching Screenshot 3)
      Row({ space: 8 }) {
        SymbolGlyph($r('sys.symbol.magnifyingglass')).fontSize(16).fontColor([$r('app.color.faint')])
        TextInput({ text: this.query, placeholder: this.copy('searchSchedules') || (this.isZh() ? '搜索自动化' : 'Search automations') })
          .id('management-search').layoutWeight(1).height(40).fontSize(15 * this.uiScale)
          .fontColor($r('app.color.ink')).placeholderColor($r('app.color.faint'))
          .backgroundColor(Color.Transparent).padding({ left: 0, right: 0 })
          .onChange((value: string) => { this.query = value; })
        if (this.query.trim()) {
          Button({ type: ButtonType.Circle }) {
            SymbolGlyph($r('sys.symbol.xmark')).fontSize(13).fontColor([$r('app.color.faint')])
          }.width(30).height(30).padding(0).backgroundColor(Color.Transparent)
            .onClick(() => { this.query = ''; })
        }
      }
        .height(42).margin({ left: 16, right: 16, top: 10, bottom: 10 }).padding({ left: 14, right: 8 })
        .backgroundColor($r('app.color.chip')).borderRadius(12).alignItems(VerticalAlign.Center)

      // 3-Segment Tab Bar: 全部 N | 活跃 N | 已暂停 N
      Row({ space: 2 }) {
        ForEach(['all', 'active', 'paused'], (key: string) => {
          Button({ type: ButtonType.Normal }) {
            Row({ space: 4 }) {
              Text(this.copy('filters.' + key) || (key === 'all' ? '全部' : key === 'active' ? '活跃' : '已暂停'))
                .fontSize(14 * this.uiScale)
                .fontWeight(this.statusFilter === key ? 600 : FontWeight.Normal)
                .fontColor(this.statusFilter === key ? $r('app.color.ink') : $r('app.color.muted'))
              if (this.scheduleCount(key) > 0) {
                Text(String(this.scheduleCount(key)))
                  .fontSize(13 * this.uiScale)
                  .fontColor(this.statusFilter === key ? $r('app.color.muted') : $r('app.color.faint'))
              }
            }.justifyContent(FlexAlign.Center)
          }
            .id('schedule-filter-' + key)
            .layoutWeight(1)
            .height(34)
            .padding(0)
            .borderRadius(9)
            .backgroundColor(this.statusFilter === key ? $r('app.color.panel') : Color.Transparent)
            .onClick(() => { this.statusFilter = key; })
        }, (key: string) => key)
      }
        .height(40).margin({ left: 16, right: 16, bottom: 8 }).padding(3)
        .backgroundColor($r('app.color.chip')).borderRadius(12)

      List() {
        if (this.filtered().length) {
          ListItem() {
            Text(this.isZh() ? this.filtered().length + ' 个自动化' : this.filtered().length + ' automations')
              .fontSize(13 * this.uiScale).fontColor($r('app.color.muted'))
              .width('100%').padding({ left: 20, right: 20, top: 6, bottom: 8 })
          }
          ListItemGroup() {
            ForEach(this.filtered(), (r: ManageRow) => {
              ListItem() {
                Row({ space: 12 }) {
                  Button({ type: ButtonType.Normal }) {
                    Row({ space: 12 }) {
                      Circle().width(8).height(8)
                        .fill(r.detail === 'active' ? $r('app.color.status_awaiting') : $r('app.color.tag_gray'))
                      Column({ space: 4 }) {
                        Text(r.title)
                          .fontSize(16 * this.uiScale).fontWeight(600)
                          .fontColor(r.detail === 'paused' ? $r('app.color.muted') : $r('app.color.ink'))
                          .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
                        Text(r.schedule?.subtitle || this.copy('filters.' + r.detail) || r.detail)
                          .fontSize(13 * this.uiScale).fontColor($r('app.color.muted'))
                          .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
                      }.alignItems(HorizontalAlign.Start).layoutWeight(1)
                    }.width('100%').alignItems(VerticalAlign.Center)
                  }.id('management-row-' + r.id).layoutWeight(1).padding({ left: 16, right: 8, top: 14, bottom: 14 })
                    .backgroundColor(Color.Transparent)
                    .onClick(() => this.act(r, 'history'))

                  if (r.detail !== 'expired') {
                    if (this.togglingScheduleId === r.id) {
                      LoadingProgress().width(20).height(20).color($r('app.color.muted')).margin({ right: 16 })
                    } else {
                      Toggle({ type: ToggleType.Switch, isOn: r.detail === 'active' })
                        .id('schedule-switch-' + r.id)
                        .selectedColor($r('app.color.action'))
                        .enabled(!this.busy && !this.togglingScheduleId)
                        .margin({ right: 14 })
                        .onChange((on: boolean) => {
                          if ((r.detail === 'active') !== on) this.toggleScheduleSwitch(r, on);
                        })
                    }
                  }
                }.width('100%').backgroundColor($r('app.color.panel')).alignItems(VerticalAlign.Center)
              }.swipeAction({ end: () => { this.scheduleSwipeEnd(r); } })
            }, (r: ManageRow) => JSON.stringify([r.id, r.title, r.detail, r.schedule?.subtitle, this.togglingScheduleId === r.id]))
          }.margin({ left: 16, right: 16 }).backgroundColor($r('app.color.panel')).borderRadius(16)
            .border({ width: '1px', color: $r('app.color.line'), radius: 16 }).clip(true)
            .divider({ strokeWidth: '1px', color: $r('app.color.line'), startMargin: 36, endMargin: 16 })
        } else if (!this.busy && !this.problem) {
          ListItem() {
            Text($r('app.string.manage_empty')).fontSize(15 * this.uiScale).fontColor($r('app.color.muted')).padding(20)
          }
        }
      }.id('management-list').layoutWeight(1).width('100%').edgeEffect(EdgeEffect.Spring).scrollBar(BarState.Off).contentEndOffset(24)
    }.width('100%').layoutWeight(1)
  }

  @Builder pluginIcon(url: string) {
    if (url) {
      Image(url).width(48).height(48).borderRadius(12).objectFit(ImageFit.Cover).backgroundColor($r('app.color.chip'))
    } else {
      Stack({ alignContent: Alignment.Center }) {
        SymbolGlyph($r('sys.symbol.puzzle')).fontSize(22).fontColor([$r('app.color.muted')])
      }.width(48).height(48).borderRadius(12).backgroundColor($r('app.color.chip'))
    }
  }

  @Builder pluginCardGroup(prefix: string, heading: string) {
    if (this.sectionRows(prefix).length) {
      ListItem() {
        Text(heading).fontSize(13 * this.uiScale).fontColor($r('app.color.muted')).fontWeight(FontWeight.Medium)
          .width('100%').padding({ left: 20, right: 20, top: 8, bottom: 8 })
      }
      ListItemGroup() {
        ForEach(this.sectionRows(prefix), (r: ManageRow) => {
          ListItem() {
            Row({ space: 14 }) {
              Button({ type: ButtonType.Normal }) {
                Row({ space: 14 }) {
                  this.pluginIcon(r.plugin?.iconUrl || '')
                  Column({ space: 4 }) {
                    Text(r.title).fontSize(17 * this.uiScale).fontWeight(600).fontColor($r('app.color.ink'))
                      .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
                    Text(r.plugin?.description || r.detail || '')
                      .fontSize(14 * this.uiScale).lineHeight(20 * this.uiScale).fontColor($r('app.color.muted'))
                      .maxLines(2).textOverflow({ overflow: TextOverflow.Ellipsis })
                  }.alignItems(HorizontalAlign.Start).layoutWeight(1)
                }.width('100%').alignItems(VerticalAlign.Center)
              }.id('management-row-' + r.id).layoutWeight(1).padding({ left: 16, right: 8, top: 14, bottom: 14 })
                .backgroundColor(Color.Transparent)
                .onClick(() => { this.selected = r; this.subsheet = 'plugin-detail'; })

              if (prefix === 'installed:') {
                Button({ type: ButtonType.Circle }) {
                  SymbolGlyph($r('sys.symbol.info_circle')).fontSize(20).fontColor([$r('app.color.faint')])
                }.id('plugin-info-' + r.id).width(40).height(40).margin({ right: 8 }).padding(0)
                  .backgroundColor(Color.Transparent)
                  .onClick(() => { this.selected = r; this.subsheet = 'plugin-detail'; })
              } else {
                Button(r.actions.includes('update') ? this.labels('update') : this.labels('install'), { type: ButtonType.Capsule })
                  .id('plugin-market-act-' + r.id).height(32).fontSize(13 * this.uiScale).fontWeight(FontWeight.Medium)
                  .backgroundColor($r('app.color.chip')).fontColor($r('app.color.ink'))
                  .margin({ right: 14 }).padding({ left: 14, right: 14 })
                  .enabled(!this.busy)
                  .onClick(() => this.act(r, r.actions.includes('update') ? 'update' : 'install'))
              }
            }.width('100%').backgroundColor($r('app.color.panel')).alignItems(VerticalAlign.Center)
          }
        }, (r: ManageRow) => JSON.stringify([r.id, r.title, r.plugin?.iconUrl, r.plugin?.description, r.plugin?.enabled]))
      }.margin({ left: 16, right: 16, bottom: 12 }).backgroundColor($r('app.color.panel')).borderRadius(16)
        .border({ width: '1px', color: $r('app.color.line'), radius: 16 }).clip(true)
        .divider({ strokeWidth: '1px', color: $r('app.color.line'), startMargin: 78, endMargin: 16 })
    }
  }

  @Builder pluginsScreen() {
    Column() {
      // Inline host scope dropdown (matching Screenshot 2: 🖥 所有电脑 ⌄)
      Row({ space: 6 }) {
        SymbolGlyph($r('sys.symbol.desktop')).fontSize(15).fontColor([$r('app.color.muted')])
        Text(this.onlineHosts().length === 1 ? (this.isZh() ? '所有电脑' : 'All computers') : this.hostTitle(this.host))
          .fontSize(15 * this.uiScale).fontWeight(FontWeight.Medium).fontColor($r('app.color.ink'))
        SymbolGlyph($r('sys.symbol.chevron_down')).fontSize(11).fontColor([$r('app.color.muted')])
      }.padding({ left: 16, right: 16, top: 12, bottom: 8 }).alignSelf(ItemAlign.Start).bindMenu(this.hostPickerMenu)

      // Clean white rounded search box (matching Screenshot 2)
      Row({ space: 8 }) {
        SymbolGlyph($r('sys.symbol.magnifyingglass')).fontSize(17).fontColor([$r('app.color.faint')])
        TextInput({ text: this.query, placeholder: this.copy('searchPlugins') || (this.isZh() ? '搜索插件' : 'Search plugins') })
          .id('management-search').layoutWeight(1).height(40).fontSize(15 * this.uiScale)
          .fontColor($r('app.color.ink')).placeholderColor($r('app.color.faint'))
          .backgroundColor(Color.Transparent).padding({ left: 0, right: 0 })
          .onChange((value: string) => { this.query = value; })
        if (this.query.trim()) {
          Button({ type: ButtonType.Circle }) {
            SymbolGlyph($r('sys.symbol.xmark')).fontSize(13).fontColor([$r('app.color.faint')])
          }.width(30).height(30).padding(0).backgroundColor(Color.Transparent)
            .onClick(() => { this.query = ''; })
        }
      }
        .height(44).margin({ left: 16, right: 16, bottom: 12 }).padding({ left: 14, right: 8 })
        .backgroundColor($r('app.color.panel')).borderRadius(12)
        .border({ width: '1px', color: $r('app.color.line'), radius: 12 }).alignItems(VerticalAlign.Center)

      // Full-width black/grey Segmented Pill Toggle: 已安装 | 插件市场 (Screenshot 2)
      if (!this.query.trim()) {
        Row() {
          Button({ type: ButtonType.Capsule }) {
            Text(this.copy('installed') || (this.isZh() ? '已安装' : 'Installed'))
              .fontSize(15 * this.uiScale).fontWeight(600)
              .fontColor(this.pluginTab === 'installed' ? $r('app.color.on_action') : $r('app.color.muted'))
          }.id('plugins-tab-installed').layoutWeight(1).height(40).padding(0)
            .backgroundColor(this.pluginTab === 'installed' ? $r('app.color.action') : Color.Transparent)
            .onClick(() => { this.pluginTab = 'installed'; })
          Button({ type: ButtonType.Capsule }) {
            Text(this.isZh() ? '插件市场' : 'Marketplace')
              .fontSize(15 * this.uiScale).fontWeight(600)
              .fontColor(this.pluginTab === 'market' ? $r('app.color.on_action') : $r('app.color.muted'))
          }.id('plugins-tab-market').layoutWeight(1).height(40).padding(0)
            .backgroundColor(this.pluginTab === 'market' ? $r('app.color.action') : Color.Transparent)
            .onClick(() => { this.pluginTab = 'market'; })
        }
          .height(44).margin({ left: 16, right: 16, bottom: 10 }).padding(2)
          .backgroundColor($r('app.color.chip')).borderRadius(22)
      }

      List() {
        if (this.query.trim() || this.pluginTab === 'installed') {
          this.pluginCardGroup('installed:', this.copy('installed') || (this.isZh() ? '已安装' : 'Installed'))
        }
        if (this.query.trim() || this.pluginTab === 'market') {
          this.pluginCardGroup('market:', this.isZh() ? '插件市场' : 'Marketplace')
        }
        if (!this.busy && !this.problem) {
          if ((this.pluginTab === 'installed' && !this.query.trim() && !this.sectionRows('installed:').length) ||
            (this.pluginTab === 'market' && !this.query.trim() && !this.sectionRows('market:').length) ||
            (this.query.trim() && !this.filtered().length)) {
            ListItem() {
              Text($r('app.string.manage_empty')).fontSize(15 * this.uiScale).fontColor($r('app.color.muted')).padding(20)
            }
          }
        }
      }.id('management-list').layoutWeight(1).width('100%').edgeEffect(EdgeEffect.Spring).scrollBar(BarState.Off).contentEndOffset(24)
    }.width('100%').layoutWeight(1)
  }

  @Builder rowGroup(prefix: string, heading: string) {
    if (this.sectionRows(prefix).length) {
      if (heading) {
        ListItem() {
          Text(heading).fontSize(13 * this.uiScale).fontColor($r('app.color.faint')).fontWeight(FontWeight.Medium)
            .width('100%').padding({ left: 28, right: 20, top: 12, bottom: 8 })
        }
      }
      ListItemGroup() {
        ForEach(this.sectionRows(prefix), (r: ManageRow) => {
          ListItem() {
            ManagementListRow({
              title: r.title,
              subtitle: r.detail,
              icon: this.kind === 'resources' ? $r('sys.symbol.folder') : undefined,
              control: 'management-row-' + r.id,
              active: !this.busy,
              menu: this.menu(r),
              chevron: this.kind === 'resources' || (this.kind === 'schedules' && this.layer === 'history' && !!r.run),
              open: this.kind === 'resources' ? () => this.act(r, '') :
                this.kind === 'schedules' && this.layer === 'history' && r.run ? () => { this.selectedRun = r.run; this.subsheet = 'run-detail'; } : undefined,
            })
          }
        }, (r: ManageRow) => JSON.stringify(r))
      }.margin({ left: 16, right: 16 }).border({ width: '1px', color: $r('app.color.line'), radius: 16 }).clip(true)
        .divider({ strokeWidth: '1px', color: $r('app.color.line'), startMargin: 16 })
    }
  }

  private heroHardwareLine(r: ManageRow): string {
    const d = r.device;
    if (!d) return '';
    const parts: string[] = [];
    if (d.modelLabel) parts.push(d.modelLabel);
    else if (d.platformLabel) parts.push(d.platformLabel);
    if (d.osVersion) {
      const osText = d.platformLabel && d.modelLabel && !d.osVersion.toLowerCase().includes(d.platformLabel.toLowerCase())
        ? d.platformLabel + ' ' + d.osVersion : d.osVersion;
      parts.push(osText);
    }
    return parts.join(' · ') || d.platformRaw || '';
  }

  private heroStatusLine(r: ManageRow): string {
    const d = r.device;
    if (!d) return '';
    if (!d.online) {
      return [d.status, d.lastSeenText].filter((v: string) => !!v).join(' · ');
    }
    const parts: string[] = [];
    if (this.detailMachine && this.detailMachine.idleSeconds >= 0) {
      parts.push(this.detailMachine.idleSeconds < 60
        ? (this.isZh() ? '正在使用' : 'Active now')
        : (this.isZh() ? '空闲 ' + Math.floor(this.detailMachine.idleSeconds / 60) + ' 分钟' : 'Idle ' + Math.floor(this.detailMachine.idleSeconds / 60) + 'm'));
    } else if (d.status) {
      parts.push(d.status);
    }
    if (this.detailMachine && this.detailMachine.onBattery !== null) {
      parts.push(this.detailMachine.onBattery ? (this.isZh() ? '使用电池' : 'On battery') : (this.isZh() ? '已接电源' : 'Plugged in'));
    }
    return parts.join(' · ');
  }

  @Builder specRow(label: string, value: string, highlightUpdate: boolean = false, onTap?: () => void) {
    Row({ space: 12 }) {
      Text(label).fontSize(16 * this.uiScale).fontColor($r('app.color.ink')).layoutWeight(1)
      if (highlightUpdate) {
        Row({ space: 5 }) {
          Stack({ alignContent: Alignment.Center }) {
            SymbolGlyph($r('sys.symbol.arrow_up')).fontSize(10).fontColor([$r('app.color.status_awaiting')])
          }.width(16).height(16).borderRadius(8).border({ width: 1, color: $r('app.color.status_awaiting') })
          Text(value).fontSize(15 * this.uiScale).fontColor($r('app.color.ink'))
        }
      } else {
        Text(value).fontSize(15 * this.uiScale).fontColor($r('app.color.muted')).textAlign(TextAlign.End)
          .constraintSize({ maxWidth: '68%' }).copyOption(CopyOptions.LocalDevice)
      }
    }
      .width('100%').constraintSize({ minHeight: 52 }).padding({ left: 16, right: 16, top: 10, bottom: 10 })
      .backgroundColor($r('app.color.panel'))
      .onClick(() => { if (onTap) onTap(); })
  }

  @Builder deviceDetails(r: ManageRow) {
    Scroll() {
      Column({ space: 16 }) {
        // 1. Hero Header Row (Screenshots 4 & 5)
        Row({ space: 14 }) {
          Stack({ alignContent: Alignment.BottomEnd }) {
            Stack({ alignContent: Alignment.Center }) {
              Image(/laptop|book|wujie|surface|xps|thinkpad|air/i.test(r.device?.modelLabel || '') ? $r('app.media.menu_laptop') : $r('app.media.task_monitor'))
                .width(26).height(26).fillColor('#111111')
            }.width(56).height(56).borderRadius(14).backgroundColor('#FFFFFC')
              .border({ width: 0.5, color: '#E8E8E2', radius: 14 })
            Circle().width(11).height(11)
              .fill(this.canOpenComputer(r) ? '#26B8A6' : '#8E8E88')
              .stroke($r('app.color.canvas')).strokeWidth(2)
              .margin({ right: -2, bottom: -2 })
          }.width(56).height(56)

          Column({ space: 4 }) {
            Text(r.title).fontSize(20 * this.uiScale).fontWeight(600).fontColor($r('app.color.ink'))
              .maxLines(2).textOverflow({ overflow: TextOverflow.Ellipsis })
            if (this.heroHardwareLine(r)) {
              Text(this.heroHardwareLine(r)).fontSize(13 * this.uiScale).fontColor($r('app.color.muted'))
                .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
            }
            if (this.heroStatusLine(r)) {
              Text(this.heroStatusLine(r)).fontSize(13 * this.uiScale).fontColor($r('app.color.muted'))
                .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
            }
          }.alignItems(HorizontalAlign.Start).layoutWeight(1)
        }.width('100%').alignItems(VerticalAlign.Center)

        // 2. Prominent Update Banner Card (Screenshot 4)
        if (this.peerUpdates[r.id] && (this.peerUpdates[r.id].state === 'available' || this.peerUpdates[r.id].state === 'ready') && this.peerUpdates[r.id].targetVersion) {
          Row({ space: 12 }) {
            Stack({ alignContent: Alignment.Center }) {
              Stack({ alignContent: Alignment.Center }) {
                SymbolGlyph($r('sys.symbol.arrow_up')).fontSize(12).fontColor([$r('app.color.status_awaiting')])
              }.width(22).height(22).borderRadius(11).border({ width: 1.5, color: $r('app.color.status_awaiting') })
            }.width(38).height(38).borderRadius(12).backgroundColor($r('app.color.chip'))
            Column({ space: 2 }) {
              Text((this.isZh() ? '有新版本 ' : 'Update available ') + this.peerUpdates[r.id].targetVersion)
                .fontSize(16 * this.uiScale).fontWeight(600).fontColor($r('app.color.ink'))
              Text((this.peerUpdates[r.id].currentVersion || r.device?.appVersion || '') + ' → ' + this.peerUpdates[r.id].targetVersion)
                .fontSize(13 * this.uiScale).fontColor($r('app.color.muted'))
            }.alignItems(HorizontalAlign.Start).layoutWeight(1)
            Button(this.isZh() ? '更新' : 'Update', { type: ButtonType.Capsule })
              .id('device-detail-update-cta').height(36).fontSize(14 * this.uiScale).fontWeight(600)
              .backgroundColor($r('app.color.action')).fontColor($r('app.color.on_action'))
              .padding({ left: 18, right: 18 })
              .onClick(() => { this.subsheet = 'peer-update'; })
          }.width('100%').padding(14).backgroundColor($r('app.color.panel')).borderRadius(16)
            .border({ width: '1px', color: $r('app.color.line'), radius: 16 })
        }

        // 3. Live Bento Status Section (CPU + Memory + Disk, Screenshot 4)
        if (this.canOpenComputer(r)) {
          DeviceMachineStatusCard({
            view: this.session,
            hostId: r.id,
            cpuModel: r.device?.cpuLabel || '',
            locale: this.locale,
            onLoaded: (info: MachineStatusInfo) => { this.detailMachine = info; },
          })
        }

        // 4. 系统与版本 Grouped Card (Screenshots 4 & 5)
        Column({ space: 8 }) {
          Text(this.isZh() ? '系统与版本' : 'System & Version')
            .fontSize(13 * this.uiScale).fontWeight(FontWeight.Medium).fontColor($r('app.color.muted'))
            .width('100%').padding({ left: 4 })
          Column() {
            this.specRow(
              this.isZh() ? 'Cindy 版本' : 'Cindy Version',
              this.peerUpdates[r.id]?.targetVersion && (this.peerUpdates[r.id].state === 'available' || this.peerUpdates[r.id].state === 'ready')
                ? ((this.peerUpdates[r.id].currentVersion || r.device?.appVersion || '') + ' → ' + this.peerUpdates[r.id].targetVersion)
                : (r.device?.appVersion || '—'),
              !!(this.peerUpdates[r.id]?.targetVersion && (this.peerUpdates[r.id].state === 'available' || this.peerUpdates[r.id].state === 'ready')),
              this.canOpenComputer(r) ? () => { this.subsheet = 'peer-update'; } : undefined,
            )
            if (!r.device?.online && r.device?.lastSeenText) {
              Divider().strokeWidth('1px').color($r('app.color.line')).margin({ left: 16, right: 16 })
              this.specRow(this.isZh() ? '最近在线' : 'Last Seen', r.device.lastSeenText)
            }
            Divider().strokeWidth('1px').color($r('app.color.line')).margin({ left: 16, right: 16 })
            this.specRow(this.isZh() ? '设备 ID' : 'Device ID', this.shortDeviceId(r.id))
          }.width('100%').backgroundColor($r('app.color.panel')).borderRadius(16)
            .border({ width: '1px', color: $r('app.color.line'), radius: 16 }).clip(true)
        }.width('100%')

        // 5. 管理 Grouped Card (Screenshots 4 & 5)
        Column({ space: 8 }) {
          Text(this.isZh() ? '管理' : 'Manage')
            .fontSize(13 * this.uiScale).fontWeight(FontWeight.Medium).fontColor($r('app.color.muted'))
            .width('100%').padding({ left: 4 })
          Column() {
            if (this.canOpenComputer(r)) {
              ManagementListRow({ title: this.isZh() ? '远程终端' : 'Remote Terminal', chevron: true, control: 'device-detail-terminal', open: () => this.openTerminal(r.id) })
              Divider().strokeWidth('1px').color($r('app.color.line')).margin({ left: 16, right: 16 })
              ManagementListRow({ title: $r('app.string.session_import_title'), chevron: true, control: 'device-detail-import', open: () => { this.subsheet = 'session-import'; } })
              Divider().strokeWidth('1px').color($r('app.color.line')).margin({ left: 16, right: 16 })
              ManagementListRow({ title: $r('app.string.provider_shares_title'), chevron: true, control: 'device-detail-shares', open: () => { this.subsheet = 'provider-shares'; } })
              Divider().strokeWidth('1px').color($r('app.color.line')).margin({ left: 16, right: 16 })
              ManagementListRow({ title: this.copy('tasks'), chevron: true, control: 'device-detail-tasks', open: () => this.showDeviceTasks(r.id) })
              Divider().strokeWidth('1px').color($r('app.color.line')).margin({ left: 16, right: 16 })
            }
            ForEach(r.actions, (action: string, idx: number) => {
              if (idx > 0) {
                Divider().strokeWidth('1px').color($r('app.color.line')).margin({ left: 16, right: 16 })
              }
              ManagementListRow({
                title: this.labels(action),
                control: 'device-detail-' + action,
                destructive: action === 'remove',
                open: () => this.act(r, action),
              })
            }, (action: string) => action)
          }.width('100%').backgroundColor($r('app.color.panel')).borderRadius(16)
            .border({ width: '1px', color: $r('app.color.line'), radius: 16 }).clip(true)
        }.width('100%')
      }.width('100%').padding({ left: 16, right: 16, top: 12, bottom: 28 })
    }.id('device-details').width('100%').height('100%').align(Alignment.Top).scrollBar(BarState.Off).edgeEffect(EdgeEffect.Spring)
  }

  @Builder menus() {
    if (this.layer === 'device' && this.selected && this.canOpenComputer(this.selected)) {
      Button($r('app.string.task_desktop'), { type: ButtonType.Capsule })
        .id('management-desktop')
        .height(34)
        .fontSize(14 * this.uiScale)
        .fontWeight(FontWeight.Medium)
        .fontColor($r('app.color.ink'))
        .backgroundColor($r('app.color.panel'))
        .border({ width: '1px', color: $r('app.color.line'), radius: 17 })
        .padding({ left: 14, right: 14 })
        .margin({ right: 16 })
        .onClick(() => { if (this.selected && this.canOpenComputer(this.selected)) this.openDesktop(this.selected.id); })
    } else if (this.kind === 'schedules' && this.host && this.layer === 'main') {
      IconAction({
        icon: $r('sys.symbol.plus'), label: $r('app.string.manage_add'), controlId: 'management-add', available: !this.busy,
        onTap: () => this.act({ id: '', title: '', detail: '', actions: [] }, 'add'),
      }).margin({ right: 12 })
    }
  }

  @Builder editor() {
    Scroll() {
      Column({ space: 8 }) {
        TextInput({ text: this.name, placeholder: $r('app.string.manage_name') }).id('management-name')
          .maxLength(this.layer === 'rename' ? 64 : undefined).fontSize(16 * this.uiScale).onChange((v: string) => { this.name = v; })
        if (this.layer === 'schedule') {
          TextArea({ text: this.prompt, placeholder: $r('app.string.manage_prompt') }).onChange((v: string) => { this.prompt = v; })
          Text($r('app.string.schedule_cadence_presets')).fontSize(13 * this.uiScale).fontColor($r('app.color.muted')).width('100%')
          Flex({ wrap: FlexWrap.Wrap }) {
            PillAction({ label: $r('app.string.schedule_preset_hourly'), prominent: this.cron === '0 * * * *', onTap: () => { this.cron = '0 * * * *'; } }).margin({ right: 8, bottom: 8 })
            PillAction({ label: $r('app.string.schedule_preset_daily'), prominent: this.cron === '0 9 * * *', onTap: () => { this.cron = '0 9 * * *'; } }).margin({ right: 8, bottom: 8 })
            PillAction({ label: $r('app.string.schedule_preset_weekdays'), prominent: this.cron === '0 9 * * 1-5', onTap: () => { this.cron = '0 9 * * 1-5'; } }).margin({ right: 8, bottom: 8 })
            PillAction({ label: $r('app.string.schedule_preset_weekly'), prominent: this.cron === '0 9 * * 1', onTap: () => { this.cron = '0 9 * * 1'; } }).margin({ right: 8, bottom: 8 })
          }.width('100%')
          TextInput({ text: this.cron, placeholder: $r('app.string.manage_cron') }).onChange((v: string) => { this.cron = v; })
          TextInput({ text: this.zone, placeholder: $r('app.string.manage_zone') }).onChange((v: string) => { this.zone = v; })
          TextInput({ text: this.scheduleDir, placeholder: $r('app.string.schedule_workspace_placeholder') }).onChange((v: string) => { this.scheduleDir = v; })
          TextInput({ text: this.scheduleModel, placeholder: $r('app.string.schedule_model_placeholder') }).onChange((v: string) => { this.scheduleModel = v; })
        }
        PillAction({
          label: $r('app.string.save'), prominent: true,
          available: !this.busy && !!this.name.trim() && (this.layer !== 'rename' || this.name.trim() !== this.selected?.device?.rawName),
          onTap: () => this.run((s: ManagementView) => this.save(s)),
        })
      }.padding(16).width('100%')
    }.width('100%').height('100%').align(Alignment.Top).scrollBar(BarState.Auto).edgeEffect(EdgeEffect.Spring)
  }

  @Builder devicePages() {
    Stack() {
      DeviceManagementList({
        rows: this.rows, updates: this.peerUpdates, liveStates: this.liveStates, locale: this.locale, busy: this.busy, failed: !!this.problem,
        offlineExpanded: $offlineExpanded, otherExpanded: $otherExpanded, scroller: this.listScroller,
        refresh: () => this.run(async (s: ManagementView) => {
          const next = await s.list();
          this.rows = next;
          this.probePeerUpdates(next);
        }),
        open: (r: ManageRow) => { this.selected = r; this.detailMachine = undefined; this.layer = 'device'; },
        openUpdate: (r: ManageRow) => { this.selected = r; this.subsheet = 'peer-update'; },
        act: (r: ManageRow, key: string) => this.act(r, key),
      }).visibility(this.layer === 'main' ? Visibility.Visible : Visibility.Hidden)
      if (this.selected && (this.layer === 'device' || (this.layer === 'rename' && this.renameOrigin === 'device'))) {
        Column() { this.deviceDetails(this.selected) }
          .width('100%').height('100%').visibility(this.layer === 'device' ? Visibility.Visible : Visibility.Hidden)
      }
      if (this.layer === 'rename') { this.editor() }
    }.width('100%').layoutWeight(1)
  }

  @Builder subsheetContent() {
    if (this.subsheet === 'peer-update' && this.selected) {
      PeerUpdateSheet({ view: this.session, hostId: this.selected.id, hostName: this.selected.title, close: () => { this.subsheet = ''; } })
    } else if (this.subsheet === 'session-import' && this.selected) {
      SessionImportSheet({
        view: this.session, hostId: this.selected.id, hostName: this.selected.title,
        onImported: (sessionId: string) => {
          const hid = this.selected?.id || '';
          this.subsheet = '';
          if (sessionId && hid) this.openTask(hid, sessionId);
        },
      })
    } else if (this.subsheet === 'provider-shares') {
      ProviderSharesSheet({ service: this.workspace?.settings })
    } else if (this.subsheet === 'plugin-detail' && this.selected) {
      PluginDetailSheet({
        view: this.session,
        rowId: this.selected.id,
        initialTitle: this.selected.title,
        openUrl: this.openUrl,
        onLifecycle: (action: string) => {
          const target = this.selected;
          this.subsheet = '';
          if (target) this.act(target, action);
        },
      })
    } else if (this.subsheet === 'run-detail' && this.selectedRun) {
      ScheduleRunDetailSheet({
        run: this.selectedRun,
        openSession: (sid: string) => {
          this.subsheet = '';
          if (sid && this.host) this.openTask(this.host, sid);
        },
      })
    }
  }

  build() {
    NavDestination() {
      Column() {
        Divider().strokeWidth(0.5).color('#ECECE6').width('100%')
        if (this.problem) {
          Column({ space: 8 }) {
            Text(this.problem).id('management-problem').fontSize(14 * this.uiScale).fontColor($r('app.color.ink')).copyOption(CopyOptions.LocalDevice)
            PillAction({ label: $r('app.string.refresh'), onTap: () => this.selectHost(this.host) })
          }.width('100%').alignItems(HorizontalAlign.Start).padding({ left: 16, right: 16, top: 12, bottom: 8 })
        } else if (this.busy && !this.rows.length && !this.usageData) {
          LoadingProgress().id('management-loading').width(24).height(24).color($r('app.color.muted')).margin(16)
        }
        if (this.chooseHost() && !this.host) {
          List() {
            ForEach(this.devices, (d: DeviceRow, i: number) => {
              ListItem() {
                ManagementListRow({
                  title: d.title, subtitle: d.offline ? this.copy('status.offline') : '', icon: $r('sys.symbol.desktop'), chevron: !d.offline,
                  active: !d.offline, control: 'management-host-' + d.id, open: () => this.selectHost(d.id),
                })
              }.margin({ left: 16, right: 16 }).borderRadius({
                topLeft: i === 0 ? 16 : 0, topRight: i === 0 ? 16 : 0,
                bottomLeft: i === this.devices.length - 1 ? 16 : 0, bottomRight: i === this.devices.length - 1 ? 16 : 0,
              }).clip(true)
            }, (d: DeviceRow, i: number) => JSON.stringify([d.id, d.title, d.offline, i, this.devices.length]))
            if (!this.devices.length) {
              ListItem() {
                Text($r('app.string.no_hosts')).fontSize(15 * this.uiScale).fontColor($r('app.color.muted')).width('100%').padding(16)
              }
            }
          }.id('management-hosts').layoutWeight(1).width('100%').cachedCount(6).edgeEffect(EdgeEffect.Spring).scrollBar(BarState.Off).contentStartOffset(16).contentEndOffset(24)
            .divider({ strokeWidth: '1px', color: $r('app.color.line'), startMargin: 32, endMargin: 32 })
        } else if (this.kind === 'devices') {
          this.devicePages()
        } else if (this.layer === 'schedule') {
          Column() { this.editor() }.width('100%').layoutWeight(1)
        } else if (this.layer === 'resource' && this.detail) {
          Scroll() {
            Column({ space: 8 }) {
              Text(this.detail.detail).fontColor($r('app.color.ink')).copyOption(CopyOptions.LocalDevice)
              ForEach(this.detail.actions, (a: ResourceAction) => {
                PillAction({ label: a.title, onTap: () => { this.action = a; this.values = {}; this.layer = 'fields'; } })
              })
            }.width('100%').padding(16).alignItems(HorizontalAlign.Start)
          }.width('100%').layoutWeight(1).align(Alignment.Top).scrollBar(BarState.Auto)
        } else if (this.layer === 'fields' && this.action) {
          Scroll() {
            Column({ space: 8 }) {
              ForEach(this.action.fields, (f: ManagedField) => { this.fields(f) }, (f: ManagedField) => f.id)
              PillAction({
                label: this.action.title, available: !this.busy, onTap: () => this.run(async (s: ManagementView) => {
                  const a = this.action!, id = this.selected?.id || '';
                  if (a.confirmation && !await this.confirm(a.title, a.confirmation)) return;
                  const effects = await s.act(id, a.id, this.values);
                  for (const e of effects) {
                    if (e.kind === 'toast' && e.value) this.getUIContext().getPromptAction().showToast({ message: e.value });
                    if (e.kind === 'session') { await this.openTask(this.host, e.id); return; }
                    if (e.kind === 'resource') {
                      const sets = await s.list();
                      this.collection = sets.find((r: ManageRow) => r.id === e.value);
                      if (this.collection) {
                        await this.loadCollection(s, false);
                        const r = this.rows.find((item: ManageRow) => item.id === e.id);
                        if (r) { this.selected = r; this.detail = await s.detail(r.id); this.layer = 'resource'; return; }
                      }
                      return;
                    }
                  }
                  if (id) { this.detail = await s.detail(id); this.layer = 'resource'; }
                  else { await this.loadCollection(s, false); }
                }),
              })
            }.padding(16).width('100%')
          }.width('100%').layoutWeight(1).align(Alignment.Top).scrollBar(BarState.Auto)
        } else if (this.kind === 'usage' && this.layer === 'main') {
          if (this.usageData) {
            UsageDashboardView({ data: this.usageData, locale: this.locale })
          } else if (!this.busy && !this.problem) {
            Text($r('app.string.manage_empty')).fontSize(15 * this.uiScale).fontColor($r('app.color.muted')).padding(16)
          }
        } else if (this.kind === 'schedules' && this.layer === 'main') {
          this.schedulesScreen()
        } else if (this.kind === 'plugins' && this.layer === 'main') {
          this.pluginsScreen()
        } else {
          if (this.layer === 'collection') {
            ForEach(this.collectionActions, (a: ResourceAction) => {
              PillAction({ label: a.title, onTap: () => { this.selected = undefined; this.action = a; this.values = {}; this.layer = 'fields'; } })
            }, (a: ResourceAction) => a.id)
          }
          List() {
            this.rowGroup('', '')
            if (this.layer === 'collection' && this.cursor) {
              ListItem() { PillAction({ label: $r('app.string.older'), onTap: () => this.run((s: ManagementView) => this.loadCollection(s, true)) }) }
            }
            if (!this.filtered().length && !this.busy && !this.problem) {
              ListItem() { Text($r('app.string.manage_empty')).fontSize(15 * this.uiScale).fontColor($r('app.color.muted')).padding(16) }
            }
          }.id('management-list').layoutWeight(1).width('100%').cachedCount(6).edgeEffect(EdgeEffect.Spring).scrollBar(BarState.Auto).contentStartOffset(12).contentEndOffset(24)
        }
      }.width('100%').height('100%').backgroundColor($r('app.color.canvas'))
        .bindSheet(!!this.subsheet, this.subsheetContent(), {
          height: SheetSize.LARGE, dragBar: true, showClose: true, backgroundColor: $r('app.color.panel'),
          radius: { topLeft: 24, topRight: 24, bottomLeft: 0, bottomRight: 0 },
          onWillDismiss: (event: DismissSheetAction) => { this.subsheet = ''; event.dismiss(); },
        })
    }.title(this.title(), titleTypography(this.uiScale, $r('app.color.canvas'))).menus(this.menus()).onBackPressed(() => this.back())
  }
}
