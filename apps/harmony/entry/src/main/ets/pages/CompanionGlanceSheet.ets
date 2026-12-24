import { CompanionAvatar } from './CompanionAvatar';
import { CompanionGlanceOutput } from '../services/companionDetails';
import { Companion, Row as OptionItem, Workspace } from '../services/workspace';

const TASK_PREVIEW = 5;
const OUTPUT_PREVIEW = 3;

@Component
export struct CompanionGlanceSheet {
  @StorageProp('uiTypeScale') private uiScale: number = 1;
  workspace?: Workspace;
  @Prop buddy: Companion = { key: '', host: '', id: '', title: '', avatar: '' };
  @Prop hostName: string = '';
  @Prop sessionId: string = '';
  @Prop online: boolean = false;
  @Prop cloudHome: boolean = false;
  @Prop recentTasks: OptionItem[] = [];
  @Prop hostCopies: Companion[] = [];
  onOpenTask: (hostId: string, taskId: string) => void = () => {};
  onOpenCopy: (key: string) => void = () => {};
  onSwitchHome: () => void = () => {};

  @State private showAllCopies: boolean = false;
  @State private showAllActive: boolean = false;
  @State private showAllSnoozed: boolean = false;
  @State private showAllArchived: boolean = false;
  @State private showAllOutputs: boolean = false;
  @State private collapsedActive: boolean = true;
  @State private collapsedSnoozed: boolean = true;
  @State private collapsedArchived: boolean = true;
  @State private collapsedOutputs: boolean = true;
  @State private outputs: CompanionGlanceOutput[] = [];

  aboutToAppear(): void {
    this.loadSectionState();
    this.loadOutputs();
  }

  private async loadSectionState(): Promise<void> {
    if (!this.workspace) return;
    try {
      const saved = await this.workspace.readCompanionGlanceCollapsed();
      this.collapsedActive = saved.active !== false;
      this.collapsedSnoozed = saved.snoozed !== false;
      this.collapsedArchived = saved.archived !== false;
      this.collapsedOutputs = saved.outputs !== false;
    } catch {}
  }

  private toggleSection(sectionId: string): void {
    let next = true;
    if (sectionId === 'active') {
      this.collapsedActive = !this.collapsedActive;
      next = this.collapsedActive;
    } else if (sectionId === 'snoozed') {
      this.collapsedSnoozed = !this.collapsedSnoozed;
      next = this.collapsedSnoozed;
    } else if (sectionId === 'archived') {
      this.collapsedArchived = !this.collapsedArchived;
      next = this.collapsedArchived;
    } else if (sectionId === 'outputs') {
      this.collapsedOutputs = !this.collapsedOutputs;
      next = this.collapsedOutputs;
    }
    this.workspace?.setCompanionGlanceCollapsed(sectionId, next).catch(() => {});
  }

  private async loadOutputs(): Promise<void> {
    if (!this.workspace || !this.online || !this.buddy.host || !this.buddy.id || !this.sessionId) return;
    try {
      const res = await this.workspace.companionDetails.delegationArtifacts(this.buddy.host, this.buddy.id, this.sessionId);
      this.outputs = res.glanceOutputs;
    } catch {
      this.outputs = [];
    }
  }

  private isTaskSnoozed(row: OptionItem): boolean {
    if (!row.snoozedUntil) return false;
    const ms = Date.parse(row.snoozedUntil);
    return Number.isFinite(ms) && ms > Date.now();
  }

  private activeTasks(): OptionItem[] {
    return this.recentTasks.filter((t: OptionItem) => t.status !== 'archived' && !this.isTaskSnoozed(t));
  }

  private snoozedTasks(): OptionItem[] {
    return this.recentTasks.filter((t: OptionItem) => t.status !== 'archived' && this.isTaskSnoozed(t));
  }

  private archivedTasks(): OptionItem[] {
    return this.recentTasks.filter((t: OptionItem) => t.status === 'archived');
  }

  private visibleOutputs(): CompanionGlanceOutput[] {
    return this.showAllOutputs ? this.outputs : this.outputs.slice(0, OUTPUT_PREVIEW);
  }

  private isTaskUnread(row: OptionItem): boolean {
    return row.rightStatus === 'done' || (row.scheduleUnreadCount || 0) > 0;
  }

  @Builder
  private collapsibleHeader(sectionId: string, label: ResourceStr, count: number, collapsed: boolean) {
    Button({ type: ButtonType.Normal }) {
      Row({ space: 6 }) {
        Text(label)
          .fontSize(13 * this.uiScale)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.muted'))
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        SymbolGlyph(collapsed ? $r('sys.symbol.chevron_right') : $r('sys.symbol.chevron_down'))
          .fontSize(12)
          .fontColor([$r('app.color.faint')])
        Blank().layoutWeight(1)
        Text(String(count))
          .fontSize(12.5 * this.uiScale)
          .fontColor($r('app.color.faint'))
      }.width('100%').alignItems(VerticalAlign.Center)
    }
      .id('companion-glance-section-' + sectionId)
      .width('100%')
      .constraintSize({ minHeight: 38 })
      .padding({ left: 16, right: 16, top: 4, bottom: 4 })
      .backgroundColor(Color.Transparent)
      .onClick(() => this.toggleSection(sectionId))
  }

  @Builder
  private taskSectionBlock(sectionId: string, label: ResourceStr, tasks: OptionItem[], collapsed: boolean, expandedAll: boolean, onToggleAll: () => void) {
    if (tasks.length > 0) {
      Column() {
        this.collapsibleHeader(sectionId, label, tasks.length, collapsed)
        if (!collapsed) {
          Column() {
            ForEach(expandedAll ? tasks : tasks.slice(0, TASK_PREVIEW), (task: OptionItem, idx: number) => {
              Column() {
                if (idx > 0) {
                  this.insetDivider()
                }
                Button({ type: ButtonType.Normal }) {
                  Row({ space: 14 }) {
                    SymbolGlyph($r('sys.symbol.message'))
                      .fontSize(20)
                      .fontColor([$r('app.color.muted')])
                      .width(26)
                    Text(task.title)
                      .fontSize(15.5 * this.uiScale)
                      .fontWeight(FontWeight.Medium)
                      .fontColor($r('app.color.ink'))
                      .maxLines(1)
                      .textOverflow({ overflow: TextOverflow.Ellipsis })
                      .layoutWeight(1)
                    if (this.isTaskUnread(task)) {
                      Row()
                        .width(7)
                        .height(7)
                        .borderRadius(3.5)
                        .backgroundColor('#22A06B')
                    }
                  }.width('100%').alignItems(VerticalAlign.Center)
                }
                  .id('companion-glance-task-' + task.id)
                  .width('100%')
                  .constraintSize({ minHeight: 48 })
                  .padding({ left: 16, right: 16 })
                  .backgroundColor(Color.Transparent)
                  .onClick(() => this.onOpenTask(task.host || this.buddy.host, task.id))
              }.width('100%')
            }, (task: OptionItem) => (task.host || '') + ':' + task.id + ':' + task.title + ':' + (task.rightStatus || ''))

            if (tasks.length > TASK_PREVIEW) {
              this.insetDivider()
              Button({ type: ButtonType.Normal }) {
                Row() {
                  Text(expandedAll
                    ? $r('app.string.companion_glance_show_less')
                    : $r('app.string.companion_glance_show_more'))
                    .fontSize(15 * this.uiScale)
                    .fontColor($r('app.color.muted'))
                    .layoutWeight(1)
                  SymbolGlyph(expandedAll ? $r('sys.symbol.chevron_up') : $r('sys.symbol.chevron_down'))
                    .fontSize(15)
                    .fontColor([$r('app.color.muted')])
                }.width('100%').alignItems(VerticalAlign.Center)
              }
                .id('companion-glance-more-' + sectionId)
                .width('100%')
                .constraintSize({ minHeight: 46 })
                .padding({ left: 56, right: 16 })
                .backgroundColor(Color.Transparent)
                .onClick(() => onToggleAll())
            }
          }
            .width('100%')
            .backgroundColor($r('app.color.panel'))
            .borderRadius(20)
            .clip(true)
        }
      }.width('100%')
    }
  }

  @Builder
  private sectionLabel(text: ResourceStr) {
    Text(text)
      .fontSize(12.5 * this.uiScale)
      .fontWeight(FontWeight.Medium)
      .fontColor($r('app.color.muted'))
      .width('100%')
      .padding({ left: 16, right: 16, bottom: 6, top: 4 })
  }

  @Builder
  private insetDivider() {
    Divider()
      .strokeWidth('1px')
      .color($r('app.color.line'))
      .margin({ left: 54, right: 0 })
  }

  build() {
    Scroll() {
      Column({ space: 14 }) {
        // Companion identity header (56vp avatar + name, matching Android CompanionGlanceSheet)
        Row({ space: 14 }) {
          CompanionAvatar({
            row: this.buddy,
            portraitSize: 56,
            load: (row: Companion, visible: () => boolean) =>
              this.workspace ? this.workspace.companionAvatar(row, visible) : Promise.resolve(''),
          })
          Text(this.buddy.title)
            .fontSize(20 * this.uiScale)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.ink'))
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .layoutWeight(1)
        }
          .width('100%')
          .padding({ left: 4, right: 4, top: 2, bottom: 2 })
          .alignItems(VerticalAlign.Center)

        // Section: 电脑
        Column() {
          this.sectionLabel($r('app.string.companion_glance_computers'))
          Column() {
            // Active computer row
            Row({ space: 14 }) {
              Stack({ alignContent: Alignment.BottomEnd }) {
                Image($r('app.media.task_monitor'))
                  .width(22)
                  .height(22)
                  .fillColor($r('app.color.muted'))
                if (this.online) {
                  Row()
                    .width(8)
                    .height(8)
                    .borderRadius(4)
                    .backgroundColor('#22A06B')
                    .border({ width: 1.5, color: $r('app.color.panel') })
                }
              }.width(26).height(24)

              Row({ space: 8 }) {
                Text(this.hostName || this.buddy.host)
                  .fontSize(15.5 * this.uiScale)
                  .fontWeight(FontWeight.Medium)
                  .fontColor($r('app.color.ink'))
                  .maxLines(1)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
                  .layoutWeight(1)
                Text(this.online ? $r('app.string.companion_glance_running_here') : $r('app.string.offline'))
                  .fontSize(13 * this.uiScale)
                  .fontColor($r('app.color.muted'))
                  .maxLines(1)
              }.layoutWeight(1).alignItems(VerticalAlign.Center)

              SymbolGlyph($r('sys.symbol.checkmark'))
                .fontSize(16)
                .fontColor([$r('app.color.ink')])
            }
              .width('100%')
              .constraintSize({ minHeight: 50 })
              .padding({ left: 16, right: 16, top: 10, bottom: 10 })
              .alignItems(VerticalAlign.Center)

            // Other copies (for multi-host Cindy)
            if (this.showAllCopies && this.hostCopies.length > 0) {
              ForEach(this.hostCopies, (copy: Companion) => {
                Column() {
                  this.insetDivider()
                  Button({ type: ButtonType.Normal }) {
                    Row({ space: 14 }) {
                      Image($r('app.media.task_monitor'))
                        .width(22)
                        .height(22)
                        .fillColor($r('app.color.muted'))
                      Text(copy.subtitle || copy.host)
                        .fontSize(15 * this.uiScale)
                        .fontColor($r('app.color.ink'))
                        .maxLines(1)
                        .textOverflow({ overflow: TextOverflow.Ellipsis })
                        .layoutWeight(1)
                      Text($r('app.string.companion_glance_online'))
                        .fontSize(13 * this.uiScale)
                        .fontColor($r('app.color.muted'))
                    }.width('100%').alignItems(VerticalAlign.Center)
                  }
                    .width('100%')
                    .constraintSize({ minHeight: 46 })
                    .padding({ left: 16, right: 16 })
                    .backgroundColor(Color.Transparent)
                    .onClick(() => this.onOpenCopy(copy.key))
                }.width('100%')
              }, (copy: Companion) => copy.key)
            }

            if (this.hostCopies.length > 0) {
              this.insetDivider()
              Button({ type: ButtonType.Normal }) {
                Row() {
                  Text(this.showAllCopies
                    ? $r('app.string.companion_glance_show_less')
                    : $r('app.string.companion_glance_show_more'))
                    .fontSize(15 * this.uiScale)
                    .fontColor($r('app.color.muted'))
                    .layoutWeight(1)
                  SymbolGlyph(this.showAllCopies ? $r('sys.symbol.chevron_up') : $r('sys.symbol.chevron_down'))
                    .fontSize(15)
                    .fontColor([$r('app.color.muted')])
                }.width('100%').alignItems(VerticalAlign.Center)
              }
                .width('100%')
                .constraintSize({ minHeight: 46 })
                .padding({ left: 56, right: 16 })
                .backgroundColor(Color.Transparent)
                .onClick(() => { this.showAllCopies = !this.showAllCopies; })
            }

            // Cloud companion home switch row: 换一台电脑继续 ⌄
            if (this.cloudHome && this.online) {
              this.insetDivider()
              Button({ type: ButtonType.Normal }) {
                Row() {
                  Text($r('app.string.companion_glance_switch_action'))
                    .fontSize(15 * this.uiScale)
                    .fontColor($r('app.color.muted'))
                    .layoutWeight(1)
                  SymbolGlyph($r('sys.symbol.chevron_down'))
                    .fontSize(15)
                    .fontColor([$r('app.color.muted')])
                }.width('100%').alignItems(VerticalAlign.Center)
              }
                .id('companion-glance-switch-home')
                .width('100%')
                .constraintSize({ minHeight: 46 })
                .padding({ left: 56, right: 16 })
                .backgroundColor(Color.Transparent)
                .onClick(() => this.onSwitchHome())
            }
          }
            .width('100%')
            .backgroundColor($r('app.color.panel'))
            .borderRadius(20)
            .clip(true)
        }.width('100%')

        // Collapsible task sections (PR #19145 & #20638: default collapsed, persisted per account, expand all nested tasks)
        this.taskSectionBlock('active', $r('app.string.companion_glance_active'), this.activeTasks(), this.collapsedActive, this.showAllActive, () => { this.showAllActive = !this.showAllActive; })
        this.taskSectionBlock('snoozed', $r('app.string.companion_glance_snoozed'), this.snoozedTasks(), this.collapsedSnoozed, this.showAllSnoozed, () => { this.showAllSnoozed = !this.showAllSnoozed; })
        this.taskSectionBlock('archived', $r('app.string.companion_glance_archived'), this.archivedTasks(), this.collapsedArchived, this.showAllArchived, () => { this.showAllArchived = !this.showAllArchived; })

        // Section: 输出内容 (collapsible, default collapsed)
        if (this.outputs.length > 0) {
          Column() {
            this.collapsibleHeader('outputs', $r('app.string.companion_glance_outputs'), this.outputs.length, this.collapsedOutputs)
            if (!this.collapsedOutputs) {
              Column() {
                ForEach(this.visibleOutputs(), (output: CompanionGlanceOutput, idx: number) => {
                  Column() {
                    if (idx > 0) {
                      this.insetDivider()
                    }
                    Button({ type: ButtonType.Normal }) {
                      Row({ space: 14 }) {
                        SymbolGlyph($r('sys.symbol.doc_text'))
                          .fontSize(20)
                          .fontColor([$r('app.color.muted')])
                          .width(26)
                        Text(output.name)
                          .fontSize(15 * this.uiScale)
                          .fontWeight(FontWeight.Medium)
                          .fontColor($r('app.color.ink'))
                          .maxLines(1)
                          .textOverflow({ overflow: TextOverflow.Ellipsis })
                          .layoutWeight(1)
                      }.width('100%').alignItems(VerticalAlign.Center)
                    }
                      .width('100%')
                      .constraintSize({ minHeight: 48 })
                      .padding({ left: 16, right: 16 })
                      .backgroundColor(Color.Transparent)
                      .onClick(() => this.onOpenTask(this.buddy.host, output.childSessionId))
                  }.width('100%')
                }, (output: CompanionGlanceOutput) => output.key)

                if (this.outputs.length > OUTPUT_PREVIEW) {
                  this.insetDivider()
                  Button({ type: ButtonType.Normal }) {
                    Row() {
                      Text(this.showAllOutputs
                        ? $r('app.string.companion_glance_show_less')
                        : $r('app.string.companion_glance_show_more'))
                        .fontSize(15 * this.uiScale)
                        .fontColor($r('app.color.muted'))
                        .layoutWeight(1)
                      SymbolGlyph(this.showAllOutputs ? $r('sys.symbol.chevron_up') : $r('sys.symbol.chevron_down'))
                        .fontSize(15)
                        .fontColor([$r('app.color.muted')])
                    }.width('100%').alignItems(VerticalAlign.Center)
                  }
                    .width('100%')
                    .constraintSize({ minHeight: 46 })
                    .padding({ left: 56, right: 16 })
                    .backgroundColor(Color.Transparent)
                    .onClick(() => { this.showAllOutputs = !this.showAllOutputs; })
                }
              }
                .width('100%')
                .backgroundColor($r('app.color.panel'))
                .borderRadius(20)
                .clip(true)
            }
          }.width('100%')
        }
      }
        .width('100%')
        .padding({ left: 16, right: 16, top: 4, bottom: 28 })
    }
      .width('100%')
      .layoutWeight(1)
      .align(Alignment.Top)
      .scrollBar(BarState.Off)
  }
}
