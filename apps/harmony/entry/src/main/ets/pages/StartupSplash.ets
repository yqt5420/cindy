import { curves } from '@kit.ArkUI';

import { resolveLoginStage } from '../services/protocol.generated';
import {
  resolveLoginHandoffSchedule,
  resolveSplashBrandOffset,
  SplashStageLayout,
  STARTUP_EASING,
  STARTUP_TIMING,
} from '../services/startupTransition';
import { AfterEditorLayout } from './AfterEditorLayout';
import { EASE_OUT, HIGH_REFRESH_RATE, isMotionReduced } from './Motion';

const BRAND_MOVE_CURVE: ICurve = curves.cubicBezierCurve(
  STARTUP_EASING.brandMove[0],
  STARTUP_EASING.brandMove[1],
  STARTUP_EASING.brandMove[2],
  STARTUP_EASING.brandMove[3]
);

@Component
export struct StartupSplash {
  @Prop stageWidth: number = 375;
  @Prop stageHeight: number = 740;
  @Prop topInset: number = 0;
  @Prop bottomInset: number = 0;
  @Prop @Watch('phaseChanged') phase: string = 'splash';
  @Prop @Watch('accountHintChanged') hasAccountHint: boolean = false;
  @Prop showSlowSpinner: boolean = false;
  onBridgeHidden: () => void = () => {};
  onLoginCardReveal: () => void = () => {};
  onFinished: () => void = () => {};

  @State private measuredWidth: number = 0;
  @State private measuredHeight: number = 0;
  @State private bridgeMounted: boolean = true;
  @State private bridgeOpacity: number = 1;
  @State private bridgeScale: number = 1;
  @State private overlayOpacity: number = 1;
  @State private overlayScale: number = 1;
  @State private heroOpacity: number = 0.72;
  @State private heroScale: number = 0.94;
  @State private heroOffsetY: number = 8;
  @State private wordOpacity: number = 0;
  @State private wordOffsetY: number = 12;
  @State private sloganOpacity: number = 0;
  @State private sloganOffsetY: number = 6;
  @State private clusterOffsetY: number = 0;

  private timers: number[] = [];
  private entranceStarted: boolean = false;
  private sloganRevealed: boolean = false;
  private exitStarted: boolean = false;
  private finishReported: boolean = false;
  private bridgeNotified: boolean = false;
  private disposed: boolean = false;
  private cachedStageW: number = -1;
  private cachedStageH: number = -1;
  private cachedStage?: SplashStageLayout = undefined;

  private effectiveStageWidth(): number {
    const raw = this.measuredWidth > 0 ? this.measuredWidth : this.stageWidth;
    return Math.max(240, Math.min(440, raw));
  }

  private effectiveUsableHeight(): number {
    if (this.measuredHeight > 0) {
      return Math.max(320, this.measuredHeight - this.topInset - this.bottomInset);
    }
    return Math.max(320, this.stageHeight);
  }

  private currentStage(): SplashStageLayout {
    const w = this.effectiveStageWidth();
    const h = this.effectiveUsableHeight();
    if (this.cachedStage && this.cachedStageW === w && this.cachedStageH === h) {
      return this.cachedStage;
    }
    const next = resolveLoginStage(w, h) as SplashStageLayout;
    this.cachedStageW = w;
    this.cachedStageH = h;
    this.cachedStage = next;
    return next;
  }

  private computeSplashOffset(): number {
    return resolveSplashBrandOffset(this.currentStage(), this.effectiveUsableHeight());
  }

  private scheduleTimer(fn: () => void, delayMs: number): void {
    const id = setTimeout(() => {
      const idx = this.timers.indexOf(id);
      if (idx >= 0) this.timers.splice(idx, 1);
      if (!this.disposed) fn();
    }, delayMs);
    this.timers.push(id);
  }

  private clearTimers(): void {
    while (this.timers.length > 0) {
      clearTimeout(this.timers.pop()!);
    }
  }

  private notifyBridgeHidden(): void {
    if (this.bridgeNotified) return;
    this.bridgeNotified = true;
    this.onBridgeHidden();
  }

  private completeOnce(): void {
    if (this.finishReported) return;
    this.finishReported = true;
    this.notifyBridgeHidden();
    this.clearTimers();
    this.onFinished();
  }

  aboutToAppear(): void {
    this.clusterOffsetY = this.computeSplashOffset();
    if (isMotionReduced()) {
      this.bridgeMounted = false;
      this.bridgeOpacity = 0;
      this.heroOpacity = 1;
      this.heroScale = 1;
      this.heroOffsetY = 0;
      this.wordOpacity = 1;
      this.wordOffsetY = 0;
      this.sloganOpacity = 1;
      this.sloganOffsetY = 0;
      this.notifyBridgeHidden();
      if (this.phase !== 'splash') {
        this.phaseChanged();
      }
      return;
    }
    this.getUIContext().postFrameCallback(new AfterEditorLayout(() => {
      if (!this.disposed) this.startEntrance();
    }));
    // Fallback in case the idle frame callback is deferred during cold start.
    this.scheduleTimer(() => {
      if (!this.entranceStarted) this.startEntrance();
    }, 48);
  }

  aboutToDisappear(): void {
    this.disposed = true;
    this.clearTimers();
  }

  private startEntrance(): void {
    if (this.entranceStarted || this.disposed) return;
    this.entranceStarted = true;
    const ui = this.getUIContext();
    this.notifyBridgeHidden();

    ui.animateTo({
      duration: STARTUP_TIMING.bridgeFadeMs,
      curve: EASE_OUT,
      expectedFrameRateRange: HIGH_REFRESH_RATE,
      onFinish: () => {
        if (!this.disposed) this.bridgeMounted = false;
      }
    }, () => {
      this.bridgeOpacity = 0;
      this.bridgeScale = 1.05;
    });
    this.scheduleTimer(() => {
      this.bridgeMounted = false;
    }, STARTUP_TIMING.bridgeFadeMs + 60);

    ui.animateTo({
      duration: STARTUP_TIMING.heroBloomMs,
      curve: EASE_OUT,
      expectedFrameRateRange: HIGH_REFRESH_RATE,
    }, () => {
      this.heroOpacity = 1;
      this.heroScale = 1;
      this.heroOffsetY = 0;
    });

    this.scheduleTimer(() => {
      this.getUIContext().animateTo({
        duration: STARTUP_TIMING.wordmarkInMs,
        curve: EASE_OUT,
        expectedFrameRateRange: HIGH_REFRESH_RATE,
      }, () => {
        this.wordOpacity = 1;
        this.wordOffsetY = 0;
      });
    }, STARTUP_TIMING.wordmarkDelayMs);

    this.scheduleTimer(() => {
      if (this.hasAccountHint && this.phase === 'splash') {
        this.revealSplashSlogan();
      }
    }, STARTUP_TIMING.sloganDelayMs);
  }

  private revealSplashSlogan(): void {
    if (this.sloganRevealed || this.disposed) return;
    this.sloganRevealed = true;
    this.getUIContext().animateTo({
      duration: STARTUP_TIMING.sloganInMs,
      curve: EASE_OUT,
      expectedFrameRateRange: HIGH_REFRESH_RATE,
    }, () => {
      this.sloganOpacity = 1;
      this.sloganOffsetY = 0;
    });
  }

  private accountHintChanged(): void {
    if (this.hasAccountHint && this.entranceStarted && this.phase === 'splash') {
      this.revealSplashSlogan();
    }
  }

  private phaseChanged(): void {
    if (this.exitStarted || this.disposed) return;
    if (this.phase === 'exit-home') {
      this.exitStarted = true;
      if (isMotionReduced()) {
        this.completeOnce();
        return;
      }
      if (!this.entranceStarted) this.startEntrance();
      this.bridgeMounted = false;
      this.bridgeOpacity = 0;
      this.getUIContext().animateTo({
        duration: STARTUP_TIMING.homeExitMs,
        curve: EASE_OUT,
        expectedFrameRateRange: HIGH_REFRESH_RATE,
        onFinish: () => this.completeOnce(),
      }, () => {
        this.overlayOpacity = 0;
        this.overlayScale = 1.045;
      });
      this.scheduleTimer(() => this.completeOnce(), STARTUP_TIMING.homeExitMs + 90);
      return;
    }

    if (this.phase === 'handoff-login') {
      this.exitStarted = true;
      if (isMotionReduced()) {
        this.onLoginCardReveal();
        this.completeOnce();
        return;
      }
      if (!this.entranceStarted) this.startEntrance();
      const schedule = resolveLoginHandoffSchedule(false);
      // Settle hero & wordmark to crisp full opacity before gliding to LoginBrand coordinates.
      this.getUIContext().animateTo({
        duration: 120,
        curve: EASE_OUT,
        expectedFrameRateRange: HIGH_REFRESH_RATE,
      }, () => {
        this.heroOpacity = 1;
        this.heroScale = 1;
        this.heroOffsetY = 0;
        this.wordOpacity = 1;
        this.wordOffsetY = 0;
      });

      this.scheduleTimer(() => {
        this.getUIContext().animateTo({
          duration: schedule.moveMs,
          curve: BRAND_MOVE_CURVE,
          expectedFrameRateRange: HIGH_REFRESH_RATE,
        }, () => {
          this.clusterOffsetY = 0;
        });
      }, schedule.moveDelayMs);

      // Once the brand cluster lands on LoginBrand's exact coordinates, crossfade the
      // overlay out while Index glides the login card upward and fades in the slogan.
      this.scheduleTimer(() => {
        this.onLoginCardReveal();
        this.getUIContext().animateTo({
          duration: schedule.overlayFadeMs,
          curve: EASE_OUT,
          expectedFrameRateRange: HIGH_REFRESH_RATE,
          onFinish: () => this.completeOnce(),
        }, () => {
          this.overlayOpacity = 0;
        });
      }, schedule.overlayFadeDelayMs);

      this.scheduleTimer(() => this.completeOnce(), schedule.totalMs + 160);
    }
  }

  build() {
    Stack({ alignContent: Alignment.Top }) {
      // Themed brand stage matching LoginBrand coordinates pixel-for-pixel.
      Stack({ alignContent: Alignment.Top }) {
        Stack({ alignContent: Alignment.TopStart }) {
          // Brand cluster: Cindy illustration + CINDY wordmark (+ slogan on logged-in launch)
          Stack({ alignContent: Alignment.TopStart }) {
            Image($r('app.media.login_hero'))
              .objectFit(ImageFit.Contain)
              .width(this.currentStage().cindy.w * this.currentStage().scale)
              .height(this.currentStage().cindy.h * this.currentStage().scale)
              .position({
                x: this.currentStage().cindy.x * this.currentStage().scale,
                y: this.currentStage().cindy.y * this.currentStage().scale,
              })
              .opacity(this.heroOpacity)
              .scale({ x: this.heroScale, y: this.heroScale })
              .translate({ y: this.heroOffsetY })
              .accessibilityLevel('no')

            Image($r('app.media.login_wordmark'))
              .objectFit(ImageFit.Contain)
              .width(this.currentStage().word.w * this.currentStage().scale)
              .height(this.currentStage().word.h * this.currentStage().scale)
              .position({
                x: this.currentStage().word.x * this.currentStage().scale,
                y: this.currentStage().word.y * this.currentStage().scale,
              })
              .opacity(this.wordOpacity)
              .translate({ y: this.wordOffsetY })
              .accessibilityLevel('no')

            if (this.hasAccountHint && this.phase !== 'handoff-login') {
              Image($r('app.media.login_slogan'))
                .objectFit(ImageFit.Contain)
                .width(this.currentStage().slogan.w * this.currentStage().scale)
                .height(this.currentStage().slogan.h * this.currentStage().scale)
                .position({
                  x: this.currentStage().slogan.x * this.currentStage().scale,
                  y: this.currentStage().slogan.y * this.currentStage().scale,
                })
                .opacity(this.sloganOpacity)
                .translate({ y: this.sloganOffsetY })
                .accessibilityLevel('no')
            }
          }
          .width('100%')
          .height('100%')
          .translate({ y: this.clusterOffsetY })

          if (this.showSlowSpinner && this.phase === 'splash') {
            LoadingProgress()
              .width(24)
              .height(24)
              .color($r('app.color.muted'))
              .position({
                x: this.effectiveStageWidth() / 2 - 12,
                y: (this.currentStage().word.y + this.currentStage().word.h) * this.currentStage().scale + this.clusterOffsetY + 26,
              })
              .accessibilityText($r('app.string.connecting'))
          }
        }
        .width(this.effectiveStageWidth())
        .height('100%')
      }
      .width('100%')
      .height('100%')
      .padding({ top: this.topInset, bottom: this.bottomInset })
      .backgroundColor($r('app.color.login_bg'))
      .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
      .scale({ x: this.overlayScale, y: this.overlayScale })

      // Native start-window bridge matching module.json5 startWindowBackground (#DF0C27) + login_hero.
      if (this.bridgeMounted) {
        Stack({ alignContent: Alignment.Center }) {
          Image($r('app.media.login_hero'))
            .objectFit(ImageFit.Contain)
            .width(144)
            .height(144)
            .accessibilityLevel('no')
        }
        .width('100%')
        .height('100%')
        .backgroundColor($r('app.color.brand_splash'))
        .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
        .opacity(this.bridgeOpacity)
        .scale({ x: this.bridgeScale, y: this.bridgeScale })
        .hitTestBehavior(HitTestMode.None)
      }
    }
    .width('100%')
    .height('100%')
    .opacity(this.overlayOpacity)
    .zIndex(1000)
    .hitTestBehavior(this.phase === 'splash' ? HitTestMode.Block : HitTestMode.None)
    .accessibilityGroup(true)
    .accessibilityText('Cindy')
    .onAreaChange((_: Area, area: Area) => {
      const nextW = Number(area.width);
      const nextH = Number(area.height);
      if (nextW > 0 && nextH > 0 && (nextW !== this.measuredWidth || nextH !== this.measuredHeight)) {
        this.measuredWidth = nextW;
        this.measuredHeight = nextH;
        if (!this.exitStarted) {
          this.clusterOffsetY = this.computeSplashOffset();
        }
      }
    })
  }
}
