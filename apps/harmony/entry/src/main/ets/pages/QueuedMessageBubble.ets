import { QueuedRow } from '../services/taskActions';
import { messageSpans } from '../services/taskModel';
import { SendingRow } from '../services/workspace';
import { ClickableMessageText } from './ClickableMessageText';
import { PillAction } from './Controls';

@Component
export struct SendingMessageBubble {
  @StorageProp('messageTypeScale') private messageScale: number = 1;
  @StorageProp('uiTypeScale') private uiScale: number = 1;
  @StorageProp('userBubbleFill') private bubbleFill: string = '';
  @StorageProp('userBubbleBorder') private bubbleBorder: string = '';
  @Prop item: SendingRow = { id: '', title: '' };
  locateQuote: (clientId: string) => void = () => {};
  openLink: (url: string) => void = () => {};

  build() {
    Column({ space: 4 }) {
      Column({ space: 6 }) {
        if (this.item.quote) {
          Text(this.item.quote.excerpt)
            .fontSize(14 * this.messageScale)
            .fontColor($r('app.color.muted'))
            .padding({ left: 8 })
            .borderWidth({ left: 2 })
            .borderColor($r('app.color.line'))
            .maxLines(2)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .onClick(() => this.locateQuote(this.item.quote?.clientId || ''))
        }
        if (this.item.detail) {
          Row({ space: 5 }) {
            SymbolGlyph($r('sys.symbol.doc')).fontSize(13).fontColor([$r('app.color.muted')])
            Text(this.item.detail)
              .fontSize(12.5 * this.uiScale)
              .fontColor($r('app.color.muted'))
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .flexShrink(1)
          }
        }
        if (this.item.title) {
          ClickableMessageText({
            spans: messageSpans(this.item.title),
            fontSize: 15.5 * this.messageScale,
            lineHeight: 23.5 * this.messageScale,
            fillWidth: false,
            openLink: this.openLink,
          })
        }
      }
        .id('sending-user-bubble-' + this.item.id)
        .alignItems(HorizontalAlign.Start)
        .padding({ left: 14, right: 14, top: 9, bottom: 9 })
        .backgroundColor(this.bubbleFill ? this.bubbleFill : $r('app.color.panel'))
        .borderWidth(0.5)
        .borderColor(this.bubbleBorder ? this.bubbleBorder : $r('app.color.line'))
        .borderRadius(16)
        .constraintSize({ maxWidth: '86%' })

      Row({ space: 5 }) {
        LoadingProgress().width(13).height(13).color($r('app.color.muted'))
        Text($r('app.string.queue_status_sending'))
          .fontSize(12.5 * this.uiScale)
          .lineHeight(18 * this.uiScale)
          .fontColor($r('app.color.muted'))
      }
        .height(30)
        .alignItems(VerticalAlign.Center)
    }
      .width('100%')
      .alignItems(HorizontalAlign.End)
      .padding({ left: 16, right: 16, top: 14 })
  }
}

@Component
export struct QueuedMessageBubble {
  @StorageProp('messageTypeScale') private messageScale: number = 1;
  @StorageProp('uiTypeScale') private uiScale: number = 1;
  @StorageProp('userBubbleFill') private bubbleFill: string = '';
  @StorageProp('userBubbleBorder') private bubbleBorder: string = '';
  @Prop row: QueuedRow = { id: '', title: '', edit: false, steer: false, remove: false, up: false, down: false, synthetic: false };
  @Prop running: boolean = false;
  @Prop linked: boolean = false;
  @Prop busy: boolean = false;
  @Prop editingId: string = '';
  @Prop initialEditText: string = '';
  @State private draftText: string = '';
  onBeginEdit: (id: string) => void = () => {};
  onSaveEdit: (id: string, text: string) => void = () => {};
  onCancelEdit: () => void = () => {};
  onSteer: (id: string) => void = () => {};
  onMove: (id: string, dir: string) => void = () => {};
  onHold: (id: string, action: string) => void = () => {};
  onRemove: (id: string) => void = () => {};
  locateQuote: (clientId: string) => void = () => {};
  openLink: (url: string) => void = () => {};

  aboutToAppear(): void {
    if (this.editingId === this.row.id) {
      this.draftText = this.initialEditText;
    }
  }

  private isEditing(): boolean {
    return this.editingId === this.row.id;
  }

  private canSteer(): boolean {
    return this.running && this.row.steer && !this.row.steering && this.linked && !this.busy && !this.editingId;
  }

  private hasMenuActions(): boolean {
    if (!this.linked || this.busy || !!this.editingId || !!this.row.steering) return false;
    return this.canSteer() || !!this.row.holdAction || this.row.edit || this.row.up || this.row.down || this.row.remove;
  }

  private displayText(): ResourceStr {
    if (this.row.synthetic) {
      return this.row.syntheticKind === 'continue'
        ? $r('app.string.queue_continue_system')
        : $r('app.string.queue_system');
    }
    return this.row.title;
  }

  @Builder
  private queueMenu() {
    Menu() {
      if (this.canSteer()) {
        MenuItem({ content: $r('app.string.queue_steer') })
          .id('queued-menu-steer-' + this.row.id)
          .onClick(() => this.onSteer(this.row.id))
      }
      if (this.row.holdAction === 'hold') {
        MenuItem({ content: $r('app.string.queue_pause_send') })
          .id('queued-menu-hold-' + this.row.id)
          .onClick(() => this.onHold(this.row.id, 'hold'))
      } else if (this.row.holdAction === 'release') {
        MenuItem({ content: $r('app.string.queue_resume_send') })
          .id('queued-menu-release-' + this.row.id)
          .onClick(() => this.onHold(this.row.id, 'release'))
      }
      if (this.row.edit && !this.editingId) {
        MenuItem({ content: $r('app.string.message_edit') })
          .id('queued-menu-edit-' + this.row.id)
          .onClick(() => this.onBeginEdit(this.row.id))
      }
      if (this.row.up) {
        MenuItem({ content: $r('app.string.queue_move_up') })
          .id('queued-menu-up-' + this.row.id)
          .onClick(() => this.onMove(this.row.id, 'up'))
      }
      if (this.row.down) {
        MenuItem({ content: $r('app.string.queue_move_down') })
          .id('queued-menu-down-' + this.row.id)
          .onClick(() => this.onMove(this.row.id, 'down'))
      }
      if (this.row.remove) {
        MenuItem({ content: $r('app.string.queue_cancel_send') })
          .id('queued-menu-remove-' + this.row.id)
          .contentFontColor($r('app.color.danger'))
          .onClick(() => this.onRemove(this.row.id))
      }
    }
  }

  build() {
    Column({ space: 4 }) {
      if (this.isEditing()) {
        Column({ space: 8 }) {
          TextArea({ text: this.draftText })
            .id('inline-queue-editor-' + this.row.id)
            .width('100%')
            .constraintSize({ minHeight: 52, maxHeight: 160 })
            .fontSize(15.5 * this.messageScale)
            .fontColor($r('app.color.ink'))
            .backgroundColor($r('app.color.canvas'))
            .borderRadius(12)
            .borderWidth(0.5)
            .borderColor($r('app.color.line'))
            .onChange((v: string) => { this.draftText = v; })
          Row({ space: 8 }) {
            PillAction({
              label: $r('app.string.cancel'),
              available: !this.busy,
              onTap: () => this.onCancelEdit(),
            })
            PillAction({
              label: $r('app.string.save'),
              prominent: true,
              available: !this.busy && (!!this.draftText.trim() || !!this.row.detail),
              onTap: () => this.onSaveEdit(this.row.id, this.draftText),
            }).id('inline-queue-save-' + this.row.id)
          }.width('100%').justifyContent(FlexAlign.End)
        }
          .width('92%')
          .padding(12)
          .backgroundColor($r('app.color.panel'))
          .borderWidth(0.5)
          .borderColor($r('app.color.line'))
          .borderRadius(16)
      } else {
        Column({ space: 6 }) {
          if (this.row.quote) {
            Text(this.row.quote.excerpt)
              .fontSize(14 * this.messageScale)
              .fontColor($r('app.color.muted'))
              .padding({ left: 8 })
              .borderWidth({ left: 2 })
              .borderColor($r('app.color.line'))
              .maxLines(2)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .onClick(() => this.locateQuote(this.row.quote?.clientId || ''))
          }
          if (this.row.detail) {
            Row({ space: 5 }) {
              SymbolGlyph($r('sys.symbol.doc')).fontSize(13).fontColor([$r('app.color.muted')])
              Text(this.row.detail)
                .fontSize(12.5 * this.uiScale)
                .fontColor($r('app.color.muted'))
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
                .flexShrink(1)
            }
          }
          if (this.row.synthetic) {
            Text(this.displayText())
              .fontSize(15.5 * this.messageScale)
              .lineHeight(23.5 * this.messageScale)
              .fontColor($r('app.color.muted'))
              .wordBreak(WordBreak.BREAK_WORD)
              .copyOption(CopyOptions.LocalDevice)
          } else {
            ClickableMessageText({
              spans: messageSpans(this.row.title),
              fontSize: 15.5 * this.messageScale,
              lineHeight: 23.5 * this.messageScale,
              fillWidth: false,
              openLink: this.openLink,
            })
          }
        }
          .id('queued-user-bubble-' + this.row.id)
          .alignItems(HorizontalAlign.Start)
          .padding({ left: 14, right: 14, top: 9, bottom: 9 })
          .backgroundColor(this.bubbleFill ? this.bubbleFill : $r('app.color.panel'))
          .borderWidth(0.5)
          .borderColor(this.bubbleBorder ? this.bubbleBorder : $r('app.color.line'))
          .borderRadius(16)
          .opacity(this.row.held ? 0.62 : 1)
          .constraintSize({ maxWidth: '86%' })

        if (this.row.steering) {
          Row({ space: 5 }) {
            LoadingProgress().width(13).height(13).color($r('app.color.muted'))
            Text($r('app.string.queue_status_steering'))
              .fontSize(12.5 * this.uiScale)
              .lineHeight(18 * this.uiScale)
              .fontColor($r('app.color.muted'))
          }
            .id('queued-steering-' + this.row.id)
            .height(32)
            .alignItems(VerticalAlign.Center)
        } else {
          Row({ space: 8 }) {
            if (this.hasMenuActions()) {
              Button({ type: ButtonType.Normal }) {
                Row({ space: 4 }) {
                  SymbolGlyph(this.row.held ? $r('sys.symbol.pause_fill') : $r('sys.symbol.list_bullet')).fontSize(13).fontColor([$r('app.color.muted')])
                  Text(this.row.held ? $r('app.string.queue_status_paused') : $r('app.string.queue_status_queued'))
                    .fontSize(12.5 * this.uiScale)
                    .lineHeight(18 * this.uiScale)
                    .fontColor($r('app.color.muted'))
                  SymbolGlyph($r('sys.symbol.chevron_down')).fontSize(11).fontColor([$r('app.color.faint')])
                }.alignItems(VerticalAlign.Center)
              }
                .id('queued-status-' + this.row.id)
                .height(34)
                .padding({ left: 8, right: 8 })
                .borderRadius(12)
                .backgroundColor(Color.Transparent)
                .bindMenu(this.queueMenu)
            } else {
              Row({ space: 4 }) {
                SymbolGlyph(this.row.held ? $r('sys.symbol.pause_fill') : $r('sys.symbol.list_bullet')).fontSize(13).fontColor([$r('app.color.muted')])
                Text(this.row.held ? $r('app.string.queue_status_paused') : $r('app.string.queue_status_queued'))
                  .fontSize(12.5 * this.uiScale)
                  .lineHeight(18 * this.uiScale)
                  .fontColor($r('app.color.muted'))
              }.height(34).padding({ left: 4, right: 4 }).alignItems(VerticalAlign.Center)
            }

            if (this.canSteer()) {
              Button({ type: ButtonType.Capsule }) {
                Row({ space: 4 }) {
                  SymbolGlyph($r('sys.symbol.arrow_up')).fontSize(12).fontColor([$r('app.color.ink')])
                  Text($r('app.string.queue_steer'))
                    .fontSize(12.5 * this.uiScale)
                    .fontWeight(FontWeight.Medium)
                    .fontColor($r('app.color.ink'))
                }.alignItems(VerticalAlign.Center)
              }
                .id('queued-quick-steer-' + this.row.id)
                .height(28)
                .padding({ left: 10, right: 11 })
                .backgroundColor($r('app.color.chip'))
                .borderWidth(0.5)
                .borderColor($r('app.color.line'))
                .onClick(() => this.onSteer(this.row.id))
            }
          }.alignItems(VerticalAlign.Center)

          if (this.row.hint && !this.canSteer() && !this.row.edit && !this.row.remove) {
            Text(this.row.hint)
              .fontSize(12 * this.uiScale)
              .lineHeight(17 * this.uiScale)
              .fontColor($r('app.color.faint'))
              .textAlign(TextAlign.End)
              .constraintSize({ maxWidth: '86%' })
          }
        }
      }
    }
      .width('100%')
      .alignItems(HorizontalAlign.End)
      .padding({ left: 16, right: 16, top: 14 })
  }
}

@Component
export struct InlineQueueBanner {
  @StorageProp('uiTypeScale') private uiScale: number = 1;
  @Prop paused: boolean = false;
  @Prop heldCount: number = 0;
  @Prop steerUnsupported: boolean = false;
  @Prop running: boolean = false;
  @Prop linked: boolean = false;
  @Prop busy: boolean = false;
  onResume: () => void = () => {};

  build() {
    Column() {
      if (this.paused) {
        Row({ space: 8 }) {
          SymbolGlyph($r('sys.symbol.pause_fill')).fontSize(14).fontColor([$r('app.color.muted')])
          Text($r('app.string.queue_paused_banner'))
            .fontSize(13 * this.uiScale)
            .lineHeight(18 * this.uiScale)
            .fontColor($r('app.color.muted'))
            .layoutWeight(1)
          PillAction({
            label: $r('app.string.queue_resume_short'),
            prominent: true,
            available: !this.busy && this.linked,
            onTap: () => this.onResume(),
          }).id('inline-queue-resume')
        }
          .id('inline-queue-paused-banner')
          .width('100%')
          .padding({ left: 12, right: 10, top: 8, bottom: 8 })
          .borderRadius(14)
          .backgroundColor($r('app.color.panel'))
          .borderWidth(0.5)
          .borderColor($r('app.color.line'))
          .alignItems(VerticalAlign.Center)
      } else if (this.heldCount > 0) {
        Text($r('app.string.queue_paused_count', this.heldCount))
          .id('inline-queue-held-count')
          .fontSize(12.5 * this.uiScale)
          .lineHeight(18 * this.uiScale)
          .fontColor($r('app.color.faint'))
          .width('100%')
          .textAlign(TextAlign.End)
          .padding({ top: 2, bottom: 2 })
      } else if (this.steerUnsupported && this.running) {
        Text($r('app.string.queue_steer_unsupported'))
          .id('inline-queue-steer-unsupported')
          .fontSize(12.5 * this.uiScale)
          .lineHeight(18 * this.uiScale)
          .fontColor($r('app.color.faint'))
          .width('100%')
          .textAlign(TextAlign.End)
          .padding({ top: 2, bottom: 2 })
      }
    }
      .width('100%')
      .padding({ left: 16, right: 16, top: 8 })
  }
}
