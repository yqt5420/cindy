import { Workspace, RemoteTerminalSession } from '../services/workspace';
import { PillAction } from './Controls';

function stripAnsi(input: string): string {
  // Strip CSI, OSC, and 2-byte ESC control sequences for clean monospace rendering.
  return input
    .replace(/\x1b\][^\x07\x1b]*(?:\x07|\x1b\\)/g, '')
    .replace(/\x1b\[[0-?]*[ -/]*[@-~]/g, '')
    .replace(/\x1b[@-Z\\-_]/g, '')
    .replace(/\r\n/g, '\n')
    .replace(/\r/g, '\n');
}

@Component
export struct TaskTerminalPage {
  workspace?: Workspace;
  @Prop deviceId: string = '';
  @Prop hostName: string = '';
  close: () => void = () => {};
  @StorageProp('uiTypeScale') private uiScale: number = 1;

  @State private connecting: boolean = true;
  @State private exited: boolean = false;
  @State private shellName: string = '远程终端';
  @State private cwd: string = '';
  @State private output: string = '';
  @State private command: string = '';
  @State private problem: string = '';

  private session?: RemoteTerminalSession;
  private cursor: number = 0;
  private pollTimer: number = -1;
  private pingTimer: number = -1;
  private epoch: number = 0;
  private scroller: Scroller = new Scroller();

  private appendOutput(chunk: string): void {
    const clean = stripAnsi(chunk);
    if (!clean) return;
    let next = this.output + clean;
    if (next.length > 48000) next = next.slice(next.length - 48000);
    this.output = next;
    setTimeout(() => {
      try { this.scroller.scrollEdge(Edge.Bottom); } catch {}
    }, 30);
  }

  private errorMessage(err: Error): string {
    const msg = err?.message || '';
    if (msg.includes('DISABLED')) return '这台电脑尚未开启远程终端。\n请在电脑端打开 Cindy → 设置 → 远程连接，开启「允许远程终端」后重试。';
    if (msg.includes('CHANNEL_NOT_ALLOWED')) return '当前电脑版本暂不支持远程终端，请更新电脑端 Cindy 后重试。';
    if (msg.includes('LIMIT')) return '电脑端远程终端会话数已达上限，请关闭其他终端后重试。';
    return '连接远程终端失败，请确认电脑在线后重试。';
  }

  private async start(): Promise<void> {
    if (this.session || !this.workspace) return;
    const ep = ++this.epoch;
    this.connecting = true;
    this.problem = '';
    this.exited = false;
    this.output = '';
    this.cursor = 0;
    try {
      const term = this.deviceId
        ? this.workspace.deviceTerminal(this.deviceId, () => this.epoch === ep)
        : this.workspace.taskTerminal();
      this.session = term;
      const info = await term.open(80, 28);
      if (this.epoch !== ep || this.session !== term) return;
      this.shellName = info.shellDisplayName || 'Shell';
      this.cwd = info.cwd || '';
      this.cursor = info.cursor;
      this.exited = info.status === 'exited';
      this.connecting = false;
      this.schedulePoll(term, ep);
      this.schedulePing(term, ep);
    } catch (e) {
      if (this.epoch === ep) {
        this.connecting = false;
        this.problem = this.errorMessage(e as Error);
        this.session = undefined;
      }
    }
  }

  private schedulePoll(term: RemoteTerminalSession, ep: number): void {
    clearTimeout(this.pollTimer);
    this.pollTimer = setTimeout(async () => {
      if (this.epoch !== ep || this.session !== term) return;
      try {
        const res = await term.read(this.cursor);
        if (this.epoch !== ep || this.session !== term) return;
        this.cursor = res.cursor;
        if (res.chunks.length > 0) this.appendOutput(res.chunks.join(''));
        if (res.exited) this.exited = true;
        this.schedulePoll(term, ep);
      } catch {
        if (this.epoch === ep && this.session === term) {
          this.schedulePoll(term, ep);
        }
      }
    }, 350);
  }

  private schedulePing(term: RemoteTerminalSession, ep: number): void {
    clearTimeout(this.pingTimer);
    this.pingTimer = setTimeout(async () => {
      if (this.epoch !== ep || this.session !== term) return;
      try {
        const res = await term.ping();
        if (this.epoch !== ep || this.session !== term) return;
        if (res.status === 'exited') this.exited = true;
        this.schedulePing(term, ep);
      } catch {}
    }, 14000);
  }

  private async stop(): Promise<void> {
    this.epoch++;
    clearTimeout(this.pollTimer);
    clearTimeout(this.pingTimer);
    const term = this.session;
    this.session = undefined;
    await term?.close().catch(() => {});
  }

  private async sendRaw(data: string): Promise<void> {
    const term = this.session;
    if (!term || !data) return;
    try {
      await term.write(data);
    } catch {}
  }

  private async submitCommand(): Promise<void> {
    const line = this.command;
    this.command = '';
    await this.sendRaw(line + '\r');
  }

  private async restartTerminal(): Promise<void> {
    const term = this.session;
    if (!term) {
      await this.start();
      return;
    }
    try {
      const info = await term.restart(80, 28);
      this.cursor = info.cursor;
      this.exited = false;
      this.output = '';
    } catch (e) {
      this.problem = this.errorMessage(e as Error);
    }
  }

  @Builder
  quickKey(label: string, onTap: () => void) {
    Button(label)
      .height(32)
      .padding({ left: 11, right: 11 })
      .borderRadius(8)
      .fontSize(12.5 * this.uiScale)
      .fontColor('#EAEAE6')
      .backgroundColor('#2B2C30')
      .onClick(onTap)
  }

  aboutToDisappear(): void { this.stop(); }

  build() {
    NavDestination() {
      Column() {
        Row({ space: 8 }) {
          Button({ type: ButtonType.Normal }) {
            SymbolGlyph($r('sys.symbol.chevron_left')).fontSize(20).fontColor(['#F2F2EE'])
          }
          .width(40)
          .height(40)
          .backgroundColor(Color.Transparent)
          .onClick(() => { this.close(); })

          Column({ space: 2 }) {
            Text(this.hostName ? `${this.hostName} · ${this.shellName}` : this.shellName)
              .fontSize(15 * this.uiScale)
              .fontWeight(600)
              .fontColor('#F2F2EE')
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
            if (this.cwd) {
              Text(this.cwd)
                .fontSize(11.5 * this.uiScale)
                .fontColor('#9A9CA2')
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
            }
          }.layoutWeight(1).alignItems(HorizontalAlign.Start)

          Button({ type: ButtonType.Normal }) {
            SymbolGlyph($r('sys.symbol.arrow_clockwise')).fontSize(17).fontColor(['#EAEAE6'])
          }
          .width(38)
          .height(38)
          .backgroundColor(Color.Transparent)
          .onClick(() => { this.restartTerminal(); })
        }
        .width('100%')
        .padding({ left: 8, right: 10, top: 8, bottom: 8 })
        .backgroundColor('#18191C')
        .border({ width: { bottom: 0.5 }, color: '#2B2C31' })

        if (this.problem) {
          Column({ space: 14 }) {
            Text(this.problem)
              .fontSize(14 * this.uiScale)
              .lineHeight(21 * this.uiScale)
              .fontColor('#D6D6D2')
              .textAlign(TextAlign.Center)
              .padding({ left: 28, right: 28 })
            PillAction({ label: $r('app.string.retry'), onTap: () => { this.start(); } })
          }.width('100%').layoutWeight(1).justifyContent(FlexAlign.Center)
        } else if (this.connecting) {
          Column({ space: 10 }) {
            LoadingProgress().width(28).height(28).color('#EAEAE6')
            Text('正在连接远程终端…').fontSize(13.5 * this.uiScale).fontColor('#A8AAB0')
          }.width('100%').layoutWeight(1).justifyContent(FlexAlign.Center)
        } else {
          Scroll(this.scroller) {
            Text(this.output || ' ')
              .fontSize(13 * this.uiScale)
              .lineHeight(19 * this.uiScale)
              .fontFamily('monospace')
              .fontColor('#E8EAE6')
              .copyOption(CopyOptions.LocalDevice)
              .width('100%')
              .padding({ left: 12, right: 12, top: 10, bottom: 16 })
          }
          .layoutWeight(1)
          .width('100%')
          .align(Alignment.TopStart)
          .scrollBar(BarState.Auto)

          if (this.exited) {
            Row({ space: 8 }) {
              Text('终端进程已退出').fontSize(13 * this.uiScale).fontColor('#D4A754').layoutWeight(1)
              Button('重新启动')
                .height(32)
                .borderRadius(16)
                .fontSize(12.5 * this.uiScale)
                .fontColor('#111111')
                .backgroundColor('#F2F2EE')
                .onClick(() => { this.restartTerminal(); })
            }
            .width('100%')
            .padding({ left: 12, right: 12, top: 8, bottom: 8 })
            .backgroundColor('#222327')
          }

          Column({ space: 8 }) {
            Scroll() {
              Row({ space: 6 }) {
                this.quickKey('Ctrl+C', () => { this.sendRaw('\x03'); })
                this.quickKey('Tab', () => { this.sendRaw('\t'); })
                this.quickKey('Esc', () => { this.sendRaw('\x1b'); })
                this.quickKey('↑', () => { this.sendRaw('\x1b[A'); })
                this.quickKey('↓', () => { this.sendRaw('\x1b[B'); })
                this.quickKey('Ctrl+L', () => { this.output = ''; this.sendRaw('\x0c'); })
                this.quickKey('Ctrl+D', () => { this.sendRaw('\x04'); })
              }.padding({ left: 12, right: 12 })
            }.scrollable(ScrollDirection.Horizontal).scrollBar(BarState.Off).width('100%')

            Row({ space: 8 }) {
              TextInput({ text: this.command, placeholder: '输入命令并发送…' })
                .layoutWeight(1)
                .height(40)
                .fontSize(14 * this.uiScale)
                .fontFamily('monospace')
                .fontColor('#F2F2EE')
                .placeholderColor('#7E8088')
                .backgroundColor('#26272B')
                .borderRadius(20)
                .enterKeyType(EnterKeyType.Send)
                .onChange((v: string) => { this.command = v; })
                .onSubmit((_enterKey: EnterKeyType, event: SubmitEvent) => {
                  event.keepEditableState();
                  this.submitCommand();
                })
              Button('发送')
                .height(40)
                .borderRadius(20)
                .padding({ left: 16, right: 16 })
                .fontSize(14 * this.uiScale)
                .fontWeight(500)
                .fontColor('#111111')
                .backgroundColor('#F2F2EE')
                .onClick(() => { this.submitCommand(); })
            }.width('100%').padding({ left: 12, right: 12 })
          }
          .width('100%')
          .padding({ top: 8, bottom: 10 })
          .backgroundColor('#18191C')
          .border({ width: { top: 0.5 }, color: '#2B2C31' })
        }
      }.width('100%').height('100%').backgroundColor('#111214')
    }
    .hideTitleBar(true)
    .onShown(() => { this.start(); })
    .onHidden(() => { this.stop(); })
    .onBackPressed(() => { this.close(); return true; })
  }
}
