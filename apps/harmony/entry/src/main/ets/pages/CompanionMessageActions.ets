import { drawing } from '@kit.ArkGraphics2D';
import { deviceInfo, pasteboard } from '@kit.BasicServicesKit';
import { animateMotion, badgeSwapTransition, hapticLight, MOTION_FAST_MS } from './Motion';

const glyphFilterCache: Map<string, drawing.ColorFilter> = new Map();
let glyphThemeEpoch: number = 0;

export function clearGlyphFilterCache(): void {
  glyphFilterCache.clear();
  glyphThemeEpoch++;
  AppStorage.setOrCreate('glyphThemeEpoch', glyphThemeEpoch);
}

export function resolveGlyphColorFilter(ui: UIContext, tint: ResourceColor, epoch: number): drawing.ColorFilter | undefined {
  if (deviceInfo.sdkApiVersion < 21) return undefined;
  if (typeof tint !== 'object' || tint === null) return undefined;
  const res = tint as Resource;
  if (typeof res.id !== 'number') return undefined;
  const key = epoch.toString() + ':' + res.id.toString();
  const cached = glyphFilterCache.get(key);
  if (cached) return cached;
  try {
    const raw = ui.getHostContext()?.resourceManager.getColorSync(res.id);
    if (raw === undefined) return undefined;
    const filter = drawing.ColorFilter.createBlendModeColorFilter({
      alpha: (raw >>> 24) & 0xff,
      red: (raw >>> 16) & 0xff,
      green: (raw >>> 8) & 0xff,
      blue: raw & 0xff
    }, drawing.BlendMode.SRC_IN);
    glyphFilterCache.set(key, filter);
    return filter;
  } catch {
    return undefined;
  }
}

@Component
export struct MessageActionGlyph {
  @StorageProp('glyphThemeEpoch') private themeEpoch: number = 0;
  @Prop icon: Resource;
  @Prop subdued: boolean = false;
  @Prop glyphSize: number = 14;
  @Prop tint: ResourceColor = $r('app.color.muted');

  private filter(): drawing.ColorFilter | undefined {
    return resolveGlyphColorFilter(this.getUIContext(), this.subdued ? $r('app.color.faint') : this.tint, this.themeEpoch);
  }

  build() {
    if (deviceInfo.sdkApiVersion >= 21 && this.filter()) {
      Image(this.icon)
        .width(this.glyphSize)
        .height(this.glyphSize)
        .supportSvg2(true)
        .colorFilter(this.filter()!)
        .accessibilityLevel('no')
    } else {
      Stack() {
        Image(this.icon).width('100%').height('100%')
        Rect().width('100%').height('100%').fill(this.subdued ? $r('app.color.faint') : this.tint).blendMode(BlendMode.SRC_IN)
      }.width(this.glyphSize).height(this.glyphSize).blendMode(BlendMode.SRC_OVER, BlendApplyType.OFFSCREEN).accessibilityLevel('no')
    }
  }
}

@Component
struct DisabledGroupMessageAction {
  @Prop icon: Resource;
  @Prop label: Resource;
  @Prop own: boolean = false;
  @Prop controlId: string = '';

  build() {
    Stack({ alignContent: this.own ? Alignment.TopEnd : Alignment.TopStart }) {
      Button({ type: ButtonType.Normal }) {}
        .width(44).height(44).padding(0).backgroundColor(Color.Transparent)
        .enabled(false).id(this.controlId).accessibilityText(this.label)
      MessageActionGlyph({ icon: this.icon, subdued: true })
        .margin({ top: 8 }).hitTestBehavior(HitTestMode.None).accessibilityLevel('no-hide-descendants')
    }.width(44).height(44)
  }
}

@Component
export struct MessageCopyButton {
  @Prop text: string = '';
  @Prop group: boolean = false;
  @Prop own: boolean = false;
  @Prop controlId: string = 'message-copy';
  @State private copied: boolean = false;
  private copying: boolean = false;
  private resetTimer: number = -1;
  private active: boolean = true;

  aboutToDisappear(): void { this.active = false; clearTimeout(this.resetTimer); }
  aboutToAppear(): void { this.active = true; }

  private async copy(): Promise<void> {
    if (this.copying || !this.text) return;
    this.copying = true;
    try {
      await pasteboard.getSystemPasteboard().setData(pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN, this.text));
      hapticLight();
      if (this.active) {
        animateMotion(this.getUIContext(), MOTION_FAST_MS, () => { this.copied = true; });
        clearTimeout(this.resetTimer);
        this.resetTimer = setTimeout(() => {
          if (this.active) animateMotion(this.getUIContext(), MOTION_FAST_MS, () => { this.copied = false; });
        }, 1500);
      }
    } catch {
      if (this.active) this.getUIContext().getPromptAction().showToast({ message: $r('app.string.copy_failed') });
    } finally { this.copying = false; }
  }

  build() {
    Button({ type: ButtonType.Normal }) {
      if (this.copied) { MessageActionGlyph({ icon: $r('app.media.message_copied') }).transition(badgeSwapTransition()) }
      else { MessageActionGlyph({ icon: $r('app.media.message_copy') }).transition(badgeSwapTransition()) }
    }.width(44).height(44).padding({ top: this.group ? 8 : 0 }).borderRadius(22)
      .align(this.group ? (this.own ? Alignment.TopEnd : Alignment.TopStart) : Alignment.Center).backgroundColor(Color.Transparent)
      .enabled(!!this.text).id(this.controlId)
      .accessibilityText(this.copied ? $r('app.string.copied') : $r('app.string.message_copy')).onClick(() => this.copy())
  }
}

@Component
export struct CompanionMessageActions {
  @Prop group: boolean = false;
  @Prop own: boolean = false;
  @Prop text: string = '';
  @Prop showReply: boolean = false;
  @Prop replyEnabled: boolean = true;
  @Prop showMore: boolean = true;
  @Prop messageId: string = '';
  reply: () => void = () => {};
  @BuilderParam menu: () => void;

  @Styles
  hitTarget() {
    .width(44).height(44).padding({ top: this.group ? 8 : 0 })
    .align(this.group ? (this.own ? Alignment.TopEnd : Alignment.TopStart) : Alignment.Center)
    .backgroundColor(Color.Transparent)
  }

  build() {
    Row() {
      if (this.group && !this.text) {
        DisabledGroupMessageAction({ icon: $r('app.media.message_copy'), label: $r('app.string.message_copy'),
          own: this.own, controlId: 'room-copy-' + this.messageId })
      } else if (this.text) {
        MessageCopyButton({ group: this.group, own: this.own, text: this.text,
          controlId: this.group ? 'room-copy-' + this.messageId : 'message-copy' })
      }
      if (this.showReply && this.group && !this.replyEnabled) {
        DisabledGroupMessageAction({ icon: $r('app.media.message_reply'), label: $r('app.string.room_reply'),
          own: this.own, controlId: 'room-quote-' + this.messageId })
      } else if (this.showReply) {
        Button({ type: ButtonType.Normal }) { MessageActionGlyph({ icon: $r('app.media.message_reply') }) }
          .hitTarget().id(this.group ? 'room-quote-' + this.messageId : 'companion-message-reply')
          .accessibilityText($r('app.string.room_reply')).onClick(this.reply)
      }
      if (this.showMore) {
        Button({ type: ButtonType.Normal }) { MessageActionGlyph({ icon: $r('app.media.message_more') }) }
          .hitTarget().id(this.group ? 'room-more-' + this.messageId : 'message-more')
          .accessibilityText($r('app.string.more_actions')).bindMenu(this.menu)
      }
    }.offset({ x: this.group ? 0 : (this.own ? 2 : -15) })
  }
}
