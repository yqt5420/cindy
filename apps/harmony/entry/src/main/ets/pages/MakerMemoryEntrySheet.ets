import util from '@ohos.util';
import {
  MakerMemoryDetail,
  MakerMemoryReadResult,
  MemoryReceiptItem,
  Workspace,
} from '../services/workspace';
import { PillAction } from './Controls';

const MAX_MEMORY_TITLE_LEN = 100;
const MAX_MEMORY_BODY_BYTES = 8192;

interface CodedError {
  code?: string;
  message?: string;
}

function utf8ByteLength(text: string): number {
  return new util.TextEncoder().encodeInto(text || '').length;
}

@Component
export struct MakerMemoryEntrySheet {
  @StorageProp('uiTypeScale') private uiScale: number = 1;
  @StorageProp('messageTypeScale') private messageScale: number = 1;
  workspace?: Workspace;
  @Prop online: boolean = true;
  @Prop target: MemoryReceiptItem = { action: 'read', filename: '', title: '' };
  onClose: () => void = () => {};

  @State private mode: string = 'loading';
  @State private scopeKey: string = '';
  @State private scopeKind: string = '';
  @State private scopeName: string = '';
  @State private detail?: MakerMemoryDetail = undefined;
  @State private latest?: MakerMemoryDetail = undefined;
  @State private draftTitle: string = '';
  @State private draftBody: string = '';
  @State private busy: boolean = false;
  @State private saveState: string = 'idle';
  @State private errorText: string = '';
  private active: boolean = false;

  aboutToAppear(): void {
    this.active = true;
    this.loadEntry();
  }

  aboutToDisappear(): void {
    this.active = false;
  }

  private async loadEntry(): Promise<void> {
    if (!this.workspace || !this.target?.filename) {
      this.mode = 'missing';
      return;
    }
    this.mode = 'loading';
    this.errorText = '';
    this.latest = undefined;
    this.saveState = 'idle';
    try {
      const loaded: MakerMemoryReadResult = await this.workspace.readMakerMemory(this.target);
      if (!this.active) return;
      this.scopeKey = loaded.scopeKey;
      this.scopeKind = loaded.scope?.kind || this.target.scope || '';
      this.scopeName = loaded.scope?.name || '';
      this.detail = loaded.detail;
      this.draftTitle = loaded.detail.title;
      this.draftBody = loaded.detail.body;
      this.mode = 'detail';
    } catch (e) {
      if (!this.active) return;
      const err = e as CodedError;
      const code = String(err?.code || '');
      const msg = String(err?.message || '');
      if (code === 'UNSUPPORTED_CAPABILITY' || code === 'MAKER_MEMORY_UNSUPPORTED' || /UNSUPPORTED_CAPABILITY|CHANNEL_NOT_ALLOWED/.test(msg)) {
        this.mode = 'unsupported';
      } else if (code === 'NOT_FOUND' || code === 'INVALID_PARAMS' || /NOT_FOUND/.test(msg)) {
        this.mode = 'missing';
      } else {
        this.errorText = msg;
        this.mode = 'error';
      }
    }
  }

  private isDirty(): boolean {
    if (!this.detail) return false;
    return this.draftTitle.replace(/\s+/g, ' ').trim() !== this.detail.title ||
      this.draftBody.trim() !== this.detail.body;
  }

  private isTooLong(): boolean {
    return utf8ByteLength(this.draftBody) > MAX_MEMORY_BODY_BYTES;
  }

  private canSave(): boolean {
    return this.online && !this.busy && !!this.detail && !!this.scopeKey &&
      !!this.draftTitle.trim() && !!this.draftBody.trim() && !this.isTooLong() && this.saveState !== 'conflict';
  }

  private async saveChanges(): Promise<void> {
    if (!this.workspace || !this.detail || !this.scopeKey || this.busy) return;
    if (!this.isDirty()) {
      this.mode = 'detail';
      return;
    }
    if (!this.canSave()) return;
    this.busy = true;
    this.saveState = 'saving';
    this.errorText = '';
    try {
      const updated = await this.workspace.updateMakerMemory(
        this.scopeKey,
        this.detail.filename,
        this.draftTitle.trim(),
        this.draftBody,
        this.detail.updatedAt,
      );
      if (!this.active) return;
      this.detail = updated;
      this.draftTitle = updated.title;
      this.draftBody = updated.body;
      this.latest = undefined;
      this.saveState = 'saved';
      this.mode = 'detail';
      this.getUIContext().getPromptAction().showToast({ message: $r('app.string.memory_saved_toast') });
    } catch (e) {
      if (!this.active) return;
      const err = e as CodedError;
      const code = String(err?.code || '');
      const msg = String(err?.message || '');
      if (code === 'PRECONDITION_FAILED' || msg.includes('bot-memory-changed')) {
        this.saveState = 'conflict';
        try {
          const retryTarget: MemoryReceiptItem = {
            action: this.target.action,
            filename: this.target.filename,
            title: this.target.title,
            scope: this.target.scope,
            scopeKey: this.scopeKey,
          };
          const refreshed = await this.workspace.readMakerMemory(retryTarget);
          if (this.active) this.latest = refreshed.detail;
        } catch { /* keep conflict banner even if reload fails */ }
      } else {
        this.saveState = 'error';
        this.errorText = msg;
      }
    } finally {
      if (this.active) this.busy = false;
    }
  }

  private reloadLatest(): void {
    if (this.latest) {
      this.detail = this.latest;
      this.draftTitle = this.latest.title;
      this.draftBody = this.latest.body;
      this.latest = undefined;
      this.saveState = 'idle';
      return;
    }
    this.loadEntry();
  }

  private confirmDelete(): void {
    if (!this.detail || !this.scopeKey || this.busy) return;
    this.getUIContext().showAlertDialog({
      title: $r('app.string.memory_delete'),
      message: $r('app.string.memory_delete_confirm'),
      primaryButton: { value: $r('app.string.cancel'), action: () => {} },
      secondaryButton: {
        value: $r('app.string.memory_delete'),
        fontColor: $r('app.color.danger'),
        action: () => { this.performDelete(); },
      },
    });
  }

  private async performDelete(): Promise<void> {
    if (!this.workspace || !this.detail || !this.scopeKey || this.busy) return;
    this.busy = true;
    this.errorText = '';
    try {
      await this.workspace.deleteMakerMemory(this.scopeKey, this.detail.filename, this.detail.updatedAt);
      if (!this.active) return;
      this.getUIContext().getPromptAction().showToast({ message: $r('app.string.memory_deleted_toast') });
      this.onClose();
    } catch (e) {
      if (!this.active) return;
      this.errorText = (e as Error).message || '';
    } finally {
      if (this.active) this.busy = false;
    }
  }

  private formatDate(iso?: string): string {
    if (!iso) return '';
    const d = new Date(iso);
    if (!Number.isFinite(d.getTime())) return iso.slice(0, 10);
    return `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, '0')}-${String(d.getDate()).padStart(2, '0')}`;
  }

  build() {
    Column({ space: 12 }) {
      Row({ space: 8 }) {
        Text($r('app.string.memory_sheet_title'))
          .fontSize(18 * this.uiScale)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.ink'))
          .layoutWeight(1)
        if (this.mode === 'detail' && this.detail && this.online) {
          Button($r('app.string.memory_edit'), { type: ButtonType.Capsule })
            .id('maker-memory-edit')
            .height(34)
            .fontSize(13.5 * this.uiScale)
            .fontColor($r('app.color.ink'))
            .backgroundColor($r('app.color.chip'))
            .enabled(!this.busy)
            .onClick(() => {
              this.draftTitle = this.detail!.title;
              this.draftBody = this.detail!.body;
              this.saveState = 'idle';
              this.mode = 'edit';
            })
        } else if (this.mode === 'edit') {
          Button($r('app.string.memory_save'), { type: ButtonType.Capsule })
            .id('maker-memory-save')
            .height(34)
            .fontSize(13.5 * this.uiScale)
            .fontColor($r('app.color.on_action'))
            .backgroundColor($r('app.color.action'))
            .enabled(this.canSave())
            .onClick(() => { this.saveChanges(); })
        }
        Button({ type: ButtonType.Circle }) {
          SymbolGlyph($r('sys.symbol.xmark')).fontSize(15).fontColor([$r('app.color.muted')])
        }
          .id('maker-memory-close')
          .width(34).height(34).backgroundColor($r('app.color.chip'))
          .onClick(() => this.onClose())
      }.width('100%').padding({ left: 16, right: 16, top: 10 }).alignItems(VerticalAlign.Center)

      if (this.mode === 'loading') {
        Column() {
          LoadingProgress().width(32).height(32).color($r('app.color.muted'))
        }.width('100%').layoutWeight(1).justifyContent(FlexAlign.Center)
      } else if (this.mode === 'unsupported') {
        Column({ space: 12 }) {
          Text($r('app.string.memory_unsupported'))
            .fontSize(14.5 * this.uiScale).lineHeight(22 * this.uiScale).fontColor($r('app.color.muted')).textAlign(TextAlign.Center)
        }.width('100%').layoutWeight(1).padding(24).justifyContent(FlexAlign.Center)
      } else if (this.mode === 'missing') {
        Column({ space: 12 }) {
          Text($r('app.string.memory_missing'))
            .fontSize(14.5 * this.uiScale).lineHeight(22 * this.uiScale).fontColor($r('app.color.muted')).textAlign(TextAlign.Center)
        }.width('100%').layoutWeight(1).padding(24).justifyContent(FlexAlign.Center)
      } else if (this.mode === 'error') {
        Column({ space: 12 }) {
          Text(this.errorText || $r('app.string.memory_load_failed'))
            .fontSize(14 * this.uiScale).fontColor($r('app.color.danger')).textAlign(TextAlign.Center)
          PillAction({ label: $r('app.string.retry'), onTap: () => { this.loadEntry(); } })
        }.width('100%').layoutWeight(1).padding(24).justifyContent(FlexAlign.Center)
      } else if (this.mode === 'edit' && this.detail) {
        Scroll() {
          Column({ space: 12 }) {
            if (this.saveState === 'conflict') {
              Column({ space: 8 }) {
                Text($r('app.string.memory_conflict'))
                  .fontSize(13.5 * this.uiScale).lineHeight(20 * this.uiScale).fontColor($r('app.color.warning'))
                PillAction({ label: $r('app.string.memory_reload_latest'), onTap: () => this.reloadLatest() })
              }.width('100%').padding(12).backgroundColor($r('app.color.panel')).borderRadius(12).borderWidth(0.5).borderColor($r('app.color.line'))
            }
            TextInput({ text: this.draftTitle, placeholder: $r('app.string.memory_title_placeholder') })
              .id('maker-memory-title-input')
              .fontSize(16 * this.uiScale)
              .maxLength(MAX_MEMORY_TITLE_LEN)
              .enabled(!this.busy)
              .backgroundColor($r('app.color.panel'))
              .borderRadius(12)
              .onChange((v: string) => { this.draftTitle = v; if (this.saveState === 'error') this.saveState = 'idle'; })
            TextArea({ text: this.draftBody, placeholder: $r('app.string.memory_body_placeholder') })
              .id('maker-memory-body-input')
              .fontSize(15 * this.messageScale)
              .lineHeight(22 * this.messageScale)
              .constraintSize({ minHeight: 200 })
              .enabled(!this.busy)
              .backgroundColor($r('app.color.panel'))
              .borderRadius(12)
              .onChange((v: string) => { this.draftBody = v; if (this.saveState === 'error') this.saveState = 'idle'; })
            if (this.isTooLong()) {
              Text($r('app.string.memory_too_long')).fontSize(13 * this.uiScale).fontColor($r('app.color.danger'))
            } else if (!this.draftTitle.trim() || !this.draftBody.trim()) {
              Text($r('app.string.memory_required')).fontSize(13 * this.uiScale).fontColor($r('app.color.muted'))
            }
            if (this.saveState === 'error') {
              Text(this.errorText || $r('app.string.memory_save_failed')).fontSize(13 * this.uiScale).fontColor($r('app.color.danger'))
            }
            Row({ space: 10 }) {
              Button($r('app.string.cancel'), { type: ButtonType.Capsule })
                .layoutWeight(1).height(42).backgroundColor($r('app.color.chip')).fontColor($r('app.color.ink'))
                .enabled(!this.busy)
                .onClick(() => { this.mode = 'detail'; })
              Button($r('app.string.memory_save'), { type: ButtonType.Capsule })
                .layoutWeight(1).height(42).backgroundColor($r('app.color.action')).fontColor($r('app.color.on_action'))
                .enabled(this.canSave())
                .onClick(() => { this.saveChanges(); })
            }.width('100%').margin({ top: 4 })
          }.width('100%').padding({ left: 16, right: 16, bottom: 24 }).alignItems(HorizontalAlign.Start)
        }.layoutWeight(1).width('100%').edgeEffect(EdgeEffect.Spring)
      } else if (this.detail) {
        Scroll() {
          Column({ space: 12 }) {
            Text(this.detail.title)
              .id('maker-memory-detail-title')
              .fontSize(18 * this.uiScale)
              .fontWeight(FontWeight.Medium)
              .fontColor($r('app.color.ink'))
              .copyOption(CopyOptions.LocalDevice)
              .width('100%')
            Row({ space: 8 }) {
              Text(this.scopeKind === 'user' ? $r('app.string.memory_scope_user') : $r('app.string.memory_scope_project'))
                .fontSize(12 * this.uiScale)
                .fontColor($r('app.color.muted'))
                .padding({ left: 8, right: 8, top: 3, bottom: 3 })
                .backgroundColor($r('app.color.chip'))
                .borderRadius(8)
              if (this.scopeName) {
                Text(this.scopeName).fontSize(12 * this.uiScale).fontColor($r('app.color.muted')).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis }).flexShrink(1)
              }
              if (this.detail.updatedAt) {
                Text(this.formatDate(this.detail.updatedAt)).fontSize(12 * this.uiScale).fontColor($r('app.color.faint'))
              }
            }.width('100%').alignItems(VerticalAlign.Center)

            Column() {
              Text(this.detail.body)
                .id('maker-memory-detail-body')
                .fontSize(15 * this.messageScale)
                .lineHeight(23 * this.messageScale)
                .fontColor($r('app.color.ink'))
                .wordBreak(WordBreak.BREAK_WORD)
                .copyOption(CopyOptions.LocalDevice)
                .width('100%')
            }
              .width('100%')
              .padding(14)
              .backgroundColor($r('app.color.panel'))
              .borderRadius(14)
              .borderWidth(0.5)
              .borderColor($r('app.color.line'))

            if (this.errorText) {
              Text(this.errorText).fontSize(13 * this.uiScale).fontColor($r('app.color.danger')).width('100%')
            }

            if (this.online) {
              Button($r('app.string.memory_delete'), { type: ButtonType.Normal })
                .id('maker-memory-delete')
                .width('100%')
                .height(46)
                .fontSize(15 * this.uiScale)
                .fontWeight(FontWeight.Medium)
                .fontColor($r('app.color.danger'))
                .backgroundColor($r('app.color.panel'))
                .borderRadius(12)
                .borderWidth(0.5)
                .borderColor($r('app.color.line'))
                .enabled(!this.busy)
                .onClick(() => this.confirmDelete())
            }
          }.width('100%').padding({ left: 16, right: 16, bottom: 24 }).alignItems(HorizontalAlign.Start)
        }.layoutWeight(1).width('100%').edgeEffect(EdgeEffect.Spring)
      }
    }
      .width('100%')
      .height('100%')
      .backgroundColor($r('app.color.canvas'))
  }
}
