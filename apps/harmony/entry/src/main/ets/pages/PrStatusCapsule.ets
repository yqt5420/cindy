import { PrMenuLink } from '../services/taskActions';
import { animateMotion, MOTION_BASE_MS } from './Motion';

function prUrgencyRank(pr: PrMenuLink): number {
  const s = (pr.status || '').toLowerCase();
  const c = (pr.checksState || '').toLowerCase();
  if (s === 'merged') return 7;
  if (s === 'closed') return 8;
  if (c === 'failed' || c === 'failure' || c === 'error') return 1;
  if (pr.conflicts) return 2;
  if (c === 'pending' || c === 'running' || c === 'queued') return 3;
  if (c === 'passed' || c === 'success') return 4;
  if (s === 'open') return 5;
  if (s === 'draft') return 6;
  return 9;
}

function prToneColor(pr: PrMenuLink): Resource {
  const s = (pr.status || '').toLowerCase();
  const c = (pr.checksState || '').toLowerCase();
  if (s === 'merged') return $r('app.color.syntax_function');
  if (s === 'closed') return $r('app.color.faint');
  if (c === 'failed' || c === 'failure' || c === 'error') return $r('app.color.status_error');
  if (pr.conflicts) return $r('app.color.warning');
  if (c === 'pending' || c === 'running' || c === 'queued') return $r('app.color.running');
  if (c === 'passed' || c === 'success') return $r('app.color.status_done');
  if (s === 'open') return $r('app.color.status_done');
  return $r('app.color.muted');
}

function prShortLabel(pr: PrMenuLink): Resource {
  const s = (pr.status || '').toLowerCase();
  const c = (pr.checksState || '').toLowerCase();
  if (s === 'merged') return $r('app.string.pr_capsule_merged');
  if (s === 'closed') return $r('app.string.pr_capsule_closed');
  if (c === 'failed' || c === 'failure' || c === 'error') return $r('app.string.pr_capsule_failed');
  if (pr.conflicts) return $r('app.string.pr_capsule_conflict');
  if (c === 'pending' || c === 'running' || c === 'queued') return $r('app.string.pr_capsule_pending');
  if (c === 'passed' || c === 'success') return $r('app.string.pr_capsule_passed');
  if (s === 'open') return $r('app.string.pr_capsule_open');
  if (s === 'draft') return $r('app.string.pr_capsule_draft');
  return $r('app.string.pr_capsule_unavailable');
}

@Component
export struct PrStatusCapsule {
  @StorageProp('uiTypeScale') private uiScale: number = 1;
  @Prop prs: PrMenuLink[] = [];
  onOpenPr: (url: string) => void = () => {};
  onManagePrs: () => void = () => {};
  @State private expanded: boolean = false;

  private sorted(): PrMenuLink[] {
    return this.prs.slice().sort((a: PrMenuLink, b: PrMenuLink) => prUrgencyRank(a) - prUrgencyRank(b));
  }

  private allTerminal(): boolean {
    return this.prs.length > 0 && this.prs.every((p: PrMenuLink) => p.status === 'merged' || p.status === 'closed');
  }

  build() {
    if (this.prs.length > 0) {
      Column({ space: 6 }) {
        if (!this.expanded) {
          Row() {
            Button({ type: ButtonType.Capsule }) {
              Row({ space: 6 }) {
                Row({ space: 3 }) {
                  ForEach(this.sorted().slice(0, 3), (pr: PrMenuLink) => {
                    Circle()
                      .width(8)
                      .height(8)
                      .fill(prToneColor(pr))
                  }, (pr: PrMenuLink) => pr.id + ':' + pr.status + ':' + (pr.checksState || '') + ':' + (pr.conflicts ? '1' : '0'))
                }.alignItems(VerticalAlign.Center)
                if (this.prs.length > 3) {
                  Text('+' + (this.prs.length - 3).toString())
                    .fontSize(11.5 * this.uiScale)
                    .fontColor($r('app.color.muted'))
                }
                Text(this.sorted().length === 1 ? this.sorted()[0].title : $r('app.string.pr_capsule_count', this.prs.length))
                  .fontSize(12.5 * this.uiScale)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(this.allTerminal() ? $r('app.color.muted') : $r('app.color.ink'))
                  .maxLines(1)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
                  .constraintSize({ maxWidth: 160 })
                Text('·').fontSize(12 * this.uiScale).fontColor($r('app.color.faint'))
                Text(prShortLabel(this.sorted()[0]))
                  .fontSize(12 * this.uiScale)
                  .fontColor(this.allTerminal() ? $r('app.color.faint') : $r('app.color.muted'))
                  .maxLines(1)
                SymbolGlyph($r('sys.symbol.chevron_up'))
                  .fontSize(11)
                  .fontColor([$r('app.color.faint')])
              }.padding({ left: 10, right: 10 })
            }
              .id('task-pr-capsule')
              .height(32)
              .backdropBlur(28)
              .backgroundColor($r('app.color.glass_surface'))
              .borderWidth(0.75)
              .borderColor($r('app.color.glass_rim'))
              .shadow({ radius: 10, color: $r('app.color.glass_shadow'), offsetY: 2 })
              .onClick(() => {
                animateMotion(this.getUIContext(), MOTION_BASE_MS, () => { this.expanded = true; });
              })
            Blank()
          }.width('100%').padding({ left: 2, right: 2 })
        } else {
          Column({ space: 6 }) {
            Row({ space: 8 }) {
              Text($r('app.string.pr_capsule_count', this.prs.length))
                .fontSize(12.5 * this.uiScale)
                .fontWeight(FontWeight.Medium)
                .fontColor($r('app.color.muted'))
                .layoutWeight(1)
              Button($r('app.string.pr_manage'), { type: ButtonType.Normal })
                .id('task-pr-capsule-manage')
                .height(26).padding({ left: 8, right: 8 })
                .fontSize(12 * this.uiScale).fontColor($r('app.color.action'))
                .backgroundColor(Color.Transparent)
                .onClick(() => this.onManagePrs())
              Button($r('app.string.pr_capsule_collapse'), { type: ButtonType.Normal })
                .id('task-pr-capsule-collapse')
                .height(26).padding({ left: 8, right: 8 })
                .fontSize(12 * this.uiScale).fontColor($r('app.color.muted'))
                .backgroundColor(Color.Transparent)
                .onClick(() => {
                  animateMotion(this.getUIContext(), MOTION_BASE_MS, () => { this.expanded = false; });
                })
            }.width('100%').padding({ left: 14, right: 10 }).alignItems(VerticalAlign.Center)

            Scroll() {
              Row({ space: 8 }) {
                ForEach(this.sorted(), (pr: PrMenuLink) => {
                  Button({ type: ButtonType.Normal }) {
                    Column({ space: 4 }) {
                      Row({ space: 6 }) {
                        Circle().width(8).height(8).fill(prToneColor(pr))
                        Text(pr.title)
                          .fontSize(13 * this.uiScale)
                          .fontWeight(FontWeight.Medium)
                          .fontColor($r('app.color.ink'))
                          .maxLines(1)
                          .textOverflow({ overflow: TextOverflow.Ellipsis })
                          .flexShrink(1)
                      }.alignItems(VerticalAlign.Center)
                      Text(pr.statusLabel || '')
                        .fontSize(11.5 * this.uiScale)
                        .fontColor($r('app.color.muted'))
                        .maxLines(1)
                        .textOverflow({ overflow: TextOverflow.Ellipsis })
                    }.alignItems(HorizontalAlign.Start).padding({ left: 10, right: 10, top: 7, bottom: 7 })
                  }
                    .id('task-pr-card-' + pr.id)
                    .constraintSize({ minWidth: 136, maxWidth: 220 })
                    .backgroundColor($r('app.color.panel'))
                    .borderRadius(10)
                    .borderWidth(0.5)
                    .borderColor($r('app.color.line'))
                    .onClick(() => { if (pr.url) this.onOpenPr(pr.url); })
                }, (pr: PrMenuLink) => pr.id + ':' + pr.statusLabel + ':' + (pr.checksState || ''))
              }.padding({ left: 12, right: 12 })
            }
              .width('100%')
              .scrollable(ScrollDirection.Horizontal)
              .scrollBar(BarState.Off)
              .edgeEffect(EdgeEffect.Spring)
          }.width('100%')
        }
      }.width('100%')
    }
  }
}
