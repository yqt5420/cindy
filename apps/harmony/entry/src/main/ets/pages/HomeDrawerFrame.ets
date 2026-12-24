import { DrawerInsets } from './homeDrawerInsets';
import { drawerSpringCurve, hapticTick, HIGH_REFRESH_RATE, isMotionReduced } from './Motion';

const EDGE_WIDTH = 24;
const PANEL_CORNERS: BorderRadiuses = { topLeft: 0, bottomLeft: 0, topRight: 12, bottomRight: 12 };

@Component
export struct HomeDrawerFrame {
  @Link @Watch('settle') open: boolean;
  @Prop edgeEnabled: boolean = false;
  closed: () => void = () => {};
  @Prop pageTop: number = 0;
  @Prop pageBottom: number = 0;
  @Prop menuInsets: DrawerInsets = { left: 0, top: 0, right: 0, bottom: 0 };
  @Prop keyboardShown: boolean = false;
  @BuilderParam page: () => void;
  @BuilderParam menu: () => void;
  @State private widthVp: number = 0;
  @State private progress: number = 0;
  @State private presented: boolean = false;
  private dragging: boolean = false;
  private crossedThreshold: boolean = false;
  private revision: number = 0;
  private releaseVelocityX: number = 0;
  private openAnimTimer: number = -1;
  private shadowRadiusPx: number = 24;
  private shadowOffsetXPx: number = 4;

  private panelWidth(): number {
    const contentWidth = Math.min(320, Math.round(this.widthVp * 0.82));
    return Math.min(this.widthVp, contentWidth + this.menuInsets.left);
  }

  aboutToAppear(): void {
    this.presented = this.open;
    this.progress = this.open ? 1 : 0;
    const ui = this.getUIContext();
    this.shadowRadiusPx = ui.vp2px(24);
    this.shadowOffsetXPx = ui.vp2px(4);
  }

  aboutToDisappear(): void {
    if (this.openAnimTimer !== -1) {
      clearTimeout(this.openAnimTimer);
      this.openAnimTimer = -1;
    }
  }

  private settle(): void {
    if (this.openAnimTimer !== -1) {
      clearTimeout(this.openAnimTimer);
      this.openAnimTimer = -1;
    }
    const open = this.open;
    const target = open ? 1 : 0;
    const velocityX = this.releaseVelocityX;
    this.releaseVelocityX = 0;
    const revision = ++this.revision;
    const wasPresented = this.presented;
    this.dragging = false;
    if (open) this.presented = true;
    const delta = target - this.progress;
    if (Math.abs(delta) < 0.0001) {
      this.progress = target;
      if (!open) {
        this.presented = false;
        this.closed();
      }
      return;
    }
    const reduced = isMotionReduced();
    const panel = this.panelWidth();
    const normalizedVelocity = !reduced && panel > 0 && Math.abs(delta) > 0.001
      ? Math.max(-12, Math.min(12, (velocityX / panel) / delta))
      : 0;
    const onFinish = () => {
      if (revision === this.revision && !this.open) {
        this.presented = false;
        this.closed();
      }
    };
    const param: AnimateParam = reduced
      ? { duration: 0, onFinish }
      : {
          curve: drawerSpringCurve(normalizedVelocity),
          finishCallbackType: FinishCallbackType.LOGICALLY,
          expectedFrameRateRange: HIGH_REFRESH_RATE,
          onFinish
        };
    if (!wasPresented && open && !reduced) {
      // Let ArkUI mount the panel at progress=0 on this frame before animating in.
      this.openAnimTimer = setTimeout(() => {
        this.openAnimTimer = -1;
        if (revision === this.revision && this.open) {
          this.getUIContext().animateTo(param, () => { this.progress = target; });
        }
      }, 16);
      return;
    }
    this.getUIContext().animateTo(param, () => { this.progress = target; });
  }

  private judgeDrag(info: GestureInfo, event: BaseGestureEvent): GestureJudgeResult {
    if (info.tag !== 'home-drawer-pan' || this.open) return GestureJudgeResult.CONTINUE;
    const pan = event as PanGestureEvent;
    const finger = pan.fingerList[0];
    if (!this.edgeEnabled || !finger || pan.offsetX <= 0) return GestureJudgeResult.REJECT;
    const startX = finger.localX - pan.offsetX;
    return startX >= 0 && startX <= EDGE_WIDTH ? GestureJudgeResult.CONTINUE : GestureJudgeResult.REJECT;
  }

  private startDrag(event: GestureEvent): void {
    if (this.panelWidth() <= 0) return;
    if (this.openAnimTimer !== -1) {
      clearTimeout(this.openAnimTimer);
      this.openAnimTimer = -1;
    }
    ++this.revision;
    this.releaseVelocityX = 0;
    this.crossedThreshold = false;
    this.dragging = true;
    this.presented = true;
    this.updateDrag(event);
  }

  private updateDrag(event: GestureEvent): void {
    if (!this.dragging) return;
    const width = this.panelWidth();
    this.progress = Math.max(0, Math.min(1, (this.open ? 1 : 0) + event.offsetX / width));
    const direction = this.open ? -1 : 1;
    const pastThreshold = direction * event.offsetX > width / 3;
    if (pastThreshold !== this.crossedThreshold) {
      this.crossedThreshold = pastThreshold;
      hapticTick();
    }
  }

  private finishDrag(event: GestureEvent): void {
    if (!this.dragging) return;
    const direction = this.open ? -1 : 1;
    this.releaseVelocityX = event.velocityX;
    if (direction * event.offsetX > this.panelWidth() / 3 || direction * event.velocityX > 800) {
      this.open = !this.open;
    } else {
      this.settle();
    }
  }

  build() {
    Stack({ alignContent: Alignment.TopStart }) {
      Stack() { this.page() }
        .width('100%').height('100%').padding({top: this.pageTop, bottom: this.pageBottom}).accessibilityLevel(this.open ? 'no-hide-descendants' : 'auto')
      if (this.presented) {
        Button({ type: ButtonType.Normal, stateEffect: false }) {}
          .id('drawer-backdrop').width('100%').height('100%').padding(0)
          .backgroundColor($r('app.color.drawer_scrim')).opacity(this.progress)
          .hitTestBehavior(this.open ? HitTestMode.Default : HitTestMode.None)
          .accessibilityLevel(this.open ? 'yes' : 'no')
          .accessibilityText($r('app.string.close')).onClick(() => { this.open = false; })
        Column() {
          Column() { this.menu() }
            .width('100%').height('100%')
            .padding({
              left: this.menuInsets.left, top: this.menuInsets.top + 24,
              right: Math.max(0, this.menuInsets.right - (this.widthVp - this.panelWidth())),
              bottom: this.keyboardShown ? 0 : this.menuInsets.bottom
            })
            .borderRadius(PANEL_CORNERS).clip(true)
        }
          .id('home-drawer-panel').width(this.panelWidth()).height('100%')
          .backgroundColor($r('app.color.panel')).borderRadius(PANEL_CORNERS)
          .shadow({ radius: this.shadowRadiusPx, offsetX: this.shadowOffsetXPx,
            offsetY: 0, color: $r('app.color.drawer_shadow') })
          .translate({ x: (this.progress - 1) * this.panelWidth() })
          .hitTestBehavior(this.open ? HitTestMode.Default : HitTestMode.None)
          .accessibilityLevel(this.open ? 'auto' : 'no-hide-descendants')
      }
    }.width('100%').height('100%').clip(true)
      .onAreaChange((_old: Area, area: Area) => { this.widthVp = Number(area.width); })
      .priorityGesture(PanGesture({ direction: PanDirection.Horizontal, distance: 5 }).tag('home-drawer-pan')
        .onActionStart((event: GestureEvent) => { this.startDrag(event); })
        .onActionUpdate((event: GestureEvent) => { this.updateDrag(event); })
        .onActionEnd((event: GestureEvent) => { this.finishDrag(event); })
        .onActionCancel(() => { if (this.dragging) this.settle(); }))
      .onGestureJudgeBegin((info: GestureInfo, event: BaseGestureEvent) => this.judgeDrag(info, event))
  }
}
