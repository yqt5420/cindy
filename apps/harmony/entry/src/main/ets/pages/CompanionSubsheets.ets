import { ChoiceRow, IconAction, OptionRow, PillAction } from './Controls';
import { CompanionAvatar } from './CompanionAvatar';
import {
  CompanionChannelConnection,
  CompanionChannelLane,
  CompanionCloudHomeTarget,
  CompanionDelegationArtifact,
  CompanionFieldOption,
  CompanionFormField,
  CompanionImportEntry,
  CompanionImportPreview,
  CompanionImportReceipt,
  CompanionImportSource,
  CompanionListEntry,
  CompanionMemoryDetail,
  CompanionMemoryGroup,
  CompanionPanelAction,
  CompanionProfilePanel,
  CompanionProfileSnapshot,
  VoiceCallOverrideInput,
  VoiceCallSelectionInput,
  VoiceCallSettingsSnapshot,
  VoiceModelItem,
  VoiceOptionItem,
} from '../services/companionDetails';
import { CallTurn, Companion, CreationHost, Row as OptionItem, Workspace } from '../services/workspace';

@Component
export struct CompanionProfileSheet {
  @StorageProp('uiTypeScale') private uiScale: number = 1;
  workspace?: Workspace;
  @Prop buddy: Companion = { key: '', host: '', id: '', title: '', avatar: '' };
  @Prop hostName: string = '';
  @Prop isCloud: boolean = false;
  @Prop online: boolean = true;
  @Prop sessionId: string = '';
  @Prop showReplyTargets: boolean = false;
  @Prop initialPage: string = 'home';
  onOpenVoiceSettings: () => void = () => {};
  onOpenSearch: () => void = () => {};
  onOpenTask: (hostId: string, taskId: string) => void = () => {};
  onDeleted: () => void = () => {};
  onMoved: () => void = () => {};

  @State private page: string = 'home';
  @State private loading: boolean = true;
  @State private busy: boolean = false;
  @State private profile?: CompanionProfileSnapshot = undefined;
  @State private failure: string = '';
  @State private receipt: string = '';
  @State private editorResourceId: string = '';
  @State private editorSnapshot?: CompanionProfileSnapshot = undefined;
  @State private editorLoading: boolean = false;
  @State private editorReturnPage: string = 'home';
  @State private memoryQuery: string = '';
  @State private memoryGroups: CompanionMemoryGroup[] = [];
  @State private memoryEnabled: boolean = true;
  @State private memoryLoading: boolean = false;
  @State private memoryDetail?: CompanionMemoryDetail = undefined;
  @State private editingMemory: boolean = false;
  @State private draftMemTitle: string = '';
  @State private draftMemBody: string = '';
  @State private activePanel?: CompanionProfilePanel = undefined;
  @State private activeResourceId: string = '';
  @State private activeRevision: string = '';
  @State private textValues: Record<string, string> = {};
  @State private boolValues: Record<string, boolean> = {};
  @State private confirmPanel?: CompanionProfilePanel = undefined;
  @State private confirmResourceId: string = '';
  @State private confirmRevision: string = '';
  @State private channelsLoading: boolean = false;
  @State private channelsUnsupported: boolean = false;
  @State private channelConnections: CompanionChannelConnection[] = [];
  @State private expandedChannelId: string = '';
  @State private channelLanesLoading: boolean = false;
  @State private channelLanes: CompanionChannelLane[] = [];
  @State private artifactsLoading: boolean = false;
  @State private delegationArtifacts: CompanionDelegationArtifact[] = [];
  @State private homeTargets: CompanionCloudHomeTarget[] = [];
  @State private homeTargetsStatus: string = 'loading';
  @State private homeMovingTarget: string = '';

  aboutToAppear(): void {
    if (this.initialPage && this.initialPage !== 'home') {
      this.page = this.initialPage;
      if (this.initialPage === 'home-switch') {
        this.loadHomeTargets();
      }
    }
    this.loadProfile();
  }

  private companionName(): string {
    return this.profile?.title || this.buddy.title || this.buddy.id;
  }

  private resolvedSessionId(): string {
    return this.sessionId || this.profile?.conversationSessionId || this.buddy.sessionId || '';
  }

  private isCloudCompanion(): boolean {
    return this.isCloud || this.buddy.homed === true || this.buddy.isCloud === true;
  }

  private panelById(id: string): CompanionProfilePanel | undefined {
    return this.profile?.panels.find((p: CompanionProfilePanel) => p.id === id);
  }

  private dynamicHostEntries(): CompanionListEntry[] {
    if (!this.profile) return [];
    const orderedIds: string[] = ['automations', 'projects', 'followUp'];
    const result: CompanionListEntry[] = [];
    for (const id of orderedIds) {
      const panel = this.profile.panels.find((p: CompanionProfilePanel) => p.id === id);
      if (panel?.entries?.length) {
        for (const entry of panel.entries) result.push(entry);
      }
    }
    return result;
  }

  private managementPanels(): CompanionProfilePanel[] {
    if (!this.profile) return [];
    return this.profile.panels.filter(
      (p: CompanionProfilePanel) => ['restart', 'resume', 'delete'].includes(p.id) && !!p.action,
    );
  }

  private async loadProfile(): Promise<void> {
    if (!this.workspace || !this.buddy.host || !this.buddy.id || !this.online) {
      this.loading = false;
      return;
    }
    this.loading = true;
    this.failure = '';
    try {
      this.profile = await this.workspace.companionDetails.profile(this.buddy.host, this.buddy.id);
      this.memoryEnabled = this.profile.memoryEnabled;
    } catch (e) {
      this.failure = (e as Error).message || '';
    } finally {
      this.loading = false;
    }
  }

  private seedFormValues(panel: CompanionProfilePanel): void {
    const nextText: Record<string, string> = {};
    const nextBool: Record<string, boolean> = {};
    if (panel.action) {
      for (const f of panel.action.fields) {
        if (f.kind === 'toggle') nextBool[f.id] = f.checked;
        else nextText[f.id] = f.value;
      }
    }
    this.textValues = nextText;
    this.boolValues = nextBool;
  }

  private openRootPanelPage(pageId: string): void {
    this.failure = '';
    this.receipt = '';
    this.confirmPanel = undefined;
    const panel = this.panelById(pageId);
    this.activePanel = panel;
    this.activeResourceId = this.buddy.id;
    this.activeRevision = this.profile?.revision || '';
    if (panel) this.seedFormValues(panel);
    this.page = pageId;
  }

  private async openEditor(resourceId: string, returnPage: string): Promise<void> {
    if (!this.workspace || !this.buddy.host || !resourceId || this.busy) return;
    this.editorReturnPage = returnPage;
    this.editorResourceId = resourceId;
    this.editorSnapshot = undefined;
    this.activePanel = undefined;
    this.confirmPanel = undefined;
    this.failure = '';
    this.receipt = '';
    this.editorLoading = true;
    this.page = 'editor';
    try {
      const snap = await this.workspace.companionDetails.loadEditor(this.buddy.host, resourceId);
      this.editorSnapshot = snap;
      const editable = snap.panels.filter((p: CompanionProfilePanel) => !!p.action && p.id !== 'remove');
      if (editable.length === 1 && snap.panels.length <= 2) {
        this.activePanel = editable[0];
        this.activeResourceId = snap.botId || resourceId;
        this.activeRevision = snap.revision || '';
        this.seedFormValues(editable[0]);
      }
    } catch (e) {
      this.failure = (e as Error).message || '';
    } finally {
      this.editorLoading = false;
    }
  }

  private openEditorForm(panel: CompanionProfilePanel): void {
    if (!this.editorSnapshot) return;
    this.activePanel = panel;
    this.activeResourceId = this.editorSnapshot.botId || this.editorResourceId;
    this.activeRevision = this.editorSnapshot.revision || '';
    this.seedFormValues(panel);
    this.failure = '';
    this.receipt = '';
  }

  private requestConfirmation(panel: CompanionProfilePanel, resourceId: string, revision: string): void {
    this.confirmPanel = panel;
    this.confirmResourceId = resourceId;
    this.confirmRevision = revision;
    this.textValues = {};
    this.boolValues = {};
    this.failure = '';
    this.receipt = '';
  }

  private async submitAction(
    panel: CompanionProfilePanel,
    resourceId: string,
    revision: string,
    confirmed: boolean,
  ): Promise<void> {
    if (!this.workspace || !panel.action || this.busy || !this.online) return;
    const act: CompanionPanelAction = panel.action;
    if (act.confirmation && !confirmed) {
      this.requestConfirmation(panel, resourceId, revision);
      return;
    }
    this.busy = true;
    this.failure = '';
    this.receipt = '';
    try {
      const payload: Record<string, string | boolean> = {};
      for (const f of act.fields) {
        if (f.kind === 'toggle') payload[f.id] = !!this.boolValues[f.id];
        else payload[f.id] = this.textValues[f.id] || '';
      }
      const res = await this.workspace.companionDetails.runProfileAction(
        this.buddy.host,
        resourceId,
        act.id,
        payload,
        revision,
        panel.id,
      );
      this.confirmPanel = undefined;
      if (res.deleted) {
        this.onDeleted();
        return;
      }
      if (res.message) this.receipt = res.message;
      if (this.page === 'editor' && this.editorSnapshot) {
        let nextId = this.editorResourceId;
        if (panel.id === 'remove' || nextId.endsWith('/skills/new')) {
          const slash = nextId.lastIndexOf('/');
          if (slash > 0) nextId = nextId.slice(0, slash);
        }
        await this.openEditor(nextId, this.editorReturnPage);
        this.loadProfile();
      } else {
        await this.loadProfile();
        const updated = this.panelById(this.page);
        if (updated) {
          this.activePanel = updated;
          this.activeRevision = this.profile?.revision || '';
          this.seedFormValues(updated);
        }
      }
    } catch (e) {
      this.failure = (e as Error).message || '';
      this.confirmPanel = undefined;
    } finally {
      this.busy = false;
    }
  }

  private async openMemoriesList(): Promise<void> {
    if (!this.workspace || !this.buddy.host) return;
    this.page = 'memory-entries';
    this.memoryDetail = undefined;
    this.editingMemory = false;
    await this.loadMemories();
  }

  private async loadMemories(): Promise<void> {
    if (!this.workspace || !this.buddy.host) return;
    this.memoryLoading = true;
    this.failure = '';
    try {
      const res = await this.workspace.companionDetails.memoryList(
        this.buddy.host,
        this.profile?.memoryListId || '',
        this.memoryQuery,
      );
      this.memoryGroups = res.groups;
      this.memoryEnabled = res.memoryEnabled;
    } catch (e) {
      this.failure = (e as Error).message || '';
    } finally {
      this.memoryLoading = false;
    }
  }

  private async openMemoryEntry(entry: CompanionListEntry): Promise<void> {
    if (!this.workspace || !this.buddy.host) return;
    if (!entry.resourceId) {
      this.memoryDetail = {
        resourceId: '',
        revision: '',
        title: entry.title,
        body: entry.subtitle,
        subtitle: '',
        timestamp: entry.timestamp,
        editActionId: '',
        deleteActionId: '',
        deleteLabel: '',
        deleteConfirmTitle: '',
        deleteConfirmBody: '',
        deleteConfirmLabel: '',
      };
      this.page = 'memory-detail';
      this.editingMemory = false;
      return;
    }
    this.busy = true;
    this.failure = '';
    try {
      this.memoryDetail = await this.workspace.companionDetails.memoryDetail(this.buddy.host, entry.resourceId);
      this.draftMemTitle = this.memoryDetail.title;
      this.draftMemBody = this.memoryDetail.body;
      this.editingMemory = false;
      this.page = 'memory-detail';
    } catch (e) {
      this.failure = (e as Error).message || '';
    } finally {
      this.busy = false;
    }
  }

  private async saveMemoryEdit(): Promise<void> {
    if (!this.workspace || !this.memoryDetail || !this.memoryDetail.editActionId || this.busy) return;
    this.busy = true;
    this.failure = '';
    try {
      const payload: Record<string, string | boolean> = {};
      payload['title'] = this.draftMemTitle.trim();
      payload['body'] = this.draftMemBody.trim();
      await this.workspace.companionDetails.runProfileAction(
        this.buddy.host,
        this.memoryDetail.resourceId,
        this.memoryDetail.editActionId,
        payload,
        this.memoryDetail.revision,
      );
      this.editingMemory = false;
      this.memoryDetail = await this.workspace.companionDetails.memoryDetail(this.buddy.host, this.memoryDetail.resourceId);
    } catch (e) {
      this.failure = (e as Error).message || '';
    } finally {
      this.busy = false;
    }
  }

  private confirmDeleteMemory(): void {
    if (!this.memoryDetail || !this.memoryDetail.deleteActionId || this.busy) return;
    const detail = this.memoryDetail;
    this.getUIContext().showAlertDialog({
      title: detail.deleteConfirmTitle || detail.deleteLabel || $r('app.string.companion_memory_delete'),
      message: detail.deleteConfirmBody || detail.title,
      primaryButton: { value: $r('app.string.cancel'), action: () => {} },
      secondaryButton: {
        value: detail.deleteConfirmLabel || detail.deleteLabel || $r('app.string.companion_memory_delete'),
        fontColor: $r('app.color.danger'),
        action: () => { this.deleteMemoryEntry(); },
      },
    });
  }

  private async deleteMemoryEntry(): Promise<void> {
    if (!this.workspace || !this.memoryDetail || !this.memoryDetail.deleteActionId || this.busy) return;
    this.busy = true;
    this.failure = '';
    try {
      await this.workspace.companionDetails.runProfileAction(
        this.buddy.host,
        this.memoryDetail.resourceId,
        this.memoryDetail.deleteActionId,
        {},
        this.memoryDetail.revision,
      );
      this.memoryDetail = undefined;
      this.page = 'memory-entries';
      await this.loadMemories();
    } catch (e) {
      this.failure = (e as Error).message || '';
    } finally {
      this.busy = false;
    }
  }

  private async openChannelsPage(): Promise<void> {
    this.page = 'channels';
    this.expandedChannelId = '';
    this.channelLanes = [];
    this.failure = '';
    this.channelsUnsupported = false;
    if (!this.workspace || !this.online || !this.buddy.host || !this.buddy.id) return;
    this.channelsLoading = true;
    try {
      const res = await this.workspace.companionDetails.channelConnections(this.buddy.host, this.buddy.id);
      this.channelsUnsupported = res.unsupported;
      this.channelConnections = res.connections;
    } catch (e) {
      this.failure = (e as Error).message || '';
    } finally {
      this.channelsLoading = false;
    }
  }

  private async toggleChannel(conn: CompanionChannelConnection): Promise<void> {
    if (!this.workspace || !this.online) return;
    if (this.expandedChannelId === conn.id) {
      this.expandedChannelId = '';
      this.channelLanes = [];
      return;
    }
    this.expandedChannelId = conn.id;
    this.channelLanesLoading = true;
    this.channelLanes = [];
    this.failure = '';
    try {
      this.channelLanes = await this.workspace.companionDetails.channelLanes(this.buddy.host, this.buddy.id, conn.id);
    } catch (e) {
      this.failure = (e as Error).message || '';
    } finally {
      this.channelLanesLoading = false;
    }
  }

  private channelLabel(conn: CompanionChannelConnection): string {
    const raw = conn.service === 'lark' ? '飞书 / Lark' : conn.channel === 'feishu' ? '飞书' : conn.channel === 'telegram' ? 'Telegram' : conn.channel === 'wecom' ? '企业微信' : conn.channel;
    return conn.username ? `${raw} · ${conn.username}` : raw;
  }

  private async openArtifactsPage(): Promise<void> {
    this.page = 'artifacts';
    this.failure = '';
    this.delegationArtifacts = [];
    const sid = this.resolvedSessionId();
    if (!this.workspace || !this.online || !this.buddy.host || !this.buddy.id || !sid) return;
    this.artifactsLoading = true;
    try {
      const res = await this.workspace.companionDetails.delegationArtifacts(this.buddy.host, this.buddy.id, sid);
      this.delegationArtifacts = res.artifacts;
    } catch (e) {
      this.failure = (e as Error).message || '';
    } finally {
      this.artifactsLoading = false;
    }
  }

  private async openHomeSwitch(): Promise<void> {
    this.page = 'home-switch';
    await this.loadHomeTargets();
  }

  private async loadHomeTargets(): Promise<void> {
    if (!this.workspace) return;
    this.homeTargetsStatus = 'loading';
    this.homeTargets = [];
    this.failure = '';
    try {
      if (this.online && this.buddy.host) {
        const res = await this.workspace.companionDetails.cloudHomeTargets(this.buddy.host);
        if (res.status === 'ready') {
          this.homeTargets = res.targets;
          this.homeTargetsStatus = res.targets.length > 0 ? 'ready' : 'empty';
          return;
        }
        if (res.status === 'outdated') {
          this.homeTargetsStatus = 'outdated';
          return;
        }
      }
      // Fallback for cloud-offline room or hosts without online hand-over caps.
      const rows: OptionItem[] = await this.workspace.roomTargets();
      this.homeTargets = rows.map((r: OptionItem): CompanionCloudHomeTarget => ({ id: r.id, title: r.title, outdated: false }));
      this.homeTargetsStatus = this.homeTargets.length > 0 ? 'ready' : 'empty';
    } catch (e) {
      this.failure = (e as Error).message || '';
      this.homeTargetsStatus = 'empty';
    }
  }

  private async performHomeSwitch(target: CompanionCloudHomeTarget, whenBusy?: string): Promise<void> {
    if (!this.workspace || this.busy) return;
    this.busy = true;
    this.homeMovingTarget = target.title;
    this.failure = '';
    try {
      if (this.online && this.buddy.host && !this.buddy.actor) {
        const res = await this.workspace.companionDetails.cloudHomeHandOver(
          this.buddy.host,
          this.buddy.id,
          target.id,
          whenBusy,
        );
        if (res.ok) {
          this.homeMovingTarget = '';
          this.onMoved();
          return;
        }
        if (res.code === 'BUSY' && !whenBusy) {
          this.homeMovingTarget = '';
          this.busy = false;
          this.getUIContext().showAlertDialog({
            title: `${this.companionName()} 正在回复中`,
            message: `可以等这一轮结束后再迁移到「${target.title}」，或先停止再迁移。`,
            primaryButton: { value: '等本轮结束', action: () => { this.performHomeSwitch(target, 'wait'); } },
            secondaryButton: { value: '停止并迁移', fontColor: '#D13438', action: () => { this.performHomeSwitch(target, 'stop'); } },
          });
          return;
        }
        this.failure = res.code === 'HOME_CONFLICT' ? '伙伴的主力电脑已变更，请刷新后重试' : `迁移失败（${res.code}）`;
      } else {
        await this.workspace.moveRoom(target.id, false);
        this.onMoved();
      }
    } catch (e) {
      this.failure = (e as Error).message || '';
    } finally {
      this.homeMovingTarget = '';
      this.busy = false;
    }
  }

  private navigateBack(): void {
    this.failure = '';
    if (this.confirmPanel) {
      this.confirmPanel = undefined;
      return;
    }
    if (this.page === 'memory-detail') {
      this.editingMemory = false;
      this.page = 'memory-entries';
      return;
    }
    if (this.page === 'memory-entries') {
      this.page = 'memory';
      return;
    }
    if (this.page === 'editor' && this.editorSnapshot) {
      const editable = this.editorSnapshot.panels.filter((p: CompanionProfilePanel) => !!p.action && p.id !== 'remove');
      if (this.activePanel && editable.length > 1) {
        this.activePanel = undefined;
        return;
      }
      const parts = this.editorResourceId.split('/');
      if (parts.length > 2) {
        this.openEditor(parts.slice(0, -1).join('/'), this.editorReturnPage);
        return;
      }
      this.page = this.editorReturnPage || 'home';
      return;
    }
    this.page = 'home';
  }

  private subpageTitle(): ResourceStr {
    if (this.confirmPanel?.action?.confirmation) return this.confirmPanel.action.confirmation.title;
    switch (this.page) {
      case 'profile': return $r('app.string.companion_settings_profile');
      case 'memory': return $r('app.string.companion_memory_title');
      case 'memory-entries': return $r('app.string.companion_settings_memory_entries');
      case 'memory-detail': return this.memoryDetail?.title || $r('app.string.companion_memory_title');
      case 'models': return $r('app.string.companion_settings_models');
      case 'skills': return $r('app.string.companion_settings_skills');
      case 'channels': return $r('app.string.companion_settings_channels');
      case 'artifacts': return $r('app.string.companion_artifacts_title');
      case 'permissions': return $r('app.string.companion_settings_permissions');
      case 'home-switch': return $r('app.string.companion_home_switch_title');
      case 'editor': return this.editorSnapshot?.title || this.activePanel?.title || '';
      default: return $r('app.string.companion_profile_title');
    }
  }

  @Builder
  private insetDivider(hasIcon: boolean) {
    Divider()
      .strokeWidth('1px')
      .color($r('app.color.line'))
      .margin({ left: hasIcon ? 52 : 16, right: 0 })
  }

  @Builder
  private settingsRow(
    label: ResourceStr,
    symbolIcon: Resource | undefined,
    imageIcon: Resource | undefined,
    controlId: string,
    onTap: () => void,
    destructive: boolean = false,
    showChevron: boolean = true,
  ) {
    Button({ type: ButtonType.Normal }) {
      Row({ space: 12 }) {
        if (symbolIcon) {
          SymbolGlyph(symbolIcon)
            .fontSize(20)
            .fontColor([$r('app.color.muted')])
            .width(24)
        } else if (imageIcon) {
          Image(imageIcon)
            .width(20)
            .height(20)
            .fillColor($r('app.color.muted'))
            .margin({ left: 2, right: 2 })
        }
        Text(label)
          .fontSize(15.5 * this.uiScale)
          .fontColor(destructive ? '#D13438' : $r('app.color.ink'))
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .layoutWeight(1)
        if (showChevron) {
          SymbolGlyph($r('sys.symbol.chevron_right'))
            .fontSize(14)
            .fontColor([$r('app.color.muted')])
        }
      }.width('100%').alignItems(VerticalAlign.Center)
    }
      .id(controlId)
      .width('100%')
      .constraintSize({ minHeight: 48 })
      .padding({ left: 16, right: 16 })
      .backgroundColor(Color.Transparent)
      .onClick(onTap)
  }

  @Builder
  private formFieldsView(panel: CompanionProfilePanel, resourceId: string, revision: string, showSubmit: boolean) {
    Column({ space: 10 }) {
      if (panel.text) {
        Text(panel.text)
          .fontSize(13.5 * this.uiScale)
          .lineHeight(20 * this.uiScale)
          .fontColor($r('app.color.muted'))
          .copyOption(CopyOptions.LocalDevice)
          .width('100%')
      }
      if (panel.action) {
        ForEach(panel.action.fields, (field: CompanionFormField) => {
          Column({ space: 6 }) {
            if (field.kind === 'toggle') {
              Row({ space: 12 }) {
                Text(field.label)
                  .fontSize(15.5 * this.uiScale)
                  .fontColor($r('app.color.ink'))
                  .layoutWeight(1)
                Toggle({ type: ToggleType.Switch, isOn: !!this.boolValues[field.id] })
                  .enabled(!this.busy && this.online)
                  .onChange((checked: boolean) => {
                    const next: Record<string, boolean> = {};
                    for (const k of Object.keys(this.boolValues)) next[k] = this.boolValues[k];
                    next[field.id] = checked;
                    this.boolValues = next;
                  })
              }
                .width('100%')
                .constraintSize({ minHeight: 48 })
                .padding({ left: 16, right: 16 })
                .backgroundColor($r('app.color.panel'))
                .borderRadius(16)
                .borderWidth(0.5)
                .borderColor($r('app.color.line'))
            } else if (field.kind === 'select') {
              Text(field.label).fontSize(13 * this.uiScale).fontColor($r('app.color.muted')).width('100%').padding({ left: 4 })
              Column() {
                ForEach(field.options, (opt: CompanionFieldOption, idx: number) => {
                  Column() {
                    if (idx > 0) this.insetDivider(false)
                    ChoiceRow({
                      label: opt.label,
                      selected: (this.textValues[field.id] || '') === opt.value,
                      available: !this.busy && this.online,
                      control: 'field-' + field.id + '-' + opt.value,
                      action: () => {
                        const next: Record<string, string> = {};
                        for (const k of Object.keys(this.textValues)) next[k] = this.textValues[k];
                        next[field.id] = opt.value;
                        this.textValues = next;
                      },
                    })
                  }.width('100%')
                }, (opt: CompanionFieldOption) => opt.value)
              }
                .width('100%')
                .backgroundColor($r('app.color.panel'))
                .borderRadius(16)
                .borderWidth(0.5)
                .borderColor($r('app.color.line'))
                .clip(true)
            } else if (field.kind === 'multiline') {
              Text(field.label).fontSize(13 * this.uiScale).fontColor($r('app.color.muted')).width('100%').padding({ left: 4 })
              TextArea({ text: this.textValues[field.id] || '' })
                .height(140)
                .backgroundColor($r('app.color.panel'))
                .borderRadius(14)
                .enabled(!this.busy && this.online)
                .onChange((v: string) => {
                  const next: Record<string, string> = {};
                  for (const k of Object.keys(this.textValues)) next[k] = this.textValues[k];
                  next[field.id] = v;
                  this.textValues = next;
                })
            } else {
              Text(field.label).fontSize(13 * this.uiScale).fontColor($r('app.color.muted')).width('100%').padding({ left: 4 })
              TextInput({ text: this.textValues[field.id] || '' })
                .backgroundColor($r('app.color.panel'))
                .borderRadius(14)
                .enabled(!this.busy && this.online)
                .onChange((v: string) => {
                  const next: Record<string, string> = {};
                  for (const k of Object.keys(this.textValues)) next[k] = this.textValues[k];
                  next[field.id] = v;
                  this.textValues = next;
                })
            }
          }.width('100%')
        }, (field: CompanionFormField) => field.id)
        if (showSubmit) {
          PillAction({
            label: panel.action.label || $r('app.string.save'),
            prominent: !panel.action.destructive,
            available: !this.busy && this.online && !panel.action.disabled,
            onTap: () => { this.submitAction(panel, resourceId, revision, false); },
          })
        }
      }
    }.width('100%')
  }

  build() {
    Column({ space: 8 }) {
      if (this.page !== 'home' || this.confirmPanel) {
        Row({ space: 8 }) {
          IconAction({
            icon: $r('sys.symbol.chevron_left'),
            label: $r('app.string.back'),
            controlId: 'companion-profile-back',
            onTap: () => this.navigateBack(),
          })
          Text(this.subpageTitle())
            .fontSize(17 * this.uiScale)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.ink'))
            .layoutWeight(1)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }.width('100%').padding({ left: 4, right: 12 })
      }

      if (this.failure) {
        Text(this.failure)
          .fontSize(13 * this.uiScale)
          .fontColor($r('app.color.danger'))
          .width('100%')
          .padding({ left: 16, right: 16 })
      }
      if (this.receipt) {
        Text(this.receipt)
          .fontSize(13 * this.uiScale)
          .fontColor($r('app.color.action'))
          .width('100%')
          .padding({ left: 16, right: 16 })
      }

      if (this.confirmPanel?.action?.confirmation) {
        Scroll() {
          Column({ space: 12 }) {
            if (this.confirmPanel.action.confirmation.body) {
              Text(this.confirmPanel.action.confirmation.body)
                .fontSize(14.5 * this.uiScale)
                .lineHeight(22 * this.uiScale)
                .fontColor($r('app.color.ink'))
                .copyOption(CopyOptions.LocalDevice)
                .width('100%')
            }
            if (this.confirmPanel.action.fields.length > 0) {
              this.formFieldsView(this.confirmPanel, this.confirmResourceId, this.confirmRevision, false)
            }
            PillAction({
              label: this.confirmPanel.action.confirmation.confirmLabel,
              prominent: !this.confirmPanel.action.destructive,
              available: !this.busy && this.online && (this.confirmPanel.id !== 'delete' || !this.confirmPanel.action.fields.some((f: CompanionFormField) => f.id === 'confirmName') || this.textValues['confirmName'] === this.companionName()),
              onTap: () => {
                if (this.confirmPanel) {
                  this.submitAction(this.confirmPanel, this.confirmResourceId, this.confirmRevision, true);
                }
              },
            })
            PillAction({
              label: $r('app.string.cancel'),
              available: !this.busy,
              onTap: () => { this.confirmPanel = undefined; },
            })
          }.width('100%').padding({ left: 16, right: 16, bottom: 20 })
        }.width('100%').layoutWeight(1).align(Alignment.Top)
      } else if (this.page === 'home') {
        Scroll() {
          Column({ space: 14 }) {
            // Identity block (48vp avatar + name directly on sheet surface, matching Screenshot 2)
            Row({ space: 14 }) {
              CompanionAvatar({
                row: this.buddy,
                portraitSize: 48,
                load: (row: Companion, visible: () => boolean) =>
                  this.workspace ? this.workspace.companionAvatar(row, visible) : Promise.resolve(''),
              })
              Text(this.companionName())
                .fontSize(19 * this.uiScale)
                .fontWeight(FontWeight.Medium)
                .fontColor($r('app.color.ink'))
                .maxLines(2)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
                .layoutWeight(1)
            }
              .width('100%')
              .padding({ left: 4, right: 4, top: 2, bottom: 2 })
              .alignItems(VerticalAlign.Center)

            // Card 1: 资料与性格 / 记忆 / 模型候选链 / 语音通话 / 技能与连接
            Column() {
              this.settingsRow($r('app.string.companion_settings_profile'), $r('sys.symbol.info_circle'), undefined, 'companion-settings-profile', () => this.openRootPanelPage('profile'))
              this.insetDivider(true)
              this.settingsRow($r('app.string.companion_memory_title'), undefined, $r('app.media.companion_brain'), 'companion-settings-memory', () => this.openRootPanelPage('memory'))
              this.insetDivider(true)
              this.settingsRow($r('app.string.companion_settings_models'), undefined, $r('app.media.task_prompt_sparkle'), 'companion-settings-models', () => this.openRootPanelPage('models'))
              this.insetDivider(true)
              this.settingsRow($r('app.string.companion_settings_voice'), undefined, $r('app.media.companion_voice_wave'), 'companion-settings-voice', () => this.onOpenVoiceSettings())
              this.insetDivider(true)
              this.settingsRow($r('app.string.companion_settings_skills'), undefined, $r('app.media.companion_sliders'), 'companion-settings-skills', () => this.openRootPanelPage('skills'))
            }
              .width('100%')
              .backgroundColor($r('app.color.panel'))
              .borderRadius(18)
              .borderWidth(0.5)
              .borderColor($r('app.color.line'))
              .clip(true)

            // Section: 对话 -> 显示回复对应的消息
            Column({ space: 6 }) {
              Text($r('app.string.companion_settings_chat_section'))
                .fontSize(12.5 * this.uiScale)
                .fontWeight(FontWeight.Medium)
                .fontColor($r('app.color.muted'))
                .width('100%')
                .padding({ left: 16, right: 16 })
              Row({ space: 12 }) {
                Text($r('app.string.companion_settings_show_reply_target'))
                  .fontSize(15.5 * this.uiScale)
                  .fontColor($r('app.color.ink'))
                  .layoutWeight(1)
                Toggle({ type: ToggleType.Switch, isOn: this.showReplyTargets })
                  .id('companion-settings-reply-target-toggle')
                  .onChange((checked: boolean) => {
                    this.workspace?.setShowReplyTargets(checked);
                  })
              }
                .width('100%')
                .constraintSize({ minHeight: 50 })
                .padding({ left: 16, right: 14 })
                .backgroundColor($r('app.color.panel'))
                .borderRadius(18)
                .borderWidth(0.5)
                .borderColor($r('app.color.line'))
              Text($r('app.string.companion_settings_show_reply_target_hint'))
                .fontSize(12.5 * this.uiScale)
                .lineHeight(18 * this.uiScale)
                .fontColor($r('app.color.muted'))
                .width('100%')
                .padding({ left: 16, right: 16 })
            }.width('100%')

            // Dynamic host cards: 自动化 / 关联项目 / 跟进 (each in its own grouped white card, matching Screenshot 2)
            ForEach(this.dynamicHostEntries(), (entry: CompanionListEntry) => {
              Column() {
                this.settingsRow(
                  entry.title,
                  undefined,
                  undefined,
                  'companion-entry-' + entry.id,
                  () => { this.openEditor(entry.resourceId, 'home'); },
                )
              }
                .width('100%')
                .backgroundColor($r('app.color.panel'))
                .borderRadius(18)
                .borderWidth(0.5)
                .borderColor($r('app.color.line'))
                .clip(true)
            }, (entry: CompanionListEntry) => entry.id + ':' + entry.resourceId)

            // Card 4: 消息平台 / 成果 / 搜索消息 / 操作权限
            Column() {
              this.settingsRow($r('app.string.companion_settings_channels'), $r('sys.symbol.message'), undefined, 'companion-settings-channels', () => { this.openChannelsPage(); })
              this.insetDivider(true)
              this.settingsRow($r('app.string.companion_artifacts_title'), $r('sys.symbol.doc_text'), undefined, 'companion-settings-artifacts', () => { this.openArtifactsPage(); })
              this.insetDivider(true)
              this.settingsRow($r('app.string.companion_settings_search'), $r('sys.symbol.clock'), undefined, 'companion-settings-search', () => this.onOpenSearch())
              this.insetDivider(true)
              this.settingsRow($r('app.string.companion_settings_permissions'), undefined, $r('app.media.companion_hand'), 'companion-settings-permissions', () => this.openRootPanelPage('permissions'))
            }
              .width('100%')
              .backgroundColor($r('app.color.panel'))
              .borderRadius(18)
              .borderWidth(0.5)
              .borderColor($r('app.color.line'))
              .clip(true)

            // Card 5: 主力电脑 (for cloud / homed companions)
            if (this.isCloudCompanion()) {
              Column() {
                this.settingsRow($r('app.string.companion_home_switch_title'), undefined, $r('app.media.task_monitor'), 'companion-profile-home-switch', () => { this.openHomeSwitch(); })
              }
                .width('100%')
                .backgroundColor($r('app.color.panel'))
                .borderRadius(18)
                .borderWidth(0.5)
                .borderColor($r('app.color.line'))
                .clip(true)
            }

            // Card 6: 重启伙伴 / 删除伙伴 (host order, matching Screenshot 2)
            if (this.loading) {
              LoadingProgress().width(24).height(24).margin({ top: 4 })
            } else if (this.managementPanels().length > 0) {
              Column() {
                ForEach(this.managementPanels(), (item: CompanionProfilePanel, idx: number) => {
                  Column() {
                    if (idx > 0) this.insetDivider(false)
                    this.settingsRow(
                      item.action?.label || item.title || item.id,
                      undefined,
                      undefined,
                      'companion-action-' + item.id,
                      () => {
                        this.submitAction(item, this.buddy.id, this.profile?.revision || '', false);
                      },
                      item.id === 'delete' || item.action?.destructive === true,
                      false,
                    )
                  }.width('100%')
                }, (item: CompanionProfilePanel) => item.id)
              }
                .width('100%')
                .backgroundColor($r('app.color.panel'))
                .borderRadius(18)
                .borderWidth(0.5)
                .borderColor($r('app.color.line'))
                .clip(true)
            }
          }.width('100%').padding({ left: 16, right: 16, bottom: 28 })
        }.width('100%').layoutWeight(1).align(Alignment.Top).scrollBar(BarState.Off)
      } else if (this.page === 'profile' || this.page === 'memory' || this.page === 'models' || this.page === 'permissions') {
        Scroll() {
          Column({ space: 12 }) {
            if (this.page === 'profile' && (this.panelById('avatar')?.entries?.length || 0) > 0) {
              Column() {
                this.settingsRow($r('app.string.companion_settings_avatar'), $r('sys.symbol.camera'), undefined, 'companion-settings-avatar', () => {
                  this.openEditor(`settings:${this.buddy.id}/avatar`, 'profile');
                })
              }
                .width('100%')
                .backgroundColor($r('app.color.panel'))
                .borderRadius(18)
                .borderWidth(0.5)
                .borderColor($r('app.color.line'))
                .clip(true)
            }
            if (this.activePanel?.action) {
              this.formFieldsView(this.activePanel, this.activeResourceId, this.activeRevision, true)
            } else if (this.activePanel?.text) {
              Text(this.activePanel.text)
                .fontSize(14 * this.uiScale)
                .lineHeight(22 * this.uiScale)
                .fontColor($r('app.color.ink'))
                .copyOption(CopyOptions.LocalDevice)
                .width('100%')
                .padding(14)
                .backgroundColor($r('app.color.panel'))
                .borderRadius(16)
            } else if (this.loading) {
              LoadingProgress().width(28).height(28).margin({ top: 12 })
            } else if (this.page !== 'memory') {
              Text($r('app.string.companion_settings_host_upgrade'))
                .fontSize(13.5 * this.uiScale)
                .fontColor($r('app.color.muted'))
                .width('100%')
            }
            if (this.page === 'memory') {
              Column() {
                this.settingsRow(
                  $r('app.string.companion_settings_memory_entries'),
                  undefined,
                  $r('app.media.companion_brain'),
                  'companion-profile-memory',
                  () => { this.openMemoriesList(); },
                )
              }
                .width('100%')
                .backgroundColor($r('app.color.panel'))
                .borderRadius(18)
                .borderWidth(0.5)
                .borderColor($r('app.color.line'))
                .clip(true)
            }
          }.width('100%').padding({ left: 16, right: 16, bottom: 24 })
        }.width('100%').layoutWeight(1).align(Alignment.Top)
      } else if (this.page === 'skills') {
        Scroll() {
          Column({ space: 12 }) {
            if ((this.panelById('skills')?.entries?.length || 0) > 0) {
              Column() {
                this.settingsRow($r('app.string.companion_settings_personal_skills'), undefined, $r('app.media.companion_sliders'), 'companion-personal-skills', () => {
                  this.openEditor(`settings:${this.buddy.id}/skills`, 'skills');
                })
              }
                .width('100%')
                .backgroundColor($r('app.color.panel'))
                .borderRadius(18)
                .borderWidth(0.5)
                .borderColor($r('app.color.line'))
                .clip(true)
            } else {
              Text(this.panelById('skills')?.text || $r('app.string.companion_settings_skills_empty'))
                .fontSize(13.5 * this.uiScale)
                .fontColor($r('app.color.muted'))
                .width('100%')
            }
            if (this.panelById('connections')) {
              if ((this.panelById('connections')?.entries?.length || 0) > 0) {
                Column() {
                  this.settingsRow($r('app.string.companion_settings_connections'), $r('sys.symbol.link'), undefined, 'companion-connections', () => {
                    this.openEditor(`settings:${this.buddy.id}/connections`, 'skills');
                  })
                }
                  .width('100%')
                  .backgroundColor($r('app.color.panel'))
                  .borderRadius(18)
                  .borderWidth(0.5)
                  .borderColor($r('app.color.line'))
                  .clip(true)
              } else if (this.panelById('connections')?.text) {
                Text(this.panelById('connections')!.text)
                  .fontSize(13.5 * this.uiScale)
                  .fontColor($r('app.color.muted'))
                  .width('100%')
              }
            }
          }.width('100%').padding({ left: 16, right: 16, bottom: 24 })
        }.width('100%').layoutWeight(1).align(Alignment.Top)
      } else if (this.page === 'editor') {
        Scroll() {
          Column({ space: 12 }) {
            if (this.editorLoading) {
              LoadingProgress().width(28).height(28).margin({ top: 16 })
            } else if (this.activePanel?.action) {
              this.formFieldsView(this.activePanel, this.activeResourceId, this.activeRevision, true)
              ForEach(
                (this.editorSnapshot?.panels || []).filter((p: CompanionProfilePanel) => p.id === 'remove' && !!p.action),
                (rem: CompanionProfilePanel) => {
                  Column() {
                    this.settingsRow(
                      rem.action?.label || rem.title || '移除',
                      undefined,
                      undefined,
                      'companion-editor-remove-' + rem.id,
                      () => { this.submitAction(rem, this.activeResourceId, this.activeRevision, false); },
                      true,
                      false,
                    )
                  }
                    .width('100%')
                    .backgroundColor($r('app.color.panel'))
                    .borderRadius(18)
                    .borderWidth(0.5)
                    .borderColor($r('app.color.line'))
                    .clip(true)
                },
                (rem: CompanionProfilePanel) => rem.id,
              )
            } else if (this.editorSnapshot) {
              ForEach(this.editorSnapshot.panels, (panel: CompanionProfilePanel) => {
                Column({ space: 6 }) {
                  if (panel.title && !panel.action) {
                    Text(panel.title)
                      .fontSize(12.5 * this.uiScale)
                      .fontWeight(FontWeight.Medium)
                      .fontColor($r('app.color.muted'))
                      .width('100%')
                      .padding({ left: 12 })
                  }
                  if (panel.entries.length > 0) {
                    Column() {
                      ForEach(panel.entries, (entry: CompanionListEntry, idx: number) => {
                        Column() {
                          if (idx > 0) this.insetDivider(false)
                          Button({ type: ButtonType.Normal }) {
                            Row({ space: 8 }) {
                              Column({ space: 2 }) {
                                Text(entry.title).fontSize(15.5 * this.uiScale).fontColor($r('app.color.ink')).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
                                if (entry.subtitle) {
                                  Text(entry.subtitle).fontSize(12.5 * this.uiScale).fontColor($r('app.color.muted')).maxLines(2).textOverflow({ overflow: TextOverflow.Ellipsis })
                                }
                              }.layoutWeight(1).alignItems(HorizontalAlign.Start)
                              SymbolGlyph($r('sys.symbol.chevron_right')).fontSize(14).fontColor([$r('app.color.muted')])
                            }.width('100%').alignItems(VerticalAlign.Center)
                          }
                            .width('100%')
                            .constraintSize({ minHeight: 48 })
                            .padding({ left: 16, right: 16, top: 8, bottom: 8 })
                            .backgroundColor(Color.Transparent)
                            .onClick(() => { this.openEditor(entry.resourceId, this.editorReturnPage); })
                        }.width('100%')
                      }, (entry: CompanionListEntry) => entry.id + ':' + entry.resourceId)
                    }
                      .width('100%')
                      .backgroundColor($r('app.color.panel'))
                      .borderRadius(18)
                      .borderWidth(0.5)
                      .borderColor($r('app.color.line'))
                      .clip(true)
                  } else if (panel.action) {
                    Column() {
                      this.settingsRow(
                        panel.title || panel.action.label,
                        undefined,
                        undefined,
                        'companion-editor-panel-' + panel.id,
                        () => this.openEditorForm(panel),
                        panel.id === 'remove' || panel.action.destructive,
                        panel.id !== 'remove',
                      )
                    }
                      .width('100%')
                      .backgroundColor($r('app.color.panel'))
                      .borderRadius(18)
                      .borderWidth(0.5)
                      .borderColor($r('app.color.line'))
                      .clip(true)
                  } else if (panel.text) {
                    Text(panel.text)
                      .fontSize(14 * this.uiScale)
                      .lineHeight(20 * this.uiScale)
                      .fontColor($r('app.color.ink'))
                      .copyOption(CopyOptions.LocalDevice)
                      .width('100%')
                      .padding(14)
                      .backgroundColor($r('app.color.panel'))
                      .borderRadius(16)
                  }
                }.width('100%')
              }, (panel: CompanionProfilePanel) => panel.id)
            }
          }.width('100%').padding({ left: 16, right: 16, bottom: 24 })
        }.width('100%').layoutWeight(1).align(Alignment.Top)
      } else if (this.page === 'memory-entries') {
        Column({ space: 8 }) {
          if (!this.memoryEnabled) {
            Text($r('app.string.companion_memory_disabled'))
              .fontSize(13 * this.uiScale)
              .fontColor($r('app.color.muted'))
              .width('100%')
              .padding({ left: 16, right: 16 })
          }
          Row({ space: 8 }) {
            TextInput({ text: this.memoryQuery, placeholder: $r('app.string.companion_memory_search') })
              .layoutWeight(1)
              .id('companion-memory-search')
              .onChange((v: string) => { this.memoryQuery = v; })
              .onSubmit(() => { this.loadMemories(); })
            PillAction({
              label: $r('app.string.search'),
              available: !this.memoryLoading,
              onTap: () => { this.loadMemories(); },
            })
          }.width('100%').padding({ left: 16, right: 16 })

          if (this.memoryLoading) {
            LoadingProgress().width(28).height(28).margin({ top: 12 })
          } else if (this.memoryGroups.length === 0) {
            Text($r('app.string.companion_memory_empty')).fontSize(14 * this.uiScale).fontColor($r('app.color.muted')).margin({ top: 12 })
          } else {
            Scroll() {
              Column({ space: 10 }) {
                ForEach(this.memoryGroups, (group: CompanionMemoryGroup) => {
                  Column({ space: 4 }) {
                    if (group.title) {
                      Text(group.title + ' · ' + group.count)
                        .fontSize(12 * this.uiScale)
                        .fontColor($r('app.color.muted'))
                        .width('100%')
                        .padding({ left: 8, top: 4 })
                    }
                    Column() {
                      ForEach(group.entries, (entry: CompanionListEntry, idx: number) => {
                        Column() {
                          if (idx > 0) this.insetDivider(false)
                          OptionRow({
                            label: entry.title,
                            value: '',
                            grouped: true,
                            control: 'memory-entry-' + entry.id,
                            action: () => { this.openMemoryEntry(entry); },
                          })
                        }.width('100%')
                      }, (entry: CompanionListEntry) => entry.id)
                    }
                      .width('100%')
                      .backgroundColor($r('app.color.panel'))
                      .borderRadius(16)
                      .borderWidth(0.5)
                      .borderColor($r('app.color.line'))
                      .clip(true)
                  }.width('100%')
                }, (group: CompanionMemoryGroup) => group.id)
              }.width('100%').padding({ left: 16, right: 16, bottom: 20 })
            }.width('100%').layoutWeight(1)
          }
        }.width('100%').layoutWeight(1)
      } else if (this.page === 'memory-detail' && this.memoryDetail) {
        Scroll() {
          Column({ space: 10 }) {
            if (this.editingMemory) {
              Text($r('app.string.companion_memory_title_label')).fontSize(13 * this.uiScale).fontColor($r('app.color.muted')).width('100%')
              TextInput({ text: this.draftMemTitle })
                .maxLength(100)
                .id('companion-memory-edit-title')
                .onChange((v: string) => { this.draftMemTitle = v; })
              Text($r('app.string.companion_memory_body_label')).fontSize(13 * this.uiScale).fontColor($r('app.color.muted')).width('100%')
              TextArea({ text: this.draftMemBody })
                .height(160)
                .id('companion-memory-edit-body')
                .onChange((v: string) => { this.draftMemBody = v; })
              Row({ space: 8 }) {
                PillAction({
                  label: $r('app.string.cancel'),
                  available: !this.busy,
                  onTap: () => { this.editingMemory = false; },
                })
                PillAction({
                  label: $r('app.string.save'),
                  prominent: true,
                  available: !this.busy && !!this.draftMemTitle.trim() && !!this.draftMemBody.trim(),
                  onTap: () => { this.saveMemoryEdit(); },
                })
              }
            } else {
              Text(this.memoryDetail.title)
                .fontSize(17 * this.uiScale)
                .fontWeight(FontWeight.Medium)
                .fontColor($r('app.color.ink'))
                .width('100%')
              if (this.memoryDetail.subtitle) {
                Text(this.memoryDetail.subtitle).fontSize(12 * this.uiScale).fontColor($r('app.color.muted')).width('100%')
              }
              Text(this.memoryDetail.body)
                .fontSize(14 * this.uiScale)
                .fontColor($r('app.color.ink'))
                .copyOption(CopyOptions.LocalDevice)
                .width('100%')
                .padding(12)
                .backgroundColor($r('app.color.panel'))
                .borderRadius(12)
              if (this.memoryDetail.editActionId) {
                PillAction({
                  label: $r('app.string.companion_memory_edit'),
                  available: !this.busy,
                  onTap: () => {
                    this.draftMemTitle = this.memoryDetail?.title || '';
                    this.draftMemBody = this.memoryDetail?.body || '';
                    this.editingMemory = true;
                  },
                })
              }
              if (this.memoryDetail.deleteActionId) {
                OptionRow({
                  label: this.memoryDetail.deleteLabel || $r('app.string.companion_memory_delete'),
                  value: '',
                  control: 'companion-memory-delete',
                  action: () => { this.confirmDeleteMemory(); },
                })
              }
            }
          }.width('100%').padding({ left: 16, right: 16, bottom: 20 })
        }.width('100%').layoutWeight(1).align(Alignment.Top)
      } else if (this.page === 'channels') {
        Scroll() {
          Column({ space: 10 }) {
            if (!this.online) {
              Text($r('app.string.offline')).fontSize(13.5 * this.uiScale).fontColor($r('app.color.muted')).width('100%')
            } else if (this.channelsLoading) {
              LoadingProgress().width(28).height(28).margin({ top: 12 })
            } else if (this.channelsUnsupported) {
              Text($r('app.string.companion_settings_host_upgrade')).fontSize(13.5 * this.uiScale).fontColor($r('app.color.muted')).width('100%')
            } else if (this.channelConnections.length === 0) {
              Text($r('app.string.companion_settings_channels_empty')).fontSize(13.5 * this.uiScale).fontColor($r('app.color.muted')).width('100%')
            } else {
              ForEach(this.channelConnections, (conn: CompanionChannelConnection) => {
                Column({ space: 6 }) {
                  Column() {
                    this.settingsRow(
                      this.channelLabel(conn),
                      $r('sys.symbol.message'),
                      undefined,
                      'companion-channel-' + conn.id,
                      () => { this.toggleChannel(conn); },
                    )
                  }
                    .width('100%')
                    .backgroundColor($r('app.color.panel'))
                    .borderRadius(16)
                    .borderWidth(0.5)
                    .borderColor($r('app.color.line'))
                    .clip(true)

                  if (this.expandedChannelId === conn.id) {
                    if (this.channelLanesLoading) {
                      LoadingProgress().width(20).height(20).margin({ left: 12 })
                    } else if (this.channelLanes.length === 0) {
                      Text($r('app.string.companion_settings_channel_tasks_empty'))
                        .fontSize(13 * this.uiScale)
                        .fontColor($r('app.color.muted'))
                        .padding({ left: 12 })
                    } else {
                      Column() {
                        ForEach(this.channelLanes, (lane: CompanionChannelLane, idx: number) => {
                          Column() {
                            if (idx > 0) this.insetDivider(false)
                            this.settingsRow(
                              lane.name || lane.chatId || lane.sessionId,
                              undefined,
                              undefined,
                              'companion-lane-' + lane.sessionId,
                              () => this.onOpenTask(this.buddy.host, lane.sessionId),
                            )
                          }.width('100%')
                        }, (lane: CompanionChannelLane) => lane.sessionId)
                      }
                        .width('100%')
                        .backgroundColor($r('app.color.panel'))
                        .borderRadius(14)
                        .borderWidth(0.5)
                        .borderColor($r('app.color.line'))
                        .clip(true)
                    }
                  }
                }.width('100%')
              }, (conn: CompanionChannelConnection) => conn.id)
            }
          }.width('100%').padding({ left: 16, right: 16, bottom: 24 })
        }.width('100%').layoutWeight(1).align(Alignment.Top)
      } else if (this.page === 'artifacts') {
        Scroll() {
          Column({ space: 10 }) {
            if (this.artifactsLoading) {
              LoadingProgress().width(28).height(28).margin({ top: 12 })
            } else if (this.delegationArtifacts.length === 0 && (this.profile?.artifacts?.length || 0) === 0) {
              Text($r('app.string.companion_artifacts_empty')).fontSize(14 * this.uiScale).fontColor($r('app.color.muted')).margin({ top: 12 })
            } else {
              ForEach(this.delegationArtifacts, (row: CompanionDelegationArtifact) => {
                Column({ space: 8 }) {
                  if (row.title) {
                    Text(row.title)
                      .fontSize(15 * this.uiScale)
                      .fontWeight(FontWeight.Medium)
                      .fontColor($r('app.color.ink'))
                      .width('100%')
                  }
                  ForEach(row.files, (file: string) => {
                    Text(file)
                      .fontSize(13.5 * this.uiScale)
                      .fontColor($r('app.color.muted'))
                      .copyOption(CopyOptions.LocalDevice)
                      .width('100%')
                  }, (file: string, i: number) => row.id + ':' + i + ':' + file)
                  if (row.childSessionId) {
                    PillAction({
                      label: $r('app.string.companion_settings_open_source_task'),
                      available: this.online,
                      onTap: () => this.onOpenTask(this.buddy.host, row.childSessionId),
                    })
                  }
                }
                  .width('100%')
                  .alignItems(HorizontalAlign.Start)
                  .padding(14)
                  .backgroundColor($r('app.color.panel'))
                  .borderRadius(16)
                  .borderWidth(0.5)
                  .borderColor($r('app.color.line'))
              }, (row: CompanionDelegationArtifact) => row.id)

              ForEach(this.profile?.artifacts || [], (item: CompanionListEntry) => {
                Column({ space: 2 }) {
                  Text(item.title).fontSize(15 * this.uiScale).fontColor($r('app.color.ink'))
                  if (item.subtitle) {
                    Text(item.subtitle).fontSize(12 * this.uiScale).fontColor($r('app.color.muted')).maxLines(2).textOverflow({ overflow: TextOverflow.Ellipsis })
                  }
                }
                  .width('100%')
                  .alignItems(HorizontalAlign.Start)
                  .padding(14)
                  .backgroundColor($r('app.color.panel'))
                  .borderRadius(16)
                  .borderWidth(0.5)
                  .borderColor($r('app.color.line'))
              }, (item: CompanionListEntry) => item.id)
            }
          }.width('100%').padding({ left: 16, right: 16, bottom: 24 })
        }.width('100%').layoutWeight(1).align(Alignment.Top)
      } else if (this.page === 'home-switch') {
        Scroll() {
          Column({ space: 10 }) {
            Text($r('app.string.companion_runs_on', this.hostName || this.buddy.host))
              .fontSize(13.5 * this.uiScale)
              .fontColor($r('app.color.muted'))
              .width('100%')
              .padding({ left: 4, right: 4 })
            if (this.homeMovingTarget) {
              Row({ space: 10 }) {
                LoadingProgress().width(20).height(20)
                Text($r('app.string.companion_home_moving'))
                  .fontSize(14 * this.uiScale)
                  .fontColor($r('app.color.ink'))
              }.padding(12)
            } else if (this.homeTargetsStatus === 'loading') {
              LoadingProgress().width(28).height(28).margin({ top: 12 })
            } else if (this.homeTargetsStatus === 'outdated') {
              Text($r('app.string.companion_settings_host_upgrade'))
                .fontSize(13.5 * this.uiScale)
                .fontColor($r('app.color.muted'))
                .width('100%')
            } else if (this.homeTargets.length === 0) {
              Text($r('app.string.companion_home_switch_empty'))
                .fontSize(14 * this.uiScale)
                .fontColor($r('app.color.muted'))
                .margin({ top: 12 })
            } else {
              Column() {
                ForEach(this.homeTargets, (target: CompanionCloudHomeTarget, idx: number) => {
                  Column() {
                    if (idx > 0) this.insetDivider(false)
                    this.settingsRow(
                      target.outdated ? `${target.title} · 版本较旧` : target.title,
                      undefined,
                      $r('app.media.task_monitor'),
                      'switch-home-' + target.id,
                      () => {
                        this.getUIContext().showAlertDialog({
                          title: `切换到「${target.title}」`,
                          message: `将把 ${this.companionName()} 的主力电脑切换到「${target.title}」，切换前会同步对话与资料。`,
                          primaryButton: { value: '取消', action: () => {} },
                          secondaryButton: { value: '确定切换', action: () => { this.performHomeSwitch(target); } },
                        });
                      },
                    )
                  }.width('100%')
                }, (target: CompanionCloudHomeTarget) => target.id)
              }
                .width('100%')
                .backgroundColor($r('app.color.panel'))
                .borderRadius(18)
                .borderWidth(0.5)
                .borderColor($r('app.color.line'))
                .clip(true)
            }
          }.width('100%').padding({ left: 16, right: 16, bottom: 24 })
        }.width('100%').layoutWeight(1).align(Alignment.Top)
      }
    }.width('100%').layoutWeight(1)
  }
}

@Component
export struct CompanionImportSheet {
  @StorageProp('uiTypeScale') private uiScale: number = 1;
  workspace?: Workspace;
  @Prop initialHost: string = '';
  @Prop hosts: CreationHost[] = [];
  @Prop devices: OptionItem[] = [];
  onImported: (companionKey: string) => void = () => {};
  @State private hostId: string = '';
  @State private loading: boolean = false;
  @State private busy: boolean = false;
  @State private failure: string = '';
  @State private sources: CompanionImportSource[] = [];
  @State private preview?: CompanionImportPreview = undefined;
  @State private name: string = '';
  @State private takeover: boolean = true;
  @State private selectedIds: string[] = [];
  @State private pendingRequestId: string = '';
  @State private receipt?: CompanionImportReceipt = undefined;

  aboutToAppear(): void {
    if (this.initialHost) {
      this.selectHost(this.initialHost);
    } else if (this.hosts.length === 1) {
      this.selectHost(this.hosts[0].id);
    }
  }

  private hostTitle(id: string): string {
    return this.devices.find((d: OptionItem) => d.id === id)?.title || id;
  }

  private async selectHost(id: string): Promise<void> {
    if (!this.workspace || !id) return;
    this.hostId = id;
    this.loading = true;
    this.failure = '';
    this.preview = undefined;
    this.pendingRequestId = '';
    this.receipt = undefined;
    try {
      this.sources = await this.workspace.companionDetails.listImports(id);
    } catch (e) {
      this.failure = (e as Error).message || '';
      this.sources = [];
    } finally {
      this.loading = false;
    }
  }

  private async loadPreview(source: CompanionImportSource): Promise<void> {
    if (!this.workspace || !this.hostId || this.busy) return;
    this.busy = true;
    this.failure = '';
    try {
      const p = await this.workspace.companionDetails.previewImport(this.hostId, source.id);
      this.preview = p;
      this.pendingRequestId = '';
      this.name = p.name;
      this.takeover = p.sourceKind !== 'grok-bot';
      this.selectedIds = p.entries.filter((e: CompanionImportEntry) => e.selected).map((e: CompanionImportEntry) => e.id);
    } catch (e) {
      this.failure = (e as Error).message || '';
    } finally {
      this.busy = false;
    }
  }

  private toggleEntry(id: string): void {
    if (!this.workspace || !this.preview) return;
    this.pendingRequestId = '';
    const checked = !this.selectedIds.includes(id);
    this.selectedIds = this.workspace.companionDetails.toggleImportEntries(
      this.preview.entries,
      this.selectedIds,
      [id],
      checked,
    );
  }

  private async runImport(): Promise<void> {
    if (!this.workspace || !this.hostId || !this.preview || !this.name.trim() || this.busy) return;
    this.busy = true;
    this.failure = '';
    if (!this.pendingRequestId) {
      this.pendingRequestId = this.workspace.companionDetails.newImportRequestId();
    }
    try {
      this.receipt = await this.workspace.companionDetails.executeImport(this.hostId, this.preview.sourceId, {
        requestId: this.pendingRequestId,
        previewId: this.preview.id,
        name: this.name.trim(),
        entryIds: this.selectedIds,
        takeover: this.takeover,
      });
      if (this.receipt.saved) this.pendingRequestId = '';
    } catch (e) {
      const msg = (e as Error).message || '';
      if (/INVALID_SELECTION|PROFILE_TEXT_TOO_LARGE|IMPORT_NAME_EXISTS|PREVIEW_EXPIRED|SELECTION_CHANGED|SOURCE_CHANGED/.test(msg)) {
        this.pendingRequestId = '';
      }
      this.failure = msg;
    } finally {
      this.busy = false;
    }
  }

  build() {
    Scroll() {
      Column({ space: 10 }) {
        if (this.failure) {
          Text(this.failure).fontSize(13 * this.uiScale).fontColor($r('app.color.danger')).width('100%')
        }
        if (this.receipt) {
          Text(this.receipt.summary || $r('app.string.companion_import_done'))
            .fontSize(16 * this.uiScale)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.receipt.saved ? $r('app.color.ink') : $r('app.color.danger'))
            .width('100%')
          ForEach(this.receipt.issues, (issue: string, idx: number) => {
            Text(issue)
              .fontSize(13 * this.uiScale)
              .fontColor($r('app.color.muted'))
              .width('100%')
          }, (issue: string, idx: number) => idx + ':' + issue)
          if (this.receipt.companionKey) {
            PillAction({
              label: $r('app.string.companion_import_open'),
              prominent: true,
              onTap: () => { this.onImported(this.receipt?.companionKey || ''); },
            })
          }
        } else if (!this.hostId) {
          ForEach(this.hosts, (host: CreationHost) => {
            ChoiceRow({
              label: this.hostTitle(host.id),
              control: 'import-host-' + host.id,
              action: () => { this.selectHost(host.id); },
            })
          }, (host: CreationHost) => host.id)
        } else if (this.loading) {
          LoadingProgress().width(28).height(28).margin({ top: 12 })
        } else if (!this.preview) {
          if (this.sources.length === 0) {
            Text($r('app.string.companion_import_empty')).fontSize(14 * this.uiScale).fontColor($r('app.color.muted')).margin({ top: 12 })
          } else {
            ForEach(this.sources, (src: CompanionImportSource) => {
              ChoiceRow({
                label: src.name,
                detail: src.kind,
                available: !this.busy,
                control: 'import-source-' + src.id,
                action: () => { this.loadPreview(src); },
              })
            }, (src: CompanionImportSource) => src.id)
          }
        } else {
          Row({ space: 8 }) {
            IconAction({
              icon: $r('sys.symbol.chevron_left'),
              label: $r('app.string.back'),
              controlId: 'import-preview-back',
              onTap: () => { this.preview = undefined; this.pendingRequestId = ''; this.failure = ''; },
            })
            Text(this.preview.sourceKind).fontSize(14 * this.uiScale).fontColor($r('app.color.muted')).layoutWeight(1)
          }.width('100%')

          TextInput({ text: this.name, placeholder: $r('app.string.home_opt_name') })
            .maxLength(200)
            .id('companion-import-name')
            .enabled(!this.busy)
            .onChange((v: string) => {
              if (v !== this.name) this.pendingRequestId = '';
              this.name = v;
            })

          Row({ space: 12 }) {
            Text($r('app.string.companion_import_takeover')).fontSize(15 * this.uiScale).fontColor($r('app.color.ink')).layoutWeight(1)
            Toggle({ type: ToggleType.Switch, isOn: this.takeover })
              .enabled(!this.busy)
              .onChange((v: boolean) => {
                if (v !== this.takeover) this.pendingRequestId = '';
                this.takeover = v;
              })
          }.width('100%').padding({ left: 4, right: 4 })

          ForEach(this.preview.entries, (entry: CompanionImportEntry) => {
            ChoiceRow({
              label: entry.platform ? (entry.platform + ' · ' + entry.name) : entry.name,
              detail: entry.description || entry.category,
              multi: true,
              selected: this.selectedIds.includes(entry.id),
              available: !this.busy,
              control: 'import-entry-' + entry.id,
              action: () => { this.toggleEntry(entry.id); },
            })
          }, (entry: CompanionImportEntry) => entry.id)

          PillAction({
            label: $r('app.string.companion_import_submit'),
            prominent: true,
            available: !this.busy && !!this.name.trim(),
            onTap: () => { this.runImport(); },
          })
        }
      }.width('100%').padding({ bottom: 16 })
    }.width('100%').layoutWeight(1).align(Alignment.Top)
  }
}

@Component
export struct VoiceCallSettingsSheet {
  @StorageProp('uiTypeScale') private uiScale: number = 1;
  workspace?: Workspace;
  @Prop hostId: string = '';
  @Prop botId: string = '';
  @Prop botName: string = '';
  @State private loading: boolean = true;
  @State private saving: boolean = false;
  @State private failure: string = '';
  @State private data?: VoiceCallSettingsSnapshot = undefined;
  @State private customVoice: string = '';

  aboutToAppear(): void {
    this.load();
  }

  private async load(): Promise<void> {
    if (!this.workspace || !this.hostId || !this.botId) {
      this.loading = false;
      return;
    }
    this.loading = true;
    this.failure = '';
    try {
      this.data = await this.workspace.companionDetails.voiceCallSettings(this.hostId, this.botId);
      this.customVoice = this.data.selectedVoice || '';
    } catch (e) {
      this.failure = (e as Error).message || '';
    } finally {
      this.loading = false;
    }
  }

  private async saveOverride(override: VoiceCallOverrideInput | null): Promise<void> {
    if (!this.workspace || !this.hostId || !this.botId || this.saving) return;
    this.saving = true;
    this.failure = '';
    try {
      this.data = await this.workspace.companionDetails.saveVoiceCallSettings(this.hostId, this.botId, { override });
      this.customVoice = this.data.selectedVoice || '';
    } catch (e) {
      this.failure = (e as Error).message || '';
    } finally {
      this.saving = false;
    }
  }

  private async saveSelection(selection: VoiceCallSelectionInput | null): Promise<void> {
    if (!this.workspace || !this.hostId || !this.botId || this.saving) return;
    this.saving = true;
    this.failure = '';
    try {
      this.data = await this.workspace.companionDetails.saveVoiceCallSettings(this.hostId, this.botId, { selection });
      this.customVoice = this.data.selectedVoice || '';
    } catch (e) {
      this.failure = (e as Error).message || '';
    } finally {
      this.saving = false;
    }
  }

  private activeModels(): VoiceModelItem[] {
    if (!this.data) return [];
    return this.data.effectiveMode === 'speech' ? this.data.speechModels : this.data.models;
  }

  private activeModel(): VoiceModelItem | undefined {
    const models = this.activeModels();
    return models.find((m: VoiceModelItem) => m.id === this.data?.selectedModelId && (!this.data?.selectedProviderId || m.providerId === this.data?.selectedProviderId))
      || models.find((m: VoiceModelItem) => m.id === this.data?.selectedModelId)
      || models[0];
  }

  private activeVoices(): VoiceOptionItem[] {
    return this.activeModel()?.voices || [];
  }

  private activeModelCompatKey(): string {
    if (!this.data?.selectedModelId) return '';
    return JSON.stringify([this.data.selectedProviderId || 'xd', this.data.selectedAgent || '', this.data.selectedModelId]);
  }

  private selectLegacyModel(model: VoiceModelItem): void {
    const voice = model.voices.length > 0
      ? model.voices[0].id
      : (model.providerId === 'xd' ? '' : (this.data?.selectedVoice || 'alloy'));
    const next: VoiceCallSelectionInput = {
      mode: 'realtime',
      providerId: model.providerId,
      modelId: model.id,
      voice,
      protocol: model.protocol,
    };
    if (model.providerId !== 'xd' && model.agent) {
      next.agent = model.agent;
    }
    this.saveSelection(next);
  }

  private saveVoice(voice: string): void {
    if (!this.data) return;
    const trimmed = voice.trim();
    if (!trimmed) return;
    if (!this.data.isV2) {
      const matched = this.activeModel();
      if (!matched) return;
      const next: VoiceCallSelectionInput = {
        mode: 'realtime',
        providerId: matched.providerId,
        modelId: matched.id,
        voice: trimmed,
        protocol: matched.protocol,
      };
      if (matched.providerId !== 'xd' && matched.agent) {
        next.agent = matched.agent;
      }
      this.saveSelection(next);
      return;
    }
    const next: VoiceCallOverrideInput = {};
    if (this.data.overrideMode) {
      next.mode = this.data.overrideMode;
    }
    const key = this.activeModelCompatKey();
    const protocol = this.data.selectedProtocol || this.activeModel()?.protocol || '';
    if (this.data.effectiveMode === 'speech') {
      next.speechVoice = trimmed;
      if (key) next.speechModelKey = key;
      if (protocol) next.speechProtocol = protocol;
    } else {
      next.realtimeVoice = trimmed;
      if (key) next.realtimeModelKey = key;
      if (protocol) next.realtimeProtocol = protocol;
    }
    this.saveOverride(next);
  }

  build() {
    Scroll() {
      Column({ space: 10 }) {
        if (this.botName) {
          Text(this.botName).fontSize(15 * this.uiScale).fontWeight(FontWeight.Medium).fontColor($r('app.color.muted')).width('100%').padding({ left: 8 })
        }
        if (this.failure) {
          Text(this.failure).fontSize(13 * this.uiScale).fontColor($r('app.color.danger')).width('100%').padding({ left: 8 })
        }
        if (this.loading) {
          LoadingProgress().width(28).height(28).margin({ top: 12 })
        } else if (this.data) {
          if (this.data.isV2) {
            Text($r('app.string.voice_call_mode_label')).fontSize(13 * this.uiScale).fontColor($r('app.color.muted')).width('100%').padding({ left: 8 })
            ChoiceRow({
              label: $r('app.string.voice_call_mode_global'),
              group: 'vc-mode',
              selected: !this.data.overrideMode,
              available: !this.saving,
              control: 'vc-mode-global',
              action: () => { this.saveOverride(null); },
            })
            ChoiceRow({
              label: $r('app.string.voice_call_mode_realtime'),
              group: 'vc-mode',
              selected: this.data.overrideMode === 'realtime',
              available: !this.saving,
              control: 'vc-mode-realtime',
              action: () => { this.saveOverride({ mode: 'realtime' }); },
            })
            if (this.data.speechModels.length > 0) {
              ChoiceRow({
                label: $r('app.string.voice_call_mode_speech'),
                group: 'vc-mode',
                selected: this.data.overrideMode === 'speech',
                available: !this.saving,
                control: 'vc-mode-speech',
                action: () => { this.saveOverride({ mode: 'speech' }); },
              })
            }
          }

          if (this.data.isV2) {
            if (this.data.selectedModelName || this.data.selectedModelId) {
              Text($r('app.string.voice_call_model_label')).fontSize(13 * this.uiScale).fontColor($r('app.color.muted')).width('100%').padding({ left: 8, top: 6 })
              Text(this.data.selectedModelName || this.data.selectedModelId)
                .fontSize(15 * this.uiScale)
                .fontColor($r('app.color.ink'))
                .width('100%')
                .padding({ left: 12, right: 12, top: 10, bottom: 10 })
                .backgroundColor($r('app.color.chip'))
                .borderRadius(12)
            }
          } else if (this.data.models.length > 0) {
            Text($r('app.string.voice_call_model_label')).fontSize(13 * this.uiScale).fontColor($r('app.color.muted')).width('100%').padding({ left: 8, top: 6 })
            ForEach(this.data.models, (model: VoiceModelItem) => {
              ChoiceRow({
                label: model.name,
                detail: [model.providerName, model.agent, model.estimate].filter((s: string) => !!s).join(' · '),
                group: 'vc-model',
                selected: model.id === this.data?.selectedModelId && model.providerId === this.data?.selectedProviderId,
                available: !this.saving,
                control: 'vc-model-' + model.providerId + '-' + model.agent + '-' + model.id,
                action: () => { this.selectLegacyModel(model); },
              })
            }, (model: VoiceModelItem) => model.providerId + ':' + model.agent + ':' + model.id)
          }

          if (this.activeVoices().length > 0) {
            Text($r('app.string.voice_call_voice_label')).fontSize(13 * this.uiScale).fontColor($r('app.color.muted')).width('100%').padding({ left: 8, top: 6 })
            ForEach(this.activeVoices(), (voice: VoiceOptionItem) => {
              ChoiceRow({
                label: voice.name,
                group: 'vc-voice',
                selected: voice.id === this.data?.selectedVoice,
                available: !this.saving,
                control: 'vc-voice-' + voice.id,
                action: () => { this.saveVoice(voice.id); },
              })
            }, (voice: VoiceOptionItem) => voice.id)
          }

          Row({ space: 8 }) {
            TextInput({ text: this.customVoice, placeholder: $r('app.string.voice_call_custom_voice') })
              .layoutWeight(1)
              .enabled(!this.saving)
              .id('vc-custom-voice')
              .onChange((v: string) => { this.customVoice = v; })
            PillAction({
              label: $r('app.string.save'),
              available: !this.saving && !!this.customVoice.trim(),
              onTap: () => { this.saveVoice(this.customVoice); },
            })
          }.width('100%').padding({ top: 4 })

          if (this.data.isV2 && this.data.hasOverride) {
            OptionRow({
              label: $r('app.string.voice_call_reset_override'),
              value: '',
              control: 'vc-reset-override',
              action: () => { this.saveOverride(null); },
            })
          }
        }
      }.width('100%').padding({ bottom: 16 })
    }.width('100%').layoutWeight(1).align(Alignment.Top)
  }
}

@Component
export struct VoiceCallTranscriptSheet {
  @StorageProp('uiTypeScale') private uiScale: number = 1;
  workspace?: Workspace;
  @Prop buddy: Companion = { key: '', host: '', id: '', title: '', avatar: '' };
  @Prop statusText: string = '';
  @Prop callPhase: string = '';
  @Prop callMuted: boolean = false;
  @Prop callText: string = '';
  @Prop callTurns: CallTurn[] = [];
  @Prop modelName: string = '';
  @Prop voiceName: string = '';
  onToggleMute: () => void = () => {};
  onOpenSettings: () => void = () => {};
  onEndCall: () => void = () => {};

  build() {
    Column({ space: 10 }) {
      Row({ space: 12 }) {
        CompanionAvatar({
          row: this.buddy,
          portraitSize: 44,
          load: (row: Companion, visible: () => boolean) =>
            this.workspace ? this.workspace.companionAvatar(row, visible) : Promise.resolve(''),
        })
        Column({ space: 2 }) {
          Text(this.buddy.title)
            .fontSize(17 * this.uiScale)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.ink'))
          if (this.statusText) {
            Text(this.statusText).fontSize(13 * this.uiScale).fontColor($r('app.color.muted'))
          }
          if (this.modelName || this.voiceName) {
            Text([this.modelName, this.voiceName].filter((v: string) => !!v).join(' · '))
              .fontSize(12 * this.uiScale)
              .fontColor($r('app.color.muted'))
          }
        }.layoutWeight(1).alignItems(HorizontalAlign.Start)
        IconAction({
          icon: $r('sys.symbol.gearshape'),
          label: $r('app.string.voice_call_settings_title'),
          controlId: 'buddy-call-settings',
          onTap: () => { this.onOpenSettings(); },
        })
      }.width('100%').padding({ left: 4, right: 4 })

      Scroll() {
        Column({ space: 8 }) {
          if (this.callTurns.length === 0 && !this.callText) {
            Text($r('app.string.voice_call_transcript_empty'))
              .fontSize(14 * this.uiScale)
              .fontColor($r('app.color.muted'))
              .width('100%')
              .textAlign(TextAlign.Center)
              .margin({ top: 24 })
          }
          ForEach(this.callTurns, (turn: CallTurn) => {
            Column({ space: 3 }) {
              Text(turn.role === 'user' ? $r('app.string.voice_call_role_you') : this.buddy.title)
                .fontSize(12 * this.uiScale)
                .fontColor($r('app.color.muted'))
              Text(turn.text)
                .fontSize(15 * this.uiScale)
                .fontColor(turn.failed ? $r('app.color.danger') : $r('app.color.ink'))
                .copyOption(CopyOptions.LocalDevice)
            }
              .width('100%')
              .alignItems(turn.role === 'user' ? HorizontalAlign.End : HorizontalAlign.Start)
              .padding(10)
              .backgroundColor($r('app.color.chip'))
              .borderRadius(12)
          }, (turn: CallTurn) => turn.id || (turn.role + ':' + turn.at))

          if (this.callText) {
            Column({ space: 2 }) {
              Text(this.callText)
                .fontSize(15 * this.uiScale)
                .fontColor($r('app.color.ink'))
                .copyOption(CopyOptions.LocalDevice)
            }
              .width('100%')
              .alignItems(HorizontalAlign.Start)
              .padding(10)
              .backgroundColor($r('app.color.chip'))
              .borderRadius(12)
          }
        }.width('100%').padding({ bottom: 12 })
      }.width('100%').layoutWeight(1)

      Row({ space: 10 }) {
        if (this.callPhase && !['error', 'idle', 'connecting', 'microphone', 'paused'].includes(this.callPhase)) {
          PillAction({
            label: this.callMuted ? $r('app.string.buddy_call_unmute') : $r('app.string.buddy_call_mute'),
            onTap: () => { this.onToggleMute(); },
          })
        }
        PillAction({
          label: $r('app.string.buddy_call_end'),
          prominent: true,
          onTap: () => { this.onEndCall(); },
        })
      }.width('100%').justifyContent(FlexAlign.Center).padding({ top: 4, bottom: 4 })
    }.width('100%').layoutWeight(1)
  }
}
