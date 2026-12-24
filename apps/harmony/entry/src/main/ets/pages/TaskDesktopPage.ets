import { webview } from '@kit.ArkWeb';
import pasteboard from '@ohos.pasteboard';
import {
  Workspace,
  Row as DisplayRow,
  DesktopViewer,
  DesktopInput,
  DesktopPoint,
  DesktopWindowItem,
  DesktopDisplayMode,
  DesktopVideoSettings,
} from '../services/workspace';
import { PillAction } from './Controls';
import { hapticTick } from './Motion';
import { AfterEditorLayout } from './AfterEditorLayout';

interface KeyDef {
  id: string;
  code?: string;
  label: string;
  shifted?: string;
  weight: number;
  control?: boolean;
  action?: 'shift' | 'ctrl' | 'alt' | 'meta' | 'page';
}

interface ParsedStreamStats {
  transport?: string;
  bytesPerSecond?: number;
  rttMs?: number | null;
  fps?: number | null;
  packetLossPercent?: number | null;
}

interface DesktopViewportRect {
  x: number;
  y: number;
  w: number;
  h: number;
}

interface TouchCoord {
  x: number;
  y: number;
}

@Component
struct DesktopDockAction {
  @StorageProp('uiTypeScale') private uiScale: number = 1;
  @Prop icon: Resource = $r('app.media.desktop_keyboard');
  @Prop label: string = '';
  @Prop controlId: string = '';
  @Prop selected: boolean = false;
  @Prop disabled: boolean = false;
  onTap: () => void = () => {};

  build() {
    Column({ space: 4 }) {
      Image(this.icon)
        .width(22)
        .height(22)
        .fillColor('#111111')
      Text(this.label)
        .fontSize(12 * this.uiScale)
        .fontColor('#111111')
        .maxLines(1)
    }
    .id(this.controlId || undefined)
    .layoutWeight(1)
    .height(58)
    .justifyContent(FlexAlign.Center)
    .alignItems(HorizontalAlign.Center)
    .borderRadius(12)
    .backgroundColor(this.selected ? '#E6E6E0' : Color.Transparent)
    .opacity(this.disabled ? 0.38 : 1)
    .onClick(() => {
      if (!this.disabled) this.onTap();
    })
  }
}

@Component
struct DesktopQuickTile {
  @StorageProp('uiTypeScale') private uiScale: number = 1;
  @Prop icon: Resource = $r('app.media.desktop_eye');
  @Prop label: string = '';
  @Prop selected: boolean = false;
  @Prop disabled: boolean = false;
  onTap: () => void = () => {};

  build() {
    Column({ space: 8 }) {
      Image(this.icon)
        .width(22)
        .height(22)
        .fillColor(this.selected ? '#FFFFFF' : '#111111')
      Text(this.label)
        .fontSize(12.5 * this.uiScale)
        .fontWeight(this.selected ? 600 : 400)
        .fontColor(this.selected ? '#FFFFFF' : '#111111')
        .maxLines(1)
    }
    .layoutWeight(1)
    .height(82)
    .justifyContent(FlexAlign.Center)
    .alignItems(HorizontalAlign.Center)
    .borderRadius(14)
    .backgroundColor(this.selected ? '#0F0F0F' : '#EFEFEA')
    .opacity(this.disabled ? 0.4 : 1)
    .onClick(() => {
      if (!this.disabled) this.onTap();
    })
  }
}

@Component
struct DesktopKeyChip {
  @StorageProp('uiTypeScale') private uiScale: number = 1;
  @Prop label: string = '';
  @Prop active: boolean = false;
  onTap: () => void = () => {};

  build() {
    Button(this.label)
      .height(32)
      .padding({ left: 10, right: 10 })
      .borderRadius(8)
      .fontSize(12.5 * this.uiScale)
      .fontWeight(500)
      .fontColor(this.active ? '#FFFFFF' : '#111111')
      .backgroundColor(this.active ? '#111111' : '#EAEAE4')
      .onClick(() => { this.onTap(); })
  }
}

@Component
export struct TaskDesktopPage {
  workspace?: Workspace;
  @Prop deviceId: string = '';
  @Prop hostName: string = '';
  @Prop topInset: number = 0;
  @Prop bottomInset: number = 0;
  @Prop keyboardShown: boolean = false;
  close: () => void = () => {};
  @StorageProp('uiTypeScale') private uiScale: number = 1;

  @State source: string = '';
  @State problem: Resource | undefined = undefined;
  @State canControl: boolean = false;
  @State controlling: boolean = false;
  @State viewOnly: boolean = false;
  @State changing: boolean = false;
  @State inputText: string = '';

  @State private displays: DisplayRow[] = [];
  @State private display: string = '';
  @State private clipboard: boolean = false;
  @State private platform: string = '';
  @State private supportsWindowActions: boolean = false;
  @State private supportsVideoSettings: boolean = false;
  @State private supportsSystemAudio: boolean = false;
  @State private supportsDisplayModes: boolean = false;
  @State private supportsViewerDisplay: boolean = false;
  @State private supportsPrivacyScreen: boolean = false;
  @State private supportsHostMute: boolean = false;

  @State private rtc: boolean = false;
  @State private connected: boolean = false;
  @State private frameReady: boolean = false;
  @State private webReady: boolean = false;
  @State private webHasFallback: boolean = false;
  @State private activePanel: 'none' | 'operations' | 'keyboard' | 'windows' = 'none';
  @State private opsSubpage: 'main' | 'display' | 'security' = 'main';
  @State private inputMode: 'touch' | 'pointer' = 'touch';
  @State private audioEnabled: boolean = true;
  @State private autoFitEnabled: boolean = false;
  @State private showMouseButtons: boolean = false;
  @State private privacyEnabled: boolean = false;
  @State private hostMuteEnabled: boolean = false;

  @State private videoFps: number = 30;
  @State private videoQuality: 'auto' | 'saver' | 'hd' = 'auto';
  @State private videoBusy: boolean = false;
  @State private displayModes: DesktopDisplayMode[] = [];
  @State private modesLoading: boolean = false;
  @State private modesExpanded: boolean = false;

  @State private windowsList: DesktopWindowItem[] = [];
  @State private windowsLoading: boolean = false;
  @State private windowsFailed: boolean = false;

  @State private modCtrl: boolean = false;
  @State private modAlt: boolean = false;
  @State private modShift: boolean = false;
  @State private modMeta: boolean = false;
  @State private modFn: boolean = false;
  @State private fullKeys: boolean = false;
  @State private keySymbols: boolean = false;
  private keyboardFocusTimer: number = -1;
  private keyboardFocusRetryTimer: number = -1;
  private desktopTextController: TextInputController = new TextInputController();

  @State private zoom: number = 1;
  @State private panX: number = 0;
  @State private panY: number = 0;
  @State private cursorX: number = 0.5;
  @State private cursorY: number = 0.5;
  @State private touchFeedbackVisible: boolean = false;
  @State private touchFeedbackX: number = 0.5;
  @State private touchFeedbackY: number = 0.5;
  @State private leftBtnHeld: boolean = false;
  @State private rightBtnHeld: boolean = false;
  @State private wheelGripOffset: number = 0;

  @State private netTransport: string = 'connecting';
  @State private netBytesPerSec: number = 0;
  @State private netRttMs: number = -1;
  @State private netFps: number = -1;
  @State private netLossPercent: number = -1;

  @State private screenWidth: number = 0;
  @State private screenHeight: number = 0;
  @State private viewWidth: number = 0;
  @State private viewHeight: number = 0;

  private latestMove?: DesktopPoint;
  private moving: boolean = false;
  private pendingScrollX: number = 0;
  private pendingScrollY: number = 0;
  private scrolling: boolean = false;
  private recoveringControl: boolean = false;

  private activeTouches: Map<number, TouchCoord> = new Map();
  private touchStartX: number = 0;
  private touchStartY: number = 0;
  private touchLastX: number = 0;
  private touchLastY: number = 0;
  private touchMoved: boolean = false;
  private touchDragging: boolean = false;
  private holdTimer: number = -1;
  private touchFeedbackTimer: number = -1;

  private multiActive: boolean = false;
  private multiKind: 'none' | 'pinch' | 'scroll' = 'none';
  private multiStartDist: number = 1;
  private multiStartZoom: number = 1;
  private multiStartPanX: number = 0;
  private multiStartPanY: number = 0;
  private multiStartMidX: number = 0;
  private multiStartMidY: number = 0;
  private multiLastMidX: number = 0;
  private multiLastMidY: number = 0;
  private multiStartTime: number = 0;
  private multiMoved: boolean = false;
  private multiScrollAimed: boolean = false;
  private multiRestX: number = 0;
  private multiRestY: number = 0;

  private wheelStartY: number = 0;
  private wheelMoved: boolean = false;
  private wheelHoldTimer: number = -1;

  private viewer: DesktopViewer | undefined;
  private frameTimer: number = -1;
  private lastFrame: number = 0;
  private lastFrameCountAt: number = 0;
  private frameBytesAccum: number = 0;
  private frameCountAccum: number = 0;
  private beatTimer: number = -1;
  private web: webview.WebviewController = new webview.WebviewController();
  private rtcEpoch: number = 0;
  private viewEpoch: number = 0;

  private displayHostName(): string {
    return this.hostName.trim() || '远程电脑';
  }

  private isInteractive(): boolean {
    return this.connected && this.controlling && !this.viewOnly && !this.changing && (this.frameReady || !!this.source || this.rtc);
  }

  private async webValue(expression: string): Promise<string> {
    const value = await this.web.runJavaScript(expression);
    return value.startsWith('"') ? JSON.parse(value) as string : value;
  }

  private desktopRect(): DesktopViewportRect | undefined {
    if (this.viewWidth <= 0 || this.viewHeight <= 0 || this.screenWidth <= 0 || this.screenHeight <= 0) return undefined;
    const fit = Math.min(this.viewWidth / this.screenWidth, this.viewHeight / this.screenHeight);
    const w = this.screenWidth * fit * this.zoom;
    const h = this.screenHeight * fit * this.zoom;
    const x = (this.viewWidth - w) / 2 + this.panX;
    const y = (this.viewHeight - h) / 2 + this.panY;
    return { x, y, w, h };
  }

  private pointFromLocal(lx: number, ly: number, clampInside: boolean = false): DesktopPoint | undefined {
    const r = this.desktopRect();
    if (!r || r.w <= 0 || r.h <= 0) return undefined;
    const px = (lx - r.x) / r.w;
    const py = (ly - r.y) / r.h;
    if (!clampInside && (px < 0 || px > 1 || py < 0 || py > 1)) return undefined;
    return { x: Math.max(0, Math.min(1, px)), y: Math.max(0, Math.min(1, py)) };
  }

  private clampPan(nx: number, ny: number, scale: number): void {
    if (this.viewWidth <= 0 || this.viewHeight <= 0) {
      this.panX = 0;
      this.panY = 0;
      return;
    }
    const fit = (this.screenWidth > 0 && this.screenHeight > 0)
      ? Math.min(this.viewWidth / this.screenWidth, this.viewHeight / this.screenHeight)
      : 1;
    const scaledW = this.screenWidth > 0 ? this.screenWidth * fit * scale : this.viewWidth * scale;
    const scaledH = this.screenHeight > 0 ? this.screenHeight * fit * scale : this.viewHeight * scale;
    const maxX = Math.max(0, (scaledW - this.viewWidth) / 2);
    const maxY = Math.max(0, (scaledH - this.viewHeight) / 2);
    this.panX = Math.max(-maxX, Math.min(maxX, nx));
    this.panY = Math.max(-maxY, Math.min(maxY, ny));
  }

  private syncWebViewLayout(): void {
    if (!this.webReady) return;
    const dw = this.screenWidth > 0 ? this.screenWidth : 1920;
    const dh = this.screenHeight > 0 ? this.screenHeight : 1080;
    const js = 'void setView(' +
      this.zoom.toFixed(4) + ',' +
      this.panX.toFixed(2) + ',' +
      this.panY.toFixed(2) + ',' +
      dw + ',' + dh + ',' +
      JSON.stringify(this.inputMode) + ')';
    this.web.runJavaScript(js).catch(() => {});
  }

  private currentVideoSettings(): DesktopVideoSettings {
    return {
      fps: this.videoFps === 60 ? 60 : 30,
      quality: this.videoQuality,
      audio: this.audioEnabled && this.supportsSystemAudio,
    };
  }

  private async stream(viewer: DesktopViewer): Promise<void> {
    if (!this.webReady || viewer !== this.viewer) return;
    const epoch = ++this.rtcEpoch;
    const valid = (): boolean => epoch === this.rtcEpoch && this.viewer === viewer;
    try {
      this.syncWebViewLayout();
      if (this.source) {
        this.web.runJavaScript('void setFallbackFrame(' + JSON.stringify(this.source) + ')').catch(() => {});
      }
      const servers = await viewer.iceServers();
      if (!valid()) return;
      const wantAudio = this.audioEnabled && this.supportsSystemAudio;
      await this.web.runJavaScript('void setAudioMuted(' + (!wantAudio ? 'true' : 'false') + ')');
      await this.web.runJavaScript('void startStream(' + servers + ',' + (wantAudio ? 'true' : 'false') + ')');
      const start = Date.now();
      while (valid()) {
        await new Promise<void>(resolve => setTimeout(resolve, this.rtc ? 1000 : 250));
        if (!valid()) return;
        const state = await this.webValue('streamState()');
        if (!valid()) return;
        if (state === 'failed' || (!this.rtc && Date.now() - start > 18000)) break;
        if (state === 'playing') {
          if (!this.rtc) {
            this.rtc = true;
            this.frameReady = true;
          }
          await this.pollRtcStats(viewer, epoch);
          continue;
        }
        if (this.rtc) {
          await this.pollRtcStats(viewer, epoch);
          continue;
        }
        const offer = await this.webValue('takeOffer()');
        if (offer && valid()) {
          const settings = this.supportsVideoSettings ? this.currentVideoSettings() : undefined;
          const sdp = await viewer.offer(offer, settings);
          if (valid()) await this.web.runJavaScript('void answerStream(' + JSON.stringify(sdp) + ')');
        }
      }
    } catch (error) {
      const failure = error as Error;
      if (valid() && failure?.message === 'DESKTOP_LOCK_SCREEN_SERVICE_REQUIRED') {
        this.fail(failure);
        return;
      }
    }
    if (valid()) {
      if (this.rtc) this.lastFrame = Date.now();
      this.rtc = false;
      this.netTransport = 'screenshots';
      this.netFps = -1;
      this.netLossPercent = -1;
      this.web.runJavaScript('closeStream()').catch(() => {});
    }
  }

  private async pollRtcStats(viewer: DesktopViewer, epoch: number): Promise<void> {
    if (epoch !== this.rtcEpoch || this.viewer !== viewer || !this.webReady) return;
    try {
      const raw = await this.webValue('readStats()');
      if (epoch !== this.rtcEpoch || this.viewer !== viewer || !raw) return;
      const stats = JSON.parse(raw) as ParsedStreamStats;
      if (typeof stats.transport === 'string') this.netTransport = stats.transport;
      if (typeof stats.bytesPerSecond === 'number' && Number.isFinite(stats.bytesPerSecond)) {
        this.netBytesPerSec = Math.max(0, stats.bytesPerSecond);
      }
      this.netRttMs = typeof stats.rttMs === 'number' && Number.isFinite(stats.rttMs) ? Math.round(stats.rttMs) : -1;
      this.netFps = typeof stats.fps === 'number' && Number.isFinite(stats.fps) ? Math.round(stats.fps) : -1;
      this.netLossPercent = typeof stats.packetLossPercent === 'number' && Number.isFinite(stats.packetLossPercent)
        ? stats.packetLossPercent : -1;
    } catch {}
  }

  private async restartStreamWithSettings(): Promise<void> {
    const viewer = this.viewer;
    if (!viewer || !this.connected || !this.webReady) return;
    this.videoBusy = true;
    try {
      this.rtc = false;
      await this.stream(viewer);
    } finally {
      if (this.viewer === viewer) this.videoBusy = false;
    }
  }

  private async toggleAudio(): Promise<void> {
    if (!this.connected || this.videoBusy || !this.supportsSystemAudio) return;
    const next = !this.audioEnabled;
    this.audioEnabled = next;
    if (this.webReady) {
      this.web.runJavaScript('void setAudioMuted(' + (!next ? 'true' : 'false') + ')').catch(() => {});
    }
    if (this.supportsSystemAudio && this.supportsVideoSettings) {
      this.restartStreamWithSettings();
    }
  }

  private releaseActiveInput(): void {
    clearTimeout(this.holdTimer);
    this.holdTimer = -1;
    this.stopWheelHold();
    this.latestMove = undefined;
    this.pendingScrollX = 0;
    this.pendingScrollY = 0;
    const hadHeld = this.touchDragging || this.leftBtnHeld || this.rightBtnHeld;
    this.touchDragging = false;
    this.leftBtnHeld = false;
    this.rightBtnHeld = false;
    this.activeTouches.clear();
    this.multiActive = false;
    this.multiKind = 'none';
    if (hadHeld && this.viewer && this.controlling) {
      this.sendRaw([{ kind: 'release' }]);
    }
  }

  private async toggleViewOnly(): Promise<void> {
    const viewer = this.viewer;
    if (!viewer || this.changing || !this.canControl) return;
    if (!this.viewOnly) {
      // Local guard against stray touches — host keeps control warm so toggling is instant.
      this.releaseActiveInput();
      this.viewOnly = true;
      return;
    }
    this.viewOnly = false;
    if (this.controlling) return;
    this.changing = true;
    try {
      const granted = await viewer.control(true);
      if (viewer !== this.viewer) return;
      this.controlling = granted;
      if (!granted) {
        this.getUIContext().getPromptAction().showToast({ message: $r('app.string.task_desktop_denied') });
      }
    } catch {
      if (viewer === this.viewer) {
        this.controlling = false;
        this.getUIContext().getPromptAction().showToast({ message: $r('app.string.task_desktop_denied') });
      }
    } finally {
      if (viewer === this.viewer) this.changing = false;
    }
  }

  private resetViewportTransform(): void {
    this.zoom = 1;
    this.panX = 0;
    this.panY = 0;
    this.syncWebViewLayout();
  }

  private async ensureControl(viewer: DesktopViewer): Promise<void> {
    if (this.viewer !== viewer || this.controlling || !this.canControl || this.viewOnly) return;
    try {
      const granted = await viewer.control(true);
      if (this.viewer === viewer) this.controlling = granted;
    } catch {
      if (this.viewer === viewer) this.controlling = false;
    }
  }

  private async toggleFitScreen(): Promise<void> {
    const viewer = this.viewer;
    this.resetViewportTransform();
    if (!viewer || !this.connected || !this.supportsViewerDisplay || !this.controlling || this.videoBusy) {
      return;
    }
    this.videoBusy = true;
    try {
      const nextFit = !this.autoFitEnabled;
      const targetW = Math.max(640, Math.min(2560, Math.round((this.viewWidth || 390) * 2)));
      const targetH = Math.max(480, Math.min(2560, Math.round((this.viewHeight || 720) * 2)));
      const res = await viewer.fitDisplay(targetW, targetH, !nextFit);
      if (this.viewer !== viewer) return;
      this.screenWidth = res.width;
      this.screenHeight = res.height;
      this.controlling = res.controlling;
      this.autoFitEnabled = nextFit;
      this.syncWebViewLayout();
      if (!res.controlling) await this.ensureControl(viewer);
      if (!res.videoKept && this.webReady) {
        this.restartStreamWithSettings();
      }
    } catch {
      if (this.viewer === viewer) {
        this.getUIContext().getPromptAction().showToast({ message: '适配屏幕未能应用，已重置缩放' });
      }
    } finally {
      if (this.viewer === viewer) this.videoBusy = false;
    }
  }

  private async loadDisplayModes(): Promise<void> {
    const viewer = this.viewer;
    if (!viewer || !this.connected || !this.supportsDisplayModes) return;
    this.modesLoading = true;
    try {
      const list = await viewer.displayModes();
      if (this.viewer === viewer) this.displayModes = list;
    } catch {
      if (this.viewer === viewer) this.displayModes = [];
    } finally {
      if (this.viewer === viewer) this.modesLoading = false;
    }
  }

  private async selectResolution(mode: DesktopDisplayMode): Promise<void> {
    const viewer = this.viewer;
    if (!viewer || !this.controlling || this.videoBusy || mode.current) return;
    this.videoBusy = true;
    try {
      const res = await viewer.fitDisplay(mode.width, mode.height, false, mode.id);
      if (this.viewer !== viewer) return;
      this.screenWidth = res.width;
      this.screenHeight = res.height;
      this.controlling = res.controlling;
      this.modesExpanded = false;
      this.syncWebViewLayout();
      if (!res.controlling) await this.ensureControl(viewer);
      this.loadDisplayModes();
      if (!res.videoKept && this.webReady) {
        this.restartStreamWithSettings();
      }
    } catch {
      if (this.viewer === viewer) this.getUIContext().getPromptAction().showToast({ message: '分辨率切换失败' });
    } finally {
      if (this.viewer === viewer) this.videoBusy = false;
    }
  }

  private async selectDisplay(id: string): Promise<void> {
    if (this.changing || id === this.display) return;
    const stopped = this.stop();
    const epoch = this.viewEpoch;
    await stopped;
    if (epoch === this.viewEpoch && !this.viewer) await this.start(id);
  }

  private async triggerAllWindows(): Promise<void> {
    const viewer = this.viewer;
    if (!viewer || !this.isInteractive()) return;
    if (this.activePanel === 'windows') {
      this.activePanel = 'none';
      return;
    }
    if (this.supportsWindowActions) {
      this.activePanel = 'windows';
      this.windowsLoading = true;
      this.windowsFailed = false;
      this.windowsList = [];
      try {
        const res = await viewer.windowAction('list');
        if (this.viewer !== viewer) return;
        this.windowsList = Array.isArray(res) ? res : [];
      } catch {
        if (this.viewer === viewer) this.windowsFailed = true;
      } finally {
        if (this.viewer === viewer) this.windowsLoading = false;
      }
    } else {
      const combo = this.platform === 'darwin' ? ['ControlLeft', 'ArrowUp'] : ['MetaLeft', 'Tab'];
      await this.pressChord(combo);
    }
  }

  private async activateWindow(id: string): Promise<void> {
    const viewer = this.viewer;
    if (!viewer) return;
    try {
      await viewer.windowAction('activate', id);
      if (this.viewer === viewer) this.activePanel = 'none';
    } catch {
      if (this.viewer === viewer) this.windowsFailed = true;
    }
  }

  private async triggerShowDesktop(): Promise<void> {
    const viewer = this.viewer;
    if (!viewer || !this.isInteractive()) return;
    this.activePanel = 'none';
    if (this.supportsWindowActions) {
      try {
        await viewer.windowAction('desktop');
        return;
      } catch {}
    }
    const combo = this.platform === 'darwin' ? ['F11'] : ['MetaLeft', 'KeyD'];
    await this.pressChord(combo);
  }

  private async transfer(action: string): Promise<void> {
    const viewer = this.viewer;
    if (!viewer || !this.controlling || this.viewOnly) return;
    try {
      const board = pasteboard.getSystemPasteboard();
      if (action === 'copy') {
        const value = await viewer.clipboard('copy');
        if (this.viewer === viewer && this.controlling) {
          await board.setData(pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN, value));
          this.getUIContext().getPromptAction().showToast({ message: '已复制到手机剪贴板' });
        }
      } else {
        const data = await board.getData();
        const value = data.getPrimaryText();
        if (this.viewer === viewer && this.controlling && value) {
          await viewer.clipboard('paste', value);
          this.getUIContext().getPromptAction().showToast({ message: '已粘贴到电脑' });
        }
      }
    } catch {
      if (this.viewer === viewer) this.getUIContext().getPromptAction().showToast({ message: $r('app.string.task_desktop_error') });
    }
  }

  private async stop(): Promise<void> {
    this.viewEpoch++;
    this.rtcEpoch++;
    clearTimeout(this.holdTimer);
    this.holdTimer = -1;
    clearTimeout(this.touchFeedbackTimer);
    this.touchFeedbackTimer = -1;
    clearTimeout(this.keyboardFocusTimer);
    this.keyboardFocusTimer = -1;
    clearTimeout(this.keyboardFocusRetryTimer);
    this.keyboardFocusRetryTimer = -1;
    try { this.desktopTextController.stopEditing(); } catch {}
    try { this.getUIContext().getFocusController().clearFocus(); } catch {}
    this.stopWheelHold();
    if (this.webReady) {
      try { this.web.runJavaScript('closeStream()').catch(() => {}); } catch {}
    }
    this.rtc = false;
    this.connected = false;
    this.frameReady = false;
    this.webReady = false;
    this.webHasFallback = false;
    const viewer = this.viewer;
    this.viewer = undefined;
    this.source = '';
    this.canControl = false;
    this.controlling = false;
    this.viewOnly = false;
    this.activePanel = 'none';
    this.opsSubpage = 'main';
    this.inputText = '';
    this.changing = false;
    this.videoBusy = false;
    this.autoFitEnabled = false;
    this.touchDragging = false;
    this.leftBtnHeld = false;
    this.rightBtnHeld = false;
    this.touchFeedbackVisible = false;
    this.activeTouches.clear();
    this.multiActive = false;
    this.multiKind = 'none';
    this.latestMove = undefined;
    this.pendingScrollX = 0;
    this.pendingScrollY = 0;
    this.recoveringControl = false;
    this.modCtrl = false;
    this.modAlt = false;
    this.modShift = false;
    this.modMeta = false;
    this.modFn = false;
    this.fullKeys = false;
    this.keySymbols = false;
    this.zoom = 1;
    this.panX = 0;
    this.panY = 0;
    clearTimeout(this.frameTimer);
    clearTimeout(this.beatTimer);
    await viewer?.stop().catch(() => {});
  }

  private fail(error: Error): void {
    this.stop();
    const code = error.message;
    this.problem = code === 'DESKTOP_LOCK_SCREEN_SERVICE_REQUIRED' ? $r('app.string.task_desktop_lock_screen_required') :
      code === 'DESKTOP_FRAME_TIMEOUT' ? $r('app.string.task_desktop_frame_timeout') :
      code.includes('DISABLED') ? $r('app.string.task_desktop_disabled') :
      code.includes('PERMISSION') ? $r('app.string.task_desktop_denied') :
      code.includes('BUSY') ? $r('app.string.task_desktop_busy') : $r('app.string.task_desktop_error');
  }

  private async start(displayId?: string): Promise<void> {
    if (this.viewer) return;
    this.problem = undefined;
    this.lastFrame = Date.now();
    this.lastFrameCountAt = Date.now();
    this.frameBytesAccum = 0;
    this.frameCountAccum = 0;
    this.netTransport = 'connecting';
    this.netBytesPerSec = 0;
    this.netRttMs = -1;
    this.netFps = -1;
    this.netLossPercent = -1;
    let viewer: DesktopViewer | undefined;
    try {
      const epoch = this.viewEpoch;
      viewer = this.deviceId
        ? this.workspace!.deviceDesktop(this.deviceId, () => this.viewEpoch === epoch)
        : this.workspace!.taskDesktop();
      this.viewer = viewer;
      const connection = await viewer.connect(displayId);
      if (this.viewer !== viewer) return;
      this.canControl = connection.canControl;
      this.screenWidth = connection.width;
      this.screenHeight = connection.height;
      this.displays = connection.displays;
      this.display = connection.displayId;
      this.clipboard = connection.clipboard;
      this.platform = connection.platform || '';
      this.supportsWindowActions = connection.windowActions === true;
      this.supportsVideoSettings = connection.videoSettings === true;
      this.supportsSystemAudio = connection.systemAudio === true;
      this.supportsDisplayModes = connection.displayModes === true;
      this.supportsViewerDisplay = connection.viewerDisplay === true;
      this.supportsPrivacyScreen = connection.privacyScreen === true;
      this.supportsHostMute = connection.hostMute === true;
      this.viewOnly = false;

      // Entering remote desktop expresses intent to control (matching official Android).
      // When the host does not grant autoControl inside `start`, explicitly acquire control.
      let granted = connection.controlling;
      if (!granted && connection.canControl) {
        try {
          granted = await viewer.control(true);
          if (this.viewer !== viewer) return;
        } catch {
          if (this.viewer !== viewer) return;
          granted = false;
        }
      }
      this.controlling = granted;
      this.connected = true;
      this.syncWebViewLayout();
      this.frame(viewer);
      this.heartbeat(viewer);
    } catch (error) {
      if (viewer === this.viewer) this.fail(error as Error);
    }
  }

  private async frame(viewer: DesktopViewer): Promise<void> {
    try {
      const started = Date.now();
      const frame = this.rtc ? '' : await viewer.frame();
      if (this.viewer !== viewer) return;
      if (frame) {
        const rtt = Date.now() - started;
        this.source = frame;
        this.frameReady = true;
        this.lastFrame = Date.now();
        if (this.webReady) {
          this.web.runJavaScript('void setFallbackFrame(' + JSON.stringify(frame) + ')')
            .then(() => { if (this.viewer === viewer) this.webHasFallback = true; })
            .catch(() => {});
        }
        if (!this.rtc) {
          this.netTransport = 'screenshots';
          this.netRttMs = rtt;
          const approxBytes = Math.round(frame.length * 0.75);
          this.frameBytesAccum += approxBytes;
          this.frameCountAccum += 1;
          const elapsed = (this.lastFrame - this.lastFrameCountAt) / 1000;
          if (elapsed >= 1) {
            this.netBytesPerSec = Math.round(this.frameBytesAccum / elapsed);
            this.netFps = Math.max(1, Math.round(this.frameCountAccum / elapsed));
            this.frameBytesAccum = 0;
            this.frameCountAccum = 0;
            this.lastFrameCountAt = this.lastFrame;
          } else {
            this.netBytesPerSec = approxBytes;
          }
        }
      } else if (!this.rtc && Date.now() - this.lastFrame > 60000) {
        this.fail(new Error('DESKTOP_FRAME_TIMEOUT'));
        return;
      }
      const interval = this.rtc ? 1200 : 350;
      this.frameTimer = setTimeout(() => { this.frame(viewer); }, interval);
    } catch (error) {
      if (this.viewer !== viewer) return;
      const msg = (error as Error)?.message || '';
      if (this.rtc && msg.includes('TIMEOUT')) {
        this.frameTimer = setTimeout(() => { this.frame(viewer); }, 1500);
        return;
      }
      this.fail(error as Error);
    }
  }

  private heartbeat(viewer: DesktopViewer): void {
    this.beatTimer = setTimeout(async () => {
      try {
        const controlling = await viewer.heartbeat();
        if (this.viewer === viewer) {
          if (!this.changing) {
            this.controlling = controlling;
          }
          if (!this.controlling && this.activePanel === 'keyboard') {
            this.dismissKeyboard();
            this.inputText = '';
          }
          this.heartbeat(viewer);
        }
      } catch (error) {
        if (this.viewer !== viewer) return;
        const msg = (error as Error)?.message || '';
        if (msg.includes('TIMEOUT')) {
          this.heartbeat(viewer);
          return;
        }
        this.fail(error as Error);
      }
    }, 3000);
  }

  private async sendRaw(events: DesktopInput[]): Promise<boolean> {
    const viewer = this.viewer;
    if (!viewer || !this.connected || !this.controlling) return false;
    if (this.rtc && this.webReady) {
      const seq = viewer.nextSequence();
      if (seq > 0) {
        try {
          const delivered = await this.webValue('sendInput(' + seq + ',' + JSON.stringify(JSON.stringify(events)) + ')');
          if (delivered === 'sent') return this.viewer === viewer;
        } catch {}
      }
    }
    try {
      await viewer.input(events);
      return this.viewer === viewer;
    } catch (error) {
      if (viewer !== this.viewer) return false;
      const code = (error as Error)?.message || '';
      if (code.includes('STOPPED') || code.includes('EXPIRED') || code.includes('DISABLED')) {
        this.fail(error as Error);
        return false;
      }
      this.controlling = false;
      if (!this.viewOnly && this.canControl && !this.recoveringControl) {
        this.recoveringControl = true;
        viewer.control(true)
          .then((granted: boolean) => {
            if (this.viewer === viewer) this.controlling = granted;
          })
          .catch(() => {})
          .finally(() => {
            if (this.viewer === viewer) this.recoveringControl = false;
          });
      }
      return false;
    }
  }

  private async send(events: DesktopInput[]): Promise<boolean> {
    if (!this.isInteractive()) return false;
    return this.sendRaw(events);
  }

  private showTouchFeedback(point: DesktopPoint): void {
    clearTimeout(this.touchFeedbackTimer);
    this.touchFeedbackX = point.x;
    this.touchFeedbackY = point.y;
    this.touchFeedbackVisible = true;
    this.touchFeedbackTimer = setTimeout(() => {
      this.touchFeedbackVisible = false;
    }, 450);
  }

  private clickAtPoint(point: DesktopPoint, button: number, count: number): void {
    const events: DesktopInput[] = [];
    for (let i = 0; i < count; i++) {
      events.push(
        { kind: 'button', button, down: true, x: point.x, y: point.y },
        { kind: 'button', button, down: false, x: point.x, y: point.y },
      );
    }
    this.send(events);
  }

  private moveRelativeCursor(dx: number, dy: number): void {
    const r = this.desktopRect();
    const denomX = r && r.w > 40 ? r.w : Math.max(240, this.viewWidth);
    const denomY = r && r.h > 40 ? r.h : Math.max(240, this.viewHeight);
    this.cursorX = Math.max(0, Math.min(1, this.cursorX + (dx * 1.25) / denomX));
    this.cursorY = Math.max(0, Math.min(1, this.cursorY + (dy * 1.25) / denomY));
  }

  private async move(point: DesktopPoint): Promise<void> {
    this.latestMove = point;
    if (this.moving) return;
    this.moving = true;
    try {
      while (this.latestMove && this.isInteractive()) {
        const next = this.latestMove;
        this.latestMove = undefined;
        if (!await this.send([{ kind: 'move', x: next.x, y: next.y }])) break;
      }
    } finally {
      this.moving = false;
    }
  }

  private async queueScroll(dx: number, dy: number): Promise<void> {
    this.pendingScrollX = Math.max(-2000, Math.min(2000, this.pendingScrollX + dx));
    this.pendingScrollY = Math.max(-2000, Math.min(2000, this.pendingScrollY + dy));
    if (this.scrolling) return;
    this.scrolling = true;
    try {
      while ((this.pendingScrollX !== 0 || this.pendingScrollY !== 0) && this.isInteractive()) {
        const sx = Math.trunc(this.pendingScrollX);
        const sy = Math.trunc(this.pendingScrollY);
        this.pendingScrollX -= sx;
        this.pendingScrollY -= sy;
        if (sx === 0 && sy === 0) break;
        if (!await this.send([{ kind: 'scroll', dx: sx, dy: sy }])) break;
      }
    } finally {
      this.scrolling = false;
    }
  }

  private firstTwoTouches(): [TouchCoord, TouchCoord] | undefined {
    const coords: TouchCoord[] = [];
    this.activeTouches.forEach((coord: TouchCoord) => {
      if (coords.length < 2) coords.push(coord);
    });
    return coords.length >= 2 ? [coords[0], coords[1]] : undefined;
  }

  private handleViewportTouch(event: TouchEvent): void {
    const changed = event.changedTouches;
    if (!changed || changed.length === 0) return;

    if (event.type === TouchType.Down) {
      for (let i = 0; i < changed.length; i++) {
        const t = changed[i];
        this.activeTouches.set(t.id, { x: t.x, y: t.y });
      }
      if (this.activeTouches.size === 1) {
        const first = changed[0];
        clearTimeout(this.holdTimer);
        this.holdTimer = -1;
        this.multiActive = false;
        this.multiKind = 'none';
        this.touchStartX = first.x;
        this.touchStartY = first.y;
        this.touchLastX = first.x;
        this.touchLastY = first.y;
        this.touchMoved = false;
        this.touchDragging = false;
        // 400ms long-press initiates left-button drag (exact match with official Android).
        this.holdTimer = setTimeout(() => {
          this.holdTimer = -1;
          if (this.activeTouches.size !== 1 || this.touchMoved || !this.isInteractive()) return;
          if (this.inputMode === 'touch') {
            const p = this.pointFromLocal(this.touchStartX, this.touchStartY, false);
            if (!p) return;
            this.cursorX = p.x;
            this.cursorY = p.y;
            this.showTouchFeedback(p);
          }
          this.touchDragging = true;
          hapticTick();
          this.send([{ kind: 'button', button: 0, down: true, x: this.cursorX, y: this.cursorY }]);
        }, 400);
      } else if (this.activeTouches.size >= 2) {
        clearTimeout(this.holdTimer);
        this.holdTimer = -1;
        if (this.touchDragging) {
          this.touchDragging = false;
          this.latestMove = undefined;
          this.send([{ kind: 'button', button: 0, down: false, x: this.cursorX, y: this.cursorY }]);
        }
        const pair = this.firstTwoTouches();
        if (pair) {
          const midX = (pair[0].x + pair[1].x) / 2;
          const midY = (pair[0].y + pair[1].y) / 2;
          const dist = Math.max(1, Math.hypot(pair[0].x - pair[1].x, pair[0].y - pair[1].y));
          this.multiActive = true;
          this.multiKind = 'none';
          this.multiStartDist = dist;
          this.multiStartZoom = this.zoom;
          this.multiStartPanX = this.panX;
          this.multiStartPanY = this.panY;
          this.multiStartMidX = midX;
          this.multiStartMidY = midY;
          this.multiLastMidX = midX;
          this.multiLastMidY = midY;
          this.multiStartTime = Date.now();
          this.multiMoved = false;
          this.multiScrollAimed = this.inputMode !== 'touch';
          this.multiRestX = 0;
          this.multiRestY = 0;
        }
      }
      return;
    }

    if (event.type === TouchType.Move) {
      for (let i = 0; i < changed.length; i++) {
        const t = changed[i];
        if (this.activeTouches.has(t.id)) {
          this.activeTouches.set(t.id, { x: t.x, y: t.y });
        }
      }
      if (this.activeTouches.size >= 2 && this.multiActive) {
        const pair = this.firstTwoTouches();
        if (!pair) return;
        const midX = (pair[0].x + pair[1].x) / 2;
        const midY = (pair[0].y + pair[1].y) / 2;
        const dist = Math.max(1, Math.hypot(pair[0].x - pair[1].x, pair[0].y - pair[1].y));
        const span = Math.abs(dist - this.multiStartDist);
        const travel = Math.hypot(midX - this.multiStartMidX, midY - this.multiStartMidY);
        if (span > 8 || travel > 8) this.multiMoved = true;

        if (this.multiKind === 'none') {
          const pinchSlop = Math.max(8, Math.min(16, this.multiStartDist * 0.05));
          if (span >= pinchSlop && span > travel * 0.65) {
            this.multiKind = 'pinch';
          } else if (travel > 8) {
            this.multiKind = 'scroll';
          }
        }

        if (this.multiKind === 'pinch') {
          const nextZoom = Math.max(1, Math.min(4, this.multiStartZoom * (dist / this.multiStartDist)));
          const ratio = nextZoom / Math.max(0.01, this.multiStartZoom);
          const cxOff = this.multiStartMidX - this.viewWidth / 2;
          const cyOff = this.multiStartMidY - this.viewHeight / 2;
          const nextPanX = (this.multiStartPanX - cxOff) * ratio + (midX - this.viewWidth / 2);
          const nextPanY = (this.multiStartPanY - cyOff) * ratio + (midY - this.viewHeight / 2);
          this.zoom = nextZoom;
          this.clampPan(nextPanX, nextPanY, nextZoom);
          this.syncWebViewLayout();
        } else if (this.multiKind === 'scroll') {
          const dx = midX - this.multiLastMidX;
          const dy = midY - this.multiLastMidY;
          if (this.isInteractive()) {
            if (!this.multiScrollAimed) {
              const p = this.pointFromLocal(midX, midY, false);
              if (p) {
                this.cursorX = p.x;
                this.cursorY = p.y;
                this.multiScrollAimed = true;
                this.send([{ kind: 'move', x: p.x, y: p.y }]);
              }
            }
            const sx = this.multiRestX - dx * 2.2;
            const sy = this.multiRestY - dy * 2.2;
            const wx = Math.trunc(sx);
            const wy = Math.trunc(sy);
            this.multiRestX = sx - wx;
            this.multiRestY = sy - wy;
            if (this.multiScrollAimed && (wx !== 0 || wy !== 0)) {
              this.queueScroll(wx, wy);
            }
          } else if (this.zoom > 1.01) {
            this.clampPan(this.panX + dx, this.panY + dy, this.zoom);
            this.syncWebViewLayout();
          }
        }
        this.multiLastMidX = midX;
        this.multiLastMidY = midY;
        return;
      }

      if (this.activeTouches.size === 1 && !this.multiActive) {
        let single: TouchCoord | undefined;
        this.activeTouches.forEach((coord: TouchCoord) => { single = coord; });
        if (!single) return;
        const dx = single.x - this.touchLastX;
        const dy = single.y - this.touchLastY;
        this.touchLastX = single.x;
        this.touchLastY = single.y;
        if (Math.hypot(single.x - this.touchStartX, single.y - this.touchStartY) > 6) {
          this.touchMoved = true;
          clearTimeout(this.holdTimer);
          this.holdTimer = -1;
        }
        if (this.touchDragging) {
          if (this.inputMode === 'pointer') {
            this.moveRelativeCursor(dx, dy);
            this.move({ x: this.cursorX, y: this.cursorY });
          } else {
            const p = this.pointFromLocal(single.x, single.y, true);
            if (p) {
              this.cursorX = p.x;
              this.cursorY = p.y;
              this.move(p);
            }
          }
        } else if (!this.isInteractive() || this.inputMode === 'touch') {
          if (this.zoom > 1.01) {
            this.clampPan(this.panX + dx, this.panY + dy, this.zoom);
            this.syncWebViewLayout();
          }
        } else {
          this.moveRelativeCursor(dx, dy);
          this.move({ x: this.cursorX, y: this.cursorY });
        }
      }
      return;
    }

    if (event.type === TouchType.Up || event.type === TouchType.Cancel) {
      clearTimeout(this.holdTimer);
      this.holdTimer = -1;
      const lifted = changed[0];
      const upX = lifted ? lifted.x : this.touchLastX;
      const upY = lifted ? lifted.y : this.touchLastY;
      const wasTwoFingerTap = event.type === TouchType.Up &&
        this.multiActive && !this.multiMoved &&
        Date.now() - this.multiStartTime <= 300;
      const wasPinch = this.multiKind === 'pinch';

      for (let i = 0; i < changed.length; i++) {
        this.activeTouches.delete(changed[i].id);
      }

      if (this.activeTouches.size === 0) {
        if (this.touchDragging) {
          this.touchDragging = false;
          this.latestMove = undefined;
          this.send([{ kind: 'button', button: 0, down: false, x: this.cursorX, y: this.cursorY }]);
        } else if (event.type === TouchType.Up && !this.multiActive && !this.touchMoved && this.isInteractive()) {
          if (this.inputMode === 'pointer') {
            this.clickAtPoint({ x: this.cursorX, y: this.cursorY }, 0, 1);
          } else {
            const p = this.pointFromLocal(upX, upY, false);
            if (p) {
              this.cursorX = p.x;
              this.cursorY = p.y;
              this.showTouchFeedback(p);
              this.clickAtPoint(p, 0, 1);
            }
          }
        } else if (wasTwoFingerTap && this.isInteractive()) {
          if (this.inputMode === 'pointer') {
            this.clickAtPoint({ x: this.cursorX, y: this.cursorY }, 2, 1);
          } else {
            const p = this.pointFromLocal(this.multiStartMidX, this.multiStartMidY, false);
            if (p) {
              this.cursorX = p.x;
              this.cursorY = p.y;
              this.showTouchFeedback(p);
              this.clickAtPoint(p, 2, 1);
            }
          }
        }

        if (wasPinch && this.zoom <= 1.15) {
          this.resetViewportTransform();
        }
        this.multiActive = false;
        this.multiKind = 'none';
      }
    }
  }

  private stopWheelHold(): void {
    clearInterval(this.wheelHoldTimer);
    this.wheelHoldTimer = -1;
    this.wheelGripOffset = 0;
    this.wheelMoved = false;
  }

  private handleMouseButtonTouch(button: 0 | 2, event: TouchEvent): void {
    if (!this.isInteractive()) return;
    if (event.type === TouchType.Down) {
      if (button === 0) this.leftBtnHeld = true;
      else this.rightBtnHeld = true;
      this.send([{ kind: 'button', button, down: true, x: this.cursorX, y: this.cursorY }]);
    } else if (event.type === TouchType.Up || event.type === TouchType.Cancel) {
      if (button === 0) {
        if (!this.leftBtnHeld) return;
        this.leftBtnHeld = false;
      } else {
        if (!this.rightBtnHeld) return;
        this.rightBtnHeld = false;
      }
      this.send([{ kind: 'button', button, down: false, x: this.cursorX, y: this.cursorY }]);
    }
  }

  private handleMouseWheelTouch(event: TouchEvent): void {
    if (!this.isInteractive()) return;
    const t = event.changedTouches?.[0];
    if (!t) return;
    if (event.type === TouchType.Down) {
      this.stopWheelHold();
      this.wheelStartY = t.y;
      this.wheelMoved = false;
      this.wheelHoldTimer = setInterval(() => {
        if (this.wheelMoved && Math.abs(this.wheelGripOffset) > 4 && this.isInteractive()) {
          const delta = Math.sign(this.wheelGripOffset) * (Math.abs(this.wheelGripOffset) - 4) * 4;
          this.queueScroll(0, delta);
        }
      }, 45);
    } else if (event.type === TouchType.Move) {
      const offset = Math.max(-24, Math.min(24, t.y - this.wheelStartY));
      this.wheelGripOffset = offset;
      if (Math.abs(offset) > 4) this.wheelMoved = true;
    } else if (event.type === TouchType.Up || event.type === TouchType.Cancel) {
      const wasClick = event.type === TouchType.Up && !this.wheelMoved;
      this.stopWheelHold();
      if (wasClick) {
        this.clickAtPoint({ x: this.cursorX, y: this.cursorY }, 1, 1);
      }
    }
  }

  private requestDesktopTextFocus(): void {
    if (this.activePanel !== 'keyboard' || this.fullKeys || !this.connected || this.viewOnly) return;
    try {
      this.getUIContext().getFocusController().requestFocus('task-desktop-text');
    } catch {}
  }

  private focusKeyboardInput(): void {
    clearTimeout(this.keyboardFocusTimer);
    clearTimeout(this.keyboardFocusRetryTimer);
    try {
      this.getUIContext().postFrameCallback(new AfterEditorLayout(() => {
        this.requestDesktopTextFocus();
      }));
    } catch {}
    this.keyboardFocusTimer = setTimeout(() => {
      this.keyboardFocusTimer = -1;
      this.requestDesktopTextFocus();
    }, 80);
    this.keyboardFocusRetryTimer = setTimeout(() => {
      this.keyboardFocusRetryTimer = -1;
      if (!this.keyboardShown) this.requestDesktopTextFocus();
    }, 220);
  }

  private async openKeyboard(): Promise<void> {
    if (!this.connected || this.viewOnly) return;
    if (!this.controlling && this.canControl && this.viewer) {
      this.changing = true;
      try {
        await this.ensureControl(this.viewer);
      } finally {
        this.changing = false;
      }
    }
    if (!this.controlling) {
      this.getUIContext().getPromptAction().showToast({ message: $r('app.string.task_desktop_denied') });
      return;
    }
    this.activePanel = 'keyboard';
    this.fullKeys = false;
    this.keySymbols = false;
    this.modFn = false;
    this.focusKeyboardInput();
  }

  private dismissKeyboard(): void {
    clearTimeout(this.keyboardFocusTimer);
    this.keyboardFocusTimer = -1;
    clearTimeout(this.keyboardFocusRetryTimer);
    this.keyboardFocusRetryTimer = -1;
    try { this.desktopTextController.stopEditing(); } catch {}
    try { this.getUIContext().getFocusController().clearFocus(); } catch {}
    const hadMods = this.modCtrl || this.modAlt || this.modShift || this.modMeta;
    this.modCtrl = false;
    this.modAlt = false;
    this.modShift = false;
    this.modMeta = false;
    this.modFn = false;
    this.fullKeys = false;
    this.activePanel = 'none';
    if (hadMods && this.viewer && this.controlling) {
      this.sendRaw([{ kind: 'release' }]);
    }
  }

  private toggleKeyboardMode(): void {
    if (this.fullKeys) {
      this.fullKeys = false;
      this.focusKeyboardInput();
    } else {
      clearTimeout(this.keyboardFocusTimer);
      this.keyboardFocusTimer = -1;
      clearTimeout(this.keyboardFocusRetryTimer);
      this.keyboardFocusRetryTimer = -1;
      try { this.desktopTextController.stopEditing(); } catch {}
      try { this.getUIContext().getFocusController().clearFocus(); } catch {}
      this.fullKeys = true;
    }
  }

  private asciiKeyCode(ch: string): string | undefined {
    if (ch.length !== 1) return undefined;
    const upper = ch.toUpperCase();
    if (upper >= 'A' && upper <= 'Z') return 'Key' + upper;
    if (ch >= '0' && ch <= '9') return 'Digit' + ch;
    return undefined;
  }

  private async submitKeyboardText(): Promise<void> {
    if (!this.isInteractive()) return;
    const value = this.inputText;
    if (!value) {
      await this.pressKey('Enter');
      return;
    }
    this.inputText = '';
    const hasChordMod = this.modCtrl || this.modAlt || this.modMeta;
    const singleCode = hasChordMod ? this.asciiKeyCode(value) : undefined;
    if (singleCode) {
      await this.pressKey(singleCode);
    } else {
      await this.send([{ kind: 'text', text: value }]);
    }
  }

  private async pressKey(code: string): Promise<void> {
    const effectiveCode = this.modFn ? this.resolveFnCode(code) : code;
    const mods: string[] = [];
    if (this.modCtrl) mods.push('ControlLeft');
    if (this.modAlt) mods.push('AltLeft');
    if (this.modShift) mods.push('ShiftLeft');
    if (this.modMeta) mods.push('MetaLeft');
    if (mods.length > 0) {
      this.modCtrl = false;
      this.modAlt = false;
      this.modShift = false;
      this.modMeta = false;
      await this.pressChord([...mods, effectiveCode]);
    } else {
      await this.send([{ kind: 'key', down: true, code: effectiveCode }, { kind: 'key', down: false, code: effectiveCode }]);
    }
  }

  private resolveFnCode(code: string): string {
    if (code === 'Digit1') return 'F1';
    if (code === 'Digit2') return 'F2';
    if (code === 'Digit3') return 'F3';
    if (code === 'Digit4') return 'F4';
    if (code === 'Digit5') return 'F5';
    if (code === 'Digit6') return 'F6';
    if (code === 'Digit7') return 'F7';
    if (code === 'Digit8') return 'F8';
    if (code === 'Digit9') return 'F9';
    if (code === 'Digit0') return 'F10';
    if (code === 'Minus') return 'F11';
    if (code === 'Equal') return 'F12';
    if (code === 'Backspace') return 'Delete';
    if (code === 'ArrowLeft') return 'Home';
    if (code === 'ArrowRight') return 'End';
    if (code === 'ArrowUp') return 'PageUp';
    if (code === 'ArrowDown') return 'PageDown';
    return code;
  }

  private fnKeyLabel(key: KeyDef): string {
    if (!this.modFn || !key.code) return this.modShift && key.shifted ? key.shifted : key.label;
    if (key.code === 'Digit1') return 'F1';
    if (key.code === 'Digit2') return 'F2';
    if (key.code === 'Digit3') return 'F3';
    if (key.code === 'Digit4') return 'F4';
    if (key.code === 'Digit5') return 'F5';
    if (key.code === 'Digit6') return 'F6';
    if (key.code === 'Digit7') return 'F7';
    if (key.code === 'Digit8') return 'F8';
    if (key.code === 'Digit9') return 'F9';
    if (key.code === 'Digit0') return 'F10';
    if (key.code === 'Minus') return 'F11';
    if (key.code === 'Equal') return 'F12';
    if (key.code === 'Backspace') return 'Del';
    if (key.code === 'ArrowLeft') return 'Home';
    if (key.code === 'ArrowRight') return 'End';
    if (key.code === 'ArrowUp') return 'PgUp';
    if (key.code === 'ArrowDown') return 'PgDn';
    return key.label;
  }

  private isKeyActive(key: KeyDef): boolean {
    if (key.action === 'shift') return this.modShift;
    if (key.action === 'ctrl') return this.modCtrl;
    if (key.action === 'alt') return this.modAlt;
    if (key.action === 'meta') return this.modMeta;
    return false;
  }

  private handleKeyDefTap(key: KeyDef): void {
    hapticTick();
    if (key.action === 'shift') { this.modShift = !this.modShift; return; }
    if (key.action === 'ctrl') { this.modCtrl = !this.modCtrl; return; }
    if (key.action === 'alt') { this.modAlt = !this.modAlt; return; }
    if (key.action === 'meta') { this.modMeta = !this.modMeta; return; }
    if (key.action === 'page') { this.keySymbols = !this.keySymbols; return; }
    if (key.code) {
      this.pressKey(key.code);
    }
  }

  private digitKeyRow(): KeyDef[] {
    return [
      { id: 'Digit1', code: 'Digit1', label: '1', shifted: '!', weight: 1 },
      { id: 'Digit2', code: 'Digit2', label: '2', shifted: '@', weight: 1 },
      { id: 'Digit3', code: 'Digit3', label: '3', shifted: '#', weight: 1 },
      { id: 'Digit4', code: 'Digit4', label: '4', shifted: '$', weight: 1 },
      { id: 'Digit5', code: 'Digit5', label: '5', shifted: '%', weight: 1 },
      { id: 'Digit6', code: 'Digit6', label: '6', shifted: '^', weight: 1 },
      { id: 'Digit7', code: 'Digit7', label: '7', shifted: '&', weight: 1 },
      { id: 'Digit8', code: 'Digit8', label: '8', shifted: '*', weight: 1 },
      { id: 'Digit9', code: 'Digit9', label: '9', shifted: '(', weight: 1 },
      { id: 'Digit0', code: 'Digit0', label: '0', shifted: ')', weight: 1 },
    ];
  }

  private alphaRow1(): KeyDef[] {
    return ['Q', 'W', 'E', 'R', 'T', 'Y', 'U', 'I', 'O', 'P'].map((ch: string): KeyDef => ({
      id: 'Key' + ch, code: 'Key' + ch, label: this.modShift ? ch : ch.toLowerCase(), weight: 1,
    }));
  }

  private alphaRow2(): KeyDef[] {
    return ['A', 'S', 'D', 'F', 'G', 'H', 'J', 'K', 'L'].map((ch: string): KeyDef => ({
      id: 'Key' + ch, code: 'Key' + ch, label: this.modShift ? ch : ch.toLowerCase(), weight: 1,
    }));
  }

  private alphaRow3(): KeyDef[] {
    const letters: KeyDef[] = ['Z', 'X', 'C', 'V', 'B', 'N', 'M'].map((ch: string): KeyDef => ({
      id: 'Key' + ch, code: 'Key' + ch, label: this.modShift ? ch : ch.toLowerCase(), weight: 1,
    }));
    return [
      { id: 'ShiftLeft', label: '⇧', weight: 1.5, control: true, action: 'shift' },
      ...letters,
      { id: 'Backspace', code: 'Backspace', label: '⌫', weight: 1.5, control: true },
    ];
  }

  private symbolRow1(): KeyDef[] {
    return [
      { id: 'Backquote', code: 'Backquote', label: '`', shifted: '~', weight: 1 },
      { id: 'Minus', code: 'Minus', label: '-', shifted: '_', weight: 1 },
      { id: 'Equal', code: 'Equal', label: '=', shifted: '+', weight: 1 },
      { id: 'BracketLeft', code: 'BracketLeft', label: '[', shifted: '{', weight: 1 },
      { id: 'BracketRight', code: 'BracketRight', label: ']', shifted: '}', weight: 1 },
      { id: 'Backslash', code: 'Backslash', label: '\\', shifted: '|', weight: 1 },
    ];
  }

  private symbolRow2(): KeyDef[] {
    return [
      { id: 'Semicolon', code: 'Semicolon', label: ';', shifted: ':', weight: 1 },
      { id: 'Quote', code: 'Quote', label: "'", shifted: '"', weight: 1 },
      { id: 'Comma', code: 'Comma', label: ',', shifted: '<', weight: 1 },
      { id: 'Period', code: 'Period', label: '.', shifted: '>', weight: 1 },
      { id: 'Slash', code: 'Slash', label: '/', shifted: '?', weight: 1 },
      { id: 'Insert', code: 'Insert', label: 'Ins', weight: 1, control: true },
    ];
  }

  private symbolRow3(): KeyDef[] {
    return [
      { id: 'ShiftLeft', label: '⇧', weight: 1.5, control: true, action: 'shift' },
      { id: 'ArrowLeft', code: 'ArrowLeft', label: '←', weight: 1, control: true },
      { id: 'ArrowUp', code: 'ArrowUp', label: '↑', weight: 1, control: true },
      { id: 'ArrowDown', code: 'ArrowDown', label: '↓', weight: 1, control: true },
      { id: 'ArrowRight', code: 'ArrowRight', label: '→', weight: 1, control: true },
      { id: 'Backspace', code: 'Backspace', label: '⌫', weight: 1.5, control: true },
    ];
  }

  private bottomKeyRow(): KeyDef[] {
    const mac = this.platform === 'darwin';
    const metaLabel = mac ? '⌘' : 'Win';
    const altLabel = mac ? '⌥' : 'Alt';
    return [
      { id: 'Ctrl', label: 'Ctrl', weight: 1.25, control: true, action: 'ctrl' },
      mac
        ? { id: 'Alt', label: altLabel, weight: 1.25, control: true, action: 'alt' }
        : { id: 'Meta', label: metaLabel, weight: 1.25, control: true, action: 'meta' },
      mac
        ? { id: 'Meta', label: metaLabel, weight: 1.25, control: true, action: 'meta' }
        : { id: 'Alt', label: altLabel, weight: 1.25, control: true, action: 'alt' },
      { id: 'Page', label: this.keySymbols ? 'abc' : '#+=', weight: 1.3, control: true, action: 'page' },
      { id: 'Space', code: 'Space', label: 'Space', weight: 3.1 },
      { id: 'Enter', code: 'Enter', label: '↵', weight: 1.85, control: true },
    ];
  }

  private async pressChord(codes: string[]): Promise<void> {
    const events: DesktopInput[] = [];
    for (const c of codes) events.push({ kind: 'key', down: true, code: c });
    for (let i = codes.length - 1; i >= 0; i--) events.push({ kind: 'key', down: false, code: codes[i] });
    await this.send(events);
  }

  private formatRate(bps: number): string {
    if (!Number.isFinite(bps) || bps <= 0) return '0 KB/s';
    if (bps < 1024) return `${Math.round(bps)} B/s`;
    if (bps < 1024 * 1024) return `${Math.round(bps / 1024)} KB/s`;
    return `${(bps / (1024 * 1024)).toFixed(1)} MB/s`;
  }

  private transportTitle(): string {
    if (this.netTransport === 'direct') return '电脑直连';
    if (this.netTransport === 'relay') return '服务器视频中转';
    if (this.netTransport === 'video') return '实时画面';
    if (this.netTransport === 'screenshots') return '服务器截图中转';
    return '连接中…';
  }

  private rateLatencyLine(): string {
    const rate = this.formatRate(this.netBytesPerSec);
    return this.netRttMs >= 0 ? `${rate} · ${this.netRttMs} ms` : rate;
  }

  private qualityLine(): string {
    const parts: string[] = [];
    if (this.netFps >= 0) parts.push(`${this.netFps} FPS`);
    if (this.netLossPercent >= 0) {
      const lossText = Number.isInteger(this.netLossPercent)
        ? `${this.netLossPercent}%`
        : `${this.netLossPercent.toFixed(1)}%`;
      parts.push(`丢包 ${lossText}`);
    }
    return parts.join(' · ');
  }

  private inputHintText(): string {
    if (this.viewOnly) return '当前仅查看，不会操作电脑。可滑动移动画面、捏合缩放。';
    if (!this.controlling) return '暂时无法操作电脑，仍可移动和缩放画面。';
    if (this.inputMode === 'pointer') return '滑动移动鼠标，轻点点击；双指滚动，捏合缩放。';
    return '轻点点击，长按拖拽；双指滚动，捏合缩放。';
  }

  private cursorScreenX(nx: number): number {
    const r = this.desktopRect();
    if (!r) return Math.max(4, Math.min(Math.max(4, this.viewWidth - 16), nx * this.viewWidth));
    return r.x + nx * r.w;
  }

  private cursorScreenY(ny: number): number {
    const r = this.desktopRect();
    if (!r) return Math.max(4, Math.min(Math.max(4, this.viewHeight - 16), ny * this.viewHeight));
    return r.y + ny * r.h;
  }

  @Builder
  networkStatusBadge() {
    Column({ space: 2 }) {
      Text(this.transportTitle())
        .fontSize(12.5 * this.uiScale)
        .fontWeight(400)
        .fontColor('#111111')
        .maxLines(1)
      Text(this.rateLatencyLine())
        .fontSize(12.5 * this.uiScale)
        .fontColor('#111111')
        .maxLines(1)
      if (this.qualityLine().length > 0) {
        Text(this.qualityLine())
          .fontSize(12.5 * this.uiScale)
          .fontColor('#111111')
          .maxLines(1)
      }
    }
    .alignItems(HorizontalAlign.End)
    .padding({ left: 10, right: 10, top: 6, bottom: 6 })
    .backgroundColor('rgba(248, 248, 244, 0.94)')
    .borderRadius(9)
    .shadow({ radius: 8, color: 'rgba(0,0,0,0.12)', offsetX: 0, offsetY: 2 })
    .hitTestBehavior(HitTestMode.None)
  }

  @Builder
  operationsMainContent() {
    Column({ space: 14 }) {
      Row({ space: 8 }) {
        DesktopQuickTile({
          icon: $r('app.media.desktop_fullscreen'),
          label: '适配屏幕',
          selected: this.autoFitEnabled,
          disabled: !this.supportsViewerDisplay || !this.connected || !this.controlling || this.videoBusy,
          onTap: () => { this.toggleFitScreen(); },
        })
        DesktopQuickTile({
          icon: $r('app.media.desktop_volume'),
          label: '声音',
          selected: this.audioEnabled && this.supportsSystemAudio,
          disabled: !this.supportsSystemAudio || !this.connected || this.videoBusy,
          onTap: () => { this.toggleAudio(); },
        })
        DesktopQuickTile({
          icon: $r('app.media.desktop_eye'),
          label: '仅查看',
          selected: this.connected && this.viewOnly,
          disabled: !this.canControl || this.changing || !this.connected,
          onTap: () => { this.toggleViewOnly(); },
        })
        DesktopQuickTile({
          icon: $r('app.media.desktop_pip'),
          label: '后台运行',
          selected: false,
          disabled: true,
          onTap: () => {},
        })
      }.width('100%')

      Text('离开远程桌面或切到后台时，以小窗继续显示画面。')
        .fontSize(13 * this.uiScale)
        .lineHeight(18 * this.uiScale)
        .fontColor('#555555')
        .width('100%')

      Column({ space: 8 }) {
        Text('操作方式')
          .fontSize(13 * this.uiScale)
          .fontWeight(600)
          .fontColor('#7A7A7A')
          .width('100%')

        Row({ space: 4 }) {
          Button('触屏')
            .layoutWeight(1)
            .height(44)
            .borderRadius(22)
            .fontSize(15 * this.uiScale)
            .fontWeight(this.inputMode === 'touch' ? 600 : 500)
            .fontColor(this.inputMode === 'touch' ? '#FFFFFF' : '#111111')
            .backgroundColor(this.inputMode === 'touch' ? '#0F0F0F' : Color.Transparent)
            .onClick(() => {
              this.inputMode = 'touch';
              this.syncWebViewLayout();
            })
          Button('触控板')
            .layoutWeight(1)
            .height(44)
            .borderRadius(22)
            .fontSize(15 * this.uiScale)
            .fontWeight(this.inputMode === 'pointer' ? 600 : 500)
            .fontColor(this.inputMode === 'pointer' ? '#FFFFFF' : '#111111')
            .backgroundColor(this.inputMode === 'pointer' ? '#0F0F0F' : Color.Transparent)
            .onClick(() => {
              this.inputMode = 'pointer';
              this.syncWebViewLayout();
            })
        }
        .width('100%')
        .padding(4)
        .borderRadius(26)
        .backgroundColor('#ECECE6')

        Text(this.inputHintText())
          .fontSize(13 * this.uiScale)
          .lineHeight(18 * this.uiScale)
          .fontColor('#555555')
          .width('100%')
          .padding({ top: 2 })

        Row() {
          Text('显示鼠标按键')
            .fontSize(15 * this.uiScale)
            .fontColor('#111111')
            .layoutWeight(1)
          Toggle({ type: ToggleType.Switch, isOn: this.showMouseButtons })
            .selectedColor('#111111')
            .switchPointColor('#FFFFFF')
            .onChange((isOn: boolean) => { this.showMouseButtons = isOn; })
        }
        .width('100%')
        .height(46)
        .alignItems(VerticalAlign.Center)
      }.width('100%')

      Column() {
        Row({ space: 12 }) {
          Image($r('app.media.task_monitor')).width(20).height(20).fillColor('#111111')
          Column({ space: 2 }) {
            Text('显示').fontSize(15 * this.uiScale).fontColor('#111111')
            if (this.screenWidth > 0 && this.screenHeight > 0) {
              Text(`${this.screenWidth} × ${this.screenHeight}`)
                .fontSize(12.5 * this.uiScale)
                .fontColor('#7A7A7A')
            }
          }.layoutWeight(1).alignItems(HorizontalAlign.Start)
          SymbolGlyph($r('sys.symbol.chevron_right')).fontSize(14).fontColor(['#B0B0A8'])
        }
        .width('100%')
        .constraintSize({ minHeight: 54 })
        .padding({ left: 14, right: 14, top: 8, bottom: 8 })
        .onClick(() => {
          this.opsSubpage = 'display';
          if (this.supportsDisplayModes && this.displayModes.length === 0) this.loadDisplayModes();
        })

        if (this.supportsPrivacyScreen || this.supportsHostMute) {
          Divider().color('#EFEFEA').margin({ left: 46 })
          Row({ space: 12 }) {
            Image($r('app.media.composer_shield')).width(20).height(20).fillColor('#111111')
            Text('安全').fontSize(15 * this.uiScale).fontColor('#111111').layoutWeight(1)
            SymbolGlyph($r('sys.symbol.chevron_right')).fontSize(14).fontColor(['#B0B0A8'])
          }
          .width('100%')
          .constraintSize({ minHeight: 52 })
          .padding({ left: 14, right: 14, top: 8, bottom: 8 })
          .onClick(() => { this.opsSubpage = 'security'; })
        }

        if (this.clipboard && this.controlling && !this.viewOnly) {
          Divider().color('#EFEFEA').margin({ left: 14 })
          Row({ space: 8 }) {
            Text('剪贴板').fontSize(15 * this.uiScale).fontColor('#111111').layoutWeight(1)
            Button('复制到手机')
              .height(34)
              .fontSize(13 * this.uiScale)
              .fontColor('#111111')
              .backgroundColor('#EFEFEA')
              .borderRadius(17)
              .padding({ left: 12, right: 12 })
              .onClick(() => this.transfer('copy'))
            PasteButton()
              .height(34)
              .onClick((_event: ClickEvent, result: PasteButtonOnClickResult) => {
                if (result === PasteButtonOnClickResult.SUCCESS) this.transfer('paste');
              })
          }
          .width('100%')
          .constraintSize({ minHeight: 54 })
          .padding({ left: 14, right: 14, top: 8, bottom: 8 })
        }
      }
      .width('100%')
      .backgroundColor('#FFFFFC')
      .borderRadius(14)
      .border({ width: 0.5, color: '#E8E8E2' })

      Row({ space: 8 }) {
        Image($r('app.media.desktop_logout')).width(18).height(18).fillColor('#D94A38')
        Text('断开连接').fontSize(15 * this.uiScale).fontWeight(500).fontColor('#D94A38')
      }
      .width('100%')
      .height(48)
      .justifyContent(FlexAlign.Center)
      .borderRadius(12)
      .onClick(async () => {
        await this.stop();
        this.close();
      })
    }.width('100%').padding({ left: 16, right: 16, top: 4, bottom: 16 })
  }

  private async switchInputSource(): Promise<void> {
    const viewer = this.viewer;
    if (!viewer || !this.isInteractive()) return;
    try {
      await viewer.switchInputSource();
    } catch (error) {
      if (viewer === this.viewer && this.controlling) this.fail(error as Error);
    }
  }

  @Builder
  operationsDisplayContent() {
    Column({ space: 14 }) {
      if (this.displays.length > 1) {
        Column({ space: 6 }) {
          Text('显示器').fontSize(13 * this.uiScale).fontWeight(600).fontColor('#7A7A7A').width('100%')
          Column() {
            ForEach(this.displays, (d: DisplayRow, index: number) => {
              Column() {
                Row({ space: 10 }) {
                  Column({ space: 2 }) {
                    Text(d.title || `显示器 ${index + 1}`).fontSize(15 * this.uiScale).fontColor('#111111')
                    if (d.detail) Text(d.detail).fontSize(12.5 * this.uiScale).fontColor('#7A7A7A')
                  }.layoutWeight(1).alignItems(HorizontalAlign.Start)
                  if (d.id === this.display) {
                    SymbolGlyph($r('sys.symbol.checkmark')).fontSize(16).fontColor(['#111111'])
                  }
                }
                .width('100%')
                .constraintSize({ minHeight: 50 })
                .padding({ left: 14, right: 14, top: 8, bottom: 8 })
                .onClick(() => { this.selectDisplay(d.id); })
                if (index < this.displays.length - 1) Divider().color('#EFEFEA').margin({ left: 14 })
              }
            }, (d: DisplayRow) => d.id)
          }
          .width('100%')
          .backgroundColor('#FFFFFC')
          .borderRadius(14)
          .border({ width: 0.5, color: '#E8E8E2' })
        }.width('100%')
      }

      Column({ space: 8 }) {
        Text('帧率').fontSize(13 * this.uiScale).fontWeight(600).fontColor('#7A7A7A').width('100%')
        Row({ space: 4 }) {
          Button('30 帧')
            .layoutWeight(1)
            .height(40)
            .borderRadius(20)
            .fontSize(14 * this.uiScale)
            .fontWeight(this.videoFps === 30 ? 600 : 500)
            .fontColor(this.videoFps === 30 ? '#FFFFFF' : '#111111')
            .backgroundColor(this.videoFps === 30 ? '#0F0F0F' : Color.Transparent)
            .enabled(this.supportsVideoSettings && !this.videoBusy)
            .onClick(() => {
              if (this.videoFps !== 30) {
                this.videoFps = 30;
                this.restartStreamWithSettings();
              }
            })
          Button('60 帧')
            .layoutWeight(1)
            .height(40)
            .borderRadius(20)
            .fontSize(14 * this.uiScale)
            .fontWeight(this.videoFps === 60 ? 600 : 500)
            .fontColor(this.videoFps === 60 ? '#FFFFFF' : '#111111')
            .backgroundColor(this.videoFps === 60 ? '#0F0F0F' : Color.Transparent)
            .enabled(this.supportsVideoSettings && !this.videoBusy)
            .onClick(() => {
              if (this.videoFps !== 60) {
                this.videoFps = 60;
                this.restartStreamWithSettings();
              }
            })
        }
        .width('100%')
        .padding(4)
        .borderRadius(24)
        .backgroundColor('#ECECE6')
        .opacity(this.supportsVideoSettings ? 1 : 0.5)
      }.width('100%')

      Column({ space: 8 }) {
        Text('画质').fontSize(13 * this.uiScale).fontWeight(600).fontColor('#7A7A7A').width('100%')
        Row({ space: 4 }) {
          ForEach(['auto', 'saver', 'hd'], (q: string) => {
            Button(q === 'auto' ? '自动' : q === 'saver' ? '省流' : '高清')
              .layoutWeight(1)
              .height(40)
              .borderRadius(20)
              .fontSize(14 * this.uiScale)
              .fontWeight(this.videoQuality === q ? 600 : 500)
              .fontColor(this.videoQuality === q ? '#FFFFFF' : '#111111')
              .backgroundColor(this.videoQuality === q ? '#0F0F0F' : Color.Transparent)
              .enabled(this.supportsVideoSettings && !this.videoBusy)
              .onClick(() => {
                const next = q as 'auto' | 'saver' | 'hd';
                if (this.videoQuality !== next) {
                  this.videoQuality = next;
                  this.restartStreamWithSettings();
                }
              })
          }, (q: string) => q)
        }
        .width('100%')
        .padding(4)
        .borderRadius(24)
        .backgroundColor('#ECECE6')
        .opacity(this.supportsVideoSettings ? 1 : 0.5)

        Text('自动优先流畅，省流少用流量，高清优先文字清晰。')
          .fontSize(12.5 * this.uiScale)
          .fontColor('#6E6E6A')
          .width('100%')
      }.width('100%')

      if (this.supportsDisplayModes) {
        Column() {
          Row({ space: 8 }) {
            Column({ space: 2 }) {
              Text('电脑分辨率').fontSize(15 * this.uiScale).fontColor('#111111')
              Text(this.screenWidth > 0 ? `${this.screenWidth} × ${this.screenHeight}` : '跟随电脑')
                .fontSize(12.5 * this.uiScale)
                .fontColor('#7A7A7A')
            }.layoutWeight(1).alignItems(HorizontalAlign.Start)
            if (this.modesLoading || this.videoBusy) {
              LoadingProgress().width(18).height(18)
            } else {
              SymbolGlyph(this.modesExpanded ? $r('sys.symbol.chevron_up') : $r('sys.symbol.chevron_down'))
                .fontSize(14)
                .fontColor(['#8E8E88'])
            }
          }
          .width('100%')
          .constraintSize({ minHeight: 54 })
          .padding({ left: 14, right: 14, top: 8, bottom: 8 })
          .onClick(() => {
            this.modesExpanded = !this.modesExpanded;
            if (this.modesExpanded && this.displayModes.length === 0) this.loadDisplayModes();
          })

          if (this.modesExpanded && this.displayModes.length > 0) {
            ForEach(this.displayModes, (mode: DesktopDisplayMode) => {
              Column() {
                Divider().color('#EFEFEA').margin({ left: 14 })
                Row() {
                  Text(`${mode.width} × ${mode.height}${mode.native ? ' · 原生' : ''}`)
                    .fontSize(14.5 * this.uiScale)
                    .fontColor('#111111')
                    .layoutWeight(1)
                  if (mode.current) {
                    SymbolGlyph($r('sys.symbol.checkmark')).fontSize(15).fontColor(['#111111'])
                  }
                }
                .width('100%')
                .height(46)
                .padding({ left: 22, right: 14 })
                .onClick(() => { this.selectResolution(mode); })
              }
            }, (mode: DesktopDisplayMode) => mode.id)
          }
        }
        .width('100%')
        .backgroundColor('#FFFFFC')
        .borderRadius(14)
        .border({ width: 0.5, color: '#E8E8E2' })
      }
    }.width('100%').padding({ left: 16, right: 16, top: 4, bottom: 16 })
  }

  @Builder
  operationsSecurityContent() {
    Column({ space: 12 }) {
      Column() {
        if (this.supportsPrivacyScreen) {
          Row({ space: 12 }) {
            Column({ space: 3 }) {
              Text('连接时打开隐私屏').fontSize(15 * this.uiScale).fontColor('#111111')
              Text('远程控制时遮住电脑屏幕，防止旁人窥屏。').fontSize(12.5 * this.uiScale).fontColor('#7A7A7A')
            }.layoutWeight(1).alignItems(HorizontalAlign.Start)
            Toggle({ type: ToggleType.Switch, isOn: this.privacyEnabled })
              .selectedColor('#111111')
              .switchPointColor('#FFFFFF')
              .onChange(async (isOn: boolean) => {
                this.privacyEnabled = isOn;
                try { await this.viewer?.setPrivacyScreen(isOn); } catch { this.privacyEnabled = !isOn; }
              })
          }.width('100%').padding({ left: 14, right: 14, top: 12, bottom: 12 })
        }
        if (this.supportsPrivacyScreen && this.supportsHostMute) {
          Divider().color('#EFEFEA').margin({ left: 14 })
        }
        if (this.supportsHostMute) {
          Row({ space: 12 }) {
            Column({ space: 3 }) {
              Text('远程电脑静音').fontSize(15 * this.uiScale).fontColor('#111111')
              Text('连接期间将远程电脑本地扬声器静音。').fontSize(12.5 * this.uiScale).fontColor('#7A7A7A')
            }.layoutWeight(1).alignItems(HorizontalAlign.Start)
            Toggle({ type: ToggleType.Switch, isOn: this.hostMuteEnabled })
              .selectedColor('#111111')
              .switchPointColor('#FFFFFF')
              .onChange(async (isOn: boolean) => {
                this.hostMuteEnabled = isOn;
                try { await this.viewer?.setHostMute(isOn); } catch { this.hostMuteEnabled = !isOn; }
              })
          }.width('100%').padding({ left: 14, right: 14, top: 12, bottom: 12 })
        }
      }
      .width('100%')
      .backgroundColor('#FFFFFC')
      .borderRadius(14)
      .border({ width: 0.5, color: '#E8E8E2' })
    }.width('100%').padding({ left: 16, right: 16, top: 4, bottom: 16 })
  }

  @Builder
  anchoredSheet(kind: 'operations' | 'windows') {
    Stack({ alignContent: Alignment.Bottom }) {
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor(Color.Transparent)
        .onClick(() => {
          this.activePanel = 'none';
          this.opsSubpage = 'main';
        })

      Column() {
        Row() {
          Row() {
            if (kind === 'operations' && this.opsSubpage !== 'main') {
              Button({ type: ButtonType.Normal }) {
                SymbolGlyph($r('sys.symbol.chevron_left')).fontSize(18).fontColor(['#111111'])
              }
              .width(40)
              .height(40)
              .backgroundColor(Color.Transparent)
              .onClick(() => { this.opsSubpage = 'main'; })
            }
          }.width(44).height(44).justifyContent(FlexAlign.Center)

          Column({ space: 2 }) {
            Text(kind === 'windows' ? '所有窗口' : (this.opsSubpage === 'display' ? '显示' : this.opsSubpage === 'security' ? '安全' : '操作'))
              .fontSize(17 * this.uiScale)
              .fontWeight(600)
              .fontColor('#111111')
              .maxLines(1)
            Text(`${this.displayHostName()} · ${this.rtc ? '实时画面' : this.frameReady ? '兼容画面' : '连接中…'}`)
              .fontSize(13 * this.uiScale)
              .fontColor('#7A7A7A')
              .maxLines(1)
          }.layoutWeight(1).alignItems(HorizontalAlign.Center)

          Row().width(44).height(44)
        }
        .width('100%')
        .padding({ left: 8, right: 8, top: 10, bottom: 6 })

        Scroll() {
          if (kind === 'operations') {
            if (this.opsSubpage === 'display') {
              this.operationsDisplayContent()
            } else if (this.opsSubpage === 'security') {
              this.operationsSecurityContent()
            } else {
              this.operationsMainContent()
            }
          } else {
            this.windowsListContent()
          }
        }
        .width('100%')
        .layoutWeight(1)
        .scrollBar(BarState.Off)
      }
      .width('100%')
      .height('53%')
      .backgroundColor('#F8F8F4')
      .borderRadius({ topLeft: 20, topRight: 20 })
      .border({ width: { top: 0.5 }, color: '#E2E2DC' })
      .clip(true)
    }
    .width('100%')
    .height('100%')
  }

  @Builder
  windowsListContent() {
    Column({ space: 8 }) {
      if (this.windowsFailed) {
        Button('读取或切换窗口失败，轻点重试')
          .width('100%')
          .height(46)
          .fontSize(14 * this.uiScale)
          .fontColor('#111111')
          .backgroundColor('#FFFFFC')
          .borderRadius(12)
          .onClick(() => { this.triggerAllWindows(); })
      } else if (this.windowsLoading) {
        Row() { LoadingProgress().width(24).height(24) }.width('100%').height(80).justifyContent(FlexAlign.Center)
      } else if (this.windowsList.length === 0) {
        Text('暂无打开的窗口').fontSize(14 * this.uiScale).fontColor('#7A7A7A').padding(16)
      } else {
        ForEach(this.windowsList, (win: DesktopWindowItem) => {
          Column({ space: 3 }) {
            Text(win.title || win.app)
              .fontSize(15 * this.uiScale)
              .fontWeight(500)
              .fontColor('#111111')
              .maxLines(2)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
            if (win.app) {
              Text(win.app).fontSize(12.5 * this.uiScale).fontColor('#7A7A7A').maxLines(1)
            }
          }
          .width('100%')
          .alignItems(HorizontalAlign.Start)
          .padding({ left: 14, right: 14, top: 12, bottom: 12 })
          .backgroundColor('#FFFFFC')
          .borderRadius(12)
          .border({ width: 0.5, color: '#E8E8E2' })
          .onClick(() => { this.activateWindow(win.id); })
        }, (win: DesktopWindowItem) => win.id)
      }
    }.width('100%').padding({ left: 16, right: 16, top: 4, bottom: 16 })
  }

  private keysForRow(rowKind: string): KeyDef[] {
    if (rowKind === 'digits') return this.digitKeyRow();
    if (rowKind === 'alpha1') return this.alphaRow1();
    if (rowKind === 'alpha2') return this.alphaRow2();
    if (rowKind === 'alpha3') return this.alphaRow3();
    if (rowKind === 'sym1') return this.symbolRow1();
    if (rowKind === 'sym2') return this.symbolRow2();
    if (rowKind === 'sym3') return this.symbolRow3();
    return this.bottomKeyRow();
  }

  @Builder
  computerKeyRow(rowKind: string, horizontalPad: number = 0) {
    Row({ space: 4 }) {
      ForEach(this.keysForRow(rowKind), (key: KeyDef) => {
        Column({ space: 1 }) {
          if (key.shifted && !this.modFn && !this.modShift) {
            Text(key.shifted)
              .fontSize(9 * this.uiScale)
              .fontColor(this.isKeyActive(key) ? '#CCCCCC' : '#8A8A84')
              .maxLines(1)
          }
          Text(this.fnKeyLabel(key))
            .fontSize((this.fnKeyLabel(key).length > 2 ? 11.5 : 14.5) * this.uiScale)
            .fontWeight(key.control ? 500 : 400)
            .fontColor(this.isKeyActive(key) ? '#FFFFFF' : '#111111')
            .maxLines(1)
        }
        .layoutWeight(Math.round(key.weight * 10))
        .height(42)
        .justifyContent(FlexAlign.Center)
        .alignItems(HorizontalAlign.Center)
        .borderRadius(8)
        .backgroundColor(this.isKeyActive(key) ? '#111111' : (key.control ? '#E5E5DF' : '#FFFFFC'))
        .border({ width: { bottom: 1, top: 0.5, left: 0.5, right: 0.5 }, color: this.isKeyActive(key) ? '#111111' : '#D6D6CE' })
        .onClick(() => { this.handleKeyDefTap(key); })
      }, (key: KeyDef) => key.id + ':' + (this.isKeyActive(key) ? '1' : '0') + ':' + this.fnKeyLabel(key))
    }
    .width('100%')
    .padding({ left: horizontalPad, right: horizontalPad })
  }

  @Builder
  keyboardPanel() {
    Column({ space: 8 }) {
      // Official Android-aligned top accessory bar: [Mode Toggle] | [Function Keys] | [Paste] [Dismiss]
      Row({ space: 4 }) {
        Button({ type: ButtonType.Normal }) {
          if (this.fullKeys) {
            Text('输入法')
              .fontSize(12 * this.uiScale)
              .fontWeight(600)
              .fontColor('#111111')
              .maxLines(1)
          } else {
            Image($r('app.media.desktop_keyboard'))
              .width(20)
              .height(20)
              .fillColor('#111111')
          }
        }
        .id('task-desktop-kb-mode')
        .height(36)
        .constraintSize({ minWidth: 40 })
        .padding({ left: 8, right: 8 })
        .borderRadius(8)
        .backgroundColor('#EAEAE4')
        .onClick(() => { this.toggleKeyboardMode(); })

        Scroll() {
          Row({ space: 5 }) {
            DesktopKeyChip({ label: '文/A', active: false, onTap: () => { this.switchInputSource(); } })
              .id('task-desktop-switch-ime').accessibilityText($r('app.string.task_desktop_switch_ime'))
            DesktopKeyChip({ label: 'Esc', active: false, onTap: () => { this.pressKey('Escape'); } })
            DesktopKeyChip({ label: 'Tab', active: false, onTap: () => { this.pressKey('Tab'); } })
            if (this.fullKeys) {
              DesktopKeyChip({ label: '撤销', active: false, onTap: () => {
                this.pressChord(this.platform === 'darwin' ? ['MetaLeft', 'KeyZ'] : ['ControlLeft', 'KeyZ']);
              } })
              DesktopKeyChip({ label: '重做', active: false, onTap: () => {
                this.pressChord(this.platform === 'darwin' ? ['MetaLeft', 'ShiftLeft', 'KeyZ'] : ['ControlLeft', 'KeyY']);
              } })
              DesktopKeyChip({ label: 'Fn', active: this.modFn, onTap: () => { this.modFn = !this.modFn; } })
            } else {
              DesktopKeyChip({ label: 'Ctrl', active: this.modCtrl, onTap: () => { this.modCtrl = !this.modCtrl; } })
              DesktopKeyChip({ label: this.platform === 'darwin' ? '⌥' : 'Alt', active: this.modAlt, onTap: () => { this.modAlt = !this.modAlt; } })
              DesktopKeyChip({ label: 'Shift', active: this.modShift, onTap: () => { this.modShift = !this.modShift; } })
              DesktopKeyChip({ label: this.platform === 'darwin' ? '⌘' : 'Win', active: this.modMeta, onTap: () => { this.modMeta = !this.modMeta; } })
              DesktopKeyChip({ label: '←', active: false, onTap: () => { this.pressKey('ArrowLeft'); } })
              DesktopKeyChip({ label: '↑', active: false, onTap: () => { this.pressKey('ArrowUp'); } })
              DesktopKeyChip({ label: '↓', active: false, onTap: () => { this.pressKey('ArrowDown'); } })
              DesktopKeyChip({ label: '→', active: false, onTap: () => { this.pressKey('ArrowRight'); } })
              DesktopKeyChip({ label: '⌫', active: false, onTap: () => { this.pressKey('Backspace'); } })
                .id('task-desktop-backspace').accessibilityText($r('app.string.task_desktop_backspace'))
              DesktopKeyChip({ label: '↵', active: false, onTap: () => { this.pressKey('Enter'); } })
                .id('task-desktop-enter').accessibilityText($r('app.string.task_desktop_enter'))
            }
          }
        }
        .layoutWeight(1)
        .scrollable(ScrollDirection.Horizontal)
        .scrollBar(BarState.Off)

        if (this.clipboard) {
          PasteButton({ icon: PasteIconStyle.LINES })
            .width(36)
            .height(36)
            .backgroundColor('#EAEAE4')
            .borderRadius(8)
            .iconColor('#111111')
            .onClick((_event: ClickEvent, result: PasteButtonOnClickResult) => {
              if (result === PasteButtonOnClickResult.SUCCESS) this.transfer('paste');
            })
        }

        Button({ type: ButtonType.Normal }) {
          SymbolGlyph($r('sys.symbol.chevron_down')).fontSize(18).fontColor(['#111111'])
        }
        .id('task-desktop-kb-dismiss')
        .width(36)
        .height(36)
        .borderRadius(8)
        .backgroundColor(Color.Transparent)
        .onClick(() => { this.dismissKeyboard(); })
      }
      .width('100%')
      .padding({ left: 8, right: 6 })
      .alignItems(VerticalAlign.Center)

      if (this.fullKeys) {
        // Built-in full computer keyboard (1:1 compact layout from official remoteKeyLayout.ts)
        Column({ space: 5 }) {
          this.computerKeyRow('digits')
          if (this.keySymbols) {
            this.computerKeyRow('sym1')
            this.computerKeyRow('sym2')
            this.computerKeyRow('sym3')
          } else {
            this.computerKeyRow('alpha1')
            this.computerKeyRow('alpha2', 14)
            this.computerKeyRow('alpha3')
          }
          this.computerKeyRow('bottom')
        }
        .width('100%')
        .padding({ left: 6, right: 6, bottom: 2 })
      } else {
        // Phone System IME mode: auto-focused TextInput summons native keyboard immediately
        Row({ space: 8 }) {
          TextInput({ text: this.inputText, placeholder: '输入文字发送到电脑（空内容按回车发送 Enter）', controller: this.desktopTextController })
            .id('task-desktop-text')
            .layoutWeight(1)
            .height(40)
            .maxLength(4096)
            .focusable(true)
            .defaultFocus(true)
            .enableKeyboardOnFocus(true)
            .enterKeyType(EnterKeyType.Send)
            .backgroundColor('#FFFFFC')
            .borderRadius(20)
            .border({ width: 0.5, color: '#D8D8D0' })
            .fontSize(14 * this.uiScale)
            .fontColor('#111111')
            .onAppear(() => { this.focusKeyboardInput(); })
            .onChange((value: string) => { this.inputText = value; })
            .onSubmit((_enterKey: EnterKeyType, event: SubmitEvent) => {
              event.keepEditableState();
              this.submitKeyboardText();
            })
          Button(this.inputText ? '发送' : '回车')
            .id('task-desktop-type')
            .height(40)
            .borderRadius(20)
            .padding({ left: 16, right: 16 })
            .fontSize(14 * this.uiScale)
            .fontWeight(500)
            .fontColor('#FFFFFF')
            .backgroundColor('#111111')
            .onClick(() => { this.submitKeyboardText(); })
        }
        .width('100%')
        .padding({ left: 10, right: 10 })
      }
    }
    .width('100%')
    .padding({ top: 8, bottom: this.keyboardShown && !this.fullKeys ? 8 : Math.max(10, this.bottomInset) })
    .backgroundColor('#F3F4F1')
    .border({ width: { top: 0.5 }, color: '#DFE0DA' })
  }

  @Builder
  floatingMouseControls() {
    Stack() {
      // Bottom Left & Right mouse buttons (matching official Android mobileHtml.ts)
      Row({ space: 80 }) {
        Column() {
          Text('左键')
            .fontSize(13 * this.uiScale)
            .fontWeight(500)
            .fontColor(this.leftBtnHeld ? '#FFFFFF' : '#111111')
        }
        .width(56)
        .height(56)
        .borderRadius(28)
        .justifyContent(FlexAlign.Center)
        .alignItems(HorizontalAlign.Center)
        .backgroundColor(this.leftBtnHeld ? '#111111' : 'rgba(248, 248, 244, 0.88)')
        .border({ width: 1, color: 'rgba(17, 17, 17, 0.18)' })
        .shadow({ radius: 8, color: 'rgba(0,0,0,0.12)', offsetX: 0, offsetY: 2 })
        .onTouch((e: TouchEvent) => { this.handleMouseButtonTouch(0, e); })

        Column() {
          Text('右键')
            .fontSize(13 * this.uiScale)
            .fontWeight(500)
            .fontColor(this.rightBtnHeld ? '#FFFFFF' : '#111111')
        }
        .width(56)
        .height(56)
        .borderRadius(28)
        .justifyContent(FlexAlign.Center)
        .alignItems(HorizontalAlign.Center)
        .backgroundColor(this.rightBtnHeld ? '#111111' : 'rgba(248, 248, 244, 0.88)')
        .border({ width: 1, color: 'rgba(17, 17, 17, 0.18)' })
        .shadow({ radius: 8, color: 'rgba(0,0,0,0.12)', offsetX: 0, offsetY: 2 })
        .onTouch((e: TouchEvent) => { this.handleMouseButtonTouch(2, e); })
      }
      .position({ x: Math.max(12, this.viewWidth / 2 - 96), y: Math.max(60, this.viewHeight - 72) })

      // Right-edge vertical scroll wheel capsule (drag up/down to scroll, tap for middle click)
      Column() {
        Text('▴').fontSize(14).fontColor('#111111')
        Column()
          .width(20)
          .height(34)
          .borderRadius(8)
          .border({ width: 1.5, color: '#111111' })
          .translate({ y: this.wheelGripOffset })
        Text('▾').fontSize(14).fontColor('#111111')
      }
      .width(56)
      .height(118)
      .padding({ top: 10, bottom: 10 })
      .borderRadius(28)
      .justifyContent(FlexAlign.SpaceBetween)
      .alignItems(HorizontalAlign.Center)
      .backgroundColor('rgba(248, 248, 244, 0.88)')
      .border({ width: 1, color: 'rgba(17, 17, 17, 0.18)' })
      .shadow({ radius: 8, color: 'rgba(0,0,0,0.12)', offsetX: 0, offsetY: 2 })
      .position({ x: Math.max(12, this.viewWidth - 68), y: Math.max(60, this.viewHeight - 196) })
      .onTouch((e: TouchEvent) => { this.handleMouseWheelTouch(e); })
    }
    .width('100%')
    .height('100%')
    .hitTestBehavior(HitTestMode.Transparent)
  }

  @Builder
  bottomDock() {
    Row({ space: 4 }) {
      DesktopDockAction({
        icon: $r('app.media.desktop_all_windows'),
        label: '所有窗口',
        controlId: 'task-desktop-dock-windows',
        selected: this.activePanel === 'windows',
        disabled: !this.isInteractive(),
        onTap: () => { this.triggerAllWindows(); },
      })
      DesktopDockAction({
        icon: $r('app.media.desktop_show_desktop'),
        label: '显示桌面',
        controlId: 'task-desktop-dock-desktop',
        selected: false,
        disabled: !this.isInteractive(),
        onTap: () => { this.triggerShowDesktop(); },
      })
      DesktopDockAction({
        icon: $r('app.media.desktop_keyboard'),
        label: '键盘',
        controlId: 'task-desktop-dock-keyboard',
        selected: this.activePanel === 'keyboard',
        disabled: !this.connected || this.viewOnly || (!this.canControl && !this.controlling) || this.changing,
        onTap: () => {
          if (this.activePanel === 'keyboard') {
            this.dismissKeyboard();
          } else {
            this.openKeyboard();
          }
        },
      })
      DesktopDockAction({
        icon: $r('app.media.desktop_sliders'),
        label: '操作',
        controlId: 'task-desktop-dock-operations',
        selected: this.activePanel === 'operations',
        disabled: false,
        onTap: () => {
          if (this.activePanel === 'operations') {
            this.activePanel = 'none';
            this.opsSubpage = 'main';
          } else {
            this.opsSubpage = 'main';
            this.activePanel = 'operations';
          }
        },
      })
    }
    .width('100%')
    .padding({ left: 6, right: 6, top: 6, bottom: Math.max(8, this.bottomInset) })
    .backgroundColor('#F3F4F1')
    .border({ width: { top: 0.5 }, color: '#DFE0DA' })
  }

  aboutToDisappear(): void { this.stop(); }

  build() {
    NavDestination() {
      Column() {
        Stack({ alignContent: Alignment.TopStart }) {
          // 1. Live Desktop / Loading / Error Viewport
          if (this.problem) {
            Column({ space: 14 }) {
              Image($r('app.media.task_monitor')).width(28).height(28).fillColor('#7A7A76')
              Text(this.displayHostName())
                .fontSize(17 * this.uiScale)
                .fontWeight(600)
                .fontColor('#111111')
              Text(this.problem)
                .fontSize(14 * this.uiScale)
                .fontColor('#6E6E6A')
                .textAlign(TextAlign.Center)
                .padding({ left: 28, right: 28 })
              PillAction({ label: $r('app.string.task_try_again'), onTap: () => { this.start(); } })
            }
            .width('100%')
            .height('100%')
            .backgroundColor('#F8F8F4')
            .justifyContent(FlexAlign.Center)
          } else {
            Stack() {
              if (this.connected) {
                Web({ src: $rawfile('desktop-stream.html'), controller: this.web })
                  .javaScriptAccess(true)
                  .domStorageAccess(false)
                  .fileAccess(false)
                  .mediaPlayGestureAccess(false)
                  .onLoadIntercept(e => {
                    const url = e?.data.getRequestUrl() || '';
                    return !(url.startsWith('resource:') && url.endsWith('/desktop-stream.html'));
                  })
                  .onPageEnd(() => {
                    this.webReady = true;
                    this.syncWebViewLayout();
                    const activeViewer = this.viewer;
                    if (this.source && activeViewer) {
                      this.web.runJavaScript('void setFallbackFrame(' + JSON.stringify(this.source) + ')')
                        .then(() => { if (this.viewer === activeViewer) this.webHasFallback = true; })
                        .catch(() => {});
                    }
                    if (activeViewer) this.stream(activeViewer);
                  })
                  .focusable(false)
                  .hitTestBehavior(HitTestMode.None)
                  .width('100%')
                  .height('100%')
              }

              // Backup native JPEG layer until WebView renders fallback or live WebRTC video.
              if (this.connected && !this.rtc && !this.webHasFallback && this.source) {
                Image(this.source)
                  .id('task-desktop-frame')
                  .width('100%')
                  .height('100%')
                  .objectFit(ImageFit.Contain)
                  .hitTestBehavior(HitTestMode.None)
              }

              // Clean official initial connecting screen until first frame arrives.
              if (!this.connected || (!this.rtc && !this.source)) {
                Column({ space: 12 }) {
                  Image($r('app.media.task_monitor')).width(28).height(28).fillColor('#8E8E88')
                  Text(this.displayHostName())
                    .fontSize(17 * this.uiScale)
                    .fontWeight(600)
                    .fontColor('#111111')
                  Row({ space: 8 }) {
                    LoadingProgress().width(18).height(18).color('#6E6E6A')
                    Text($r('app.string.task_desktop_wait'))
                      .fontSize(14 * this.uiScale)
                      .fontColor('#6E6E6A')
                  }.alignItems(VerticalAlign.Center)
                }
                .width('100%')
                .height('100%')
                .backgroundColor('#F8F8F4')
                .justifyContent(FlexAlign.Center)
                .hitTestBehavior(HitTestMode.None)
              }

              // Explicit full-size transparent touch capture layer ABOVE WebView so ArkUI never drops touches.
              if (this.connected) {
                Column()
                  .id('task-desktop-touch-layer')
                  .width('100%')
                  .height('100%')
                  .focusable(false)
                  .backgroundColor(Color.Transparent)
                  .hitTestBehavior(HitTestMode.Block)
                  .onTouch((event: TouchEvent) => {
                    this.handleViewportTouch(event);
                  })
              }

              // Touchpad cursor dot (aligned pixel-for-pixel to desktopRect())
              if (this.inputMode === 'pointer' && this.isInteractive() && this.viewWidth > 0 && this.viewHeight > 0 && this.screenWidth > 0 && this.screenHeight > 0) {
                Circle({ width: 16, height: 16 })
                  .fill('rgba(255, 255, 255, 0.25)')
                  .stroke('#111111')
                  .strokeWidth(2)
                  .position({
                    x: this.cursorScreenX(this.cursorX) - 8,
                    y: this.cursorScreenY(this.cursorY) - 8,
                  })
                  .hitTestBehavior(HitTestMode.None)
              }

              // Direct-touch click feedback ring (matching official Android 450ms fade)
              if (this.inputMode === 'touch' && this.touchFeedbackVisible && this.isInteractive()) {
                Circle({ width: 22, height: 22 })
                  .fill('rgba(255, 255, 255, 0.22)')
                  .stroke('#111111')
                  .strokeWidth(2)
                  .position({
                    x: this.cursorScreenX(this.touchFeedbackX) - 11,
                    y: this.cursorScreenY(this.touchFeedbackY) - 11,
                  })
                  .hitTestBehavior(HitTestMode.None)
              }
            }
            .width('100%')
            .height('100%')
            .clip(true)
            .onAreaChange((_old: Area, area: Area) => {
              const nextW = Number(area.width);
              const nextH = Number(area.height);
              if (nextW > 0 && nextH > 0 && (nextW !== this.viewWidth || nextH !== this.viewHeight)) {
                this.viewWidth = nextW;
                this.viewHeight = nextH;
                this.clampPan(this.panX, this.panY, this.zoom);
                this.syncWebViewLayout();
              }
            })
          }

          // 2. View-Only Badge (bottom-left above dock, matching official Android)
          if (this.connected && this.frameReady && this.viewOnly && this.activePanel === 'none') {
            Text('仅查看')
              .fontSize(12.5 * this.uiScale)
              .fontColor('#111111')
              .padding({ left: 10, right: 10, top: 5, bottom: 5 })
              .backgroundColor('rgba(248, 248, 244, 0.92)')
              .borderRadius(8)
              .position({ x: 12, y: Math.max(60, this.viewHeight - 40) })
              .hitTestBehavior(HitTestMode.None)
          }

          // 3. Optional Floating Mouse Buttons Overlay (Left / Right / Draggable Wheel)
          if (this.showMouseButtons && this.isInteractive() && this.activePanel === 'none') {
            this.floatingMouseControls()
          }

          // 4. Anchored Operations Sheet (above dock, matching Screenshot 8)
          if (this.activePanel === 'operations') {
            this.anchoredSheet('operations')
          }

          // 5. Anchored All Windows Sheet (above dock)
          if (this.activePanel === 'windows') {
            this.anchoredSheet('windows')
          }

          // 6. Floating Top Bar: Top-Left Back Button + Top-Right Network Stats Card
          Row() {
            Button({ type: ButtonType.Normal }) {
              SymbolGlyph($r('sys.symbol.chevron_left')).fontSize(22).fontColor(['#111111'])
            }
            .width(44)
            .height(44)
            .backgroundColor(Color.Transparent)
            .onClick(() => { this.close(); })

            Blank()

            if (this.connected && this.frameReady && this.activePanel === 'none') {
              this.networkStatusBadge()
            }
          }
          .width('100%')
          .alignItems(VerticalAlign.Top)
          .padding({ left: 10, right: 12, top: Math.max(10, this.topInset + 8) })
          .hitTestBehavior(HitTestMode.Transparent)
        }
        .width('100%')
        .layoutWeight(1)
        .backgroundColor('#F8F8F4')

        // 7. Bottom Keyboard Panel (replaces dock when active) OR Bottom 4-Button Light Dock
        if (this.activePanel === 'keyboard') {
          this.keyboardPanel()
        } else {
          this.bottomDock()
        }
      }.width('100%').height('100%').backgroundColor('#F3F4F1')
    }
    .hideTitleBar(true)
    .onShown(() => { this.start(); })
    .onHidden(() => { this.stop(); })
    .onBackPressed(() => {
      if (this.activePanel === 'keyboard') {
        this.dismissKeyboard();
        return true;
      }
      if (this.activePanel !== 'none') {
        if (this.activePanel === 'operations' && this.opsSubpage !== 'main') {
          this.opsSubpage = 'main';
        } else {
          this.activePanel = 'none';
        }
        return true;
      }
      this.close();
      return true;
    })
  }
}
