import { SessionUsage, UsageLine } from '../services/taskActions';
import { PickerBrand } from '../services/modelBrand';

export function usageLabel(key: string): ResourceStr {
  if (key === 'balance') return $r('app.string.account_balance');
  if (key === 'cycle') return $r('app.string.account_cycle');
  if (key === 'today') return $r('app.string.account_today');
  if (key === 'credits') return $r('app.string.account_credits');
  return key;
}

@Component
export struct TaskUsageCard {
  @StorageProp('uiTypeScale') private uiScale: number = 1;
  @Prop title: string = '';
  @Prop providerName: string = '';
  @Prop brand?: PickerBrand = undefined;
  @Prop usage?: SessionUsage = undefined;
  @Prop loading: boolean = false;
  onOpen: () => void = () => {};

  private headingText(): string {
    const parts: string[] = [];
    if (this.title) parts.push(this.title);
    const provider = this.usage?.provider || this.providerName;
    if (provider && provider !== this.title) parts.push(provider);
    if (this.usage?.plan && !this.usage.accountOnly) parts.push(this.usage.plan);
    return parts.join(' · ');
  }

  private contextValue(): string {
    const full = this.usage?.context || '';
    if (!full) return this.loading ? '读取中…' : '暂未获取';
    const pct = full.split(' · ').find((part: string) => part.endsWith('%'));
    return pct || full;
  }

  private costValue(): string {
    if (this.usage?.cost) return this.usage.cost;
    return this.loading ? '读取中…' : '暂无任务用量';
  }

  private quotaValue(line: UsageLine): ResourceStr {
    const value = line.value.split(' · ')[0];
    return value.endsWith('%') ? $r('app.string.task_quota_remaining', value) : value;
  }

  @Builder
  metric(label: ResourceStr, value: string) {
    Column({ space: 4 }) {
      Text(label)
        .fontColor('#7A7A76')
        .fontSize(12.5 * this.uiScale)
        .maxLines(1)
      Text(value)
        .fontColor('#0F0F0F')
        .fontWeight(500)
        .fontSize(14 * this.uiScale)
        .maxLines(2)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
    }.alignItems(HorizontalAlign.Start).layoutWeight(1)
  }

  build() {
    Row({ space: 10 }) {
      Column({ space: 10 }) {
        if (this.headingText()) {
          Text(this.headingText())
            .fontColor('#7A7A76')
            .fontSize(13 * this.uiScale)
            .maxLines(2)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .width('100%')
        }

        if (this.usage && this.usage.limits.length > 0) {
          Column({ space: 8 }) {
            ForEach(this.usage.limits, (line: UsageLine) => {
              Row({ space: 8 }) {
                Text(usageLabel(line.label))
                  .fontColor('#6E6E6A')
                  .fontSize(13.5 * this.uiScale)
                  .layoutWeight(1)
                  .maxLines(1)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
                Text(this.quotaValue(line))
                  .fontColor('#0F0F0F')
                  .fontWeight(500)
                  .fontSize(13.5 * this.uiScale)
                  .maxLines(1)
              }.width('100%')
            }, (line: UsageLine) => line.label + ':' + line.value)
          }.width('100%')
        }

        Divider().strokeWidth(0.5).color('#EAEAE4')

        Row({ space: 12 }) {
          this.metric($r('app.string.session_cost'), this.costValue())
          this.metric($r('app.string.session_context'), this.contextValue())
        }.width('100%')
      }.layoutWeight(1).alignItems(HorizontalAlign.Start)

      SymbolGlyph($r('sys.symbol.chevron_right'))
        .fontSize(14)
        .fontColor(['#9A9A94'])
    }
    .id('task-usage')
    .width('100%')
    .alignItems(VerticalAlign.Center)
    .padding({ left: 16, right: 14, top: 14, bottom: 14 })
    .borderRadius(16)
    .backgroundColor('#FFFFFC')
    .border({ width: 0.5, color: '#E6E6DF' })
    .onClick(this.onOpen)
  }
}
