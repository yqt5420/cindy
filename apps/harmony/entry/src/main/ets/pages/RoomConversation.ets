import { CompanionMessageActions } from './CompanionMessageActions';
import { CompanionAvatar, companionPortraitKey } from './CompanionAvatar';
import { ChatLoadingSkeleton, JumpToBottomButton, IconAction, PillAction } from './Controls';
import { AfterEditorLayout } from './AfterEditorLayout';
import { RoomMentionIdentity, roomMentionIdentity, roomMessageBlocks } from '../services/roomMessageText';
import { RoomMentionPicker, RoomMentionOption } from '../services/roomMentions';
import { MemberListSource } from './MemberListSource';
import { HistorySource } from './HistorySource';
import { MessageScrollPosition } from './MessageScroll';
import { MessageAttachments } from './MessageAttachments';
import { AttachmentSizes } from '../services/messageAttachments';
import { MessageBody } from './TaskContent';
import { animateMotion, floatingButtonTransition, hapticLight, MOTION_FAST_MS } from './Motion';
import { shareMessageImage } from './ShareMessage';
import { Workspace, Companion, Row as Item, GroupProfile, GroupMember, Attachment, MediaInfo, RoomPending, RoomReaction, TrackedMention, TopicReply } from '../services/workspace';

@Component
export struct RoomConversation {
  @StorageProp('messageTypeScale') private messageScale: number = 1;
  @StorageProp('uiTypeScale') private uiScale: number = 1;
  @StorageProp('userBubbleFill') private bubbleFill: string = '';
  @StorageProp('userBubbleBorder') private bubbleBorder: string = '';

  @StorageProp('interfaceLocale') @Watch('membersChanged') private interfaceLocale: string = 'zh-CN';
  workspace?: Workspace;
  @Prop @Watch('roomChanged') buddy: Companion;
  @Prop @Watch('rowsChanged') rows: Item[] = [];
  @Prop @Watch('membersChanged') profile: GroupProfile | undefined = undefined;
  @Prop root: Item | undefined = undefined;
  @Prop @Watch('restorePending') pending: RoomPending | undefined = undefined;
  @Prop more: boolean = false;
  @Prop @Watch('loadingChanged') loading: boolean = false;
  @Prop failed: boolean = false;
  @Prop move: string = '';
  @Prop target: string = '';
  @Prop homeName: string = '';
  @Prop connected: boolean = true;
  sizes?: AttachmentSizes;
  preview: (row: Item, file: MediaInfo, thumbnail: string) => void = () => {};
  openLink: (url: string) => void = () => {};
  @State private text: string = '';
  @State private tracked: TrackedMention[] = [];
  @State private files: Attachment[] = [];
  @State private quote: string = '';
  @State private mentionHeight: number = 0;
  @State private mentionsOpen: boolean = false;
  @State private targets: Item[] = [];
  @State private pickingHost: boolean = false;
  @State private busy: boolean = false;
  @State private loadingOlder: boolean = false;
  @State private error: string = '';
  private active: boolean = true;
  private scroll: Scroller = new Scroller();
  private history: HistorySource = new HistorySource();
  private mentionMembers = new MemberListSource<RoomMentionOption>();
  private picker?: RoomMentionPicker;
  private pickerQuery?: string;
  private displayedOptions?: RoomMentionOption[];
  private input = new TextAreaController();
  @State private shownMember: RoomMentionIdentity | undefined = undefined;
  @State private memberX: number = 0;
  @State private memberY: number = 0;
  private identityRoom: string = '';
  private historyX: number = 0;
  private historyY: number = 0;
  private historyWidth: number = 0;
  private historyHeight: number = 0;
  private inputFocused: boolean = false;
  private selectionStart: number = 0;
  private selectionEnd: number = 0;
  private restoringSend: boolean = false;
  private lastMessage: Item | undefined = undefined;
  @State private historyPosition: MessageScrollPosition = new MessageScrollPosition();
  private scrollScheduled: boolean = false;
  private scrollSmooth: boolean = false;
  private userScrolledHistory: boolean = false;
  @State private listRevealed: boolean = false;
  @State private showSkeleton: boolean = false;
  private skeletonTimer: number = -1;
  private hadVisibleSkeleton: boolean = false;
  private listMounted: boolean = false;
  private revealRevision: number = 0;
  private initialHydrating: boolean = true;
  @State private highlightedId: string = '';
  @State private highlightAlpha: number = 0;
  private highlightTimer: number = -1;
  @State private slowmodeLeftSec: number = 0;
  private slowmodeTimer: number = -1;

  private formatSlowmodeDuration(seconds: number): string {
    const s = Math.max(1, Math.ceil(seconds));
    if (s < 60) return s + 's';
    const mins = Math.floor(s / 60);
    const rem = s % 60;
    return rem > 0 ? `${mins}m ${rem}s` : `${mins}m`;
  }

  private refreshSlowmode(): void {
    const leftMs = this.workspace?.roomSlowmodeRemainingMs() || 0;
    const secs = leftMs > 0 ? Math.ceil(leftMs / 1000) : 0;
    this.slowmodeLeftSec = secs;
    clearTimeout(this.slowmodeTimer);
    this.slowmodeTimer = -1;
    if (secs > 0 && this.active) {
      this.slowmodeTimer = setTimeout(() => {
        this.slowmodeTimer = -1;
        if (this.active) this.refreshSlowmode();
      }, 1000);
    }
  }

  private flashHighlight(id: string): void {
    clearTimeout(this.highlightTimer);
    this.highlightedId = id;
    this.highlightAlpha = 0;
    animateMotion(this.getUIContext(), 180, () => { this.highlightAlpha = 1; });
    this.highlightTimer = setTimeout(() => {
      this.highlightTimer = -1;
      if (!this.active) return;
      animateMotion(this.getUIContext(), 500, () => { this.highlightAlpha = 0; });
      this.highlightTimer = setTimeout(() => {
        this.highlightTimer = -1;
        if (this.active && this.highlightedId === id) this.highlightedId = '';
      }, 520);
    }, 1400);
  }

  private isTopicLockedForMe(): boolean {
    return !!this.root?.locked && !this.profile?.managerRole;
  }

  private syncSkeleton(): void {
    const wantsSkeleton = this.loading && this.rows.length === 0;
    if (!wantsSkeleton) {
      clearTimeout(this.skeletonTimer);
      this.skeletonTimer = -1;
      if (this.showSkeleton) this.showSkeleton = false;
      return;
    }
    if (this.showSkeleton || this.skeletonTimer !== -1) return;
    this.skeletonTimer = setTimeout(() => {
      this.skeletonTimer = -1;
      if (this.active && this.loading && this.rows.length === 0) {
        this.hadVisibleSkeleton = true;
        this.showSkeleton = true;
      }
    }, 140);
  }

  private loadingChanged(): void {
    this.syncSkeleton();
    if (!this.loading) this.initialHydrating = false;
    if (!this.listRevealed && (this.rows.length > 0 || !this.loading)) {
      this.scheduleReveal();
    }
  }

  private scheduleReveal(): void {
    if (!this.listMounted || this.listRevealed) return;
    const rev = ++this.revealRevision;
    if (this.rows.length === 0) {
      this.hadVisibleSkeleton = false;
      this.listRevealed = true;
      return;
    }
    this.getUIContext().postFrameCallback(new AfterEditorLayout(() => {
      if (!this.active || !this.listMounted || rev !== this.revealRevision || this.listRevealed) return;
      if (this.rows.length > 0 && this.historyPosition.following) {
        try { this.scroll.scrollToIndex(this.rows.length, false, ScrollAlign.END); } catch { /* wait next frame */ }
      }
      this.getUIContext().postFrameCallback(new AfterEditorLayout(() => {
        if (!this.active || !this.listMounted || rev !== this.revealRevision || this.listRevealed) return;
        if (this.rows.length > 0 && this.historyPosition.following) {
          try {
            this.scroll.scrollToIndex(this.rows.length, false, ScrollAlign.END);
            if (!this.scroll.isAtEnd()) this.scroll.scrollEdge(Edge.Bottom);
          } catch { /* detached */ }
          this.historyPosition.pin();
        }
        const fade = this.hadVisibleSkeleton;
        this.hadVisibleSkeleton = false;
        if (fade) {
          animateMotion(this.getUIContext(), MOTION_FAST_MS, () => { this.listRevealed = true; });
        } else {
          this.listRevealed = true;
        }
      }));
    }));
  }

  private rowsChanged(): void {
    this.history.replace(this.rows);
    const focus = this.workspace?.takeRoomFocus(this.buddy.key, this.root?.id || '');
    if (focus) {
      this.historyPosition.following = false;
      setTimeout(() => { if (this.active) this.locate(focus); }, 16);
    }
    this.syncSkeleton();
    const last = this.rows[this.rows.length - 1];
    const hadPrevious = !!this.lastMessage;
    const settling = this.initialHydrating || this.loading;
    if (!this.loading) this.initialHydrating = false;
    if (!this.listRevealed && (this.rows.length > 0 || !this.loading)) {
      this.scheduleReveal();
    }
    if (last?.id !== this.lastMessage?.id) {
      this.historyPosition.observeTail(this.lastMessage, this.rows, true);
      if (last && this.historyPosition.following && this.listRevealed) {
        this.scrollSmooth = this.scrollSmooth || (hadPrevious && !settling);
        if (!this.scrollScheduled) {
          this.scrollScheduled = true;
          this.getUIContext().postFrameCallback(new AfterEditorLayout(() => {
            this.scrollScheduled = false;
            const smooth = this.scrollSmooth;
            this.scrollSmooth = false;
            if (!this.active || !this.listMounted || !this.historyPosition.following) return;
            try {
              if (smooth && this.rows.length > 0) this.scroll.scrollToIndex(this.rows.length, true, ScrollAlign.END);
              else if (this.rows.length > 0) {
                this.scroll.scrollToIndex(this.rows.length, false, ScrollAlign.END);
                if (!this.scroll.isAtEnd()) this.scroll.scrollEdge(Edge.Bottom);
              } else {
                this.scroll.scrollEdge(Edge.Bottom);
              }
            } catch { /* detached */ }
          }));
        }
      }
    }
    this.lastMessage = last;
  }
  private remember(): void {
    this.workspace?.saveRoomDraft(this.buddy.key, this.root?.id || '', { text: this.text, tracked: this.tracked, mentionIds: [], files: this.files, quoteId: this.quote });
  }
  private focusInput(): void { this.getUIContext().getFocusController().requestFocus('room-input'); }
  private restorePending(): void {
    if (!this.pending && this.restoringSend) { this.text = ''; this.tracked = []; this.files = []; this.quote = ''; }
    this.restoringSend = !!this.pending?.signature;
    if (this.pending) {
      this.text = this.pending.text; this.tracked = this.pending.tracked || []; this.files = this.pending.files; this.quote = this.pending.quoteId;
    }
    this.refreshMentions();
  }
  private roomChanged(): void {
    if (this.identityRoom !== this.buddy.key) this.shownMember = undefined;
    this.userScrolledHistory = false;
    this.loadingOlder = false;
    this.initialHydrating = true;
    this.historyPosition.reset();
    this.revealRevision++;
    this.hadVisibleSkeleton = false;
    this.listRevealed = this.rows.length === 0 && !this.loading;
    this.syncSkeleton();
  }
  private prefetchOlder(): void {
    if (!this.active || !this.more || this.loading || this.loadingOlder || !this.workspace) return;
    this.loadingOlder = true;
    this.error = '';
    this.workspace.cloudHistory(true)
      .catch((e: Error) => { if (this.active) this.error = e.message; })
      .finally(() => { if (this.active) this.loadingOlder = false; });
  }
  private showMember(id: string, x: number, y: number): void {
    const identity = roomMentionIdentity(this.profile?.members.find((m: GroupMember) => m.id === id), this.interfaceLocale);
    if (!this.active || !identity) return;
    this.memberX = Math.max(1, Math.min(this.historyWidth - 1, x - this.historyX));
    this.memberY = Math.max(1, Math.min(this.historyHeight - 1, y - this.historyY));
    this.identityRoom = this.buddy.key;
    this.shownMember = identity;
  }
  private membersChanged(): void {
    if (this.shownMember) {
      this.shownMember = roomMentionIdentity(this.profile?.members.find((m: GroupMember) => m.key === this.shownMember?.member.key), this.interfaceLocale);
    }
    this.picker = undefined;
    this.pickerQuery = undefined;
    this.refreshMentions();
  }
  private refreshMentions(): void {
    if (!this.inputFocused || this.pending?.signature || !/[@＠]/.test(this.text)) {
      this.mentionsOpen = false; this.pickerQuery = undefined;
      return;
    }
    if (!this.picker) this.picker = new RoomMentionPicker(this.profile, this.interfaceLocale);
    const query = this.picker.query(this.text, this.selectionEnd)?.query;
    if (query === undefined) { this.mentionsOpen = false; this.pickerQuery = undefined; return; }
    if (query === this.pickerQuery) return;
    this.pickerQuery = query;
    const options = this.picker.options(query);
    this.mentionsOpen = options.length > 0;
    if (!this.mentionsOpen || this.displayedOptions === options) return;
    this.displayedOptions = options;
    this.mentionMembers.replace(options);
    const divider = options.length < 5 && options.some((row: RoomMentionOption) => row.divider);
    this.mentionHeight = Math.min(220, options.length * 44 + (divider ? 17 : 0));
  }
  private inputChanged(value: string): void {
    if (value === this.text) return;
    this.tracked = this.workspace!.roomEditedMentions(this.text, value, this.tracked, this.selectionStart, this.selectionEnd);
    this.selectionEnd = Math.max(0, Math.min(value.length, this.selectionEnd + value.length - this.text.length));
    this.selectionStart = this.selectionEnd;
    this.text = value;
    this.refreshMentions();
    this.remember();
  }
  aboutToAppear(): void {
    this.active = true;
    this.initialHydrating = this.loading || this.rows.length === 0;
    this.listRevealed = this.rows.length === 0 && !this.loading;
    this.membersChanged();
    this.restorePending();
    this.rowsChanged();
    this.refreshSlowmode();
  }
  aboutToDisappear(): void {
    this.active = false;
    this.listMounted = false;
    this.shownMember = undefined;
    clearTimeout(this.skeletonTimer);
    this.skeletonTimer = -1;
    clearTimeout(this.highlightTimer);
    this.highlightTimer = -1;
    clearTimeout(this.slowmodeTimer);
    this.slowmodeTimer = -1;
  }
  private async run(action: () => Promise<void>): Promise<void> {
    if (this.busy) return;
    this.busy = true; this.error = '';
    try { await action(); } catch (e) { if (this.active) this.error = (e as Error).message; }
    finally { if (this.active) this.busy = false; }
  }
  private taskState(state: string): ResourceStr {
    switch (state) {
      case 'started': return $r('app.string.room_task_started');
      case 'waiting': return $r('app.string.room_task_waiting');
      case 'completed': return $r('app.string.room_task_completed');
      case 'failed': return $r('app.string.room_task_failed');
      case 'cancelled': return $r('app.string.room_task_cancelled');
      case 'timed-out': return $r('app.string.room_task_timeout');
      default: return state;
    }
  }
  private bubblePadding(row: Item): Padding | number {
    if (row.role !== 'user') return 0;
    if (!this.buddy.group) return 10;
    const compact = !row.quote && row.title.length <= 140 && !row.title.includes('\n');
    return { left: 12, right: 12, top: compact ? 8 : 12, bottom: compact ? 8 : 12 };
  }
  private replyFaces(reply: TopicReply): GroupMember[] {
    const member = this.profile?.members.find((m: GroupMember) => m.id === reply.authorId);
    return member ? [member] : [];
  }
  private member(row: Item): Companion {
    return this.buddy.group ? this.profile?.members.find((m: GroupMember) => m.id === row.authorId) ||
      { key: row.authorId || row.id, id: row.authorId || '', host: this.buddy.host, title: row.author || '', avatar: row.author?.slice(0, 1) || '·' } : this.buddy;
  }
  private locate(id: string): void {
    const index = this.rows.findIndex((r: Item) => r.id === id);
    if (index >= 0) {
      this.historyPosition.following = false;
      this.scroll.scrollToIndex(index + 1, true, ScrollAlign.CENTER);
      this.flashHighlight(id);
    }
    else this.getUIContext().getPromptAction().showToast({ message: $r('app.string.room_quote_outside') });
  }
  private async pick(kind: string): Promise<void> {
    await this.workspace!.pickRoomFiles(kind, this.files, (file: Attachment) => {
      if (this.active) { this.files = [...this.files, file]; this.remember(); }
    });
  }
  private mention(row: RoomMentionOption): void {
    const next = this.picker?.pick(this.text, this.selectionEnd, row, this.tracked);
    if (!next) return;
    this.text = next.text; this.tracked = next.tracked;
    this.selectionStart = next.caret; this.selectionEnd = next.caret;
    this.refreshMentions();
    this.remember(); this.focusInput();
    this.getUIContext().postFrameCallback(new AfterEditorLayout(() => {
      if (this.active && this.inputFocused && this.text === next.text) this.input.caretPosition(next.caret);
    }));
  }
  private async send(): Promise<void> {
    if (this.slowmodeLeftSec > 0 || this.isTopicLockedForMe()) return;
    const mentions = this.pending?.signature ? this.pending.mentionIds : this.workspace!.roomMentionIds(this.text, this.tracked);
    hapticLight();
    try {
      await this.workspace!.sendRoom(this.text, mentions, this.files, this.quote);
    } finally {
      if (this.active) this.refreshSlowmode();
    }
    if (this.active) { this.text = ''; this.tracked = []; this.files = []; this.quote = ''; this.refreshMentions(); this.remember(); this.historyPosition.pin(); this.scroll.scrollEdge(Edge.Bottom); }
  }
  private async chooseTarget(): Promise<void> {
    const devices = await this.workspace!.roomTargets();
    if (this.active) { this.targets = devices; this.pickingHost = true; }
  }
  private confirmMove(host: Item): void {
    this.pickingHost = false;
    this.getUIContext().showAlertDialog({ message: $r('app.string.room_move_confirm', host.title),
      primaryButton: { value: $r('app.string.cancel'), action: () => {} },
      secondaryButton: { value: $r('app.string.room_move'), action: () => this.run(() => this.workspace!.moveRoom(host.id, false)) } });
  }
  @Builder
  hostSheet() {
    Column() {
      Text($r('app.string.room_move')).fontSize(18 * this.uiScale).fontColor($r('app.color.ink')).padding(12)
      if (!this.targets.length) { Text($r('app.string.room_no_hosts')).fontSize(16 * this.uiScale).fontColor($r('app.color.muted')).padding(12) }
      List() {
        ForEach(this.targets, (host: Item) => {
          ListItem() { Button(host.title).fontSize(16 * this.uiScale).width('100%').fontColor($r('app.color.ink')).backgroundColor(Color.Transparent).onClick(() => this.confirmMove(host)) }
        }, (host: Item) => host.id)
      }.layoutWeight(1)
    }.width('100%').height('100%').padding(16)
  }
  @Builder
  rowMenu(row: Item) {
    Menu() {
      if (this.profile?.writable && !this.buddy.host) {
        ForEach(['👍','❤️','🎉','👀'], (emoji: string) => {
          MenuItem({ content: emoji }).onClick(() => this.run(() => this.workspace!.reactToRoomMessage(row.id,emoji,!row.reactions?.some((r:RoomReaction) => r.emoji === emoji && r.me))))
        })
      }
      if (row.createdAt && Number.isFinite(Date.parse(row.createdAt))) {
        MenuItem({ content: new Date(row.createdAt).toLocaleString(this.interfaceLocale) }).id('room-message-time').enabled(false)
      }
      if (!this.root && !this.buddy.host) {
        MenuItem({ content: row.replyCount ? $r('app.string.room_topic_open') : $r('app.string.room_topic_create') }).id('room-topic').onClick(() => this.run(() => this.workspace!.openRoomThread(row.id)))
      }
      if (!this.root && !this.buddy.host && this.profile?.supportsTopicLock && this.profile?.managerRole) {
        MenuItem({ content: row.locked ? $r('app.string.group_topic_unlock') : $r('app.string.group_topic_lock') })
          .id('room-topic-lock')
          .onClick(() => this.run(() => this.workspace!.lockRoomTopic(row.id, !row.locked)))
      }
      if (!this.buddy.host) {
        MenuItem({ content: $r('app.string.room_share_image') }).id('room-share-image').onClick(() => this.run(() => shareMessageImage(this.getUIContext(), 'room-body-' + row.id)))
      }
    }
  }
  @Builder
  identityCard() {
    if (this.shownMember) {
      Row({ space: 12 }) {
        CompanionAvatar({ row: this.shownMember.member, portraitSize: 40, load: (m: Companion, visible: () => boolean) => this.workspace!.companionAvatar(m, visible) })
        Column({ space: 4 }) {
          Row({ space: 6 }) {
            Text(this.shownMember.name).fontSize(16 * this.uiScale).fontWeight(FontWeight.Medium).fontColor($r('app.color.ink')).flexShrink(1)
            if (this.shownMember.external) {
              Text(this.shownMember.external).fontSize(12 * this.uiScale).fontColor($r('app.color.muted')).padding({ left: 4, right: 4 }).backgroundColor($r('app.color.chip')).borderRadius(4)
            }
          }
          if (this.shownMember.displayName) { Text(this.shownMember.displayName).fontSize(13 * this.uiScale).fontColor($r('app.color.muted')) }
          if (this.shownMember.orgDetail) { Text(this.shownMember.orgDetail).fontSize(13 * this.uiScale).fontColor($r('app.color.muted')) }
          if (this.shownMember.caption) { Text(this.shownMember.caption).fontSize(13 * this.uiScale).fontColor($r('app.color.muted')) }
        }.alignItems(HorizontalAlign.Start).layoutWeight(1)
      }.id('room-mention-identity').width(Math.min(280, this.historyWidth - 32)).padding(16)
    }
  }
  @Builder
  quoted(row: Item) {
      if (row.quote) {
        Text([row.quote.authorName, row.quote.excerpt].filter((s: string) => !!s).join(' · ')).maxLines(2)
          .fontSize(14 * this.messageScale).padding({ left: 8 }).borderWidth({ left: 2 }).borderColor($r('app.color.line')).fontColor($r('app.color.muted'))
          .onClick(() => this.locate(row.quote?.messageId || ''))
      }
  }
  @Builder
  body(row: Item) {
    Column({ space: 6 }) {
      if (row.role !== 'user' && !row.continued) {
        Row({ space: 8 }) {
          ForEach([this.member(row)], (m: Companion) => {
            CompanionAvatar({ row: m, portraitSize: 22, load: (c: Companion, v: () => boolean) => this.workspace!.companionAvatar(c, v) })
          }, (m: Companion) => companionPortraitKey(m))
          if (this.buddy.group ? (row.author || this.member(row).title) : this.buddy.title) {
            Text(this.buddy.group ? (row.author || this.member(row).title) : this.buddy.title)
              .fontSize(13 * this.uiScale)
              .lineHeight(18 * this.uiScale)
              .fontWeight(FontWeight.Medium)
              .fontColor($r('app.color.muted'))
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .flexShrink(1)
          }
        }.width('100%').alignItems(VerticalAlign.Center)
      }
      if (row.role !== 'user') { this.quoted(row) }
      if (row.media?.length) {
        MessageAttachments({ row: row, room: true, sizes: this.sizes, linked: this.connected,
          identify: !this.buddy.host, load: (f: MediaInfo, visible: () => boolean, refresh: boolean) => this.workspace!.roomThumbnail(row.id, f.id || f.path || '', visible, refresh),
          open: (f: MediaInfo, thumbnail: string) => this.preview(row, f, thumbnail) })
      }
      if (row.title?.trim() || row.taskCard || (row.role === 'user' && row.quote)) {
        Column({ space: 5 }) {
          if (row.role === 'user') { this.quoted(row) }
          if (row.title) {
            MessageBody({ value: row.title, fitContent: row.role === 'user', groupBody: !!this.buddy.group,
              messageKey: row.id, linked: this.connected, sizes: this.sizes,
              prepared: this.buddy.group ? roomMessageBlocks(row, this.profile?.members, !this.buddy.host) : undefined,
              images: {
                load: async (f: MediaInfo): Promise<string> => (f.path && /^https:\/\//i.test(f.path) ? f.path : ''),
                open: (f: MediaInfo, thumbnail: string) => this.preview(row, f, thumbnail),
              },
              onMember: (id: string, x: number, y: number) => this.showMember(id, x, y), openLink: this.openLink })
          }
          if (row.taskCard) {
            Column({ space: 4 }) {
              Text(row.taskCard.title).fontSize(16 * this.messageScale).fontWeight(FontWeight.Medium).fontColor($r('app.color.ink'))
              Text(this.taskState(row.taskCard.state)).fontSize(13 * this.uiScale).fontColor($r('app.color.muted'))
              if (row.taskCard.summary) { Text(row.taskCard.summary).fontSize(14 * this.messageScale).fontColor($r('app.color.ink')) }
            }.alignItems(HorizontalAlign.Start).padding(12).backgroundColor($r('app.color.chip')).borderRadius(12)
          }
        }.alignItems(HorizontalAlign.Start).padding(this.bubblePadding(row))
          .backgroundColor(row.role === 'user' ? (this.bubbleFill || $r('app.color.user_bubble_surface')) : $r('app.color.canvas'))
          .borderWidth(row.role === 'user' ? 0.5 : 0).borderColor(this.bubbleBorder || $r('app.color.user_bubble_rim')).borderRadius(18)
      }
    }.margin({ bottom: this.buddy.group && row.interactive ? 4 : 0 })
      .id('room-body-' + row.id).width('100%').alignItems(row.role === 'user' ? HorizontalAlign.End : HorizontalAlign.Start)
  }
  @Builder
  message(row: Item) {
    Column() {
      if (row.stamp) { Text(row.stamp).id('room-time-group').fontSize(12 * this.uiScale).fontColor($r('app.color.muted')).padding(8) }
      Row() {
        Column() {
          this.body(row)
          if (this.buddy.group && row.interactive) {
            if (row.reactions?.length) {
              Flex({wrap:FlexWrap.Wrap}) {
                ForEach(row.reactions, (reaction: RoomReaction) => {
                  Button(reaction.emoji+' '+reaction.count).enabled(!!this.profile?.writable && !this.buddy.host)
                    .backgroundColor(reaction.me ? $r('app.color.action') : $r('app.color.chip'))
                    .fontColor(reaction.me ? $r('app.color.on_action') : $r('app.color.ink'))
                    .onClick(() => this.run(() => this.workspace!.reactToRoomMessage(row.id,reaction.emoji,!reaction.me)))
                }, (reaction: RoomReaction) => reaction.emoji)
              }
            }
            if (row.replyCount && !this.root && !this.buddy.host) {
              if (row.topicReplies) {
                Column({ space: 6 }) {
                  Text($r('app.string.room_replies', row.replyCount)).fontSize(14 * this.uiScale).fontWeight(FontWeight.Medium).fontColor($r('app.color.muted'))
                  ForEach(row.topicReplies, (reply: TopicReply) => {
                    Row({ space: 6 }) {
                      ForEach(this.replyFaces(reply), (m: GroupMember) => {
                        CompanionAvatar({ row: m, portraitSize: 18, load: (c: Companion, v: () => boolean) => this.workspace!.companionAvatar(c, v, true) })
                      }, (m: GroupMember) => companionPortraitKey(m))
                      if (reply.author) {
                        Text(reply.author).fontSize(14 * this.messageScale).fontWeight(FontWeight.Bold).fontColor($r('app.color.ink'))
                          .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis }).constraintSize({ maxWidth: '40%' })
                      }
                      Text(reply.text).fontSize(14 * this.messageScale).fontColor($r('app.color.ink'))
                        .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis }).layoutWeight(1)
                      if (reply.time) {
                        Text(reply.time).fontSize(12 * this.uiScale).fontColor($r('app.color.faint')).maxLines(1).flexShrink(0)
                          .constraintSize({ maxWidth: '30%' }).textOverflow({ overflow: TextOverflow.Ellipsis })
                      }
                    }.width('100%')
                  }, (reply: TopicReply) => [reply.id, reply.authorId, reply.author, reply.text, reply.time].join(':'))
                }.id('room-topic-' + row.id).width('100%').alignItems(HorizontalAlign.Start).padding(10)
                  .backgroundColor($r('app.color.chip')).borderRadius(12).accessibilityGroup(true)
                  .onClick(() => this.run(() => this.workspace!.openRoomThread(row.id)))
              } else {
                Button($r('app.string.room_replies', row.replyCount)).fontSize(16 * this.uiScale).height(44).fontColor($r('app.color.muted')).backgroundColor(Color.Transparent)
                  .onClick(() => this.run(() => this.workspace!.openRoomThread(row.id)))
              }
            }
            CompanionMessageActions({ group: true, own: row.role === 'user', text: row.title, messageId: row.id,
              showReply: !this.buddy.host && !this.root, replyEnabled: !!this.profile?.writable && !this.pending?.signature,
              showMore: !this.buddy.host || !!row.createdAt, reply: () => { this.quote = row.id; this.remember(); this.focusInput(); } }) {
              this.rowMenu(row)
            }
          }
        }.layoutWeight(row.role === 'user' ? 0 : 1).width(row.role === 'user' ? '86%' : undefined).alignItems(row.role === 'user' ? HorizontalAlign.End : HorizontalAlign.Start)
      }.width('100%').justifyContent(row.role === 'user' ? FlexAlign.End : FlexAlign.Start).alignItems(VerticalAlign.Top)
    }.width('100%').padding({ left: 16, right: 16, top: 2, bottom: 2 })
      .borderRadius(14)
      .backgroundColor(this.highlightedId === row.id ? $r('app.color.chip') : Color.Transparent)
      .opacity(this.highlightedId === row.id ? (0.84 + 0.16 * this.highlightAlpha) : 1)
  }
  @Builder
  attachments() {
    Menu() {
      MenuItem({ content: $r('app.string.session_camera') }).onClick(() => this.run(() => this.pick('camera')))
      MenuItem({ content: $r('app.string.album') }).onClick(() => this.run(() => this.pick('image')))
      MenuItem({ content: $r('app.string.file') }).onClick(() => this.run(() => this.pick('file')))
    }
  }
  @Builder
  mentionOption(option: RoomMentionOption) {
    Column() {
      if (option.divider) {
        Divider().strokeWidth(0.5).color($r('app.color.line')).margin({ left: 12, right: 12, top: 8, bottom: 8 })
      }
      Button({ type: ButtonType.Normal }) {
        Row({ space: 8 }) {
          if (option.member) {
            CompanionAvatar({ row: option.member, portraitSize: 24,
              load: (m: Companion, visible: () => boolean) => this.workspace!.companionAvatar(m, visible) })
          } else {
            Stack() { SymbolGlyph($r('sys.symbol.person_2')).fontSize(16).fontColor([$r('app.color.muted')]) }
              .width(24).height(24).borderRadius(12).backgroundColor($r('app.color.chip'))
          }
          Text(option.label).fontSize(14 * this.uiScale).fontWeight(FontWeight.Medium).fontColor($r('app.color.ink'))
            .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis }).layoutWeight(1)
          if (option.hint) {
            Text(option.hint).fontSize(12 * this.uiScale).fontColor($r('app.color.muted')).maxLines(1)
          }
        }.width('100%').padding({ left: 12, right: 12 })
      }.width('100%').height(44).padding(0).borderRadius(0).backgroundColor(Color.Transparent)
        .id('room-mention-opt-' + option.id).accessibilityText(option.hint ? option.label + ', ' + option.hint : option.label)
        .focusOnTouch(false).onClick(() => this.mention(option))
    }.width('100%')
  }
  @Builder
  mentionMenu() {
    Column() {
      List() {
        LazyForEach(this.mentionMembers, (option: RoomMentionOption) => {
          ListItem() { this.mentionOption(option) }
        }, (option: RoomMentionOption) => JSON.stringify([option.id, option.label, option.hint, option.divider,
          option.member ? companionPortraitKey(option.member) : '']))
      }.width('100%').height(this.mentionHeight).scrollBar(BarState.Auto)
    }.id('room-mention-menu').width('100%').padding({ top: 4, bottom: 4 })
      .backgroundColor($r('app.color.panel')).border({ width: 0.5, color: $r('app.color.line'), radius: 16 }).clip(true)
      .visibility(this.mentionsOpen ? Visibility.Visible : Visibility.None)
  }
  @Builder
  composer() {
    Column({ space: 4 }) {
      if (this.pending?.signature) { Text($r('app.string.room_send_uncertain')).fontSize(14 * this.uiScale).fontColor($r('app.color.muted')) }
      if (this.slowmodeLeftSec > 0) {
        Text(!this.root && this.profile?.chatMode === 'topic'
          ? $r('app.string.group_slowmode_topic_cooldown', this.formatSlowmodeDuration(this.slowmodeLeftSec))
          : $r('app.string.group_slowmode_cooldown', this.formatSlowmodeDuration(this.slowmodeLeftSec)))
          .id('room-slowmode-cooldown')
          .fontSize(12.5 * this.uiScale)
          .fontColor($r('app.color.muted'))
          .padding({ left: 6, right: 6, top: 2, bottom: 2 })
      }
      if (this.mentionHeight > 0) { this.mentionMenu() }
      if (this.quote) {
        Button('↩  ' + (this.rows.find((r: Item) => r.id === this.quote)?.title || '') + '  ×').fontSize(16 * this.messageScale).enabled(!this.pending?.signature).width('100%').height(40)
          .fontColor($r('app.color.ink')).backgroundColor($r('app.color.chip')).onClick(() => { this.quote = ''; this.remember(); })
      }
      ForEach(this.files, (f: Attachment) => {
        Button(f.name + '  ×').fontSize(16 * this.uiScale).enabled(!this.pending?.signature).height(36).onClick(() => { this.files = this.files.filter((v: Attachment) => v.id !== f.id); this.remember(); })
      }, (f: Attachment) => f.id)
      Stack({ alignContent: Alignment.Top }) {
        Row({ space: 6 }) {
          if (this.profile?.attachments && this.files.length < 20) {
            Button({ type: ButtonType.Circle }) {
              SymbolGlyph($r('sys.symbol.plus')).fontSize(17).fontColor([$r('app.color.muted')])
            }
              .enabled(!this.pending?.signature).id('room-picker').width(36).height(36).padding(0)
              .responseRegion({ x: -4, y: -4, width: 44, height: 44 })
              .backgroundColor($r('app.color.glass_inner_chip'))
              .accessibilityText($r('app.string.add_file')).bindMenu(this.attachments)
          }
          TextArea({ text: this.text, placeholder: $r('app.string.message'), controller: this.input })
            .fontSize(16 * this.messageScale).enabled(!this.pending?.signature).id('room-input').layoutWeight(1).maxLines(5)
            .fontColor($r('app.color.ink')).backgroundColor(Color.Transparent)
            .onFocus(() => { this.inputFocused = true; this.refreshMentions(); })
            .onBlur(() => { this.inputFocused = false; this.refreshMentions(); })
            .onTextSelectionChange((start: number, end: number) => {
              this.selectionStart = start; this.selectionEnd = end; this.refreshMentions();
            })
            .onChange((value: string) => this.inputChanged(value))
          Button({ type: ButtonType.Circle }) {
            SymbolGlyph($r('sys.symbol.arrow_up')).fontSize(17).fontWeight(FontWeight.Medium)
              .fontColor([this.connected && this.slowmodeLeftSec === 0 && (!!this.text.trim() || this.files.length > 0) ? $r('app.color.on_action') : $r('app.color.muted')])
          }
            .id('room-send').width(36).height(36).padding(0)
            .responseRegion({ x: -4, y: -4, width: 44, height: 44 })
            .backgroundColor(this.connected && this.slowmodeLeftSec === 0 && (!!this.text.trim() || this.files.length > 0) ? $r('app.color.action') : $r('app.color.glass_inner_chip'))
            .accessibilityText($r('app.string.send'))
            .enabled(this.connected && this.slowmodeLeftSec === 0 && (!!this.text.trim() || this.files.length > 0))
            .onClick(() => this.run(() => this.send()))
        }.width('100%').constraintSize({ minHeight: 54 }).padding({ left: 9, right: 9, top: 6, bottom: 6 }).alignItems(VerticalAlign.Center)
          .backdropBlur(32)
          .backgroundColor($r('app.color.glass_surface_strong'))
          .borderRadius(28)
          .borderWidth(0.75)
          .borderColor($r('app.color.glass_rim'))
          .shadow({ radius: 14, color: $r('app.color.glass_shadow'), offsetY: 4 })
      }.width('100%')
    }.enabled(!this.busy).padding({ left: 14, right: 14, bottom: 6 }).width('100%')
  }
  build() {
    Stack() {
      Column({ space: 4 }) {
      if (!this.buddy.group) {
        Row({ space: 6 }) {
          Text(this.move === 'waiting' ? $r('app.string.room_wait') : this.move === 'timeout' ? $r('app.string.room_timeout') : this.homeName ? $r('app.string.room_offline', this.homeName) : $r('app.string.room_home_offline'))
            .fontColor($r('app.color.muted')).fontSize(14 * this.uiScale).layoutWeight(1)
          if (this.move !== 'waiting') {
            PillAction({ label: this.move === 'timeout' ? $r('app.string.room_retry') : $r('app.string.room_move'), available: !this.busy,
              onTap: () => this.run(() => this.move === 'timeout' ? this.workspace!.moveRoom(this.target, true) : this.chooseTarget()) })
          }
        }.padding({ left: 16, right: 12, top: 62 }).width('100%')
      }
      Stack({ alignContent: Alignment.BottomEnd }) {
        List({ space: 10, scroller: this.scroll, initialIndex: this.rows.length }) {
          ListItem() {
            Column() {
              if (this.root) { this.body(this.root) }
              if (this.more || this.loadingOlder) {
                Row() {
                  if (this.loadingOlder) {
                    LoadingProgress().width(20).height(20).color($r('app.color.muted'))
                  } else {
                    PillAction({ label: $r('app.string.older'), available: !this.loading, onTap: () => this.prefetchOlder() })
                  }
                }.width('100%').height(44).justifyContent(FlexAlign.Center).alignItems(VerticalAlign.Center)
              }
            }
          }
          LazyForEach(this.history, (r: Item) => { ListItem() { this.message(r) }
            .onVisibleAreaChange([0.5], (visible:boolean, ratio:number) => {
              if (this.active && visible && ratio >= 0.5) this.workspace?.seenCompanionMessage(r.id, this.buddy.key, this.root?.id || '');
            }) }, (r: Item) => this.history.key(r))
        }.id('companion-history').width('100%').height('100%').cachedCount(5).edgeEffect(EdgeEffect.Spring).contentStartOffset(64).contentEndOffset(14).maintainVisibleContentPosition(true)
          .linearGradientBlur(32, { fractionStops: [[1, 0], [0.85, 0.06], [0, 0.12], [0, 1]], direction: GradientDirection.Bottom })
          .opacity(this.listRevealed || this.rows.length === 0 ? 1 : 0)
          .onAppear(() => {
            this.listMounted = true;
            if (!this.listRevealed && (this.rows.length > 0 || !this.loading)) this.scheduleReveal();
          })
          .onDisAppear(() => { this.listMounted = false; })
          .onAreaChange((_old: Area, area: Area) => {
            this.historyPosition.resize(this.scroll, this.rows.length, Number(area.height), true);
          })
          .onScrollIndex((start: number) => {
            if (start <= 2 && this.userScrolledHistory && this.listRevealed && this.more && !this.loading && !this.loadingOlder) {
              this.prefetchOlder();
            }
          })
          .onWillScroll((_offset: number, _state: ScrollState, source: ScrollSource) => {
            if (source === ScrollSource.DRAG || source === ScrollSource.FLING) this.userScrolledHistory = true;
            this.historyPosition.beforeScroll(source);
          })
          .onDidScroll((delta: number) => { this.historyPosition.measure(this.scroll, this.rows.length, delta, true); })
          .onReachEnd(() => { this.historyPosition.pin(); })
        if (this.showSkeleton && this.loading && !this.rows.length) {
          ChatLoadingSkeleton()
        }
        if (this.buddy.group) {
          Blank().width(1).height(1).position({ x: this.memberX, y: this.memberY }).hitTestBehavior(HitTestMode.None)
            .bindPopup(!!this.shownMember, { builder: this.identityCard(), enableArrow: false, autoCancel: true, popupColor: $r('app.color.panel'),
              onStateChange: (state: PopupStateChangeParam) => { if (!state.isVisible) this.shownMember = undefined; } })
        }
        if (this.historyPosition.away || this.historyPosition.unread) {
          JumpToBottomButton({ unread: this.historyPosition.unread, controlId: 'room-jump-to-bottom',
            onTap: () => { this.historyPosition.jump(this.scroll, this.rows.length); } })
            .transition(floatingButtonTransition())
        }
      }.width('100%').layoutWeight(1)
        .onAreaChange((_old: Area, area: Area) => {
          if (this.shownMember && (this.historyWidth !== Number(area.width) || this.historyHeight !== Number(area.height))) this.shownMember = undefined;
          this.historyX = Number(area.globalPosition.x); this.historyY = Number(area.globalPosition.y);
          this.historyWidth = Number(area.width); this.historyHeight = Number(area.height);
        })
      if (this.loading && !this.loadingOlder && this.rows.length) { LoadingProgress().width(20).height(20).color($r('app.color.muted')) }
      else if (!this.loading && !this.failed && !this.rows.length) { Text($r('app.string.companion_empty')).fontSize(16 * this.uiScale).fontColor($r('app.color.muted')) }
      if (this.failed) { PillAction({ label: $r('app.string.companion_history_retry'), onTap: () => this.run(() => this.workspace!.cloudHistory(false)) }) }
      if (this.error) { Text(this.error).fontSize(14 * this.uiScale).fontColor($r('app.color.muted')).padding(8) }
      if (this.buddy.group && this.profile?.writable && !this.isTopicLockedForMe()) { this.composer() }
      else if (this.buddy.group && this.isTopicLockedForMe()) {
        Text($r('app.string.group_topic_locked_notice')).id('room-topic-locked-notice').fontSize(13 * this.uiScale).fontColor($r('app.color.muted')).padding(12)
      }
      else { Text(this.buddy.group ? $r('app.string.group_readonly') : $r('app.string.companion_readonly')).id('companion-readonly').fontSize(13 * this.uiScale).fontColor($r('app.color.muted')).padding(12) }
    }.width('100%').height('100%')
    }.width('100%').height('100%').backgroundColor($r('app.color.canvas'))
      .bindSheet(this.pickingHost, this.hostSheet(), { height: SheetSize.MEDIUM, showClose: true, radius: { topLeft: 24, topRight: 24, bottomLeft: 0, bottomRight: 0 }, onDisappear: () => { this.pickingHost = false; } })
  }
}
