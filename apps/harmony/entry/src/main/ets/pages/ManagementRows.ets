import { DeviceLiveCardState, ManageRow, PeerUpdateStatus, managementText, offlinePreviewCount } from '../services/homeManagement';
import { hapticTick } from './Motion';

@Component
export struct ManagementListRow {
  @StorageProp('uiTypeScale') private uiScale: number = 1;
  @Prop title: ResourceStr = '';
  @Prop titleLines: number = 2;
  @Prop destructive: boolean = false;
  @Prop subtitle: string = '';
  @Prop icon?: Resource = undefined;
  @Prop chevron: boolean = false;
  @Prop active: boolean = true;
  @Prop ready: boolean | undefined = undefined;
  @Prop control: string = '';
  @Prop menu: MenuElement[] = [];
  open?: () => void;

  @Builder body() {
    Row({ space: 12 }) {
      if (this.icon) {
        SymbolGlyph(this.icon).fontSize(20).fontColor([this.destructive ? $r('app.color.danger') : $r('app.color.muted')]).accessibilityLevel('no')
      }
      Column({ space: 4 }) {
        Text(this.title).fontSize(16 * this.uiScale).lineHeight(22 * this.uiScale).fontWeight(FontWeight.Medium)
          .fontColor(this.destructive ? $r('app.color.danger') : $r('app.color.ink')).maxLines(this.titleLines).textOverflow({ overflow: TextOverflow.Ellipsis })
        if (this.subtitle) {
          Row({ space: 8 }) {
            if (this.ready !== undefined) {
              Circle().width(8).height(8).fill(this.ready ? $r('app.color.status_awaiting') : $r('app.color.border_strong')).accessibilityLevel('no')
            }
            Text(this.subtitle).fontSize(13 * this.uiScale).lineHeight(18 * this.uiScale).fontColor($r('app.color.faint'))
              .maxLines(this.titleLines).textOverflow({ overflow: TextOverflow.Ellipsis }).layoutWeight(1)
          }.width('100%')
        }
      }.layoutWeight(1).alignItems(HorizontalAlign.Start)
      if (this.chevron) {
        SymbolGlyph($r('sys.symbol.chevron_right')).fontSize(14).fontColor([$r('app.color.faint')]).accessibilityLevel('no')
      }
    }.width('100%').padding({ left: 16, right: 16, top: 12, bottom: 12 })
  }

  build() {
    Row() {
      if (this.open) {
        Button({ type: ButtonType.Normal }) { this.body() }
          .id(this.control).layoutWeight(1).constraintSize({ minHeight: this.subtitle ? Math.max(60, 40 * this.uiScale + 28) : Math.max(52, 22 * this.uiScale + 24) }).padding(0)
          .backgroundColor(Color.Transparent).borderRadius(0).enabled(this.active).onClick(() => this.open?.())
      } else {
        Row() { this.body() }.id(this.control).layoutWeight(1).constraintSize({ minHeight: this.subtitle ? Math.max(60, 40 * this.uiScale + 28) : Math.max(52, 22 * this.uiScale + 24) })
      }
      if (this.menu.length) {
        Button({ type: ButtonType.Circle }) {
          SymbolGlyph($r('sys.symbol.more')).fontSize(20).fontColor([$r('app.color.muted')])
        }.id(this.control + '-actions').width(44).height(44).margin({ right: 4 }).padding(0).backgroundColor(Color.Transparent)
          .accessibilityText($r('app.string.more_actions')).enabled(this.active).bindMenu(this.menu)
      }
    }.width('100%').backgroundColor($r('app.color.panel'))
  }
}

interface DeviceEntry {
  row: ManageRow;
  first: boolean;
  last: boolean;
}

const SIGNAL_HEIGHTS: number[] = [4, 7, 10, 13];

@Component
export struct DeviceManagementList {
  @StorageProp('uiTypeScale') private uiScale: number = 1;
  @Prop rows: ManageRow[] = [];
  @Prop updates: Record<string, PeerUpdateStatus> = {};
  @Prop liveStates: Record<string, DeviceLiveCardState> = {};
  @Prop locale: string = 'zh-CN';
  @Prop busy: boolean = false;
  @Prop failed: boolean = false;
  @Link offlineExpanded: boolean;
  @Link otherExpanded: boolean;
  @State private refreshing: boolean = false;
  scroller: ListScroller = new ListScroller();
  refresh: () => Promise<void> = async () => {};
  open: (row: ManageRow) => void = () => {};
  openUpdate: (row: ManageRow) => void = () => {};
  act: (row: ManageRow, key: string) => void = () => {};

  private group(section: string): ManageRow[] { return this.rows.filter((row: ManageRow) => row.device?.section === section); }
  private copy(key: string): string { return managementText(this.locale, key); }

  private isLaptop(row: ManageRow): boolean {
    const model = (row.device?.modelLabel || '').toLowerCase();
    return /laptop|book|wujie|surface|xps|thinkpad|ideapad|yoga|air|zenbook|vivobook/.test(model);
  }

  private hasToggle(section: string): boolean {
    return section === 'offline' && this.group(section).length > offlinePreviewCount;
  }

  private visibleDevices(section: string): DeviceEntry[] {
    const rows = this.group(section);
    const visible = section === 'offline' && !this.offlineExpanded ? rows.slice(0, offlinePreviewCount) : rows;
    const lastIsDevice = !this.hasToggle(section);
    return visible.map((row: ManageRow, i: number): DeviceEntry => ({ row, first: i === 0, last: lastIsDevice && i === visible.length - 1 }));
  }

  @Builder heading(value: string, count: number) {
    Row() {
      Text(value)
        .fontSize(13.5 * this.uiScale)
        .lineHeight(18 * this.uiScale)
        .fontWeight(FontWeight.Medium)
        .fontColor('#6E6E6A')
        .layoutWeight(1)
      Text(String(count))
        .fontSize(13.5 * this.uiScale)
        .lineHeight(18 * this.uiScale)
        .fontColor('#8A8A84')
    }.width('100%').constraintSize({ minHeight: Math.max(24, 18 * this.uiScale) }).padding({ left: 4, right: 4 }).margin({ bottom: 8 })
  }

  @Builder swipe(row: ManageRow, rename: boolean) {
    Button({ type: ButtonType.Normal }) {
      SymbolGlyph(rename ? $r('sys.symbol.square_and_pencil') : $r('sys.symbol.trash')).fontSize(22)
        .fontColor([rename ? $r('app.color.ink') : $r('app.color.danger')])
    }.id((rename ? 'management-rename-' : 'management-remove-') + row.id).width(72).height('100%').backgroundColor($r('app.color.chip'))
      .borderRadius(0).enabled(!this.busy).accessibilityText(rename ? $r('app.string.manage_rename') : $r('app.string.manage_remove'))
      .onClick(() => { this.scroller.closeAllSwipeActions(); this.act(row, rename ? 'rename' : 'remove'); })
  }

  @Builder signalMeter(bars: number, rttMs: number, quality: string) {
    Column({ space: 3 }) {
      Row({ space: 2 }) {
        ForEach(SIGNAL_HEIGHTS, (h: number, idx: number) => {
          Row()
            .width(3.5)
            .height(h)
            .borderRadius(2)
            .backgroundColor(idx < bars ? (bars >= 3 ? '#26B8A6' : '#E59A3A') : '#D4D4CE')
        }, (h: number) => String(h))
      }.height(13).alignItems(VerticalAlign.Bottom)
      Text(rttMs >= 0 ? rttMs + ' ms' : '—')
        .fontSize(14 * this.uiScale)
        .fontWeight(600)
        .fontColor('#0F0F0F')
      if (bars > 0 && quality) {
        Text(quality)
          .fontSize(11.5 * this.uiScale)
          .fontColor('#6E6E6A')
      }
    }.alignItems(HorizontalAlign.End).constraintSize({ minWidth: 56 })
  }

  private effectiveSubtitle(row: ManageRow): string {
    const live = this.liveStates[row.id];
    const status = (row.device?.online && live?.headline) ? live.headline : row.device?.subtitle;
    return [row.device?.platformLabel, status].filter((v: string | undefined) => !!v).join(' · ');
  }

  private effectivePath(row: ManageRow): string {
    if (!row.device?.online) return 'offline';
    return this.liveStates[row.id]?.path || row.device?.path || 'relay';
  }

  private effectivePathLabel(row: ManageRow): string {
    if (!row.device?.online) return row.device?.pathLabel || '离线';
    return this.liveStates[row.id]?.pathLabel || row.device?.pathLabel || 'E2EE 中继';
  }

  private effectiveTransportLabel(row: ManageRow): string {
    if (!row.device?.online) return '';
    return this.liveStates[row.id]?.transportLabel || row.device?.transportLabel || '';
  }

  private effectiveRtt(row: ManageRow): number {
    if (!row.device?.online) return -1;
    const live = this.liveStates[row.id];
    if (live && live.rttMs >= 0) return live.rttMs;
    return row.device?.rttMs ?? -1;
  }

  private effectiveBars(row: ManageRow): number {
    if (!row.device?.online) return 0;
    const live = this.liveStates[row.id];
    if (live && live.bars > 0) return live.bars;
    return row.device?.bars || 0;
  }

  private effectiveQuality(row: ManageRow): string {
    if (!row.device?.online) return '';
    const live = this.liveStates[row.id];
    if (live && live.qualityLabel) return live.qualityLabel;
    return row.device?.qualityLabel || '';
  }

  @Builder deviceCard(row: ManageRow) {
    Column({ space: 8 }) {
      Button({ type: ButtonType.Normal }) {
        Row({ space: 12 }) {
          Stack({ alignContent: Alignment.BottomEnd }) {
            Stack({ alignContent: Alignment.Center }) {
              Image(this.isLaptop(row) ? $r('app.media.menu_laptop') : $r('app.media.task_monitor'))
                .width(20)
                .height(20)
                .fillColor(row.device?.online ? '#111111' : '#7A7A76')
            }.width(40).height(40).borderRadius(10).backgroundColor('#EFEFEA')
            if (row.device?.online) {
              Circle().width(10).height(10)
                .fill(row.device?.ready ? '#26B8A6' : '#9E9E98')
                .stroke('#FFFFFC').strokeWidth(2)
                .margin({ right: -2, bottom: -2 })
            }
          }.width(40).height(40)

          Column({ space: 4 }) {
            Text(row.title)
              .fontSize(17 * this.uiScale)
              .fontWeight(600)
              .fontColor('#0F0F0F')
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
            Text(this.effectiveSubtitle(row))
              .fontSize(13 * this.uiScale)
              .fontColor('#6E6E6A')
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
            if (row.device?.online && (this.liveStates[row.id]?.onBattery || this.liveStates[row.id]?.alert)) {
              Row({ space: 8 }) {
                if (this.liveStates[row.id]?.onBattery) {
                  Text('使用电池').fontSize(11.5 * this.uiScale).fontColor('#6E6E6A')
                }
                if (this.liveStates[row.id]?.alert) {
                  Text(this.liveStates[row.id].alert).fontSize(11.5 * this.uiScale).fontWeight(500).fontColor('#D97706')
                }
              }
            }
            Row({ space: 8 }) {
              Row({ space: 5 }) {
                if (this.effectivePath(row) === 'offline') {
                  Image($r('app.media.menu_unplug')).width(12).height(12).fillColor('#6E6E6A')
                } else if (this.effectivePath(row) === 'direct') {
                  SymbolGlyph($r('sys.symbol.arrow_up_right')).fontSize(12).fontColor(['#26B8A6'])
                } else {
                  Image($r('app.media.menu_relay')).width(12).height(12).fillColor('#5C5C58')
                }
                Text(this.effectivePathLabel(row))
                  .fontSize(11.5 * this.uiScale)
                  .fontWeight(500)
                  .fontColor('#111111')
              }
              .padding({ left: 8, right: 9, top: 3, bottom: 3 })
              .backgroundColor('#EFEFEA')
              .borderRadius(999)

              if (this.effectiveTransportLabel(row)) {
                Text(this.effectiveTransportLabel(row))
                  .fontSize(11.5 * this.uiScale)
                  .fontColor('#6E6E6A')
                  .maxLines(1)
              }
            }.margin({ top: 3 })
          }.alignItems(HorizontalAlign.Start).layoutWeight(1)

          this.signalMeter(this.effectiveBars(row), this.effectiveRtt(row), this.effectiveQuality(row))
        }.width('100%').alignItems(VerticalAlign.Center).padding({
          left: 16, right: 16, top: 15,
          bottom: (this.updates[row.id]?.targetVersion && (this.updates[row.id].state === 'available' || this.updates[row.id].state === 'ready')) ? 6 : 15,
        })
      }.id('management-row-' + row.id).width('100%').padding(0).backgroundColor(Color.Transparent)
        .enabled(!this.busy).onClick(() => this.open(row))

      if (this.updates[row.id] && (this.updates[row.id].state === 'available' || this.updates[row.id].state === 'ready') && this.updates[row.id].targetVersion) {
        Row() {
          Blank()
          Button({ type: ButtonType.Capsule }) {
            Row({ space: 5 }) {
              Stack({ alignContent: Alignment.Center }) {
                SymbolGlyph($r('sys.symbol.arrow_up')).fontSize(10).fontColor(['#26B8A6'])
              }.width(16).height(16).borderRadius(8).border({ width: 1.2, color: '#26B8A6' })
              Text(this.updates[row.id].targetVersion)
                .fontSize(12.5 * this.uiScale)
                .fontWeight(500)
                .fontColor('#0F0F0F')
            }.padding({ left: 8, right: 11, top: 4, bottom: 4 })
          }.id('management-update-pill-' + row.id).height(28).padding(0).backgroundColor('#EFEFEA')
            .border({ width: 0.5, color: '#E2E2DC', radius: 14 })
            .onClick(() => this.openUpdate(row))
        }.width('100%').padding({ left: 16, right: 16, bottom: 13 })
      }
    }.width('100%').backgroundColor('#FFFFFC')
  }

  @Builder deviceItem(row: ManageRow, first: boolean, last: boolean) {
    ListItem() {
      this.deviceCard(row)
    }.borderRadius({ topLeft: first ? 16 : 0, topRight: first ? 16 : 0, bottomLeft: last ? 16 : 0, bottomRight: last ? 16 : 0 }).clip(true)
      .swipeAction({ start: () => { this.swipe(row, true); }, end: row.actions.includes('remove') ? () => { this.swipe(row, false); } : undefined })
  }

  @Builder groupRows(section: string) {
    ListItem() {
      this.heading(this.copy(section === 'online' ? 'availableSection' : 'offlineSection'), this.group(section).length)
    }.margin({ left: 16, right: 16, top: section === 'online' || (section === 'offline' && !this.group('online').length) ? 4 : 22 })
    ListItemGroup() {
      ForEach(this.visibleDevices(section), (item: DeviceEntry) => {
        this.deviceItem(item.row, item.first, item.last)
      }, (item: DeviceEntry) => JSON.stringify([
        item.row.id,
        item.row.title,
        item.row.device?.subtitle,
        this.liveStates[item.row.id]?.headline,
        this.liveStates[item.row.id]?.rttMs,
        this.liveStates[item.row.id]?.path,
        this.liveStates[item.row.id]?.onBattery,
        this.liveStates[item.row.id]?.alert,
        this.updates[item.row.id]?.targetVersion,
        item.first,
        item.last,
      ]))
      if (this.hasToggle(section)) {
        ListItem() {
          ManagementListRow({
            title: this.offlineExpanded ? this.copy('showFewerOffline') : managementText(this.locale, 'showAllOffline', { count: this.group(section).length }),
            control: 'management-toggle-' + section,
            open: () => { this.offlineExpanded = !this.offlineExpanded; },
          })
        }.borderRadius({ bottomLeft: 16, bottomRight: 16 }).clip(true)
      }
    }.margin({ left: 16, right: 16 }).backgroundColor('#FFFFFC').borderRadius(16).clip(true)
      .border({ width: 0.5, color: '#E8E8E2', radius: 16 })
      .divider({ strokeWidth: 0.5, color: '#ECECE6', startMargin: 16, endMargin: 16 })
  }

  build() {
    Refresh({ refreshing: $$this.refreshing }) {
      List({ scroller: this.scroller }) {
        if (this.group('online').length) { this.groupRows('online') }
        if (this.group('offline').length) { this.groupRows('offline') }
        if (!this.group('online').length && !this.group('offline').length && !this.failed && !this.busy) {
          ListItem() {
            Column({ space: 6 }) {
              Text(this.copy('emptyTitle')).fontSize(17 * this.uiScale).fontWeight(FontWeight.Medium).fontColor($r('app.color.ink'))
              Text(this.copy('emptyCopy')).fontSize(14 * this.uiScale).fontColor($r('app.color.muted'))
            }.width('100%').padding(16).alignItems(HorizontalAlign.Start)
          }
        }
      }.id('device-management-list').width('100%').height('100%').cachedCount(6).edgeEffect(EdgeEffect.Spring).contentStartOffset(10).contentEndOffset(32).scrollBar(BarState.Off)
        .onScrollStart(() => this.scroller.closeAllSwipeActions())
    }.width('100%').height('100%')
      .onStateChange((state: RefreshStatus) => { if (state === RefreshStatus.OverDrag) hapticTick(); })
      .onRefreshing(async () => { try { await this.refresh(); } finally { this.refreshing = false; } })
  }
}
