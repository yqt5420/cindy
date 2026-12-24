import { Companion, FollowUpAnswer, MediaInfo, MemoryReceiptItem, Row as Item } from '../services/workspace';
import { AttachmentSizes } from '../services/messageAttachments';
import { TaskAnswerCards } from '../services/richCards';
import { CompanionAvatar } from './CompanionAvatar';
import { MessageFooter } from './MessageFooter';
import { HistoryRowEntry } from './HistorySource';
import { HistoryMessage } from './TaskContent';

// In-place observable row container for task conversation history. Receiving an @ObjectLink
// HistoryRowEntry lets streaming text deltas update MessageBody directly without unmounting
// or recreating the enclosing ListItem.
@Component
export struct TaskHistoryRow {
  @StorageProp('uiTypeScale') private uiScale: number = 1;
  @ObjectLink entry: HistoryRowEntry;
  @Prop sharingRows: boolean = false;
  @Prop selectedRows: string[] = [];
  @Prop searchHit: string = '';
  @Prop questionHit: string = '';
  @Prop hasTopItem: boolean = false;
  @Prop taskId: string = '';
  @Prop taskLinked: boolean = false;
  @Prop taskRunning: boolean = false;
  @Prop taskIsCompanion: boolean = false;
  @Prop taskIsSharedGuest: boolean = false;
  @Prop taskHasTools: boolean = false;
  @Prop taskCanEditHistory: boolean = false;
  @Prop taskCanSide: boolean = false;
  @Prop taskHasDirectory: boolean = false;
  @Prop taskWorkdir: string = '';
  @Prop taskRemoteHostId: string = '';
  @Prop taskEditingMessage: string = '';
  @Prop companionRow: Companion | undefined = undefined;
  cards?: TaskAnswerCards;
  sizes?: AttachmentSizes;
  isShareable: (row: Item) => boolean = () => false;
  onSelectShareRow: (id: string, on: boolean) => void = () => {};
  onStartShare: (id: string) => void = () => {};
  loadCompanionAvatar: (c: Companion, v: () => boolean) => Promise<string> = async () => '';
  onFollowUp: (row: Item, drafts: FollowUpAnswer[]) => Promise<void> = async () => {};
  onQuestionJump: (id: string) => void = () => {};
  onToggleWork: (id: string) => void = () => {};
  onLocateQuote: (clientId: string) => void = () => {};
  onOpenOriginTask: (sessionId: string) => void = () => {};
  onOpenMemory: (receipt: MemoryReceiptItem) => void = () => {};
  onOpenLink: (url: string) => void = () => {};
  loadImage: (file: MediaInfo, visible: () => boolean, refresh: boolean) => Promise<string> = async () => '';
  onPreview: (row: Item, file: MediaInfo, thumbnail: string) => void = () => {};
  onManageMessage: (row: Item, action: string) => void = () => {};
  onReplyCompanion: (id: string) => void = () => {};
  messageLink: (task: string, id: string) => string = () => '';
  onAddLink: (id: string) => void = () => {};
  onEditMessage: (task: string, id: string) => void = () => {};
  onForkMessage: (task: string, id: string) => void = () => {};

  build() {
    // Access this.entry.row directly inside build() (never pass it by value into a @Builder),
    // so ArkUI registers HistoryMessage, MessageFooter, and row chrome as reactive subscribers
    // of @ObjectLink entry when ObservableHistorySource mutates entry.row in place during streaming.
    Column() {
      Column() {
        if (this.entry.row.stamp) {
          Text(this.entry.row.stamp).id('task-time-group').fontSize(12 * this.uiScale).fontColor($r('app.color.muted')).padding(6)
        }
        Row({ space: 10 }) {
          if (this.sharingRows && this.isShareable(this.entry.row)) {
            Checkbox().select(this.selectedRows.includes(this.entry.row.id)).id('share-check-' + this.entry.row.id)
              .accessibilityText(this.entry.row.title.slice(0, 45)).onChange((on: boolean) => this.onSelectShareRow(this.entry.row.id, on))
          }
          Column({ space: 6 }) {
            if (this.entry.row.role === 'assistant' && this.taskIsCompanion && !this.entry.row.continued && this.companionRow) {
              Row({ space: 8 }) {
                CompanionAvatar({ row: this.companionRow, portraitSize: 22, load: this.loadCompanionAvatar })
                Text(this.companionRow.title)
                  .fontSize(13 * this.uiScale)
                  .lineHeight(18 * this.uiScale)
                  .fontWeight(FontWeight.Medium)
                  .fontColor($r('app.color.muted'))
                  .maxLines(1)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
                  .flexShrink(1)
              }.width('100%').alignItems(VerticalAlign.Center)
            }
            HistoryMessage({
              item: this.entry.row,
              cards: this.cards,
              linked: this.taskLinked,
              questionWritable: this.taskLinked && !this.taskIsCompanion && !this.sharingRows,
              followUp: (drafts: FollowUpAnswer[]) => this.onFollowUp(this.entry.row, drafts),
              questionJump: this.onQuestionJump,
              toggleWork: () => this.onToggleWork(this.entry.row.id),
              locateQuote: this.onLocateQuote,
              isCompanion: this.taskIsCompanion,
              isSharedGuest: this.taskIsSharedGuest,
              openOriginTask: this.onOpenOriginTask,
              openMemory: this.onOpenMemory,
              files: this.taskHasDirectory || this.taskLinked,
              workdir: this.taskWorkdir,
              remoteHostId: this.taskRemoteHostId,
              taskId: this.taskId,
              openLink: this.onOpenLink,
              sizes: this.sizes,
              loadImage: this.loadImage,
              preview: (file: MediaInfo, thumbnail: string) => this.onPreview(this.entry.row, file, thumbnail),
            })
          }.layoutWeight(1).alignItems(HorizontalAlign.Start)
        }
          .id('task-body-' + this.entry.row.id)
          .padding({ left: (this.entry.row.depth || 0) * (this.entry.row.workStep ? 12 : 10) })
          .borderWidth({ left: this.entry.row.workStep ? 2 : this.entry.row.depth ? 1 : 0 })
          .borderColor($r('app.color.line'))
          .width('100%')
          .alignItems(VerticalAlign.Top)
          .backgroundColor($r('app.color.canvas'))
        if (this.entry.row.actions && !this.sharingRows && !this.entry.row.streaming &&
          !(this.taskRunning && this.entry.row.role === 'assistant' && !this.entry.row.actions)) {
          MessageFooter({
            row: this.entry.row,
            selectShare: () => this.onStartShare(this.entry.row.id),
            task: this.taskId,
            editing: this.taskEditingMessage === this.entry.row.id,
            managed: this.taskHasTools && this.taskLinked,
            canRewind: this.taskCanEditHistory,
            canSide: this.taskCanSide,
            manage: (action: string) => this.onManageMessage(this.entry.row, action),
            companion: this.taskIsCompanion,
            reply: () => this.onReplyCompanion(this.entry.row.id),
            link: this.messageLink,
            addLink: (_href: string) => this.onAddLink(this.entry.row.id),
            edit: this.onEditMessage,
            fork: this.onForkMessage,
          })
        }
      }
        .width('100%')
        .borderWidth(this.searchHit === this.entry.row.id || this.questionHit === this.entry.row.id ? 1 : 0)
        .borderColor($r('app.color.muted'))
        .borderRadius(8)
    }
      .width('100%')
      .padding({
        left: 16,
        right: 16,
        top: this.entry.row.workStep || (this.entry.isFirst && !this.hasTopItem)
          ? 0
          : (this.taskIsCompanion && this.entry.row.continued && !this.entry.row.stamp ? 8 : 18),
      })
  }
}
