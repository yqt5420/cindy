import { ChoiceRow, IconAction, OptionRow, PillAction } from './Controls';
import {
  MachineStatusInfo,
  ManagementView,
  PeerUpdateStatus,
  ScheduleRunInfo,
  SessionImportItem,
} from '../services/homeManagement';

@Component
export struct DeviceMachineStatusCard {
  @StorageProp('uiTypeScale') private uiScale: number = 1;
  view?: ManagementView;
  @Prop hostId: string = '';
  @Prop cpuModel: string = '';
  @Prop locale: string = 'zh-CN';
  onLoaded?: (info: MachineStatusInfo) => void;
  @State private info?: MachineStatusInfo = undefined;
  @State private loading: boolean = false;

  aboutToAppear(): void {
    this.load();
  }

  private isZh(): boolean { return !this.locale || this.locale.toLowerCase().startsWith('zh'); }

  private formatGb(value: number): string {
    if (!Number.isFinite(value) || value < 0) return '—';
    return (Math.abs(value - Math.round(value)) < 0.05 ? String(Math.round(value)) : value.toFixed(1)) + ' GB';
  }

  private async load(): Promise<void> {
    if (!this.view || !this.hostId) return;
    this.loading = true;
    try {
      const res = await this.view.deviceMachineStatus(this.hostId);
      this.info = res || undefined;
      if (this.info && this.onLoaded) this.onLoaded(this.info);
    } catch {
      this.info = undefined;
    } finally {
      this.loading = false;
    }
  }

  @Builder
  meterBar(percent: number, height: number, highLoad: boolean) {
    Row() {
      Row()
        .width(Math.max(0, Math.min(100, percent)) + '%')
        .height('100%')
        .borderRadius(height / 2)
        .backgroundColor(highLoad ? $r('app.color.running') : $r('app.color.ink'))
    }
      .width('100%')
      .height(height)
      .borderRadius(height / 2)
      .backgroundColor($r('app.color.chip'))
      .clip(true)
  }

  build() {
    Column({ space: 10 }) {
      Row({ space: 8 }) {
        Text(this.isZh() ? '实时状态' : 'Live Status')
          .fontSize(13 * this.uiScale).fontWeight(FontWeight.Medium).fontColor($r('app.color.muted')).layoutWeight(1)
        Button({ type: ButtonType.Capsule }) {
          Row({ space: 4 }) {
            if (this.loading) {
              LoadingProgress().width(12).height(12).color($r('app.color.muted'))
            } else {
              SymbolGlyph($r('sys.symbol.arrow_clockwise')).fontSize(12).fontColor([$r('app.color.muted')])
            }
            Text(this.isZh() ? '刷新' : 'Refresh').fontSize(12 * this.uiScale).fontColor($r('app.color.muted'))
          }.padding({ left: 10, right: 10, top: 4, bottom: 4 })
        }.id('device-status-refresh').height(28).padding(0).backgroundColor($r('app.color.chip'))
          .enabled(!this.loading).onClick(() => this.load())
      }.width('100%').padding({ left: 4, right: 4 })

      if (this.loading && !this.info) {
        Row({ space: 8 }) {
          LoadingProgress().width(18).height(18).color($r('app.color.muted'))
          Text(this.isZh() ? '正在读取实时状态...' : 'Reading live status...').fontSize(13 * this.uiScale).fontColor($r('app.color.muted'))
        }.width('100%').padding(16).backgroundColor($r('app.color.panel')).borderRadius(16)
          .border({ width: '1px', color: $r('app.color.line'), radius: 16 })
      } else if (this.info) {
        // Full-Width CPU Card
        Column({ space: 10 }) {
          Row({ space: 12 }) {
            Column({ space: 4 }) {
              Row({ space: 6 }) {
                SymbolGlyph($r('sys.symbol.square_grid_2x2')).fontSize(14).fontColor([$r('app.color.muted')])
                Text('CPU').fontSize(13 * this.uiScale).fontWeight(FontWeight.Medium).fontColor($r('app.color.muted'))
              }
              if (this.cpuModel) {
                Text(this.cpuModel).fontSize(13 * this.uiScale).fontColor($r('app.color.faint'))
                  .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
              }
            }.alignItems(HorizontalAlign.Start).layoutWeight(1)
            Text(this.info.cpuPercent >= 0 ? this.info.cpuPercent + '%' : '—')
              .fontSize(26 * this.uiScale).fontWeight(600).fontColor($r('app.color.ink'))
          }.width('100%').alignItems(VerticalAlign.Top)

          if (this.info.cpuPercent >= 0) {
            this.meterBar(this.info.cpuPercent, 6, this.info.cpuPercent >= 85)
          }

          Row({ space: 8 }) {
            Text(this.info.cpuCores > 0
              ? (this.isZh() ? this.info.cpuCores + ' 核' : this.info.cpuCores + ' cores')
              : (this.info.loadAvg1m >= 0 ? (this.isZh() ? '负载 ' + this.info.loadAvg1m : 'Load ' + this.info.loadAvg1m) : ''))
              .fontSize(12 * this.uiScale).fontColor($r('app.color.muted')).layoutWeight(1).maxLines(1)
            if (this.info.runningTasks >= 0) {
              Row({ space: 6 }) {
                Circle().width(7).height(7)
                  .fill(this.info.runningTasks > 0 ? $r('app.color.running') : $r('app.color.status_awaiting'))
                Text(this.info.runningTasks > 0
                  ? (this.isZh() ? this.info.runningTasks + ' 个运行中' : this.info.runningTasks + ' running')
                  : (this.isZh() ? '空闲就绪' : 'Idle & ready'))
                  .fontSize(12 * this.uiScale).fontColor($r('app.color.muted'))
              }.padding({ left: 10, right: 10, top: 4, bottom: 4 }).backgroundColor($r('app.color.chip')).borderRadius(999)
            }
          }.width('100%').alignItems(VerticalAlign.Center)
        }.width('100%').padding(16).backgroundColor($r('app.color.panel')).borderRadius(16)
          .border({ width: '1px', color: $r('app.color.line'), radius: 16 })

        // 2-Column Memory & Disk Bento Cards
        Row({ space: 10 }) {
          Column({ space: 8 }) {
            Row({ space: 6 }) {
              SymbolGlyph($r('sys.symbol.histogram')).fontSize(13).fontColor([$r('app.color.muted')])
              Text($r('app.string.device_memory')).fontSize(13 * this.uiScale).fontWeight(FontWeight.Medium).fontColor($r('app.color.muted'))
            }
            Row({ space: 4 }) {
              Text(this.info.memAvailGb >= 0 ? this.formatGb(this.info.memAvailGb) : this.formatGb(this.info.memTotalGb))
                .fontSize(19 * this.uiScale).fontWeight(600).fontColor($r('app.color.ink')).maxLines(1)
              if (this.info.memAvailGb >= 0) {
                Text(this.isZh() ? '可用' : 'avail').fontSize(12 * this.uiScale).fontColor($r('app.color.muted')).margin({ bottom: 2 })
              }
            }.alignItems(VerticalAlign.Bottom)
            if (this.info.memUsedPercent >= 0) {
              this.meterBar(this.info.memUsedPercent, 5, this.info.memUsedPercent >= 85)
            }
            Text(this.info.memTotalGb > 0 && this.info.memUsedPercent >= 0
              ? (this.isZh() ? '共 ' + this.formatGb(this.info.memTotalGb) + ' · 已用 ' + this.info.memUsedPercent + '%' : this.formatGb(this.info.memTotalGb) + ' · ' + this.info.memUsedPercent + '% used')
              : this.formatGb(this.info.memTotalGb))
              .fontSize(12 * this.uiScale).fontColor($r('app.color.muted')).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
          }.layoutWeight(1).padding(14).alignItems(HorizontalAlign.Start).backgroundColor($r('app.color.panel')).borderRadius(16)
            .border({ width: '1px', color: $r('app.color.line'), radius: 16 })

          Column({ space: 8 }) {
            Row({ space: 6 }) {
              SymbolGlyph($r('sys.symbol.externaldrive')).fontSize(13).fontColor([$r('app.color.muted')])
              Text(this.isZh() ? '磁盘' : 'Disk').fontSize(13 * this.uiScale).fontWeight(FontWeight.Medium).fontColor($r('app.color.muted'))
            }
            Row({ space: 4 }) {
              Text(this.info.diskFreeGb >= 0 ? this.formatGb(this.info.diskFreeGb) : '—')
                .fontSize(19 * this.uiScale).fontWeight(600).fontColor($r('app.color.ink')).maxLines(1)
              if (this.info.diskFreeGb >= 0) {
                Text(this.isZh() ? '剩余' : 'free').fontSize(12 * this.uiScale).fontColor($r('app.color.muted')).margin({ bottom: 2 })
              }
            }.alignItems(VerticalAlign.Bottom)
            if (this.info.diskUsedPercent >= 0) {
              this.meterBar(this.info.diskUsedPercent, 5, this.info.diskUsedPercent >= 90)
            }
            Text(this.info.diskTotalGb > 0 && this.info.diskUsedPercent >= 0
              ? (this.isZh() ? '共 ' + this.formatGb(this.info.diskTotalGb) + ' · 已用 ' + this.info.diskUsedPercent + '%' : this.formatGb(this.info.diskTotalGb) + ' · ' + this.info.diskUsedPercent + '% used')
              : (this.info.diskFreeGb >= 0 ? this.formatGb(this.info.diskFreeGb) : '—'))
              .fontSize(12 * this.uiScale).fontColor($r('app.color.muted')).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
          }.layoutWeight(1).padding(14).alignItems(HorizontalAlign.Start).backgroundColor($r('app.color.panel')).borderRadius(16)
            .border({ width: '1px', color: $r('app.color.line'), radius: 16 })
        }.width('100%')
      }
    }.width('100%')
  }
}

@Component
export struct PeerUpdateSheet {
  @StorageProp('uiTypeScale') private uiScale: number = 1;
  view?: ManagementView;
  @Prop hostId: string = '';
  @Prop hostName: string = '';
  close: () => void = () => {};
  @State private loading: boolean = true;
  @State private busy: boolean = false;
  @State private status?: PeerUpdateStatus = undefined;
  @State private failure: string = '';

  aboutToAppear(): void {
    this.refresh(false);
  }

  private async refresh(force: boolean): Promise<void> {
    if (!this.view || !this.hostId) return;
    this.loading = true;
    this.failure = '';
    try {
      this.status = await this.view.peerUpdateStatus(this.hostId, force);
    } catch (e) {
      this.failure = (e as Error).message || '';
    } finally {
      this.loading = false;
    }
  }

  private confirmInstall(): void {
    const target = this.status?.targetVersion || '';
    if (!target) return;
    const warning = this.status?.busy ? $r('app.string.peer_update_busy_warning') : $r('app.string.peer_update_confirm_body', target);
    this.getUIContext().showAlertDialog({
      title: $r('app.string.peer_update_title'),
      message: warning,
      primaryButton: { value: $r('app.string.cancel'), action: () => {} },
      secondaryButton: {
        value: $r('app.string.peer_update_install'),
        action: () => { this.install(target); }
      }
    });
  }

  private async install(expectedVersion: string): Promise<void> {
    if (!this.view || !this.hostId || this.busy) return;
    this.busy = true;
    this.failure = '';
    try {
      await this.view.peerUpdateInstall(this.hostId, expectedVersion);
      this.getUIContext().getPromptAction().showToast({ message: $r('app.string.peer_update_started') });
      await this.refresh(false);
    } catch (e) {
      this.failure = (e as Error).message || '';
    } finally {
      this.busy = false;
    }
  }

  private async toggleAutoUpdate(enabled: boolean): Promise<void> {
    if (!this.view || !this.hostId || this.busy) return;
    this.busy = true;
    this.failure = '';
    try {
      await this.view.peerUpdatePolicy(this.hostId, enabled);
      await this.refresh(false);
    } catch (e) {
      this.failure = (e as Error).message || '';
    } finally {
      this.busy = false;
    }
  }

  build() {
    Scroll() {
      Column({ space: 12 }) {
        Row({ space: 8 }) {
          Text($r('app.string.peer_update_title')).fontSize(18 * this.uiScale).fontWeight(FontWeight.Medium).fontColor($r('app.color.ink')).layoutWeight(1)
          IconAction({ icon: $r('sys.symbol.arrow_clockwise'), label: $r('app.string.refresh'), controlId: 'peer-update-refresh',
            available: !this.loading && !this.busy, onTap: () => this.refresh(true) })
        }.width('100%').padding({ right: 56 })
        if (this.hostName) {
          Text(this.hostName).fontSize(14 * this.uiScale).fontColor($r('app.color.muted')).width('100%')
        }
        if (this.failure) {
          Text(this.failure).fontSize(13 * this.uiScale).fontColor($r('app.color.danger')).width('100%')
        }
        if (this.loading && !this.status) {
          LoadingProgress().width(24).height(24)
        } else if (this.status) {
          if (this.status.state === 'unsupported') {
            Text($r('app.string.peer_update_unsupported')).fontSize(14 * this.uiScale).fontColor($r('app.color.muted')).width('100%')
          } else {
            Row() {
              Text($r('app.string.settings_current_version')).fontSize(15 * this.uiScale).fontColor($r('app.color.muted')).layoutWeight(1)
              Text(this.status.currentVersion || '—').fontSize(15 * this.uiScale).fontColor($r('app.color.ink'))
            }.width('100%')
            if (this.status.targetVersion) {
              Row() {
                Text($r('app.string.peer_update_target_version')).fontSize(15 * this.uiScale).fontColor($r('app.color.muted')).layoutWeight(1)
                Text(this.status.targetVersion).fontSize(15 * this.uiScale).fontWeight(FontWeight.Medium).fontColor($r('app.color.action'))
              }.width('100%')
            }
            if (this.status.state === 'up-to-date') {
              Text($r('app.string.peer_update_up_to_date')).fontSize(14 * this.uiScale).fontColor($r('app.color.muted')).width('100%')
            } else if (this.status.state === 'available' || this.status.state === 'ready') {
              PillAction({ label: $r('app.string.peer_update_install'), prominent: true, available: !this.busy,
                onTap: () => this.confirmInstall() }).id('peer-update-install')
            } else if (this.status.state === 'downloading' || this.status.state === 'relaunching') {
              Text($r('app.string.peer_update_in_progress')).fontSize(14 * this.uiScale).fontColor($r('app.color.action')).width('100%')
            }
            if (this.status.canManageAutoUpdate) {
              Divider().strokeWidth('1px').color($r('app.color.line'))
              Row({ space: 12 }) {
                Text($r('app.string.peer_update_auto_idle')).fontSize(15 * this.uiScale).fontColor($r('app.color.ink')).layoutWeight(1)
                Toggle({ type: ToggleType.Switch, isOn: this.status.autoRelaunchOnIdle }).id('peer-update-auto')
                  .enabled(!this.busy).selectedColor($r('app.color.action'))
                  .onChange((v: boolean) => { if (v !== this.status?.autoRelaunchOnIdle) this.toggleAutoUpdate(v); })
              }.width('100%').constraintSize({ minHeight: 48 })
            }
          }
        }
      }.width('100%').padding(16)
    }.width('100%').height('100%').align(Alignment.Top)
  }
}

@Component
export struct SessionImportSheet {
  @StorageProp('uiTypeScale') private uiScale: number = 1;
  view?: ManagementView;
  @Prop hostId: string = '';
  @Prop hostName: string = '';
  onImported: (sessionId: string) => void = () => {};
  @State private loading: boolean = true;
  @State private busy: boolean = false;
  @State private unsupported: boolean = false;
  @State private items: SessionImportItem[] = [];
  @State private selectedKeys: string[] = [];
  @State private failure: string = '';

  aboutToAppear(): void {
    this.load();
  }

  private async load(): Promise<void> {
    if (!this.view || !this.hostId) return;
    this.loading = true;
    this.failure = '';
    try {
      const res = await this.view.listSessionImports(this.hostId);
      this.items = res.items;
      this.unsupported = res.unsupported;
    } catch (e) {
      this.failure = (e as Error).message || '';
    } finally {
      this.loading = false;
    }
  }

  private toggleKey(id: string): void {
    if (this.selectedKeys.includes(id)) {
      this.selectedKeys = this.selectedKeys.filter((k: string) => k !== id);
    } else {
      this.selectedKeys = this.selectedKeys.concat(id);
    }
  }

  private async runImport(): Promise<void> {
    if (!this.view || !this.hostId || this.busy || !this.selectedKeys.length) return;
    this.busy = true;
    this.failure = '';
    try {
      const res = await this.view.importSessions(this.hostId, this.selectedKeys);
      this.getUIContext().getPromptAction().showToast({ message: $r('app.string.session_import_done', res.importedCount) });
      this.onImported(res.sessionId);
    } catch (e) {
      this.failure = (e as Error).message || '';
    } finally {
      this.busy = false;
    }
  }

  build() {
    Column({ space: 10 }) {
      Row({ space: 8 }) {
        Text($r('app.string.session_import_title')).fontSize(18 * this.uiScale).fontWeight(FontWeight.Medium).fontColor($r('app.color.ink')).layoutWeight(1)
        IconAction({ icon: $r('sys.symbol.arrow_clockwise'), label: $r('app.string.refresh'), controlId: 'import-refresh',
          available: !this.loading && !this.busy, onTap: () => this.load() })
      }.width('100%').padding({ right: 56 })
      if (this.hostName) {
        Text(this.hostName).fontSize(13 * this.uiScale).fontColor($r('app.color.muted')).width('100%')
      }
      if (this.failure) {
        Text(this.failure).fontSize(13 * this.uiScale).fontColor($r('app.color.danger')).width('100%')
      }
      if (this.loading && !this.items.length) {
        LoadingProgress().width(24).height(24).margin(12)
      } else if (this.unsupported) {
        Text($r('app.string.session_import_unsupported')).fontSize(14 * this.uiScale).fontColor($r('app.color.muted')).width('100%')
      } else if (!this.items.length) {
        Text($r('app.string.session_import_empty')).fontSize(14 * this.uiScale).fontColor($r('app.color.muted')).width('100%')
      } else {
        List() {
          ForEach(this.items, (item: SessionImportItem) => {
            ListItem() {
              ChoiceRow({
                label: item.title,
                detail: item.subtitle,
                group: 'session-import',
                control: 'import-item-' + item.id,
                multi: true,
                selected: this.selectedKeys.includes(item.id),
                available: !this.busy,
                action: () => this.toggleKey(item.id),
              })
            }
          }, (item: SessionImportItem) => item.id)
        }.layoutWeight(1).width('100%')
        PillAction({
          label: $r('app.string.session_import_action', this.selectedKeys.length),
          prominent: true,
          available: !this.busy && this.selectedKeys.length > 0,
          onTap: () => this.runImport(),
        }).id('session-import-confirm')
      }
    }.width('100%').height('100%').padding(16)
  }
}

@Component
export struct ScheduleRunDetailSheet {
  @StorageProp('uiTypeScale') private uiScale: number = 1;
  @Prop run: ScheduleRunInfo = { id: '', status: '', startedAt: '', finishedAt: '', sessionId: '', summary: '', error: '' };
  openSession: (sessionId: string) => void = () => {};

  build() {
    Scroll() {
      Column({ space: 12 }) {
        Text($r('app.string.schedule_run_detail')).fontSize(18 * this.uiScale).fontWeight(FontWeight.Medium).fontColor($r('app.color.ink')).width('100%')
        Row() {
          Text($r('app.string.schedule_run_status')).fontSize(14 * this.uiScale).fontColor($r('app.color.muted')).layoutWeight(1)
          Text(this.run.status || '—').fontSize(14 * this.uiScale).fontWeight(FontWeight.Medium).fontColor($r('app.color.ink'))
        }.width('100%')
        if (this.run.startedAt) {
          Row() {
            Text($r('app.string.schedule_run_started')).fontSize(14 * this.uiScale).fontColor($r('app.color.muted')).layoutWeight(1)
            Text(this.run.startedAt).fontSize(14 * this.uiScale).fontColor($r('app.color.ink'))
          }.width('100%')
        }
        if (this.run.finishedAt) {
          Row() {
            Text($r('app.string.schedule_run_finished')).fontSize(14 * this.uiScale).fontColor($r('app.color.muted')).layoutWeight(1)
            Text(this.run.finishedAt).fontSize(14 * this.uiScale).fontColor($r('app.color.ink'))
          }.width('100%')
        }
        if (this.run.summary) {
          Text(this.run.summary).fontSize(14 * this.uiScale).fontColor($r('app.color.ink')).copyOption(CopyOptions.LocalDevice)
            .width('100%').padding(12).backgroundColor($r('app.color.chip')).borderRadius(10)
        }
        if (this.run.error) {
          Text(this.run.error).fontSize(13 * this.uiScale).fontColor($r('app.color.danger')).copyOption(CopyOptions.LocalDevice)
            .width('100%').padding(12).backgroundColor($r('app.color.chip')).borderRadius(10)
        }
        if (this.run.sessionId) {
          PillAction({ label: $r('app.string.schedule_run_open_task'), prominent: true,
            onTap: () => this.openSession(this.run.sessionId) }).id('schedule-run-open-task')
        }
      }.width('100%').padding(16)
    }.width('100%').height('100%').align(Alignment.Top)
  }
}
