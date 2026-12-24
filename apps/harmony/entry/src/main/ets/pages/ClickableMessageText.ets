import { LengthMetrics } from '@kit.ArkUI';
import { deviceInfo } from '@kit.BasicServicesKit';
import { AnswerImageActions } from '../services/richCards';
import { MessageSpan } from '../services/taskModel';

@Component
export struct ClickableMessageText {
  @Prop @Watch('updateText') spans: MessageSpan[] = [];
  @Prop @Watch('updateText') fontSize: number = 15.5;
  @Prop @Watch('updateText') lineHeight: number = 24.5;
  @Prop @Watch('updateText') baseColor: Resource = $r('app.color.ink');
  @Prop @Watch('updateText') baseWeight: FontWeight = FontWeight.Normal;
  @Prop fillWidth: boolean = true;
  @Prop messageKey: string = '';
  images?: AnswerImageActions;
  openLink: (url: string) => void = () => {};
  private controller: TextController = new TextController();
  private mounted: boolean = false;

  private updateText(): void {
    if (!this.mounted) return;
    const styles: StyleOptions[] = [];
    let value = '';
    for (const s of this.spans) {
      const start = value.length;
      const length = s.text.length;
      value += s.text;
      if (!length) continue;
      styles.push({
        start,
        length,
        styledKey: StyledStringKey.FONT,
        styledValue: new TextStyle({
          fontColor: s.code ? $r('app.color.faint') : s.sessionLink ? $r('app.color.ink') : this.baseColor,
          fontSize: LengthMetrics.fp(s.code ? Math.max(12, this.fontSize - 1.5) : s.sessionLink ? Math.max(13, this.fontSize - 1) : this.fontSize),
          fontWeight: s.bold ? FontWeight.Bold : s.sessionLink ? FontWeight.Medium : this.baseWeight,
          fontStyle: s.italic || s.math ? FontStyle.Italic : FontStyle.Normal,
          fontFamily: s.code ? 'monospace' : s.math ? 'serif' : 'sans-serif',
        }),
      });
      if (s.sessionLink && deviceInfo.sdkApiVersion >= 14) {
        styles.push({
          start,
          length,
          styledKey: StyledStringKey.BACKGROUND_COLOR,
          styledValue: new BackgroundColorStyle({ color: $r('app.color.chip'), radius: 6 }),
        });
      }
      if (s.url) {
        const targetUrl = s.url;
        const spanImageFile = s.image && s.imageFile ? s.imageFile : undefined;
        styles.push({
          start,
          length,
          styledKey: StyledStringKey.DECORATION,
          styledValue: new DecorationStyle({ type: TextDecorationType.Underline }),
        });
        styles.push({
          start,
          length,
          styledKey: StyledStringKey.GESTURE,
          styledValue: new GestureStyle({
            onClick: () => {
              if (spanImageFile && this.images) {
                this.images.open({
                  path: spanImageFile.path,
                  previewPath: spanImageFile.previewPath,
                  name: spanImageFile.name,
                  image: true,
                  mimeType: spanImageFile.mimeType || 'image/*',
                  messageId: this.messageKey || 'inline',
                }, '');
              } else {
                this.openLink(targetUrl);
              }
            },
          }),
        });
      } else if (s.strike) {
        styles.push({
          start,
          length,
          styledKey: StyledStringKey.DECORATION,
          styledValue: new DecorationStyle({ type: TextDecorationType.LineThrough }),
        });
      }
    }
    if (value) {
      styles.push({
        start: 0,
        length: value.length,
        styledKey: StyledStringKey.LINE_HEIGHT,
        styledValue: new LineHeightStyle(LengthMetrics.fp(this.lineHeight)),
      });
    }
    this.controller.setStyledString(new StyledString(value, styles));
  }

  onWillApplyTheme(_theme: Theme): void { this.updateText(); }

  build() {
    Text(undefined, { controller: this.controller })
      .width(this.fillWidth ? '100%' : undefined)
      .wordBreak(WordBreak.BREAK_WORD)
      .copyOption(CopyOptions.LocalDevice)
      .onAppear(() => { this.mounted = true; this.updateText(); })
      .onDisAppear(() => { this.mounted = false; })
  }
}
