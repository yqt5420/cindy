import { DrawerDay, DrawerPlan, UsageBalanceRow, UsageBreakdownDetail, UsageBreakdownRow, UsageDashboardData, managementText } from '../services/homeManagement';
import { ModelBrandIcon } from './ModelBrandIcon';

function chartColor(token: string): Resource {
  switch (token) {
    case 'teal': return $r('app.color.tag_teal');
    case 'pink': return $r('app.color.tag_pink');
    case 'purple': return $r('app.color.tag_purple');
    case 'indigo': return $r('app.color.tag_indigo');
    case 'orange': return $r('app.color.tag_orange');
    case 'blue': return $r('app.color.tag_blue');
    case 'coral': return $r('app.color.tag_coral');
    case 'yellow': return $r('app.color.tag_yellow');
    default: return $r('app.color.tag_gray');
  }
}

@Component
export struct QuotaTubeCapsule {
  @Prop fill: number = 0;
  @Prop level: string = 'normal';
  @Prop compact: boolean = false;
  @Prop panelMode: boolean = false;
  @Prop stale: boolean = false;
  @Prop emphasized: boolean = false;

  private tubeWidth(): number { return this.compact ? 26 : 34; }
  private tubeHeight(): number { return this.compact ? 50 : 84; }
  private tubeInset(): number { return this.compact ? 2.5 : 3; }

  private liquidHeight(): number {
    const clamped = Math.min(1, Math.max(0, this.fill));
    if (clamped <= 0) return 0;
    const innerH = this.tubeHeight() - this.tubeInset() * 2;
    return Math.max(4, innerH * clamped);
  }

  private liquidColor(): ResourceColor {
    if (this.level === 'error') return $r('app.color.danger');
    if (this.level === 'warn') return $r('app.color.tag_orange');
    return this.panelMode ? '#7A7A76' : '#12B59A';
  }

  build() {
    Stack({ alignContent: Alignment.Bottom }) {
      if (this.liquidHeight() > 0) {
        Column()
          .width('100%')
          .height(this.liquidHeight())
          .borderRadius(Math.max(4, (this.tubeWidth() - this.tubeInset() * 2) / 2))
          .backgroundColor(this.liquidColor())
      }
    }
      .width(this.tubeWidth())
      .height(this.tubeHeight())
      .padding(this.tubeInset())
      .borderRadius(this.tubeWidth() / 2)
      .backgroundColor('#F2F2EE')
      .border({
        width: this.emphasized ? 1.25 : 1,
        color: this.emphasized ? $r('app.color.border_strong') : $r('app.color.line'),
        radius: this.tubeWidth() / 2,
      })
      .clip(true)
      .opacity(this.stale ? 0.45 : 1)
  }
}

@Component
export struct UsageDashboardView {
  @StorageProp('uiTypeScale') private uiScale: number = 1;
  @Prop data: UsageDashboardData;
  @Prop locale: string = 'zh-CN';
  @State private otherExpanded: boolean = false;

  private isZh(): boolean { return /^zh/i.test(this.locale || ''); }
  private label(key: string): string { return managementText(this.locale, key); }

  private scopeLabel(): string {
    return this.data.local
      ? managementText(this.locale, 'localScope', { name: this.data.hostName || '' })
      : this.label('allScope');
  }

  private planRows(): DrawerPlan[][] {
    const plans = this.data.plans || [];
    const cols = plans.length <= 4 ? Math.max(1, plans.length) : 4;
    const out: DrawerPlan[][] = [];
    for (let i = 0; i < plans.length; i += cols) {
      out.push(plans.slice(i, i + cols));
    }
    return out;
  }

  @Builder
  planColumn(source: DrawerPlan) {
    Column({ space: 6 }) {
      Row({ space: 1 }) {
        Text(source.rawValue || source.value)
          .fontSize(22 * this.uiScale)
          .fontWeight(600)
          .fontColor($r('app.color.ink'))
          .maxLines(1)
        if (source.unit) {
          Text(source.unit)
            .fontSize(12 * this.uiScale)
            .fontColor($r('app.color.muted'))
            .margin({ bottom: 2 })
        }
      }.alignItems(VerticalAlign.Bottom)
      QuotaTubeCapsule({
        fill: source.fill,
        level: source.level,
        compact: false,
        panelMode: false,
        stale: source.stale || !!this.data.stale,
        emphasized: !!source.emphasized,
      })
      Column({ space: 2 }) {
        if (source.brand) {
          ModelBrandIcon({ brand: source.brand, control: 'usage-plan-' + source.id, glyphSize: 15 })
        }
        Text(source.name)
          .fontSize(12 * this.uiScale)
          .fontColor($r('app.color.muted'))
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .textAlign(TextAlign.Center)
        if (source.when) {
          Text(source.when)
            .fontSize(12 * this.uiScale)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.muted'))
            .maxLines(1)
            .textAlign(TextAlign.Center)
        }
      }.alignItems(HorizontalAlign.Center).width('100%')
    }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Center)
      .opacity(source.stale || !!this.data.stale ? 0.65 : 1)
      .accessibilityGroup(true)
  }

  build() {
    Scroll() {
      Column({ space: 16 }) {
        if (this.data.hostName) {
          Text(this.data.hostName)
            .fontSize(17 * this.uiScale)
            .fontWeight(600)
            .fontColor($r('app.color.ink'))
            .width('100%')
            .padding({ left: 2, right: 2 })
        }

        if (this.data.plans.length > 0) {
          Column({ space: 18 }) {
            Row() {
              Text(this.label('plans') || (this.isZh() ? '套餐余量' : 'Plan quotas'))
                .fontSize(16 * this.uiScale)
                .fontWeight(600)
                .fontColor($r('app.color.ink'))
                .layoutWeight(1)
              if (this.data.stale) {
                Text(this.data.stale)
                  .fontSize(12 * this.uiScale)
                  .fontColor($r('app.color.faint'))
              }
            }.width('100%')
            ForEach(this.planRows(), (group: DrawerPlan[], rowIdx: number) => {
              Row({ space: 12 }) {
                ForEach(group, (source: DrawerPlan) => {
                  this.planColumn(source)
                }, (source: DrawerPlan) => source.id)
              }.width('100%').justifyContent(FlexAlign.SpaceEvenly)
            }, (_g: DrawerPlan[], idx: number) => 'plan-row-' + idx)
          }
            .width('100%')
            .padding({ left: 18, right: 18, top: 18, bottom: 20 })
            .backgroundColor($r('app.color.panel'))
            .borderRadius(16)
            .border({ width: 0.5, color: $r('app.color.line') })
        }

        Column({ space: 16 }) {
          Row({ space: 8 }) {
            Text(this.data.dayLabel)
              .fontSize(16 * this.uiScale)
              .fontWeight(600)
              .fontColor($r('app.color.ink'))
              .layoutWeight(1)
            Text(this.scopeLabel())
              .fontSize(13 * this.uiScale)
              .fontColor($r('app.color.muted'))
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .constraintSize({ maxWidth: '58%' })
          }.width('100%')

          if (this.data.hasToday) {
            Column({ space: 4 }) {
              Row({ space: 6 }) {
                Text(this.data.todayTokens)
                  .fontSize(32 * this.uiScale)
                  .fontWeight(600)
                  .fontColor($r('app.color.ink'))
                Text(this.label('tokenUnit') || 'token')
                  .fontSize(14 * this.uiScale)
                  .fontColor($r('app.color.muted'))
                  .margin({ bottom: 5 })
              }.alignItems(VerticalAlign.Bottom)
              Text((this.isZh() ? '估算价值 ' : 'Est. value ') + this.data.estimatedValue +
                (this.isZh() ? ' · 实际费用 ' : ' · Actual cost ') + this.data.actualCost)
                .fontSize(13 * this.uiScale)
                .fontColor($r('app.color.muted'))
            }.width('100%').alignItems(HorizontalAlign.Start)

            Column({ space: 8 }) {
              if (this.data.dailyAverageLabel) {
                Text(this.data.dailyAverageLabel)
                  .fontSize(13 * this.uiScale)
                  .fontColor($r('app.color.muted'))
                  .width('100%')
                  .textAlign(TextAlign.End)
              }
              Stack({ alignContent: Alignment.Bottom }) {
                Row({ space: 2 }) {
                  ForEach(this.data.bars, (day: DrawerDay) => {
                    Column() {
                      ForEach(day.segments, (value: number, segIdx: number) => {
                        if (value > 0) {
                          Column()
                            .width('100%')
                            .layoutWeight(value)
                            .backgroundColor(chartColor(this.data.colors[segIdx] || 'gray'))
                        }
                      }, (_v: number, segIdx: number) => String(segIdx))
                    }
                      .layoutWeight(1)
                      .height(Math.max(0, Math.round(day.fraction * 108)))
                      .borderRadius({ topLeft: 2, topRight: 2 })
                      .clip(true)
                      .rotate({ angle: 180 })
                  }, (_d: DrawerDay, idx: number) => String(idx))
                }.width('100%').height(108).alignItems(VerticalAlign.Bottom)

                if (this.data.averageFraction > 0) {
                  Row()
                    .width('100%')
                    .height(1)
                    .border({
                      width: { top: 1 },
                      style: { top: BorderStyle.Dashed },
                      color: $r('app.color.faint'),
                    })
                    .margin({ bottom: Math.round(108 * this.data.averageFraction) })
                    .hitTestBehavior(HitTestMode.None)
                }
              }.width('100%').height(108)

              Row() {
                Text(this.data.startDate)
                  .fontSize(12 * this.uiScale)
                  .fontColor($r('app.color.muted'))
                Blank()
                Text(this.data.endDate)
                  .fontSize(12 * this.uiScale)
                  .fontColor($r('app.color.muted'))
              }.width('100%')
            }.width('100%')

            Divider().color($r('app.color.line')).strokeWidth(0.5)

            Column({ space: 10 }) {
              Row() {
                Text(this.isZh() ? '累计 Token' : 'Total tokens')
                  .fontSize(16 * this.uiScale)
                  .fontWeight(600)
                  .fontColor($r('app.color.ink'))
                  .layoutWeight(1)
                Text(this.data.totalTokens)
                  .fontSize(16 * this.uiScale)
                  .fontWeight(600)
                  .fontColor($r('app.color.ink'))
              }.width('100%')
              ForEach(this.data.breakdown, (item: UsageBreakdownRow, idx: number) => {
                Column({ space: 6 }) {
                  if (item.details && item.details.length > 0) {
                    Row({ space: 8 }) {
                      Circle().width(8).height(8).fill(chartColor(item.color))
                      Text(item.label)
                        .fontSize(14 * this.uiScale)
                        .fontColor($r('app.color.muted'))
                        .layoutWeight(1)
                        .maxLines(1)
                        .textOverflow({ overflow: TextOverflow.Ellipsis })
                      Text(item.percent.toString() + '% · ' + item.tokens)
                        .fontSize(14 * this.uiScale)
                        .fontColor($r('app.color.muted'))
                      SymbolGlyph(this.otherExpanded ? $r('sys.symbol.chevron_down') : $r('sys.symbol.chevron_right'))
                        .fontSize(12)
                        .fontColor([$r('app.color.muted')])
                    }
                      .width('100%')
                      .constraintSize({ minHeight: 32 })
                      .alignItems(VerticalAlign.Center)
                      .onClick(() => { this.otherExpanded = !this.otherExpanded; })
                    if (this.otherExpanded) {
                      Column({ space: 4 }) {
                        ForEach(item.details, (sub: UsageBreakdownDetail, sIdx: number) => {
                          Row({ space: 8 }) {
                            Text(sub.name)
                              .fontSize(13 * this.uiScale)
                              .fontColor($r('app.color.faint'))
                              .layoutWeight(1)
                              .maxLines(1)
                              .textOverflow({ overflow: TextOverflow.Ellipsis })
                            Text(sub.tokens)
                              .fontSize(13 * this.uiScale)
                              .fontColor($r('app.color.faint'))
                          }.width('100%')
                        }, (sub: UsageBreakdownDetail, sIdx: number) => sIdx.toString() + ':' + sub.name)
                      }.width('100%').padding({ left: 16, top: 2 })
                    }
                  } else {
                    Row({ space: 8 }) {
                      Circle().width(8).height(8).fill(chartColor(item.color))
                      Text(item.label)
                        .fontSize(14 * this.uiScale)
                        .fontColor($r('app.color.muted'))
                        .layoutWeight(1)
                        .maxLines(1)
                        .textOverflow({ overflow: TextOverflow.Ellipsis })
                      Text(item.percent.toString() + '% · ' + item.tokens)
                        .fontSize(14 * this.uiScale)
                        .fontColor($r('app.color.muted'))
                    }.width('100%')
                  }
                }.width('100%')
              }, (item: UsageBreakdownRow, idx: number) => idx.toString() + ':' + item.label)
            }.width('100%')
          } else {
            Text(this.isZh() ? '暂无用量数据' : 'Usage unavailable')
              .fontSize(14 * this.uiScale)
              .fontColor($r('app.color.muted'))
          }
        }
          .width('100%')
          .padding({ left: 18, right: 18, top: 18, bottom: 18 })
          .backgroundColor($r('app.color.panel'))
          .borderRadius(16)
          .border({ width: 0.5, color: $r('app.color.line') })

        ForEach(this.data.balances, (bal: UsageBalanceRow) => {
          Row() {
            Text(bal.title).fontSize(14 * this.uiScale).fontColor($r('app.color.muted')).layoutWeight(1)
            Text(bal.value).fontSize(14 * this.uiScale).fontColor($r('app.color.muted'))
          }.width('100%').padding({ left: 4, right: 4 })
        }, (bal: UsageBalanceRow) => bal.id)

        if (this.data.updatedLabel) {
          Text((this.isZh() ? '上次更新 ' : 'Last updated ') + this.data.updatedLabel)
            .fontSize(13 * this.uiScale)
            .fontColor($r('app.color.faint'))
            .width('100%')
            .padding({ left: 4, right: 4, bottom: 12 })
        }
      }.width('100%').alignItems(HorizontalAlign.Start).padding({ left: 16, right: 16, top: 12, bottom: 24 })
    }.width('100%').layoutWeight(1).align(Alignment.Top).scrollBar(BarState.Auto).edgeEffect(EdgeEffect.Spring)
  }
}
