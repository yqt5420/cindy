import { pasteboard } from '@kit.BasicServicesKit';
import {
  Companion,
  GroupAssistantComputer,
  GroupMember,
  GroupMentionItem,
  GroupProfile,
  Row as GroupRow,
  Workspace,
} from '../services/workspace';
import { CompanionAvatar, companionPortraitKey } from './CompanionAvatar';
import { PillAction } from './Controls';
import { MemberListSource } from './MemberListSource';
import { titleTypography } from './titleTypography';

export class GroupProfileBack {
  handle?: () => boolean;
}

interface EditProfilePayload {
  name?: string;
  topic?: string;
  description?: string;
}

@Component
export struct GroupProfilePage {
  @StorageProp('uiTypeScale') private uiScale: number = 1;
  @Prop group: Companion = { key: '', id: '', host: '', title: '', avatar: '' };
  @Prop @Watch('onProfileChanged') profile?: GroupProfile = undefined;
  @Prop loading: boolean = false;
  @Prop older: boolean = false;
  workspace?: Workspace;
  backHandler?: GroupProfileBack;
  openTopic: (id: string) => void = () => {};
  load: (member: Companion, visible: () => boolean) => Promise<string> = async () => '';
  retry: () => void = () => {};
  onExited: () => void = () => {};
  onBack: () => boolean = () => false;

  private source = new MemberListSource<GroupMember>();
  @State private matchCount: number = 0;
  @State private subpage: string = 'home';
  @State private tab: string = 'settings';
  @State @Watch('filterMembers') private query: string = '';
  @State private botQuery: string = '';
  @State private busy: boolean = false;
  @State private problem: string = '';
  @State private notice: string = '';

  // Edit group info (name / topic / description)
  @State private draftName: string = '';
  @State private draftTopic: string = '';
  @State private draftDesc: string = '';
  private baseName: string = '';
  private baseTopic: string = '';
  private baseDesc: string = '';

  // My profile in group (nickname / group avatar)
  @State private draftNickname: string = '';

  // Companion in group subpage
  @State private companionId: string = '';

  // Invite link banner
  @State private inviteLink: string = '';

  // @ Mentions subpage
  @State private mentions: GroupMentionItem[] = [];
  @State private mentionsLoading: boolean = false;
  @State private mentionsHasMore: boolean = false;
  @State private mentionsCursor: string = '';

  aboutToAppear(): void {
    this.filterMembers();
    if (this.backHandler) {
      this.backHandler.handle = (): boolean => {
        if (this.subpage !== 'home') {
          this.goHome();
          return true;
        }
        return false;
      };
    }
  }

  aboutToDisappear(): void {
    if (this.backHandler) this.backHandler.handle = undefined;
  }

  private isServerBacked(): boolean {
    return !this.group.host || this.profile?.serverBacked === true;
  }

  private choices(memberId?: string): string[] {
    if (!this.workspace) return [];
    try {
      return this.workspace.groupChoices(memberId);
    } catch {
      return [];
    }
  }

  private hasChoice(action: string, memberId?: string): boolean {
    return this.choices(memberId).includes(action);
  }

  private selfMember(): GroupMember | undefined {
    const members = this.profile?.members || [];
    const selfId = this.profile?.self;
    return members.find((m: GroupMember) => m.isSelf === true || (!!selfId && m.id === selfId));
  }

  private isOwner(): boolean {
    return this.profile?.managerRole === 'owner' && !this.profile?.dissolvedAt;
  }

  private isManager(): boolean {
    return !!this.profile?.managerId && !this.profile?.dissolvedAt;
  }

  private ownBots(): GroupMember[] {
    return (this.profile?.members || []).filter((m: GroupMember) => m.kind === 'bot' && m.owned === true && !m.assistant);
  }

  private selectedCompanion(): GroupMember | undefined {
    return this.ownBots().find((m: GroupMember) => m.id === this.companionId);
  }

  private onProfileChanged(): void {
    this.filterMembers();
    if (this.subpage === 'companion' && !this.selectedCompanion()) this.goHome();
    if ((this.subpage === 'manage' || this.subpage === 'edit') && this.isServerBacked() && !this.isManager()) this.goHome();
    if ((this.subpage === 'profile' || this.subpage === 'inviteBots') && this.profile?.dissolvedAt) this.goHome();
  }

  private goHome(): void {
    this.subpage = 'home';
    this.problem = '';
  }

  private memberTier(m: GroupMember): number {
    if (m.assistant) return 4;
    if (m.kind === 'bot') return 3;
    if (m.role === 'owner') return 0;
    if (m.role === 'admin') return 1;
    return 2;
  }

  private sortedMembers(): GroupMember[] {
    const raw = (this.profile?.members || []).slice();
    return raw.sort((a: GroupMember, b: GroupMember) => this.memberTier(a) - this.memberTier(b));
  }

  private filterMembers(): void {
    const members = this.sortedMembers();
    const term = this.query.normalize('NFKC').trim().toLocaleLowerCase();
    const matches = term
      ? members.filter((m: GroupMember) => {
          const hay = [m.title, m.displayName || '', m.nickname || '', m.department || '', m.orgName || '']
            .join(' ').normalize('NFKC').toLocaleLowerCase();
          return hay.includes(term);
        })
      : members;
    this.source.replace(matches);
    this.matchCount = matches.length;
  }

  private async runWrite(action: () => Promise<void>, successToast?: Resource): Promise<boolean> {
    if (this.busy || !this.workspace) return false;
    this.busy = true;
    this.problem = '';
    this.notice = '';
    try {
      await action();
      if (successToast) {
        this.getUIContext().getPromptAction().showToast({ message: successToast });
      }
      return true;
    } catch (e) {
      this.problem = (e as Error).message || '';
      return false;
    } finally {
      this.busy = false;
    }
  }

  private async change(action: string, member: string = '', value: string = '', successToast?: Resource): Promise<boolean> {
    return this.runWrite(async () => {
      await this.workspace!.manageGroup(action, member, value);
    }, successToast);
  }

  private showConfirm(title: ResourceStr, message: ResourceStr, confirmLabel: Resource, onConfirm: () => void): void {
    const key = this.group.key;
    this.getUIContext().showAlertDialog({
      title,
      message,
      primaryButton: { value: $r('app.string.cancel'), action: () => {} },
      secondaryButton: {
        value: confirmLabel,
        fontColor: $r('app.color.danger'),
        action: () => {
          if (this.group.key === key) onConfirm();
        },
      },
    });
  }

  private openEditSubpage(): void {
    this.baseName = this.profile?.title || this.group.title || '';
    this.baseTopic = this.profile?.topic || '';
    this.baseDesc = this.profile?.description || '';
    this.draftName = this.baseName;
    this.draftTopic = this.baseTopic;
    this.draftDesc = this.baseDesc;
    this.problem = '';
    this.subpage = 'edit';
  }

  private openProfileSubpage(): void {
    this.draftNickname = this.selfMember()?.nickname || '';
    this.problem = '';
    this.subpage = 'profile';
  }

  private openCompanionSubpage(actorId: string): void {
    this.companionId = actorId;
    this.problem = '';
    this.subpage = 'companion';
  }

  private openInviteBotsSubpage(): void {
    this.botQuery = '';
    this.problem = '';
    this.subpage = 'inviteBots';
  }

  private async openMentionsSubpage(): Promise<void> {
    this.mentions = [];
    this.mentionsCursor = '';
    this.mentionsHasMore = false;
    this.problem = '';
    this.subpage = 'mentions';
    await this.loadMentions(false);
  }

  private async loadMentions(append: boolean): Promise<void> {
    if (!this.workspace || this.mentionsLoading) return;
    this.mentionsLoading = true;
    this.problem = '';
    try {
      const page = await this.workspace.groupMentions(append ? this.mentionsCursor : '');
      const rows = page?.mentions || [];
      this.mentions = append ? [...this.mentions, ...rows] : rows;
      this.mentionsHasMore = page?.hasMore === true;
      this.mentionsCursor = rows.length ? rows[rows.length - 1].sequence : '';
    } catch (e) {
      this.problem = (e as Error).message || '';
    } finally {
      this.mentionsLoading = false;
    }
  }

  private async markAllMentionsRead(): Promise<void> {
    const ids = this.mentions.map((m: GroupMentionItem) => m.messageId).filter((id: string) => !!id);
    if (!ids.length) return;
    const ok = await this.runWrite(async () => {
      await this.workspace!.markGroupMentionsRead(ids);
    });
    if (ok) this.mentions = [];
  }

  private async generateInviteLink(): Promise<void> {
    await this.runWrite(async () => {
      const link = await this.workspace!.groupInvitation();
      this.inviteLink = link;
      try {
        await pasteboard.getSystemPasteboard().setData(pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN, link));
        this.getUIContext().getPromptAction().showToast({ message: $r('app.string.group_gs_invite_copied') });
      } catch { /* clipboard optional; link is also visible in banner */ }
    });
  }

  private async revokeInviteLink(): Promise<void> {
    if (!this.inviteLink) return;
    const ok = await this.runWrite(async () => {
      await this.workspace!.revokeGroupInvitation();
    }, $r('app.string.group_invite_revoked'));
    if (ok) this.inviteLink = '';
  }

  private async copyInviteLink(): Promise<void> {
    if (!this.inviteLink) return;
    try {
      await pasteboard.getSystemPasteboard().setData(pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN, this.inviteLink));
      this.getUIContext().getPromptAction().showToast({ message: $r('app.string.group_gs_invite_copied') });
    } catch { /* ignore */ }
  }

  private async saveEditProfile(): Promise<void> {
    const trimmedName = this.draftName.trim();
    if (!trimmedName) return;
    if (!this.isServerBacked()) {
      if (trimmedName === this.baseName) { this.goHome(); return; }
      const ok = await this.change('rename', '', trimmedName);
      if (ok) this.goHome();
      return;
    }
    const payload: EditProfilePayload = {};
    if (trimmedName !== this.baseName) payload.name = trimmedName;
    if (this.draftTopic !== this.baseTopic) payload.topic = this.draftTopic;
    if (this.draftDesc !== this.baseDesc) payload.description = this.draftDesc;
    if (payload.name === undefined && payload.topic === undefined && payload.description === undefined) {
      this.goHome();
      return;
    }
    const ok = await this.change('editProfile', '', JSON.stringify(payload));
    if (ok) this.goHome();
  }

  private async saveNickname(): Promise<void> {
    const ok = await this.change('nickname', '', this.draftNickname.trim());
    if (ok) this.goHome();
  }

  private async changeMyAvatar(reset: boolean): Promise<void> {
    if (reset) {
      await this.change('avatar', '', '', $r('app.string.group_avatar_updated'));
      return;
    }
    await this.runWrite(async () => {
      const updated = await this.workspace!.pickGroupAvatar();
      if (updated) {
        this.getUIContext().getPromptAction().showToast({ message: $r('app.string.group_avatar_updated') });
      }
    });
  }

  private notifLabel(mode?: string): Resource {
    if (mode === 'mentions') return $r('app.string.group_gs_notif_mentions');
    if (mode === 'none') return $r('app.string.group_gs_notif_none');
    return $r('app.string.group_gs_notif_all');
  }

  private notifHint(mode?: string): Resource {
    if (mode === 'mentions') return $r('app.string.group_gs_notif_mentions_hint');
    if (mode === 'none') return $r('app.string.group_gs_notif_none_hint');
    return $r('app.string.group_gs_notif_all_hint');
  }

  private accessShortLabel(member: GroupMember): Resource {
    if (member.status === 'paused') return $r('app.string.group_gs_status_paused');
    if (member.guestAccess === 'none') return $r('app.string.group_gs_access_none');
    if (member.guestAccess === 'tools') return $r('app.string.group_gs_access_tools');
    return $r('app.string.group_gs_access_chat');
  }

  private accessTitle(access: string): Resource {
    if (access === 'none') return $r('app.string.group_gs_access_none_title');
    if (access === 'tools') return $r('app.string.group_gs_access_tools_title');
    return $r('app.string.group_gs_access_chat_title');
  }

  private accessHint(access: string): Resource {
    if (access === 'none') return $r('app.string.group_gs_access_none_hint');
    if (access === 'tools') return $r('app.string.group_gs_access_tools_hint');
    return $r('app.string.group_gs_access_chat_hint');
  }

  private roleText(role?: string): string {
    const res = this.getUIContext().getHostContext()?.resourceManager;
    if (!res) return role || '';
    try {
      if (role === 'owner') return res.getStringSync($r('app.string.group_role_owner').id);
      if (role === 'admin') return res.getStringSync($r('app.string.group_role_admin').id);
      if (role === 'guest') return res.getStringSync($r('app.string.group_role_guest').id);
      return res.getStringSync($r('app.string.group_gs_role_member').id);
    } catch {
      return role || '';
    }
  }

  private memberSubtitle(m: GroupMember): string {
    const res = this.getUIContext().getHostContext()?.resourceManager;
    const str = (r: Resource): string => {
      try { return res ? res.getStringSync(r.id) : ''; } catch { return ''; }
    };
    if (m.assistant) {
      return m.status === 'paused' ? str($r('app.string.group_gs_status_paused')) : str($r('app.string.group_gs_assistant_hint'));
    }
    if (m.kind === 'bot') {
      return str($r('app.string.group_gs_tag_teammate')) + ' · ' + str(this.accessShortLabel(m));
    }
    const org = m.departmentPath || m.department || (m.nickname && m.orgName ? m.orgName : '');
    const parts: string[] = [this.roleText(m.role)];
    if (org) parts.push(org);
    return parts.filter((s: string) => !!s).join(' · ');
  }

  private selectedComputerLabel(): ResourceStr {
    const list = this.profile?.assistantComputers || [];
    const current = list.find((c: GroupAssistantComputer) => c.id === this.profile?.assistantDeviceId);
    return current ? current.name : $r('app.string.group_gs_choose_computer');
  }

  private navTitleString(): string {
    const res = this.getUIContext().getHostContext()?.resourceManager;
    const str = (r: Resource): string => {
      try { return res ? res.getStringSync(r.id) : ''; } catch { return ''; }
    };
    if (this.subpage === 'manage') return str($r('app.string.group_manage'));
    if (this.subpage === 'edit') return str($r('app.string.group_gs_edit_title'));
    if (this.subpage === 'profile') return str($r('app.string.group_gs_my_profile'));
    if (this.subpage === 'inviteBots') return str($r('app.string.group_invite_bots'));
    if (this.subpage === 'mentions') return str($r('app.string.group_gs_mentions_title'));
    if (this.subpage === 'companion') return this.selectedCompanion()?.title || str($r('app.string.group_gs_my_teammates'));
    return str($r('app.string.group_settings'));
  }

  private handleBack(): boolean {
    if (this.subpage !== 'home') {
      this.goHome();
      return true;
    }
    return this.onBack();
  }

  private filteredInvitees(): GroupRow[] {
    if (!this.workspace) return [];
    let rows: GroupRow[] = [];
    try { rows = this.workspace.groupInvitees(); } catch { rows = []; }
    const needle = this.botQuery.trim().toLocaleLowerCase();
    if (!needle) return rows;
    return rows.filter((r: GroupRow) => (r.title || '').toLocaleLowerCase().includes(needle));
  }

  @Builder
  sectionLabel(label: ResourceStr) {
    Text(label)
      .fontSize(12.5 * this.uiScale)
      .fontWeight(FontWeight.Medium)
      .fontColor($r('app.color.muted'))
      .width('100%')
      .padding({ left: 20, right: 20, top: 14, bottom: 6 })
  }

  @Builder
  footerHint(text: ResourceStr) {
    Text(text)
      .fontSize(12.5 * this.uiScale)
      .lineHeight(18 * this.uiScale)
      .fontColor($r('app.color.muted'))
      .width('100%')
      .padding({ left: 20, right: 20, top: 6, bottom: 4 })
  }

  @Builder
  noticeCard(text: ResourceStr) {
    Text(text)
      .fontSize(13.5 * this.uiScale)
      .lineHeight(20 * this.uiScale)
      .fontColor($r('app.color.muted'))
      .width('100%')
      .padding({ left: 16, right: 16, top: 12, bottom: 12 })
      .backgroundColor($r('app.color.panel'))
      .borderRadius(14)
      .borderWidth(0.5)
      .borderColor($r('app.color.line'))
      .margin({ left: 16, right: 16, top: 10 })
  }

  @Builder
  actionRow(label: ResourceStr, value: ResourceStr, showChevron: boolean, destructive: boolean, onTap: () => void, controlId: string = '') {
    Button({ type: ButtonType.Normal }) {
      Row({ space: 10 }) {
        Text(label)
          .fontSize(15 * this.uiScale)
          .fontWeight(FontWeight.Medium)
          .fontColor(destructive ? $r('app.color.danger') : $r('app.color.ink'))
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .layoutWeight(1)
        if (value) {
          Text(value)
            .fontSize(14 * this.uiScale)
            .fontColor($r('app.color.muted'))
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .constraintSize({ maxWidth: '48%' })
        }
        if (showChevron) {
          SymbolGlyph($r('sys.symbol.chevron_right')).fontSize(13).fontColor([$r('app.color.faint')])
        }
      }.width('100%').padding({ left: 14, right: 14 })
    }
      .id(controlId || undefined)
      .width('100%')
      .constraintSize({ minHeight: 50 })
      .backgroundColor(Color.Transparent)
      .enabled(!this.busy)
      .onClick(onTap)
  }

  @Builder
  switchRow(label: ResourceStr, checked: boolean, enabled: boolean, onChange: (value: boolean) => void, controlId: string = '') {
    Row({ space: 12 }) {
      Text(label)
        .fontSize(15 * this.uiScale)
        .fontWeight(FontWeight.Medium)
        .fontColor($r('app.color.ink'))
        .layoutWeight(1)
      Toggle({ type: ToggleType.Switch, isOn: checked })
        .id(controlId || undefined)
        .enabled(enabled && !this.busy)
        .selectedColor($r('app.color.action'))
        .onChange((v: boolean) => { if (v !== checked) onChange(v); })
    }.width('100%').constraintSize({ minHeight: 50 }).padding({ left: 14, right: 14 })
  }

  @Builder
  inviteMenu() {
    Menu() {
      if (this.hasChoice('invite')) {
        MenuItem({ content: $r('app.string.group_gs_invite_friends') })
          .id('group-invite-friends')
          .onClick(() => { this.generateInviteLink(); })
      }
      if (this.hasChoice('invite') || this.hasChoice('inviteBots')) {
        MenuItem({ content: $r('app.string.group_invite_bots') })
          .id('group-invite-bots')
          .onClick(() => { this.openInviteBotsSubpage(); })
      }
    }
  }

  @Builder
  notificationMenu() {
    Menu() {
      MenuItem({ content: $r('app.string.group_gs_notif_all') })
        .onClick(() => { this.change('notifications', '', 'all'); })
      MenuItem({ content: $r('app.string.group_gs_notif_mentions') })
        .onClick(() => { this.change('notifications', '', 'mentions'); })
      MenuItem({ content: $r('app.string.group_gs_notif_none') })
        .onClick(() => { this.change('notifications', '', 'none'); })
    }
  }

  @Builder
  computerMenu() {
    Menu() {
      ForEach(this.profile?.assistantComputers || [], (comp: GroupAssistantComputer) => {
        MenuItem({ content: comp.name })
          .onClick(() => {
            if (comp.id !== this.profile?.assistantDeviceId) {
              this.change('assistantDevice', '', comp.id);
            }
          })
      }, (comp: GroupAssistantComputer) => comp.id)
    }
  }

  @Builder
  replyModeMenu() {
    Menu() {
      MenuItem({ content: $r('app.string.group_gs_reply_mentioned') })
        .onClick(() => { if (this.profile?.replyMode !== 'mentioned') this.change('replyMode', '', 'mentioned'); })
      MenuItem({ content: $r('app.string.group_gs_reply_all') })
        .onClick(() => { if (this.profile?.replyMode !== 'all') this.change('replyMode', '', 'all'); })
    }
  }

  @Builder
  speakingModeMenu() {
    Menu() {
      MenuItem({ content: $r('app.string.group_gs_speaking_auto') })
        .onClick(() => { if (this.profile?.speakingMode !== 'auto') this.change('speakingMode', '', 'auto'); })
      MenuItem({ content: $r('app.string.group_gs_speaking_sequential') })
        .onClick(() => { if (this.profile?.speakingMode !== 'sequential') this.change('speakingMode', '', 'sequential'); })
    }
  }

  @Builder
  avatarMenu() {
    Menu() {
      MenuItem({ content: $r('app.string.group_change_avatar') })
        .id('group-change-avatar')
        .onClick(() => { this.changeMyAvatar(false); })
      MenuItem({ content: $r('app.string.group_reset_avatar') })
        .id('group-reset-avatar')
        .onClick(() => { this.changeMyAvatar(true); })
    }
  }

  @Builder
  memberActionsMenu(m: GroupMember) {
    Menu() {
      if (this.hasChoice('botAccess', m.id)) {
        MenuItem({ content: $r('app.string.group_gs_access_menu') })
          .onClick(() => { this.openCompanionSubpage(m.id); })
      }
      if (this.hasChoice('promote', m.id)) {
        MenuItem({ content: $r('app.string.group_promote') })
          .onClick(() => { this.change('promote', m.id); })
      }
      if (this.hasChoice('demote', m.id)) {
        MenuItem({ content: $r('app.string.group_demote') })
          .onClick(() => { this.change('demote', m.id); })
      }
      if (this.hasChoice('transfer', m.id)) {
        MenuItem({ content: $r('app.string.group_transfer') })
          .onClick(() => {
            this.showConfirm(
              $r('app.string.group_transfer'),
              $r('app.string.group_gs_transfer_confirm'),
              $r('app.string.group_transfer'),
              () => { this.change('transfer', m.id); },
            );
          })
      }
      if (this.hasChoice('remove', m.id)) {
        MenuItem({ content: $r('app.string.group_remove') })
          .onClick(() => {
            this.showConfirm(
              m.title,
              $r('app.string.group_gs_remove_confirm'),
              $r('app.string.group_remove'),
              () => { this.change('remove', m.id); },
            );
          })
      }
      if (this.hasChoice('removeOwnBot', m.id)) {
        MenuItem({ content: $r('app.string.group_gs_remove_own_bot') })
          .onClick(() => {
            this.showConfirm(
              m.title,
              $r('app.string.group_gs_remove_own_bot_hint'),
              $r('app.string.group_gs_remove_own_bot'),
              () => { this.change('removeOwnBot', m.id); },
            );
          })
      }
    }
  }

  @Builder
  segmentedTabs() {
    Row({ space: 4 }) {
      Button({ type: ButtonType.Capsule }) {
        Text($r('app.string.group_gs_tab_settings'))
          .fontSize(14 * this.uiScale)
          .fontWeight(this.tab === 'settings' ? FontWeight.Medium : FontWeight.Regular)
          .fontColor(this.tab === 'settings' ? $r('app.color.ink') : $r('app.color.muted'))
      }
        .id('group-tab-settings')
        .layoutWeight(1).height(36)
        .backgroundColor(this.tab === 'settings' ? $r('app.color.panel') : Color.Transparent)
        .onClick(() => { this.tab = 'settings'; })
      Button({ type: ButtonType.Capsule }) {
        Text($r('app.string.group_gs_tab_members', this.profile?.members.length || 0))
          .fontSize(14 * this.uiScale)
          .fontWeight(this.tab === 'members' ? FontWeight.Medium : FontWeight.Regular)
          .fontColor(this.tab === 'members' ? $r('app.color.ink') : $r('app.color.muted'))
      }
        .id('group-tab-members')
        .layoutWeight(1).height(36)
        .backgroundColor(this.tab === 'members' ? $r('app.color.panel') : Color.Transparent)
        .onClick(() => { this.tab = 'members'; })
    }
      .width('100%')
      .padding(3)
      .backgroundColor($r('app.color.chip'))
      .borderRadius(20)
      .margin({ left: 16, right: 16, top: 4, bottom: 8 })
  }

  @Builder
  heroHeader() {
    Row({ space: 12 }) {
      ForEach([this.group], (group: Companion) => {
        CompanionAvatar({ row: group, portraitSize: 48, load: this.load })
      }, (group: Companion) => companionPortraitKey(group))
      Column({ space: 2 }) {
        Text(this.profile?.title || this.group.title)
          .id('group-profile-name')
          .fontSize(18 * this.uiScale)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.ink'))
          .maxLines(2)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        Row({ space: 6 }) {
          Text($r('app.string.group_member_count', this.profile?.members.length || 0))
            .fontSize(12.5 * this.uiScale).fontColor($r('app.color.muted'))
          if (this.isOwner()) {
            Text('·').fontSize(12.5 * this.uiScale).fontColor($r('app.color.faint'))
            Text($r('app.string.group_gs_you_owner')).fontSize(12.5 * this.uiScale).fontColor($r('app.color.muted'))
          } else if (this.isManager()) {
            Text('·').fontSize(12.5 * this.uiScale).fontColor($r('app.color.faint'))
            Text($r('app.string.group_gs_you_admin')).fontSize(12.5 * this.uiScale).fontColor($r('app.color.muted'))
          }
        }
      }.layoutWeight(1).alignItems(HorizontalAlign.Start)
      if (this.profile && !this.profile.dissolvedAt && !this.profile.archived && (this.hasChoice('invite') || this.hasChoice('inviteBots'))) {
        Button({ type: ButtonType.Capsule }) {
          Row({ space: 5 }) {
            SymbolGlyph($r('sys.symbol.plus')).fontSize(15).fontColor([$r('app.color.ink')])
            Text($r('app.string.group_gs_invite')).fontSize(14 * this.uiScale).fontWeight(FontWeight.Medium).fontColor($r('app.color.ink'))
          }.padding({ left: 12, right: 14 })
        }
          .id('group-invite-btn')
          .height(38)
          .backgroundColor($r('app.color.chip'))
          .enabled(!this.busy)
          .bindMenu(this.inviteMenu())
      }
    }.width('100%').padding({ left: 16, right: 16, top: 14, bottom: 10 }).alignItems(VerticalAlign.Center)
  }

  @Builder
  inviteLinkBanner() {
    if (this.inviteLink) {
      Column({ space: 8 }) {
        Text(this.inviteLink)
          .copyOption(CopyOptions.LocalDevice)
          .fontSize(13 * this.uiScale)
          .fontColor($r('app.color.ink'))
          .width('100%')
          .padding(10)
          .backgroundColor($r('app.color.chip'))
          .borderRadius(10)
        Row({ space: 8 }) {
          PillAction({ label: $r('app.string.copy_path'), available: !this.busy, onTap: () => { this.copyInviteLink(); } })
          if (!this.profile?.publicAddress) {
            PillAction({ label: $r('app.string.group_revoke_invite'), available: !this.busy, onTap: () => { this.revokeInviteLink(); } })
              .id('group-revoke-invite')
          }
        }
      }
        .padding({ left: 16, right: 16, bottom: 10 })
        .width('100%')
        .alignItems(HorizontalAlign.Start)
    }
  }

  @Builder
  aboutSection() {
    if ((this.profile?.topic || this.profile?.description) || (this.isManager() && this.profile?.writable && !this.profile?.archived)) {
      Column() {
        Row() {
          Text($r('app.string.group_gs_about'))
            .fontSize(12.5 * this.uiScale)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.muted'))
            .layoutWeight(1)
          if (this.hasChoice('editProfile')) {
            Button((this.profile?.topic || this.profile?.description) ? $r('app.string.group_gs_edit') : $r('app.string.group_gs_add'), { type: ButtonType.Normal })
              .id('group-edit-about')
              .fontSize(13 * this.uiScale)
              .fontWeight(FontWeight.Medium)
              .fontColor($r('app.color.ink'))
              .backgroundColor(Color.Transparent)
              .height(32)
              .padding({ left: 8, right: 4 })
              .enabled(!this.busy)
              .onClick(() => this.openEditSubpage())
          }
        }.width('100%').padding({ left: 20, right: 16, top: 10, bottom: 4 }).alignItems(VerticalAlign.Center)
        Column({ space: 6 }) {
          if (this.profile?.topic) {
            Text(this.profile.topic)
              .fontSize(15 * this.uiScale)
              .fontWeight(FontWeight.Medium)
              .fontColor($r('app.color.ink'))
              .copyOption(CopyOptions.LocalDevice)
              .width('100%')
          }
          if (this.profile?.description) {
            Text(this.profile.description)
              .fontSize(14 * this.uiScale)
              .lineHeight(20 * this.uiScale)
              .fontColor($r('app.color.muted'))
              .copyOption(CopyOptions.LocalDevice)
              .width('100%')
          }
          if (!this.profile?.topic && !this.profile?.description) {
            Text($r('app.string.group_gs_about_empty'))
              .fontSize(13.5 * this.uiScale)
              .lineHeight(20 * this.uiScale)
              .fontColor($r('app.color.muted'))
              .width('100%')
          }
        }
          .width('100%')
          .padding({ left: 16, right: 16, top: 12, bottom: 12 })
          .backgroundColor($r('app.color.panel'))
          .borderRadius(14)
          .borderWidth(0.5)
          .borderColor($r('app.color.line'))
          .margin({ left: 16, right: 16 })
      }.width('100%')
    }
  }

  @Builder
  serverSettingsTab() {
    Column() {
      if (this.profile?.dissolvedAt) {
        this.noticeCard($r('app.string.group_gs_dissolved_notice'))
      } else if (this.profile?.archived) {
        this.noticeCard($r('app.string.group_gs_archived_notice'))
      } else if (this.isOwner() && (this.profile?.members.length || 0) <= 1) {
        this.noticeCard($r('app.string.group_gs_sole_owner_notice'))
      }

      this.aboutSection()

      // "我在本群" card: my profile (nickname + avatar), execution computer, @ mentions
      if (this.profile && !this.profile.dissolvedAt && this.profile.self &&
        (this.hasChoice('nickname') || this.hasChoice('assistantDevice') || this.profile.supportsPersonalMentionHistory)) {
        this.sectionLabel($r('app.string.group_gs_me'))
        Column() {
          if (this.hasChoice('nickname')) {
            this.actionRow(
              $r('app.string.group_gs_my_profile'),
              this.selfMember()?.title || '',
              true,
              false,
              () => this.openProfileSubpage(),
              'group-my-profile',
            )
          }
          if (this.hasChoice('assistantDevice')) {
            if (this.hasChoice('nickname')) {
              Divider().color($r('app.color.line')).strokeWidth(0.5).margin({ left: 14, right: 14 })
            }
            Row() {
              this.actionRow(
                $r('app.string.group_gs_assistant_computer'),
                this.selectedComputerLabel(),
                true,
                false,
                () => {},
                'group-assistant-computer',
              )
            }.width('100%').bindMenu(this.computerMenu())
          }
          if (this.profile.supportsPersonalMentionHistory) {
            if (this.hasChoice('nickname') || this.hasChoice('assistantDevice')) {
              Divider().color($r('app.color.line')).strokeWidth(0.5).margin({ left: 14, right: 14 })
            }
            this.actionRow(
              $r('app.string.group_gs_mentions_title'),
              '',
              true,
              false,
              () => { this.openMentionsSubpage(); },
              'group-mentions-entry',
            )
          }
        }
          .backgroundColor($r('app.color.panel'))
          .borderRadius(14)
          .borderWidth(0.5)
          .borderColor($r('app.color.line'))
          .clip(true)
          .margin({ left: 16, right: 16 })
      }

      // 消息通知
      if (this.profile && !this.profile.dissolvedAt && this.hasChoice('notifications') && this.profile.notificationMode) {
        Column() {
          Row() {
            this.actionRow(
              $r('app.string.group_gs_notif_title'),
              this.notifLabel(this.profile.notificationMode),
              true,
              false,
              () => {},
              'group-notifications',
            )
          }.width('100%').bindMenu(this.notificationMenu())
        }
          .backgroundColor($r('app.color.panel'))
          .borderRadius(14)
          .borderWidth(0.5)
          .borderColor($r('app.color.line'))
          .clip(true)
          .margin({ left: 16, right: 16, top: 14 })
        this.footerHint(this.notifHint(this.profile.notificationMode))
      }

      // 我的伙伴
      if (this.profile && !this.profile.dissolvedAt && !this.profile.archived && this.ownBots().length > 0) {
        this.sectionLabel($r('app.string.group_gs_my_teammates'))
        Column() {
          ForEach(this.ownBots(), (bot: GroupMember, idx: number) => {
            Column() {
              if (idx > 0) {
                Divider().color($r('app.color.line')).strokeWidth(0.5).margin({ left: 56, right: 14 })
              }
              Button({ type: ButtonType.Normal }) {
                Row({ space: 10 }) {
                  CompanionAvatar({ row: bot, portraitSize: 32, load: this.load })
                  Text(bot.title)
                    .fontSize(15 * this.uiScale)
                    .fontWeight(FontWeight.Medium)
                    .fontColor($r('app.color.ink'))
                    .maxLines(1)
                    .textOverflow({ overflow: TextOverflow.Ellipsis })
                    .layoutWeight(1)
                  Text(this.accessShortLabel(bot))
                    .fontSize(13 * this.uiScale)
                    .fontColor($r('app.color.muted'))
                    .maxLines(1)
                  SymbolGlyph($r('sys.symbol.chevron_right')).fontSize(13).fontColor([$r('app.color.faint')])
                }.width('100%').padding({ left: 14, right: 14 })
              }
                .id('group-my-bot-' + bot.id)
                .width('100%')
                .constraintSize({ minHeight: 52 })
                .backgroundColor(Color.Transparent)
                .onClick(() => this.openCompanionSubpage(bot.id))
            }
          }, (bot: GroupMember) => bot.id + ':' + (bot.guestAccess || '') + ':' + (bot.status || ''))
        }
          .backgroundColor($r('app.color.panel'))
          .borderRadius(14)
          .borderWidth(0.5)
          .borderColor($r('app.color.line'))
          .clip(true)
          .margin({ left: 16, right: 16 })
        this.footerHint($r('app.string.group_gs_my_teammates_hint'))
      }

      // 群管理 (仅群主和管理员)
      if (this.isManager()) {
        Column() {
          this.actionRow(
            $r('app.string.group_manage'),
            '',
            true,
            false,
            () => { this.problem = ''; this.subpage = 'manage'; },
            'group-manage-entry',
          )
        }
          .backgroundColor($r('app.color.panel'))
          .borderRadius(14)
          .borderWidth(0.5)
          .borderColor($r('app.color.line'))
          .clip(true)
          .margin({ left: 16, right: 16, top: 14 })
        this.footerHint(this.isOwner() ? $r('app.string.group_gs_manage_hint_owner') : $r('app.string.group_gs_manage_hint_admin'))
      }

      // 从我的列表移除
      if (this.hasChoice('hide')) {
        Column() {
          this.actionRow(
            $r('app.string.group_gs_hide'),
            '',
            false,
            false,
            () => {
              this.showConfirm(
                $r('app.string.group_gs_hide'),
                $r('app.string.group_gs_hide_confirm'),
                $r('app.string.group_gs_hide'),
                async () => {
                  const ok = await this.change('hide');
                  if (ok) this.onExited();
                },
              );
            },
            'group-hide-btn',
          )
        }
          .backgroundColor($r('app.color.panel'))
          .borderRadius(14)
          .borderWidth(0.5)
          .borderColor($r('app.color.line'))
          .clip(true)
          .margin({ left: 16, right: 16, top: 14 })
        this.footerHint($r('app.string.group_gs_hide_hint'))
        if (this.isOwner() && !this.profile?.canLeave && (this.profile?.members.length || 0) > 1) {
          this.footerHint($r('app.string.group_gs_leave_blocked'))
        }
      }

      // 退出群聊
      if (this.hasChoice('leave')) {
        Column() {
          this.actionRow(
            $r('app.string.group_gs_leave'),
            '',
            false,
            true,
            () => {
              this.showConfirm(
                $r('app.string.group_gs_leave'),
                $r('app.string.group_gs_leave_confirm'),
                $r('app.string.group_gs_leave'),
                async () => {
                  const ok = await this.change('leave');
                  if (ok) this.onExited();
                },
              );
            },
            'group-leave-btn',
          )
        }
          .backgroundColor($r('app.color.panel'))
          .borderRadius(14)
          .borderWidth(0.5)
          .borderColor($r('app.color.line'))
          .clip(true)
          .margin({ left: 16, right: 16, top: 14 })
        this.footerHint(this.ownBots().length > 0 ? $r('app.string.group_gs_leave_hint_bots') : $r('app.string.group_gs_leave_hint'))
      }

      Blank().height(28)
    }.width('100%')
  }

  @Builder
  hostSettingsTab() {
    Column() {
      // Rename
      if (this.hasChoice('rename')) {
        Column() {
          this.actionRow(
            $r('app.string.group_edit_name'),
            this.profile?.title || this.group.title,
            true,
            false,
            () => this.openEditSubpage(),
            'group-host-rename',
          )
        }
          .backgroundColor($r('app.color.panel'))
          .borderRadius(14)
          .borderWidth(0.5)
          .borderColor($r('app.color.line'))
          .clip(true)
          .margin({ left: 16, right: 16, top: 10 })
      }

      // Reply mode & speaking mode
      if (this.hasChoice('replyMode')) {
        this.sectionLabel($r('app.string.group_gs_replies_section'))
        Column() {
          Row() {
            this.actionRow(
              $r('app.string.group_gs_reply_mode'),
              this.profile?.replyMode === 'all' ? $r('app.string.group_gs_reply_all') : $r('app.string.group_gs_reply_mentioned'),
              true,
              false,
              () => {},
              'group-host-reply-mode',
            )
          }.width('100%').bindMenu(this.replyModeMenu())
        }
          .backgroundColor($r('app.color.panel'))
          .borderRadius(14)
          .borderWidth(0.5)
          .borderColor($r('app.color.line'))
          .clip(true)
          .margin({ left: 16, right: 16 })
        this.footerHint(this.profile?.replyMode === 'all' ? $r('app.string.group_gs_reply_all_hint') : $r('app.string.group_gs_reply_mentioned_hint'))
      }

      if (this.hasChoice('speakingMode') && !this.profile?.singleSpeaker) {
        Column() {
          Row() {
            this.actionRow(
              $r('app.string.group_gs_speaking_mode'),
              this.profile?.speakingMode === 'sequential' ? $r('app.string.group_gs_speaking_sequential') : $r('app.string.group_gs_speaking_auto'),
              true,
              false,
              () => {},
              'group-host-speaking-mode',
            )
          }.width('100%').bindMenu(this.speakingModeMenu())
        }
          .backgroundColor($r('app.color.panel'))
          .borderRadius(14)
          .borderWidth(0.5)
          .borderColor($r('app.color.line'))
          .clip(true)
          .margin({ left: 16, right: 16, top: 14 })
        this.footerHint(this.profile?.speakingMode === 'sequential' ? $r('app.string.group_gs_speaking_sequential_hint') : $r('app.string.group_gs_speaking_auto_hint'))
      }

      // Project folder (read-only)
      if (this.profile?.projectDirName !== undefined) {
        Column() {
          this.actionRow(
            $r('app.string.group_gs_project_dir'),
            this.profile.projectDirName || $r('app.string.group_gs_own_folder'),
            false,
            false,
            () => {},
          )
        }
          .backgroundColor($r('app.color.panel'))
          .borderRadius(14)
          .borderWidth(0.5)
          .borderColor($r('app.color.line'))
          .clip(true)
          .margin({ left: 16, right: 16, top: 14 })
        this.footerHint($r('app.string.group_gs_project_dir_hint'))
      }

      // Delete local group
      if (this.hasChoice('delete')) {
        Column() {
          this.actionRow(
            $r('app.string.group_gs_delete_local'),
            '',
            false,
            true,
            () => {
              this.showConfirm(
                $r('app.string.group_gs_delete_local'),
                $r('app.string.group_gs_delete_local_confirm'),
                $r('app.string.group_gs_delete_local'),
                async () => {
                  const ok = await this.change('delete');
                  if (ok) this.onExited();
                },
              );
            },
            'group-host-delete',
          )
        }
          .backgroundColor($r('app.color.panel'))
          .borderRadius(14)
          .borderWidth(0.5)
          .borderColor($r('app.color.line'))
          .clip(true)
          .margin({ left: 16, right: 16, top: 18 })
      }
      Blank().height(28)
    }.width('100%')
  }

  @Builder
  memberRow(m: GroupMember) {
    Row({ space: 12 }) {
      CompanionAvatar({ row: m, portraitSize: 38, load: this.load })
      Column({ space: 2 }) {
        Row({ space: 6 }) {
          Text(m.title)
            .id('group-member-name')
            .fontSize(15.5 * this.uiScale)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.ink'))
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .flexShrink(1)
          if (m.external) {
            Text($r('app.string.group_gs_tag_external'))
              .fontSize(11 * this.uiScale)
              .fontColor($r('app.color.muted'))
              .padding({ left: 5, right: 5, top: 1, bottom: 1 })
              .backgroundColor($r('app.color.chip'))
              .borderRadius(4)
          }
          if (m.isSelf || (this.profile?.self && m.id === this.profile.self)) {
            Text($r('app.string.group_gs_tag_you'))
              .fontSize(12 * this.uiScale)
              .fontColor($r('app.color.faint'))
          }
        }.width('100%').alignItems(VerticalAlign.Center)
        Text(this.memberSubtitle(m))
          .fontSize(12.5 * this.uiScale)
          .fontColor($r('app.color.muted'))
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .width('100%')
      }.layoutWeight(1).alignItems(HorizontalAlign.Start)
      if (this.choices(m.id).length > 0) {
        Button({ type: ButtonType.Circle }) {
          SymbolGlyph($r('sys.symbol.more')).fontSize(16).fontColor([$r('app.color.muted')])
        }
          .id('group-member-menu-' + m.id)
          .width(38).height(38)
          .backgroundColor(Color.Transparent)
          .enabled(!this.busy)
          .accessibilityText($r('app.string.group_manage'))
          .bindMenu(this.memberActionsMenu(m))
      }
    }
      .width('100%')
      .constraintSize({ minHeight: 58 })
      .padding({ left: 16, right: 12, top: 8, bottom: 8 })
      .backgroundColor($r('app.color.panel'))
      .accessibilityGroup(true)
  }

  @Builder
  manageSubpage() {
    Scroll() {
      Column() {
        if (this.profile?.archived) {
          this.noticeCard($r('app.string.group_gs_archived_notice'))
          if (this.hasChoice('unarchive')) {
            Column() {
              this.actionRow($r('app.string.group_gs_unarchive'), '', false, false, () => { this.change('unarchive'); }, 'group-unarchive-btn')
            }
              .backgroundColor($r('app.color.panel'))
              .borderRadius(14).borderWidth(0.5).borderColor($r('app.color.line')).clip(true)
              .margin({ left: 16, right: 16, top: 14 })
            this.footerHint($r('app.string.group_gs_unarchive_hint'))
          }
        } else {
          if (this.hasChoice('allowMemberInvites') || this.hasChoice('allowMemberMentionAll')) {
            this.sectionLabel($r('app.string.group_gs_member_perms'))
            if (this.hasChoice('allowMemberInvites')) {
              Column() {
                this.switchRow(
                  $r('app.string.group_gs_allow_member_invites'),
                  !!this.profile?.allowMemberInvites,
                  true,
                  (v: boolean) => { this.change('allowMemberInvites', '', String(v)); },
                  'group-allow-member-invites',
                )
              }
                .backgroundColor($r('app.color.panel'))
                .borderRadius(14).borderWidth(0.5).borderColor($r('app.color.line')).clip(true)
                .margin({ left: 16, right: 16 })
              this.footerHint($r('app.string.group_gs_allow_member_invites_hint'))
            }
            if (this.hasChoice('allowMemberMentionAll')) {
              Column() {
                this.switchRow(
                  $r('app.string.group_gs_allow_mention_all'),
                  !!this.profile?.allowMemberMentionAll,
                  true,
                  (v: boolean) => { this.change('allowMemberMentionAll', '', String(v)); },
                  'group-allow-mention-all',
                )
              }
                .backgroundColor($r('app.color.panel'))
                .borderRadius(14).borderWidth(0.5).borderColor($r('app.color.line')).clip(true)
                .margin({ left: 16, right: 16, top: 10 })
              this.footerHint($r('app.string.group_gs_allow_mention_all_hint'))
            }
          }

          this.sectionLabel($r('app.string.group_gs_replies_section'))
          if (this.hasChoice('replyMode')) {
            Column() {
              Row() {
                this.actionRow(
                  $r('app.string.group_gs_reply_mode'),
                  this.profile?.replyMode === 'all' ? $r('app.string.group_gs_reply_all') : $r('app.string.group_gs_reply_mentioned'),
                  true,
                  false,
                  () => {},
                  'group-reply-mode',
                )
              }.width('100%').bindMenu(this.replyModeMenu())
            }
              .backgroundColor($r('app.color.panel'))
              .borderRadius(14).borderWidth(0.5).borderColor($r('app.color.line')).clip(true)
              .margin({ left: 16, right: 16 })
            this.footerHint(this.profile?.replyMode === 'all' ? $r('app.string.group_gs_reply_all_hint') : $r('app.string.group_gs_reply_mentioned_hint'))
          }

          if (this.hasChoice('assistant')) {
            Column() {
              this.switchRow(
                $r('app.string.group_assistant_toggle'),
                !!this.profile?.assistantEnabled,
                true,
                (v: boolean) => { this.change('assistant', '', String(v)); },
                'group-assistant-switch',
              )
            }
              .backgroundColor($r('app.color.panel'))
              .borderRadius(14).borderWidth(0.5).borderColor($r('app.color.line')).clip(true)
              .margin({ left: 16, right: 16, top: 10 })
            this.footerHint($r('app.string.group_gs_assistant_hint'))
          }

          if (this.hasChoice('allowMentionAllBots')) {
            Column() {
              this.switchRow(
                $r('app.string.group_gs_allow_mention_bots'),
                !!this.profile?.allowMentionAllBots,
                true,
                (v: boolean) => { this.change('allowMentionAllBots', '', String(v)); },
                'group-allow-mention-bots',
              )
            }
              .backgroundColor($r('app.color.panel'))
              .borderRadius(14).borderWidth(0.5).borderColor($r('app.color.line')).clip(true)
              .margin({ left: 16, right: 16, top: 10 })
            this.footerHint($r('app.string.group_gs_allow_mention_bots_hint'))
          }

          if (this.hasChoice('speakingMode') && !this.profile?.singleSpeaker) {
            Column() {
              Row() {
                this.actionRow(
                  $r('app.string.group_gs_speaking_mode'),
                  this.profile?.speakingMode === 'sequential' ? $r('app.string.group_gs_speaking_sequential') : $r('app.string.group_gs_speaking_auto'),
                  true,
                  false,
                  () => {},
                  'group-speaking-mode',
                )
              }.width('100%').bindMenu(this.speakingModeMenu())
            }
              .backgroundColor($r('app.color.panel'))
              .borderRadius(14).borderWidth(0.5).borderColor($r('app.color.line')).clip(true)
              .margin({ left: 16, right: 16, top: 10 })
            this.footerHint(this.profile?.speakingMode === 'sequential' ? $r('app.string.group_gs_speaking_sequential_hint') : $r('app.string.group_gs_speaking_auto_hint'))
          }

          if (this.hasChoice('archive')) {
            Column() {
              this.actionRow(
                $r('app.string.group_gs_archive'),
                '',
                false,
                false,
                () => {
                  this.showConfirm(
                    $r('app.string.group_gs_archive'),
                    $r('app.string.group_gs_archive_confirm'),
                    $r('app.string.group_gs_archive'),
                    async () => {
                      const ok = await this.change('archive');
                      if (ok) this.onExited();
                    },
                  );
                },
                'group-archive-btn',
              )
            }
              .backgroundColor($r('app.color.panel'))
              .borderRadius(14).borderWidth(0.5).borderColor($r('app.color.line')).clip(true)
              .margin({ left: 16, right: 16, top: 18 })
            this.footerHint($r('app.string.group_gs_archive_hint'))
          }

          if (this.hasChoice('dissolve')) {
            Column() {
              this.actionRow(
                $r('app.string.group_gs_dissolve'),
                '',
                false,
                true,
                () => {
                  this.showConfirm(
                    $r('app.string.group_gs_dissolve'),
                    $r('app.string.group_gs_dissolve_confirm'),
                    $r('app.string.group_gs_dissolve'),
                    async () => {
                      const ok = await this.change('dissolve');
                      if (ok) this.onExited();
                    },
                  );
                },
                'group-dissolve-btn',
              )
            }
              .backgroundColor($r('app.color.panel'))
              .borderRadius(14).borderWidth(0.5).borderColor($r('app.color.line')).clip(true)
              .margin({ left: 16, right: 16, top: 14 })
            this.footerHint($r('app.string.group_gs_dissolve_hint'))
          }

          Text($r('app.string.group_gs_manage_caption'))
            .fontSize(12.5 * this.uiScale)
            .fontColor($r('app.color.faint'))
            .textAlign(TextAlign.Center)
            .width('100%')
            .padding({ top: 18, bottom: 28 })
        }
      }.width('100%')
    }.layoutWeight(1).width('100%').edgeEffect(EdgeEffect.Spring)
  }

  @Builder
  editSubpage() {
    Scroll() {
      Column({ space: 14 }) {
        Column({ space: 6 }) {
          Text($r('app.string.group_edit_name')).fontSize(13 * this.uiScale).fontWeight(FontWeight.Medium).fontColor($r('app.color.muted'))
          TextInput({ text: this.draftName, placeholder: $r('app.string.group_edit_name') })
            .id('group-edit-name-input')
            .maxLength(40)
            .fontSize(15 * this.uiScale)
            .backgroundColor($r('app.color.panel'))
            .borderRadius(12)
            .borderWidth(0.5)
            .borderColor($r('app.color.line'))
            .onChange((v: string) => { this.draftName = v; })
        }.width('100%').alignItems(HorizontalAlign.Start)

        if (this.isServerBacked()) {
          Column({ space: 6 }) {
            Text($r('app.string.group_topic')).fontSize(13 * this.uiScale).fontWeight(FontWeight.Medium).fontColor($r('app.color.muted'))
            TextInput({ text: this.draftTopic, placeholder: $r('app.string.group_topic') })
              .id('group-edit-topic-input')
              .maxLength(250)
              .fontSize(15 * this.uiScale)
              .backgroundColor($r('app.color.panel'))
              .borderRadius(12)
              .borderWidth(0.5)
              .borderColor($r('app.color.line'))
              .onChange((v: string) => { this.draftTopic = v; })
            Text($r('app.string.group_gs_topic_hint')).fontSize(12 * this.uiScale).fontColor($r('app.color.muted'))
          }.width('100%').alignItems(HorizontalAlign.Start)

          Column({ space: 6 }) {
            Text($r('app.string.group_description')).fontSize(13 * this.uiScale).fontWeight(FontWeight.Medium).fontColor($r('app.color.muted'))
            TextArea({ text: this.draftDesc, placeholder: $r('app.string.group_description') })
              .id('group-edit-desc-input')
              .maxLength(2000)
              .height(120)
              .fontSize(15 * this.uiScale)
              .backgroundColor($r('app.color.panel'))
              .borderRadius(12)
              .borderWidth(0.5)
              .borderColor($r('app.color.line'))
              .onChange((v: string) => { this.draftDesc = v; })
            Text($r('app.string.group_gs_desc_hint')).fontSize(12 * this.uiScale).fontColor($r('app.color.muted'))
          }.width('100%').alignItems(HorizontalAlign.Start)
        }

        Row({ space: 10 }) {
          PillAction({ label: $r('app.string.cancel'), available: !this.busy, onTap: () => this.goHome() })
          PillAction({ label: $r('app.string.save'), prominent: true, available: !this.busy && !!this.draftName.trim(), onTap: () => { this.saveEditProfile(); } })
            .id('group-edit-save-btn')
        }.width('100%').justifyContent(FlexAlign.End).padding({ top: 8 })
      }.width('100%').padding(16)
    }.layoutWeight(1).width('100%').edgeEffect(EdgeEffect.Spring)
  }

  @Builder
  profileSubpage() {
    Scroll() {
      Column({ space: 16 }) {
        if (this.selfMember()) {
          Column({ space: 10 }) {
            CompanionAvatar({ row: this.selfMember()!, portraitSize: 72, load: this.load })
            if (this.hasChoice('avatar')) {
              Button($r('app.string.group_change_avatar'), { type: ButtonType.Capsule })
                .id('group-my-avatar-btn')
                .fontSize(14 * this.uiScale)
                .fontWeight(FontWeight.Medium)
                .fontColor($r('app.color.ink'))
                .backgroundColor($r('app.color.chip'))
                .height(38)
                .enabled(!this.busy)
                .bindMenu(this.avatarMenu())
              Text($r('app.string.group_gs_avatar_hint'))
                .fontSize(12.5 * this.uiScale)
                .fontColor($r('app.color.muted'))
                .textAlign(TextAlign.Center)
                .padding({ left: 16, right: 16 })
            }
          }.width('100%').alignItems(HorizontalAlign.Center).padding({ top: 12 })
        }

        Column({ space: 6 }) {
          Text($r('app.string.group_gs_nickname')).fontSize(13 * this.uiScale).fontWeight(FontWeight.Medium).fontColor($r('app.color.muted'))
          TextInput({ text: this.draftNickname, placeholder: this.selfMember()?.displayName || this.selfMember()?.title || '' })
            .id('group-nickname-input')
            .maxLength(40)
            .fontSize(15 * this.uiScale)
            .backgroundColor($r('app.color.panel'))
            .borderRadius(12)
            .borderWidth(0.5)
            .borderColor($r('app.color.line'))
            .onChange((v: string) => { this.draftNickname = v; })
          Text($r('app.string.group_gs_nickname_hint')).fontSize(12 * this.uiScale).fontColor($r('app.color.muted'))
        }.width('100%').alignItems(HorizontalAlign.Start)

        Row({ space: 10 }) {
          PillAction({ label: $r('app.string.cancel'), available: !this.busy, onTap: () => this.goHome() })
          PillAction({ label: $r('app.string.save'), prominent: true, available: !this.busy, onTap: () => { this.saveNickname(); } })
            .id('group-nickname-save-btn')
        }.width('100%').justifyContent(FlexAlign.End).padding({ top: 8 })
      }.width('100%').padding(16)
    }.layoutWeight(1).width('100%').edgeEffect(EdgeEffect.Spring)
  }

  @Builder
  companionSubpage() {
    Scroll() {
      Column() {
        if (this.selectedCompanion()) {
          Row({ space: 12 }) {
            CompanionAvatar({ row: this.selectedCompanion()!, portraitSize: 44, load: this.load })
            Column({ space: 2 }) {
              Text(this.selectedCompanion()!.title).fontSize(16 * this.uiScale).fontWeight(FontWeight.Medium).fontColor($r('app.color.ink'))
              Text($r('app.string.group_gs_your_teammate')).fontSize(12.5 * this.uiScale).fontColor($r('app.color.muted'))
            }.alignItems(HorizontalAlign.Start).layoutWeight(1)
          }.width('100%').padding({ left: 16, right: 16, top: 14, bottom: 8 })

          this.sectionLabel($r('app.string.group_gs_access_question'))
          Column() {
            ForEach(['none', 'chat', 'tools'], (level: string, idx: number) => {
              Column() {
                if (idx > 0) {
                  Divider().color($r('app.color.line')).strokeWidth(0.5).margin({ left: 14, right: 14 })
                }
                Button({ type: ButtonType.Normal }) {
                  Row({ space: 10 }) {
                    Text(this.accessTitle(level))
                      .fontSize(15 * this.uiScale)
                      .fontWeight(FontWeight.Medium)
                      .fontColor($r('app.color.ink'))
                      .layoutWeight(1)
                    if ((this.selectedCompanion()!.guestAccess || 'chat') === level) {
                      SymbolGlyph($r('sys.symbol.checkmark')).fontSize(16).fontColor([$r('app.color.ink')])
                    }
                  }.width('100%').padding({ left: 14, right: 14 })
                }
                  .id('group-bot-access-' + level)
                  .width('100%')
                  .constraintSize({ minHeight: 50 })
                  .backgroundColor(Color.Transparent)
                  .enabled(!this.busy)
                  .onClick(() => {
                    const current = this.selectedCompanion()?.guestAccess || 'chat';
                    if (current === level) return;
                    if (level === 'tools') {
                      this.showConfirm(
                        $r('app.string.group_gs_access_tools_confirm_title'),
                        $r('app.string.group_gs_access_tools_hint'),
                        $r('app.string.group_gs_access_tools_confirm'),
                        () => { this.change('botAccess', this.companionId, 'tools'); },
                      );
                    } else {
                      this.change('botAccess', this.companionId, level);
                    }
                  })
              }
            }, (level: string) => level)
          }
            .backgroundColor($r('app.color.panel'))
            .borderRadius(14).borderWidth(0.5).borderColor($r('app.color.line')).clip(true)
            .margin({ left: 16, right: 16 })
          this.footerHint(this.accessHint(this.selectedCompanion()!.guestAccess || 'chat'))

          Column() {
            this.actionRow(
              $r('app.string.group_gs_remove_own_bot'),
              '',
              false,
              true,
              () => {
                const name = this.selectedCompanion()?.title || '';
                this.showConfirm(
                  name,
                  $r('app.string.group_gs_remove_own_bot_hint'),
                  $r('app.string.group_gs_remove_own_bot'),
                  async () => {
                    const ok = await this.change('removeOwnBot', this.companionId);
                    if (ok) this.goHome();
                  },
                );
              },
              'group-remove-own-bot-btn',
            )
          }
            .backgroundColor($r('app.color.panel'))
            .borderRadius(14).borderWidth(0.5).borderColor($r('app.color.line')).clip(true)
            .margin({ left: 16, right: 16, top: 18 })
          this.footerHint($r('app.string.group_gs_remove_own_bot_hint'))
        }
        Blank().height(28)
      }.width('100%')
    }.layoutWeight(1).width('100%').edgeEffect(EdgeEffect.Spring)
  }

  @Builder
  inviteBotsSubpage() {
    Column() {
      Search({ value: this.botQuery, placeholder: $r('app.string.group_gs_search_bots') })
        .id('group-invite-bots-search')
        .height(40)
        .textFont({ size: 15 * this.uiScale })
        .placeholderFont({ size: 15 * this.uiScale })
        .cancelButton({ style: CancelButtonStyle.INPUT })
        .margin({ left: 16, right: 16, top: 12, bottom: 8 })
        .onChange((v: string) => { this.botQuery = v; })
      if (!this.filteredInvitees().length) {
        Text($r('app.string.group_invite_none'))
          .fontSize(14 * this.uiScale)
          .fontColor($r('app.color.muted'))
          .width('100%')
          .textAlign(TextAlign.Center)
          .padding(24)
      } else {
        List() {
          ForEach(this.filteredInvitees(), (bot: GroupRow, idx: number) => {
            ListItem() {
              Column() {
                if (idx > 0) {
                  Divider().color($r('app.color.line')).strokeWidth(0.5).margin({ left: 14, right: 14 })
                }
                Button({ type: ButtonType.Normal }) {
                  Row({ space: 10 }) {
                    Text(bot.title)
                      .fontSize(15 * this.uiScale)
                      .fontWeight(FontWeight.Medium)
                      .fontColor($r('app.color.ink'))
                      .layoutWeight(1)
                      .maxLines(1)
                      .textOverflow({ overflow: TextOverflow.Ellipsis })
                    SymbolGlyph($r('sys.symbol.plus')).fontSize(16).fontColor([$r('app.color.ink')])
                  }.width('100%').padding({ left: 16, right: 16 })
                }
                  .id('group-invite-bot-' + bot.id)
                  .width('100%').constraintSize({ minHeight: 52 })
                  .backgroundColor($r('app.color.panel'))
                  .enabled(!this.busy)
                  .onClick(async () => {
                    const ok = await this.change('invite', bot.id, '', $r('app.string.group_gs_invite_added'));
                    if (ok) this.goHome();
                  })
              }
            }
          }, (bot: GroupRow) => bot.id)
        }
          .layoutWeight(1)
          .width('100%')
          .padding({ left: 16, right: 16 })
          .edgeEffect(EdgeEffect.Spring)
      }
    }.layoutWeight(1).width('100%')
  }

  @Builder
  mentionsSubpage() {
    Column() {
      if (this.mentionsLoading && !this.mentions.length) {
        Row() { LoadingProgress().width(28).height(28).color($r('app.color.muted')) }
          .width('100%').justifyContent(FlexAlign.Center).padding(28)
      } else if (!this.mentions.length) {
        Text($r('app.string.group_gs_mentions_empty'))
          .fontSize(14 * this.uiScale)
          .fontColor($r('app.color.muted'))
          .width('100%')
          .textAlign(TextAlign.Center)
          .padding(28)
      } else {
        List({ space: 8 }) {
          ForEach(this.mentions, (item: GroupMentionItem) => {
            ListItem() {
              Button({ type: ButtonType.Normal }) {
                Column({ space: 4 }) {
                  Row({ space: 6 }) {
                    Text(item.authorName)
                      .fontSize(13.5 * this.uiScale)
                      .fontWeight(FontWeight.Medium)
                      .fontColor($r('app.color.ink'))
                      .maxLines(1)
                      .layoutWeight(1)
                    Text(item.threadRootId ? $r('app.string.group_topics') : $r('app.string.group_gs_mentions_main'))
                      .fontSize(11.5 * this.uiScale)
                      .fontColor($r('app.color.muted'))
                      .padding({ left: 6, right: 6, top: 2, bottom: 2 })
                      .backgroundColor($r('app.color.chip'))
                      .borderRadius(6)
                    if (item.answered) {
                      Text($r('app.string.group_gs_mentions_answered'))
                        .fontSize(11.5 * this.uiScale)
                        .fontColor($r('app.color.muted'))
                    }
                  }.width('100%')
                  Text(item.text || '…')
                    .fontSize(14 * this.uiScale)
                    .lineHeight(20 * this.uiScale)
                    .fontColor($r('app.color.ink'))
                    .maxLines(3)
                    .textOverflow({ overflow: TextOverflow.Ellipsis })
                    .width('100%')
                }.width('100%').padding(12).alignItems(HorizontalAlign.Start)
              }
                .width('100%')
                .backgroundColor($r('app.color.panel'))
                .borderRadius(12)
                .borderWidth(0.5)
                .borderColor($r('app.color.line'))
                .onClick(() => {
                  if (item.threadRootId) this.openTopic(item.threadRootId);
                })
            }
          }, (item: GroupMentionItem) => item.messageId)
          if (this.mentionsHasMore) {
            ListItem() {
              Row() {
                PillAction({ label: $r('app.string.older'), available: !this.mentionsLoading, onTap: () => { this.loadMentions(true); } })
              }.width('100%').justifyContent(FlexAlign.Center).padding(10)
            }
          }
        }.layoutWeight(1).width('100%').padding({ left: 16, right: 16, top: 10, bottom: 10 }).edgeEffect(EdgeEffect.Spring)

        Row() {
          PillAction({ label: $r('app.string.group_gs_mentions_mark_all'), available: !this.busy, onTap: () => { this.markAllMentionsRead(); } })
        }.width('100%').justifyContent(FlexAlign.Center).padding({ bottom: 16, top: 6 })
      }
    }.layoutWeight(1).width('100%')
  }

  build() {
    NavDestination() {
      Column() {
        if (this.problem) {
          Text(this.problem)
            .fontSize(13.5 * this.uiScale)
            .fontColor($r('app.color.danger'))
            .width('100%')
            .padding({ left: 16, right: 16, top: 8, bottom: 4 })
        }
        if (!this.profile) {
          Row() {
            if (this.loading) { LoadingProgress().width(32).height(32).color($r('app.color.muted')) }
            else { PillAction({ label: $r('app.string.group_profile_retry'), onTap: this.retry }) }
          }.width('100%').justifyContent(FlexAlign.Center).padding(24)
        } else if (this.subpage === 'manage') {
          this.manageSubpage()
        } else if (this.subpage === 'edit') {
          this.editSubpage()
        } else if (this.subpage === 'profile') {
          this.profileSubpage()
        } else if (this.subpage === 'companion') {
          this.companionSubpage()
        } else if (this.subpage === 'inviteBots') {
          this.inviteBotsSubpage()
        } else if (this.subpage === 'mentions') {
          this.mentionsSubpage()
        } else {
          List() {
            ListItem() { this.heroHeader() }
            if (this.inviteLink) {
              ListItem() { this.inviteLinkBanner() }
            }
            ListItem() { this.segmentedTabs() }
            if (this.tab === 'settings') {
              ListItem() {
                if (this.isServerBacked()) {
                  this.serverSettingsTab()
                } else {
                  this.hostSettingsTab()
                }
              }
            } else {
              ListItem() {
                Search({ value: this.query, placeholder: $r('app.string.group_member_search') })
                  .id('group-member-search')
                  .textFont({ size: 15 * this.uiScale })
                  .placeholderFont({ size: 15 * this.uiScale })
                  .height(40)
                  .cancelButton({ style: CancelButtonStyle.INPUT })
                  .margin({ left: 16, right: 16, top: 4, bottom: 8 })
                  .onChange((value: string) => { this.query = value; })
              }
              if (this.query && this.matchCount === 0) {
                ListItem() {
                  Text($r('app.string.group_no_matches'))
                    .id('group-no-matches')
                    .fontSize(14.5 * this.uiScale)
                    .fontColor($r('app.color.muted'))
                    .width('100%')
                    .textAlign(TextAlign.Center)
                    .padding(24)
                }
              } else {
                LazyForEach(this.source, (member: GroupMember) => {
                  ListItem() {
                    Column() {
                      this.memberRow(member)
                      Divider().color($r('app.color.line')).strokeWidth(0.5).margin({ left: 66, right: 16 })
                    }
                  }
                }, (member: GroupMember) => JSON.stringify([companionPortraitKey(member), member.role, member.guestAccess || '', member.status || '']))
              }
            }
          }
            .id('group-profile-list')
            .width('100%')
            .layoutWeight(1)
            .cachedCount(6)
            .edgeEffect(EdgeEffect.Spring)
            .scrollBar(BarState.Auto)
        }
      }
        .width('100%')
        .height('100%')
        .backgroundColor($r('app.color.canvas'))
    }
      .title(this.navTitleString(), titleTypography(this.uiScale, $r('app.color.canvas')))
      .onBackPressed(() => this.handleBack())
  }
}
