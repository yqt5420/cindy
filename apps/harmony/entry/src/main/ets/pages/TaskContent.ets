import util from '@ohos.util';
import { BotStartedTaskItem, CompanionTaskInfo, MemoryReceiptItem, Row as Item, Card, FollowUpAnswer, MediaInfo, WorkLine, CallLine, CallTranscript } from '../services/workspace';
import { ClickableMessageText } from './ClickableMessageText';
import { MessageActionGlyph } from './CompanionMessageActions';
import { MessageAttachment, MessageAttachments } from './MessageAttachments';
import { AttachmentSizes } from '../services/messageAttachments';
import { RunMetrics } from '../services/workspace';
import { runMetricsText } from '../services/taskComposerInfo';
import { pasteboard } from '@kit.BasicServicesKit';
import { DisclosureChevron, PillAction } from './Controls';

import { RoomStyledText } from './RoomStyledText';
import { AnswerBlock } from './AnswerBlock';
import { AnswerFormula } from './AnswerFormula';
import { TaskTodoCard } from './TaskTodoCard';
import { TaskQuestionHistory } from './TaskQuestionHistory';
import { TaskWorkActivity } from './TaskWorkActivity';
import { AnswerImageActions, TaskAnswerCards } from '../services/richCards';
import { managementText } from '../services/homeManagement';
import { workElapsed, messageBlocks, messageSpans, MessageBlock, MessageOrigin, MessageSpan, CodeToken, redactErrorDetails, userMessageCollapseInfo, UserMessageCollapseInfo } from '../services/taskModel';
import { subscribeSecondClock } from '../services/sharedClock';
import { animateMotion, disclosureTransition, hapticLight, MOTION_BASE_MS } from './Motion';

@Component
struct SvgFenceCard {
  @StorageProp('messageTypeScale') private messageScale: number = 1;
  @StorageProp('uiTypeScale') private uiScale: number = 1;
  @Prop svg: string = '';
  @Prop rawText: string = '';
  @Prop aspect: number = 1.6;
  @Prop tokens: CodeToken[] = [];
  onCopy: (text: string) => void = () => {};
  @State private showSource: boolean = false;
  @State private renderFailed: boolean = false;

  private svgDataUri(): string {
    try {
      const encoded = new util.Base64Helper().encodeToStringSync(new util.TextEncoder().encodeInto(this.svg));
      return 'data:image/svg+xml;base64,' + encoded;
    } catch {
      return '';
    }
  }

  private syntaxColor(kind: string): Resource {
    if (kind === 'comment') return $r('app.color.syntax_comment');
    if (kind === 'string') return $r('app.color.syntax_string');
    if (kind === 'keyword') return $r('app.color.syntax_keyword');
    if (kind === 'number') return $r('app.color.syntax_number');
    if (kind === 'function') return $r('app.color.syntax_function');
    if (kind === 'property') return $r('app.color.syntax_property');
    return $r('app.color.ink');
  }

  build() {
    Column() {
      Row({ space: 4 }) {
        Text('svg')
          .fontSize(12 * this.uiScale)
          .fontColor($r('app.color.faint'))
          .fontFamily('monospace')
          .maxLines(1)
        Blank()
        Button(this.showSource || this.renderFailed ? $r('app.string.svg_preview') : $r('app.string.svg_source'), { type: ButtonType.Normal })
          .height(32)
          .padding({ left: 10, right: 10 })
          .fontSize(12 * this.uiScale)
          .fontColor($r('app.color.muted'))
          .backgroundColor(Color.Transparent)
          .onClick(() => {
            if (this.renderFailed) {
              this.renderFailed = false;
              this.showSource = false;
            } else {
              this.showSource = !this.showSource;
            }
          })
        Button($r('app.string.copy_code'), { type: ButtonType.Normal })
          .height(32)
          .padding({ left: 10, right: 10 })
          .fontSize(12 * this.uiScale)
          .fontColor($r('app.color.muted'))
          .backgroundColor(Color.Transparent)
          .onClick(() => this.onCopy(this.rawText))
      }
        .width('100%')
        .height(32)
        .padding({ left: 12, right: 4 })
        .alignItems(VerticalAlign.Center)
        .borderWidth({ bottom: 0.5 })
        .borderColor($r('app.color.line'))

      if (!this.showSource && !this.renderFailed && this.svgDataUri()) {
        Column() {
          Image(this.svgDataUri())
            .width('100%')
            .aspectRatio(this.aspect || 1.6)
            .constraintSize({ maxHeight: 360 })
            .objectFit(ImageFit.Contain)
            .onError(() => { this.renderFailed = true; })
        }
          .width('100%')
          .padding(12)
          .backgroundColor($r('app.color.panel'))
      } else {
        if (this.renderFailed) {
          Text($r('app.string.svg_render_failed'))
            .fontSize(12 * this.uiScale)
            .fontColor($r('app.color.muted'))
            .padding({ left: 12, right: 12, top: 8 })
            .width('100%')
        }
        Scroll() {
          Row() {
            Text() {
              ForEach(this.tokens && this.tokens.length ? this.tokens : [{ text: this.rawText, kind: 'plain' }], (t: CodeToken) => {
                Span(t.text).fontColor(this.syntaxColor(t.kind))
              }, (t: CodeToken, ti: number) => ti.toString() + ':' + t.kind + ':' + t.text.length.toString())
            }
              .fontFamily('monospace')
              .fontSize(13.5 * this.messageScale)
              .lineHeight(20 * this.messageScale)
              .padding({ left: 12, right: 12, top: 10, bottom: 10 })
              .wordBreak(WordBreak.NORMAL)
              .copyOption(CopyOptions.LocalDevice)
          }.constraintSize({ minWidth: '100%' }).alignItems(VerticalAlign.Top)
        }
          .width('100%')
          .align(Alignment.TopStart)
          .scrollable(ScrollDirection.Horizontal)
          .scrollBar(BarState.Auto)
          .edgeEffect(EdgeEffect.Spring)
      }
    }
      .id('svg-fence-card')
      .width('100%')
      .backgroundColor($r('app.color.chat_code_surface'))
      .borderRadius(12)
      .borderWidth(0.5)
      .borderColor($r('app.color.line'))
      .clip(true)
  }
}

@Component
export struct MessageBody {
  @StorageProp('messageTypeScale') private messageScale: number = 1;
  @StorageProp('uiTypeScale') private uiScale: number = 1;
  @StorageProp('displayMode') @Watch('refreshTheme') private appearance: string = 'system';
  @Prop @Watch('refreshBlocks') value: string = '';
  @State private blocks: MessageBlock[] = [];
  @State private inkHex: string = '#0f0f0f';
  @State private tableViewportWidth: number = 0;
  @Prop fitContent: boolean = false;
  @Prop groupBody: boolean = false;
  @Prop prepared: MessageBlock[] | undefined = undefined;
  onMember: (id: string, x: number, y: number) => void = () => {};
  @Prop @Watch('refreshBlocks') messageKey:string = '';
  cards?:TaskAnswerCards;
  images?:AnswerImageActions;
  sizes?: AttachmentSizes;
  @Prop linked:boolean = false;
  @Prop @Watch('refreshBlocks') files: boolean = false;
  @Prop @Watch('refreshBlocks') workdir: string = '';
  @Prop @Watch('refreshBlocks') remoteHostId: string = '';
  @Prop @Watch('refreshBlocks') taskId: string = '';
  @Prop @Watch('refreshBlocks') sessionLinkTitles: Record<string, string> | undefined = undefined;
  openLink: (url: string) => void = () => {};
  private lastBlockInputKey: string = '';
  aboutToAppear(): void { this.refreshBlocks(); }
  private refreshTheme(): void {
    if (!this.blocks.some((b: MessageBlock) => b.kind === 'math' || b.kind === 'mermaid')) return;
    try {
      const color = this.getUIContext().getHostContext()!.resourceManager.getColorSync($r('app.color.ink').id);
      this.inkHex = '#' + (color & 0xffffff).toString(16).padStart(6, '0');
    } catch { this.inkHex = '#0f0f0f'; }
  }
  private refreshBlocks(): void {
    if (this.prepared) return;
    const titlesKey = this.sessionLinkTitles ? JSON.stringify(this.sessionLinkTitles) : '';
    const inputKey = (this.cards ? '1' : '0') + '|' + (this.files ? '1' : '0') + '|' + this.workdir + '|' +
      this.remoteHostId + '|' + this.taskId + '|' + this.messageKey + '|' + titlesKey + '|' + this.value.length.toString() + '|' + this.fastHash(this.value);
    if (inputKey === this.lastBlockInputKey) return;
    this.lastBlockInputKey = inputKey;
    const origin: MessageOrigin | undefined = (this.workdir || this.remoteHostId || this.taskId || this.messageKey || this.sessionLinkTitles)
      ? { workdir: this.workdir, ssh: this.remoteHostId, task: this.taskId, cacheKey: this.messageKey, sessionTitles: this.sessionLinkTitles }
      : undefined;
    this.blocks = messageBlocks(this.value, !!this.cards, this.files, origin);
    if (this.blocks.some((b: MessageBlock) => b.kind === 'math' || b.kind === 'mermaid')) this.refreshTheme();
  }
  private async copy(value: string): Promise<void> {
    try {
      await pasteboard.getSystemPasteboard().setData(pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN, value));
      hapticLight();
      this.getUIContext().getPromptAction().showToast({ message: $r('app.string.copied') });
    } catch { this.getUIContext().getPromptAction().showToast({ message: $r('app.string.copy_failed') }); }
  }

  private blockTopGap(list: MessageBlock[], index: number): number {
    if (index === 0) return 0;
    const current = list[index];
    const previous = list[index - 1];
    if (current.kind === 'heading') return (current.level || 2) <= 2 ? 18 : 14;
    if (current.kind === 'list' && previous.kind === 'list') return 6;
    if (current.kind === 'divider') return 10;
    if (previous.kind === 'heading') return 6;
    return 12;
  }

  private syntaxColor(kind: string): Resource {
    switch (kind) {
      case 'keyword': return $r('app.color.syntax_keyword');
      case 'string': return $r('app.color.syntax_string');
      case 'comment': return $r('app.color.syntax_comment');
      case 'number': return $r('app.color.syntax_number');
      case 'function': return $r('app.color.syntax_function');
      case 'property': return $r('app.color.syntax_property');
      default: return $r('app.color.ink');
    }
  }

  private spanDecoration(s: MessageSpan): TextDecorationType {
    if (s.url) return TextDecorationType.Underline;
    if (s.strike) return TextDecorationType.LineThrough;
    return TextDecorationType.None;
  }

  private headingFontSize(level: number): number {
    const base = level <= 1 ? 20 : level === 2 ? 18 : 16;
    return base * this.messageScale;
  }

  private headingLineHeight(level: number): number {
    const base = level <= 1 ? 28 : level === 2 ? 26 : 24;
    return base * this.messageScale;
  }

  private fastHash(value: string): string {
    let h = 2166136261;
    for (let i = 0; i < value.length; i++) {
      h ^= value.charCodeAt(i);
      h = Math.imul(h, 16777619);
    }
    return (h >>> 0).toString(36);
  }

  private inlineImageInfo(file: MediaInfo): MediaInfo {
    return {
      path: file.previewPath || file.path,
      previewPath: file.previewPath,
      name: file.name || '图片',
      image: true,
      autoLoad: file.autoLoad,
      mimeType: file.mimeType || 'image/*',
      messageId: this.messageKey || 'inline',
    };
  }

  private inlineSignature(spans?: MessageSpan[]): string {
    if (!spans || !spans.length) return '';
    let sig = spans.length.toString() + ':';
    for (let i = 0; i < spans.length; i++) {
      const s = spans[i];
      if (s.bold) sig += 'b';
      if (s.italic) sig += 'i';
      if (s.code) sig += 'c';
      if (s.strike) sig += 's';
      if (s.math) sig += 'm';
      if (s.sessionLink) sig += 'l';
      if (s.url) sig += 'u' + this.fastHash(s.url);
      sig += '.';
    }
    return sig;
  }

  private blockKey(block: MessageBlock, index: number): string {
    const scaleScope = this.messageScale.toFixed(2) + ':';
    const base = index.toString() + ':' + block.kind + ':' + (block.level || 0) + ':' + (block.marker || '') + ':' +
      (block.checked === undefined ? '' : block.checked ? '1' : '0') + ':' + (block.language || '') + ':';
    if (block.kind === 'rich') return base + this.messageKey;
    if (block.kind === 'image') {
      const imageScope = (this.files ? 'f1:' : 'f0:') + scaleScope + (this.workdir ? this.fastHash(this.workdir) + ':' : '');
      return base + imageScope + (block.imageFile?.previewPath || '') + ':' + (block.imageFile?.path || '') + ':' + this.fastHash(block.text);
    }
    if (block.spans || block.cellSpans) return base + scaleScope + this.fastHash(JSON.stringify(block.spans || block.cellSpans));
    const inlines = block.inlines ? ':' + this.inlineSignature(block.inlines) : '';
    return base + scaleScope + block.text.length.toString() + ':' + this.fastHash(block.text) + inlines;
  }

  private isPlainSingleSpan(spans: MessageSpan[]): boolean {
    if (spans.length !== 1) return false;
    const s = spans[0];
    return !s.bold && !s.italic && !s.code && !s.strike && !s.math && !s.url;
  }

  private hasClickableSpan(spans: MessageSpan[]): boolean {
    return spans.some((s: MessageSpan) => !!s.url);
  }

  private resolvedTableWidths(b: MessageBlock): number[] {
    const count = Math.max(1, b.colWidths?.length || b.rows?.[0]?.length || 1);
    const base: number[] = [];
    let total = 0;
    for (let i = 0; i < count; i++) {
      const w = b.colWidths && b.colWidths[i] > 0 ? b.colWidths[i] : 132;
      base.push(w);
      total += w;
    }
    const available = Math.floor(this.tableViewportWidth);
    if (available > total && count > 0) {
      const remaining = available - total;
      const share = Math.floor(remaining / count);
      const extra = remaining % count;
      return base.map((w: number, idx: number) => w + share + (idx < extra ? 1 : 0));
    }
    return base;
  }

  private tableColWidth(b: MessageBlock, colIndex: number): number {
    const widths = this.resolvedTableWidths(b);
    return colIndex < widths.length ? widths[colIndex] : 132;
  }

  private tableTotalWidth(b: MessageBlock): number {
    let total = 0;
    for (const w of this.resolvedTableWidths(b)) total += w;
    return total;
  }

  @Builder
  inlineText(spans: MessageSpan[], fontSize: number, lineHeight: number, baseColor: Resource, baseWeight: FontWeight, fillWidth: boolean = !this.fitContent) {
    if (this.isPlainSingleSpan(spans)) {
      Text(spans[0].text)
        .width(fillWidth ? '100%' : undefined)
        .fontSize(fontSize)
        .lineHeight(lineHeight)
        .fontWeight(baseWeight)
        .fontColor(baseColor)
        .wordBreak(WordBreak.BREAK_WORD)
        .copyOption(CopyOptions.LocalDevice)
    } else if (this.hasClickableSpan(spans)) {
      ClickableMessageText({
        spans: spans,
        fontSize: fontSize,
        lineHeight: lineHeight,
        baseColor: baseColor,
        baseWeight: baseWeight,
        fillWidth: fillWidth,
        messageKey: this.messageKey,
        images: this.images,
        openLink: this.openLink,
      })
    } else {
      Text() {
        ForEach(spans, (s: MessageSpan) => {
          Span(s.text)
            .fontWeight(s.bold ? FontWeight.Bold : baseWeight)
            .fontStyle(s.italic || s.math ? FontStyle.Italic : FontStyle.Normal)
            .fontFamily(s.code ? 'monospace' : s.math ? 'serif' : 'sans-serif')
            .fontSize(s.code ? Math.max(12, fontSize - 1.5) : fontSize)
            .fontColor(s.code ? $r('app.color.faint') : baseColor)
            .decoration({ type: this.spanDecoration(s) })
        }, (s: MessageSpan, si: number) => si.toString() + ':' + s.text.length.toString() + ':' + this.fastHash(s.text) + (s.bold ? 'b' : '') + (s.italic ? 'i' : '') + (s.code ? 'c' : '') + (s.strike ? 's' : ''))
      }
        .width(fillWidth ? '100%' : undefined)
        .fontSize(fontSize)
        .lineHeight(lineHeight)
        .fontColor(baseColor)
        .wordBreak(WordBreak.BREAK_WORD)
        .copyOption(CopyOptions.LocalDevice)
    }
  }

  build() {
    Column() {
      ForEach(this.prepared || this.blocks, (b: MessageBlock, index: number) => {
        Column() {
          if (b.kind === 'rich') {
            AnswerBlock({cards:this.cards,identity:this.messageKey + ':' + b.key,source:this.blocks[index]?.text || '',
              complete:this.blocks[index]?.complete === true,openLink:this.openLink,images:this.images,linked:this.linked})
          } else if (b.kind === 'image' && b.imageFile) {
            Column() {
              if (b.imageFile.autoLoad && this.images) {
                MessageAttachment({
                  file: this.inlineImageInfo(b.imageFile),
                  linked: this.linked,
                  sizes: this.sizes,
                  load: this.images.load,
                  open: this.images.open,
                })
              } else if (this.images) {
                Button({ type: ButtonType.Capsule }) {
                  Row({ space: 6 }) {
                    SymbolGlyph($r('sys.symbol.picture')).fontSize(16).fontColor([$r('app.color.muted')])
                    Text(b.imageFile.name || b.text || $r('app.string.image'))
                      .fontSize(13 * this.uiScale)
                      .fontWeight(FontWeight.Medium)
                      .fontColor($r('app.color.ink'))
                      .maxLines(1)
                      .textOverflow({ overflow: TextOverflow.Ellipsis })
                      .flexShrink(1)
                  }.constraintSize({ maxWidth: '100%', minHeight: 34 }).padding({ left: 10, right: 12 })
                }
                  .id('markdown-image-' + this.fastHash(b.imageFile.path || b.text))
                  .padding(0)
                  .constraintSize({ maxWidth: 260, minHeight: 34 })
                  .backgroundColor($r('app.color.chip'))
                  .accessibilityText($r('app.string.preview_image_named', b.imageFile.name || b.text))
                  .onClick(() => {
                    if (b.imageFile && this.images) this.images.open(this.inlineImageInfo(b.imageFile), '');
                  })
              } else {
                Text(b.text).fontSize(15 * this.messageScale).fontColor($r('app.color.muted'))
              }
            }
              .width('100%')
              .alignItems(HorizontalAlign.Start)
              .padding({ left: (b.depth || 0) * 16 })
          } else if (b.kind === 'divider') {
            Divider().strokeWidth('1px').color($r('app.color.line')).margin({ top: 2, bottom: 2 })
          } else if (b.kind === 'math' || b.kind === 'mermaid') {
            AnswerFormula({
              text: b.text,
              kind: b.kind === 'math' ? 'math' : 'diagram',
              ink: this.inkHex,
              dark: parseInt(this.inkHex.slice(1, 3), 16) > 160
            })
          } else if (b.kind === 'svg' && b.svg) {
            SvgFenceCard({
              svg: b.svg,
              rawText: b.text,
              aspect: b.aspect || 1.6,
              tokens: b.tokens || [],
              onCopy: (text: string) => this.copy(text),
            })
          } else if (b.kind === 'code') {
            Column() {
              Row() {
                Text((b.language || 'code').toLowerCase())
                  .fontSize(12 * this.uiScale)
                  .fontColor($r('app.color.faint'))
                  .fontFamily('monospace')
                  .maxLines(1)
                Blank()
                Button($r('app.string.copy_code'), { type: ButtonType.Normal })
                  .height(32)
                  .padding({ left: 10, right: 10 })
                  .fontSize(12 * this.uiScale)
                  .fontColor($r('app.color.muted'))
                  .backgroundColor(Color.Transparent)
                  .onClick(() => this.copy(b.text))
              }
                .width('100%')
                .height(32)
                .padding({ left: 12, right: 4 })
                .alignItems(VerticalAlign.Center)
                .borderWidth({ bottom: 0.5 })
                .borderColor($r('app.color.line'))
              Scroll() {
                Row() {
                  Text() {
                    ForEach(b.tokens && b.tokens.length ? b.tokens : [{ text: b.text, kind: 'plain' }], (t: CodeToken) => {
                      Span(t.text).fontColor(this.syntaxColor(t.kind))
                    }, (t: CodeToken, ti: number) => ti.toString() + ':' + t.kind + ':' + t.text.length.toString() + ':' + this.fastHash(t.text))
                  }
                    .fontFamily('monospace')
                    .fontSize(13.5 * this.messageScale)
                    .lineHeight(20 * this.messageScale)
                    .padding({ left: 12, right: 12, top: 10, bottom: 10 })
                    .wordBreak(WordBreak.NORMAL)
                    .copyOption(CopyOptions.LocalDevice)
                }.constraintSize({ minWidth: '100%' }).alignItems(VerticalAlign.Top)
              }
                .width('100%')
                .align(Alignment.TopStart)
                .scrollable(ScrollDirection.Horizontal)
                .scrollBar(BarState.Auto)
                .edgeEffect(EdgeEffect.Spring)
            }
              .width('100%')
              .backgroundColor($r('app.color.chat_code_surface'))
              .borderRadius(12)
              .borderWidth(0.5)
              .borderColor($r('app.color.line'))
              .clip(true)
          } else if (b.kind === 'table') {
            Column() {
              Row() {
                Blank()
                Button($r('app.string.copy_table'), { type: ButtonType.Normal })
                  .height(32)
                  .padding({ left: 10, right: 10 })
                  .fontSize(12 * this.uiScale)
                  .fontColor($r('app.color.muted'))
                  .backgroundColor(Color.Transparent)
                  .onClick(() => this.copy(b.text))
              }
                .width('100%')
                .height(32)
                .padding({ left: 8, right: 4 })
                .borderWidth({ bottom: 0.5 })
                .borderColor($r('app.color.line'))
              Scroll() {
                Column() {
                  ForEach(b.rows || [], (row: string[], i: number) => {
                    Flex({ direction: FlexDirection.Row, wrap: FlexWrap.NoWrap, alignItems: ItemAlign.Stretch }) {
                      ForEach(row, (cell: string, j: number) => {
                        Column() {
                          if (b.cellSpans && b.cellSpans[i] && b.cellSpans[i][j]) {
                            RoomStyledText({ runs: b.cellSpans[i][j], kind: 'table', header: i === 0, onMember: this.onMember, openLink: this.openLink })
                          } else if (b.cellInlines && b.cellInlines[i] && b.cellInlines[i][j] && b.cellInlines[i][j].length) {
                            this.inlineText(
                              b.cellInlines[i][j],
                              14 * this.messageScale,
                              20 * this.messageScale,
                              i === 0 ? $r('app.color.muted') : $r('app.color.ink'),
                              i === 0 ? FontWeight.Medium : FontWeight.Normal,
                              true
                            )
                          } else {
                            Text(cell)
                              .width('100%')
                              .fontSize(14 * this.messageScale)
                              .lineHeight(20 * this.messageScale)
                              .fontColor(i === 0 ? $r('app.color.muted') : $r('app.color.ink'))
                              .fontWeight(i === 0 ? FontWeight.Medium : FontWeight.Normal)
                              .wordBreak(WordBreak.BREAK_WORD)
                              .copyOption(CopyOptions.LocalDevice)
                          }
                        }
                          .width(this.tableColWidth(b, j))
                          .flexShrink(0)
                          .padding({ left: 10, right: 10, top: 8, bottom: 8 })
                          .alignItems(HorizontalAlign.Start)
                          .clip(true)
                          .borderWidth({ right: j < row.length - 1 ? 0.5 : 0 })
                          .borderColor($r('app.color.line'))
                      }, (cell: string, j: number) => j.toString() + ':' + cell)
                    }
                      .width(this.tableTotalWidth(b))
                      .backgroundColor(i === 0 ? $r('app.color.panel') : Color.Transparent)
                      .borderWidth({ bottom: i < (b.rows?.length || 0) - 1 ? 0.5 : 0 })
                      .borderColor($r('app.color.line'))
                  }, (row: string[], i: number) => i.toString() + ':' + row.join('|'))
                }.width(this.tableTotalWidth(b)).alignItems(HorizontalAlign.Start)
              }
                .width('100%')
                .align(Alignment.TopStart)
                .scrollable(ScrollDirection.Horizontal)
                .scrollBar(BarState.Auto)
                .edgeEffect(EdgeEffect.Spring)
                .onAreaChange((_old: Area, area: Area) => {
                  const nextWidth = Math.floor(Number(area.width) || 0);
                  if (nextWidth > 0 && Math.abs(nextWidth - this.tableViewportWidth) >= 2) {
                    this.tableViewportWidth = nextWidth;
                  }
                })
            }
              .width('100%')
              .backgroundColor($r('app.color.canvas'))
              .borderRadius(12)
              .borderWidth(0.5)
              .borderColor($r('app.color.line'))
              .clip(true)
          } else if (b.spans) {
            if (b.kind === 'list') {
              Row({ space: 6 }) {
                Text(b.marker || '•')
                  .fontSize((this.groupBody ? 16 : 15.5) * this.messageScale)
                  .lineHeight((this.groupBody ? 25 : 24.5) * this.messageScale)
                  .fontColor($r('app.color.ink'))
                  .constraintSize({ minWidth: b.ordered ? 22 : 12 })
                  .textAlign(b.ordered ? TextAlign.End : TextAlign.Center)
                Column() {
                  RoomStyledText({ runs: b.spans, kind: b.kind, onMember: this.onMember, openLink: this.openLink })
                }.layoutWeight(1).alignItems(HorizontalAlign.Start)
              }
                .width('100%')
                .alignItems(VerticalAlign.Top)
                .padding({ left: (b.depth || 0) * 16 })
            } else {
              Column() {
                RoomStyledText({ runs: b.spans, kind: b.kind, onMember: this.onMember, openLink: this.openLink })
              }.alignItems(HorizontalAlign.Start).padding({ left: b.kind === 'quote' ? 12 : 0 })
                .borderWidth({ left: b.kind === 'quote' ? 2.5 : 0 }).borderColor($r('app.color.line'))
            }
          } else if (b.kind === 'list') {
            Row({ space: 6 }) {
              if (typeof b.checked === 'boolean') {
                Text(b.checked ? '✓' : '')
                  .width(16)
                  .height(16)
                  .margin({ top: 4 * this.messageScale })
                  .fontSize(11)
                  .lineHeight(14)
                  .textAlign(TextAlign.Center)
                  .fontColor($r('app.color.ink'))
                  .borderRadius(4)
                  .borderWidth(1)
                  .borderColor($r('app.color.border_strong'))
              } else {
                Text(b.marker || '•')
                  .fontSize((this.groupBody ? 16 : 15.5) * this.messageScale)
                  .lineHeight((this.groupBody ? 25 : 24.5) * this.messageScale)
                  .fontColor($r('app.color.ink'))
                  .constraintSize({ minWidth: b.ordered ? 22 : 12 })
                  .textAlign(b.ordered ? TextAlign.End : TextAlign.Center)
              }
              Column() {
                this.inlineText(
                  b.inlines || messageSpans(b.text, this.files),
                  (this.groupBody ? 16 : 15.5) * this.messageScale,
                  (this.groupBody ? 25 : 24.5) * this.messageScale,
                  $r('app.color.ink'),
                  FontWeight.Normal
                )
              }.layoutWeight(1).alignItems(HorizontalAlign.Start)
            }
              .width(this.fitContent ? undefined : '100%')
              .alignItems(VerticalAlign.Top)
              .padding({ left: (b.depth || 0) * 16 })
          } else if (b.kind === 'heading') {
            this.inlineText(
              b.inlines || messageSpans(b.text, this.files),
              this.headingFontSize(b.level || 2),
              this.headingLineHeight(b.level || 2),
              $r('app.color.ink'),
              (b.level || 2) <= 2 ? FontWeight.Bold : FontWeight.Medium
            )
          } else if (b.kind === 'quote') {
            Column() {
              this.inlineText(
                b.inlines || messageSpans(b.text, this.files),
                (this.groupBody ? 16 : 15.5) * this.messageScale,
                (this.groupBody ? 25 : 24.5) * this.messageScale,
                $r('app.color.ink'),
                FontWeight.Normal
              )
            }
              .width(this.fitContent ? undefined : '100%')
              .alignItems(HorizontalAlign.Start)
              .padding({ left: 10, top: 2, bottom: 2 })
              .borderWidth({ left: 2.5 })
              .borderColor($r('app.color.line'))
          } else {
            this.inlineText(
              b.inlines || messageSpans(b.text, this.files),
              (this.groupBody ? 16 : 15.5) * this.messageScale,
              (this.groupBody ? 25 : 24.5) * this.messageScale,
              $r('app.color.ink'),
              FontWeight.Normal
            )
          }
        }
          .width(this.fitContent ? undefined : '100%')
          .alignItems(HorizontalAlign.Start)
          .margin({ top: this.blockTopGap(this.prepared || this.blocks, index) })
      }, (block: MessageBlock, index: number) => this.blockKey(block, index))
    }.width(this.fitContent ? undefined : '100%').alignItems(HorizontalAlign.Start)
  }
}

@Component
struct VoiceCallHistory {
  @StorageProp('messageTypeScale') private messageScale: number = 1;
  @StorageProp('uiTypeScale') private uiScale: number = 1;
  @StorageProp('interfaceLocale') private interfaceLocale: string = 'zh-CN';
  @Prop record: CallTranscript;
  @State expanded: boolean = false;

  private duration(): string | Resource {
    if (this.record.endedAt === undefined) return $r('app.string.call_saved');
    const seconds = Math.max(0, Math.floor((this.record.endedAt - this.record.startedAt) / 1000));
    const minutes = Math.floor(seconds / 60);
    return (minutes >= 60 ? Math.floor(minutes / 60) + ':' + String(minutes % 60).padStart(2, '0') : String(minutes)) +
      ':' + String(seconds % 60).padStart(2, '0');
  }

  private statusLabel(status: string): Resource {
    switch (status) {
      case 'sending': return $r('app.string.call_handoff_sending');
      case 'accepted': return $r('app.string.call_handoff_accepted');
      case 'completed': return $r('app.string.call_handoff_completed');
      case 'failed': return $r('app.string.call_handoff_failed');
      default: return $r('app.string.call_send_failed');
    }
  }

  build() {
    Column() {
      Button({ type: ButtonType.Normal }) {
        Row({ space: 8 }) {
          Text($r('app.string.call_history')).fontSize(15 * this.uiScale).fontWeight(FontWeight.Medium).fontColor($r('app.color.ink'))
          Text(this.duration()).fontSize(13 * this.uiScale).fontColor($r('app.color.muted'))
          Blank()
          Text(new Date(this.record.startedAt).toLocaleString(this.interfaceLocale, { month: 'numeric', day: 'numeric', hour: '2-digit', minute: '2-digit' }))
            .fontSize(12 * this.uiScale).fontColor($r('app.color.muted')).maxLines(1)
          DisclosureChevron({ expanded: this.expanded, glyphSize: 13, boxSize: 20 })
        }.width('100%').padding({ left: 12, right: 12 })
      }.id('voice-call-toggle').width('100%').constraintSize({ minHeight: 44 }).backgroundColor(Color.Transparent)
        .accessibilityDescription(this.expanded ? $r('app.string.call_collapse') : $r('app.string.call_expand'))
        .onClick(() => { animateMotion(this.getUIContext(), MOTION_BASE_MS, () => { this.expanded = !this.expanded; }); })
      if (this.expanded) {
        Column({ space: 10 }) {
          ForEach(this.record.lines, (line: CallLine) => {
            Column({ space: 3 }) {
              Text(line.role === 'user' ? $r('app.string.call_you') : $r('app.string.call_companion'))
                .fontSize(12 * this.uiScale).fontColor($r('app.color.muted'))
              if (line.text) {
                Text(line.text).fontSize(15 * this.messageScale).lineHeight(22 * this.messageScale).fontColor($r('app.color.ink')).copyOption(CopyOptions.LocalDevice)
              }
              if (line.status) { Text(this.statusLabel(line.status)).fontSize(13 * this.uiScale).fontColor($r('app.color.muted')) }
            }.width('100%').alignItems(HorizontalAlign.Start)
          }, (_line: CallLine, index: number) => index.toString())
        }.id('voice-call-transcript').width('100%').padding({ left: 12, right: 12, bottom: 12 })
          .transition(disclosureTransition())
      }
    }.width('100%').borderRadius(12).borderWidth(0.5).borderColor($r('app.color.line')).backgroundColor($r('app.color.panel'))
  }
}

@Component
export struct WorkElapsed {
  @Prop metrics: RunMetrics | undefined = undefined;
  @Prop since: number = 0;
  @State now: number = Date.now();
  private stopClock: () => void = () => {};
  aboutToAppear(): void {
    this.now = Date.now();
    this.stopClock = subscribeSecondClock((now: number) => { this.now = now; });
  }
  aboutToDisappear(): void {
    this.stopClock();
    this.stopClock = () => {};
  }
  build() {
    Text(this.metrics ? runMetricsText(this.metrics, this.now) : workElapsed(this.now - this.since)).fontSize(12).fontColor($r('app.color.muted'))
  }
}

@Component
export struct TaskErrorCard {
  @StorageProp('uiTypeScale') private uiScale: number = 1;
  @StorageProp('interfaceLocale') private interfaceLocale: string = 'zh-CN';
  @Prop cardId: string = 'task-error';
  @Prop @Watch('rawChanged') rawError: string = '';
  @Prop reason: string = '';
  @Prop retryable: boolean = false;
  @Prop dismissable: boolean = false;
  @Prop busy: boolean = false;
  @Prop linked: boolean = true;
  @State private detailsOpen: boolean = false;
  onRetry: () => void = () => {};
  onDismiss: () => void = () => {};

  private rawChanged(): void {
    this.detailsOpen = false;
  }

  private retryLabel(): string {
    return managementText(
      this.interfaceLocale,
      this.reason === 'codex_reconnect_stalled' ? 'taskDetail.continueTask' : 'taskDetail.retrySend',
    );
  }

  build() {
    Column({ space: 10 }) {
      Row({ space: 8 }) {
        SymbolGlyph($r('sys.symbol.exclamationmark_circle'))
          .fontSize(16)
          .fontColor([$r('app.color.status_error')])
          .margin({ top: 2 })
        Text(managementText(this.interfaceLocale, 'taskDetail.replyFailed'))
          .id(this.cardId + '-title')
          .fontSize(14 * this.uiScale)
          .lineHeight(20 * this.uiScale)
          .fontColor($r('app.color.ink'))
          .copyOption(CopyOptions.InApp)
          .layoutWeight(1)
        if (this.dismissable) {
          Button({ type: ButtonType.Circle }) {
            SymbolGlyph($r('sys.symbol.xmark')).fontSize(14).fontColor([$r('app.color.muted')])
          }
          .id(this.cardId + '-dismiss')
          .width(44)
          .height(44)
          .margin({ top: -12, right: -12, bottom: -12 })
          .backgroundColor(Color.Transparent)
          .enabled(!this.busy && this.linked)
          .opacity(!this.busy && this.linked ? 1 : 0.5)
          .accessibilityText(managementText(this.interfaceLocale, 'taskDetail.dismissNotice'))
          .onClick(() => this.onDismiss())
        }
      }.width('100%').alignItems(VerticalAlign.Top)

      if (this.retryable || this.rawError) {
        Column({ space: 8 }) {
          Flex({ wrap: FlexWrap.Wrap, alignItems: ItemAlign.Center }) {
            if (this.retryable) {
              Button({ type: ButtonType.Capsule }) {
                Text(this.retryLabel())
                  .fontSize(14 * this.uiScale)
                  .fontWeight(FontWeight.Medium)
                  .fontColor($r('app.color.ink'))
                  .maxLines(1)
              }
              .id(this.cardId + '-retry')
              .height(36)
              .padding({ left: 14, right: 14 })
              .margin({ right: 12, top: 2, bottom: 2 })
              .backgroundColor($r('app.color.chip'))
              .enabled(!this.busy && this.linked)
              .opacity(!this.busy && this.linked ? 1 : 0.5)
              .onClick(() => this.onRetry())
            }
            if (this.rawError) {
              Button({ type: ButtonType.Normal }) {
                Row({ space: 4 }) {
                  SymbolGlyph(this.detailsOpen ? $r('sys.symbol.chevron_down') : $r('sys.symbol.chevron_right'))
                    .fontSize(13)
                    .fontColor([$r('app.color.muted')])
                  Text(managementText(
                    this.interfaceLocale,
                    this.detailsOpen ? 'taskDetail.hideErrorDetails' : 'taskDetail.showErrorDetails',
                  ))
                    .fontSize(14 * this.uiScale)
                    .lineHeight(20 * this.uiScale)
                    .fontColor($r('app.color.muted'))
                }
              }
              .id(this.cardId + '-details-toggle')
              .height(44)
              .padding({ left: 4, right: 8 })
              .margin({ top: -4, bottom: -4 })
              .backgroundColor(Color.Transparent)
              .onClick(() => { this.detailsOpen = !this.detailsOpen; })
            }
          }.width('100%')

          if (this.detailsOpen && this.rawError) {
            Text(redactErrorDetails(this.rawError))
              .id(this.cardId + '-details-body')
              .fontSize(12 * this.uiScale)
              .lineHeight(18 * this.uiScale)
              .fontColor($r('app.color.muted'))
              .padding(10)
              .borderRadius(8)
              .backgroundColor($r('app.color.chat_code_surface'))
              .width('100%')
              .copyOption(CopyOptions.InApp)
          }
        }.width('100%').alignItems(HorizontalAlign.Start)
      }
    }
    .id(this.cardId)
    .width('100%')
    .padding(14)
    .backgroundColor($r('app.color.panel'))
    .borderWidth(0.5)
    .borderColor($r('app.color.line'))
    .borderRadius(12)
    .alignItems(HorizontalAlign.Start)
  }
}

@Component
struct CompanionLetterCard {
  @StorageProp('uiTypeScale') private uiScale: number = 1;
  @Prop @Watch('onItemChange') item: Item = { id: '', title: '' };
  @Prop linked: boolean = false;
  @Prop files: boolean = false;
  @Prop workdir: string = '';
  @Prop remoteHostId: string = '';
  @Prop taskId: string = '';
  cards?: TaskAnswerCards;
  sizes?: AttachmentSizes;
  openLink: (url: string) => void = () => {};
  openOriginTask: (sessionId: string) => void = () => {};
  loadImage: (file: MediaInfo, visible: () => boolean, refresh: boolean) => Promise<string> = async () => '';
  preview: (file: MediaInfo, thumbnail: string) => void = () => {};
  @State private expanded: boolean = false;
  private lastItemId: string = '';

  aboutToAppear(): void {
    this.lastItemId = this.item.id;
    this.expanded = false;
  }

  private onItemChange(): void {
    if (this.item.id !== this.lastItemId) {
      this.lastItemId = this.item.id;
      this.expanded = false;
    }
  }

  build() {
    Column({ space: 0 }) {
      Row({ space: 6 }) {
        Image($r('app.media.companion_return_left'))
          .width(14)
          .height(14)
          .fillColor($r('app.color.muted'))
          .flexShrink(0)
        Text(this.item.botLetterSender || $r('app.string.companion_started_untitled'))
          .fontSize(13.5 * this.uiScale)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.ink'))
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .flexShrink(1)
          .constraintSize({ maxWidth: !this.expanded && this.item.botLetterPreview ? '36%' : '62%' })
        Text($r('app.string.companion_letter_replied'))
          .fontSize(13.5 * this.uiScale)
          .fontColor($r('app.color.muted'))
          .maxLines(1)
          .flexShrink(0)
        if (!this.expanded && this.item.botLetterPreview) {
          Text(this.item.botLetterPreview)
            .fontSize(13.5 * this.uiScale)
            .fontColor($r('app.color.muted'))
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .layoutWeight(1)
        } else {
          Blank().layoutWeight(1)
        }
        SymbolGlyph(this.expanded ? $r('sys.symbol.chevron_down') : $r('sys.symbol.chevron_right'))
          .fontSize(13)
          .fontColor([$r('app.color.faint')])
          .flexShrink(0)
      }
        .id('companion-letter-pill-' + this.item.id)
        .width('100%')
        .constraintSize({ minHeight: 36 })
        .padding({ left: 12, right: 12, top: 7, bottom: 7 })
        .backgroundColor($r('app.color.chip'))
        .borderRadius(18)
        .clip(true)
        .alignItems(VerticalAlign.Center)
        .onClick(() => {
          animateMotion(this.getUIContext(), MOTION_BASE_MS, () => {
            this.expanded = !this.expanded;
          });
        })

      if (this.expanded) {
        Column({ space: 8 }) {
          if (this.item.media?.length) {
            MessageAttachments({ row: this.item, linked: this.linked, sizes: this.sizes, load: this.loadImage, open: this.preview })
          }
          if (this.item.messageText || this.item.title || !this.item.media?.length) {
            MessageBody({
              value: this.item.messageText ?? this.item.title,
              cards: this.cards,
              messageKey: this.item.clientId || this.item.id,
              files: this.files,
              workdir: this.workdir,
              remoteHostId: this.remoteHostId,
              taskId: this.taskId,
              sessionLinkTitles: this.item.sessionLinkTitles,
              sizes: this.sizes,
              openLink: this.openLink,
              linked: this.linked,
              images: { load: this.loadImage, open: this.preview },
            })
          }
          if (this.item.sessionOrigin?.senderSessionId) {
            Row({ space: 4 }) {
              Text($r('app.string.companion_letter_open_task'))
                .fontSize(13 * this.uiScale)
                .fontWeight(FontWeight.Medium)
                .fontColor($r('app.color.muted'))
              SymbolGlyph($r('sys.symbol.chevron_right'))
                .fontSize(12)
                .fontColor([$r('app.color.faint')])
            }
              .id('companion-letter-open-' + this.item.id)
              .constraintSize({ minHeight: 30 })
              .padding({ top: 4, bottom: 4 })
              .alignItems(VerticalAlign.Center)
              .onClick(() => {
                if (this.item.sessionOrigin?.senderSessionId) {
                  this.openOriginTask(this.item.sessionOrigin.senderSessionId);
                }
              })
          }
        }
          .id('companion-letter-body-' + this.item.id)
          .width('100%')
          .alignItems(HorizontalAlign.Start)
          .margin({ top: 8 })
          .padding({ left: 14, right: 2, top: 2, bottom: 2 })
          .borderWidth({ left: 2 })
          .borderColor($r('app.color.line'))
          .clip(true)
          .transition(disclosureTransition())
      }
    }.width('100%').alignItems(HorizontalAlign.Start)
  }
}

@Component
struct CompanionTaskResultCardView {
  @StorageProp('messageTypeScale') private messageScale: number = 1;
  @StorageProp('uiTypeScale') private uiScale: number = 1;
  @Prop card: CompanionTaskInfo = {
    kind: 'delegation-result', delegationId: '', childSessionId: '', parentSessionId: '',
    title: '', objective: '', status: '', text: '', error: '', artifacts: [],
  };
  @Prop attached: boolean = false;
  openOriginTask: (sessionId: string) => void = () => {};
  openLink: (url: string) => void = () => {};
  @State private expanded: boolean = false;

  private statusLabel(): Resource {
    switch (this.card.status) {
      case 'completed': return $r('app.string.companion_task_status_completed');
      case 'failed': return $r('app.string.companion_task_status_failed');
      case 'cancelled': return $r('app.string.companion_task_status_cancelled');
      case 'timed-out': return $r('app.string.companion_task_status_timed_out');
      case 'running': return $r('app.string.companion_started_status_running');
      case 'needs-action': return $r('app.string.companion_started_status_needs_action');
      case 'error': return $r('app.string.companion_started_status_error');
      default: return $r('app.string.companion_task_status_completed');
    }
  }

  private previewText(): string {
    return (this.card.text || '').replace(/\s+/g, ' ').trim();
  }

  build() {
    Column({ space: 8 }) {
      Column({ space: 4 }) {
        Row({ space: 6 }) {
          SymbolGlyph($r('sys.symbol.doc_text')).fontSize(13).fontColor([$r('app.color.muted')]).flexShrink(0)
          Text($r('app.string.companion_task_result'))
            .fontSize(12.5 * this.uiScale)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.muted'))
            .layoutWeight(1)
          DisclosureChevron({ expanded: this.expanded, glyphSize: 12, boxSize: 18 })
        }.width('100%').alignItems(VerticalAlign.Center)
        Text(this.card.title || $r('app.string.companion_background_task'))
          .fontSize(15 * this.uiScale)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.ink'))
          .maxLines(2)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .width('100%')
        Row({ space: 6 }) {
          if (this.card.status === 'failed' || this.card.status === 'timed-out' || this.card.status === 'error') {
            Row().width(6).height(6).borderRadius(3).backgroundColor($r('app.color.status_error')).flexShrink(0)
          } else if (this.card.status === 'completed') {
            Row().width(6).height(6).borderRadius(3).backgroundColor($r('app.color.status_done')).flexShrink(0)
          }
          Text(this.statusLabel())
            .fontSize(12.5 * this.uiScale)
            .fontColor($r('app.color.muted'))
            .maxLines(1)
        }.width('100%').alignItems(VerticalAlign.Center)
        if (!this.expanded && this.previewText()) {
          Text(this.previewText())
            .fontSize(13.5 * this.messageScale)
            .lineHeight(19 * this.messageScale)
            .fontColor($r('app.color.muted'))
            .maxLines(3)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .width('100%')
        }
      }
        .width('100%')
        .alignItems(HorizontalAlign.Start)
        .onClick(() => {
          animateMotion(this.getUIContext(), MOTION_BASE_MS, () => { this.expanded = !this.expanded; });
        })

      if (this.expanded) {
        Column({ space: 8 }) {
          Divider().strokeWidth('1px').color($r('app.color.line')).width('100%')
          if (this.card.text) {
            MessageBody({ value: this.card.text, messageKey: 'result-' + this.card.delegationId, openLink: this.openLink })
          }
          if (this.card.error) {
            Text(this.card.error)
              .fontSize(13 * this.uiScale)
              .fontColor($r('app.color.danger'))
              .width('100%')
          }
          if (this.card.childSessionId) {
            Row({ space: 4 }) {
              Text($r('app.string.companion_letter_open_task'))
                .fontSize(13 * this.uiScale)
                .fontWeight(FontWeight.Medium)
                .fontColor($r('app.color.muted'))
              SymbolGlyph($r('sys.symbol.chevron_right'))
                .fontSize(12)
                .fontColor([$r('app.color.faint')])
            }
              .constraintSize({ minHeight: 30 })
              .padding({ left: 10, right: 10, top: 4, bottom: 4 })
              .backgroundColor($r('app.color.chip'))
              .borderRadius(10)
              .alignItems(VerticalAlign.Center)
              .onClick(() => this.openOriginTask(this.card.childSessionId))
          }
        }.width('100%').alignItems(HorizontalAlign.Start).transition(disclosureTransition())
      }
    }
      .width('100%')
      .alignItems(HorizontalAlign.Start)
      .padding(this.attached ? 12 : 14)
      .backgroundColor($r('app.color.panel'))
      .borderRadius(14)
      .borderWidth(0.5)
      .borderColor($r('app.color.line'))
      .clip(true)
  }
}

@Component
export struct HistoryMessage {
  @StorageProp('messageTypeScale') private messageScale: number = 1;
  @StorageProp('uiTypeScale') private uiScale: number = 1;
  @StorageProp('interfaceLocale') private interfaceLocale: string = 'zh-CN';
  @StorageProp('userBubbleFill') private bubbleFill: string = '';
  @StorageProp('userBubbleBorder') private bubbleBorder: string = '';

  cards?:TaskAnswerCards;
  followUp?: (drafts: FollowUpAnswer[]) => Promise<void>;
  questionJump?: (clientId: string) => void;
  @Prop questionWritable: boolean = false;
  toggleWork: () => void = () => {};
  @Prop files: boolean = false;
  @Prop workdir: string = '';
  @Prop remoteHostId: string = '';
  @Prop taskId: string = '';
  @Prop isCompanion: boolean = false;
  @Prop isSharedGuest: boolean = false;
  locateQuote: (clientId: string) => void = () => {};
  openOriginTask: (sessionId: string) => void = () => {};
  openMemory: (receipt: MemoryReceiptItem) => void = () => {};
  @Prop @Watch('itemChanged') item: Item = { id: '', title: '' };
  @Prop linked: boolean = false;

  @State expanded: boolean = false;
  private lastItemId: string = '';
  @State private scheduledExpanded: boolean = false;
  @State private readMemoriesOpen: boolean = false;
  openLink: (url: string) => void = () => {};
  sizes?: AttachmentSizes;
  loadImage: (file: MediaInfo, visible: () => boolean, refresh: boolean) => Promise<string> = async () => '';
  preview: (file: MediaInfo, thumbnail: string) => void = () => {};

  aboutToAppear(): void {
    this.lastItemId = this.item.id;
  }

  private itemChanged(): void {
    if (this.item.id !== this.lastItemId) {
      this.lastItemId = this.item.id;
      this.expanded = false;
    }
  }

  private automationOriginText(): string {
    const name = this.item.automationOrigin?.scheduleName?.trim() || '';
    return name
      ? managementText(this.interfaceLocale, 'taskDetail.automationOriginNamed', { name })
      : managementText(this.interfaceLocale, 'taskDetail.automationOrigin');
  }

  private userBodyText(): string {
    return this.item.messageText ?? this.item.title;
  }

  private userCollapse(): UserMessageCollapseInfo {
    return userMessageCollapseInfo(this.userBodyText(), !!this.item.automationOrigin);
  }

  @Builder
  media() {
    if (this.item.media?.length) {
      MessageAttachments({ row: this.item, linked: this.linked, sizes: this.sizes, load: this.loadImage, open: this.preview })
    }
  }

  private agentStatus():ResourceStr {
    if (this.item.status === 'failed') return $r('app.string.operation_failed');
    if (this.item.status === 'stopped') return $r('app.string.subagent_stopped');
    if (this.item.running) return $r('app.string.working');
    return this.item.duration ? $r('app.string.task_worked',this.item.duration) : $r('app.string.goal_complete');
  }
  private activityLabel(): Resource {
    if (this.item.role === 'tool_use') return $r('app.string.tool_request');
    if (this.item.role === 'tool_result') return $r('app.string.tool_result');
    if (this.item.role === 'permission') return $r('app.string.permission');
    if (this.item.role === 'ask_user') return $r('app.string.ask');
    return $r('app.string.task_record');
  }

  private linkedTaskStatusLabel(status?: string): Resource | undefined {
    switch (status) {
      case 'running': return $r('app.string.companion_started_status_running');
      case 'needs-action': return $r('app.string.companion_started_status_needs_action');
      case 'error': return $r('app.string.companion_started_status_error');
      case 'idle': return $r('app.string.companion_started_status_idle');
      case 'completed': return $r('app.string.companion_task_status_completed');
      case 'failed': return $r('app.string.companion_task_status_failed');
      case 'cancelled': return $r('app.string.companion_task_status_cancelled');
      case 'timed-out': return $r('app.string.companion_task_status_timed_out');
      default: return undefined;
    }
  }

  private linkedTaskDotColor(status?: string): Resource | undefined {
    if (status === 'running') return $r('app.color.running');
    if (status === 'needs-action') return $r('app.color.status_awaiting');
    if (status === 'error' || status === 'failed' || status === 'timed-out') return $r('app.color.status_error');
    if (status === 'completed') return $r('app.color.status_done');
    return undefined;
  }

  build() {
    if (this.item.workStep) {
      TaskWorkActivity({ item: this.item, toggle: this.toggleWork })
    } else if (this.item.role === 'subagent') {
      Button({type:ButtonType.Normal}) {
        Row({space:8}) {
          if (this.item.running) { LoadingProgress().width(16).height(16) }
          else { SymbolGlyph($r('sys.symbol.person_2')).fontSize(16).fontColor([$r('app.color.muted')]) }
          Column({space:2}) {
            Text(this.item.agentType ? $r('app.string.subagent_typed',this.item.agentType) : $r('app.string.subagent_title'))
              .fontSize(15*this.uiScale).fontColor($r('app.color.ink')).maxLines(1).textOverflow({overflow:TextOverflow.Ellipsis})
            if (this.item.title) { Text(this.item.title).fontSize(13*this.uiScale).fontColor($r('app.color.muted')).maxLines(2).textOverflow({overflow:TextOverflow.Ellipsis}) }
            Text(this.agentStatus()).fontSize(13*this.uiScale).fontColor($r('app.color.muted'))
          }.alignItems(HorizontalAlign.Start).layoutWeight(1)
          DisclosureChevron({ expanded: !!this.item.expanded, glyphSize: 13, boxSize: 20 })
        }.width('100%')
      }.id('subagent-toggle-'+this.item.id).width('100%').constraintSize({minHeight:44}).backgroundColor($r('app.color.chip'))
        .accessibilityDescription($r('app.string.subagent_title')).onClick(this.toggleWork)
      if (this.item.expanded && this.item.pendingDetails) {
        Text(this.item.detailError ? $r('app.string.task_details_retry') : $r('app.string.task_details_loading')).fontColor($r('app.color.muted'))
      }
    } else if (this.item.role === 'agent-result') {
      Column({space:4}) {
        Text($r('app.string.subagent_result')).fontSize(12*this.uiScale).fontColor($r('app.color.muted'))
        Text(this.item.title).fontSize(15*this.messageScale).fontColor($r('app.color.ink')).copyOption(CopyOptions.LocalDevice)
      }.alignItems(HorizontalAlign.Start).width('100%')
    } else if (this.item.role === 'todo') {
      TaskTodoCard({ item: this.item, onToggle: this.toggleWork })
    } else if (this.item.role === 'work') {
      Button({ type: ButtonType.Normal }) {
        Row({ space: 8 }) {
          if (this.item.running) { LoadingProgress().width(15).height(15).color($r('app.color.muted')) }
          else { MessageActionGlyph({ icon: $r('app.media.task_work_layers'), glyphSize: 15 }) }
          Text(this.item.running ? $r('app.string.working') : this.item.title ? $r('app.string.task_worked', this.item.title) : $r('app.string.task_work_details'))
            .fontSize(14 * this.uiScale).fontColor($r('app.color.muted')).layoutWeight(1)
          if (this.item.running && this.item.startedAt) { WorkElapsed({ since: this.item.startedAt }) }
          DisclosureChevron({ expanded: !!this.item.expanded, glyphSize: 13, boxSize: 20 })
        }.width('100%')
      }.id('task-work-toggle').width('100%').height(44).padding(0).backgroundColor(Color.Transparent)
        .accessibilityDescription(this.item.expanded ? $r('app.string.task_work_close') : $r('app.string.task_work_open')).onClick(this.toggleWork)
      if (this.item.pendingDetails) {
        Text(this.item.detailError ? $r('app.string.task_details_retry') : $r('app.string.task_details_loading'))
          .fontSize(12 * this.uiScale).fontColor($r('app.color.muted'))
      }
      if (this.item.workLines?.length) {
        Button({ type: ButtonType.Normal }) {
          Column() {
            ForEach(this.item.workLines, (line: WorkLine) => {
              Row({ space: 6 }) {
                if (line.tool) {
                  if (line.settled) { SymbolGlyph($r('sys.symbol.checkmark')).fontSize(12).fontColor([$r('app.color.muted')]) }
                  else { LoadingProgress().width(12).height(12).color($r('app.color.muted')) }
                }
                Text(line.title).fontSize(13 * this.uiScale).fontColor($r('app.color.muted')).layoutWeight(1)
                  .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
              }.width('100%').constraintSize({ minHeight: 23 })
            }, (line: WorkLine) => line.id)
          }.padding({ left: 10 }).borderWidth({ left: 1 }).borderColor($r('app.color.line'))
        }.id('task-work-preview').width('100%').padding(0).backgroundColor(Color.Transparent)
          .accessibilityDescription($r('app.string.task_work_open')).onClick(this.toggleWork)
      }
    } else if (this.item.role === 'tool_media') {
      this.media()
    } else if (this.item.questionHistory) {
      TaskQuestionHistory({ receipt: this.item.questionHistory, rowId: this.item.id, writable: this.questionWritable,
        isSharedTask: this.isSharedGuest, submit: this.followUp, jump: this.questionJump })
    } else if (this.item.voiceCall) {
      VoiceCallHistory({ record: this.item.voiceCall })
    } else if (this.item.role === 'bot_started_tasks' && this.item.botStartedTasks?.length) {
      Column({ space: 6 }) {
        Text(this.item.botStartedTasks.some((t: BotStartedTaskItem) => t.created)
          ? $r('app.string.companion_started_heading')
          : $r('app.string.companion_handed_heading'))
          .fontSize(12.5 * this.uiScale)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.muted'))
        Column({ space: 6 }) {
          ForEach(this.item.botStartedTasks, (started: BotStartedTaskItem) => {
            Row({ space: 6 }) {
              Text('↳')
                .fontSize(13 * this.uiScale)
                .fontColor($r('app.color.muted'))
                .flexShrink(0)
              Text(started.title || $r('app.string.companion_started_untitled'))
                .fontSize(13.5 * this.uiScale)
                .fontWeight(FontWeight.Medium)
                .fontColor($r('app.color.ink'))
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
                .layoutWeight(1)
              if (this.linkedTaskStatusLabel(started.status)) {
                Text('·').fontSize(12.5 * this.uiScale).fontColor($r('app.color.faint')).flexShrink(0)
                if (this.linkedTaskDotColor(started.status)) {
                  Row().width(6).height(6).borderRadius(3).backgroundColor(this.linkedTaskDotColor(started.status)!).flexShrink(0)
                }
                Text(this.linkedTaskStatusLabel(started.status)!)
                  .fontSize(12.5 * this.uiScale)
                  .fontColor($r('app.color.muted'))
                  .maxLines(1)
                  .flexShrink(0)
              }
              SymbolGlyph($r('sys.symbol.chevron_right'))
                .fontSize(12)
                .fontColor([$r('app.color.faint')])
                .flexShrink(0)
            }
              .id('companion-started-standalone-' + started.sessionId)
              .width('100%')
              .constraintSize({ minHeight: 36 })
              .padding({ left: 12, right: 12, top: 7, bottom: 7 })
              .backgroundColor($r('app.color.chip'))
              .borderRadius(18)
              .clip(true)
              .alignItems(VerticalAlign.Center)
              .onClick(() => this.openOriginTask(started.sessionId))
          }, (started: BotStartedTaskItem) => started.sessionId + ':' + started.title + ':' + (started.status || ''))
        }.width('100%').alignItems(HorizontalAlign.Start)
      }.width('100%').alignItems(HorizontalAlign.Start).margin({ top: 2, bottom: 2 })
    } else if (this.item.role === 'companion_task' && this.item.companionTask) {
      if (this.item.companionTask.kind === 'delegation-result') {
        CompanionTaskResultCardView({
          card: this.item.companionTask,
          attached: false,
          openOriginTask: this.openOriginTask,
          openLink: this.openLink,
        })
      } else if (this.item.companionTask.kind === 'delegation-request') {
        Column({ space: 4 }) {
          Row({ space: 6 }) {
            MessageActionGlyph({ icon: $r('app.media.task_work_layers'), glyphSize: 14 })
            Text($r('app.string.companion_background_task'))
              .fontSize(12.5 * this.uiScale)
              .fontWeight(FontWeight.Medium)
              .fontColor($r('app.color.muted'))
              .layoutWeight(1)
            if (this.item.companionTask.childSessionId) {
              SymbolGlyph($r('sys.symbol.chevron_right'))
                .fontSize(13)
                .fontColor([$r('app.color.faint')])
                .flexShrink(0)
            }
          }.width('100%').alignItems(VerticalAlign.Center)
          Text(this.item.companionTask.title || $r('app.string.companion_background_task'))
            .fontSize(15 * this.uiScale)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.ink'))
            .maxLines(2)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .width('100%')
          if (this.linkedTaskStatusLabel(this.item.companionTask.status)) {
            Row({ space: 6 }) {
              if (this.linkedTaskDotColor(this.item.companionTask.status)) {
                Row().width(6).height(6).borderRadius(3).backgroundColor(this.linkedTaskDotColor(this.item.companionTask.status)!).flexShrink(0)
              }
              Text(this.linkedTaskStatusLabel(this.item.companionTask.status)!)
                .fontSize(12.5 * this.uiScale)
                .fontColor($r('app.color.muted'))
                .maxLines(1)
            }.width('100%').alignItems(VerticalAlign.Center)
          }
        }
          .id('companion-delegation-card-' + this.item.companionTask.delegationId)
          .width('100%')
          .alignItems(HorizontalAlign.Start)
          .padding(14)
          .backgroundColor($r('app.color.panel'))
          .borderRadius(14)
          .borderWidth(0.5)
          .borderColor($r('app.color.line'))
          .clip(true)
          .enabled(!!this.item.companionTask.childSessionId)
          .onClick(() => {
            if (this.item.companionTask?.childSessionId) {
              this.openOriginTask(this.item.companionTask.childSessionId);
            }
          })
      } else {
        Row({ space: 6 }) {
          SymbolGlyph($r('sys.symbol.message')).fontSize(13).fontColor([$r('app.color.faint')])
          Text(this.item.companionTask.interjectionPreview || $r('app.string.companion_task_message_sent'))
            .fontSize(13 * this.uiScale)
            .fontColor($r('app.color.faint'))
            .maxLines(2)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .layoutWeight(1)
        }.width('100%').alignItems(VerticalAlign.Center).padding({ top: 2, bottom: 2 })
      }
    } else if (this.isCompanion && this.item.botLetter) {
      CompanionLetterCard({
        item: this.item,
        linked: this.linked,
        files: this.files,
        workdir: this.workdir,
        remoteHostId: this.remoteHostId,
        taskId: this.taskId,
        cards: this.cards,
        sizes: this.sizes,
        openLink: this.openLink,
        openOriginTask: this.openOriginTask,
        loadImage: this.loadImage,
        preview: this.preview,
      })
    } else if (this.item.role === 'user' && this.item.scheduledPrompt) {
      Column({ space: 6 }) {
        Button({ type: ButtonType.Normal }) {
          Row({ space: 6 }) {
            SymbolGlyph($r('sys.symbol.clock')).fontSize(13).fontColor([$r('app.color.faint')])
            Text($r('app.string.scheduled_prompt_label'))
              .fontSize(12.5 * this.uiScale)
              .fontWeight(FontWeight.Medium)
              .fontColor($r('app.color.muted'))
              .maxLines(1)
            Text(this.item.scheduledPreview || this.item.title)
              .fontSize(12.5 * this.uiScale)
              .fontColor($r('app.color.faint'))
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .layoutWeight(1)
            DisclosureChevron({ expanded: this.scheduledExpanded, glyphSize: 11, boxSize: 18 })
          }.width('100%').alignItems(VerticalAlign.Center)
        }
          .id('scheduled-prompt-toggle-' + this.item.id)
          .width('100%')
          .constraintSize({ minHeight: 34 })
          .padding({ left: 10, right: 10, top: 4, bottom: 4 })
          .backgroundColor($r('app.color.panel'))
          .borderRadius(10)
          .borderWidth(0.5)
          .borderColor($r('app.color.line'))
          .onClick(() => {
            animateMotion(this.getUIContext(), MOTION_BASE_MS, () => { this.scheduledExpanded = !this.scheduledExpanded; });
          })
        if (this.scheduledExpanded) {
          Text(this.item.messageText ?? this.item.title)
            .fontSize(14 * this.messageScale)
            .lineHeight(21 * this.messageScale)
            .fontColor($r('app.color.muted'))
            .wordBreak(WordBreak.BREAK_WORD)
            .copyOption(CopyOptions.LocalDevice)
            .width('100%')
            .padding({ left: 12, right: 12, top: 8, bottom: 8 })
            .backgroundColor($r('app.color.panel'))
            .borderRadius(10)
            .transition(disclosureTransition())
        }
      }.width('100%').alignItems(HorizontalAlign.Start)
    } else if (this.item.role === 'user') {
      Column({ space: 6 }) {
        if (this.item.automationOrigin) {
          Row({ space: 4 }) {
            SymbolGlyph($r('sys.symbol.timer')).fontSize(12).fontColor([$r('app.color.faint')])
            Text(this.automationOriginText())
              .id('message-automation-origin-' + this.item.id)
              .fontSize(12 * this.uiScale)
              .lineHeight(16 * this.uiScale)
              .fontColor($r('app.color.faint'))
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .flexShrink(1)
          }.width('100%').justifyContent(FlexAlign.End).padding({ left: 24 })
        }
        this.media()
        if (this.item.messageText !== '' || !this.item.media?.length || this.item.quote) {
          Column({ space: 6 }) {
            if (this.item.quote) { Text(this.item.quote.excerpt).fontSize(14 * this.messageScale).fontColor($r('app.color.muted')).padding({ left: 8 })
              .borderWidth({ left: 2 }).borderColor($r('app.color.line')).maxLines(2).onClick(() => this.locateQuote(this.item.quote?.clientId || '')) }
            if (this.item.messageText !== '' || !this.item.media?.length) {
              if (this.userCollapse().collapsible && !this.expanded) {
                Text(this.userBodyText()).fontSize(15.5 * this.messageScale).lineHeight(23.5 * this.messageScale)
                  .fontColor($r('app.color.ink')).wordBreak(WordBreak.BREAK_WORD).copyOption(CopyOptions.LocalDevice)
                  .maxLines(this.userCollapse().maxLines).textOverflow({ overflow: TextOverflow.Ellipsis })
              } else {
                Text(this.userBodyText()).fontSize(15.5 * this.messageScale).lineHeight(23.5 * this.messageScale)
                  .fontColor($r('app.color.ink')).wordBreak(WordBreak.BREAK_WORD).copyOption(CopyOptions.LocalDevice)
              }
              if (this.userCollapse().collapsible) {
                Button({ type: ButtonType.Normal }) {
                  Text(managementText(this.interfaceLocale, this.expanded ? 'taskDetail.collapse' : 'taskDetail.expand'))
                    .fontSize(13 * this.uiScale).lineHeight(18 * this.uiScale).fontColor($r('app.color.muted'))
                }
                .id('message-collapse-toggle-' + this.item.id)
                .backgroundColor(Color.Transparent)
                .padding({ top: 2, bottom: 2, left: 0, right: 8 })
                .margin({ top: -2, bottom: -2 })
                .constraintSize({ minHeight: 28 })
                .accessibilityText(managementText(this.interfaceLocale, this.expanded ? 'taskDetail.collapseMessage' : 'taskDetail.expandMessage'))
                .onClick(() => { this.expanded = !this.expanded; })
              }
            }
          }.id('task-user-bubble-' + this.item.id).alignItems(HorizontalAlign.Start).padding({ left: 15, right: 15, top: 11, bottom: 11 })
            .backgroundColor(this.item.ownBubble && this.bubbleFill ? this.bubbleFill : $r('app.color.user_bubble_surface'))
            .borderWidth(0.5).borderColor(this.item.ownBubble && this.bubbleBorder ? this.bubbleBorder : $r('app.color.user_bubble_rim'))
            .borderRadius(20).constraintSize({ maxWidth: '86%' })
        }
      }.width('100%').alignItems(HorizontalAlign.End)
    } else if (this.item.role === 'assistant') {
      Column({ space: 4 }) {
        if (this.item.replyTarget) {
          Button({ type: ButtonType.Normal }) {
            Row({ space: 6 }) {
              if (this.item.replyTarget.authorName) {
                Text(this.item.replyTarget.authorName)
                  .fontSize(12.5 * this.uiScale)
                  .fontWeight(FontWeight.Medium)
                  .fontColor($r('app.color.muted'))
                  .maxLines(1)
              }
              Text(this.item.replyTarget.excerpt)
                .fontSize(12.5 * this.uiScale)
                .fontColor($r('app.color.faint'))
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
                .layoutWeight(1)
            }.width('100%').alignItems(VerticalAlign.Center)
          }
            .id('companion-reply-target-' + this.item.id)
            .width('100%')
            .padding({ left: 8, right: 6, top: 3, bottom: 3 })
            .margin({ bottom: 4 })
            .borderWidth({ left: 2 })
            .borderColor($r('app.color.line'))
            .backgroundColor(Color.Transparent)
            .onClick(() => {
              if (this.item.replyTarget?.clientId) this.locateQuote(this.item.replyTarget.clientId);
            })
        }
        this.media()
        if (this.item.messageText || !this.item.media?.length) {
          MessageBody({ value: this.item.messageText ?? this.item.title, cards:this.cards,messageKey:this.item.clientId || this.item.id,
            files: this.files, workdir: this.workdir, remoteHostId: this.remoteHostId, taskId: this.taskId,
            sessionLinkTitles: this.item.sessionLinkTitles, sizes: this.sizes,
            openLink: this.openLink, linked:this.linked, images:{load:this.loadImage, open:this.preview} })
        }
        if (this.item.memoryReceipts?.length) {
          Column({ space: 4 }) {
            if (this.item.memoryReceipts.some((r: MemoryReceiptItem) => r.action === 'read')) {
              if (this.isSharedGuest) {
                Text($r('app.string.memory_read_count', this.item.memoryReceipts.filter((r: MemoryReceiptItem) => r.action === 'read').length))
                  .fontSize(12.5 * this.uiScale)
                  .fontColor($r('app.color.faint'))
              } else {
                Button({ type: ButtonType.Normal }) {
                  Row({ space: 6 }) {
                    SymbolGlyph($r('sys.symbol.doc_text')).fontSize(13).fontColor([$r('app.color.muted')])
                    Text($r('app.string.memory_read_count', this.item.memoryReceipts.filter((r: MemoryReceiptItem) => r.action === 'read').length))
                      .fontSize(12.5 * this.uiScale)
                      .fontColor($r('app.color.muted'))
                    SymbolGlyph($r('sys.symbol.chevron_right')).fontSize(11).fontColor([$r('app.color.faint')])
                  }.alignItems(VerticalAlign.Center)
                }
                  .id('memory-read-receipt-' + this.item.id)
                  .constraintSize({ minHeight: 28 })
                  .padding({ left: 8, right: 8, top: 3, bottom: 3 })
                  .backgroundColor($r('app.color.chip'))
                  .borderRadius(10)
                  .onClick(() => {
                    const reads = (this.item.memoryReceipts || []).filter((r: MemoryReceiptItem) => r.action === 'read');
                    if (reads.length === 1) this.openMemory(reads[0]);
                    else this.readMemoriesOpen = !this.readMemoriesOpen;
                  })
                if (this.readMemoriesOpen) {
                  Column({ space: 4 }) {
                    ForEach((this.item.memoryReceipts || []).filter((r: MemoryReceiptItem) => r.action === 'read'), (rec: MemoryReceiptItem) => {
                      Button({ type: ButtonType.Normal }) {
                        Row({ space: 6 }) {
                          Text(rec.title).fontSize(13 * this.uiScale).fontColor($r('app.color.ink')).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis }).layoutWeight(1)
                          SymbolGlyph($r('sys.symbol.chevron_right')).fontSize(11).fontColor([$r('app.color.faint')])
                        }.width('100%').padding({ left: 10, right: 10 })
                      }
                        .width('100%').constraintSize({ minHeight: 34 })
                        .backgroundColor($r('app.color.panel')).borderRadius(8)
                        .borderWidth(0.5).borderColor($r('app.color.line'))
                        .onClick(() => this.openMemory(rec))
                    }, (rec: MemoryReceiptItem) => 'read:' + (rec.scope || '') + ':' + rec.filename)
                  }.width('100%').margin({ top: 2 })
                }
              }
            }
            ForEach((this.item.memoryReceipts || []).filter((r: MemoryReceiptItem) => r.action === 'write'), (rec: MemoryReceiptItem) => {
              if (this.isSharedGuest) {
                Text($r('app.string.memory_saved_title', rec.title))
                  .fontSize(12.5 * this.uiScale)
                  .fontColor($r('app.color.faint'))
              } else {
                Button({ type: ButtonType.Normal }) {
                  Row({ space: 6 }) {
                    SymbolGlyph($r('sys.symbol.doc_text')).fontSize(13).fontColor([$r('app.color.muted')])
                    Text($r('app.string.memory_saved_title', rec.title))
                      .fontSize(12.5 * this.uiScale)
                      .fontColor($r('app.color.muted'))
                      .maxLines(1)
                      .textOverflow({ overflow: TextOverflow.Ellipsis })
                      .flexShrink(1)
                    SymbolGlyph($r('sys.symbol.chevron_right')).fontSize(11).fontColor([$r('app.color.faint')])
                  }.alignItems(VerticalAlign.Center).constraintSize({ maxWidth: '100%' })
                }
                  .id('memory-write-receipt-' + rec.filename)
                  .constraintSize({ minHeight: 28, maxWidth: '100%' })
                  .padding({ left: 8, right: 8, top: 3, bottom: 3 })
                  .backgroundColor($r('app.color.chip'))
                  .borderRadius(10)
                  .onClick(() => this.openMemory(rec))
              }
            }, (rec: MemoryReceiptItem) => 'write:' + (rec.scope || '') + ':' + rec.filename)
          }.width('100%').alignItems(HorizontalAlign.Start).margin({ top: 4 })
        }
        if (this.item.botStartedTasks?.length) {
          Column({ space: 4 }) {
            ForEach(this.item.botStartedTasks, (started: BotStartedTaskItem) => {
              Row({ space: 6 }) {
                Text('↳')
                  .fontSize(13 * this.uiScale)
                  .fontColor($r('app.color.muted'))
                  .flexShrink(0)
                Text(started.created ? $r('app.string.companion_started_one') : $r('app.string.companion_handed_to_one'))
                  .fontSize(13 * this.uiScale)
                  .fontColor($r('app.color.muted'))
                  .maxLines(1)
                  .flexShrink(0)
                Text(started.title || $r('app.string.companion_started_untitled'))
                  .fontSize(13 * this.uiScale)
                  .fontWeight(FontWeight.Medium)
                  .fontColor($r('app.color.ink'))
                  .maxLines(1)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
                  .flexShrink(1)
                if (this.linkedTaskStatusLabel(started.status)) {
                  Text('·').fontSize(12.5 * this.uiScale).fontColor($r('app.color.faint')).flexShrink(0)
                  if (this.linkedTaskDotColor(started.status)) {
                    Row().width(6).height(6).borderRadius(3).backgroundColor(this.linkedTaskDotColor(started.status)!).flexShrink(0)
                  }
                  Text(this.linkedTaskStatusLabel(started.status)!)
                    .fontSize(12.5 * this.uiScale)
                    .fontColor($r('app.color.muted'))
                    .maxLines(1)
                    .flexShrink(0)
                }
                SymbolGlyph($r('sys.symbol.chevron_right'))
                  .fontSize(12)
                  .fontColor([$r('app.color.faint')])
                  .flexShrink(0)
              }
                .id('companion-started-task-' + started.sessionId)
                .width('100%')
                .constraintSize({ minHeight: 30 })
                .padding({ top: 3, bottom: 3 })
                .clip(true)
                .alignItems(VerticalAlign.Center)
                .onClick(() => this.openOriginTask(started.sessionId))
            }, (started: BotStartedTaskItem) => started.sessionId + ':' + started.title + ':' + (started.status || ''))
          }.width('100%').alignItems(HorizontalAlign.Start).margin({ top: 4 })
        }
        if (this.isCompanion && this.item.botTaskResults?.length) {
          Column({ space: 6 }) {
            ForEach(this.item.botTaskResults, (resultCard: CompanionTaskInfo) => {
              CompanionTaskResultCardView({
                card: resultCard,
                attached: true,
                openOriginTask: this.openOriginTask,
                openLink: this.openLink,
              })
            }, (resultCard: CompanionTaskInfo) => resultCard.resultKey || resultCard.delegationId)
          }.width('100%').alignItems(HorizontalAlign.Start).margin({ top: 6 })
        }
      }.alignItems(HorizontalAlign.Start).width('100%')
    } else if (this.item.role === 'error') {
      TaskErrorCard({
        cardId: 'task-error-message-' + this.item.id,
        rawError: this.item.rawError || this.item.title,
        reason: this.item.errorReason || '',
        linked: this.linked,
      })
    } else {
      Column({ space: 4 }) {
        Button({ type: ButtonType.Normal }) {
          Row({ space: 8 }) {
            DisclosureChevron({ expanded: this.expanded, glyphSize: 13, boxSize: 20 })
            Text(this.activityLabel()).fontSize(13 * this.uiScale).fontWeight(FontWeight.Medium).fontColor($r('app.color.muted'))
            Text(this.item.title).maxLines(1).layoutWeight(1).textOverflow({ overflow: TextOverflow.Ellipsis })
              .fontSize(14 * this.uiScale).fontColor($r('app.color.ink'))
          }.width('100%')
        }.width('100%').height(44).backgroundColor(Color.Transparent).onClick(() => {
          animateMotion(this.getUIContext(), MOTION_BASE_MS, () => { this.expanded = !this.expanded; });
        })
        if (this.expanded) {
          Text(this.item.detail || this.item.title).fontSize(14 * this.messageScale).lineHeight(20 * this.messageScale).fontColor($r('app.color.ink')).copyOption(CopyOptions.LocalDevice)
            .transition(disclosureTransition())
        }
      }.alignItems(HorizontalAlign.Start).width('100%').padding({ left: 12, top: 3, bottom: 3 })
        .borderWidth({ left: 2 }).borderColor($r('app.color.line'))
    }
  }
}

@Component
export struct InteractionPanel {
  @StorageProp('uiTypeScale') private uiScale: number = 1;
  @Prop card: Card = { id: '', revision: 0, kind: '', title: '', detail: '', questions: [] };
  @Prop available: boolean = true;
  openLink: (url: string) => void = () => {};
  @State armed: string = '';
  @State showPlan: boolean = false;
  decide: (choice: string, key?: string) => void = () => {};

  @Builder
  planReader() {
    Column({ space: 12 }) {
      Text(this.card.title).fontSize(20 * this.uiScale).fontWeight(FontWeight.Medium).fontColor($r('app.color.ink'))
      Scroll() { MessageBody({ value: this.card.detail, openLink: this.openLink }) }
        .layoutWeight(1).width('100%').align(Alignment.TopStart)
      Row({ space: 8 }) {
        PillAction({ label: $r('app.string.deny'), available: this.available, onTap: () => this.decide('deny') })
        PillAction({ label: $r('app.string.approve_plan'), prominent: true, available: this.available, onTap: () => this.decide('allow') })
      }
    }.width('100%').height('100%').padding(16).backgroundColor($r('app.color.canvas'))
  }

  build() {
    Column({ space: 10 }) {
      Text(this.armed && this.card.approvalKey === this.armed ? $r('app.string.review_risk') : this.card.title).fontSize(16 * this.uiScale).fontWeight(FontWeight.Medium).fontColor($r('app.color.ink'))
      Scroll() {
        Column({ space: 8 }) {
          if (this.armed && this.card.approvalKey === this.armed) {
            Text($r('app.string.risk_notice')).fontSize(15 * this.uiScale).fontWeight(FontWeight.Bold).fontColor($r('app.color.warning'))
          }
          if (this.card.risk) { Text(this.card.risk).fontSize(15 * this.uiScale).fontWeight(FontWeight.Medium).fontColor($r('app.color.warning')) }
          if (this.card.code) { Text(this.card.code).fontFamily('monospace').fontSize(14 * this.uiScale).padding(8).backgroundColor($r('app.color.chip')).copyOption(CopyOptions.LocalDevice) }
          if (this.card.kind === 'plan_review') {
            Text(this.card.detail).fontSize(16 * this.uiScale).maxLines(3).textOverflow({ overflow: TextOverflow.Ellipsis })
            PillAction({ label: $r('app.string.expand_plan'), onTap: () => { this.showPlan = true; } })
              .bindSheet($$this.showPlan, this.planReader, { height: SheetSize.LARGE, showClose: true, dragBar: true, radius: { topLeft: 24, topRight: 24, bottomLeft: 0, bottomRight: 0 } })
          } else if (this.card.detail) {
            Text(this.card.detail).width('100%').fontSize(14 * this.uiScale).fontColor($r('app.color.muted')).copyOption(CopyOptions.LocalDevice)
          }
        }.width('100%').alignItems(HorizontalAlign.Start)
      }.constraintSize({ maxHeight: this.showPlan ? '80%' : '55%' }).width('100%')
      if (this.card.kind === 'permission' || this.card.kind === 'plan_review') {
        Row({ space: 8 }) {
          PillAction({ label: $r('app.string.deny'), available: this.available, onTap: () => this.decide('deny') })
          PillAction({ label: this.card.kind === 'permission' ? (this.card.approvalKey && this.armed === this.card.approvalKey ? $r('app.string.confirm_risk') : $r('app.string.allow_once')) : $r('app.string.approve_plan'),
            prominent: true, available: this.available, onTap: () => {
              if (this.card.approvalKey && this.armed !== this.card.approvalKey) { this.armed = this.card.approvalKey; return; }
              const key = this.armed;
              this.armed = '';
              this.decide('allow', key);
            } })
        }
      }
    }.width('100%').alignItems(HorizontalAlign.Start).padding(12).borderRadius(12)
      .borderWidth(1).borderColor($r('app.color.line')).backgroundColor($r('app.color.panel'))
  }
}
