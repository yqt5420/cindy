import { GroupTopicSummary, Workspace } from '../services/workspace';
import { PillAction } from './Controls';

@Component
export struct GroupTopicsSheet {
  @StorageProp('uiTypeScale') private uiScale: number = 1;
  workspace?: Workspace;
  @Prop older: boolean = false;
  onSelect: (id: string) => void = () => {};
  onClose: () => void = () => {};

  @State private filter: string = 'all';
  @State private query: string = '';
  @State private topics: GroupTopicSummary[] = [];
  @State private loading: boolean = false;
  @State private error: string = '';

  aboutToAppear(): void {
    this.refreshTopics();
    if (this.topics.some((t: GroupTopicSummary) => !!t.mine)) {
      this.filter = 'mine';
    }
  }

  private refreshTopics(): void {
    if (!this.workspace) return;
    this.topics = this.workspace.roomTopics();
  }

  private async loadOlder(): Promise<void> {
    if (!this.workspace || this.loading) return;
    this.loading = true;
    this.error = '';
    try {
      await this.workspace.cloudHistory(true);
      this.refreshTopics();
    } catch (e) {
      this.error = (e as Error).message || '';
    } finally {
      this.loading = false;
    }
  }

  private filtered(): GroupTopicSummary[] {
    const base = this.filter === 'mine'
      ? this.topics.filter((t: GroupTopicSummary) => !!t.mine)
      : this.topics;
    const needle = this.query.trim().toLocaleLowerCase();
    if (!needle) return base;
    return base.filter((t: GroupTopicSummary) =>
      (t.title || '').toLocaleLowerCase().includes(needle) ||
      (t.author || '').toLocaleLowerCase().includes(needle));
  }

  build() {
    Column({ space: 10 }) {
      Row() {
        Text($r('app.string.group_topics'))
          .fontSize(18 * this.uiScale)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.ink'))
          .layoutWeight(1)
        Button({ type: ButtonType.Circle }) {
          SymbolGlyph($r('sys.symbol.xmark')).fontSize(16).fontColor([$r('app.color.muted')])
        }
          .id('group-topics-close')
          .width(36).height(36).backgroundColor($r('app.color.chip'))
          .onClick(() => this.onClose())
      }.width('100%').padding({ left: 16, right: 16, top: 8 }).alignItems(VerticalAlign.Center)

      Row({ space: 4 }) {
        Button({ type: ButtonType.Capsule }) {
          Text($r('app.string.group_gs_topics_mine'))
            .fontSize(14 * this.uiScale)
            .fontWeight(this.filter === 'mine' ? FontWeight.Medium : FontWeight.Regular)
            .fontColor(this.filter === 'mine' ? $r('app.color.ink') : $r('app.color.muted'))
        }
          .id('group-topics-filter-mine')
          .layoutWeight(1).height(34)
          .backgroundColor(this.filter === 'mine' ? $r('app.color.panel') : Color.Transparent)
          .onClick(() => { this.filter = 'mine'; })
        Button({ type: ButtonType.Capsule }) {
          Text($r('app.string.group_gs_topics_all'))
            .fontSize(14 * this.uiScale)
            .fontWeight(this.filter === 'all' ? FontWeight.Medium : FontWeight.Regular)
            .fontColor(this.filter === 'all' ? $r('app.color.ink') : $r('app.color.muted'))
        }
          .id('group-topics-filter-all')
          .layoutWeight(1).height(34)
          .backgroundColor(this.filter === 'all' ? $r('app.color.panel') : Color.Transparent)
          .onClick(() => { this.filter = 'all'; })
      }
        .padding(3)
        .backgroundColor($r('app.color.chip'))
        .borderRadius(18)
        .margin({ left: 16, right: 16 })

      Search({ value: this.query, placeholder: $r('app.string.group_gs_topics_search') })
        .id('group-topics-search')
        .height(40)
        .textFont({ size: 15 * this.uiScale })
        .placeholderFont({ size: 15 * this.uiScale })
        .cancelButton({ style: CancelButtonStyle.INPUT })
        .margin({ left: 16, right: 16 })
        .onChange((v: string) => { this.query = v; })

      if (this.error) {
        Text(this.error).fontSize(13 * this.uiScale).fontColor($r('app.color.danger')).padding({ left: 16, right: 16 }).width('100%')
      }

      if (!this.filtered().length) {
        Column({ space: 12 }) {
          Text(this.filter === 'mine' ? $r('app.string.group_gs_topics_empty_mine') : $r('app.string.group_gs_topics_empty'))
            .fontSize(14.5 * this.uiScale)
            .fontColor($r('app.color.muted'))
          if (this.filter === 'mine' && this.topics.length > 0) {
            PillAction({ label: $r('app.string.group_gs_topics_all'), onTap: () => { this.filter = 'all'; } })
          }
          if (this.older) {
            PillAction({ label: $r('app.string.older'), available: !this.loading, onTap: () => { this.loadOlder(); } })
          }
        }.width('100%').padding(28).alignItems(HorizontalAlign.Center)
      } else {
        List({ space: 8 }) {
          ForEach(this.filtered(), (item: GroupTopicSummary) => {
            ListItem() {
              Button({ type: ButtonType.Normal }) {
                Column({ space: 5 }) {
                  Row({ space: 8 }) {
                    Text(item.title)
                      .fontSize(15 * this.uiScale)
                      .fontWeight((item.unread || 0) > 0 ? FontWeight.Medium : FontWeight.Regular)
                      .fontColor($r('app.color.ink'))
                      .maxLines(2)
                      .textOverflow({ overflow: TextOverflow.Ellipsis })
                      .layoutWeight(1)
                    if (item.locked) {
                      Text($r('app.string.group_topic_locked'))
                        .fontSize(11.5 * this.uiScale)
                        .fontWeight(FontWeight.Medium)
                        .fontColor($r('app.color.muted'))
                        .padding({ left: 6, right: 6, top: 2, bottom: 2 })
                        .backgroundColor($r('app.color.chip'))
                        .borderRadius(6)
                    }
                    if (item.running) {
                      Text($r('app.string.group_topic_running'))
                        .fontSize(11.5 * this.uiScale)
                        .fontWeight(FontWeight.Medium)
                        .fontColor($r('app.color.running'))
                        .padding({ left: 6, right: 6, top: 2, bottom: 2 })
                        .backgroundColor($r('app.color.chip'))
                        .borderRadius(6)
                    }
                    if ((item.unread || 0) > 0) {
                      Text($r('app.string.group_gs_topics_new_replies', item.unread || 0))
                        .fontSize(12 * this.uiScale)
                        .fontWeight(FontWeight.Medium)
                        .fontColor($r('app.color.action'))
                    }
                  }.width('100%')
                  if (item.latestReply) {
                    Text((item.latestReplyAuthor ? item.latestReplyAuthor + ': ' : '') + item.latestReply)
                      .fontSize(13 * this.uiScale)
                      .fontColor($r('app.color.muted'))
                      .maxLines(1)
                      .textOverflow({ overflow: TextOverflow.Ellipsis })
                      .width('100%')
                  }
                  Row({ space: 8 }) {
                    if (item.author) {
                      Text(item.author).fontSize(12.5 * this.uiScale).fontColor($r('app.color.muted')).maxLines(1)
                    }
                    Text(item.count > 0 ? $r('app.string.room_replies', item.count) : $r('app.string.group_topic_no_replies'))
                      .fontSize(12.5 * this.uiScale)
                      .fontColor($r('app.color.muted'))
                    if (item.mentioned) {
                      Text('@')
                        .fontSize(11.5 * this.uiScale)
                        .fontWeight(FontWeight.Medium)
                        .fontColor($r('app.color.action'))
                        .padding({ left: 5, right: 5, top: 1, bottom: 1 })
                        .backgroundColor($r('app.color.chip'))
                        .borderRadius(6)
                    }
                  }.width('100%').alignItems(VerticalAlign.Center)
                }.width('100%').padding(12).alignItems(HorizontalAlign.Start)
              }
                .id('group-topic-row-' + item.id)
                .width('100%')
                .backgroundColor($r('app.color.panel'))
                .borderRadius(12)
                .borderWidth(0.5)
                .borderColor($r('app.color.line'))
                .onClick(() => this.onSelect(item.id))
            }
          }, (item: GroupTopicSummary) => item.id + ':' + item.count + ':' + (item.unread || 0) + ':' + (item.locked ? 1 : 0) + ':' + (item.running ? 1 : 0) + ':' + (item.latestReply || ''))
          if (this.older) {
            ListItem() {
              Row() {
                PillAction({ label: $r('app.string.older'), available: !this.loading, onTap: () => { this.loadOlder(); } })
              }.width('100%').justifyContent(FlexAlign.Center).padding(10)
            }
          }
        }
          .layoutWeight(1)
          .width('100%')
          .padding({ left: 16, right: 16, bottom: 16 })
          .edgeEffect(EdgeEffect.Spring)
      }
    }
      .width('100%')
      .height('100%')
      .backgroundColor($r('app.color.canvas'))
  }
}
