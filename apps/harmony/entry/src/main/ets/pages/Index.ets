import { AfterEditorLayout } from './AfterEditorLayout';
import { BuddyCreate } from './BuddyCreate';
import { clearGlyphFilterCache, MessageActionGlyph, resolveGlyphColorFilter } from './CompanionMessageActions';
import { titleTypography } from './titleTypography';
import { curves, window, LengthMetrics, KeyboardAvoidMode as WindowKeyboardAvoidMode } from '@kit.ArkUI';
import { deviceInfo } from '@kit.BasicServicesKit';
import { PreparedAsset } from '../services/imageAnnotation';
import { AttachmentPreviewPage, PreviewBack } from './AttachmentPreviewPage';
import { AttachmentSizes, fileVisual, galleryItems, prefersInline, resolvedAttachment } from '../services/messageAttachments';
import { common } from '@kit.AbilityKit';
import { followSystemLanguage, refreshBubble } from '../services/interfacePreferences';
import { installInputs } from '../services/nativeEntry';
import { ModelBrandIcon } from './ModelBrandIcon';
import { PickerBrand } from '../services/modelBrand';
import { ModelPickerRow, ModelSettingsPanel } from './ModelPickerRow';
import { selectedModel } from '../services/modelPicker';
import { filterUnifiedOptions } from '../services/unifiedModelPicker';
import { ModelSettings, ModelParameterChange, UnifiedPickerFilter, UnifiedPickerSubTab, UnifiedPickerSnapshot } from '../services/workspace';
import { AccountSwitcher } from './AccountSwitcher';
import { HomeManagementPage } from './HomeManagementPage';
import { HomeConnectionAvatar, HomeDrawerMenu } from './HomeDrawerMenu';
import { HomeConnectionNotice } from './HomeConnectionNotice';
import { homeConnectionNotice, HomeNoticeView } from '../services/homeConnection';
import { HomeNetwork } from '../services/homeNetwork';
import { ModelQuotaInfo, managementText } from '../services/homeManagement';
import { HomeDrawerFrame } from './HomeDrawerFrame';
import { DrawerInsets, homeDrawerInsets } from './homeDrawerInsets';
import { isAccountPanel, isPagePanel, panelAfterNotification, sharePickerAfterUpdate } from './navigationPanels';
import { SharedGuestPage } from './SharedGuestPage';
import { GroupProfileBack, GroupProfilePage } from './GroupProfilePage';
import { GroupTopicsSheet } from './GroupTopicsSheet';
import { MakerMemoryEntrySheet } from './MakerMemoryEntrySheet';
import { PrStatusCapsule } from './PrStatusCapsule';
import { CompanionAvatar, clearAvatarUriCache, companionPortraitKey } from './CompanionAvatar';
import { clearFormulaHtmlCache } from './AnswerFormula';
import { RoomConversation } from './RoomConversation';
import { sharePixels } from './ShareMessage';
import { MessageFooter } from './MessageFooter';
import { LoginBrand } from './LoginBrand';
import { StartupSplash } from './StartupSplash';
import { hasHydratedHomeContent, resolveHomeReleaseDelayMs, STARTUP_EASING, STARTUP_TIMING } from '../services/startupTransition';
import { DeviceNamePage } from './DeviceNamePage';
import { SettingsPage } from './SettingsPage';
import { homeDirectoryState, HomeDirectoryState, homeTaskSwipe, HomeTaskSwipe, homeTaskAccessible, homeTaskKey,
  groupHomeRows, buddySidebarTime, HomeDisplay, HostProjectOrder, ResolvedProjectOrder, readHomeDisplay, matchesHomeDisplay, sortHomeRows, resolveHomeProjectOrder, orderHomeGroups, inboxGroups, HomeGroup, matchingCompanions, formatDeviceLabel, automationPreviewText, automationViewAllText, collapseAutomationChildren } from '../services/homeList';
import { clearMarkdownCaches, messageFileTarget, parseSessionLinkTarget } from '../services/taskModel';
import { absFileMediaUrl, isBinaryFilePath } from '../services/taskTools';
import { TaskActionPanel } from './TaskActionPanel';
import { TaskSnoozeSheet, PiSessionTreePanel, TaskInfoPanel, RewindPreviewPanel, TaskQuestionsPanel, QuestionNavItem } from './TaskMenuSubsheets';
import { TaskPluginsSheet } from './PluginSubsheets';
import { CompanionProfileSheet, CompanionImportSheet, VoiceCallSettingsSheet, VoiceCallTranscriptSheet } from './CompanionSubsheets';
import { CompanionGlanceSheet } from './CompanionGlanceSheet';
import { ProjectEditor, TaskActions, SessionUsage, TaskOption, ModeChoices, RewindImpact, PrMenuLink, QueuedRow } from '../services/taskActions';
import { InlineQueueBanner, QueuedMessageBubble, SendingMessageBubble } from './QueuedMessageBubble';
import { TaskUsageCard } from './TaskUsageCard';
import { pasteboard } from '@kit.BasicServicesKit';
import { TaskFileEntry, WorktreeChoice } from '../services/workspace';
import { TaskFilesPage } from './TaskFilesPage';
import { TaskDesktopPage } from './TaskDesktopPage';
import { DirectoryItem, DirectorySource } from './DirectorySource';
import { TaskTerminalPage } from './TaskTerminalPage';
import { HistoryReplaceMode, HistoryRowEntry, ObservableHistorySource } from './HistorySource';
import { TaskHistoryRow } from './TaskHistoryRow';
import { MessageScrollPosition } from './MessageScroll';
import { HistoryMessage, InteractionPanel, TaskErrorCard, WorkElapsed } from './TaskContent';
import { TaskQuestionForm } from './TaskQuestionForm';
import { COMPOSER_BORDER_WIDTH, COMPOSER_BUTTON_SIZE, COMPOSER_TRAILING_INSET, ComposerButton, ComposerModelButton, permissionIcon, permissionLabel } from './ComposerControls';
import { ChatLoadingSkeleton, DisclosureChevron, JUMP_SIZE, JumpToBottomButton, ChoiceRow, DirectoryRow, IconAction, PillAction, OptionRow } from './Controls';
import { animateMotion, disclosureTransition, EASE_MOVE, EASE_OUT, floatingButtonTransition, hapticLight, hapticTick, HIGH_REFRESH_RATE, isMotionReduced, MOTION_BASE_MS, MOTION_DISCLOSURE_MS, MOTION_FAST_MS, motionParam, refreshMotionReduced, topBarTransition } from './Motion';
import { AutomationGroup, Row as Item, RowTag, FollowUpAnswer, PreferenceOption, Workspace, Companion, CreationHost, ViewState, PendingUpload, Attachment, MediaInfo, Card, FolderList, SendingRow, MemoryReceiptItem, HiddenGroupItem } from '../services/workspace';

const PRIVACY_URL = 'https://cindy.cn/privacy';
const TERMS_URL = 'https://cindy.cn/terms';

interface CodedError extends Error {
  code?: string;
}

interface HistoryScrollAnchor {
  id: string;
  oldListIdx: number;
  newListIdx: number;
  savedY: number;
  taskId: string;
}

interface DirectoryEntry {
  key: string;
  kind: 'device' | 'heading' | 'task' | 'automationChild' | 'moreGroup' | 'moreAutomation' | 'empty';
  group?: HomeGroup;
  automation?: AutomationGroup;
  task?: Item;
  swipe?: HomeTaskSwipe;
  attention?: string;
  collapsed?: boolean;
  topBorder?: boolean;
  sectionEnd?: boolean;
  hideDivider?: boolean;
  inPinned?: boolean;
}

interface DirectoryCacheEntry {
  homeIndex?: Item[];
  devices: Item[];
  relay: string;
  homeDisplayKey: string;
  hostProjectOrders?: Record<string, HostProjectOrder>;
  liveHosts?: string[];
  companions?: Companion[];
  scope: string;
  statusFilter: string;
  query: string;
  sortBy: string;
  groupProjects: boolean;
  groupDialogue: boolean;
  groupDevices: boolean;
  collapsedKey: string;
  projectList?: Item;
  minuteBucket: number;
  entries: DirectoryEntry[];
}

const INBOX_COLLAPSED = ['inbox-working', 'inbox-snoozed', 'inbox-archived'];
const DEFAULT_HOME_OPTIONS: HomeDisplay = readHomeDisplay();
const DIRECTORY_ROW_INSETS: Padding = { left: 12, right: 16 };
const AUTOMATION_CHILD_INSETS: Padding = { left: 28, right: 16 };
interface TaskRowContent { item: Item; data?: HomeDirectoryState; hideDivider?: boolean; sectionEnd?: boolean; inPinned?: boolean }
interface TaskListContent extends TaskRowContent { data: HomeDirectoryState; child: boolean; entry: DirectoryEntry }
interface HeadingContent { group: HomeGroup; attention: string; expanded?: boolean; topBorder?: boolean; sectionEnd?: boolean }
interface StatusContent { status: string; key: string }

@Entry
@Component
struct Index {
  @StorageProp('messageTypeScale') private messageScale: number = 1;
  @StorageProp('uiTypeScale') private uiScale: number = 1;
  @StorageProp('glyphThemeEpoch') private glyphThemeEpoch: number = 0;
  @State view: ViewState = { companionsCollapsed: false, showCollapsedCompanionAvatars: true, retryable: false, attachments: [], voice: '', transfer: '', pushStatus: '', pushEnabled: false,
    shareLabel: '', cards: [], activity: '', delivery: '', draft: '', linked: false, paused: false, moreTasks: false,
    hasOlder: false, running: false, ssoWaiting: false, ssoMethods: [], verification: '', accounts: [], account: '',
    relay: '', devices: [], tasks: [], messages: [], live: '', device: '', task: '', error: '' };
  private stringCache: Map<number, string> = new Map();
  @StorageProp('interfaceLocale') @Watch('localeChanged') private interfaceLocale: string = 'zh-CN';
  private localeChanged(): void { this.stringCache.clear(); this.workspace.setLocale(this.interfaceLocale); this.refreshDirectory(); }

  private cachedString(res: Resource): string {
    const cached = this.stringCache.get(res.id);
    if (cached !== undefined) return cached;
    let value = '';
    try { value = this.getUIContext().getHostContext()!.resourceManager.getStringSync(res.id); } catch { value = ''; }
    this.stringCache.set(res.id, value);
    return value;
  }

  @State loginWidth: number = 375;
  @State loginHeight: number = 740;
  @State phone: string = '';
  @State enterprise: boolean = false;
  @State org: string = '';
  @State otp: string = '';
  @State @Watch('scheduleRoutes') creating: boolean = false;
  @State taskSearchOpen: boolean = false;
  @State taskQuery: string = '';
  @State searchHit: string = '';
  @State private questionHit: string = '';
  @State private revealQuestion: number = 0;
  private questionHitTimer: number = -1;
  @State searchIds: string[] = [];
  private sessionPanel?: TaskActions;
  private previewBack: PreviewBack = new PreviewBack();
  private groupProfileBack: GroupProfileBack = new GroupProfileBack();
  private childPanel: string = '';
  private parentPanel: string = '';
  private renameGeneration: number = 0;
  private renameEdits: number = 0;
  @State private suggesting: boolean = false;
  @State private menuUsage?: SessionUsage = undefined;
  @State private menuUsageLoading: boolean = false;
  @State private menuPrs: PrMenuLink[] = [];
  @State private menuTags: TaskOption[] = [];
  @State private menuLinkCopied: boolean = false;
  @State private managementTerminalId: string = '';
  private menuCopyTimer: number = -1;
  @State private rewindImpact?: RewindImpact = undefined;
  @State private rewindRowId: string = '';
  private linkedFile?: TaskFileEntry;
  @State renaming: string = '';
  @State actionRow?: Item = undefined;
  @State private companionActionRow?: Companion = undefined;
  @State private archiveUndoHost: string = '';
  @State private archiveUndoId: string = '';
  @State private archiveUndoTitle: string = '';
  private archiveUndoTimer: number = 0;
  @State @Watch('scheduleRoutes') groupProfileKey: string = '';
  private paths: NavPathStack = new NavPathStack();
  private routesScheduled: boolean = false;
  @State private directoryData: HomeDirectoryState = homeDirectoryState(this.view);
  @State private nestedDirectory?: HomeDirectoryState = undefined;
  private directorySources = new Map<string, DirectorySource<DirectoryEntry>>();
  private directoryPage: string = 'home';
  private homeScroller = new ListScroller();
  private projectScroller = new ListScroller();
  private shareScroller = new ListScroller();
  private homeProjectEditor?: ProjectEditor;
  private listOptions(data: HomeDirectoryState = this.directoryData): HomeDisplay { return data.homeDisplay || DEFAULT_HOME_OPTIONS; }
  private settingsScroller = new Scroller();
  @State showSearch: boolean = false;
  @State @Watch('scheduleRoutes') pickingShareTarget: boolean = false;
  @State @Watch('syncHomeDerived') shareQuery: string = '';
  @State @Watch('syncHomeDerived') sortBy: string = 'recent';
  @State @Watch('syncHomeDerived') groupProjects: boolean = true;
  @State @Watch('syncHomeDerived') groupDialogue: boolean = true;
  @State @Watch('syncHomeDerived') groupDevices: boolean = true;
  private attachmentSizes: AttachmentSizes = new AttachmentSizes();
  private previewItems: MediaInfo[] = [];
  private previewIndex: number = -1;
  @State previewGeneration: number = 0;
  @State previewThumbnail: string = '';
  @State previewLoading: boolean = false;
  @State composing: boolean = false;
  @State initializing: boolean = true;
  @State private splashMounted: boolean = true;
  @State private splashPhase: string = 'splash';
  @State private splashBridgeActive: boolean = true;
  @State private splashSlowSpinner: boolean = false;
  @State private homeRevealScale: number = 1;
  @State private loginCardOpacity: number = 1;
  @State private loginCardOffsetY: number = 0;
  @State private loginSloganOpacity: number = 1;
  private splashStartedAt: number = 0;
  private splashInitDoneAt: number = -1;
  private splashReleaseTimer: number = -1;
  private splashSpinnerTimer: number = -1;
  private splashWatchdogTimer: number = -1;
  @State busy: boolean = false;
  @State notice: string = '';
  @State codeSent: boolean = false;
  @State consent: boolean = false;
  @State @Watch('scheduleRoutes') panel: string = '';
  @State private companionProfileInitialPage: string = 'home';
  private managementDesktopId: string = '';
  private importHost: string = '';
  private voiceSettingsReturn: string = '';
  @State @Watch('drawerChanged') drawerOpen: boolean = false;
  @State private logoutBusy: boolean = false;
  private drawerIntent: string = '';
  private drawerUsageHost: string = '';
  private homeNetwork: HomeNetwork = new HomeNetwork();
  @State @Watch('syncHomeDerived') query: string = '';
  @State @Watch('syncHomeDerived') companionsExpanded: boolean = false;
  @State @Watch('homeStatusChanged') statusFilter: string = 'active';
  private homeStatusChanged(): void { this.workspace.setHomeStatus(this.statusFilter); this.syncHomeDerived(); }
  @State @Watch('syncHomeDerived') scope: string = '';
  @State @Watch('syncHomeDerived') collapsed: string[] = INBOX_COLLAPSED.slice();
  @State @Watch('syncHomeDerived') expandedAutomations: string[] = [];
  @State private homeCompanions: Companion[] = [];
  @State private homeShowsBuddies: boolean = true;
  @State private homeCompanionsCollapsed: boolean = false;
  @State private homeShowCollapsedAvatars: boolean = true;
  @State private homeCanCreateBuddy: boolean = false;
  @State private homePrField: boolean = false;
  @State @Watch('scheduleRoutes') projectList: Item | undefined = undefined;
  @State @Watch('scheduleRoutes') automationList: AutomationGroup | undefined = undefined;
  @State engine: string = '';
  @State engineOptions: string[] = [];
  @State choices: PreferenceOption[] = [];
  @State private modelQuery: string = '';
  @State private modelFilter: string = 'all';
  @State private modelSubTab: string = 'all';
  @State private modelFilters: UnifiedPickerFilter[] = [];
  @State private modelSubTabs: UnifiedPickerSubTab[] = [];
  @State private modelPickerLegacy: boolean = false;
  @State private modelSearchFocused: boolean = false;
  private modelListScroller: Scroller = new Scroller();
  @State private settingsOption?: PreferenceOption = undefined;
  @State private modelSettings?: ModelSettings = undefined;
  @State private loadingModels: boolean = false;
  @State folders: FolderList = { path: '', parent: '', rows: [] };
  @State manualInputHeight?: number = undefined;
  @State measuredInputHeight: number = 48;
  @State availableHeight: number = 640;
  @State composerInset: number = 16;
  @State topInset: number = 0;
  @State bottomInset: number = 0;
  @State private drawerInsets: DrawerInsets = { left: 0, top: 0, right: 0, bottom: 0 };
  @State keyboardShown: boolean = false;
  private appWindow?: window.Window;
  private environmentListener?: number;
  private areaChanged = (event: window.AvoidAreaOptions): void => {
    if (event.type === window.AvoidAreaType.TYPE_SYSTEM || event.type === window.AvoidAreaType.TYPE_CUTOUT ||
      event.type === window.AvoidAreaType.TYPE_NAVIGATION_INDICATOR) this.windowSizeChanged();
  };
  private windowSizeChanged = (): void => {
    if (this.appWindow) this.readWindowInsets(this.appWindow);
  };
  private keyboardChanged = (height: number): void => {
    const closing = this.keyboardShown && height === 0;
    this.keyboardShown = height > 0;
    if (closing && this.inputOpen && !this.panel) this.foldComposer();
  };
  @State private historyPosition: MessageScrollPosition = new MessageScrollPosition();
  private dragStart: number = 48;
  @State pathInput: string = '';
  @State @Watch('projectChanged') project: string = '';
  @State private treeChoice?:WorktreeChoice=undefined;
  @State private useTree:boolean=false;
  @State private worktreeOnDemand:boolean=false;
  @State private sourceBranch:string='';
  private treeQuery:number=0;
  private async projectChanged():Promise<void> {
    const seq=++this.treeQuery, project=this.project,host=this.view.device;
    this.treeChoice=undefined;this.useTree=false;this.worktreeOnDemand=false;this.sourceBranch='';
    if(!project || !host) return;
    try {
      const choice=await this.workspace.worktreeChoices(project);
      if(seq===this.treeQuery && this.view.device===host && this.project===project){
        this.treeChoice=choice; this.sourceBranch=choice?.sourceBranch || '';
        if (choice && (choice.savedMode === 'on-demand' || choice.savedMode === 'immediate')) {
          const full = await this.workspace.worktreeChoices(project, true);
          if (seq === this.treeQuery && this.view.device === host && this.project === project && full) {
            this.treeChoice = full;
            this.sourceBranch = full.sourceBranch;
            this.useTree = true;
            this.worktreeOnDemand = full.savedMode === 'on-demand' && !!full.canDefer;
          }
        }
      }
    } catch {}
  }
  private async selectWorktree(on:boolean):Promise<void>{
    const seq=++this.treeQuery,host=this.view.device,project=this.project;
    if(!on){
      this.useTree=false;
      this.worktreeOnDemand=false;
      if (this.treeChoice?.baseRepo) this.workspace.saveWorktreeMode(this.treeChoice.baseRepo, 'main').catch(() => {});
      return;
    }
    const choice=await this.workspace.worktreeChoices(project,true);
    if(seq!==this.treeQuery || this.view.device!==host || project!==this.project || !choice) return;
    this.treeChoice=choice;this.sourceBranch=choice.sourceBranch;this.useTree=true;
    // PR #20706: turning worktree ON defaults to on-demand when host supports deferred creation.
    this.worktreeOnDemand = choice.canDefer === true && choice.savedMode !== 'immediate';
    this.workspace.saveWorktreeMode(choice.baseRepo, this.worktreeOnDemand ? 'on-demand' : 'immediate').catch(() => {});
  }
  private setWorktreeOnDemand(onDemand: boolean): void {
    if (!this.treeChoice?.canDefer) return;
    this.worktreeOnDemand = onDemand;
    this.workspace.saveWorktreeMode(this.treeChoice.baseRepo, onDemand ? 'on-demand' : 'immediate').catch(() => {});
  }
  @State inputOpen: boolean = false;
  @State @Watch('scheduleRoutes') selectedFile: MediaInfo | undefined = undefined;
  @State previewSource: string = '';
  @State voiceElapsed: number = 0;
  private voiceTimer: number = -1;
  @State private modes: ModeChoices = {plan:false,collab:false};
  @State private sharingRows:boolean = false;
  @State private selectedRows:string[] = [];
  @State private matches:TaskOption[] = [];
  @State private paletteText:string = '';
  @State private palettePending:boolean = false;
  @State private paletteError:boolean = false;
  private paletteTimer:number = -1;
  private paletteRevision:number = 0;
  private editor: TextAreaController = new TextAreaController();
  private selectionDraft: string | undefined = undefined;
  private selectionStart: number = 0;
  private selectionEnd: number = 0;
  private resumeTyping: boolean = false;
  private caretRevision: number = 0;
  @State resend: number = 0;
  @State cardIndex: number = 0;
  private resendTimer: number = -1;
  private historySource: ObservableHistorySource = new ObservableHistorySource();
  private scroll: Scroller = new Scroller();
  private pulledHistory: boolean = false;
  private scrollTimer: number = -1;
  private userScrolledHistory: boolean = false;
  private visibleStartIndex: number = 0;
  private visibleEndIndex: number = 0;
  private lastScrollDelta: number = 0;
  private anchorRevision: number = 0;
  private olderCooldownActive: boolean = false;
  @State private loadingOlder: boolean = false;
  @State private refreshingHome: boolean = false;
  @State private historyRevealed: boolean = true;
  @State private showHistorySkeleton: boolean = false;
  private skeletonTimer: number = -1;
  private hadVisibleSkeleton: boolean = false;
  private historyListMountCount: number = 0;
  private taskEntryHydrating: boolean = false;
  private openingConversationKey: string = '';
  private openConversationSeq: number = 0;
  @State private taskIdState: string = '';
  @State private taskLinked: boolean = false;
  @State private taskRunning: boolean = false;
  @State private taskIsCompanion: boolean = false;
  @State private taskIsSharedGuest: boolean = false;
  @State private taskHasTools: boolean = false;
  @State private taskCanEditHistory: boolean = false;
  @State private taskCanSide: boolean = false;
  @State private taskHasDirectory: boolean = false;
  @State private taskWorkdir: string = '';
  @State private taskRemoteHostId: string = '';
  @State private taskEditingMessage: string = '';
  @State private memoryTarget?: MemoryReceiptItem = undefined;
  @State private taskPrLinks: PrMenuLink[] = [];
  @State private safetySwitchPending: boolean = false;
  @State private hiddenGroupRows: HiddenGroupItem[] = [];
  @State private recentProjectPaths: string[] = [];
  @State private bottomDockHeight: number = 82;
  @State private historyViewportHeight: number = 680;
  private prLinksLoadKey: string = '';
  @State private inlineQueueEditId: string = '';
  @State private inlineQueueEditInitial: string = '';
  private inlineQueueSession?: TaskActions = undefined;
  private olderCooldownTimer: number = -1;
  private homeRefreshTimer: number = -1;
  private revealRevision: number = 0;
  private scrollPendingTask: string = '';
  private scrollPendingSmooth: boolean = false;
  private scrollRevision: number = 0;
  private lastTaskTitle: ResourceStr = '';
  private lastTaskCompanion?: Companion = undefined;
  @State private activeCloudCompanion?: Companion = undefined;
  private lastCloudRows: Item[] = [];
  private lastCloudThread: string = '';
  private directoryCache: Map<string, DirectoryCacheEntry> = new Map();
  private tagTintCache: Map<string, ResourceColor> = new Map();

  private directoryFor(page: string): HomeDirectoryState {
    return page === 'home' ? this.directoryData : this.nestedDirectory || this.directoryData;
  }

  private directorySource(page: string): DirectorySource<DirectoryEntry> {
    let source = this.directorySources.get(page);
    if (!source) {
      source = new DirectorySource<DirectoryEntry>();
      this.directorySources.set(page, source);
    }
    return source;
  }

  private refreshDirectory(): void {
    const page = this.directoryPage;
    if (!this.pageVisible || this.routesScheduled || !['home', 'project', 'automation', 'share'].includes(page)) return;
    const entries = this.view.account ? this.directoryEntries(page) : [];
    const withPr = this.listOptions(this.directoryFor(page)).fields.includes('pr');
    this.directorySource(page).replace(entries, (entry: DirectoryEntry) => this.directoryKey(entry, withPr, page));
  }

  private updateDirectory(state: ViewState, refresh: boolean = false): void {
    const home = this.directoryPage === 'home';
    const next = homeDirectoryState(state, this.directoryData, this.pageVisible && home);
    if (next !== this.directoryData) {
      if (next.account !== this.directoryData.account) {
        this.directorySources.forEach((source: DirectorySource<DirectoryEntry>) => source.clear());
      }
      this.directoryData = next;
      refresh = true;
    }
    if (this.pageVisible && ['project', 'automation', 'share'].includes(this.directoryPage)) {
      const nested = homeDirectoryState(state, this.nestedDirectory || next);
      if (nested !== this.nestedDirectory) {
        this.nestedDirectory = nested;
        refresh = true;
      }
    } else if (this.nestedDirectory && (home || this.nestedDirectory.account !== state.account)) {
      this.nestedDirectory = undefined;
    }
    if (refresh) this.syncHomeDerived();
  }

  private workspace: Workspace = new Workspace((state: ViewState) => {
    const switched = state.task !== this.view.task;
    const notification = !!state.notificationRevision && state.notificationRevision !== this.view.notificationRevision;
    if (notification) {
      if (this.panel === 'manage-desktop' || this.panel === 'home-desktop') this.managementDesktopId = '';
      if (this.panel === 'manage-terminal') this.managementTerminalId = '';
      if (this.panel === 'task-files') this.linkedFile = undefined;
      this.panel = panelAfterNotification(this.panel);
      this.drawerIntent = ''; this.drawerOpen = false; this.groupProfileKey = '';
      this.closePreview();
    }
    const searchChanged = state.messages !== this.view.messages;
    if (switched || state.device !== this.view.device || state.account !== this.view.account) {
      this.endSearch(); this.questionHit = ''; clearTimeout(this.questionHitTimer);
    }
    const previousTail = this.view.messages[this.view.messages.length - 1];
    const nextTail = state.messages[state.messages.length - 1];
    const tailChanged = previousTail?.id !== nextTail?.id;
    const tailContentChanged = !tailChanged && !!previousTail && !!nextTail &&
      (previousTail.title !== nextTail.title || previousTail.messageText !== nextTail.messageText);
    const queueChanged = state.queue !== this.view.queue || state.sendingMessage !== this.view.sendingMessage ||
      state.paused !== this.view.paused || state.steerUnsupported !== this.view.steerUnsupported ||
      state.taskError !== this.view.taskError;
    const changed = tailChanged || tailContentChanged || state.messages.length !== this.view.messages.length || state.live !== this.view.live || queueChanged;
    if (state.account !== this.view.account) {
      this.attachmentSizes = new AttachmentSizes(); this.companionsExpanded = false; this.scope = ''; this.query = ''; this.showSearch = false; this.shareQuery = ''; this.sortBy = 'recent'; this.groupProjects = true; this.groupDialogue = true; this.groupDevices = true; this.collapsed = INBOX_COLLAPSED.slice(); this.expandedAutomations = []; this.projectList = undefined; this.automationList = undefined; this.statusFilter = 'active';
      this.activeCloudCompanion = undefined; this.lastCloudRows = []; this.lastCloudThread = '';
      this.lastTaskTitle = ''; this.lastTaskCompanion = undefined;
    }
    const picking = sharePickerAfterUpdate(this.view, state, this.pickingShareTarget);
    if (picking !== this.pickingShareTarget) this.pickingShareTarget = picking;
    if (state.shareVersion !== this.view.shareVersion && state.shareLabel) {
      this.projectList = undefined; this.automationList = undefined; this.shareQuery = ''; this.panel = ''; this.drawerIntent = ''; this.drawerOpen = false;
      this.closePreview();
    } else if (!state.shareLabel) { this.shareQuery = ''; }
    if (this.projectList && this.projectList.host && !state.devices.some((host: Item) => host.id === this.projectList?.host)) this.projectList = undefined;
    if (this.automationList && !state.devices.some((host: Item) => host.id === this.automationList?.host)) this.automationList = undefined;
    if (this.scope && !state.devices.some((d: Item) => d.id === this.scope)) { this.scope = ''; }
    if (!switched && state.task && tailChanged) this.historyPosition.observeTail(previousTail, state.messages);
    if (switched && !state.task && state.account === this.view.account) {
      this.lastTaskTitle = this.headerTitle();
      this.lastTaskCompanion = this.view.taskCompanion;
    } else {
      if (state.task) { this.lastTaskCompanion = state.taskCompanion; }
      const scrollAnchor = !switched ? this.captureHistoryAnchor(state, tailChanged) : undefined;
      const replaceMode: HistoryReplaceMode = this.historySource.replace(state.messages);
      if (scrollAnchor && (replaceMode === 'reload' || scrollAnchor.newListIdx !== scrollAnchor.oldListIdx ||
        this.hasTopHistoryItem() !== (state.hasOlder && state.linked && (state.messages.length > 0 || this.loadingOlder)))) {
        this.restoreHistoryAnchor(scrollAnchor);
      }
    }
    if (state.cloudCompanion) {
      this.activeCloudCompanion = state.cloudCompanion;
      this.lastCloudRows = state.cloudMessages || [];
      this.lastCloudThread = state.cloudThread || '';
    }
    if (state.device !== this.view.device || switched) this.creating = false;
    if (switched || state.device !== this.view.device || state.account !== this.view.account) {
      const keepAccountPage = !!state.account && state.account === this.view.account && isAccountPanel(this.panel);
      this.taskQuery = ''; this.searchHit = ''; this.searchIds = []; this.linkedFile = undefined;
      this.sessionPanel = undefined; this.menuUsage = undefined; this.childPanel = ''; this.parentPanel = '';
      this.clearInlineQueueEdit(true);
      this.settingsOption = undefined; this.modelSettings = undefined;
      this.dismissPalette(); this.sharingRows = false; this.selectedRows = [];
      this.renameGeneration++; this.suggesting = false;
      this.drawerIntent = ''; this.drawerOpen = false;
      if (!keepAccountPage) this.panel = '';
      this.closePreview(); this.inputOpen = false; this.manualInputHeight = undefined; this.actionRow = undefined; this.companionActionRow = undefined; this.dismissArchiveUndo(); this.cardIndex = 0; this.historyPosition.reset(); this.engine = ''; this.engineOptions = []; this.choices = [];
      this.folders = { path: '', parent: '', rows: [] }; this.project = ''; this.renaming = '';
      this.resetEditorSelection();
    }
    const transientReconnecting = !!state.reconnecting && state.displayedLinkNotice !== 'offline';
    if ((this.panel === 'manage-desktop' || this.panel === 'home-desktop') && (state.account !== this.view.account || !state.devices.some((d:Item)=>d.id===this.managementDesktopId && !d.offline) || (state.relay !== 'online' && !transientReconnecting))) this.closePanel();
    if (this.panel === 'manage-terminal' && (state.account !== this.view.account || !state.devices.some((d:Item)=>d.id===this.managementTerminalId && !d.offline) || (state.relay !== 'online' && !transientReconnecting))) this.closePanel();
    if (!state.linked && !transientReconnecting && ['task-desktop', 'task-terminal'].includes(this.panel)) this.panel = '';
    if (this.selectedFile && !this.selectedFile.messageId && this.previewItems.length && this.view.pendingUploads?.length) {
      const prev = this.selectedFile;
      const items: MediaInfo[] = [];
      let selected: MediaInfo | undefined = undefined;
      for (const item of this.previewItems) {
        const pending = this.view.pendingUploads.find((p: PendingUpload) => p.id === item.id);
        let next: MediaInfo | undefined = item;
        if (pending && !state.pendingUploads?.some((p: PendingUpload) => p.id === pending.id)) {
          next = state.attachments.find((a: Attachment) => this.workspace.localPreview(a.id) === pending.previewUri);
        }
        if (next) { items.push(next); if (item.id === prev.id) selected = next; }
      }
      if (this.previewIndex >= 0) {
        if (selected) {
          this.previewItems = items; this.previewIndex = items.indexOf(selected);
          if (selected.id !== prev.id) this.selectedFile = selected;
        } else this.closePreview();
      }
    }
    if (this.view.cloudCompanion && (state.cloudCompanion?.key !== this.view.cloudCompanion.key || state.cloudThread !== this.view.cloudThread)) this.closePreview();
    if (this.cardIndex >= state.cards.length) this.cardIndex = 0;
    if (state.paused && !this.view.paused) this.inputOpen = true;
    if (this.inlineQueueEditId && !state.queue?.some((r: QueuedRow) => r.id === this.inlineQueueEditId)) {
      this.clearInlineQueueEdit(true);
    }
    if (state.voice !== this.view.voice) {
      clearInterval(this.voiceTimer);
      this.voiceElapsed = 0;
      if (state.voice === '录音中') {
        const started = Date.now();
        this.voiceTimer = setInterval(() => { this.voiceElapsed = Math.floor((Date.now() - started) / 1000); }, 1000);
      }
    }
    const appearanceChanged = !!state.account !== !!this.view.account;
    const voiceEnded = !!this.view.voice && !state.voice;
    const caretChanged = state.voiceCaret !== this.view.voiceCaret || state.voicePreview !== this.view.voicePreview;
    if (!state.draft && this.view.draft) this.manualInputHeight = undefined;
    const routeChanged = notification || state.cloudCompanion?.key !== this.view.cloudCompanion?.key || switched || state.account !== this.view.account || state.shareLabel !== this.view.shareLabel;
    if (this.groupProfileKey && (this.groupProfileKey !== state.cloudCompanion?.key || state.account !== this.view.account)) this.groupProfileKey = '';
    const refreshModel = this.expanded() && (state.model !== this.view.model || state.provider !== this.view.provider || state.agent !== this.view.agent || (!this.view.linked && state.linked));
    if (this.sharingRows && this.selectedRows.length) {
      const visible = new Set(state.messages.filter((r:Item) => this.shareable(r)).map((r:Item) => r.id));
      const kept = this.selectedRows.filter((id:string) => visible.has(id));
      if (kept.length !== this.selectedRows.length) this.selectedRows = kept;
    }
    if ((!state.linked && !transientReconnecting) || (this.paletteText && state.draft !== this.paletteText)) this.dismissPalette();
    const incoming=!!state.account && !!this.workspace.invitation && (!this.view.account || this.view.invitationRevision!==state.invitationRevision);
    const nextLinked = !!state.linked || transientReconnecting;
    const prevTaskRunning = this.taskRunning;
    const nextRunning = !!state.running;
    const nextIsComp = !!(state.taskCompanion || this.lastTaskCompanion);
    const nextSharedGuest = this.workspace.isSharedGuest();
    const nextTools = !!state.taskTools;
    const nextCanEdit = !!state.canEditHistory;
    const nextCanSide = !state.sideParent && !!state.sideAvailable;
    const nextHasDir = !!state.taskDirectory;
    const nextWorkdir = state.taskWorkdir || state.taskDirectory || '';
    const nextRemoteHostId = state.taskRemoteHostId || '';
    const nextEditing = state.editingMessage || '';
    if (this.taskIdState !== state.task) this.taskIdState = state.task;
    if (this.taskLinked !== nextLinked) this.taskLinked = nextLinked;
    if (this.taskRunning !== nextRunning) this.taskRunning = nextRunning;
    if (this.taskIsCompanion !== nextIsComp) this.taskIsCompanion = nextIsComp;
    if (this.taskIsSharedGuest !== nextSharedGuest) this.taskIsSharedGuest = nextSharedGuest;
    if (this.taskHasTools !== nextTools) this.taskHasTools = nextTools;
    if (this.taskCanEditHistory !== nextCanEdit) this.taskCanEditHistory = nextCanEdit;
    if (this.taskCanSide !== nextCanSide) this.taskCanSide = nextCanSide;
    if (this.taskHasDirectory !== nextHasDir) this.taskHasDirectory = nextHasDir;
    if (this.taskWorkdir !== nextWorkdir) this.taskWorkdir = nextWorkdir;
    if (this.taskRemoteHostId !== nextRemoteHostId) this.taskRemoteHostId = nextRemoteHostId;
    if (this.taskEditingMessage !== nextEditing) this.taskEditingMessage = nextEditing;
    if (switched || nextRunning) this.safetySwitchPending = false;
    const prevHasTopItem = this.hasTopHistoryItem();
    if (switched) {
      this.revealRevision++;
      this.hadVisibleSkeleton = false;
      this.taskEntryHydrating = !!state.task && !state.taskHydrated;
      this.historyRevealed = !state.task || (state.messages.length === 0 && !state.loadingHistory);
    }
    const settlingEntry = this.taskEntryHydrating || (!!state.task && !state.taskHydrated);
    if (state.taskHydrated) this.taskEntryHydrating = false;
    this.syncHistorySkeleton(state);
    this.view = state;
    if (!state.task || !state.taskTools || !state.linked || nextSharedGuest) {
      if (this.taskPrLinks.length) this.taskPrLinks = [];
      this.prLinksLoadKey = '';
    } else {
      const prKey = state.device + ':' + state.task;
      if (prKey !== this.prLinksLoadKey || (prevTaskRunning && !nextRunning)) {
        this.prLinksLoadKey = prKey;
        this.refreshTaskPrLinks(state.device, state.task);
      }
    }
    if (!this.historyRevealed && state.task && (state.messages.length > 0 || !state.loadingHistory)) {
      this.scheduleHistoryReveal(state.task);
    }
    if(incoming) this.panel='shared-guest';
    if (searchChanged && this.taskSearchOpen && this.taskQuery.trim()) {
      const ids = this.workspace.searchTask(this.taskQuery);
      this.searchIds = ids; if (!ids.includes(this.searchHit)) this.searchHit = ids[0] || '';
    }
    if (refreshModel) this.workspace.loadComposerModel();
    if (routeChanged) this.scheduleRoutes();
    else if (!this.routesScheduled) this.updateDirectory(this.view);
    if (!switched && state.voiceCaret !== undefined && (caretChanged || voiceEnded)) {
      const caret = state.voiceCaret;
      const focus = voiceEnded && this.resumeTyping;
      if (voiceEnded) {
        this.resumeTyping = false;
        this.selectionDraft = state.draft; this.selectionStart = caret; this.selectionEnd = caret;
        if (focus || (state.draft && !this.busy)) this.inputOpen = true;
      }
      const revision = ++this.caretRevision;
      this.getUIContext().postFrameCallback(new AfterEditorLayout(() => {
        if (revision !== this.caretRevision || this.view.task !== state.task || this.view.device !== state.device || this.view.voiceCaret !== caret ||
          this.view.voice !== state.voice || this.view.draft !== state.draft || this.view.cards.length || this.selectedFile || this.panel) return;
        if (focus) this.getUIContext().getFocusController().requestFocus(this.creating ? 'first-message' : 'composer');
        this.editor.caretPosition(caret);
      }));
    } else if (voiceEnded) { this.resumeTyping = false; }
    if (appearanceChanged) { this.updateBars(); this.syncHomeNetwork(); }
    if (this.splashMounted && !this.initializing) {
      if (this.splashPhase === 'splash' && state.account) {
        this.maybeScheduleHomeSplashRelease();
      } else if (this.splashPhase === 'handoff-login' && state.account) {
        this.finishStartupSplash();
      }
    }
    if (switched) {
      this.pulledHistory = false;
      this.olderCooldownActive = false;
      this.userScrolledHistory = false;
      this.visibleStartIndex = 0;
      this.visibleEndIndex = 0;
      this.lastScrollDelta = 0;
      this.anchorRevision++;
      this.loadingOlder = false;
      clearTimeout(this.olderCooldownTimer);
      this.composing = false;
    }
    const topItemChanged = !switched && !!state.task && this.hasTopHistoryItem() !== prevHasTopItem;
    if (state.task && this.historyPosition.following && this.historyRevealed && (changed || switched || topItemChanged)) {
      const smooth = !switched && !settlingEntry && tailChanged && !!previousTail;
      this.scheduleHistoryScroll(state.task, smooth, switched || settlingEntry || topItemChanged);
    }
  }, true, { streamCoalesceMs: 50 });

  private syncHomeDerived(): void {
    const data = this.directoryData;
    const pr = this.listOptions(data).fields.includes('pr');
    if (this.homePrField !== pr) this.homePrField = pr;
    this.refreshDirectory();
    const buddies = this.matchingCompanions();
    this.homeCompanions = buddies;
    const showBuddies = this.showsBuddies();
    if (this.homeShowsBuddies !== showBuddies) this.homeShowsBuddies = showBuddies;
    const collapsed = !!data.companionsCollapsed;
    if (this.homeCompanionsCollapsed !== collapsed) this.homeCompanionsCollapsed = collapsed;
    const showAvatars = data.showCollapsedCompanionAvatars !== false;
    if (this.homeShowCollapsedAvatars !== showAvatars) this.homeShowCollapsedAvatars = showAvatars;
    const canCreate = this.canCreateBuddy();
    if (this.homeCanCreateBuddy !== canCreate) this.homeCanCreateBuddy = canCreate;
  }

  private releaseTransientCaches(): void {
    clearMarkdownCaches();
    clearFormulaHtmlCache();
    clearAvatarUriCache();
    this.tagTintCache.clear();
    clearGlyphFilterCache();
    this.directoryCache.clear();
  }

  private scrollPendingJump: boolean = false;

  private syncHistorySkeleton(state: ViewState): void {
    const wantsSkeleton = !!state.task && !!state.loadingHistory && state.messages.length === 0;
    if (!wantsSkeleton) {
      clearTimeout(this.skeletonTimer);
      this.skeletonTimer = -1;
      if (this.showHistorySkeleton) this.showHistorySkeleton = false;
      return;
    }
    if (this.showHistorySkeleton || this.skeletonTimer !== -1) return;
    const targetTask = state.task;
    this.skeletonTimer = setTimeout(() => {
      this.skeletonTimer = -1;
      if (this.view.task === targetTask && this.view.loadingHistory && this.view.messages.length === 0) {
        this.hadVisibleSkeleton = true;
        this.showHistorySkeleton = true;
      }
    }, 140);
  }

  private initialTaskIndex(): number {
    const last = this.lastTaskItem();
    return last > 0 ? last : 0;
  }

  private scheduleHistoryReveal(targetTask: string): void {
    if (this.historyListMountCount <= 0) return;
    const revealRev = ++this.revealRevision;
    if (this.view.messages.length === 0) {
      this.hadVisibleSkeleton = false;
      this.historyRevealed = true;
      return;
    }
    this.getUIContext().postFrameCallback(new AfterEditorLayout(() => {
      if (revealRev !== this.revealRevision || this.view.task !== targetTask || this.historyListMountCount <= 0) return;
      if (this.view.messages.length > 0 && this.historyPosition.following) {
        const last = this.lastTaskItem();
        if (last >= 0) {
          try { this.scroll.scrollToIndex(last, false, ScrollAlign.END); } catch { /* wait next frame */ }
        }
      }
      this.getUIContext().postFrameCallback(new AfterEditorLayout(() => {
        if (revealRev !== this.revealRevision || this.view.task !== targetTask || this.historyListMountCount <= 0) return;
        if (this.view.messages.length > 0 && this.historyPosition.following) {
          const last = this.lastTaskItem();
          if (last >= 0) {
            try {
              this.scroll.scrollToIndex(last, false, ScrollAlign.END);
              if (!this.scroll.isAtEnd()) this.scroll.scrollEdge(Edge.Bottom);
            } catch { /* controller detached */ }
          }
          this.historyPosition.pin();
        }
        const fade = this.hadVisibleSkeleton;
        this.hadVisibleSkeleton = false;
        if (fade) {
          animateMotion(this.getUIContext(), MOTION_FAST_MS, () => { this.historyRevealed = true; });
        } else {
          this.historyRevealed = true;
        }
      }));
    }));
  }

  private scheduleHistoryScroll(taskId: string, smooth: boolean, jump: boolean = false): void {
    const alreadyPending = this.scrollPendingTask === taskId;
    this.scrollPendingTask = taskId;
    this.scrollPendingSmooth = alreadyPending ? (this.scrollPendingSmooth && smooth) : smooth;
    this.scrollPendingJump = alreadyPending ? (this.scrollPendingJump || jump) : jump;
    if (alreadyPending) return;
    const rev = ++this.scrollRevision;
    this.getUIContext().postFrameCallback(new AfterEditorLayout(() => {
      if (rev !== this.scrollRevision) return;
      const targetTask = this.scrollPendingTask;
      const useSmooth = this.scrollPendingSmooth;
      const useJump = this.scrollPendingJump;
      this.scrollPendingTask = '';
      this.scrollPendingSmooth = false;
      this.scrollPendingJump = false;
      if (this.view.task !== targetTask || !this.historyPosition.following || this.historyListMountCount <= 0) return;
      const last = this.lastTaskItem();
      try {
        if (useSmooth && last >= 0) this.scroll.scrollToIndex(last, true, ScrollAlign.END);
        else {
          if (last >= 0) {
            this.scroll.scrollToIndex(last, false, ScrollAlign.END);
            if (!useJump || !this.scroll.isAtEnd()) this.scroll.scrollEdge(Edge.Bottom);
          } else {
            this.scroll.scrollEdge(Edge.Bottom);
          }
        }
      } catch { /* controller detached */ }
    }));
  }

  aboutToAppear(): void {
    refreshMotionReduced();
    this.splashStartedAt = Date.now();
    if (isMotionReduced()) {
      this.splashBridgeActive = false;
    } else {
      this.splashSpinnerTimer = setTimeout(() => {
        this.splashSpinnerTimer = -1;
        if (this.initializing && this.splashMounted) this.splashSlowSpinner = true;
      }, STARTUP_TIMING.spinnerShowDelayMs);
    }
    this.syncHomeDerived();
    this.environmentListener = this.getUIContext().getHostContext()?.getApplicationContext().on('environment', {
      onConfigurationUpdated: () => {
        refreshMotionReduced();
        this.tagTintCache.clear();
        clearGlyphFilterCache();
        followSystemLanguage(this.getUIContext().getHostContext() as common.UIAbilityContext);
        this.updateBars();
      },
      onMemoryLevel: () => {
        this.releaseTransientCaches();
      }
    });
    this.updateBars();
    installInputs(this.workspace);
    this.getUIContext().setKeyboardAvoidMode(WindowKeyboardAvoidMode.RESIZE);
    this.run(async () => {
      try { await this.workspace.init(this.getUIContext().getHostContext() as common.UIAbilityContext, this.interfaceLocale); }
      finally {
        this.initializing = false;
        this.onStartupInitSettled();
      }
    });
  }

  private onStartupInitSettled(): void {
    clearTimeout(this.splashSpinnerTimer);
    this.splashSpinnerTimer = -1;
    this.splashSlowSpinner = false;
    this.splashInitDoneAt = Date.now();
    if (!this.splashMounted) return;
    clearTimeout(this.splashWatchdogTimer);
    this.splashWatchdogTimer = setTimeout(() => {
      this.splashWatchdogTimer = -1;
      this.finishStartupSplash();
    }, STARTUP_TIMING.maxSplashFallbackMs);
    if (this.view.account) {
      if (!isMotionReduced()) {
        this.homeRevealScale = 0.975;
      }
      this.maybeScheduleHomeSplashRelease();
      return;
    }
    if (isMotionReduced()) {
      this.finishStartupSplash();
      return;
    }
    this.loginCardOpacity = 0;
    this.loginCardOffsetY = 20;
    this.loginSloganOpacity = 0;
    this.splashPhase = 'handoff-login';
  }

  private maybeScheduleHomeSplashRelease(): void {
    if (!this.splashMounted || this.splashPhase !== 'splash' || !this.view.account) return;
    const delay = resolveHomeReleaseDelayMs({
      startedAtMs: this.splashStartedAt,
      initDoneAtMs: this.splashInitDoneAt,
      nowMs: Date.now(),
      hydrated: hasHydratedHomeContent(this.view),
      reducedMotion: isMotionReduced(),
    });
    if (delay < 0) return;
    clearTimeout(this.splashReleaseTimer);
    this.splashReleaseTimer = -1;
    if (delay === 0) {
      this.beginHomeSplashExit();
      return;
    }
    this.splashReleaseTimer = setTimeout(() => {
      this.splashReleaseTimer = -1;
      this.beginHomeSplashExit();
    }, delay);
  }

  private beginHomeSplashExit(): void {
    if (!this.splashMounted || this.splashPhase !== 'splash') return;
    if (isMotionReduced()) {
      this.finishStartupSplash();
      return;
    }
    this.splashPhase = 'exit-home';
    this.getUIContext().animateTo({
      duration: STARTUP_TIMING.homeExitMs + 20,
      curve: EASE_OUT,
      expectedFrameRateRange: HIGH_REFRESH_RATE,
    }, () => {
      this.homeRevealScale = 1;
    });
  }

  private revealLoginAfterHandoff(): void {
    if (isMotionReduced()) {
      this.loginCardOpacity = 1;
      this.loginCardOffsetY = 0;
      this.loginSloganOpacity = 1;
      return;
    }
    const ui = this.getUIContext();
    ui.animateTo({
      duration: STARTUP_TIMING.loginCardInMs,
      curve: curves.cubicBezierCurve(
        STARTUP_EASING.panelIn[0],
        STARTUP_EASING.panelIn[1],
        STARTUP_EASING.panelIn[2],
        STARTUP_EASING.panelIn[3]
      ),
      expectedFrameRateRange: HIGH_REFRESH_RATE,
    }, () => {
      this.loginCardOpacity = 1;
      this.loginCardOffsetY = 0;
    });
    ui.animateTo({
      duration: STARTUP_TIMING.loginSloganInMs,
      curve: curves.cubicBezierCurve(
        STARTUP_EASING.sloganIn[0],
        STARTUP_EASING.sloganIn[1],
        STARTUP_EASING.sloganIn[2],
        STARTUP_EASING.sloganIn[3]
      ),
      expectedFrameRateRange: HIGH_REFRESH_RATE,
    }, () => {
      this.loginSloganOpacity = 1;
    });
  }

  private finishStartupSplash(): void {
    clearTimeout(this.splashReleaseTimer);
    this.splashReleaseTimer = -1;
    clearTimeout(this.splashSpinnerTimer);
    this.splashSpinnerTimer = -1;
    clearTimeout(this.splashWatchdogTimer);
    this.splashWatchdogTimer = -1;
    const wasMounted = this.splashMounted;
    const wasBridge = this.splashBridgeActive;
    this.splashBridgeActive = false;
    this.splashSlowSpinner = false;
    this.splashMounted = false;
    this.homeRevealScale = 1;
    this.loginCardOpacity = 1;
    this.loginCardOffsetY = 0;
    this.loginSloganOpacity = 1;
    if (wasMounted || wasBridge) {
      this.updateBars();
    }
  }

  onWillApplyTheme(): void { this.tagTintCache.clear(); clearGlyphFilterCache(); this.updateBars(); }

  private readWindowInsets(win: window.Window): void {
    const system = win.getWindowAvoidArea(window.AvoidAreaType.TYPE_SYSTEM);
    const indicator = win.getWindowAvoidArea(window.AvoidAreaType.TYPE_NAVIGATION_INDICATOR);
    const cutout = win.getWindowAvoidArea(window.AvoidAreaType.TYPE_CUTOUT);
    const bounds = win.getWindowProperties().windowRect;
    const ui = this.getUIContext();
    this.topInset = ui.px2vp(system.topRect.height);
    this.bottomInset = ui.px2vp(indicator.bottomRect.height);
    if ((this.initializing || this.splashMounted) && bounds.width > 0 && bounds.height > 0) {
      this.loginWidth = Math.min(440, ui.px2vp(bounds.width));
      this.availableHeight = Math.max(1, ui.px2vp(bounds.height) - this.topInset - this.bottomInset);
    }
    const next = homeDrawerInsets([system, cutout, indicator], bounds.width, bounds.height, ui.vp2px(1));
    const old = this.drawerInsets;
    if (old.top !== next.top || old.bottom !== next.bottom || old.left !== next.left || old.right !== next.right) {
      this.drawerInsets = next;
    }
  }

  private async updateBars(): Promise<void> {
    const ctx = this.getUIContext().getHostContext() as common.UIAbilityContext;
    if (!ctx) return;
    try {
      const win = await window.getLastWindow(ctx);
      if (this.appWindow !== win) {
        this.appWindow?.off('avoidAreaChange', this.areaChanged);
        this.appWindow?.off('windowSizeChange', this.windowSizeChanged);
        this.appWindow?.off('keyboardHeightChange', this.keyboardChanged);
        this.appWindow = win;
        win.on('keyboardHeightChange', this.keyboardChanged);
        win.on('avoidAreaChange', this.areaChanged);
        win.on('windowSizeChange', this.windowSizeChanged);
      }
      this.readWindowInsets(win);
      refreshBubble(ctx);
      const colors = ctx.resourceManager;
      if (this.splashMounted && this.splashBridgeActive) {
        const brand = colors.getColorSync($r('app.color.brand_splash').id);
        const brandHex = '#' + (brand >>> 0).toString(16).padStart(8, '0').slice(-6);
        win.setWindowBackgroundColor(brandHex);
        await win.setWindowSystemBarProperties({
          statusBarColor: '#00000000',
          navigationBarColor: '#00000000',
          statusBarContentColor: '#FFFFFF',
          navigationBarContentColor: '#FFFFFF',
        });
        return;
      }
      const bg = colors.getColorSync((this.view.account ? $r('app.color.canvas') : $r('app.color.login_bg')).id);
      const fg = colors.getColorSync($r('app.color.ink').id);
      const background = '#' + (bg >>> 0).toString(16).padStart(8, '0').slice(-6);
      const foreground = '#' + (fg >>> 0).toString(16).padStart(8, '0').slice(-6);
      win.setWindowBackgroundColor(background);
      const edgeBars = !!this.view.account || this.splashMounted;
      await win.setWindowSystemBarProperties({ statusBarColor: edgeBars ? '#00000000' : background, navigationBarColor: edgeBars ? '#00000000' : background,
        statusBarContentColor: foreground, navigationBarContentColor: foreground });
    } catch {}
  }

  private async run(action: () => Promise<void>): Promise<void> {
    if (this.busy) return;
    this.busy = true;
    this.notice = '';
    try { await action(); }
    catch (error) { this.notice = (error as Error).message || this.getUIContext().getHostContext()!.resourceManager.getStringSync($r('app.string.operation_failed').id); }
    finally { this.busy = false; }
  }

  private async openConversation(key: string, action: () => Promise<void>): Promise<void> {
    if (this.busy || (this.openingConversationKey && this.openingConversationKey === key)) return;
    const seq = ++this.openConversationSeq;
    this.openingConversationKey = key;
    this.notice = '';
    try { await action(); }
    catch (error) {
      const message = (error as Error).message || '';
      if (seq !== this.openConversationSeq || message === '任务连接已变更') return;
      this.notice = message || this.getUIContext().getHostContext()!.resourceManager.getStringSync($r('app.string.operation_failed').id);
    }
    finally {
      if (this.openingConversationKey === key && seq === this.openConversationSeq) this.openingConversationKey = '';
    }
  }
  @State private pageVisible: boolean = true;

  private scheduleRoutes(): void {
    if (this.childPanel && this.panel !== this.childPanel) { this.childPanel = ''; this.parentPanel = ''; }
    if (this.routesScheduled) return;
    this.routesScheduled = true;
    Promise.resolve().then(() => {
      this.routesScheduled = false;
      const next: string[] = [];
      if (this.view.account) {
        if (this.projectList) next.push('project');
        if (this.automationList) next.push('automation');
        if (this.view.task) next.push('task');
        else if (this.view.cloudCompanion) {
          next.push('cloud');
          if (this.view.cloudCompanion.group && this.groupProfileKey === this.view.cloudCompanion.key) next.push('group-profile');
        }
        else if (this.creating) next.push('new');
        if (this.sharePicker()) next.push('share');
        if (this.panel === 'settings' || this.panel === 'device-name') next.push('settings');
        if (this.panel === 'device-name') next.push('device-name');
        if (this.panel === 'manage-desktop') next.push('manage-devices', 'manage-desktop');
        else if (this.panel === 'manage-terminal') next.push('manage-devices', 'manage-terminal');
        else if (this.panel === 'home-desktop') next.push('home-desktop');
        else if (isAccountPanel(this.panel)) next.push(this.panel);
        if (this.view.task && ['task-files', 'task-desktop', 'task-terminal'].includes(this.panel)) next.push(this.panel);
        if (this.selectedFile) next.push('preview');
      }
      const top = next[next.length - 1];
      this.directoryPage = top || 'home';
      this.updateDirectory(this.view, true);
      this.workspace.setForeground(this.pageVisible && top === 'task');
      const current = this.paths.getAllPathName();
      for (const page of current) {
        if (!next.includes(page)) this.directorySources.delete(page);
      }
      let common = 0;
      while (common < current.length && common < next.length && current[common] === next[common]) common++;
      if (common === current.length && common === next.length) return;
      if (common + 1 === current.length && common + 1 === next.length) {
        this.paths.replacePath(new NavPathInfo(next[common], undefined));
        return;
      }
      if (common < current.length) {
        if (common) this.paths.popToIndex(common - 1, common === next.length);
        else if (current.length === 1 && !next.length && !!this.view.account) this.paths.pop(true);
        else this.paths.clear(!!this.view.account && !next.length);
      }
      for (let i = common; i < next.length; i++) this.paths.pushPath(new NavPathInfo(next[i], undefined), i === next.length - 1);
    });
  }

  onBackPress(): boolean {
    if (this.drawerOpen) { this.drawerOpen = false; return true; }
    if (this.selectedFile) { if (!this.previewBack.handle?.()) this.closePreview(); return true; }
    if (this.panel) { this.closePanel(); return true; }
    if (this.paletteText) { this.dismissPalette(); return true; }
    if (this.sharingRows) { this.sharingRows = false; this.selectedRows = []; return true; }
    if (this.taskSearchOpen) { this.endSearch(); return true; }
    if (!this.view.account && (this.codeSent || this.enterprise) && !this.view.ssoWaiting) {
      this.codeSent = false; this.enterprise = false; this.otp = ''; this.notice = ''; this.workspace.clearMethods(); return true;
    }
    if (this.view.voice) { this.workspace.cancelVoice(); return true; }
    if (this.view.editingMessage) { this.workspace.cancelMessageEdit(); return true; }
    if (this.sharePicker()) { this.workspace.dismissShare(); return true; }
    if (this.creating) {
      this.leaveNewTask();
      return true;
    }
    if (this.view.shareLabel) { this.pickingShareTarget = true; return true; }
    if (this.groupProfileKey) { if (!this.groupProfileBack.handle?.()) this.groupProfileKey = ''; return true; }
    if (this.view.cloudCompanion) { if (this.workspace.closeRoomThread()) return true; this.workspace.closeCloudCompanion(); return true; }
    if (!this.view.task && this.automationList) { this.automationList = undefined; return true; }
    if (!this.view.task && this.projectList) { this.projectList = undefined; return true; }
    if (!this.view.task && this.showSearch) { this.showSearch = false; this.query = ''; return true; }
    if (!this.view.task) return false;
    this.openConversationSeq++;
    this.openingConversationKey = '';
    this.run(() => this.workspace.back());
    return true;
  }

  private async leaveNewTask(): Promise<void> {
    const left = await this.workspace.leaveNew(() => new Promise<boolean>((resolve) => {
      this.getUIContext().showAlertDialog({
        title: $r('app.string.discard_send_title'), message: $r('app.string.discard_send_hint'),
        cancel: () => resolve(false),
        primaryButton: { value: $r('app.string.keep_waiting'), action: () => resolve(false) },
        secondaryButton: { value: $r('app.string.discard_send'), action: () => resolve(true) }
      });
    }));
    if (left) {
      this.creating = false;
      this.foldComposer();
      this.pickingShareTarget = !!this.view.shareLabel;
    }
  }

  private syncHomeNetwork(): void {
    if (this.pageVisible && this.view.account) {
      this.homeNetwork.start(
        (down: boolean) => this.workspace.setNetworkUnavailable(down),
        () => this.workspace.notifyNetworkChanged(),
      );
    }
    else this.homeNetwork.stop();
  }

  onPageShow(): void {
    this.pageVisible = true;
    refreshMotionReduced();
    this.syncHomeNetwork();
    this.scheduleRoutes();
  }

  onPageHide(): void {
    this.pageVisible = false; this.drawerIntent = ''; this.homeNetwork.stop();
    this.workspace.setForeground(false);
    this.resumeTyping = false; this.caretRevision++;
    if (this.panel === 'manage-desktop' || this.panel === 'home-desktop' || this.panel === 'manage-terminal') this.closePanel();
    if (this.panel === 'task-desktop' || this.panel === 'task-terminal' || this.panel === 'buddy-call') this.panel = '';
    this.workspace.endCompanionCall().catch(()=>{});
    this.workspace.cancelVoice();
    this.workspace.flushDraft().catch((e: Error) => { this.notice = e.message; });
  }

  private async openPolicy(url: string): Promise<void> {
    if (/^(?:cindy|cindycn|xdt-maker):\/\/session\//i.test(url)) {
      const fallbackHost = this.view.device || this.view.cloudCompanion?.host || '';
      await this.workspace.openHostTask(fallbackHost, url);
      return;
    }
    if (/^(?:cindy|cindycn|xdt-maker):\/\//i.test(url)) return;
    const context = this.getUIContext().getHostContext() as common.UIAbilityContext;
    await context.startAbility({ action: 'ohos.want.action.viewData', entities: ['entity.system.browsable'], uri: url });
  }

  private deviceLabel(item: Item): string {
    return formatDeviceLabel(item, this.view.devices, this.interfaceLocale);
  }

  private headerTitle(): ResourceStr {
    if (this.view.task) return this.titleCompanion(false)?.title || this.currentTaskItem()?.title || $r('app.string.task');
    return this.view.device ? $r('app.string.tasks') : $r('app.string.hosts');
  }

  private closePreview(): void {
    this.previewGeneration++; this.selectedFile = undefined; this.previewItems = []; this.previewIndex = -1;
    this.previewSource = ''; this.previewThumbnail = ''; this.previewLoading = false;
  }

  private pendingImage(item: PendingUpload): MediaInfo {
    return { id: item.id, path: item.id, name: item.title, mimeType: 'image/*', image: true };
  }

  private openDraftPreview(file: MediaInfo, local: string = ''): Promise<void> {
    this.previewItems = this.view.attachments.filter((a: Attachment) => !!a.mimeType?.startsWith('image/'));
    (this.view.pendingUploads || []).forEach((item: PendingUpload) => {
      if (item.previewUri) this.previewItems.push(this.pendingImage(item));
    });
    this.previewIndex = this.previewItems.findIndex((a: MediaInfo) => a.id === file.id);
    return this.loadPreview(file, local);
  }

  private openMessagePreview(row: Item, file: MediaInfo, thumbnail: string): void {
    const resolvedFile: MediaInfo = file.messageId || !row.id ? file : {
      annotation: file.annotation,
      annotated: file.annotated,
      image: file.image,
      autoLoad: file.autoLoad,
      previewPath: file.previewPath,
      width: file.width,
      height: file.height,
      state: file.state,
      desktopOnly: file.desktopOnly,
      slot: file.slot,
      messageId: row.id,
      id: file.id,
      url: file.url,
      path: file.path,
      name: file.name,
      size: file.size,
      mimeType: file.mimeType,
    };
    this.previewItems = resolvedFile.slot === undefined ? [] : galleryItems(this.view.cloudCompanion ? [row] : this.view.messages, !!this.view.cloudCompanion);
    this.previewIndex = this.previewItems.findIndex((a: MediaInfo) => a.messageId === resolvedFile.messageId && a.slot === resolvedFile.slot);
    this.loadPreview(resolvedFile, '', thumbnail);
  }

  private async loadPreview(file: MediaInfo, local: string = '', thumbnail: string = ''): Promise<void> {
    const revision = ++this.previewGeneration;
    const room = this.view.cloudCompanion;
    this.selectedFile = file;
    this.previewSource = ''; this.previewThumbnail = thumbnail; this.previewLoading = true;
    try {
      if (local) { this.previewSource = local; }
      else if (file.path && /^https:\/\//i.test(file.path) && !file.id) { this.previewSource = file.path; }
      else if (room && file.messageId) {
        const resolved = await this.workspace.roomFile(file.messageId, file.id || file.path || '');
        if (revision === this.previewGeneration && this.selectedFile && this.view.cloudCompanion?.key === room.key) {
          this.selectedFile = resolvedAttachment(file, resolved);
          this.previewSource = resolved.url || '';
        }
      } else if (file.path) {
        const cached = this.workspace.localPreview(file.id || file.path);
        if (cached) { this.previewSource = cached; return; }
        const original = await this.workspace.previewMedia(file.path, prefersInline(file));
        if (revision === this.previewGeneration && this.selectedFile) {
          this.selectedFile = resolvedAttachment(file, original);
          this.previewSource = original.uri;
        }
      }
    } catch {
    } finally { if (revision === this.previewGeneration) this.previewLoading = false; }
  }

  private moveImage(offset: number): void {
    if (this.previewIndex < 0) return;
    const index = this.previewIndex + offset;
    const next = this.previewItems[index];
    if (!next) return;
    this.previewIndex = index;
    const pending = this.view.pendingUploads?.find((p: PendingUpload) => p.id === next.id);
    this.loadPreview(next, pending?.previewUri || '', this.workspace.cachedThumbnail(next.path || ''));
  }

  private expanded(): boolean {
    return this.creating || this.inputOpen || !!this.view.voice || this.panel === 'permission' || this.panel === 'model' || this.panel === 'model-settings';
  }

  private foldComposer(): void {
    animateMotion(this.getUIContext(), MOTION_FAST_MS, () => { this.inputOpen = false; }, EASE_MOVE);
    this.getUIContext().getFocusController().clearFocus();
  }

  private resetEditorSelection(): void {
    this.selectionDraft = undefined;
    this.resumeTyping = false;
    this.caretRevision++;
  }

  private startDictation(): void {
    if (this.composing) return;
    if (this.selectionDraft === this.view.draft) this.workspace.startVoice(this.selectionStart, this.selectionEnd);
    else this.workspace.startVoice();
  }

  @Builder
  voiceMenu() {
    Menu() {
      MenuItem({ content: $r('app.string.voice_cancel') }).id('cancel-voice').onClick(() => this.workspace.cancelVoice())
    }
  }

  private attachmentCount(): number {
    return this.view.attachments.length + (this.view.pendingUploads?.length || (this.view.transfer && !this.view.uploadPending ? 1 : 0));
  }

  private async editUserMessage(task: string, id: string): Promise<void> {
    await this.workspace.beginMessageEdit(task, id);
    if (this.view.task !== task || this.view.editingMessage !== id) return;
    this.inputOpen = true;
    this.getUIContext().postFrameCallback(new AfterEditorLayout(() => {
      if (this.view.task !== task || this.view.editingMessage !== id) return;
      this.getUIContext().getFocusController().requestFocus('composer');
      this.editor.caretPosition(this.view.draft.length);
    }));
  }

  private dismissPalette():void {
    this.paletteRevision++; clearTimeout(this.paletteTimer); this.paletteText = ''; this.matches = [];
    this.palettePending = false; this.paletteError = false;
  }
  private lookupPalette(text:string):void {
    this.dismissPalette();
    if (!text || (!this.view.taskTools && !this.view.taskCompanion) || !this.view.linked || this.creating || this.view.editingMessage) return;
    const session = this.workspace.taskActions();
    if (session.paletteKind(text) === 'none') return;
    const revision = this.paletteRevision;
    this.paletteText = text; this.palettePending = true;
    this.paletteTimer = setTimeout(async () => {
      try {
        const choices = await session.palette(text);
        if (this.paletteRevision === revision) this.matches = choices;
      } catch { if (this.paletteRevision === revision) this.paletteError = true; }
      finally { if (this.paletteRevision === revision) this.palettePending = false; }
    },180);
  }
  @Builder
  inlinePalette() {
    if (this.palettePending) { LoadingProgress().height(24).width(24).margin({ bottom: 6 }) }
    else if (this.paletteError) { PillAction({label:$r('app.string.retry'),onTap:() => this.lookupPalette(this.view.draft)}).id('palette-retry').margin({ bottom: 6 }) }
    else if (!this.matches.length) { Text($r('app.string.palette_empty')).fontColor($r('app.color.muted')).fontSize(13*this.uiScale).margin({ bottom: 6 }) }
    else {
      Column() {
        List() {
          ForEach(this.matches,(row:TaskOption,index:number) => {
            ListItem() {
              OptionRow({label:row.title,value:row.detail || '',grouped:true,control:'palette-'+index,action:() => {
                if (this.paletteText !== this.view.draft) return;
                const inserted = row.id;
                this.dismissPalette(); this.workspace.editDraft(inserted);
                this.inputOpen = true;
                this.getUIContext().postFrameCallback(new AfterEditorLayout(() => {
                  if (this.view.draft !== inserted) return;
                  this.getUIContext().getFocusController().requestFocus('composer');
                  this.editor.caretPosition(inserted.length);
                }));
              }})
            }
          },(r:TaskOption, index:number) => index + ':' + r.id)
        }.height(Math.min(200,this.matches.length*50)).width('100%').scrollBar(BarState.Auto)
      }.width('100%').margin({ bottom: 6 }).backgroundColor($r('app.color.panel')).borderRadius(14)
        .border({ width: 0.5, color: $r('app.color.line') }).clip(true)
    }
  }
  private isSoftLinked(): boolean {
    return this.view.linked || (!!this.view.reconnecting && this.view.displayedLinkNotice !== 'offline');
  }
  private async sendFromComposer(): Promise<void> {
    if (this.view.voice && !await this.workspace.finishVoiceForSend()) return;
    if (!this.isSoftLinked() || this.composing || this.view.cards.length || (this.view.transfer && !this.view.uploadPending) || this.view.failedFile || this.view.delivery) return;
    if (!this.view.linked) {
      const restored = await this.workspace.waitUntilLinked(8000);
      if (!restored) return;
    }
    hapticLight();
    if (this.creating) await this.newTask();
    else if (this.view.task) {
      const draft = this.view.draft;
      this.dismissPalette();
      if ((this.view.taskTools || !!this.view.taskCompanion) && !this.view.editingMessage && draft.trimStart().startsWith('/')) {
        const action = await this.workspace.taskActions().desktopCommand(draft);
        if (action) {
          if (action !== 'side' && this.view.draft === draft) this.workspace.editDraft('');
          if (action === 'goal') this.openAction('goal');
          if (action === 'learn') this.getUIContext().getPromptAction().showToast({message:$r('app.string.learn_started')});
          if (action === 'clear') this.getUIContext().getPromptAction().showToast({message:$r('app.string.session_clear_done')});
          if (action === 'compact') this.getUIContext().getPromptAction().showToast({message:$r('app.string.session_compact_done')});
          return;
        }
      }
      this.historyPosition.pin();
      try {
        await this.workspace.send(draft);
      } catch (error) {
        const err = error as CodedError;
        if (err.code === 'MODEL_HIDDEN_RESELECT') {
          this.notice = err.message;
          await this.showChoices('model');
          return;
        }
        throw err;
      }
      if (this.view.task) this.scheduleHistoryScroll(this.view.task, true, false);
    }
  }

  @Builder
  trailingActions() {
    if (this.view.paused) {
      PillAction({ label: $r('app.string.resume'), available: !this.busy && this.view.linked,
        onTap: () => this.run(() => this.workspace.control(true)) })
    }
    if (this.view.running && (this.view.voice || this.view.draft.trim() || this.view.attachments.length || this.view.uploadPending)) {
      this.stopAction()
    }
    if (this.view.voice) {
      Button({ type: ButtonType.Capsule }) {
        Row({ space: 4 }) {
          if (this.view.voice === '录音中') {
            Row().width(8).height(8).borderRadius(4).backgroundColor($r('app.color.recording'))
            Text(Math.floor(this.voiceElapsed / 60) + ':' + (this.voiceElapsed % 60).toString().padStart(2, '0')).fontSize(14 * this.uiScale).fontColor($r('app.color.ink'))
          } else { LoadingProgress().width(16).height(16).color($r('app.color.muted')) }
        }
      }.id('finish-voice').height(44).constraintSize({ minWidth: 48 }).padding({ left: 6, right: 6 })
        .backgroundColor($r('app.color.chip')).accessibilityText($r('app.string.voice_finish'))
        .accessibilityDescription($r('app.string.voice_cancel_hint')).bindContextMenu(this.voiceMenu, ResponseType.LongPress)
        .onClick(() => { if (this.view.voice === '录音中') this.workspace.finishVoice(); })
    } else {
      ComposerButton({ icon: $r('app.media.composer_mic'), glyphSize: 19, borderless: true, label: $r('app.string.voice'), controlId: 'voice',
        available: !this.busy && !this.composing && this.isSoftLinked() && !this.view.transfer, onTap: () => this.startDictation() })
    }
    if (this.view.running && !this.view.voice && !this.view.draft.trim() && !this.view.attachments.length && !this.view.uploadPending) {
      this.stopAction()
    } else if (this.view.voice || this.view.draft.trim() || this.view.attachments.length || this.view.uploadPending || (this.creating && this.view.shareLabel)) {
      ComposerButton({ icon: $r('app.media.composer_send'), glyphSize: 18, label: this.view.voice ? $r('app.string.voice_send') :
        this.view.editingMessage ? $r('app.string.message_resend') : this.creating && this.view.shareLabel ? $r('app.string.share_new') : $r('app.string.send'),
        controlId: this.creating ? 'create-send' : 'send', prominent: true, available: !this.busy && !this.composing && this.isSoftLinked() &&
          (!this.view.transfer || !!this.view.uploadPending) && !this.view.failedFile && !this.view.delivery && (!this.view.voice || this.view.voice === '录音中'),
        onTap: () => this.run(() => this.sendFromComposer()) })
    } else if (this.view.taskCompanion && !this.creating && !this.view.editingMessage) {
      ComposerButton({
        icon: $r('app.media.companion_voice_wave'),
        glyphSize: 18,
        label: $r('app.string.buddy_call_start'),
        controlId: 'buddy-call',
        prominent: true,
        available: !this.busy && this.isSoftLinked(),
        onTap: () => {
          this.panel = 'buddy-call';
          this.run(() => this.workspace.beginCompanionCall());
        },
      })
    }
  }

  @Builder
  stopAction() {
    ComposerButton({ label: $r('app.string.stop'), controlId: 'stop', prominent: true,
      available: !this.busy && this.view.linked, onTap: () => this.run(() => this.workspace.control(false)) })
  }

  private firstAttachmentPreview(): string {
    for (const file of this.view.attachments) {
      const local = file.mimeType?.startsWith('image/') && this.workspace.localPreview(file.id);
      if (local) return local;
    }
    return this.view.pendingUploads?.find((item: PendingUpload) => !!item.previewUri)?.previewUri || '';
  }

  @Builder
  photoRemove(name: string, control: string, pending: boolean, remove: () => void) {
    Button({ type: ButtonType.Normal }) {
      SymbolGlyph($r('sys.symbol.xmark')).fontSize(12).fontColor([$r('app.color.on_action')]).padding(4)
        .backgroundColor($r('app.color.action')).borderRadius(12)
    }.width(44).height(44).position({ x: 40, y: 0 }).align(Alignment.TopEnd).padding(2).backgroundColor(Color.Transparent)
      .id(control).accessibilityText($r('app.string.remove_file', name)).enabled(!this.busy || (pending && !this.creating)).onClick(remove)
  }

  @Builder
  pendingFile(item: PendingUpload, index: number) {
    if (item.previewUri) {
      Stack({ alignContent: Alignment.BottomStart }) {
        Button({ type: ButtonType.Normal }) {
          Stack() {
            Image(item.previewUri).width(72).height(72).objectFit(ImageFit.Cover)
            if (item.failed) {
              Text($r('app.string.retry_upload')).fontSize(13 * this.uiScale).fontColor($r('app.color.on_action'))
                .padding(4).backgroundColor($r('app.color.action')).borderRadius(8)
            } else {
              LoadingProgress().width(22).height(22).padding(2).color($r('app.color.on_action')).backgroundColor($r('app.color.action')).borderRadius(11)
            }
          }
        }.width(72).height(72).padding(0).borderRadius(12).backgroundColor($r('app.color.chip'))
          .id(item.failed ? (index ? 'retry-' + item.id : 'retry-upload') : 'preview-' + item.id)
          .accessibilityText(item.failed ? $r('app.string.retry_upload_named', item.title) : $r('app.string.preview_image_named', item.title))
          .enabled(!item.failed || (!this.busy && this.view.linked))
          .onClick(() => {
            if (item.failed) this.uploadAttachment('', item.id);
            else this.openDraftPreview(this.pendingImage(item), item.previewUri);
          })
        this.photoRemove(item.title, index ? 'cancel-' + item.id : 'cancel-upload', true,
          () => this.workspace.removeUpload(item.id))
      }.width(84).height(84).id(index ? 'upload-' + item.id : 'pending-upload')
    } else {
      Row({ space: 4 }) {
        if (!item.failed) { LoadingProgress().width(16).height(16).color($r('app.color.muted')) }
        Text(item.title).fontSize(13 * this.uiScale).fontColor($r('app.color.ink'))
          .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis }).constraintSize({ maxWidth: 100 })
        if (item.failed) {
          Button($r('app.string.retry_upload'), { type: ButtonType.Capsule }).id(index ? 'retry-' + item.id : 'retry-upload').height(44)
            .fontSize(13 * this.uiScale).backgroundColor($r('app.color.chip')).fontColor($r('app.color.ink'))
            .accessibilityText($r('app.string.retry_upload_named', item.title))
            .enabled(!this.busy && this.view.linked).onClick(() => this.uploadAttachment('', item.id))
        }
        IconAction({ icon: $r('sys.symbol.xmark'), label: $r('app.string.remove_file', item.title),
          controlId: index ? 'cancel-' + item.id : 'cancel-upload', available: !(this.creating && this.busy), onTap: () => this.workspace.removeUpload(item.id) })
      }.id(index ? 'upload-' + item.id : 'pending-upload').padding({ left: 6 }).borderRadius(10).backgroundColor($r('app.color.chip'))
    }
  }

  @Builder
  composer() {
    Stack({ alignContent: Alignment.Top }) {
      Column({ space: 3 }) {
      if (this.view.companionQuote && !this.view.editingMessage) {
        Button('↩ ' + this.view.companionQuote.excerpt + '   ×').fontSize(16 * this.messageScale).id('companion-reply-draft').width('100%').height(40)
          .fontColor($r('app.color.ink')).backgroundColor($r('app.color.chip')).onClick(() => this.workspace.quoteCompanion(''))
      }
      if (this.view.editingMessage) {
        Row({ space: 8 }) {
          Text($r('app.string.message_editing')).fontSize(14 * this.uiScale).fontColor($r('app.color.ink')).layoutWeight(1)
          Button($r('app.string.cancel'), { type: ButtonType.Capsule }).id('message-edit-cancel')
            .fontSize(14 * this.uiScale).height(44).fontColor($r('app.color.ink')).backgroundColor(Color.Transparent)
            .accessibilityText($r('app.string.message_edit_cancel')).enabled(!this.busy && !this.view.editSubmitting)
            .onClick(() => this.workspace.cancelMessageEdit())
        }.width('100%').padding({ left: 10 })
        if (this.view.editFileCount) {
          Text($r('app.string.message_edit_files', this.view.editFileCount)).fontSize(13 * this.uiScale)
            .fontColor($r('app.color.muted')).alignSelf(ItemAlign.Start).margin({ left: 10 })
        }
      }
      if (this.expanded()) {
        Button({ type: ButtonType.Normal }) {
          Row().width(40).height(4).borderRadius(2).backgroundColor($r('app.color.line'))
        }.id('resize-composer').height(17).width(68).padding(0).responseRegion({ x: 0, y: -8, width: 68, height: 32 }).backgroundColor(Color.Transparent).accessibilityText($r('app.string.collapse_input'))
          .onClick(() => this.foldComposer())
          .gesture(PanGesture({ direction: PanDirection.Vertical })
            .onActionStart(() => { this.dragStart = this.measuredInputHeight; })
            .onActionUpdate((e: GestureEvent) => {
              this.manualInputHeight = Math.max(48, Math.min(this.availableHeight * 0.42, this.dragStart - e.offsetY));
            }).onActionEnd((e: GestureEvent) => { if (this.dragStart <= 48 && e.offsetY > 32) this.foldComposer(); }))
      }
      if (this.expanded() && this.attachmentCount() > 0) {
        Scroll() {
          Flex({ wrap: FlexWrap.Wrap, alignItems: ItemAlign.Center, space: { main: LengthMetrics.vp(6), cross: LengthMetrics.vp(6) } }) {
            ForEach(this.view.attachments, (f: Attachment) => {
              if (f.mimeType?.startsWith('image/') && this.workspace.localPreview(f.id)) {
                Stack({ alignContent: Alignment.BottomStart }) {
                  Button({ type: ButtonType.Normal }) {
                    Image(this.workspace.localPreview(f.id)).width(72).height(72).objectFit(ImageFit.Cover)
                  }.id('preview-' + f.id).width(72).height(72).padding(0).borderRadius(12).backgroundColor($r('app.color.chip')).accessibilityText(f.name)
                    .onClick(() => this.run(() => this.openDraftPreview(f, this.workspace.localPreview(f.id))))
                  this.photoRemove(f.name, 'remove-' + f.id, false, () => this.run(() => this.workspace.removeFile(f.id)))
                }.width(84).height(84)
              } else {
                Row() {
                  Button({ type: ButtonType.Normal }) {
                    Row({ space: 6 }) {
                      SymbolGlyph($r('sys.symbol.doc')).fontSize(21)
                      Text(f.name).maxLines(2).fontSize(14 * this.uiScale).fontColor($r('app.color.ink')).constraintSize({ maxWidth: 120 })
                    }
                  }.id('preview-' + f.id).height(44).backgroundColor(Color.Transparent)
                    .onClick(() => this.run(() => this.openDraftPreview(f, this.workspace.localPreview(f.id))))
                  IconAction({ icon: $r('sys.symbol.xmark'), label: $r('app.string.remove_file', f.name), controlId: 'remove-' + f.id,
                    available: !this.busy, onTap: () => this.run(() => this.workspace.removeFile(f.id)) })
                }.backgroundColor($r('app.color.chip')).borderRadius(10)
              }
            }, (f: Attachment) => f.id)
            if (this.view.transfer && !this.view.uploadPending && !this.view.pendingUploads?.length) {
              Row({ space: 4 }) {
                LoadingProgress().width(16).height(16).color($r('app.color.muted'))
                Text(this.view.transfer).fontSize(13 * this.uiScale).fontColor($r('app.color.ink'))
                IconAction({ icon: $r('sys.symbol.xmark'), label: $r('app.string.cancel_file'), controlId: 'cancel-upload',
                  available: !(this.creating && this.busy), onTap: () => this.workspace.cancelTransfer() })
              }.id('pending-upload')
            }
            ForEach(this.view.pendingUploads || [], (item: PendingUpload, index: number) => {
              this.pendingFile(item, index)
            }, (item: PendingUpload, index: number) => JSON.stringify([item.id, item.failed, item.uploading, index]))
          }.width('100%')
        }.id('attachment-tray').align(Alignment.TopStart).width('100%')
          .constraintSize({ maxHeight: Math.max(84, Math.min(204, this.availableHeight * 0.28)) })
          .scrollable(ScrollDirection.Vertical).scrollBar(BarState.Auto)
      }
      Row({ space: 6 }) {
        if (!this.expanded()) {
          ComposerButton({ icon: $r('app.media.composer_add'), label: $r('app.string.add_file'), controlId: 'compact-add',
            available: !this.busy && this.isSoftLinked() && !this.view.pickingFiles && (!this.view.transfer || !!this.view.uploadPending), onTap: () => this.openAddMenu() })
          if (this.attachmentCount() > 0) {
            Button({ type: ButtonType.Capsule }) {
              Stack({ alignContent: Alignment.BottomEnd }) {
                if (this.firstAttachmentPreview()) {
                  Image(this.firstAttachmentPreview()).width(34).height(34).borderRadius(8).objectFit(ImageFit.Cover)
                  if (this.attachmentCount() > 1) {
                    Text('+' + (this.attachmentCount() - 1).toString()).fontSize(11 * this.uiScale).fontColor($r('app.color.on_action'))
                      .padding({ left: 3, right: 3 }).backgroundColor($r('app.color.action')).borderRadius(6)
                  }
                } else {
                  Text(this.attachmentCount().toString()).fontSize(13 * this.uiScale).fontColor($r('app.color.ink'))
                }
              }
            }.id('attachment-badge').height(44).constraintSize({ minWidth: 44 }).padding({ left: 5, right: 5 })
              .backgroundColor($r('app.color.chip')).accessibilityText($r('app.string.show_attachments', this.attachmentCount()))
              .onClick(() => {
                animateMotion(this.getUIContext(), MOTION_FAST_MS, () => { this.inputOpen = true; }, EASE_MOVE);
                this.getUIContext().getFocusController().requestFocus(this.creating ? 'first-message' : 'composer');
              })
          }
        }
        Stack({ alignContent: Alignment.TopStart }) {
          TextArea({ placeholder: this.creating ? $r('app.string.first_input') : $r('app.string.composer_continue'), controller: this.editor,
            text: this.view.voice ? this.view.voicePreview : this.view.draft }).id(this.creating ? 'first-message' : 'composer')
            .width('100%').height(this.expanded() ? this.manualInputHeight : 44)
            .constraintSize({ minHeight: this.expanded() ? 48 : 44, maxHeight: this.expanded() ? Math.max(48, this.availableHeight * 0.42) : 44 })
            .onAreaChange((_: Area, area: Area) => { this.measuredInputHeight = Number(area.height); })
            .fontSize(16 * this.messageScale).fontColor($r('app.color.ink')).backgroundColor(Color.Transparent)
            .accessibilityLevel(this.view.voice ? 'no' : 'auto')
            .align(this.expanded() ? Alignment.TopStart : Alignment.Start)
            .maxLines(this.expanded() ? undefined : 1)
            .textOverflow(this.expanded() ? TextOverflow.Clip : TextOverflow.Ellipsis)
            .padding({ left: 4, right: 4, top: this.expanded() ? 5 : 0, bottom: this.expanded() ? 3 : 0 })
            .onFocus(() => { animateMotion(this.getUIContext(), MOTION_FAST_MS, () => { this.inputOpen = true; }, EASE_MOVE); })
            .onBlur(() => { if (!this.panel) { animateMotion(this.getUIContext(), MOTION_FAST_MS, () => { this.inputOpen = false; }, EASE_MOVE); } })
            .onTextSelectionChange((start: number, end: number) => {
              if (!this.view.voice) {
                this.selectionStart = start; this.selectionEnd = end; this.selectionDraft = this.view.draft;
              }
            })
            .onWillInsert(() => !this.view.voice && !this.view.waitingToCreate && !this.view.editSubmitting)
            .onWillDelete(() => !this.view.voice && !this.view.waitingToCreate && !this.view.editSubmitting)
            .onChange((value: string, preview?: PreviewText) => {
              if (this.view.voice) return;
              this.composing = !!preview?.value;
              if (!this.composing) {
                this.workspace.editDraft(value);
                this.lookupPalette(value);
              }
            })
          if (this.view.voice) {
            Button({ type: ButtonType.Normal }) {}.id('voice-edit-draft').width('100%').height(this.measuredInputHeight).position({ x: 0, y: 0 })
              .backgroundColor(Color.Transparent).accessibilityText($r('app.string.voice_resume_typing'))
              .accessibilityDescription(this.view.voicePreview || '')
              .onClick(() => { this.resumeTyping = true; this.workspace.finishVoice(); })
          }
        }.layoutWeight(1)
        if (!this.expanded()) { this.trailingActions() }
      }.width('100%')
      if (this.expanded()) {
        Row({ space: 6 }) {
          ComposerButton({ icon: $r('app.media.composer_add'), label: $r('app.string.add_file'), controlId: 'add-attachment',
            available: !this.busy && this.view.linked && !this.view.pickingFiles && (!this.view.transfer || !!this.view.uploadPending),
            onTap: () => this.openAddMenu() })
          if (this.view.permission) {
            ComposerButton({ icon: permissionIcon(this.view.permission), label: permissionLabel(this.view.permission), controlId: 'choose-permission',
              available: !this.busy && this.view.linked, onTap: () => this.run(() => this.showChoices('permission')) })
          }
          Row() {
            if (this.view.model || this.creating) {
              ComposerModelButton({ model: this.view.model || '', option: this.view.modelInfo,
                modelGroupName: this.view.modelGroupName || '', effort: this.view.effort || '',
                fast: !!this.view.fastMode && this.view.modelInfo?.supportsFast !== false,
                warning: this.view.modelWarning || '', locale: this.interfaceLocale,
                available: !this.busy && this.view.linked && !this.view.running,
                open: () => this.run(() => this.showChoices('model')),
                changeEffort: (effort: string) => { this.run(() => this.workspace.setComposerEffort(effort)); } })
            }
          }.layoutWeight(1).justifyContent(FlexAlign.Start).onAppear(() => this.workspace.loadComposerModel())
          this.trailingActions()
        }.width('100%').transition(disclosureTransition(MOTION_FAST_MS))
      }
    }.width('100%').alignItems(HorizontalAlign.Center).justifyContent(FlexAlign.Center)
      .padding({ left: this.expanded() ? 12 : 9, right: 9, top: this.expanded() ? 6 : 4, bottom: this.expanded() ? 10 : 4 }).constraintSize({ minHeight: 54 })
      .backdropBlur(32)
      .backgroundColor($r('app.color.glass_surface_strong'))
      .borderWidth(0.75)
      .borderColor($r('app.color.glass_rim'))
      .borderRadius(this.expanded() ? 22 : 28)
      .shadow({ radius: 14, color: $r('app.color.glass_shadow'), offsetY: 4 })
      .animation(motionParam(MOTION_FAST_MS, EASE_MOVE))
    }.width('100%')
  }

  private openDetails(): void {
    this.notice = '';
    this.menuUsage = undefined;
    this.menuUsageLoading = true;
    this.menuPrs = [];
    this.menuTags = [];
    this.menuLinkCopied = false;
    clearTimeout(this.menuCopyTimer);
    this.childPanel = ''; this.parentPanel = ''; this.panel = 'detail';
    if (!this.view.taskTools || this.view.taskCompanion || !this.view.linked) {
      this.menuUsageLoading = false;
      return;
    }
    const session = this.workspace.taskActions();
    this.sessionPanel = session;
    session.usage().then((value: SessionUsage) => {
      if (this.panel === 'detail' && this.sessionPanel === session) {
        this.menuUsage = value;
        this.menuUsageLoading = false;
      }
    }).catch(() => {
      if (this.panel === 'detail' && this.sessionPanel === session) this.menuUsageLoading = false;
    });
    session.prMenuLinks().then((prs: PrMenuLink[]) => {
      if (this.panel === 'detail' && this.sessionPanel === session) this.menuPrs = prs;
      if (this.view.task && this.view.taskTools) this.taskPrLinks = prs;
    }).catch(() => {});
    session.tags().then((tags: TaskOption[]) => {
      if (this.panel === 'detail' && this.sessionPanel === session) this.menuTags = tags;
    }).catch(() => {});
  }

  private userQuestionRows(): QuestionNavItem[] {
    const out: QuestionNavItem[] = [];
    let num = 0;
    for (const msg of this.view.messages) {
      if (msg.role !== 'user') continue;
      const text = (msg.messageText || msg.title || '').trim();
      if (!text) continue;
      num += 1;
      out.push({ id: msg.id, index: num, text, stamp: msg.stamp || '' });
    }
    return out;
  }

  private jumpToQuestion(id: string): void {
    this.panel = '';
    const idx = this.view.messages.findIndex((m: Item) => m.id === id);
    if (idx < 0) return;
    this.historyPosition.following = false;
    const target = idx + (this.hasTopHistoryItem() ? 1 : 0);
    this.getUIContext().postFrameCallback(new AfterEditorLayout(() => {
      this.scroll.scrollToIndex(target, true, ScrollAlign.START);
    }));
  }

  private tagSwatchColor(name: string): Resource {
    switch (name) {
      case 'red': return $r('app.color.tag_red');
      case 'orange': return $r('app.color.tag_orange');
      case 'yellow': return $r('app.color.tag_yellow');
      case 'green': return $r('app.color.tag_green');
      case 'blue': return $r('app.color.tag_blue');
      case 'purple': return $r('app.color.tag_purple');
      case 'gray': return $r('app.color.tag_gray');
      case 'pink': return $r('app.color.tag_pink');
      case 'coral': return $r('app.color.tag_coral');
      case 'teal': return $r('app.color.tag_teal');
      case 'indigo': return $r('app.color.tag_indigo');
      case 'white': return $r('app.color.tag_white');
      default: return $r('app.color.tag_gray');
    }
  }

  private prStatusTint(status: string): string {
    if (status === 'open') return '#1A9A5B';
    if (status === 'merged') return '#7E57C2';
    if (status === 'closed') return '#D94A38';
    return '#7A7A76';
  }

  private async toggleMenuTag(tag: TaskOption): Promise<void> {
    const session = this.sessionPanel;
    if (!session || this.busy) return;
    const nextSelected = !tag.selected;
    this.menuTags = this.menuTags.map((t: TaskOption): TaskOption => t.id === tag.id
      ? { id: t.id, title: t.title, detail: t.detail, selected: nextSelected } : t);
    try {
      await session.tag(tag.id, nextSelected);
      hapticLight();
      const fresh = await session.tags();
      if (this.panel === 'detail' && this.sessionPanel === session) this.menuTags = fresh;
    } catch {
      const fresh = await session.tags().catch(() => this.menuTags);
      if (this.panel === 'detail' && this.sessionPanel === session) this.menuTags = fresh;
    }
  }

  private async copyMenuTaskLink(): Promise<void> {
    await this.copyTaskLink();
    this.menuLinkCopied = true;
    clearTimeout(this.menuCopyTimer);
    this.menuCopyTimer = setTimeout(() => { this.menuLinkCopied = false; }, 1500);
  }

  @Builder
  detailActionRow(label: ResourceStr, icon: Resource | undefined, image: Resource | undefined, danger: boolean, enabled: boolean, control: string, onTap: () => void) {
    Row({ space: 14 }) {
      if (image) {
        Image(image)
          .width(20)
          .height(20)
          .fillColor(danger ? '#D94A38' : '#111111')
      } else if (icon) {
        SymbolGlyph(icon)
          .fontSize(19)
          .fontColor([danger ? '#D94A38' : '#111111'])
      }
      Text(label)
        .fontSize(15.5 * this.uiScale)
        .fontWeight(500)
        .fontColor(danger ? '#D94A38' : '#0F0F0F')
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .layoutWeight(1)
    }
    .id(control)
    .width('100%')
    .constraintSize({ minHeight: 50 })
    .padding({ left: 16, right: 16, top: 8, bottom: 8 })
    .opacity(enabled ? 1 : 0.4)
    .onClick(() => {
      if (enabled) onTap();
    })
  }

  private openChild(next: string): void {
    this.parentPanel = this.panel;
    this.childPanel = next;
    this.panel = next;
  }
  private goalLabel():ResourceStr {
    switch (this.view.goalStatus) {
      case 'active': return $r('app.string.goal_active');
      case 'paused': return $r('app.string.goal_paused');
      case 'blocked': return $r('app.string.goal_blocked');
      case 'complete': return $r('app.string.goal_complete');
      case 'budgetLimited': return $r('app.string.goal_capped');
      case 'usageLimited': return $r('app.string.goal_quota');
      default: return this.view.goalStatus || '';
    }
  }
  private openAddMenu():void {
    this.notice = '';
    this.panel = 'attachments';
    this.modes = {plan:false,collab:!!this.view.collabActive};
    if (!this.view.taskTools || this.creating || !this.view.linked) return;
    const task = this.view.task, host = this.view.device;
    this.workspace.taskActions().modes().then((choices:ModeChoices) => {
      if (task === this.view.task && host === this.view.device && this.panel === 'attachments') this.modes = choices;
    }).catch(() => {});
  }
  private openAction(kind: string): void {
    if (kind === 'queue' && this.inlineQueueEditId) this.clearInlineQueueEdit(true);
    this.homeProjectEditor = undefined;
    this.sessionPanel = this.workspace.taskActions();
    this.openChild('x-' + kind);
  }
  private async copyTaskLink(): Promise<void> {
    const value = this.workspace.taskActions().link();
    await pasteboard.getSystemPasteboard().setData(pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN,value));
    hapticLight();
    this.getUIContext().getPromptAction().showToast({message:$r('app.string.copied')});
  }
  private confirmAction(title: Resource, message: ResourceStr, action: () => Promise<void>): void {
    const task = this.view.task, host = this.view.device;
    this.getUIContext().showAlertDialog({title, message, primaryButton:{value:$r('app.string.cancel'),action:() => {}},
      secondaryButton:{value:title,action:() => { if (task === this.view.task && host === this.view.device) this.run(action); }}});
  }
  private async messageAction(row: Item, action: string): Promise<void> {
    const session = this.workspace.taskActions();
    if (action === 'side') { await session.openSide('',(row.messageText || row.title).slice(0,4000)); return; }
    if (action === 'delete') {
      this.confirmAction($r('app.string.session_delete_message'),$r('app.string.session_delete_confirm'),() => session.removeMessage(row.id));
    } else if (action === 'rewind') {
      const impact = await session.previewRewind(row.id);
      this.sessionPanel = session;
      this.rewindImpact = impact;
      this.rewindRowId = row.id;
      this.openChild('x-rewind');
    }
  }
  private isRowSnoozed(item?: Item): boolean {
    if (!item?.snoozedUntil) return false;
    const ms = Date.parse(item.snoozedUntil);
    return Number.isFinite(ms) && ms > Date.now();
  }
  private compactCurrentTask(): void {
    const session = this.workspace.taskActions();
    this.confirmAction($r('app.string.session_compact'), $r('app.string.session_compact_confirm'), async () => {
      await session.compact();
      this.panel = '';
      this.getUIContext().getPromptAction().showToast({ message: $r('app.string.session_compact_done') });
    });
  }
  private currentTaskItem(): Item | undefined {
    return this.view.tasks.find((r: Item) => r.id === this.view.task)
      || (this.view.taskItem?.id === this.view.task ? this.view.taskItem : undefined);
  }
  private async currentTaskAction(action: string): Promise<void> {
    const item = this.currentTaskItem();
    if (!item) return;
    const scoped: Item = { id:item.id, title:item.title, host:this.view.device };
    await this.updateHomeTask(scoped,action);
    this.panel = '';
  }

  private async openTaskLink(url: string): Promise<void> {
    if (/^(?:cindy|cindycn|xdt-maker):\/\/session\//i.test(url)) {
      const parsed = parseSessionLinkTarget(url);
      if (parsed && parsed.sessionId === this.view.task && parsed.messageClientId) {
        const index = this.view.messages.findIndex((r: Item) => r.clientId === parsed.messageClientId || r.id === parsed.messageClientId);
        if (index >= 0) {
          this.historyPosition.following = false;
          this.scroll.scrollToIndex(index + (this.hasTopHistoryItem() ? 1 : 0), true, ScrollAlign.CENTER);
          return;
        }
      }
      await this.workspace.openHostTask(this.view.device || this.view.cloudCompanion?.host || '', url);
      return;
    }
    if (/^(?:cindy|cindycn|xdt-maker):\/\//i.test(url)) return;
    if (/^https?:\/\//i.test(url)) { await this.openPolicy(url); return; }
    if (/^(?:xdt-image|xdt-video|xdt-audio|cindy-media):\/\//i.test(url)) {
      if (!this.view.linked) {
        this.getUIContext().getPromptAction().showToast({ message: $r('app.string.task_file_unavailable') });
        return;
      }
      const clean = url.split(/[?#]/)[0];
      const name = clean.split(/[\\/]/).filter((s: string) => !!s).pop() || '媒体';
      const visual = fileVisual({ name });
      const isImage = /^xdt-image:\/\//i.test(url) || visual === 'image';
      const isVideo = /^xdt-video:\/\//i.test(url) || visual === 'video';
      const isAudio = /^xdt-audio:\/\//i.test(url) || visual === 'audio';
      this.openMessagePreview({ id: '', title: '' }, {
        path: url,
        name,
        image: isImage,
        mimeType: isImage ? 'image/*' : isVideo ? 'video/*' : isAudio ? 'audio/*' : '',
        messageId: 'link:' + url,
      }, this.workspace.cachedThumbnail(url));
      return;
    }
    const workdir = this.view.taskDirectory || this.view.taskWorkdir || '';
    const target = messageFileTarget(url, workdir, true);
    if (!this.view.linked || !target) {
      this.getUIContext().getPromptAction().showToast({ message: $r('app.string.task_file_unavailable') });
      return;
    }
    if (target.type === 'file' && target.absPath) {
      const visual = fileVisual({ name: target.name });
      const isDirectMedia = visual === 'image' || visual === 'video' || visual === 'audio';
      const isBinaryDownload = !/\.pdf$/i.test(target.name) && (isBinaryFilePath(target.name) ||
        ['archive', 'database', 'sheet', 'slide', 'document'].includes(visual));
      if (isDirectMedia || isBinaryDownload) {
        const mediaUrl = absFileMediaUrl(target.absPath, {
          workdir,
          ssh: this.view.taskRemoteHostId,
          task: this.view.task,
          baseDir: !target.outsideWorkdir && workdir ? workdir : undefined,
        });
        this.openMessagePreview({ id: '', title: '' }, {
          path: mediaUrl,
          name: target.name,
          image: visual === 'image',
          mimeType: visual === 'image' ? 'image/*' : visual === 'video' ? 'video/*' : visual === 'audio' ? 'audio/*' : '',
          messageId: 'link:' + mediaUrl,
        }, this.workspace.cachedThumbnail(mediaUrl));
        return;
      }
    }
    this.linkedFile = target; this.panel = 'task-files';
  }

  private endSearch():void { this.taskSearchOpen=false; this.taskQuery=''; this.searchHit=''; this.searchIds=[]; }
  @Builder
  searchToolbar() {
    Column() {
      Row({space:2}) {
        Search({value:this.taskQuery,placeholder:$r('app.string.search_session')}).id('session-search-input').layoutWeight(1)
          .onChange((q:string)=>this.findInTask(q))
        Text(this.taskQuery.trim() ? (this.searchHit ? this.searchIds.indexOf(this.searchHit)+1 : 0)+' / '+this.searchIds.length : '')
          .fontSize(12*this.uiScale).fontColor($r('app.color.muted'))
        IconAction({icon:$r('sys.symbol.chevron_up'),label:$r('app.string.previous_match'),controlId:'previous-match',
          available:!!this.searchIds.length,onTap:()=>this.findInTask(this.taskQuery,-1)})
        IconAction({icon:$r('sys.symbol.chevron_down'),label:$r('app.string.next_match'),controlId:'next-match',
          available:!!this.searchIds.length,onTap:()=>this.findInTask(this.taskQuery,1)})
        IconAction({icon:$r('sys.symbol.xmark'),label:$r('app.string.close'),controlId:'close-session-search',onTap:()=>this.endSearch()})
      }.width('100%')
      if (this.view.hasOlder && this.view.linked) {
        Button($r('app.string.older')).id('search-earlier').height(36).fontSize(13*this.uiScale).backgroundColor(Color.Transparent)
          .fontColor($r('app.color.muted')).onClick(()=>this.run(async()=>{await this.workspace.older(); if(this.taskSearchOpen) this.findInTask(this.taskQuery);}))
      }
    }.width('100%').padding({ left: 8, right: 8, top: 4, bottom: 4 })
      .backdropBlur(30)
      .backgroundColor($r('app.color.glass_surface_strong'))
      .borderRadius(18)
      .borderWidth(0.75)
      .borderColor($r('app.color.glass_rim'))
      .shadow({ radius: 12, color: $r('app.color.glass_shadow'), offsetY: 3 })
      .transition(topBarTransition())
  }

  private findInTask(query: string, step: number = 0): void {
    const ids = this.workspace.searchTask(query);
    let i = ids.indexOf(this.searchHit);
    i = query !== this.taskQuery || i < 0 ? 0 : (i + step + ids.length) % ids.length;
    this.taskQuery = query; this.searchIds = ids; this.searchHit = ids[i] || '';
    if (!this.searchHit) return;
    const index = this.view.messages.findIndex((row: Item) => row.id === this.searchHit);
    if (index < 0) return;
    this.historyPosition.following = false;
    this.scroll.scrollToIndex(index + (this.hasTopHistoryItem() ? 1 : 0), false, ScrollAlign.CENTER);
  }

  private jumpFromQuestion(clientId: string): void {
    const id = this.workspace.revealQuestionMessage(clientId);
    const index = this.view.messages.findIndex((row: Item) => row.id === id);
    if (index < 0) {
      this.getUIContext().getPromptAction().showToast({ message: $r('app.string.room_quote_outside') });
      return;
    }
    this.historyPosition.following = false;
    this.historyPosition.away = true;
    this.questionHit = id;
    const task = this.view.task;
    setTimeout(() => {
      if (task !== this.view.task || this.questionHit !== id) return;
      const target = this.view.messages.findIndex((row: Item) => row.id === id);
      if (target >= 0) this.scroll.scrollToIndex(target + (this.hasTopHistoryItem() ? 1 : 0), false, ScrollAlign.CENTER);
    }, 0);
    clearTimeout(this.questionHitTimer);
    this.questionHitTimer = setTimeout(() => { this.questionHit = ''; }, 1800);
  }

  private async submitFollowUp(item: Item, drafts: FollowUpAnswer[]): Promise<void> {
    const task = this.view.task;
    const active = await this.workspace.sendQuestionFollowUp(task, item.id, drafts);
    if (active && this.view.task === task) {
      const index = this.view.cards.findIndex((card: Card) => card.id === active);
      if (index >= 0) { this.cardIndex = index; this.revealQuestion++; }
    }
  }

  private hasTopHistoryItem(): boolean {
    return this.view.hasOlder && (this.view.linked || !!this.view.reconnecting) && (this.view.messages.length > 0 || this.loadingOlder);
  }

  private clearInlineQueueEdit(release: boolean = true): void {
    const session = this.inlineQueueSession;
    this.inlineQueueEditId = '';
    this.inlineQueueEditInitial = '';
    this.inlineQueueSession = undefined;
    if (release && session) {
      session.endQueueEdit().catch(() => {});
    }
  }

  private visibleQueuedRows(): QueuedRow[] {
    if (this.sharingRows || !this.view.queue?.length) return [];
    const seen = new Set<string>();
    for (const msg of this.view.messages) {
      if (msg.clientId) seen.add(msg.clientId);
      if (msg.id) seen.add(msg.id);
    }
    return this.view.queue.filter((row: QueuedRow) => !!row.id && !seen.has(row.id));
  }

  private visibleSendingRow(): SendingRow | undefined {
    const sending = this.view.sendingMessage;
    if (this.sharingRows || !sending?.id || this.view.delivery) return undefined;
    if (this.view.queue?.some((row: QueuedRow) => row.id === sending.id)) return undefined;
    if (this.view.messages.some((msg: Item) => msg.clientId === sending.id || msg.id === sending.id)) return undefined;
    return sending;
  }

  private heldOnlyQueueCount(): number {
    const queued = this.visibleQueuedRows();
    if (!queued.length || this.view.paused) return 0;
    return queued.every((r: QueuedRow) => !!r.held) ? queued.length : 0;
  }

  private hasInlineQueueBanner(): boolean {
    const queued = this.visibleQueuedRows();
    return queued.length > 0 && (this.view.paused || this.heldOnlyQueueCount() > 0 || (!!this.view.steerUnsupported && this.view.running));
  }

  private tailHistoryItemCount(): number {
    return this.visibleQueuedRows().length + (this.visibleSendingRow() ? 1 : 0) + (this.hasInlineQueueBanner() ? 1 : 0) + (this.view.taskError && !this.sharingRows ? 1 : 0);
  }

  private lastTaskItem(): number {
    return this.historySource.totalCount() - 1 + (this.hasTopHistoryItem() ? 1 : 0) + this.tailHistoryItemCount();
  }

  private locateQuotedMessage(clientId: string): void {
    const index = this.view.messages.findIndex((r: Item) => r.clientId === clientId);
    if (index >= 0) {
      this.historyPosition.following = false;
      this.scroll.scrollToIndex(index + (this.hasTopHistoryItem() ? 1 : 0), true, ScrollAlign.CENTER);
    } else {
      this.getUIContext().getPromptAction().showToast({ message: $r('app.string.room_quote_outside') });
    }
  }

  private beginInlineQueueEdit(id: string): void {
    this.run(async () => {
      if (this.inlineQueueSession) await this.inlineQueueSession.endQueueEdit().catch(() => {});
      const session = this.workspace.taskActions();
      const text = await session.editQueue(id);
      this.inlineQueueSession = session;
      this.inlineQueueEditInitial = text;
      this.inlineQueueEditId = id;
    });
  }

  private saveInlineQueueEdit(id: string, text: string): void {
    this.run(async () => {
      const session = this.inlineQueueSession;
      if (!session || this.inlineQueueEditId !== id) return;
      await session.saveQueue(id, text);
      this.clearInlineQueueEdit(false);
    });
  }

  private cancelInlineQueueEdit(): void {
    this.run(async () => {
      const session = this.inlineQueueSession;
      this.clearInlineQueueEdit(false);
      if (session) await session.endQueueEdit();
    });
  }

  private runInlineQueueAction(id: string, action: string): void {
    this.run(async () => {
      const session = this.workspace.taskActions();
      const stillQueued = await session.moveQueue(id, action);
      if (stillQueued && action === 'steer') {
        this.getUIContext().getPromptAction().showToast({ message: $r('app.string.queue_kept') });
      }
    });
  }

  private captureHistoryAnchor(nextState: ViewState, tailChanged: boolean): HistoryScrollAnchor | undefined {
    if (!this.historyRevealed || this.historyPosition.following || !nextState.task || nextState.task !== this.view.task ||
      !this.view.messages.length || !nextState.messages.length) {
      return undefined;
    }
    const oldTop = this.hasTopHistoryItem() ? 1 : 0;
    const newTop = (nextState.hasOlder && nextState.linked && (nextState.messages.length > 0 || this.loadingOlder)) ? 1 : 0;
    const headChanged = oldTop !== newTop ||
      this.view.messages[0]?.id !== nextState.messages[0]?.id ||
      (nextState.messages.length > this.view.messages.length && !tailChanged);
    if (!headChanged) return undefined;
    const firstIdx = Math.max(oldTop, this.visibleStartIndex);
    const lastIdx = Math.min(oldTop + this.view.messages.length - 1, Math.max(this.visibleEndIndex, firstIdx + 8));
    for (let listIdx = firstIdx; listIdx <= lastIdx; listIdx++) {
      const msg = this.view.messages[listIdx - oldTop];
      if (!msg) continue;
      const newMsgIdx = nextState.messages.findIndex((r: Item) => r.id === msg.id);
      if (newMsgIdx < 0) continue;
      try {
        const rect = this.scroll.getItemRect(listIdx);
        if (rect.height > 0) {
          return { id: msg.id, oldListIdx: listIdx, newListIdx: newMsgIdx + newTop, savedY: rect.y, taskId: nextState.task };
        }
      } catch {}
    }
    return undefined;
  }

  private restoreHistoryAnchor(anchor: HistoryScrollAnchor): void {
    const rev = ++this.anchorRevision;
    this.getUIContext().postFrameCallback(new AfterEditorLayout(() => {
      if (rev !== this.anchorRevision || this.view.task !== anchor.taskId || this.historyPosition.following) return;
      const msgIdx = this.view.messages.findIndex((r: Item) => r.id === anchor.id);
      if (msgIdx < 0) return;
      const targetIdx = msgIdx + (this.hasTopHistoryItem() ? 1 : 0);
      try {
        const nowRect = this.scroll.getItemRect(targetIdx);
        if (nowRect.height > 0) {
          const drift = nowRect.y - anchor.savedY;
          if (Math.abs(drift) <= 6) return;
          if (Math.abs(drift) <= 400) {
            this.scroll.scrollBy(0, drift);
            return;
          }
        }
        this.scroll.scrollToIndex(targetIdx, false, ScrollAlign.START);
        this.getUIContext().postFrameCallback(new AfterEditorLayout(() => {
          if (rev !== this.anchorRevision || this.view.task !== anchor.taskId || this.historyPosition.following) return;
          try {
            const aligned = this.scroll.getItemRect(targetIdx);
            if (aligned.height > 0 && Math.abs(aligned.y - anchor.savedY) > 4) {
              this.scroll.scrollBy(0, aligned.y - anchor.savedY);
            }
          } catch {}
        }));
      } catch {}
    }));
  }

  private loadOlderHistory(): void {
    if (this.loadingOlder || !this.view.hasOlder || !this.view.linked || !this.view.task) return;
    const task = this.view.task;
    this.loadingOlder = true;
    this.olderCooldownActive = true;
    this.workspace.older().catch((error: Error) => {
      if (this.view.task === task) {
        this.notice = error.message || this.getUIContext().getHostContext()!.resourceManager.getStringSync($r('app.string.operation_failed').id);
      }
    }).finally(() => {
      if (this.view.task === task) {
        this.loadingOlder = false;
        clearTimeout(this.olderCooldownTimer);
        this.olderCooldownTimer = setTimeout(() => {
          this.olderCooldownActive = false;
          this.pulledHistory = false;
        }, 450);
      }
    });
  }

  private shareable(item:Item):boolean {
    return (item.role === 'user' || item.role === 'assistant') && !!(item.messageText || item.title || item.media?.length);
  }
  private selectRow(id:string,on:boolean):void {
    if (on !== this.selectedRows.includes(id)) this.selectedRows = on ? [...this.selectedRows,id] : this.selectedRows.filter((v:string) => v !== id);
  }
  @Builder
  poster(items:Item[]) {
    Column({space:14}) {
      Text(this.headerTitle()).fontWeight(FontWeight.Bold).fontColor($r('app.color.ink')).width('100%')
      ForEach(items,(row:Item) => {
        HistoryMessage({item:row,cards:this.workspace.answerCards(),linked:this.view.linked,sizes:this.attachmentSizes,
          loadImage:(f:MediaInfo,visible:() => boolean,refresh:boolean) => this.workspace.thumbnail(f,visible,refresh)})
      },(row:Item) => row.id)
    }.width(360).padding(16).backgroundColor($r('app.color.canvas'))
  }
  private async exportRows():Promise<void> {
    const task = this.view.task, device = this.view.device;
    const items = this.view.messages.filter((r:Item) => this.shareable(r) && this.selectedRows.includes(r.id));
    if (!items.length) return;
    const current = ():boolean => this.sharingRows && this.view.task === task && this.view.device === device;
    const ui = this.getUIContext();
    const inline = galleryItems(items);
    for (let offset=0; offset<inline.length && current(); offset+=3) {
      await Promise.all(inline.slice(offset,offset+3).map((f:MediaInfo) => this.workspace.thumbnail(f,current,false)));
    }
    if (!current()) return;
    const height = items.reduce((total:number,row:Item) => total + 64 + 220*(row.media?.length || 0) +
      (row.messageText || row.title).split('\n').reduce((sum:number,line:string) => sum + Math.max(1,Math.ceil(line.length/17))*24*this.messageScale,0),64);
    if (height*360>12000000) throw new Error(ui.getHostContext()!.resourceManager.getStringSync($r('app.string.share_too_long').id));
    const scale = Math.min(1,Math.sqrt(12000000/(ui.vp2px(360)*ui.vp2px(height))));
    const pixels = await ui.getComponentSnapshot().createFromBuilder(() => this.poster(items),350,true,{scale:scale});
    await sharePixels(ui,pixels,current);
    if (current()) { this.sharingRows = false; this.selectedRows = []; }
  }
  private historyEdgeBlurStops(): FractionStop[] {
    const h = Math.max(320, this.historyViewportHeight);
    const tFull = Math.min(0.10, 44 / h);
    const tClear = Math.min(0.18, 76 / h);
    const bClear = Math.max(tClear + 0.08, Math.min(0.92, 1 - (this.bottomDockHeight + 2) / h));
    const bFull = Math.max(bClear + 0.02, Math.min(0.985, 1 - Math.max(12, this.bottomDockHeight - 36) / h));
    return [
      [1, 0],
      [0.85, tFull],
      [0, tClear],
      [0, bClear],
      [0.85, bFull],
      [1, 1],
    ];
  }

  @Builder
  taskHistory() {
    List({ scroller: this.scroll, initialIndex: this.initialTaskIndex() }) {
      if (this.hasTopHistoryItem()) {
        ListItem() {
          if (this.loadingOlder) {
            Row({ space: 8 }) {
              LoadingProgress().width(18).height(18).color($r('app.color.muted'))
            }.width('100%').height(44).justifyContent(FlexAlign.Center).alignItems(VerticalAlign.Center)
              .transition(disclosureTransition(MOTION_FAST_MS))
          } else if (this.view.messages.length < 10) {
            Row() {
              PillAction({ label: $r('app.string.older'), available: !this.loadingOlder && !this.busy,
                onTap: () => this.loadOlderHistory() })
            }.width('100%').height(44).justifyContent(FlexAlign.Center).alignItems(VerticalAlign.Center)
          } else {
            Row().width('100%').height(44)
          }
        }
      }
      LazyForEach(this.historySource, (entry: HistoryRowEntry) => {
        ListItem() {
          TaskHistoryRow({
            entry: entry,
            sharingRows: this.sharingRows,
            selectedRows: this.selectedRows,
            searchHit: this.searchHit,
            questionHit: this.questionHit,
            hasTopItem: this.hasTopHistoryItem(),
            taskId: this.taskIdState,
            taskLinked: this.taskLinked,
            taskRunning: this.taskRunning,
            taskIsCompanion: this.taskIsCompanion,
            taskIsSharedGuest: this.taskIsSharedGuest,
            taskHasTools: this.taskHasTools,
            taskCanEditHistory: this.taskCanEditHistory,
            taskCanSide: this.taskCanSide,
            taskHasDirectory: this.taskHasDirectory,
            taskWorkdir: this.taskWorkdir,
            taskRemoteHostId: this.taskRemoteHostId,
            taskEditingMessage: this.taskEditingMessage,
            companionRow: this.titleCompanion(false),
            cards: this.workspace.answerCards(),
            sizes: this.attachmentSizes,
            isShareable: (row: Item) => this.shareable(row),
            onSelectShareRow: (id: string, on: boolean) => this.selectRow(id, on),
            onStartShare: (id: string) => { this.sharingRows = true; this.selectedRows = [id]; },
            loadCompanionAvatar: (c: Companion, v: () => boolean) => this.workspace.companionAvatar(c, v),
            onFollowUp: (row: Item, drafts: FollowUpAnswer[]) => this.submitFollowUp(row, drafts),
            onQuestionJump: (id: string) => this.jumpFromQuestion(id),
            onToggleWork: (id: string) => {
              this.historyPosition.following = false;
              animateMotion(this.getUIContext(), MOTION_BASE_MS, () => { this.workspace.toggleWork(id); });
            },
            onLocateQuote: (clientId: string) => {
              const index = this.view.messages.findIndex((r: Item) => r.clientId === clientId);
              if (index >= 0) {
                this.historyPosition.following = false;
                this.scroll.scrollToIndex(index + (this.hasTopHistoryItem() ? 1 : 0), true, ScrollAlign.CENTER);
              } else {
                this.getUIContext().getPromptAction().showToast({ message: $r('app.string.room_quote_outside') });
              }
            },
            onOpenOriginTask: (sessionId: string) => this.run(() => this.workspace.openHostTask(this.view.device, sessionId)),
            onOpenMemory: (receipt: MemoryReceiptItem) => {
              this.memoryTarget = receipt;
              this.panel = 'maker-memory';
            },
            onOpenLink: (url: string) => this.run(() => this.openTaskLink(url)),
            loadImage: (file: MediaInfo, visible: () => boolean, refresh: boolean) => this.workspace.thumbnail(file, visible, refresh),
            onPreview: (row: Item, file: MediaInfo, thumbnail: string) => this.openMessagePreview(row, file, thumbnail),
            onManageMessage: (row: Item, action: string) => this.run(() => this.messageAction(row, action)),
            onReplyCompanion: (id: string) => {
              this.workspace.quoteCompanion(id);
              this.inputOpen = true;
              this.getUIContext().getFocusController().requestFocus('composer');
            },
            messageLink: (task: string, id: string) => this.workspace.messageLink(task, id),
            onAddLink: (id: string) => { this.workspace.addReference(this.view.task, id); this.inputOpen = true; },
            onEditMessage: (task: string, id: string) => this.run(() => this.editUserMessage(task, id)),
            onForkMessage: (task: string, id: string) => this.run(() => this.workspace.forkMessage(task, id)),
          })
        }
      }, (entry: HistoryRowEntry) => this.historySource.key(entry))
      ForEach(this.visibleQueuedRows(), (qRow: QueuedRow) => {
        ListItem() {
          QueuedMessageBubble({
            row: qRow,
            running: this.view.running,
            linked: this.view.linked,
            busy: this.busy,
            editingId: this.inlineQueueEditId,
            initialEditText: this.inlineQueueEditInitial,
            onBeginEdit: (id: string) => this.beginInlineQueueEdit(id),
            onSaveEdit: (id: string, text: string) => this.saveInlineQueueEdit(id, text),
            onCancelEdit: () => this.cancelInlineQueueEdit(),
            onSteer: (id: string) => this.runInlineQueueAction(id, 'steer'),
            onMove: (id: string, dir: string) => this.runInlineQueueAction(id, dir),
            onHold: (id: string, action: string) => this.runInlineQueueAction(id, action),
            onRemove: (id: string) => this.runInlineQueueAction(id, 'remove'),
            locateQuote: (clientId: string) => this.locateQuotedMessage(clientId),
            openLink: (url: string) => this.run(() => this.openTaskLink(url)),
          })
        }
      }, (qRow: QueuedRow) => JSON.stringify([
        qRow.id, qRow.title, qRow.detail || '', qRow.synthetic ? 1 : 0, qRow.syntheticKind || '',
        qRow.steering ? 1 : 0, qRow.held ? 1 : 0, qRow.holdAction || '', qRow.edit ? 1 : 0, qRow.steer ? 1 : 0, qRow.remove ? 1 : 0, qRow.up ? 1 : 0, qRow.down ? 1 : 0,
        qRow.hint || '', this.view.running ? 1 : 0, this.view.linked ? 1 : 0, this.busy ? 1 : 0,
        this.inlineQueueEditId === qRow.id ? 1 : 0,
      ]))
      if (this.visibleSendingRow()) {
        ListItem() {
          SendingMessageBubble({
            item: this.visibleSendingRow()!,
            locateQuote: (clientId: string) => this.locateQuotedMessage(clientId),
            openLink: (url: string) => this.run(() => this.openTaskLink(url)),
          })
        }
      }
      if (this.hasInlineQueueBanner()) {
        ListItem() {
          InlineQueueBanner({
            paused: this.view.paused,
            heldCount: this.heldOnlyQueueCount(),
            steerUnsupported: !!this.view.steerUnsupported,
            running: this.view.running,
            linked: this.view.linked,
            busy: this.busy,
            onResume: () => this.run(() => this.workspace.control(true)),
          })
        }
      }
      if (this.view.taskError && !this.sharingRows) {
        ListItem() {
          TaskErrorCard({
            cardId: 'task-projection-error',
            rawError: this.view.taskError.rawError,
            reason: this.view.taskError.reason || '',
            retryable: this.view.taskError.retryable,
            dismissable: true,
            busy: this.busy,
            linked: this.view.linked,
            onRetry: () => this.run(() => this.workspace.retryTaskError()),
            onDismiss: () => this.run(() => this.workspace.clearTaskError()),
          })
        }.padding({ left: 16, right: 16, top: 14, bottom: 14 })
      }
    }.id('history').height('100%').width('100%').cachedCount(3).edgeEffect(EdgeEffect.Spring).contentStartOffset(64).contentEndOffset(this.bottomDockHeight + 18).maintainVisibleContentPosition(true)
      .linearGradientBlur(32, { fractionStops: this.historyEdgeBlurStops(), direction: GradientDirection.Bottom })
      .opacity(this.historyRevealed ? 1 : 0)
      .onAppear(() => {
        this.historyListMountCount++;
        if (!this.historyRevealed && this.view.task && (this.view.messages.length > 0 || !this.view.loadingHistory)) {
          this.scheduleHistoryReveal(this.view.task);
        }
      })
      .onDisAppear(() => {
        this.historyListMountCount = Math.max(0, this.historyListMountCount - 1);
      })
      .onAreaChange((_old: Area, area: Area) => {
        const h = Math.round(Number(area.height));
        if (h > 0 && Math.abs(h - this.historyViewportHeight) >= 4) this.historyViewportHeight = h;
        this.historyPosition.resize(this.scroll, this.lastTaskItem(), Number(area.height));
      })
      .onScrollIndex((start: number, end: number) => {
        this.visibleStartIndex = start;
        this.visibleEndIndex = end;
        const threshold = this.hasTopHistoryItem() ? 3 : 2;
        if (this.userScrolledHistory && this.historyRevealed && start <= threshold && this.lastScrollDelta <= 0 &&
          !this.historyPosition.following && !this.pulledHistory && !this.olderCooldownActive && !this.loadingOlder &&
          this.view.hasOlder && this.view.linked && this.view.messages.length >= 10) {
          this.pulledHistory = true;
          this.loadOlderHistory();
        }
      })
      .onWillScroll((offset: number, state: ScrollState, source: ScrollSource) => {
        this.historyPosition.beforeScroll(source);
        if (offset !== 0) this.lastScrollDelta = offset;
        if (source === ScrollSource.DRAG || source === ScrollSource.FLING ||
          source === ScrollSource.SCROLL_BAR || source === ScrollSource.SCROLL_BAR_FLING) {
          this.userScrolledHistory = true;
        }
        if (offset < 0 && state === ScrollState.Scroll && this.visibleStartIndex <= 2 && !this.pulledHistory &&
          !this.olderCooldownActive && !this.loadingOlder && this.view.hasOlder &&
          this.view.linked && this.scroll.currentOffset().yOffset <= 120) {
          this.pulledHistory = true;
          this.loadOlderHistory();
        }
      }).onDidScroll((delta: number) => { this.historyPosition.measure(this.scroll, this.lastTaskItem(), delta); })
      .onScrollStop(() => { if (!this.loadingOlder && !this.olderCooldownActive) this.pulledHistory = false; }).onReachEnd(() => { this.historyPosition.pin(); })
  }

  @Builder
  taskContent() {
    Stack({ alignContent: Alignment.Bottom }) {
      this.taskHistory()
      if (this.showHistorySkeleton && this.view.loadingHistory && !this.view.messages.length) {
        ChatLoadingSkeleton()
      }
      Column()
        .width('100%')
        .height(Math.max(84, this.bottomDockHeight + 12))
        .linearGradient({
          direction: GradientDirection.Top,
          colors: [
            [$r('app.color.glass_edge_bottom_fade'), 0],
            [$r('app.color.glass_header_tint'), 0.52],
            [$r('app.color.glass_edge_fade_clear'), 1],
          ],
        })
        .hitTestBehavior(HitTestMode.None)
      if (this.historyPosition.away || this.historyPosition.unread) {
        Row() {
          JumpToBottomButton({ unread: this.historyPosition.unread, bottomInset: this.bottomDockHeight + 10,
            rightInset: this.composerInset + 6,
            onTap: () => { this.historyPosition.jump(this.scroll, this.lastTaskItem()); } })
            .transition(floatingButtonTransition())
        }.width('100%').justifyContent(FlexAlign.End).hitTestBehavior(HitTestMode.Transparent)
      }
      Column({ space: 8 }) {
        if (this.view.delivery) {
          Column({ space: 4 }) {
            if (this.view.pendingLabel) { Text(this.view.pendingLabel).fontSize(16 * this.messageScale).maxLines(2).textOverflow({ overflow: TextOverflow.Ellipsis }) }
            Text(this.view.delivery).fontSize(13 * this.uiScale).fontColor($r('app.color.warning'))
            PillAction({ label: this.view.editRecoverable ? $r('app.string.message_edit_recover') : this.view.retryable ? $r('app.string.retry_last') : $r('app.string.verify_delivery'),
              available: !this.busy && this.view.linked, onTap: () => this.run(() => this.view.editRecoverable ? this.workspace.recoverMessageEdit() : this.view.retryable ? this.workspace.retryOriginal() : this.workspace.checkDelivery()) })
          }.alignSelf(ItemAlign.End).padding(10)
            .backdropBlur(28)
            .backgroundColor($r('app.color.glass_surface_strong'))
            .borderWidth(0.75).borderColor($r('app.color.glass_rim')).borderRadius(16)
        }
        if (this.view.cards.length && !this.sharingRows) {
          if (this.view.cards.length > 1) {
            Button((this.cardIndex + 1).toString() + ' / ' + this.view.cards.length.toString()).fontSize(16 * this.uiScale).accessibilityText($r('app.string.other_requests'))
              .onClick(() => { this.cardIndex = (this.cardIndex + 1) % this.view.cards.length; })
          }
          ForEach(this.view.cards.slice(this.cardIndex, this.cardIndex + 1), (card: Card) => {
            if (card.kind === 'ask_user_question') {
              TaskQuestionForm({ card: this.view.cards[this.cardIndex], reveal: this.revealQuestion, jump: (id: string) => this.jumpFromQuestion(id), available: !this.busy && this.view.linked,
                edit: (key: string, value: string | null, selected: boolean) => this.workspace.editAnswer(card.id, key, value, selected),
                submit: () => this.run(() => this.workspace.decide(card.id, 'answer')),
                close: () => this.run(() => this.workspace.decide(card.id, 'close')) })
            } else {
              InteractionPanel({ card: this.view.cards[this.cardIndex], available: !this.busy && this.view.linked,
                openLink: (url: string) => this.run(() => this.openPolicy(url)),
                decide: (choice: string, key?: string) => this.run(() => this.workspace.decide(card.id, choice, key)) })
            }
          }, (card: Card) => card.id + (card.formIdentity || ''))
        } else {
          if (!this.sharingRows && this.view.running) {
            Row({ space: 8 }) {
              Row({ space: 6 }) {
                MessageActionGlyph({ icon: $r('app.media.task_prompt_sparkle'), glyphSize: 14, tint: $r('app.color.running') })
                Text($r('app.string.composer_thinking')).fontSize(13.5 * this.uiScale).lineHeight(18 * this.uiScale).fontWeight(FontWeight.Medium).fontColor($r('app.color.running')).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
              }
                .padding({ left: 11, right: 12, top: 6, bottom: 6 })
                .backdropBlur(28)
                .backgroundColor($r('app.color.glass_thinking_bg'))
                .borderRadius(18)
                .borderWidth(0.75)
                .borderColor($r('app.color.glass_thinking_rim'))
                .shadow({ radius: 10, color: $r('app.color.glass_thinking_shadow'), offsetY: 2 })
              Blank()
              if (this.view.metrics) {
                Button({ type: ButtonType.Capsule }) { WorkElapsed({ metrics: this.view.metrics }) }
                  .id('task-token-rate').padding({ left: 12, right: 12 }).height(31)
                  .backdropBlur(28)
                  .backgroundColor($r('app.color.glass_surface'))
                  .borderWidth(0.75)
                  .borderColor($r('app.color.glass_rim'))
                  .shadow({ radius: 10, color: $r('app.color.glass_shadow'), offsetY: 2 })
                  .accessibilityText($r('app.string.session_rate')).onClick(() => this.openAction('rate'))
              }
            }.id('task-run-status').width('100%').padding({ left: 2, right: 2 }).alignItems(VerticalAlign.Center)
          } else if (!this.sharingRows && this.view.prompt && !this.panel && !this.busy) {
            Row() {
              Button({ type: ButtonType.Capsule }) {
                Row({ space: 8 }) {
                  MessageActionGlyph({ icon: $r('app.media.task_prompt_sparkle'), glyphSize: 18 })
                  Text(this.view.prompt).fontSize(14 * this.uiScale).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis }).layoutWeight(1).fontColor($r('app.color.ink'))
                }.padding({ left: 14 })
              }.id('task-prompt').backgroundColor(Color.Transparent).layoutWeight(1).height(44)
                .onClick(() => { if (this.workspace.acceptPrompt()) { this.inputOpen = true; this.getUIContext().getFocusController().requestFocus('composer'); } })
              IconAction({ icon: $r('sys.symbol.xmark'), label: $r('app.string.task_prompt_dismiss'), controlId: 'task-prompt-dismiss', onTap: () => this.workspace.dismissPrompt() })
            }.width('100%').borderRadius(24)
              .backdropBlur(28)
              .backgroundColor($r('app.color.glass_surface'))
              .borderWidth(0.75).borderColor($r('app.color.glass_rim'))
              .shadow({ radius: 10, color: $r('app.color.glass_shadow'), offsetY: 2 })
          }
          if (!this.sharingRows && (this.view.taskTools || !!this.view.taskCompanion) && (this.view.queue?.length || 0) > 1) {
            OptionRow({label:$r('app.string.queue_count',this.view.queue!.length),value:'',control:'task-queue',action:() => this.openAction('queue')})
          }
          if (!this.sharingRows && this.paletteText && this.paletteText === this.view.draft && !this.panel) { this.inlinePalette() }
          if (!this.sharingRows && this.view.goalTitle && (this.view.taskTools || !!this.view.taskCompanion)) {
            OptionRow({label:this.view.goalTitle,value:this.goalLabel(),leadingIcon:$r('sys.symbol.flag'),control:'task-goal-bar',action:() => this.openAction('goal')})
          }
          if (!this.sharingRows && this.view.safetyRefusal && !this.view.running) {
            Row({ space: 10 }) {
              Text($r('app.string.safety_refusal_notice'))
                .fontSize(13 * this.uiScale)
                .lineHeight(19 * this.uiScale)
                .fontColor($r('app.color.ink'))
                .layoutWeight(1)
              PillAction({
                label: $r('app.string.safety_switch_retry'),
                prominent: true,
                available: !this.busy && this.view.linked,
                onTap: () => {
                  this.safetySwitchPending = true;
                  this.run(() => this.showChoices('model'));
                },
              }).id('safety-switch-retry')
            }
              .id('safety-refusal-banner')
              .width('100%')
              .padding({ left: 12, right: 10, top: 8, bottom: 8 })
              .backdropBlur(28)
              .backgroundColor($r('app.color.glass_surface_strong'))
              .borderRadius(16)
              .borderWidth(0.75)
              .borderColor($r('app.color.glass_rim'))
              .alignItems(VerticalAlign.Center)
          }
          if (!this.sharingRows && this.view.taskTools && this.taskPrLinks.length > 0) {
            PrStatusCapsule({
              prs: this.taskPrLinks,
              onOpenPr: (url: string) => this.run(() => this.openPolicy(url)),
              onManagePrs: () => this.openAction('prs'),
            })
          }
          if (this.sharingRows) {
            Row({space:8}) {
              PillAction({label:$r('app.string.cancel'),onTap:() => { this.sharingRows = false; this.selectedRows = []; }}).id('share-cancel')
              PillAction({label:$r('app.string.share_select_all'),onTap:() => {
                const ids = this.view.messages.filter((r:Item) => this.shareable(r)).map((r:Item) => r.id);
                this.selectedRows = ids.every((id:string) => this.selectedRows.includes(id)) ? [] : ids;
              }}).id('share-all')
              PillAction({label:$r('app.string.share_export',this.selectedRows.length),available:this.selectedRows.length>0 && !this.busy,prominent:true,onTap:() => this.run(() => this.exportRows())}).id('share-export')
            }.width('100%').justifyContent(FlexAlign.SpaceBetween)
          } else {
            Column({ space: 0 }) {
              this.composer()
            }.width('100%')
          }
        }
      }.width('100%').padding({ left: this.composerInset, right: this.composerInset, bottom: 4 })
        .onAreaChange((_old: Area, area: Area) => {
          const h = Math.round(Number(area.height));
          if (h > 0 && Math.abs(h - this.bottomDockHeight) >= 2) this.bottomDockHeight = h;
        })
    }.width('100%').layoutWeight(1)
  }

  @Builder
  consentRow() {
    Row({ space: 2 }) {
      Checkbox().select(this.consent).accessibilityText($r('app.string.consent'))
        .selectedColor($r('app.color.action')).onChange((value: boolean) => { this.consent = value; })
      Text($r('app.string.agree')).fontSize(13 * this.uiScale).fontColor($r('app.color.muted'))
      Text($r('app.string.terms')).fontSize(13 * this.uiScale).fontColor($r('app.color.ink')).height(44)
        .decoration({ type: TextDecorationType.Underline }).onClick(() => this.run(() => this.openPolicy(TERMS_URL)))
      Text($r('app.string.and')).fontSize(13 * this.uiScale).fontColor($r('app.color.muted'))
      Text($r('app.string.privacy')).fontSize(13 * this.uiScale).fontColor($r('app.color.ink')).height(44)
        .decoration({ type: TextDecorationType.Underline }).onClick(() => this.run(() => this.openPolicy(PRIVACY_URL)))
    }.width('100%').justifyContent(FlexAlign.Center)
  }

  private async requestCode(): Promise<void> {
    await this.workspace.code('+86' + this.phone);
    this.codeSent = true; this.resend = 60;
    clearInterval(this.resendTimer);
    const until = Date.now() + 60000;
    this.resendTimer = setInterval(() => {
      this.resend = Math.max(0, Math.ceil((until - Date.now()) / 1000));
      if (!this.resend) clearInterval(this.resendTimer);
    }, 500);
  }

  private submitPhone(): void {
    if (this.codeSent) {
      this.run(async () => { await this.workspace.login('+86' + this.phone, this.otp); this.otp = ''; this.phone = ''; this.codeSent = false; });
    } else if (this.consent) { this.run(() => this.requestCode()); }
    else {
      this.getUIContext().showAlertDialog({ message: $r('app.string.agreement_title'),
        primaryButton: { value: $r('app.string.cancel'), action: () => {} },
        secondaryButton: { value: $r('app.string.agree_continue'), action: () => {
          this.consent = true; this.run(() => this.requestCode());
        } } })
    }
  }

  aboutToDisappear(): void {
    this.homeNetwork.stop();
    this.clearInlineQueueEdit(true);
    clearTimeout(this.questionHitTimer);
    clearTimeout(this.skeletonTimer);
    this.skeletonTimer = -1;
    this.dismissPalette();
    if (this.environmentListener !== undefined) {
      this.getUIContext().getHostContext()?.getApplicationContext().off('environment', this.environmentListener);
      this.environmentListener = undefined;
    }
    this.resetEditorSelection();
    this.appWindow?.off('keyboardHeightChange', this.keyboardChanged);
    this.appWindow?.off('avoidAreaChange', this.areaChanged);
    this.appWindow?.off('windowSizeChange', this.windowSizeChanged);
    this.appWindow = undefined;
    clearInterval(this.resendTimer);
    clearInterval(this.voiceTimer);
    clearTimeout(this.olderCooldownTimer);
    clearTimeout(this.homeRefreshTimer);
    clearTimeout(this.splashReleaseTimer);
    clearTimeout(this.splashSpinnerTimer);
    clearTimeout(this.splashWatchdogTimer);
    this.splashReleaseTimer = -1;
    this.splashSpinnerTimer = -1;
    this.splashWatchdogTimer = -1;
    this.scrollRevision++;
    this.scrollPendingTask = '';
  }

  private u(px: number): number { return px * this.loginWidth / 750; }

  @Builder
  otpInput() {
    TextInput({ placeholder: $r('app.string.sms'), text: this.otp }).fontSize(16 * this.uiScale).id('otp').type(InputType.Number)
      .maxLength(6).inputFilter('[0-9]').textAlign(TextAlign.Center).height(this.u(80))
      .onChange((value: string) => { this.otp = value; })
  }

  @Builder
  loginForm() {
    Stack({ alignContent: Alignment.TopStart }) {
      Column() {
        Text(this.enterprise ? $r('app.string.sso_org') : this.codeSent ? $r('app.string.phone_code_title') : $r('app.string.app_login'))
          .fontSize(this.u(32) * this.uiScale).fontWeight(FontWeight.Bold).fontColor($r('app.color.ink')).margin({ top: this.u(31) })
        if (this.enterprise || this.codeSent) {
          Text(this.enterprise ? $r('app.string.org_hint') : '+86 ' + this.phone).fontSize(this.u(20) * this.uiScale).lineHeight(this.u(25) * this.uiScale)
            .fontColor($r('app.color.muted')).maxLines(2).textAlign(TextAlign.Center).width('79.41%')
        }
      }.width('100%')
      if (this.enterprise || this.codeSent) {
        IconAction({ icon: $r('sys.symbol.chevron_left'), label: $r('app.string.back'), controlId: 'login-back', onTap: () => { this.onBackPress(); } })
      }
      Column() {
        if (this.enterprise) {
          TextInput({ placeholder: $r('app.string.org_id'), text: this.org }).fontSize(16 * this.uiScale).id('org').height(this.u(80)).enabled(!this.busy)
            .onChange((value: string) => { this.org = value; this.workspace.clearMethods(); })
          Text($r('app.string.org_help')).fontSize(this.u(22) * this.uiScale).fontColor($r('app.color.muted')).margin({ top: 4 }).alignSelf(ItemAlign.Start)
        } else if (this.codeSent) { this.otpInput() }
        else {
          Row({ space: 5 }) {
            Text('+86').fontSize(this.u(28) * this.uiScale).fontWeight(FontWeight.Medium).fontColor($r('app.color.ink'))
            TextInput({ placeholder: $r('app.string.phone'), text: this.phone }).fontSize(16 * this.uiScale).id('phone').type(InputType.PhoneNumber)
              .layoutWeight(1).backgroundColor(Color.Transparent).maxLength(11).height(this.u(80))
              .onChange((value: string) => { this.phone = value; this.otp = ''; })
          }.width('100%').height(this.u(80)).padding({ left: this.u(31), right: 8 }).borderRadius(32).backgroundColor($r('app.color.chip'))
        }
      }.width('79.41%').position({ x: '10.295%', y: this.u(158) })
      Button(this.codeSent ? $r('app.string.sign_in') : $r('app.string.next_step')).fontSize(16 * this.uiScale).primaryLogin()
        .width('79.41%').height(this.u(80)).position({ x: '10.295%', y: this.u(300) })
        .enabled(!this.busy && (this.enterprise ? !!this.org.trim() : /^1[3-9][0-9]{9}$/.test(this.phone) && (!this.codeSent || /^\d{6}$/.test(this.otp))))
        .onClick(() => { if (this.enterprise) this.run(() => this.workspace.discover(this.org)); else this.submitPhone(); })
      if (this.codeSent) {
        Button(this.resend ? $r('app.string.again_in', this.resend) : $r('app.string.new_code')).height(this.u(60))
          .position({ x: '10.295%', y: this.u(238) }).backgroundColor(Color.Transparent).fontColor($r('app.color.muted')).fontSize(13 * this.uiScale)
          .enabled(!this.busy && !this.resend).onClick(() => this.run(() => this.requestCode()))
      }
    }.width('100%').height(this.u(440))
    ForEach(this.view.ssoMethods, (item: Item) => {
      PillAction({ label: item.title, available: !this.busy, onTap: () => this.run(() => this.workspace.startSSO(item.id)) })
    }, (item: Item) => item.id)
  }

  @Builder
  login() {
    Scroll() {
      Column({ space: 0 }) {
        LoginBrand({ stageWidth: this.loginWidth, stageHeight: this.loginHeight, sloganOpacity: this.loginSloganOpacity })
        Column({ space: 0 }) {
          Column({ space: 16 }) {
            if (this.view.ssoWaiting) {
              LoadingProgress().width(28).height(28)
              Text($r('app.string.sso_wait')).sectionTitle(this.uiScale)
              PillAction({ label: $r('app.string.sso_cancel'), onTap: () => this.run(() => this.workspace.cancelSSO()) })
            } else if (this.view.verification) {
              Text($r('app.string.verify_for', this.view.verification)).sectionTitle(this.uiScale)
              PillAction({ label: $r('app.string.get_code'), onTap: () => this.run(() => this.workspace.verificationCode()) })
              this.otpInput()
              Button($r('app.string.verify')).fontSize(16 * this.uiScale).primaryLogin().enabled(!this.busy && /^\d{6}$/.test(this.otp))
                .onClick(() => this.run(async () => { await this.workspace.verifyOrganization(this.otp); this.otp = ''; }))
            } else if (this.view.accounts.length) {
              Text($r('app.string.choose_account')).sectionTitle(this.uiScale)
              ForEach(this.view.accounts, (item: Item) => {
                DirectoryRow({ title: item.title, targetId: item.id, available: !this.busy, open: () => this.run(() => this.workspace.choose(item.id)) })
              }, (item: Item) => item.id)
            } else {
              this.loginForm()
              ForEach(this.view.savedAccounts||[],(item:Item)=>{
                DirectoryRow({title:item.title,targetId:item.id,available:!this.busy,open:()=>this.run(()=>this.workspace.switchAccount(item.id))})
              },(item:Item)=>item.id)
            }
            this.errorNotice()
          }.padding(this.view.ssoWaiting || this.view.verification || this.view.accounts.length ? 20 : 0).width('90.67%').borderRadius(16).backgroundColor($r('app.color.login_card'))
          if (!this.enterprise && !this.codeSent && !this.view.verification && !this.view.accounts.length && !this.view.ssoWaiting) {
            Button('SSO', { type: ButtonType.Circle }).width(44).height(44).fontSize(13 * this.uiScale).margin({ top: this.u(40) })
              .backgroundColor($r('app.color.action')).fontColor($r('app.color.on_action')).accessibilityText($r('app.string.use_sso'))
              .onClick(() => { this.enterprise = true; this.notice = ''; })
            this.consentRow()
          }
        }.width('100%').opacity(this.loginCardOpacity).translate({ y: this.loginCardOffsetY })
      }.width('100%').constraintSize({ maxWidth: 440 }).padding({ bottom: 16 })
    }.width('100%').height('100%').align(Alignment.Top).scrollBar(BarState.Off)
      .onAreaChange((_: Area, next: Area) => {
        this.loginWidth = Math.min(440, Number(next.width));
        this.loginHeight = Number(next.height);
      })
  }

  private changeScope(id: string): void {
    this.scope = id;
    this.companionsExpanded = false;

    this.workspace.setHomeScope(id);
  }

  private async selectHost(id: string): Promise<void> {
    if (this.view.device !== id) {
      if (this.view.task) await this.workspace.back();
      if (this.view.device) await this.workspace.back();
      await this.workspace.openDevice(id);
    }
    this.panel = '';
  }

  private async chooseHost(id: string): Promise<void> {
    const restoring = this.panel === 'new-host';
    const draft = restoring ? this.workspace.snapshotNew() : undefined;
    const sameHost = this.view.device === id;
    const project = this.view.device === id ? this.project : '';
    const owner = this.view.account;
    const selectingScope = this.panel === 'hosts';
    await this.selectHost(id);
    if (selectingScope && this.view.account === owner) { this.changeScope(id); }
    if (restoring && this.view.account === owner && this.view.device === id) {
      this.creating = true;
      if (!sameHost || !this.view.agent) {
        this.workspace.beginNew(draft);
        await this.workspace.configureNew();
      }
      this.project = project;
    }
  }

  private hostOffline(id: string): boolean {
    return this.view.relay !== 'online' || !!this.view.devices.find((r: Item) => r.id === id)?.offline;
  }

  private directoryOffline(id: string, data: HomeDirectoryState = this.directoryData): boolean {
    return data.relay !== 'online' || !data.devices.some((r: Item) => r.id === id && !r.offline);
  }

  private directoryHostName(id: string): string {
    const host = this.directoryData.devices.find((r: Item) => r.id === id);
    return host ? formatDeviceLabel(host, this.directoryData.devices, this.interfaceLocale) : '';
  }

  private hostConfirmedOffline(id: string, data: HomeDirectoryState = this.directoryData): boolean {
    return data.relay === 'online' && !!data.devices.find((r: Item) => r.id === id)?.offline;
  }

  private shownAvatarConnection(): string {
    return this.view.displayedAvatarConnection || this.view.avatarConnection || 'connected';
  }

  private scopedRows(sharing: boolean = false, data: HomeDirectoryState = this.directoryData): Item[] {
    const allowed = data.devices.map((r: Item) => r.id);
    return (data.homeIndex || []).filter((r: Item) => allowed.includes(r.host || ''))
      .filter((r: Item) => sharing ? !this.directoryOffline(r.host || '', data) && r.status !== 'archived' : !this.scope || this.scope === r.host);
  }

  private homeRows(page: string, data: HomeDirectoryState): Item[] {
    const sharing = page === 'share';
    const project = page === 'project' ? this.projectList : undefined;
    const query = (sharing ? this.shareQuery : project ? '' : this.query).trim().toLowerCase();
    const now = Date.now();
    const scoped = this.scopedRows(sharing, data);
    const candidates = page === 'home'
      ? scoped.concat(this.workspace.historicalWorkerRows(this.statusFilter, query, this.scope))
      : scoped;
    const rows = candidates.filter((r: Item) => page !== 'home' || matchesHomeDisplay(r, this.listOptions(data), now)).filter((r: Item) => (!project || ((!project.host || r.host === project.host) && (r.project || '') === (project.project || ''))) && (sharing || (this.statusFilter === 'all' || (page === 'home' && this.listOptions(data).inbox && this.statusFilter === 'active') || (r.status === 'archived') === (this.statusFilter === 'archived'))) &&
      (r.title + ' ' + (r.project || '') + ' ' + (r.summary || '')).toLowerCase().includes(query));
    return sortHomeRows(rows, !sharing && this.sortBy === 'created', !sharing && this.listOptions(data).priority);
  }

  private rowTime(item: Item, data: HomeDirectoryState = this.directoryData): string {
    const stamp = this.listOptions(data).inbox && item.status === 'archived' && item.archivedAt ? item.archivedAt : (item.updated || '');
    const ms = Date.parse(stamp);
    if (!Number.isFinite(ms)) return '';
    return this.buddyTime(ms);
  }

  private groupKey(item: Item): string { return JSON.stringify([item.host || '', item.project || '']); }

  private homeGroupingLabel(): Resource {
    if (this.groupDevices && this.view.devices.length > 1) {
      return this.groupProjects ? $r('app.string.computer_and_project') : $r('app.string.computer');
    }
    if (this.groupProjects) return $r('app.string.project');
    if (this.groupDialogue) return $r('app.string.dialogue');
    return $r('app.string.ungrouped');
  }

  private activeProjectOrderHost(): string {
    return this.scope || (this.view.devices.length === 1 ? this.view.devices[0].id : '');
  }

  private effectiveProjectOrder(data: HomeDirectoryState = this.directoryData): ResolvedProjectOrder {
    const opts = this.listOptions(data);
    return resolveHomeProjectOrder(opts.projectOrder, opts.manual, data.hostProjectOrders || this.view.hostProjectOrders, this.activeProjectOrderHost());
  }

  private groups(page: string, data: HomeDirectoryState = this.directoryData): HomeGroup[] {
    if (page === 'automation') {
      const target = this.automationList;
      if (!target) return [];
      const homeRows = this.homeRows('home', data);
      const liveGroups = groupHomeRows(homeRows, this.groupProjects, false, true, [], [], true, this.groupDialogue);
      let liveItems: Item[] | undefined = undefined;
      for (const group of liveGroups) {
        for (const row of group.rows) {
          if (row.automationGroup?.key === target.key) { liveItems = row.automationGroup.items; break; }
        }
        if (liveItems) break;
      }
      if (!liveItems) {
        const liveById = new Map<string, Item>();
        for (const row of homeRows) {
          if (row.host === target.host) liveById.set(row.id, row);
        }
        const remaining: Item[] = [];
        for (const item of target.items) {
          const found = liveById.get(item.id);
          if (found) remaining.push(found);
        }
        liveItems = remaining;
      }
      return groupHomeRows(liveItems, false, true, false, [], [], false, false);
    }
    const rows = this.homeRows(page, data);
    if (page === 'home' && this.listOptions(data).inbox) return inboxGroups(rows, Date.now());
    const searching = page === 'home' && !!this.query.trim();
    const groups = groupHomeRows(rows, this.groupProjects, page !== 'home', page === 'home' && (searching || this.listIsFiltered()),
      !this.groupDevices || this.scope || this.query.trim() ? [] : data.devices.map((device: Item) => device.id),
      searching ? [] : this.collapsed, page === 'home', page === 'home' && this.groupDialogue);
    const resolved = this.effectiveProjectOrder(data);
    return resolved.projectOrder === 'custom' ? orderHomeGroups(groups, resolved.manual) : groups;
  }

  private currentTask(entry: DirectoryEntry, data: HomeDirectoryState): Item {
    if (entry.task?.automationGroup) return entry.task;
    return data.tasks.get(homeTaskKey(entry.task!)) || entry.task!;
  }

  private toggleAutomationGroup(key: string): void {
    this.expandedAutomations = this.expandedAutomations.includes(key)
      ? this.expandedAutomations.filter((item: string) => item !== key)
      : this.expandedAutomations.concat(key);
  }

  private directoryEntries(page: string): DirectoryEntry[] {
    const data = this.directoryFor(page);
    const query = page === 'share' ? this.shareQuery : page === 'project' ? '' : this.query;
    const searching = !!query.trim();
    const opts = this.listOptions(data);
    const homeDisplayKey = JSON.stringify(opts);
    const collapsedKey = this.collapsed.join('\0') + '\x01' + this.expandedAutomations.join('\0');
    const minuteBucket = (opts.days || opts.inbox) ? Math.floor(Date.now() / 60000) : 0;
    const cached = this.directoryCache.get(page);
    if (cached &&
      cached.homeIndex === data.homeIndex &&
      cached.devices === data.devices &&
      cached.relay === data.relay &&
      cached.homeDisplayKey === homeDisplayKey &&
      cached.hostProjectOrders === data.hostProjectOrders &&
      cached.liveHosts === data.liveHosts &&
      cached.companions === data.companions &&
      cached.scope === this.scope &&
      cached.statusFilter === this.statusFilter &&
      cached.query === query &&
      cached.sortBy === this.sortBy &&
      cached.groupProjects === this.groupProjects &&
      cached.groupDialogue === this.groupDialogue &&
      cached.groupDevices === this.groupDevices &&
      cached.collapsedKey === collapsedKey &&
      cached.projectList === this.projectList &&
      cached.minuteBucket === minuteBucket &&
      page !== 'automation') {
      return cached.entries;
    }
    const entries: DirectoryEntry[] = [];
    for (const group of this.groups(page, data)) {
      if (group.kind === 'device') {
        entries.push({ key: group.key, kind: 'device', group, collapsed: !searching && this.collapsed.includes(group.key) });
        continue;
      }
      if (group.kind !== 'task') {
        const isCollapsed = !searching && this.collapsed.includes(group.key);
        const attention = isCollapsed ? this.groupAttention(group) : '';
        const prev = entries.length ? entries[entries.length - 1] : undefined;
        const needTop = (group.kind === 'project' || group.kind === 'dialogue') && !!prev && !prev.sectionEnd;
        if (needTop && prev && prev.kind === 'task') prev.hideDivider = true;
        entries.push({
          key: group.key,
          kind: 'heading',
          group,
          attention,
          collapsed: isCollapsed,
          topBorder: needTop,
          sectionEnd: isCollapsed || group.rows.length === 0,
        });
        if (isCollapsed) continue;
        const hasMore = (group.kind === 'project' || group.kind === 'dialogue') && (group.hiddenCount || 0) > 0;
        for (let i = 0; i < group.rows.length; i++) {
          const task = group.rows[i];
          const expandedAuto = !!(task.automationGroup && this.expandedAutomations.includes(task.automationGroup.key));
          const isLastChild = !hasMore && !expandedAuto && i === group.rows.length - 1;
          entries.push({
            key: group.kind === 'pinned' ? 'pinned:' + homeTaskKey(task) : homeTaskKey(task),
            kind: 'task',
            task,
            swipe: homeTaskSwipe(task, data, page === 'share'),
            inPinned: group.kind === 'pinned',
            hideDivider: isLastChild || expandedAuto,
            sectionEnd: isLastChild,
          });
          if (expandedAuto && task.automationGroup) {
            const collapsedChildren = collapseAutomationChildren(task.automationGroup.items, Date.now());
            for (let c = 0; c < collapsedChildren.rows.length; c++) {
              const child = collapsedChildren.rows[c];
              const lastAutoChild = !hasMore && collapsedChildren.hiddenCount === 0 && i === group.rows.length - 1 && c === collapsedChildren.rows.length - 1;
              entries.push({
                key: 'auto-child:' + task.automationGroup.key + ':' + homeTaskKey(child),
                kind: 'automationChild',
                task: child,
                swipe: homeTaskSwipe(child, data, page === 'share'),
                hideDivider: lastAutoChild,
                sectionEnd: lastAutoChild,
              });
            }
            if (collapsedChildren.hiddenCount > 0) {
              entries.push({ key: 'more-auto:' + task.automationGroup.key, kind: 'moreAutomation', automation: task.automationGroup });
            }
          }
        }
        if (hasMore) {
          entries.push({ key: 'more-' + group.key, kind: 'moreGroup', group, sectionEnd: true });
        }
        continue;
      }
      for (const task of group.rows) {
        entries.push({
          key: homeTaskKey(task),
          kind: 'task',
          task,
          swipe: homeTaskSwipe(task, data, page === 'share'),
        });
        if (task.automationGroup && this.expandedAutomations.includes(task.automationGroup.key)) {
          const collapsedChildren = collapseAutomationChildren(task.automationGroup.items, Date.now());
          for (const child of collapsedChildren.rows) {
            entries.push({
              key: 'auto-child:' + task.automationGroup.key + ':' + homeTaskKey(child),
              kind: 'automationChild',
              task: child,
              swipe: homeTaskSwipe(child, data, page === 'share'),
            });
          }
          if (collapsedChildren.hiddenCount > 0) {
            entries.push({ key: 'more-auto:' + task.automationGroup.key, kind: 'moreAutomation', automation: task.automationGroup });
          }
        }
      }
    }
    const matchedBuddies = page === 'home' && this.showsBuddies() && this.matchingCompanions().length > 0;
    if (!entries.length && !matchedBuddies) entries.push({ key: 'empty', kind: 'empty' });
    this.directoryCache.set(page, {
      homeIndex: data.homeIndex,
      devices: data.devices,
      relay: data.relay,
      homeDisplayKey,
      hostProjectOrders: data.hostProjectOrders,
      liveHosts: data.liveHosts,
      companions: data.companions,
      scope: this.scope,
      statusFilter: this.statusFilter,
      query,
      sortBy: this.sortBy,
      groupProjects: this.groupProjects,
      groupDialogue: this.groupDialogue,
      groupDevices: this.groupDevices,
      collapsedKey,
      projectList: this.projectList,
      minuteBucket,
      entries
    });
    return entries;
  }

  private async browse(path: string): Promise<void> {
    const origin = this.panel;
    const folders = await this.workspace.browse(path);
    if (this.creating && this.panel === origin) { this.folders = folders; this.panel = 'browse'; }
  }

  private rowAvailable(item: Item, data: HomeDirectoryState = this.directoryData): boolean {
    return !this.busy && (!data.sharing || !this.directoryOffline(item.host || '', data));
  }

  private basename(path: string): string { return path.split(/[\\/]/).filter((s: string) => !!s).pop() || path; }

  private startNew(loadDefaults: boolean = true): void {
    this.resetEditorSelection();
    this.project = ''; this.engine = ''; this.inputOpen = false; this.manualInputHeight = undefined;
    this.creating = true; this.panel = this.view.device && (!this.view.shareLabel || !this.hostOffline(this.view.device)) ? '' : 'new-host';
    this.workspace.beginNew();
    if (this.view.linked && loadDefaults) this.run(() => this.workspace.configureNew());
  }

  private async openRow(row: Item): Promise<void> {
    const share = this.view.shareVersion;
    if (this.creating) { this.workspace.cancelNew(); this.creating = false; }
    if (this.view.task && this.view.task !== row.id) await this.workspace.back();
    await this.selectHost(row.host || '');
    if (this.view.task !== row.id) await this.workspace.openTask(row.id);
    if (this.view.shareVersion === share) this.pickingShareTarget = false;
  }

  private async createShareTarget(): Promise<void> {
    const share = this.view.shareVersion;
    if (this.view.task) await this.workspace.back();
    if (this.view.shareVersion !== share || !this.view.shareLabel) return;
    this.pickingShareTarget = false;
    if (!this.creating) {
      this.startNew(false);
      if (this.view.linked) await this.workspace.configureNew();
    }
  }

  private applyPickerSnapshot(snap: UnifiedPickerSnapshot | null): void {
    if (!snap) return;
    this.choices = snap.options;
    this.modelFilters = snap.filters;
    this.modelSubTabs = snap.subTabs;
    this.modelPickerLegacy = !!snap.legacy;
  }

  private filteredModelChoices(): PreferenceOption[] {
    if (this.panel !== 'model' || this.modelPickerLegacy) return this.choices;
    return filterUnifiedOptions(this.choices, {
      filter: this.modelFilter,
      subTab: this.modelSubTab,
      query: this.modelQuery,
      locale: this.interfaceLocale,
    });
  }

  private scrollToSelectedModel(): void {
    const visible = this.filteredModelChoices();
    const index = visible.findIndex((opt: PreferenceOption) =>
      opt.sectionKind !== 'favorites' &&
      selectedModel(opt, this.view.model, this.view.provider, this.view.agent, this.view.agentDeviceId, this.view.modelGroupId));
    if (index > 2) {
      setTimeout(() => {
        if (this.panel === 'model') this.modelListScroller.scrollToIndex(index, false, ScrollAlign.CENTER);
      }, 60);
    }
  }

  private quotaBadgeColor(level: string): ResourceColor {
    if (level === 'critical' || level === 'empty') return $r('app.color.danger');
    if (level === 'low' || level === 'warning') return $r('app.color.warning');
    return $r('app.color.faint');
  }

  private async showChoices(kind: string): Promise<void> {
    if (kind === 'model') {
      this.panel = 'model';
      this.choices = [];
      this.modelQuery = '';
      this.modelFilter = 'all';
      this.modelSubTab = 'all';
      this.modelFilters = [];
      this.modelSubTabs = [];
      this.modelPickerLegacy = false;
      this.modelSearchFocused = false;
      this.loadingModels = true;
      try {
        const snap = await this.workspace.loadModelPicker();
        if (this.panel === 'model') {
          this.applyPickerSnapshot(snap);
          this.scrollToSelectedModel();
        }
      } finally {
        this.loadingModels = false;
      }
      return;
    }
    const origin = this.panel;
    this.choices = [];
    if (kind === 'engines') this.engineOptions = await this.workspace.engines();
    else this.choices = await this.workspace.preferences(kind);
    if ((this.creating || !!this.view.task) && this.panel === origin) this.panel = kind;
  }

  private async chooseEngine(engine: string): Promise<void> {
    await this.workspace.configureNew(engine);
    if (this.creating && this.panel === 'engines') {
      this.engine = engine;
      if (this.parentPanel === 'model') await this.showChoices('model');
      else this.panel = '';
    }
  }

  private async showModelSettings(option: PreferenceOption, fromComposer: boolean = false): Promise<void> {
    const origin = this.panel;
    const settings = await this.workspace.modelSettings(option.id);
    if (this.panel !== origin) return;
    this.settingsOption = option;
    this.modelSettings = settings;
    if (fromComposer) {
      this.parentPanel = '';
      this.childPanel = '';
      this.panel = 'model-settings';
    } else {
      this.openChild('model-settings');
    }
  }

  private async quickChangeModelParameter(option: PreferenceOption, change: ModelParameterChange): Promise<void> {
    await this.workspace.setModelParameter(option.id, change);
    const snap = this.workspace.modelPickerSnapshot();
    if (snap) this.applyPickerSnapshot(snap);
  }

  private async changeModelParameter(change: ModelParameterChange): Promise<void> {
    const option = this.settingsOption;
    if (!option) return;
    try {
      const settings = await this.workspace.setModelParameter(option.id, change);
      const snap = this.workspace.modelPickerSnapshot();
      if (snap) {
        this.applyPickerSnapshot(snap);
        const updated = snap.options.find((o: PreferenceOption) => o.id === option.id || (o.provider === option.provider && o.canonicalModelId && o.canonicalModelId === option.canonicalModelId));
        if (updated) this.settingsOption = updated;
      }
      if (this.panel === 'model-settings') this.modelSettings = settings;
    } catch (error) {
      if (this.panel === 'model-settings' && this.settingsOption?.id === option.id) {
        const restored = await this.workspace.modelSettings(option.id);
        if (this.panel === 'model-settings' && this.settingsOption?.id === option.id) this.modelSettings = restored;
      }
      throw error as Error;
    }
  }

  private async toggleCurrentModelFavorite(): Promise<void> {
    const option = this.settingsOption;
    if (!option) return;
    const result = await this.workspace.toggleModelFavorite(option.id);
    if (result.snapshot) {
      this.applyPickerSnapshot(result.snapshot);
      const updated = result.snapshot.options.find((o: PreferenceOption) => o.id === option.id);
      if (updated) this.settingsOption = updated;
    }
    if (this.panel === 'model-settings' && this.settingsOption) {
      this.modelSettings = await this.workspace.modelSettings(this.settingsOption.id);
    }
  }

  private async restoreCurrentModelRecommended(): Promise<void> {
    const option = this.settingsOption;
    if (!option) return;
    const result = await this.workspace.restoreModelRecommended(option.id);
    if (result.snapshot) {
      this.applyPickerSnapshot(result.snapshot);
      const updated = result.snapshot.options.find((o: PreferenceOption) => o.id === result.optionId);
      if (updated) this.settingsOption = updated;
    }
    if (this.panel === 'model-settings') this.modelSettings = result.settings;
  }

  private hostName(id: string): string {
    const host = this.view.devices.find((r: Item) => r.id === id);
    return host ? this.deviceLabel(host) : '';
  }

  private async newTask(): Promise<void> {
    const text = this.view.draft.trim();
    if (!this.view.shareLabel && !text && !this.view.attachments.length && !this.view.uploadPending) return;
    const sharing = !!this.view.shareLabel;
    const version = this.view.shareVersion;
    const cleanupKey = await this.workspace.pendingWorktreeCleanup();
    if (cleanupKey) {
      const approved = await new Promise<boolean>((resolve: (v:boolean)=>void): void => {
        this.getUIContext().showAlertDialog({ message:$r('app.string.feedback_worktree_pending'),
          primaryButton:{value:$r('app.string.cancel'),action:()=>resolve(false)},
          secondaryButton:{value:$r('app.string.worktree_retry_cleanup'),action:()=>resolve(true)},cancel:()=>resolve(false) });
      });
      if (!approved || cleanupKey !== await this.workspace.pendingWorktreeCleanup()) return;
    }
    const created = await this.workspace.create('', this.project.trim(), text, this.engine, sharing, this.useTree && this.treeChoice ? {baseRepo:this.treeChoice.baseRepo, sourceBranch:this.sourceBranch, branches:this.treeChoice.branches, canDefer:this.treeChoice.canDefer, onDemand:this.worktreeOnDemand} : undefined, cleanupKey);
    if (created && sharing && this.view.shareVersion === version && this.view.shareLabel && this.view.task) {
      await this.workspace.acceptShare();
    }
  }

  private closePanel(): void {
    if (this.panel === 'manage-desktop') { this.managementDesktopId = ''; this.panel = 'manage-devices'; return; }
    if (this.panel === 'manage-terminal') { this.managementTerminalId = ''; this.panel = 'manage-devices'; return; }
    if (this.panel === 'home-desktop') { this.managementDesktopId = ''; this.panel = ''; return; }
    if (this.panel === 'voice-call-settings') {
      const target = this.voiceSettingsReturn;
      this.voiceSettingsReturn = '';
      this.panel = target;
      return;
    }
    if (this.panel === 'companion-import') { this.importHost = ''; this.panel = 'home-add-buddy'; return; }
    if (this.panel === 'companion-profile') { this.companionProfileInitialPage = 'home'; }
    if(this.panel==='buddy-call')this.workspace.endCompanionCall().catch(()=>{});
    if (this.panel === 'model') { this.modelQuery = ''; this.modelSearchFocused = false; this.safetySwitchPending = false; }
    if (this.panel === 'maker-memory') { this.memoryTarget = undefined; }
    if (this.panel === 'x-prs' && this.view.device && this.view.task && this.view.taskTools) {
      this.refreshTaskPrLinks(this.view.device, this.view.task);
    }
    if (this.panel === 'rename') { this.renameGeneration++; this.suggesting = false; }
    if (this.panel === 'x-rewind') { this.rewindImpact = undefined; this.rewindRowId = ''; }
    if (this.panel === this.childPanel && this.childPanel) {
      const previous = this.parentPanel;
      this.childPanel = ''; this.parentPanel = '';
      if (previous === 'detail') this.openDetails();
      else this.panel = previous;
      return;
    }
    if (this.panel === 'rename' || this.panel === 'row-actions' || this.panel === 'row-snooze') this.actionRow = undefined;
    if (this.panel === 'companion-actions') this.companionActionRow = undefined;
    if (this.panel === 'new-host' && !this.view.device) { this.creating = false; this.workspace.cancelNew(); }
    if (this.panel === 'browse' || this.panel === 'path') this.panel = 'projects';
    else if (this.panel === 'hidden-groups') this.panel = 'companion-display';
    else if (['home-engines','home-days','home-projects'].includes(this.panel)) this.panel = 'home-filters';
    else if (['home-layout','home-info','home-filters','home-project-order','status', 'sort', 'group'].includes(this.panel)) this.panel = 'display';
    else this.panel = '';
  }

  private isSheet(): boolean { return !!this.panel && !isPagePanel(this.panel); }
  private sharePicker(): boolean { return !!this.view.shareLabel && this.pickingShareTarget; }

  private openRename(): void {
    if (!this.view.task || !this.view.linked || this.busy) return;
    this.actionRow = undefined;
    this.renaming = this.currentTaskItem()?.title || '';
    this.suggesting = false; this.renameGeneration++;
    this.openChild('rename');
  }

  private async suggestName(): Promise<void> {
    if (this.suggesting || this.actionRow || this.panel !== 'rename') return;
    const generation = ++this.renameGeneration, edits = this.renameEdits;
    this.suggesting = true;
    try {
      const title = await this.workspace.taskActions().suggestTitle();
      if (this.renameGeneration === generation && this.panel === 'rename' && this.renameEdits === edits) this.renaming = title;
    } catch {
      if (this.renameGeneration === generation) this.getUIContext().getPromptAction().showToast({message:$r('app.string.operation_failed')});
    } finally { if (this.renameGeneration === generation) this.suggesting = false; }
  }

  private buddyCallStatusLabel(phase: string): string {
    const showMicMuted = this.view.callMuted && (phase === 'listening' || phase === 'thinking');
    const status = this.view.callError || (showMicMuted ? 'muted' : phase);
    return this.getUIContext().getHostContext()!.resourceManager.getStringByNameSync('buddy_call_' + status);
  }

  private filterLabel(value: string): ResourceStr {
    return value === 'active' ? $r('app.string.ready_tasks') : value === 'archived' ? $r('app.string.archived') : $r('app.string.all_tasks');
  }

  private homeLabel(key:string):Resource {
    switch (key) {
      case 'inbox': return $r('app.string.home_opt_inbox');
      case 'inbox-inbox': return $r('app.string.home_opt_inbox_inbox');
      case 'inbox-working': return $r('app.string.home_opt_inbox_working');
      case 'inbox-snoozed': return $r('app.string.home_opt_inbox_snoozed');
      case 'inbox-archived': return $r('app.string.home_opt_inbox_archived');
      case 'list': return $r('app.string.home_opt_list');
      case 'text': return $r('app.string.home_opt_text');
      case 'layout': return $r('app.string.home_opt_layout');
      case 'project-order': return $r('app.string.home_opt_project_order');
      case 'activity': return $r('app.string.home_opt_activity');
      case 'custom': return $r('app.string.home_opt_custom');
      case 'info': return $r('app.string.home_opt_info');
      case 'harness': return $r('app.string.home_opt_harness');
      case 'time': return $r('app.string.home_opt_time');
      case 'project': return $r('app.string.home_opt_project');
      case 'buddy': return $r('app.string.home_opt_buddy');
      case 'pr': return $r('app.string.home_opt_pr');
      case 'tokens': return $r('app.string.home_opt_tokens');
      case 'cost': return $r('app.string.home_opt_cost');
      case 'filters': return $r('app.string.home_opt_filters');
      case 'engines': return $r('app.string.home_opt_engines');
      case 'days': return $r('app.string.home_opt_days');
      case 'reset': return $r('app.string.home_opt_reset');
      case 'priority': return $r('app.string.home_opt_priority');
      case 'automation': return $r('app.string.home_opt_automation');
      case 'buddies': return $r('app.string.home_opt_buddies');
      case 'projects': return $r('app.string.home_opt_projects');
      case 'external': return $r('app.string.home_opt_external');
      case 'add-buddy': return $r('app.string.home_opt_add_buddy');
      case 'add-group': return $r('app.string.home_opt_add_group');
      case 'name': return $r('app.string.home_opt_name');
      case 'members': return $r('app.string.home_opt_members');
      case 'up': return $r('app.string.home_opt_up');
      case 'down': return $r('app.string.home_opt_down');
      case 'tasks': return $r('app.string.home_opt_tasks');
      case 'all': return $r('app.string.home_opt_all');
      case 'cc': return $r('app.string.home_opt_cc');
      case 'pi': return $r('app.string.home_opt_pi');
      case 'codex': return $r('app.string.home_opt_codex');
      case '1': return $r('app.string.home_opt_1');
      case '3': return $r('app.string.home_opt_3');
      case '7': return $r('app.string.home_opt_7');
      case '30': return $r('app.string.home_opt_30');
      case '0': return $r('app.string.home_opt_0');
      case 'network': return $r('app.string.home_opt_network');
      case 'running': return $r('app.string.home_opt_running');
      case 'done': return $r('app.string.home_opt_done');
      case 'unread': return $r('app.string.home_opt_unread');
      default: return $r('app.string.display_options');
    }
  }

  private selectDisplay(kind:string, value:string):void {
    const opts = readHomeDisplay(JSON.stringify(this.listOptions()));
    if (kind === 'project-order') {
      const activeHost = this.activeProjectOrderHost();
      const hostOrder = activeHost && this.view.hostProjectOrders ? this.view.hostProjectOrders[activeHost] : undefined;
      if (activeHost && hostOrder && hostOrder.available !== false) {
        const manualPaths = this.manualProjects()
          .filter((g: HomeGroup) => !g.head.host || g.head.host === activeHost)
          .map((g: HomeGroup) => g.head.project || '')
          .filter((p: string) => !!p);
        this.run(async () => {
          const applied = await this.workspace.applyHostProjectOrder(activeHost, value, manualPaths);
          if (!applied) {
            opts.projectOrder = value;
            opts.projectOrderSet = true;
            this.workspace.changeHomeDisplay(opts);
          }
        });
        return;
      }
      opts.projectOrder = value;
      opts.projectOrderSet = true;
    } else if (kind === 'layout') opts.layout = value;
    else if (kind === 'days') opts.days = Number(value);
    else if (kind === 'inbox') opts.inbox = !opts.inbox;
    else if (kind === 'priority') opts.priority = value === 'priority';
    else if (kind === 'automation') opts.hideAutomation = !opts.hideAutomation;
    else if (kind === 'buddies') opts.hideBuddies = !opts.hideBuddies;
    else if (kind === 'reset') {
      opts.days = 0; opts.engines = []; opts.projects = []; opts.hideAutomation = false; opts.hideBuddies = true;
      this.statusFilter = 'active';
    } else {
      const items = kind === 'info' ? opts.fields : kind === 'engines' ? opts.engines : opts.projects;
      const changed = items.includes(value) ? items.filter((v:string) => v !== value) : items.concat(value);
      if (kind === 'info') opts.fields = changed;
      else if (kind === 'engines') opts.engines = changed;
      else opts.projects = changed;
    }
    this.workspace.changeHomeDisplay(opts);
  }

  private displaySelected(kind:string, value:string):boolean {
    const opts = this.listOptions();
    if (kind === 'info') return opts.fields.includes(value);
    if (kind === 'engines') return opts.engines.includes(value);
    if (kind === 'days') return opts.days === Number(value);
    return kind === 'layout' ? opts.layout === value : this.effectiveProjectOrder().projectOrder === value;
  }

  private manualProjects():HomeGroup[] {
    const resolved = this.effectiveProjectOrder();
    return orderHomeGroups(groupHomeRows(this.scopedRows(), true, false, true).filter((g:HomeGroup) => g.kind === 'project'), resolved.manual);
  }

  private moveProject(key: string, step: number): void {
    const list = this.manualProjects();
    const keys = list.map((g: HomeGroup) => g.key);
    const index = keys.indexOf(key);
    if (index < 0 || index+step<0 || index+step>=keys.length) return;
    const moved = list.splice(index, 1)[0];
    list.splice(index + step, 0, moved);
    const activeHost = this.activeProjectOrderHost();
    const hostOrder = activeHost && this.view.hostProjectOrders ? this.view.hostProjectOrders[activeHost] : undefined;
    if (activeHost && hostOrder && hostOrder.available !== false) {
      const manualPaths = list
        .filter((g: HomeGroup) => !g.head.host || g.head.host === activeHost)
        .map((g: HomeGroup) => g.head.project || '')
        .filter((p: string) => !!p);
      this.run(async () => {
        const applied = await this.workspace.applyHostProjectOrder(activeHost, 'custom', manualPaths);
        if (!applied) {
          const opts = readHomeDisplay(JSON.stringify(this.listOptions()));
          opts.projectOrder = 'custom';
          opts.projectOrderSet = true;
          opts.manual = list.map((g: HomeGroup) => g.key);
          this.workspace.changeHomeDisplay(opts);
        }
      });
      return;
    }
    const opts = readHomeDisplay(JSON.stringify(this.listOptions()));
    opts.projectOrder = 'custom';
    opts.projectOrderSet = true;
    opts.manual = list.map((g: HomeGroup) => g.key);
    this.workspace.changeHomeDisplay(opts);
  }

  @Builder
  displayChoices(kind:string, values:string[]) {
    ForEach(values,(value:string) => {
      ChoiceRow({label:this.homeLabel(value),group:kind,control:'display-'+kind+'-'+value,
        selected:this.displaySelected(kind,value),multi:kind === 'engines' || kind === 'info',
        action:() => this.selectDisplay(kind,value)})
    },(value:string)=>value)
  }

  @Builder
  optionLink(kind:string, value:ResourceStr = '') {
    OptionRow({label:this.homeLabel(kind),value,control:'display-'+kind,action:() => { this.panel = 'home-'+kind; }})
  }

  private panelTitle(): ResourceStr {
    if (this.panel.startsWith('home-')) return this.homeLabel(this.panel.slice(5));
    switch (this.panel) {
      case 'hosts': case 'new-host': return $r('app.string.select_host');
      case 'accounts': return $r('app.string.manage_accounts');
      case 'settings': return $r('app.string.settings');
      case 'companion-display': return $r('app.string.companions');
      case 'companion-actions': return this.companionActionRow?.title || $r('app.string.companions');
      case 'display': return $r('app.string.display_options');
      case 'sort': return $r('app.string.sort_by');
      case 'status': return $r('app.string.task_status');
      case 'group': return $r('app.string.group_by');
      case 'attachments': return $r('app.string.add_file');
      case 'row-actions': return this.actionRow?.title || $r('app.string.task');
      case 'rename': return $r('app.string.rename');
      case 'x-sides': return $r('app.string.session_sides');
      case 'x-move': return $r('app.string.session_move');
      case 'x-tags': return $r('app.string.session_tags');
      case 'x-share': return $r('app.string.session_share');
      case 'x-project': return $r('app.string.session_project');
      case 'x-prs': return $r('app.string.pr_manage');
      case 'x-queue': return $r('app.string.queue_title');
      case 'x-usage': return $r('app.string.session_usage');
      case 'x-info': return $r('app.string.session_info');
      case 'x-questions': return '提问导航';
      case 'x-snooze': case 'row-snooze': return $r('app.string.snooze_task');
      case 'x-tree': return $r('app.string.session_branches');
      case 'x-rewind': return $r('app.string.session_rewind');
      case 'x-plugins': return $r('app.string.manage_plugins');
      case 'companion-glance': return '';
      case 'group-topics': return '';
      case 'maker-memory': return '';
      case 'hidden-groups': return $r('app.string.hidden_groups_title');
      case 'companion-profile': return $r('app.string.companion_profile_title');
      case 'companion-import': return $r('app.string.companion_import_title');
      case 'voice-call-settings': return $r('app.string.voice_call_settings_title');
      case 'buddy-call': return this.view.taskCompanion?.title || $r('app.string.buddy_call_start');
      case 'x-rate': return $r('app.string.session_rate');
      case 'x-goal': return $r('app.string.session_goal');
      case 'x-collab': return $r('app.string.session_collab');
      case 'task-search': return $r('app.string.search_session');
      case 'detail': return this.headerTitle();
      case 'engines': return $r('app.string.engine');
      case 'worktree-branch': return this.treeChoice?.canDefer ? $r('app.string.worktree_branch_and_workspace') : $r('app.string.worktree_branch');
      case 'projects': case 'path': case 'browse': return $r('app.string.workspace_label');
      case 'model': return $r('app.string.model');
      case 'model-settings': return this.settingsOption?.title || $r('app.string.settings');
      case 'permission': return $r('app.string.permission_mode');
      default: return this.creating ? $r('app.string.create_new') : this.view.shareLabel ? $r('app.string.choose_target') : this.headerTitle();
    }
  }

  @Builder
  homeHostMenu() {
    Menu() {
      MenuItem({ content: /^zh/i.test(this.interfaceLocale) ? '所有任务' : 'All Tasks' })
        .selected(!this.scope).selectIcon(true).id('menu-all-hosts')
        .onClick(() => { this.changeScope(''); })
      ForEach(this.view.devices, (host: Item) => {
        MenuItem({ content: this.deviceLabel(host), labelInfo: this.view.relay === 'online' && host.offline ? $r('app.string.offline') : '' }).selected(this.scope === host.id).selectIcon(true)
          .id('menu-host-' + host.id).onClick(() => this.run(async () => {
            const owner = this.view.account;
            await this.selectHost(host.id);
            if (this.view.account === owner && this.view.device === host.id) { this.changeScope(host.id); }
          }))
      }, (host: Item) => host.id)
      MenuItemGroup() {
        MenuItem({ startIcon: $r('app.media.menu_gear'), content: /^zh/i.test(this.interfaceLocale) ? '管理设备' : 'Manage Devices' })
          .id('menu-devices').onClick(() => { this.panel = 'manage-devices'; })
      }
    }
  }

  private homeNotice(): HomeNoticeView {
    return homeConnectionNotice({
      relay: this.directoryData.relay,
      networkUnavailable: this.directoryData.networkUnavailable === true,
      connectionIssue: this.directoryData.connectionIssue || '',
      devices: this.directoryData.devices,
      homeIndex: this.directoryData.homeIndex || [],
      scope: this.scope,
      manualUnsyncedHosts: this.directoryData.manualUnsyncedHosts || [],
      hostName: (id: string) => this.directoryHostName(id),
    }, this.interfaceLocale);
  }

  private homeDesktopTarget(): string {
    if (this.scope) return this.scope;
    const online = this.view.devices.filter((d: Item) => !this.hostOffline(d.id));
    if (this.view.device && online.some((d: Item) => d.id === this.view.device)) return this.view.device;
    if (online.length > 0) return online[0].id;
    return this.view.devices[0]?.id || '';
  }

  private homeOnlineDevices(): Item[] {
    return this.view.devices.filter((d: Item) => !this.hostOffline(d.id));
  }

  @Builder
  homeDesktopMenu() {
    Menu() {
      ForEach(this.homeOnlineDevices(), (host: Item) => {
        MenuItem({ content: this.deviceLabel(host) })
          .id('home-desktop-pick-' + host.id)
          .onClick(() => {
            this.managementDesktopId = host.id;
            this.panel = 'home-desktop';
          })
      }, (host: Item) => host.id)
    }
  }
  @Builder
  homeBar() {
    Row({ space: 4 }) {
      Button({type:ButtonType.Circle}) {
        HomeConnectionAvatar({name:this.view.account,image:this.view.accountAvatar,connection:this.view.avatarConnection || 'connecting',
          networkUnavailable:this.view.networkUnavailable === true,connectionIssue:this.view.connectionIssue || '',
          backgrounded:this.view.backgrounded === true,
          active:this.pageVisible && !this.drawerOpen && !this.panel && !this.view.task && !this.view.cloudCompanion && !this.creating && !this.projectList && !this.automationList})
      }.id('navigation').width(44).height(44).padding(0).backgroundColor(Color.Transparent)
        .accessibilityText($r('app.string.navigation')).accessibilityDescription(managementText(this.interfaceLocale,'connection.'+this.shownAvatarConnection()))
        .onClick(()=>{this.drawerOpen=true;})
      Button({ type: ButtonType.Normal }) {
        Row({ space: 6 }) {
          Text(this.scope ? this.hostName(this.scope) : (/^zh/i.test(this.interfaceLocale) ? '所有任务' : 'All Tasks')).fontSize(18 * this.uiScale).fontWeight(600)
            .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis }).fontColor($r('app.color.ink')).constraintSize({ maxWidth: '85%' })
          SymbolGlyph($r('sys.symbol.chevron_down')).fontSize(12).fontColor([$r('app.color.muted')])
        }.justifyContent(FlexAlign.Center)
      }.id('header-title').height(44).layoutWeight(1).backgroundColor(Color.Transparent).bindMenu(this.homeHostMenu)
      Row({ space: 0 }) {
        if (!this.scope && this.homeOnlineDevices().length > 1) {
          Button({ type: ButtonType.Circle }) {
            Image($r('app.media.task_monitor')).width(19).height(19).fillColor($r('app.color.ink'))
          }
          .id('home-desktop-action')
          .width(38)
          .height(38)
          .responseRegion({ x: -3, y: -3, width: 44, height: 44 })
          .padding(0)
          .backgroundColor(Color.Transparent)
          .accessibilityText($r('app.string.task_desktop'))
          .bindMenu(this.homeDesktopMenu)
        } else if (this.homeDesktopTarget()) {
          IconAction({ image: $r('app.media.task_monitor'), controlId: 'home-desktop-action', label: $r('app.string.task_desktop'),
            compact: true, available: !this.hostOffline(this.homeDesktopTarget()),
            onTap: () => {
              const target = this.homeDesktopTarget();
              if (target) {
                this.managementDesktopId = target;
                this.panel = 'home-desktop';
              }
            } })
        }
        IconAction({ image: $r('app.media.message_more'), controlId: 'account-menu', label: $r('app.string.display_options'),
          compact: true,
          reminder: this.statusFilter === 'archived' ? this.getUIContext().getHostContext()?.resourceManager.getStringSync($r('app.string.archived_filter_hint').id) || '' : '',
          onTap: () => { this.panel = 'display'; } })
      }.height(42).padding({ left: 4, right: 4 }).alignItems(VerticalAlign.Center)
        .backdropBlur(28)
        .backgroundColor($r('app.color.glass_surface'))
        .borderRadius(21)
        .borderWidth(0.75)
        .borderColor($r('app.color.glass_rim'))
        .shadow({ radius: 12, color: $r('app.color.glass_shadow'), offsetY: 3 })
    }.width('100%').height(56).padding({ left: 14, right: 14 }).alignItems(VerticalAlign.Center)
  }

  private titleCompanion(cloud: boolean): Companion | undefined {
    const selected = cloud ? (this.view.cloudCompanion || this.activeCloudCompanion) : (this.view.taskCompanion || this.lastTaskCompanion);
    if (!selected) return undefined;
    return this.view.companions?.find((row: Companion) => row.key === selected.key) || selected;
  }

  private projectMarkColor(color?: string): Resource {
    switch (color) {
      case 'red': return $r('app.color.tag_red');
      case 'orange': return $r('app.color.tag_orange');
      case 'yellow': return $r('app.color.tag_yellow');
      case 'green': return $r('app.color.tag_green');
      case 'blue': return $r('app.color.tag_blue');
      case 'purple': return $r('app.color.tag_purple');
      case 'gray': return $r('app.color.tag_gray');
      case 'pink': return $r('app.color.tag_pink');
      case 'coral': return $r('app.color.tag_coral');
      case 'teal': return $r('app.color.tag_teal');
      case 'indigo': return $r('app.color.tag_indigo');
      default: return $r('app.color.ink');
    }
  }

  @Builder
  conversationTitle(cloud: boolean) {
    Row({ space: 8 }) {
      if (cloud ? (this.view.cloudCompanion || this.activeCloudCompanion) : (this.view.taskCompanion || this.lastTaskCompanion)) {
        ForEach([this.titleCompanion(cloud)!], (row: Companion) => {
          CompanionAvatar({ row, load: (buddy: Companion, visible: () => boolean) => this.workspace.companionAvatar(buddy, visible) })
        }, (row: Companion) => companionPortraitKey(row))
      }
      else if (!cloud && this.view.taskTools && (this.view.taskDirectory || this.view.dialogue)) {
        Button({type:ButtonType.Normal}) {
          if (this.view.taskMark?.image) {
            Image(this.view.taskMark.image).width(20).height(20).borderRadius(5).objectFit(ImageFit.Cover)
          } else if (this.view.taskMark?.emoji) {
            Text(this.view.taskMark.emoji).fontSize(16).maxLines(1)
          } else if (this.view.taskMark?.letters) {
            Stack({ alignContent: Alignment.Center }) {
              if (this.view.taskMark.color === 'white') {
                Rect().width('100%').height('100%').fill($r('app.color.panel')).stroke($r('app.color.line')).strokeWidth(1)
              } else {
                Rect().width('100%').height('100%').fill(this.projectMarkColor(this.view.taskMark.color)).opacity(0.16)
              }
              Text(this.view.taskMark.letters)
                .id('task-project-letters')
                .fontSize(11)
                .fontWeight(FontWeight.Medium)
                .fontColor(this.view.taskMark.color === 'white' ? $r('app.color.ink') : this.projectMarkColor(this.view.taskMark.color))
                .maxLines(1)
            }.width(20).height(20).borderRadius(5).clip(true)
          } else if (this.view.dialogue) {
            MessageActionGlyph({ icon: $r('app.media.task_dialogue'), glyphSize: 18 })
          } else {
            SymbolGlyph($r('sys.symbol.folder')).fontSize(18).fontColor([$r('app.color.muted')])
          }
        }.id('task-project-settings').width(28).height(44).padding(0).backgroundColor(Color.Transparent)
          .accessibilityText($r('app.string.session_project')).enabled(this.view.linked && !this.view.dialogue)
          .onClick(() => this.openAction('project'))
      }
      Column({ space: 1 }) {
        Text(cloud && (this.view.cloudThread || this.lastCloudThread) ? $r('app.string.room_topic') : cloud ? this.titleCompanion(true)?.title || '' : (this.view.task ? this.headerTitle() : (this.lastTaskTitle || this.headerTitle())))
          .id(cloud ? 'cloud-title' : 'task-title').fontSize(17 * this.uiScale).fontWeight(FontWeight.Medium).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis }).fontColor($r('app.color.ink'))
        if (cloud && (this.view.cloudThread || this.view.cloudProfile || !this.view.cloudCompanion?.group)) {
          Text(this.view.cloudThread ? this.view.cloudCompanion?.title || '' : this.view.cloudProfile?.running ? $r('app.string.working') :
            this.view.cloudProfile ? $r('app.string.group_member_count', this.view.cloudProfile.members.length) :
              this.hostName(this.view.cloudCompanion?.host || '') ? $r('app.string.room_offline', this.hostName(this.view.cloudCompanion!.host)) : $r('app.string.room_home_offline'))
            .id('room-header-subtitle').fontSize(12 * this.uiScale).maxLines(1).fontColor($r('app.color.muted'))
        } else if (!cloud && this.titleCompanion(false)) {
          Row({ space: 5 }) {
            if (!this.titleCompanion(false)!.homed && !this.titleCompanion(false)!.isCloud) {
              Row()
                .width(6)
                .height(6)
                .borderRadius(3)
                .backgroundColor(this.view.linked || (!!this.view.reconnecting && this.view.displayedLinkNotice === 'none')
                  ? '#22A06B'
                  : (this.view.displayedLinkNotice === 'reconnecting' ? $r('app.color.warning') : '#C7C7BF'))
            }
            Text((this.titleCompanion(false)!.homed || this.titleCompanion(false)!.isCloud)
              ? $r('app.string.companion_runs_on', this.hostName(this.titleCompanion(false)!.host) || this.titleCompanion(false)!.host)
              : (this.view.linked || (!!this.view.reconnecting && this.view.displayedLinkNotice === 'none')
                ? (this.hostName(this.titleCompanion(false)!.host) || this.titleCompanion(false)!.host)
                : (this.view.displayedLinkNotice === 'reconnecting'
                  ? this.cachedString($r('app.string.reconnecting_notice')) + ' · ' + (this.hostName(this.titleCompanion(false)!.host) || this.titleCompanion(false)!.host)
                  : this.cachedString($r('app.string.offline')) + ' · ' + (this.hostName(this.titleCompanion(false)!.host) || this.titleCompanion(false)!.host))))
              .id('companion-header-subtitle')
              .fontSize(12 * this.uiScale)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .fontColor($r('app.color.muted'))
          }.alignItems(VerticalAlign.Center)
        }
      }.layoutWeight(1).alignItems(HorizontalAlign.Start).justifyContent(FlexAlign.Center)
    }.width('100%').height('100%').padding({ left: 8, right: 8 })
  }

  @Builder
  cloudTitle() {
    if (this.view.cloudCompanion?.group) {
      if (!this.view.cloudThread) {
        Button({ type: ButtonType.Normal }) { this.conversationTitle(true) }
          .id('group-profile-title-button').width('100%').height('100%').padding(0).backgroundColor(Color.Transparent)
          .accessibilityText(this.titleCompanion(true)?.title || '').accessibilityDescription($r('app.string.group_settings'))
          .onClick(() => { this.groupProfileKey = this.view.cloudCompanion?.key || ''; })
      } else {
        this.conversationTitle(true)
      }
    } else if (this.view.cloudCompanion) {
      Button({ type: ButtonType.Normal }) { this.conversationTitle(true) }
        .id('companion-profile-title-button').width('100%').height('100%').padding(0).backgroundColor(Color.Transparent)
        .accessibilityText(this.titleCompanion(true)?.title || '').accessibilityDescription($r('app.string.companion_glance_title'))
        .onClick(() => { this.panel = 'companion-glance'; })
    } else {
      this.conversationTitle(true)
    }
  }

  @Builder
  groupMenu() {
    if (this.view.cloudCompanion?.group) {
      if (!this.view.cloudThread) {
        Row({ space: 0 }) {
          if (!this.view.cloudCompanion.host) {
            IconAction({
              icon: $r('sys.symbol.message'),
              controlId: 'group-topics-btn',
              label: $r('app.string.group_topics'),
              compact: true,
              onTap: () => { this.panel = 'group-topics'; },
            })
          }
          IconAction({
            image: $r('app.media.message_more'),
            controlId: 'group-settings',
            label: $r('app.string.group_settings'),
            compact: true,
            onTap: () => { this.groupProfileKey = this.view.cloudCompanion?.key || ''; },
          })
        }.height(42).padding({ left: 4, right: 4 }).alignItems(VerticalAlign.Center)
          .backdropBlur(28)
          .backgroundColor($r('app.color.glass_surface'))
          .borderRadius(21)
          .borderWidth(0.75)
          .borderColor($r('app.color.glass_rim'))
          .shadow({ radius: 12, color: $r('app.color.glass_shadow'), offsetY: 3 })
      }
    } else if (this.view.cloudCompanion) {
      Row({ space: 0 }) {
        IconAction({
          image: $r('app.media.companion_grid'),
          controlId: 'companion-glance-btn',
          label: $r('app.string.companion_glance_title'),
          compact: true,
          onTap: () => { this.panel = 'companion-glance'; },
        })
        IconAction({
          image: $r('app.media.companion_sliders'),
          controlId: 'companion-settings',
          label: $r('app.string.companion_profile_title'),
          compact: true,
          onTap: () => {
            this.companionProfileInitialPage = 'home';
            this.panel = 'companion-profile';
          },
        })
      }.height(42).padding({ left: 4, right: 4 }).alignItems(VerticalAlign.Center)
        .backdropBlur(28)
        .backgroundColor($r('app.color.glass_surface'))
        .borderRadius(21)
        .borderWidth(0.75)
        .borderColor($r('app.color.glass_rim'))
        .shadow({ radius: 12, color: $r('app.color.glass_shadow'), offsetY: 3 })
    }
  }

  @Builder
  taskTitle() {
    if (this.view.taskCompanion) {
      Button({ type: ButtonType.Normal }) { this.conversationTitle(false) }
        .id('companion-glance-title-button')
        .width('100%')
        .height('100%')
        .padding(0)
        .backgroundColor(Color.Transparent)
        .accessibilityText(this.titleCompanion(false)?.title || '')
        .accessibilityDescription($r('app.string.companion_glance_title'))
        .onClick(() => { this.panel = 'companion-glance'; })
    } else {
      Row() { this.conversationTitle(false) }
        .height('100%').gesture(TapGesture({ count: 2 }).onAction(() => this.openRename()))
    }
  }

  @Builder
  taskMenu() {
    Row({ space: 0 }) {
      if (this.view.taskCompanion) {
        IconAction({
          image: $r('app.media.companion_grid'),
          label: $r('app.string.companion_glance_title'),
          controlId: 'companion-glance-btn',
          compact: true,
          onTap: () => { this.panel = 'companion-glance'; },
        })
        IconAction({
          image: $r('app.media.companion_sliders'),
          label: $r('app.string.companion_profile_title'),
          controlId: 'buddy-profile',
          compact: true,
          onTap: () => {
            this.companionProfileInitialPage = 'home';
            this.panel = 'companion-profile';
          },
        })
      } else {
        if (this.view.taskTools) {
          IconAction({ image: $r('app.media.task_monitor'), label: $r('app.string.task_desktop'), controlId: 'task-desktop',
            compact: true, available: this.view.linked, onTap: () => { this.panel = 'task-desktop'; } })
          IconAction({ icon: $r('sys.symbol.folder'), label: $r('app.string.task_files'), controlId: 'task-files',
            compact: true, available: !!this.view.taskDirectory && this.view.linked, onTap: () => { this.linkedFile = undefined; this.panel = 'task-files'; } })
        }
        IconAction({ image: $r('app.media.message_more'), controlId: 'account-menu', label: $r('app.string.task_info'),
          compact: true, onTap: () => this.openDetails() })
      }
    }.height(42).padding({ left: 4, right: 4 }).alignItems(VerticalAlign.Center)
      .backdropBlur(28)
      .backgroundColor($r('app.color.glass_surface'))
      .borderRadius(21)
      .borderWidth(0.75)
      .borderColor($r('app.color.glass_rim'))
      .shadow({ radius: 12, color: $r('app.color.glass_shadow'), offsetY: 3 })
  }

  @Builder
  floatingGlassHeader(cloud: boolean) {
    Stack({ alignContent: Alignment.Top }) {
      Column()
        .width('100%')
        .height(78)
        .linearGradient({
          direction: GradientDirection.Bottom,
          colors: [
            [$r('app.color.glass_edge_top_fade'), 0],
            [$r('app.color.glass_header_tint'), 0.56],
            [$r('app.color.glass_edge_fade_clear'), 1],
          ],
        })
        .hitTestBehavior(HitTestMode.None)
      Row({ space: 6 }) {
        Button({ type: ButtonType.Circle }) {
          SymbolGlyph($r('sys.symbol.chevron_left'))
            .fontSize(19)
            .fontWeight(FontWeight.Medium)
            .fontColor([$r('app.color.ink')])
        }
          .id('floating-back')
          .width(42)
          .height(42)
          .padding(0)
          .responseRegion({ x: -2, y: -2, width: 46, height: 46 })
          .backdropBlur(28)
          .backgroundColor($r('app.color.glass_surface'))
          .borderWidth(0.75)
          .borderColor($r('app.color.glass_rim'))
          .shadow({ radius: 12, color: $r('app.color.glass_shadow'), offsetY: 3 })
          .accessibilityText($r('app.string.back'))
          .onClick(() => { this.onBackPress(); })
        Row() {
          if (cloud) { this.cloudTitle() }
          else { this.taskTitle() }
        }.layoutWeight(1).height(44)
        if (cloud) { this.groupMenu() }
        else { this.taskMenu() }
      }.width('100%').height(56).padding({ left: 14, right: 14, top: 6, bottom: 4 }).alignItems(VerticalAlign.Center)
    }.width('100%').hitTestBehavior(HitTestMode.Transparent)
  }

  @Builder
  infoRow(label: Resource, value: ResourceStr) {
    Row({ space: 12 }) {
      Text(label).fontSize(14 * this.uiScale).fontColor($r('app.color.muted')).width(84)
      Text(value).layoutWeight(1).fontSize(15 * this.uiScale).fontColor($r('app.color.ink')).copyOption(CopyOptions.LocalDevice)
    }.width('100%').constraintSize({ minHeight: 44 }).padding({ left: 12, right: 12 })
  }

  private drawerChanged(): void { if (this.drawerOpen) this.drawerIntent = ''; }

  private focusHomeSearch(): void {
    this.getUIContext().postFrameCallback(new AfterEditorLayout(() => {
      if (this.pageVisible && this.showSearch && !this.drawerOpen && !this.panel && !this.view.task && !this.pickingShareTarget) {
        this.getUIContext().getFocusController().requestFocus('search-tasks');
      }
    }));
  }

  private drawerClosed(): void {
    const target = this.drawerIntent;
    this.drawerIntent = '';
    if (!target || !this.pageVisible || !this.view.account || this.panel || this.view.task || this.creating || this.pickingShareTarget) return;
    if (target === 'drawer-accounts') this.panel = 'accounts';
    if (target === 'drawer-search') {
      if (this.showSearch) this.focusHomeSearch();
      else this.showSearch = true;
    }
  }

  private chooseDrawer(key: string, host?: string): void {
    if (!this.drawerOpen) return;
    if (key === 'drawer-logout') { this.confirmLogout(); return; }
    this.drawerOpen = false;
    if (key === 'drawer-search' || key === 'drawer-accounts') { this.drawerIntent = key; return; }
    if (key === 'settings') { this.notice = ''; this.panel = 'settings'; return; }
    if (key === 'drawer-usage') this.drawerUsageHost = host || '';
    this.panel = 'manage-' + key.slice('drawer-'.length);
  }

  @Builder
  drawer() {
    HomeDrawerMenu({active:this.drawerOpen && this.pageVisible, binding:this.workspace.management.drawer.binding(),
      reads:this.workspace.management.drawer, badgeRevision:this.view.drawerBadgeRevision || 0, locale:this.interfaceLocale,
      name:this.view.account, email:this.view.accountEmail, image:this.view.accountAvatar, organization:this.view.accountOrg,
      orgLogo:this.view.accountOrgLogo, connection:this.view.avatarConnection || 'connecting',
      networkUnavailable:this.view.networkUnavailable === true, connectionIssue:this.view.connectionIssue || '',
      backgrounded:this.view.backgrounded === true, logoutBusy:this.logoutBusy,
      choose:(key:string,host?:string)=>this.chooseDrawer(key,host)})
  }

  private confirmSwitchAccount(id?:string):void {
    const owner=this.view.account;
    this.getUIContext().showAlertDialog({title:$r('app.string.manage_accounts'),message:$r('app.string.manage_account_switch'),
      primaryButton:{value:$r('app.string.cancel'),action:()=>{}},
      secondaryButton:{value:$r('app.string.manage_allow'),action:()=>{
        if(this.panel==='accounts'&&this.view.account===owner)this.run(async()=>{await this.workspace.switchAccount(id);this.panel='';});
      }}});
  }

  private confirmLogout(): void {
    if (this.logoutBusy) return;
    const owner = this.view.account;
    this.getUIContext().showAlertDialog({ message: $r('app.string.logout_confirm'),
      primaryButton: { value: $r('app.string.cancel'), action: () => {} },
      secondaryButton: { value: $r('app.string.sign_out'), action: () => this.run(async () => {
        if (this.view.account !== owner || this.logoutBusy) return;
        this.logoutBusy = true;
        try {
          await this.workspace.logout(); this.phone = ''; this.org = ''; this.otp = ''; this.consent = false; this.codeSent = false; this.enterprise = false;
        } finally { this.logoutBusy = false; }
      }) } });
  }

  @Builder
  sheetOptions() {
    if (this.panel === 'accounts') {
      AccountSwitcher({name:this.view.account,email:this.view.accountEmail,avatar:this.view.accountAvatar,saved:this.view.savedAccounts||[],
        busy:this.busy,select:(id?:string)=>this.confirmSwitchAccount(id)})
    } else if (this.panel === 'hosts' || this.panel === 'new-host') {
      List() {
        if (this.panel === 'hosts') {
          ListItem() { ChoiceRow({ label: $r('app.string.all_hosts'), group: 'hosts', selected: !this.scope, action: () => { this.changeScope(''); this.panel = ''; }, control: 'all-hosts' }) }.sheetInset()
        }
        ForEach(this.view.devices, (item: Item) => {
          ListItem() { ChoiceRow({ label: this.deviceLabel(item), control: item.id, group: this.panel,
            selected: this.panel === 'new-host' ? item.id === this.view.device : item.id === this.scope,
            detail: this.view.relay === 'online' && item.offline ? this.cachedString($r('app.string.offline')) : '',
            available: !this.busy && (this.panel !== 'new-host' || !this.hostOffline(item.id)),
            action: () => this.run(() => this.chooseHost(item.id)) }) }.sheetInset()
        }, (item: Item) => item.id)
      }.layoutWeight(1).width('100%')
    } else if (this.panel === 'engines') {
      ChoiceRow({ label: $r('app.string.host_default'), group: 'engine', selected: !this.engine, action: () => { this.run(() => this.chooseEngine('')); }, control: 'engine-default' })
      ForEach(this.engineOptions, (id: string) => {
        ChoiceRow({ label: id, group: 'engine', selected: id === this.engine, action: () => { this.run(() => this.chooseEngine(id)); }, control: 'engine-' + id })
      })
    } else if (this.panel === 'projects') {
      List() {
        ListItem() { ChoiceRow({ label: $r('app.string.dialogue'), group: 'project', selected: !this.project, action: () => { this.project = ''; this.panel = ''; }, control: 'dialogue' }) }.sheetInset()
        ListItem() { OptionRow({ label: $r('app.string.browse_computer'), value: '', action: () => this.run(() => this.browse(this.project || '~')), control: 'browse-computer' }) }.sheetInset()
        ListItem() { OptionRow({ label: $r('app.string.other_path'), value: '', action: () => { this.pathInput = this.project; this.panel = 'path'; }, control: 'choose-path' }) }.sheetInset()
        ForEach(this.newTaskProjectChoices(), (path: string) => {
          ListItem() { ChoiceRow({ label: this.basename(path), detail: path, control: 'project-' + path, group: 'project', selected: this.project === path, action: () => { this.project = path; this.panel = ''; } }) }.sheetInset()
        }, (path: string) => path)
      }.layoutWeight(1).width('100%')
    } else if (this.panel === 'browse') {
      this.infoRow($r('app.string.workspace_label'), this.folders.path)
      if (this.folders.parent) { OptionRow({ label: $r('app.string.parent_folder'), value: '', action: () => this.run(() => this.browse(this.folders.parent)), control: 'parent-folder' }) }
      List() {
        ForEach(this.folders.rows, (dir: Item) => {
          ListItem() { DirectoryRow({ title: dir.title, targetId: dir.id, open: () => this.run(() => this.browse(dir.id)) }) }.sheetInset()
        }, (dir: Item) => dir.id)
      }.layoutWeight(1).width('100%')
      PillAction({ label: $r('app.string.use_path'), prominent: true, onTap: () => { this.project = this.folders.path; this.panel = ''; } })
    } else if (this.panel === 'path') {
      TextInput({ placeholder: $r('app.string.workspace_path'), text: this.pathInput }).fontSize(16 * this.uiScale).id('project-dir').onChange((v: string) => { this.pathInput = v; })
      PillAction({ label: $r('app.string.use_path'), available: !!this.pathInput.trim(), onTap: () => { this.project = this.pathInput.trim(); this.panel = ''; } })
    } else if (this.panel === 'attachments') {
      Scroll() {
        Column() {
          this.sheetGroupLabel($r('app.string.add_group'), true)
          Column() {
            OptionRow({ label: $r('app.string.album'), value: '', grouped: true, leadingIcon: $r('sys.symbol.picture'), action: () => this.pickAttachment('image'), control: 'pick-image' })
            Divider().color($r('app.color.line')).strokeWidth(0.5).margin({ left: 44, right: 14 })
            OptionRow({ label: $r('app.string.session_camera'), value: '', grouped: true, leadingIcon: $r('sys.symbol.camera'), action: () => this.pickAttachment('camera'), control: 'pick-camera' })
            Divider().color($r('app.color.line')).strokeWidth(0.5).margin({ left: 44, right: 14 })
            OptionRow({ label: $r('app.string.file'), value: '', grouped: true, leadingIcon: $r('sys.symbol.folder'), action: () => this.pickAttachment('file'), control: 'pick-file' })
          }.width('100%').backgroundColor($r('app.color.panel')).borderRadius(14)
            .borderWidth(0.5).borderColor($r('app.color.line')).clip(true)
          if (this.view.task && this.view.taskTools && this.view.linked && !this.view.taskCompanion) {
            this.sheetGroupLabel($r('app.string.mode_group'))
            Column() {
              if (this.modes.plan) {
                OptionRow({ label: $r('app.string.session_plan'), value: '', grouped: true, checked: this.view.planEnabled, leadingIcon: $r('sys.symbol.list_bullet'), control: 'task-plan',
                  action: () => this.run(async () => { await this.workspace.taskActions().plan(!this.view.planEnabled); this.panel = ''; }) })
                Divider().color($r('app.color.line')).strokeWidth(0.5).margin({ left: 44, right: 14 })
              }
              OptionRow({ label: $r('app.string.session_goal'), value: this.goalLabel(), grouped: true, leadingIcon: $r('sys.symbol.flag'), action: () => this.openAction('goal'), control: 'task-goal' })
              if (this.modes.collab) {
                Divider().color($r('app.color.line')).strokeWidth(0.5).margin({ left: 44, right: 14 })
                OptionRow({ label: $r('app.string.session_collab'), value: this.view.collabActive ? $r('app.string.mode_active') : '', grouped: true, leadingIcon: $r('sys.symbol.person_2'), action: () => this.openAction('collab'), control: 'task-collab' })
              }
            }.width('100%').backgroundColor($r('app.color.panel')).borderRadius(14)
              .borderWidth(0.5).borderColor($r('app.color.line')).clip(true)
            this.sheetGroupLabel($r('app.string.session_plugins'))
            Column() {
              OptionRow({ label: $r('app.string.select_plugin'), value: '', grouped: true, leadingIcon: $r('sys.symbol.square_grid_2x2'), action: () => {
                const text = this.workspace.taskActions().pluginTrigger(this.view.draft);
                this.panel = ''; this.inputOpen = true; this.workspace.editDraft(text); this.lookupPalette(text);
                this.getUIContext().postFrameCallback(new AfterEditorLayout(() => {
                  this.getUIContext().getFocusController().requestFocus('composer'); this.editor.caretPosition(text.length);
                }));
              }, control: 'task-plugins' })
            }.width('100%').backgroundColor($r('app.color.panel')).borderRadius(14)
              .borderWidth(0.5).borderColor($r('app.color.line')).clip(true)
          }
        }.width('100%').alignItems(HorizontalAlign.Start).padding({ left: 16, right: 16, bottom: 16 })
      }.align(Alignment.Top).layoutWeight(1).width('100%').scrollBar(BarState.Auto)
    } else if (this.panel === 'display') {
      Scroll() {
        Column({ space: 12 }) {
          Column() {
            OptionRow({ label: this.homeLabel(this.listOptions().inbox ? 'tasks' : 'inbox'), grouped: true, control: 'display-inbox', action: () => {
              this.selectDisplay('inbox', ''); this.panel = '';
            } })
          }.width('100%').backgroundColor($r('app.color.panel')).borderRadius(16)
            .borderWidth(0.5).borderColor($r('app.color.line')).clip(true)
          Column() {
            OptionRow({ label: $r('app.string.task_status'), value: this.filterLabel(this.statusFilter), grouped: true, showReminder: this.statusFilter === 'archived',
              action: () => { this.panel = 'status'; }, control: 'display-status' })
            Divider().strokeWidth('1px').color($r('app.color.line')).margin({ left: 16, right: 16 })
            OptionRow({ label: $r('app.string.group_by'), value: this.homeGroupingLabel(), grouped: true, action: () => { this.panel = 'group'; }, control: 'display-group' })
            Divider().strokeWidth('1px').color($r('app.color.line')).margin({ left: 16, right: 16 })
            OptionRow({ label: $r('app.string.sort_by'), value: this.listOptions().priority ? this.homeLabel('priority') : this.sortBy === 'created' ? $r('app.string.by_created') : $r('app.string.recent'), grouped: true, action: () => { this.panel = 'sort'; }, control: 'display-sort' })
            Divider().strokeWidth('1px').color($r('app.color.line')).margin({ left: 16, right: 16 })
            OptionRow({ label: this.homeLabel('project-order'), value: this.homeLabel(this.effectiveProjectOrder().projectOrder), grouped: true, action: () => { this.panel = 'home-project-order'; }, control: 'home-project-order' })
          }.width('100%').backgroundColor($r('app.color.panel')).borderRadius(16)
            .borderWidth(0.5).borderColor($r('app.color.line')).clip(true)
          Column() {
            OptionRow({ label: this.homeLabel('layout'), value: this.homeLabel(this.listOptions().layout), grouped: true, action: () => { this.panel = 'home-layout'; }, control: 'home-layout' })
            Divider().strokeWidth('1px').color($r('app.color.line')).margin({ left: 16, right: 16 })
            OptionRow({ label: this.homeLabel('info'), value: '', grouped: true, action: () => { this.panel = 'home-info'; }, control: 'home-info' })
            Divider().strokeWidth('1px').color($r('app.color.line')).margin({ left: 16, right: 16 })
            OptionRow({ label: this.homeLabel('filters'), value: '', grouped: true, action: () => { this.panel = 'home-filters'; }, control: 'home-filters' })
            Divider().strokeWidth('1px').color($r('app.color.line')).margin({ left: 16, right: 16 })
            OptionRow({ label: $r('app.string.companions'), value: '', grouped: true, action: () => { this.openChild('companion-display'); }, control: 'display-companions' })
          }.width('100%').backgroundColor($r('app.color.panel')).borderRadius(16)
            .borderWidth(0.5).borderColor($r('app.color.line')).clip(true)
          Column() {
            OptionRow({ label: $r('app.string.refresh'), value: '', grouped: true, action: () => { this.panel = ''; this.run(() => this.workspace.reconnect()); }, control: 'refresh-home' })
          }.width('100%').backgroundColor($r('app.color.panel')).borderRadius(16)
            .borderWidth(0.5).borderColor($r('app.color.line')).clip(true)
        }.width('100%').padding({ left: 16, right: 16, bottom: 16 })
      }.align(Alignment.Top).layoutWeight(1).width('100%').scrollBar(BarState.Off)
    } else if (this.panel === 'buddy-call' && this.view.taskCompanion) {
      VoiceCallTranscriptSheet({
        workspace: this.workspace,
        buddy: this.view.taskCompanion,
        statusText: this.view.callPhase && this.view.callPhase !== 'idle' ? this.buddyCallStatusLabel(this.view.callPhase) : '',
        callPhase: this.view.callPhase || '',
        callMuted: !!this.view.callMuted,
        callText: this.view.callText || '',
        callTurns: this.view.callTurns || [],
        modelName: this.view.callModelName || '',
        voiceName: this.view.callVoice || '',
        onToggleMute: () => this.run(() => this.workspace.muteCompanionCall()),
        onOpenSettings: () => { this.voiceSettingsReturn = 'buddy-call'; this.panel = 'voice-call-settings'; },
        onEndCall: () => this.closePanel(),
      })
    } else if (this.panel === 'group-topics' && this.view.cloudCompanion?.group) {
      GroupTopicsSheet({
        workspace: this.workspace,
        older: !!this.view.cloudOlder,
        onSelect: (id: string) => {
          this.panel = '';
          this.run(() => this.workspace.openRoomThread(id));
        },
        onClose: () => { this.panel = ''; },
      })
    } else if (this.panel === 'companion-glance' && (this.view.taskCompanion || (this.view.cloudCompanion && !this.view.cloudCompanion.group))) {
      CompanionGlanceSheet({
        workspace: this.workspace,
        buddy: (this.titleCompanion(!this.view.taskCompanion) || this.view.taskCompanion || this.view.cloudCompanion)!,
        hostName: this.hostName((this.view.taskCompanion || this.view.cloudCompanion)!.host),
        sessionId: this.view.task || (this.view.taskCompanion || this.view.cloudCompanion)!.sessionId || '',
        online: this.view.taskCompanion ? this.view.linked : !this.hostOffline(this.view.cloudCompanion!.host),
        cloudHome: !!((this.titleCompanion(!this.view.taskCompanion) || this.view.taskCompanion || this.view.cloudCompanion)?.homed ||
          (this.titleCompanion(!this.view.taskCompanion) || this.view.taskCompanion || this.view.cloudCompanion)?.isCloud ||
          (this.view.cloudCompanion && !this.view.cloudCompanion.group)),
        recentTasks: this.workspace.companionRecentTasks(
          (this.view.taskCompanion || this.view.cloudCompanion)!.host,
          (this.view.taskCompanion || this.view.cloudCompanion)!.id,
          this.view.task || '',
        ),
        hostCopies: this.workspace.companionHostCopies(
          (this.view.taskCompanion || this.view.cloudCompanion)!.host,
          (this.view.taskCompanion || this.view.cloudCompanion)!.id,
        ),
        onOpenTask: (hostId: string, taskId: string) => {
          this.panel = '';
          this.run(() => this.workspace.openHostTask(hostId, taskId));
        },
        onOpenCopy: (key: string) => {
          this.panel = '';
          this.run(() => this.workspace.openCompanion(key));
        },
        onSwitchHome: () => {
          this.companionProfileInitialPage = 'home-switch';
          this.panel = 'companion-profile';
        },
      })
    } else if (this.panel === 'companion-profile' && (this.view.taskCompanion || (this.view.cloudCompanion && !this.view.cloudCompanion.group))) {
      CompanionProfileSheet({
        workspace: this.workspace,
        buddy: (this.titleCompanion(!this.view.taskCompanion) || this.view.taskCompanion || this.view.cloudCompanion)!,
        hostName: this.hostName((this.view.taskCompanion || this.view.cloudCompanion)!.host),
        isCloud: !!((this.titleCompanion(!this.view.taskCompanion) || this.view.taskCompanion || this.view.cloudCompanion)?.homed ||
          (this.titleCompanion(!this.view.taskCompanion) || this.view.taskCompanion || this.view.cloudCompanion)?.isCloud ||
          (this.view.cloudCompanion && !this.view.cloudCompanion.group)),
        online: this.view.taskCompanion ? this.view.linked : !this.hostOffline(this.view.cloudCompanion!.host),
        sessionId: this.view.task || (this.view.taskCompanion || this.view.cloudCompanion)!.sessionId || '',
        showReplyTargets: !!this.view.showReplyTargets,
        initialPage: this.companionProfileInitialPage,
        onOpenVoiceSettings: () => { this.voiceSettingsReturn = 'companion-profile'; this.panel = 'voice-call-settings'; },
        onOpenSearch: () => {
          this.panel = '';
          if (this.view.task) this.taskSearchOpen = true;
        },
        onOpenTask: (hostId: string, taskId: string) => {
          this.panel = '';
          this.run(() => this.workspace.openHostTask(hostId, taskId));
        },
        onDeleted: () => {
          this.panel = '';
          this.run(async () => {
            if (this.view.cloudCompanion) this.workspace.closeCloudCompanion();
            else await this.workspace.back();
            await this.workspace.refreshCompanions();
          });
        },
        onMoved: () => {
          this.panel = '';
          this.run(async () => {
            if (this.view.cloudCompanion) this.workspace.closeCloudCompanion();
            else await this.workspace.back();
            await this.workspace.refreshCompanions();
          });
        },
      })
    } else if (this.panel === 'companion-import') {
      CompanionImportSheet({
        workspace: this.workspace,
        initialHost: this.importHost,
        hosts: (this.view.creationHosts || []).filter((h: CreationHost) => h.bot),
        devices: this.view.devices,
        onImported: (key: string) => {
          this.importHost = '';
          this.panel = '';
          if (key) this.run(async () => { await this.workspace.refreshCompanions(); await this.workspace.openCompanion(key); });
        },
      })
    } else if (this.panel === 'voice-call-settings' && (this.view.taskCompanion || (this.view.cloudCompanion && !this.view.cloudCompanion.group))) {
      VoiceCallSettingsSheet({
        workspace: this.workspace,
        hostId: (this.view.taskCompanion || this.view.cloudCompanion)!.host,
        botId: (this.view.taskCompanion || this.view.cloudCompanion)!.id,
        botName: (this.view.taskCompanion || this.view.cloudCompanion)!.title,
      })
    } else if (this.panel === 'home-add-buddy') {
      BuddyCreate({workspace:this.workspace,hosts:this.view.creationHosts || [],
        devices:this.view.devices,buddies:this.view.companions || [],
        openImport:(hostId:string)=>{ this.importHost = hostId; this.panel = 'companion-import'; },
        close:(key:string)=>{
          if (this.panel !== 'home-add-buddy') return;
          this.panel=''; if (key) this.run(()=>this.workspace.openCompanion(key));
        }})
    } else if (this.panel === 'home-layout') {
      this.displayChoices('layout',['list','text'])
    } else if (this.panel === 'home-info') {
      this.displayChoices('info',['buddy','project','harness','time','pr','tokens','cost'])
    } else if (this.panel === 'home-project-order') {
      this.displayChoices('project-order',['activity','custom'])
      if (this.effectiveProjectOrder().projectOrder === 'custom') {
        ForEach(this.manualProjects(),(group:HomeGroup, index:number) => {
          Row() {
            Text(group.head.projectName || this.basename(group.head.project || '')).fontColor($r('app.color.ink')).layoutWeight(1).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
            IconAction({icon:$r('sys.symbol.arrow_up'),label:this.homeLabel('up'),controlId:'project-up-'+index,available:index>0,onTap:()=>this.moveProject(group.key,-1)})
            IconAction({icon:$r('sys.symbol.arrow_down'),label:this.homeLabel('down'),controlId:'project-down-'+index,available:index+1<this.manualProjects().length,onTap:()=>this.moveProject(group.key,1)})
          }.width('100%').padding({ left:12 })
        }, (group: HomeGroup, index: number) => JSON.stringify([group.key, index, group.head.projectName]))
      }
    } else if (this.panel === 'home-filters') {
      OptionRow({label:$r('app.string.task_status'),value:this.filterLabel(this.statusFilter),control:'search-status',action:() => {this.panel='status';}})
      this.optionLink('engines', this.listOptions().engines.join(', ') || this.homeLabel('all'))
      this.optionLink('days', this.homeLabel(this.listOptions().days.toString()))
      this.optionLink('projects', this.listOptions().projects.length ? this.listOptions().projects.length.toString() : this.homeLabel('all'))
      ChoiceRow({label:this.homeLabel('automation'),multi:true,selected:this.listOptions().hideAutomation,control:'hide-automation',action:()=>this.selectDisplay('automation','')})
      ChoiceRow({label:$r('app.string.home_opt_show_buddies'),multi:true,selected:!this.listOptions().hideBuddies,control:'show-buddies',action:()=>this.selectDisplay('buddies','')})
      OptionRow({label:this.homeLabel('reset'),control:'reset-home-filters',action:()=>this.selectDisplay('reset','')})
    } else if (this.panel === 'home-engines') {
      this.displayChoices('engines',['cc','codex','pi'])
    } else if (this.panel === 'home-days') {
      this.displayChoices('days',['0','1','3','7','30'])
    } else if (this.panel === 'home-projects') {
      ForEach(Array.from(new Set(this.scopedRows().map((r:Item)=>this.groupKey(r)))),(key:string)=>{
        ChoiceRow({label:this.projectName(key),multi:true,selected:this.listOptions().projects.includes(key),control:'search-project-'+key,action:()=>{
          this.selectDisplay('projects',key);
        }})
      },(key:string)=>key)
    } else if (this.panel === 'worktree-branch' && this.treeChoice) {
      Scroll() {
        Column({ space: 12 }) {
          if (this.treeChoice.canDefer) {
            Column({ space: 8 }) {
              Text($r('app.string.worktree_short_label'))
                .fontSize(13 * this.uiScale).fontWeight(FontWeight.Medium).fontColor($r('app.color.muted')).width('100%')
              Row({ space: 4 }) {
                Button({ type: ButtonType.Capsule }) {
                  Text($r('app.string.worktree_isolate_on_demand'))
                    .fontSize(14 * this.uiScale)
                    .fontWeight(this.worktreeOnDemand ? FontWeight.Medium : FontWeight.Regular)
                    .fontColor(this.worktreeOnDemand ? $r('app.color.ink') : $r('app.color.muted'))
                }
                  .id('worktree-mode-on-demand')
                  .layoutWeight(1).height(34)
                  .backgroundColor(this.worktreeOnDemand ? $r('app.color.panel') : Color.Transparent)
                  .onClick(() => this.setWorktreeOnDemand(true))
                Button({ type: ButtonType.Capsule }) {
                  Text($r('app.string.worktree_isolate_now'))
                    .fontSize(14 * this.uiScale)
                    .fontWeight(!this.worktreeOnDemand ? FontWeight.Medium : FontWeight.Regular)
                    .fontColor(!this.worktreeOnDemand ? $r('app.color.ink') : $r('app.color.muted'))
                }
                  .id('worktree-mode-immediate')
                  .layoutWeight(1).height(34)
                  .backgroundColor(!this.worktreeOnDemand ? $r('app.color.panel') : Color.Transparent)
                  .onClick(() => this.setWorktreeOnDemand(false))
              }
                .padding(3)
                .backgroundColor($r('app.color.chip'))
                .borderRadius(18)
                .width('100%')
              Text(this.worktreeOnDemand ? $r('app.string.worktree_on_demand_hint') : $r('app.string.worktree_immediate_hint'))
                .fontSize(12.5 * this.uiScale).fontColor($r('app.color.muted')).width('100%')
            }.width('100%').padding({ left: 16, right: 16, top: 4 })
          }
          Column() {
            ForEach(this.treeChoice.branches, (branch: string) => {
              ChoiceRow({
                label: branch,
                selected: this.sourceBranch === branch,
                control: 'worktree-branch-' + branch,
                action: () => {
                  this.sourceBranch = branch;
                  this.panel = '';
                }
              })
            }, (branch: string) => branch)
          }.width('100%')
        }.width('100%').padding({ bottom: 16 })
      }.width('100%').layoutWeight(1)
    } else if (this.panel === 'companion-actions' && this.companionActionRow) {
      Column() {
        OptionRow({
          label: this.companionActionRow.pinned ? $r('app.string.companion_unpin') : $r('app.string.companion_pin'),
          value: '',
          grouped: true,
          leadingIcon: $r('sys.symbol.pin'),
          control: 'companion-menu-pin',
          action: () => {
            const row = this.companionActionRow;
            this.closePanel();
            if (!row) return;
            this.run(async () => {
              const ok = await this.workspace.toggleCompanionPin(row.key);
              if (ok) hapticLight();
            });
          }
        })
      }.width('100%').backgroundColor($r('app.color.panel')).borderRadius(16)
        .borderWidth(0.5).borderColor($r('app.color.line')).clip(true)
        .margin({ left: 16, right: 16, bottom: 16 })
    } else if (this.panel === 'companion-display') {
      Column() {
        if (this.homeCanCreateBuddy) {
          OptionRow({ label: this.homeLabel('add-buddy'), value: '', grouped: true, leadingIcon: $r('sys.symbol.plus'),
            control: 'companion-sheet-add', action: () => { this.panel = 'home-add-buddy'; } })
          Divider().strokeWidth('1px').color($r('app.color.line')).margin({ left: 16, right: 16 })
        }
        Row({ space: 12 }) {
          Text($r('app.string.show_collapsed_avatars')).fontSize(16 * this.uiScale).fontColor($r('app.color.ink')).layoutWeight(1)
            .accessibilityLevel('no').onClick(() => this.workspace.setCompanionDisplay('showCollapsedCompanionAvatars', !this.view.showCollapsedCompanionAvatars))
          Toggle({ type: ToggleType.Switch, isOn: this.view.showCollapsedCompanionAvatars }).id('show-collapsed-avatars')
            .selectedColor($r('app.color.action')).accessibilityText($r('app.string.show_collapsed_avatars'))
            .onChange((on: boolean) => this.workspace.setCompanionDisplay('showCollapsedCompanionAvatars', on))
        }.width('100%').constraintSize({ minHeight: 50 }).padding({ left: 16, right: 16 })
        Divider().strokeWidth('1px').color($r('app.color.line')).margin({ left: 16, right: 16 })
        OptionRow({
          label: $r('app.string.hidden_groups_title'),
          value: this.workspace.hiddenGroups().length ? this.workspace.hiddenGroups().length.toString() : '',
          grouped: true,
          control: 'companion-sheet-hidden-groups',
          action: () => {
            this.hiddenGroupRows = this.workspace.hiddenGroups();
            this.openChild('hidden-groups');
          },
        })
      }.width('100%').backgroundColor($r('app.color.panel')).borderRadius(16)
        .borderWidth(0.5).borderColor($r('app.color.line')).clip(true)
        .margin({ left: 16, right: 16, bottom: 16 })
    } else if (this.panel === 'hidden-groups') {
      if (this.hiddenGroupRows.length === 0) {
        Column() {
          Text($r('app.string.hidden_groups_empty'))
            .fontSize(14.5 * this.uiScale)
            .fontColor($r('app.color.muted'))
            .textAlign(TextAlign.Center)
        }.width('100%').layoutWeight(1).padding(24).justifyContent(FlexAlign.Center)
      } else {
        List() {
          ForEach(this.hiddenGroupRows, (group: HiddenGroupItem) => {
            ListItem() {
              Row({ space: 12 }) {
                Text(group.title)
                  .fontSize(15.5 * this.uiScale)
                  .fontWeight(FontWeight.Medium)
                  .fontColor($r('app.color.ink'))
                  .maxLines(1)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
                  .layoutWeight(1)
                Button($r('app.string.hidden_groups_restore'), { type: ButtonType.Capsule })
                  .id('restore-hidden-group-' + group.id)
                  .height(32)
                  .fontSize(13 * this.uiScale)
                  .fontColor($r('app.color.on_action'))
                  .backgroundColor($r('app.color.action'))
                  .enabled(!this.busy)
                  .onClick(() => this.run(async () => {
                    await this.workspace.restoreHiddenGroup(group.id);
                    this.hiddenGroupRows = this.workspace.hiddenGroups();
                    this.getUIContext().getPromptAction().showToast({ message: $r('app.string.hidden_groups_restored') });
                  }))
              }
                .width('100%')
                .constraintSize({ minHeight: 54 })
                .padding({ left: 16, right: 16, top: 8, bottom: 8 })
                .alignItems(VerticalAlign.Center)
            }
          }, (group: HiddenGroupItem) => group.id)
        }.width('100%').layoutWeight(1)
      }
    } else if (this.panel === 'maker-memory' && this.memoryTarget) {
      MakerMemoryEntrySheet({
        workspace: this.workspace,
        online: this.view.linked,
        target: this.memoryTarget,
        onClose: () => { this.memoryTarget = undefined; this.panel = ''; },
      })
    } else if (this.panel === 'status') {
      ForEach(['active', 'archived', 'all'], (filter: string) => {
        ChoiceRow({ label: this.filterLabel(filter), group: 'status', selected: this.statusFilter === filter,
          showReminder: filter === 'archived' && this.statusFilter === filter, action: () => { this.statusFilter = filter; this.panel = ''; }, control: 'status-' + filter })
      })
    } else if (this.panel === 'sort') {
      ChoiceRow({label:this.homeLabel('priority'), group:'sort',selected:this.listOptions().priority,control:'sort-priority',
        action:()=>{this.selectDisplay('priority','priority');this.panel='';}})
      ChoiceRow({ label: $r('app.string.recent'), group: 'sort', selected: !this.listOptions().priority && this.sortBy === 'recent', action: () => { this.selectDisplay('priority',''); this.sortBy = 'recent'; this.panel = ''; }, control: 'recent' })
      ChoiceRow({ label: $r('app.string.by_created'), group: 'sort', selected: !this.listOptions().priority && this.sortBy === 'created', action: () => { this.selectDisplay('priority',''); this.sortBy = 'created'; this.panel = ''; }, control: 'sort-created' })
    } else if (this.panel === 'group') {
      if (this.view.devices.length > 1) {
        ChoiceRow({ label: $r('app.string.computer'), multi: true, selected: this.groupDevices,
          action: () => { this.groupDevices = !this.groupDevices; this.panel = ''; }, control: 'group-device' })
      }
      ChoiceRow({ label: $r('app.string.project'), multi: true, selected: this.groupProjects, action: () => { this.groupProjects = !this.groupProjects; this.panel = ''; }, control: 'group-project' })
      ChoiceRow({ label: $r('app.string.dialogue'), multi: true, selected: this.groupDialogue, action: () => { this.groupDialogue = !this.groupDialogue; this.panel = ''; }, control: 'group-dialogue' })
      ChoiceRow({ label: $r('app.string.ungrouped'), multi: true, selected: !this.groupProjects && !this.groupDialogue && !(this.groupDevices && this.view.devices.length > 1), action: () => { this.groupProjects = false; this.groupDialogue = false; this.groupDevices = false; this.panel = ''; }, control: 'group-flat' })
    } else if (this.panel === 'x-questions') {
      TaskQuestionsPanel({
        items: this.userQuestionRows(),
        onJump: (id: string) => { this.jumpToQuestion(id); }
      })
    } else if (this.panel === 'x-info') {
      TaskInfoPanel({
        session: this.sessionPanel,
        computer: this.hostName(this.view.device),
        workspaceLabel: this.currentTaskItem()?.project || $r('app.string.dialogue'),
        workspacePath: this.view.taskDirectory || '',
        engine: this.view.agent || '',
        model: this.view.modelInfo?.title || this.view.model || '',
        permission: this.view.permission ? permissionLabel(this.view.permission) : '',
        canOpenFiles: !!this.view.taskDirectory && this.view.linked,
        extraDirs: this.view.extraDirs || [],
        canEditExtraDirs: this.sessionPanel ? this.sessionPanel.canEditExtraDirs() : false,
        isPi: this.view.agent === 'pi',
        canCompact: !this.view.running,
        snoozed: this.isRowSnoozed(this.currentTaskItem()),
        openFiles: () => { this.linkedFile = undefined; this.openChild('task-files'); },
        openPrs: () => this.openAction('prs'),
        openPlugins: () => this.openAction('plugins'),
        openSnooze: () => this.openAction('snooze'),
        openBranches: () => this.openAction('tree'),
        onCompact: () => this.compactCurrentTask(),
      })
    } else if (this.panel === 'x-snooze') {
      TaskSnoozeSheet({
        locale: this.interfaceLocale,
        snoozed: this.isRowSnoozed(this.currentTaskItem()),
        busy: this.busy,
        choose: (until: string | null) => this.run(async () => {
          const item = this.currentTaskItem();
          if (!item) return;
          const scoped: Item = { id: item.id, title: item.title, host: this.view.device };
          await this.updateHomeTask(scoped, until ? 'snooze' : 'unsnooze', until || '');
          this.panel = '';
        })
      })
    } else if (this.panel === 'row-snooze' && this.actionRow) {
      TaskSnoozeSheet({
        locale: this.interfaceLocale,
        snoozed: this.isRowSnoozed(this.actionRow),
        busy: this.busy,
        choose: (until: string | null) => this.run(async () => {
          const row = this.actionRow;
          if (!row) return;
          await this.updateHomeTask(row, until ? 'snooze' : 'unsnooze', until || '');
          this.actionRow = undefined;
          this.panel = '';
        })
      })
    } else if (this.panel === 'x-tree') {
      PiSessionTreePanel({
        session: this.sessionPanel,
        disabled: this.busy || !!this.view.running,
        onNavigated: () => { this.panel = ''; }
      })
    } else if (this.panel === 'x-rewind' && this.rewindImpact) {
      RewindPreviewPanel({
        impact: this.rewindImpact,
        busy: this.busy,
        cancel: () => this.closePanel(),
        confirm: () => this.run(async () => {
          const id = this.rewindRowId;
          const session = this.sessionPanel || this.workspace.taskActions();
          if (id) await session.rewindTo(id);
          this.rewindImpact = undefined;
          this.rewindRowId = '';
          this.panel = '';
        })
      })
    } else if (this.panel === 'x-plugins') {
      TaskPluginsSheet({
        session: this.sessionPanel,
        openPluginManager: () => { this.panel = 'manage-plugins'; }
      })
    } else if (this.panel.startsWith('x-')) {
      TaskActionPanel({kind:this.panel,projectEditor:this.homeProjectEditor,queued:this.view.queue || [],running:!!this.view.running,directory:this.view.taskDirectory || '',openFiles:() => { this.linkedFile = undefined; this.openChild('task-files'); },session:this.sessionPanel,openUrl:(url: string) => this.openPolicy(url),metrics:this.view.metrics,parentTask:this.view.sideParent || '',
        draft:this.view.draft,close:() => { this.panel = ''; }})
    } else if (this.panel === 'detail') {
      Scroll() {
        Column({ space: 12 }) {
          // 1. Centered status chips & attached tag badges directly under title
          if (this.currentTaskItem()?.pinnedAt || this.currentTaskItem()?.status === 'archived' || this.isRowSnoozed(this.currentTaskItem()) || this.menuTags.some((t: TaskOption) => !!t.selected)) {
            Flex({ wrap: FlexWrap.Wrap, justifyContent: FlexAlign.Center, space: { main: LengthMetrics.vp(6), cross: LengthMetrics.vp(6) } }) {
              ForEach(this.menuTags.filter((t: TaskOption) => !!t.selected), (tag: TaskOption) => {
                Row({ space: 5 }) {
                  Circle({ width: 8, height: 8 })
                    .fill(this.tagSwatchColor(tag.detail || ''))
                    .stroke('#D4D4CE')
                    .strokeWidth(0.5)
                  Text(tag.title)
                    .fontSize(12 * this.uiScale)
                    .fontColor('#111111')
                    .maxLines(1)
                }
                .padding({ left: 8, right: 8, top: 3, bottom: 3 })
                .borderRadius(10)
                .backgroundColor('#EAEAE5')
              }, (tag: TaskOption) => 'chip-' + tag.id)
              if (this.currentTaskItem()?.pinnedAt) {
                Text('已置顶')
                  .fontSize(12 * this.uiScale)
                  .fontWeight(500)
                  .fontColor('#5C5C58')
                  .padding({ left: 10, right: 10, top: 3, bottom: 3 })
                  .borderRadius(12)
                  .backgroundColor('#EAEAE5')
                  .border({ width: 0.5, color: '#DDDDD7' })
              }
              if (this.currentTaskItem()?.status === 'archived') {
                Text('已归档')
                  .fontSize(12 * this.uiScale)
                  .fontWeight(500)
                  .fontColor('#5C5C58')
                  .padding({ left: 10, right: 10, top: 3, bottom: 3 })
                  .borderRadius(12)
                  .backgroundColor('#EAEAE5')
                  .border({ width: 0.5, color: '#DDDDD7' })
              }
              if (this.isRowSnoozed(this.currentTaskItem())) {
                Text('稍后处理')
                  .fontSize(12 * this.uiScale)
                  .fontWeight(500)
                  .fontColor('#5C5C58')
                  .padding({ left: 10, right: 10, top: 3, bottom: 3 })
                  .borderRadius(12)
                  .backgroundColor('#EAEAE5')
                  .border({ width: 0.5, color: '#DDDDD7' })
              }
            }.width('100%').padding({ bottom: 2 })
          }

          if (this.view.taskCompanion && this.view.linked) {
            Column() {
              this.detailActionRow($r('app.string.companion_profile_title'), $r('sys.symbol.person'), undefined, false, true, 'task-companion-profile', () => { this.panel = 'companion-profile'; })
              this.detailActionRow($r('app.string.voice_call_settings_title'), $r('sys.symbol.phone'), undefined, false, true, 'task-voice-settings', () => { this.voiceSettingsReturn = 'detail'; this.panel = 'voice-call-settings'; })
            }.width('100%').backgroundColor('#FFFFFC').borderRadius(16).border({ width: 0.5, color: '#E6E6DF' }).clip(true)
          }

          // 2. Top 2-column quick cards: 提问导航 + 搜索
          Row({ space: 10 }) {
            if (this.userQuestionRows().length > 0) {
              Column() {
                Row() {
                  SymbolGlyph($r('sys.symbol.list_bullet')).fontSize(20).fontColor(['#111111'])
                  Blank()
                  Text(`${this.userQuestionRows().length} 条`)
                    .fontSize(12.5 * this.uiScale)
                    .fontColor('#7A7A76')
                }.width('100%').alignItems(VerticalAlign.Center)
                Blank()
                Text('提问导航')
                  .fontSize(15 * this.uiScale)
                  .fontWeight(500)
                  .fontColor('#0F0F0F')
                  .width('100%')
              }
              .id('task-question-nav')
              .layoutWeight(1)
              .height(78)
              .padding(14)
              .borderRadius(16)
              .backgroundColor('#F8F8F4')
              .border({ width: 0.5, color: '#E5E5DE' })
              .onClick(() => { this.openChild('x-questions'); })
            }

            Column() {
              Row() {
                SymbolGlyph($r('sys.symbol.magnifyingglass')).fontSize(20).fontColor(['#111111'])
              }.width('100%')
              Blank()
              Text('搜索')
                .fontSize(15 * this.uiScale)
                .fontWeight(500)
                .fontColor('#0F0F0F')
                .width('100%')
            }
            .id('search-session')
            .layoutWeight(1)
            .height(78)
            .padding(14)
            .borderRadius(16)
            .backgroundColor('#F8F8F4')
            .border({ width: 0.5, color: '#E5E5DE' })
            .onClick(() => { this.panel = ''; this.taskSearchOpen = true; })
          }.width('100%')

          // 3. Linked PR Status Pills
          if (this.view.taskTools && this.view.linked && !this.view.taskCompanion && this.menuPrs.length > 0) {
            Flex({ wrap: FlexWrap.Wrap, space: { main: LengthMetrics.vp(8), cross: LengthMetrics.vp(8) } }) {
              ForEach(this.menuPrs, (pr: PrMenuLink) => {
                Row({ space: 10 }) {
                  Image($r('app.media.menu_pr'))
                    .width(17)
                    .height(17)
                    .fillColor(this.prStatusTint(pr.status))
                  Column({ space: 2 }) {
                    Text(pr.title)
                      .fontSize(13.5 * this.uiScale)
                      .fontWeight(500)
                      .fontColor('#0F0F0F')
                      .maxLines(1)
                      .textOverflow({ overflow: TextOverflow.Ellipsis })
                    Text(pr.statusLabel)
                      .fontSize(12 * this.uiScale)
                      .fontColor('#6E6E6A')
                      .maxLines(1)
                  }.alignItems(HorizontalAlign.Start)
                }
                .padding({ left: 14, right: 16, top: 8, bottom: 8 })
                .borderRadius(22)
                .backgroundColor('#EAEAE5')
                .onClick(() => { this.run(() => this.openPolicy(pr.url)); })
              }, (pr: PrMenuLink) => pr.id + ':' + pr.statusLabel)
            }.width('100%')
          }

          // 4. White Task Usage Summary Card (tap opens TaskInfoPanel x-info)
          if (this.view.taskTools && this.view.linked && !this.view.taskCompanion) {
            TaskUsageCard({
              title: this.view.modelInfo?.title || this.view.model || '',
              providerName: this.view.modelInfo?.summary || '',
              brand: this.view.modelInfo?.brand,
              usage: this.menuUsage,
              loading: this.menuUsageLoading,
              onOpen: () => this.openAction('info'),
            })

            // 5. 「打开」Section: 远程桌面 / 远程终端 / 浏览远程文件
            Column({ space: 6 }) {
              Text('打开')
                .fontSize(13 * this.uiScale)
                .fontColor('#7A7A76')
                .padding({ left: 14, top: 4 })
                .width('100%')
              Column() {
                this.detailActionRow('远程桌面', undefined, $r('app.media.task_monitor'), false, true, 'menu-task-desktop', () => this.openChild('task-desktop'))
                this.detailActionRow('远程终端', undefined, $r('app.media.menu_terminal'), false, true, 'menu-task-terminal', () => this.openChild('task-terminal'))
                this.detailActionRow('浏览远程文件', $r('sys.symbol.folder'), undefined, false, !!this.view.taskDirectory, 'menu-task-files', () => {
                  this.linkedFile = undefined;
                  this.openChild('task-files');
                })
              }
              .width('100%')
              .backgroundColor('#FFFFFC')
              .borderRadius(16)
              .border({ width: 0.5, color: '#E6E6DF' })
              .clip(true)
            }.width('100%')

            // 6. 侧边追问 Standalone Card
            if (this.view.sideAvailable) {
              Column() {
                this.detailActionRow('侧边追问', undefined, $r('app.media.menu_side_chat'), false, true, 'task-sides', () => this.openAction('sides'))
              }
              .width('100%')
              .backgroundColor('#FFFFFC')
              .borderRadius(16)
              .border({ width: 0.5, color: '#E6E6DF' })
              .clip(true)
            }

            // 7. Core Task Actions Grouped Card: 重命名任务 / 复制任务链接 / 取消置顶(置顶任务)
            Column() {
              this.detailActionRow('重命名任务', $r('sys.symbol.pencil_line'), undefined, false, this.view.linked && !this.busy, 'rename-task', () => this.openRename())
              this.detailActionRow(this.menuLinkCopied ? '已复制链接' : '复制任务链接', $r('sys.symbol.link'), undefined, false, true, 'task-link', () => this.run(() => this.copyMenuTaskLink()))
              if (this.currentTaskItem()) {
                this.detailActionRow(
                  this.currentTaskItem()?.pinnedAt ? '取消置顶' : '置顶任务',
                  this.currentTaskItem()?.pinnedAt ? undefined : $r('sys.symbol.pin'),
                  this.currentTaskItem()?.pinnedAt ? $r('app.media.menu_pin_off') : undefined,
                  false,
                  !this.busy,
                  'task-pin',
                  () => this.run(() => this.currentTaskAction(this.currentTaskItem()?.pinnedAt ? 'unpin' : 'pin')),
                )
              }
            }
            .width('100%')
            .backgroundColor('#FFFFFC')
            .borderRadius(16)
            .border({ width: 0.5, color: '#E6E6DF' })
            .clip(true)

            // 8. 移动任务 Standalone Card
            if (this.view.canMove) {
              Column() {
                this.detailActionRow('移动任务', $r('sys.symbol.folder'), undefined, false, !this.busy, 'task-move', () => this.openAction('move'))
              }
              .width('100%')
              .backgroundColor('#FFFFFC')
              .borderRadius(16)
              .border({ width: 0.5, color: '#E6E6DF' })
              .clip(true)
            }

            // 9. 共享任务 Standalone Card
            Column() {
              this.detailActionRow('共享任务', $r('sys.symbol.link'), undefined, false, true, 'task-share', () => this.openAction('share'))
            }
            .width('100%')
            .backgroundColor('#FFFFFC')
            .borderRadius(16)
            .border({ width: 0.5, color: '#E6E6DF' })
            .clip(true)

            // 10. Inline 标签 Colored Circles Picker Row
            Column({ space: 6 }) {
              Text('标签')
                .fontSize(13 * this.uiScale)
                .fontColor('#7A7A76')
                .width('100%')
              Row() {
                ForEach(this.menuTags.slice(0, 7), (tag: TaskOption) => {
                  Stack({ alignContent: Alignment.Center }) {
                    Circle({ width: 22, height: 22 })
                      .fill(this.tagSwatchColor(tag.detail || ''))
                      .stroke(tag.selected ? '#111111' : (tag.detail === 'white' || tag.detail === 'none' ? '#CCCCCC' : Color.Transparent))
                      .strokeWidth(tag.selected ? 2 : 0.8)
                    if (tag.selected) {
                      SymbolGlyph($r('sys.symbol.checkmark'))
                        .fontSize(11)
                        .fontColor([tag.detail === 'white' || tag.detail === 'yellow' ? '#111111' : '#FFFFFF'])
                    }
                  }
                  .width(38)
                  .height(38)
                  .onClick(() => { this.toggleMenuTag(tag); })
                }, (tag: TaskOption) => tag.id + ':' + (tag.selected ? '1' : '0'))

                Stack({ alignContent: Alignment.Center }) {
                  SymbolGlyph($r('sys.symbol.more'))
                    .fontSize(14)
                    .fontColor(['#5C5C58'])
                }
                .id('task-tags')
                .width(26)
                .height(26)
                .borderRadius(13)
                .border({ width: 1, color: '#9E9E98' })
                .margin({ left: 4, right: 4 })
                .onClick(() => { this.openAction('tags'); })
              }
              .width('100%')
              .height(42)
              .justifyContent(FlexAlign.SpaceBetween)
              .alignItems(VerticalAlign.Center)
            }
            .width('100%')
            .padding({ top: 10, bottom: 10, left: 4, right: 4 })
            .border({ width: { top: 0.5, bottom: 0.5 }, color: '#E2E2DC' })

            // 11. 归档 Standalone Card
            if (this.currentTaskItem()) {
              Column() {
                this.detailActionRow(
                  this.currentTaskItem()?.status === 'archived' ? '取消归档' : '归档',
                  $r('sys.symbol.archivebox'),
                  undefined,
                  false,
                  !this.busy,
                  'task-archive',
                  () => this.run(() => this.currentTaskAction(this.currentTaskItem()?.status === 'archived' ? 'restore' : 'archive')),
                )
              }
              .width('100%')
              .backgroundColor('#FFFFFC')
              .borderRadius(16)
              .border({ width: 0.5, color: '#E6E6DF' })
              .clip(true)
            }

            // 12. 删除任务 Standalone Red Card
            Column() {
              this.detailActionRow(
                '删除任务',
                $r('sys.symbol.trash'),
                undefined,
                true,
                !this.busy,
                'task-delete',
                () => {
                  const session = this.workspace.taskActions();
                  this.confirmAction($r('app.string.session_delete_task'), $r('app.string.session_delete_task_confirm'), () => session.deleteTask());
                },
              )
            }
            .width('100%')
            .backgroundColor('#FFFFFC')
            .borderRadius(16)
            .border({ width: 0.5, color: '#E6E6DF' })
            .clip(true)
          } else {
            // Non-taskTools fallback (e.g. companion or offline task)
            Column() {
              this.detailActionRow('重命名任务', $r('sys.symbol.pencil_line'), undefined, false, this.view.linked && !this.busy, 'rename-task', () => this.openRename())
            }
            .width('100%')
            .backgroundColor('#FFFFFC')
            .borderRadius(16)
            .border({ width: 0.5, color: '#E6E6DF' })
            .clip(true)
          }
        }.width('100%').padding({ left: 16, right: 16, top: 2, bottom: 20 })
      }.align(Alignment.Top).layoutWeight(1).scrollBar(BarState.Off)
    } else if (this.panel === 'row-actions' && this.actionRow) {
      this.taskRowMenu(this.actionRow)
    } else if (this.panel === 'rename') {
      if (!this.actionRow && this.view.taskTools) {
        PillAction({label:$r('app.string.rename_suggest'),available:!this.suggesting && !this.busy,onTap:() => this.suggestName()}).id('rename-suggest')
      }
      TextInput({ text: this.renaming }).fontSize(16 * this.uiScale).id('rename-input').maxLength(200).onChange((v: string) => { this.renameEdits++; this.renaming = v; })
      PillAction({ label: $r('app.string.save'), prominent: true, available: !this.busy && !!this.renaming.trim(), onTap: () => this.run(async () => {
        if (this.actionRow) await this.updateHomeTask(this.actionRow, 'rename', this.renaming);
        else await this.workspace.rename(this.renaming);
        this.actionRow = undefined; this.panel = '';
      }) })
    } else if (this.panel === 'model-settings' && this.settingsOption && this.modelSettings) {
      ModelSettingsPanel({ option: this.settingsOption, settings: this.modelSettings, agent: this.view.agent || '',
        locale: this.interfaceLocale, available: !this.busy && this.view.linked && !this.view.running,
        change: (patch: ModelParameterChange) => { this.run(() => this.changeModelParameter(patch)); },
        toggleFavorite: () => { this.run(() => this.toggleCurrentModelFavorite()); },
        restoreRecommended: () => { this.run(() => this.restoreCurrentModelRecommended()); } })
    } else if (this.panel === 'model') {
      if (!this.modelPickerLegacy) {
        Column({ space: 8 }) {
          Row({ space: 8 }) {
            SymbolGlyph($r('sys.symbol.magnifyingglass')).fontSize(16).fontColor([$r('app.color.muted')])
            TextInput({
              text: this.modelQuery,
              placeholder: managementText(this.interfaceLocale, 'models.picker.searchPlaceholder') || '搜索模型…',
            })
              .id('model-search-input')
              .layoutWeight(1)
              .fontSize(14 * this.uiScale)
              .fontColor($r('app.color.ink'))
              .placeholderColor($r('app.color.faint'))
              .backgroundColor(Color.Transparent)
              .padding({ left: 0, right: 0, top: 6, bottom: 6 })
              .onChange((val: string) => { this.modelQuery = val; })
              .onFocus(() => { this.modelSearchFocused = true; })
              .onBlur(() => { this.modelSearchFocused = false; })
            if (this.modelQuery) {
              Button({ type: ButtonType.Circle }) {
                SymbolGlyph($r('sys.symbol.xmark')).fontSize(12).fontColor([$r('app.color.muted')])
              }.width(24).height(24).padding(0).backgroundColor(Color.Transparent)
                .id('model-search-clear')
                .onClick(() => { this.modelQuery = ''; })
            }
          }.margin({ left: 16, right: 16 }).padding({ left: 12, right: 10, top: 2, bottom: 2 }).borderRadius(10).backgroundColor($r('app.color.chip'))
          if (this.modelFilters.length > 1) {
            Scroll() {
              Row({ space: 6 }) {
                ForEach(this.modelFilters, (tile: UnifiedPickerFilter, idx: number) => {
                  if (tile.kind === 'remote' && idx > 0 && this.modelFilters[idx - 1].kind !== 'remote') {
                    Row().width(1).height(24).backgroundColor($r('app.color.line')).margin({ left: 2, right: 2 })
                  }
                  Button({ type: ButtonType.Normal }) {
                    Column({ space: 2 }) {
                      Row({ space: 4 }) {
                        if (tile.kind === 'all') {
                          SymbolGlyph($r('sys.symbol.square_grid_2x2')).fontSize(15)
                            .fontColor([this.modelFilter === tile.id ? $r('app.color.on_action') : $r('app.color.ink')])
                        } else if (tile.kind === 'group') {
                          SymbolGlyph($r('sys.symbol.wand_and_stars')).fontSize(15)
                            .fontColor([this.modelFilter === tile.id ? $r('app.color.on_action') : $r('app.color.ink')])
                        } else if (tile.brand) {
                          ModelBrandIcon({ brand: tile.brand, control: 'filter-' + tile.id, glyphSize: 16, inverted: this.modelFilter === tile.id })
                        }
                        Text(tile.label)
                          .fontSize(12 * this.uiScale)
                          .fontWeight(this.modelFilter === tile.id ? FontWeight.Medium : FontWeight.Regular)
                          .fontColor(this.modelFilter === tile.id ? $r('app.color.on_action') : $r('app.color.ink'))
                          .maxLines(1)
                        if (tile.quotaRemaining !== undefined) {
                          Text(`${tile.quotaRemaining}%`)
                            .fontSize(11 * this.uiScale)
                            .fontColor(this.modelFilter === tile.id ? $r('app.color.on_action') : this.quotaBadgeColor(tile.quotaLevel || ''))
                            .maxLines(1)
                        }
                      }.alignItems(VerticalAlign.Center)
                      if (tile.remoteDeviceName) {
                        Text(tile.remoteDeviceName)
                          .fontSize(10 * this.uiScale)
                          .fontColor(this.modelFilter === tile.id ? $r('app.color.on_action') : $r('app.color.faint'))
                          .maxLines(1)
                      }
                    }.padding({ left: 10, right: 10, top: 6, bottom: 6 })
                  }.id('model-filter-' + tile.id).constraintSize({ minHeight: 34 }).padding(0).borderRadius(10)
                    .backgroundColor(this.modelFilter === tile.id ? $r('app.color.action') : $r('app.color.chip'))
                    .accessibilitySelected(this.modelFilter === tile.id)
                    .onClick(() => { this.modelFilter = tile.id; })
                }, (tile: UnifiedPickerFilter) => tile.id)
              }.padding({ left: 16, right: 16 })
            }.scrollable(ScrollDirection.Horizontal).scrollBar(BarState.Off).width('100%')
          }
          if (!this.modelQuery.trim() && this.modelFilter === 'all' && this.modelSubTabs.length > 1) {
            Scroll() {
              Row({ space: 6 }) {
                ForEach(this.modelSubTabs, (tab: UnifiedPickerSubTab) => {
                  Button({ type: ButtonType.Capsule }) {
                    Text(tab.label)
                      .fontSize(12 * this.uiScale)
                      .fontWeight(this.modelSubTab === tab.key ? FontWeight.Medium : FontWeight.Regular)
                      .fontColor(this.modelSubTab === tab.key ? $r('app.color.on_action') : $r('app.color.muted'))
                      .padding({ left: 12, right: 12, top: 5, bottom: 5 })
                  }.id('model-subtab-' + tab.key).constraintSize({ minHeight: 30 }).padding(0)
                    .backgroundColor(this.modelSubTab === tab.key ? $r('app.color.action') : $r('app.color.chip'))
                    .accessibilitySelected(this.modelSubTab === tab.key)
                    .onClick(() => { this.modelSubTab = tab.key; })
                }, (tab: UnifiedPickerSubTab) => tab.key)
              }.padding({ left: 16, right: 16 })
            }.scrollable(ScrollDirection.Horizontal).scrollBar(BarState.Off).width('100%')
          }
        }.width('100%').padding({ left: 0, right: 0, top: 4, bottom: 4 })
      }
      List({ scroller: this.modelListScroller }) {
        if (this.creating && this.modelPickerLegacy) {
          ListItem() { OptionRow({ label: $r('app.string.engine'), value: this.view.agent || $r('app.string.host_default'), action: () => this.run(async () => {
            const engines = await this.workspace.engines();
            if (this.panel === 'model') { this.engineOptions = engines; this.openChild('engines'); }
          }), control: 'picker-engine' }) }.sheetInset()
        }
        ForEach(this.filteredModelChoices(), (opt: PreferenceOption) => {
          if (opt.sectionBrand) {
            ListItem() {
              Row({ space: 8 }) {
                if (opt.sectionKind === 'favorites') {
                  SymbolGlyph($r('sys.symbol.star_fill')).fontSize(15).fontColor([$r('app.color.warning')])
                } else if (opt.sectionKind === 'group') {
                  SymbolGlyph($r('sys.symbol.wand_and_stars')).fontSize(15).fontColor([$r('app.color.ink')])
                } else {
                  ModelBrandIcon({ brand: opt.sectionBrand, control: 'provider-' + (opt.sectionKey || opt.provider || '') })
                }
                Text(opt.sectionTitle || opt.summary).fontSize(13 * this.uiScale).fontWeight(FontWeight.Medium).fontColor($r('app.color.muted'))
                  .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis }).layoutWeight(1)
                if (opt.sectionQuota) {
                  Text(opt.sectionQuota).fontSize(12 * this.uiScale).fontColor($r('app.color.faint')).maxLines(1)
                }
              }.padding({ left: 12, right: 12, top: 10, bottom: 4 }).width('100%').accessibilityGroup(true)
            }.sheetInset()
          }
          ListItem() {
            ModelPickerRow({ option: opt,
              selected: selectedModel(opt, this.view.model, this.view.provider, this.view.agent, this.view.agentDeviceId, this.view.modelGroupId),
              available: !this.busy && this.view.linked && !this.view.running,
              locale: this.interfaceLocale,
              choose: () => this.run(async () => {
                const wasSafetyRetry = this.safetySwitchPending;
                const prevModel = this.view.model;
                const prevProvider = this.view.provider;
                await this.workspace.applyPreference('model', opt.id);
                this.safetySwitchPending = false;
                if (this.panel === 'model') { this.modelQuery = ''; this.modelSearchFocused = false; this.panel = ''; }
                if (wasSafetyRetry && (this.view.model !== prevModel || this.view.provider !== prevProvider)) {
                  this.getUIContext().getPromptAction().showToast({ message: $r('app.string.safety_switching_toast') });
                  await this.workspace.retryAfterSafetyRefusal();
                }
              }),
              configure: () => this.run(() => this.showModelSettings(opt)),
              quickChange: (patch: ModelParameterChange) => { this.run(() => this.quickChangeModelParameter(opt, patch)); } })
          }.sheetInset()
        }, (opt: PreferenceOption) => opt.listKey || opt.id)
        if (this.loadingModels) {
          ListItem() {
            Row() { LoadingProgress().width(24).height(24).color($r('app.color.muted')) }
              .width('100%').justifyContent(FlexAlign.Center).padding(24)
          }.sheetInset()
        } else if (this.notice && !this.choices.length) {
          ListItem() {
            Row() {
              PillAction({ label: $r('app.string.retry'), available: !this.busy && this.view.linked,
                onTap: () => this.run(() => this.showChoices('model')) }).id('model-retry')
            }.width('100%').justifyContent(FlexAlign.Center).padding(16)
          }.sheetInset()
        } else if (!this.filteredModelChoices().length) {
          ListItem() {
            Text(this.modelSubTab === 'favorites'
              ? (managementText(this.interfaceLocale, 'models.unified.favoritesEmpty') || $r('app.string.no_choices'))
              : this.modelQuery.trim()
                ? (managementText(this.interfaceLocale, 'models.picker.noResults') || $r('app.string.no_choices'))
                : $r('app.string.no_choices'))
              .fontSize(14 * this.uiScale).fontColor($r('app.color.muted'))
              .width('100%').textAlign(TextAlign.Center).padding(24)
          }.sheetInset()
        }
      }.layoutWeight(1).width('100%').contentEndOffset(20)
    } else if (this.panel === 'permission') {
      List() {
        if (this.choices.length > 0) {
          ListItem() {
            Column() {
              ForEach(this.choices, (opt: PreferenceOption, idx: number) => {
                if (idx > 0) {
                  Divider().color($r('app.color.line')).strokeWidth(0.5).margin({ left: 14, right: 14 })
                }
                ChoiceRow({ label: permissionLabel(opt.id, opt.title), detail: opt.summary || '', description: opt.summary || '',
                  control: 'pref-' + opt.id, group: 'permission', selected: opt.id === this.view.permission, grouped: true,
                  available: !this.busy && this.view.linked && !this.view.running, action: () => this.run(async () => {
                    await this.workspace.applyPreference('permission', opt.id); this.panel = '';
                  }) })
              }, (opt: PreferenceOption) => opt.id)
            }.width('100%').backgroundColor($r('app.color.panel')).borderRadius(14)
              .borderWidth(0.5).borderColor($r('app.color.line')).clip(true).margin({ top: 6, bottom: 12 })
          }.sheetInset()
        } else {
          ListItem() {
            Text($r('app.string.no_choices')).fontSize(14 * this.uiScale).fontColor($r('app.color.muted'))
              .width('100%').textAlign(TextAlign.Center).padding(24)
          }.sheetInset()
        }
      }.layoutWeight(1).width('100%')
    }
  }

  private pickAttachment(kind: string): void {
    this.panel = '';
    this.inputOpen = true;
    this.uploadAttachment(kind);
  }

  private async uploadAttachment(kind: string, retryId?: string): Promise<void> {
    this.notice = '';
    try {
      if (kind) await this.workspace.addFile(kind);
      else await this.workspace.retryFile(retryId);
    } catch (e) {
      if (!this.view.failedFile) this.notice = (e as Error).message;
    }
  }

  private projectName(key: string): ResourceStr {
    const row = this.scopedRows().find((r: Item) => this.groupKey(r) === key);
    if (!row) return $r('app.string.all_projects');
    return row.project ? (this.scope ? this.basename(row.project) : this.hostName(row.host || '') + ' · ' + this.basename(row.project)) : $r('app.string.dialogue');
  }

  private sheetGutter(): number {
    return ['attachments', 'display', 'companion-display', 'hidden-groups', 'companion-glance', 'companion-profile', 'group-topics', 'maker-memory', 'hosts', 'new-host', 'projects', 'browse', 'filter', 'detail', 'model', 'model-settings', 'permission', 'accounts', 'x-info', 'x-questions', 'x-tree', 'x-rewind'].includes(this.panel) ? 0 : 16;
  }

  private sheetHasBack(): boolean {
    if (this.childPanel && this.panel === this.childPanel) return true;
    return ['voice-call-settings', 'companion-import', 'hidden-groups', 'browse', 'path', 'home-engines', 'home-days', 'home-projects',
      'home-layout', 'home-info', 'home-filters', 'home-project-order', 'status', 'sort', 'group',
      'row-snooze'].includes(this.panel) || this.panel.startsWith('x-');
  }

  @Builder
  sheetGroupLabel(label: ResourceStr, first: boolean = false) {
    Text(label).fontSize(13 * this.uiScale).lineHeight(18 * this.uiScale).fontWeight(600)
      .fontColor($r('app.color.faint')).width('100%').textAlign(TextAlign.Start)
      .padding({ left: 10, right: 10, top: first ? 4 : 16, bottom: 6 })
  }

  @Builder
  sheetContent() {
    Column({ space: 4 }) {
      if (this.panel !== 'companion-glance' && this.panel !== 'group-topics' && this.panel !== 'maker-memory') {
        Row() {
          if (this.sheetHasBack()) {
            Button({ type: ButtonType.Circle }) {
              SymbolGlyph($r('sys.symbol.chevron_left'))
                .fontSize(16).fontColor([$r('app.color.ink')])
            }.id('sheet-back').width(34).height(34).padding(0)
              .responseRegion({ x: -5, y: -5, width: 44, height: 44 })
              .backgroundColor($r('app.color.chip'))
              .accessibilityText($r('app.string.back'))
              .enabled(!this.busy).onClick(() => this.closePanel())
          } else {
            Blank().width(34)
          }
          Text(this.panelTitle()).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis }).textAlign(TextAlign.Center)
            .fontSize(17 * this.uiScale).fontWeight(600).fontColor($r('app.color.ink')).layoutWeight(1)
          Blank().width(34)
        }.width('100%').height(46).alignItems(VerticalAlign.Center).padding({ left: 16, right: 16, top: 2, bottom: 4 })
      }
      this.errorNotice()
      if (['display','home-projects','home-project-order','home-info','home-filters','home-days','home-engines'].includes(this.panel)) {
        Scroll() { Column({space:4}) { this.sheetOptions() }.width('100%').alignItems(HorizontalAlign.Start).padding({left:16,right:16}) }
          .width('100%').layoutWeight(1).scrollBar(BarState.Auto)
      } else {
        Column({ space: 4 }) { this.sheetOptions() }
          .layoutWeight(1).width('100%').alignItems(HorizontalAlign.Start).padding({ left: this.sheetGutter(), right: this.sheetGutter() })
      }
    }.width('100%').height('100%').padding({ bottom: 12 })
      .backgroundColor(this.panel === 'model' || this.panel === 'companion-glance' ? $r('app.color.panel') : $r('app.color.canvas'))
  }

  @Builder
  newForm() {
    Stack() {
      Column({ space: 6 }) {
        Blank().layoutWeight(1)
        OptionRow({ label: $r('app.string.computer'), value: this.hostName(this.view.device) || $r('app.string.select_host'), action: () => { this.panel = 'new-host'; }, control: 'new-task-host' })
        if (this.view.legacyPicker) {
          OptionRow({ label: $r('app.string.engine'), value: this.view.agent || $r('app.string.host_default'), action: () => this.run(() => this.showChoices('engines')), control: 'new-task-engine' })
        }
        OptionRow({ label: $r('app.string.workspace_label'), value: this.project ? this.basename(this.project) : $r('app.string.dialogue'), action: () => { this.panel = 'projects'; this.refreshNewTaskProjects(); }, control: 'new-task-project' })
        if (this.treeChoice) {
          Row(){
            Text($r('app.string.worktree_use')).fontColor($r('app.color.ink')).layoutWeight(1)
            Toggle({type:ToggleType.Switch,isOn:this.useTree}).id('new-worktree').accessibilityText($r('app.string.worktree_use'))
              .onChange((on:boolean)=>{ if(on!==this.useTree) this.run(()=>this.selectWorktree(on)); })
          }.height(44).width('100%')
        }
        if (this.useTree && this.treeChoice) {
          OptionRow({
            label: $r('app.string.worktree_branch'),
            value: this.treeChoice.canDefer
              ? (this.sourceBranch + ' · ' + this.cachedString(this.worktreeOnDemand ? $r('app.string.worktree_isolate_on_demand') : $r('app.string.worktree_isolate_now')))
              : this.sourceBranch,
            action: () => { this.panel = 'worktree-branch'; },
            control: 'new-worktree-branch',
          })
        }
        Column() {
          this.composer()
        }.width('100%')
      }.width('100%').height('100%').padding({ left: 16, right: 16 })
    }.width('100%').layoutWeight(1)
  }

  private refreshTaskPrLinks(device: string, task: string): void {
    if (!device || !task) return;
    this.workspace.taskActions().prMenuLinks().then((prs: PrMenuLink[]) => {
      if (this.view.device === device && this.view.task === task) {
        this.taskPrLinks = prs;
      }
    }).catch(() => {});
  }

  private refreshNewTaskProjects(force: boolean = false): void {
    const device = this.view.device;
    if (!device) return;
    this.workspace.recentProjects(force).then((paths: string[]) => {
      if (this.view.device === device) this.recentProjectPaths = paths;
    }).catch(() => {});
  }

  private newTaskProjectChoices(): string[] {
    const seen = new Set<string>();
    const out: string[] = [];
    for (const p of this.recentProjectPaths) {
      if (p && !seen.has(p)) { seen.add(p); out.push(p); }
    }
    for (const t of this.view.tasks) {
      const p = t.project || '';
      if (p && !seen.has(p)) { seen.add(p); out.push(p); }
    }
    return out;
  }

  private listIsFiltered(): boolean {
    const options = this.listOptions();
    return !!this.query.trim() || !!options.projects.length || !!options.engines.length ||
      !!options.days || options.hideAutomation || options.hideBuddies || this.statusFilter !== 'active';
  }

  private showsBuddies(): boolean {
    const options = this.listOptions();
    return !options.projects.length && !options.engines.length && this.statusFilter !== 'archived';
  }

  private matchingCompanions(): Companion[] {
    const days = this.listOptions().days;
    const cutoff = Date.now() - days * 86400000;
    return matchingCompanions(this.directoryData.companions || [], this.query, '')
      .filter((row: Companion) => !days || (row.updated || 0) >= cutoff);
  }

  private buddyTime(timestamp: number): string {
    try {
      const manager = this.getUIContext().getHostContext()!.resourceManager;
      return buddySidebarTime(timestamp, (resource: string, count: number) => manager.getStringByNameSync(resource, count));
    } catch {
      return '';
    }
  }

  private companionSummary(row: Companion): string {
    if (row.recentCall) return this.cachedString($r('app.string.call_history'));
    return row.preview || row.subtitle || this.cachedString($r('app.string.companion_no_preview'));
  }

  private companionDescription(row: Companion): string {
    return row.group ? this.cachedString($r('app.string.group_chat')) : '';
  }

  private companionsAttention(rows: Companion[]): string {
    let hasError = false;
    let hasUnread = false;
    for (const row of rows) {
      if (row.badge === 'awaiting') return 'awaiting';
      if (row.badge === 'error') hasError = true;
      if ((row.unread && row.unread > 0) || row.unreadHint || row.badge === 'unread' || row.badge === 'done') hasUnread = true;
    }
    if (hasError) return 'error';
    return hasUnread ? 'unread' : '';
  }

  private companionAttentionColor(attention: string): Resource {
    if (attention === 'awaiting') return $r('app.color.status_awaiting');
    if (attention === 'error') return $r('app.color.status_error');
    return $r('app.color.buddy_unread');
  }

  @Builder
  swipeCompanionHeader() {
    Row() {
      IconAction({ icon: $r('sys.symbol.ellipsis_circle'), label: $r('app.string.more_actions'),
        controlId: 'companions-swipe-more', onTap: () => {
          hapticTick();
          this.homeScroller.closeAllSwipeActions();
          this.panel = 'companion-display';
        } })
    }.padding({ right: 8 })
  }

  @Builder
  homePortrait(row:Companion, size:number) {
    Stack({alignContent:Alignment.BottomEnd}) {
      CompanionAvatar({ row, portraitSize:size, load:(buddy:Companion,visible:()=>boolean)=>this.workspace.companionAvatar(buddy,visible) })
      if ((row.badge && row.badge !== 'idle') || (!row.group && row.unreadHint) || (!row.group && row.unread && row.unread > 0) || (row.group && !row.muted && row.mentioned)) {
        Circle().width(10).height(10).fill(row.badge === 'error' ? $r('app.color.status_error') : row.badge === 'running' ? $r('app.color.running') :
          row.badge === 'done' ? $r('app.color.status_done') : row.badge === 'awaiting' ? $r('app.color.status_awaiting') : $r('app.color.buddy_unread'))
          .stroke($r('app.color.canvas')).strokeWidth(2).id('buddy-dot-'+row.key)
      }
    }.width(size).height(size)
  }

  private canCreateBuddy():boolean {
    return !this.query.trim() && this.directoryData.canCreateBuddy;
  }

  @Builder
  buddyListItem(row: Companion) {
    ListItem() {
      Button({ type: ButtonType.Normal }) {
        Row({ space: 12 }) {
          this.homePortrait(row,44)
          Column() {
            Row({ space: 4 }) {
              Text(row.title).id('companion-name').fontSize(18 * this.uiScale).lineHeight(28 * this.uiScale)
                .fontWeight(FontWeight.Medium).fontColor($r('app.color.ink')).maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis }).flexShrink(1)
              if (row.external) {
                Text(this.homeLabel('external')).id('buddy-external-' + row.key).fontSize(11 * this.uiScale)
                  .lineHeight(16 * this.uiScale).fontWeight(FontWeight.Medium).fontColor($r('app.color.buddy_external'))
                  .backgroundColor($r('app.color.buddy_external_surface')).padding({ left: 6, right: 6 }).borderRadius(4)
              }
              if (row.pinned) {
                SymbolGlyph($r('sys.symbol.pin')).fontSize(12).fontColor([$r('app.color.faint')]).id('buddy-pin-' + row.key)
              }
              Blank().layoutWeight(1)
              if (row.updated) {
                Text(this.buddyTime(row.updated)).fontSize(13 * this.uiScale).lineHeight(22 * this.uiScale)
                  .fontColor($r('app.color.faint')).id('buddy-time-' + row.key)
              }
            }.width('100%')
            Row({ space: 4 }) {
              Text(this.companionSummary(row)).id(row.recentCall || row.preview ? 'companion-preview' : 'companion-subtitle')
                .fontSize(15 * this.uiScale).lineHeight(26 * this.uiScale).fontColor($r('app.color.muted'))
                .layoutWeight(1).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
              if (row.unread && row.unread > 0 && (!row.group || !row.muted || row.mentioned)) {
                Text((row.mentioned ? '@ ' : '') + (row.unread > 99 ? '99+' : row.unread.toString()))
                  .fontSize(13 * this.uiScale).lineHeight(22 * this.uiScale).fontWeight(FontWeight.Medium)
                  .fontColor(row.group && !row.mentioned ? $r('app.color.muted') : $r('app.color.buddy_unread')).id('buddy-unread-' + row.key)
              } else if (!row.group && row.unreadHint) {
                Circle().width(8).height(8)
                  .fill(row.badge === 'done' ? $r('app.color.status_done') : $r('app.color.buddy_unread'))
                  .accessibilityText(this.homeLabel('unread'))
              }
            }.width('100%')
          }.alignItems(HorizontalAlign.Start).layoutWeight(1)
        }.width('100%')
      }.id('companion-row-' + row.key).constraintSize({ minHeight: 78 }).width('100%').padding({left:16,right:16}).backgroundColor(Color.Transparent)
        .onVisibleAreaChange([0], (visible: boolean, ratio: number) => {
          if (!row.group && !row.actor) this.workspace.loadCompanionCall(row.key, visible && ratio > 0);
        })
        .onDisAppear(() => { if (!row.group && !row.actor) this.workspace.loadCompanionCall(row.key, false); })
        .priorityGesture(LongPressGesture({ repeat: false }).onAction(() => {
          if (!row.canPin) return;
          hapticLight();
          this.companionActionRow = row;
          this.panel = 'companion-actions';
        }))
        .accessibilityText([row.title, this.companionSummary(row)].join('，')).accessibilityDescription(this.companionDescription(row)).onClick(() => this.openConversation('companion:' + row.key, () => this.workspace.openCompanion(row.key)))
    }
  }

  @Builder
  companionSection() {
    if (this.homeCanCreateBuddy || this.homeCompanions.length || (this.directoryData.companionError && !this.query.trim())) {
      ListItem() {
        Row() {
          Button({ type: ButtonType.Normal }) {
            Row({ space: 8 }) {
              DisclosureChevron({ expanded: !this.homeCompanionsCollapsed || !!this.query.trim(), glyphSize: 14, boxSize: 22 })
              Text($r('app.string.companions')).fontSize(16 * this.uiScale).fontWeight(FontWeight.Medium).fontColor($r('app.color.ink'))
                .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis }).layoutWeight(1)
              if (this.homeCompanions.length && (!this.homeCompanionsCollapsed || !!this.query.trim() || !this.homeShowCollapsedAvatars)) {
                Text(this.homeCompanions.length.toString()).id('companions-count').fontSize(13 * this.uiScale).fontColor($r('app.color.faint'))
              }
              if (this.homeCompanionsCollapsed && !this.query.trim() && this.companionsAttention(this.homeCompanions)) {
                Circle().width(10).height(10).fill(this.companionAttentionColor(this.companionsAttention(this.homeCompanions)))
                  .id('companions-attention').accessibilityText(this.homeLabel('unread'))
              }
            }.width('100%')
          }.id('companions-header').constraintSize({ minHeight: 56 }).layoutWeight(1).padding({ left: 12, right: 16, top: 8, bottom: 8 }).backgroundColor(Color.Transparent)
            .priorityGesture(LongPressGesture({ repeat: false }).onAction(() => {
              if (this.query.trim()) return;
              hapticLight();
              this.panel = 'companion-display';
            }))
            .onClick(() => {
              if (this.query.trim()) return;
              animateMotion(this.getUIContext(), MOTION_DISCLOSURE_MS, () => {
                if (!this.homeCompanionsCollapsed) this.companionsExpanded = false;
                this.workspace.setCompanionDisplay('companionsCollapsed', !this.homeCompanionsCollapsed);
              });
            })
          if (this.directoryData.companionError && !this.query.trim()) {
            IconAction({ icon: $r('sys.symbol.arrow_clockwise'), label: $r('app.string.companions_retry'), controlId: 'companions-retry',
              onTap: () => this.run(() => this.workspace.refreshCompanions()) })
          }
        }.width('100%')
      }.swipeAction({
        end: !this.query.trim() ? () => { this.swipeCompanionHeader(); } : undefined
      })
      if (!this.homeCompanionsCollapsed || this.query.trim()) {
        if (!this.homeCompanions.length && this.homeCanCreateBuddy && !this.query.trim()) {
          ListItem() {
            Button({ type: ButtonType.Normal }) {
              Row({ space: 12 }) {
                Stack({ alignContent: Alignment.Center }) {
                  SymbolGlyph($r('sys.symbol.plus')).fontSize(20).fontColor([$r('app.color.muted')])
                }.width(44).height(44).border({ width: 1, style: BorderStyle.Dashed, color: $r('app.color.border_strong'), radius: 22 })
                Text(this.homeLabel('add-buddy')).fontSize(16 * this.uiScale).fontColor($r('app.color.muted')).layoutWeight(1)
              }.width('100%')
            }.id('companions-add').width('100%').height(64).padding({ left: 16, right: 16 }).backgroundColor(Color.Transparent)
              .onClick(() => { this.panel = 'home-add-buddy'; })
          }
        }
        ForEach(this.companionsExpanded || this.query.trim() ? this.homeCompanions : this.homeCompanions.slice(0, 3), (row: Companion) => {
          this.buddyListItem(row)
        }, (row: Companion) => JSON.stringify([companionPortraitKey(row), row.preview, row.subtitle, row.recentCall, row.badge, row.unread, row.unreadHint, row.mentioned, row.external, row.updated, !!row.pinned, row.pinnedAt || 0]))
        if (!this.query.trim() && this.homeCompanions.length > 3) {
          ListItem() {
            Button({type:ButtonType.Normal}) {
              Row({space:6}) {
                Text(this.companionsExpanded ? $r('app.string.companions_less') : $r('app.string.companions_all', this.homeCompanions.length)).fontSize(15*this.uiScale).fontColor($r('app.color.muted'))
                if (!this.companionsExpanded && this.companionsAttention(this.homeCompanions.slice(3))) {
                  Circle().width(10).height(10).fill(this.companionAttentionColor(this.companionsAttention(this.homeCompanions.slice(3))))
                    .id('companions-more-attention')
                }
                Stack({ alignContent: Alignment.Center }) {
                  SymbolGlyph($r('sys.symbol.chevron_down')).fontSize(12).fontColor([$r('app.color.faint')])
                }.width(18).height(18)
                  .rotate({ angle: this.companionsExpanded ? 180 : 0 }).animation(motionParam(MOTION_FAST_MS, EASE_MOVE))
                Blank()
              }.width('100%')
            }.id('companions-show-all').width('100%').height(48).padding({left:72,right:16}).backgroundColor(Color.Transparent)
              .onClick(() => {
                animateMotion(this.getUIContext(), MOTION_DISCLOSURE_MS, () => { this.companionsExpanded = !this.companionsExpanded; });
              })
          }
        }
      } else if (this.homeShowCollapsedAvatars && this.homeCompanions.length) {
        ListItem() {
          Scroll() {
            Row({ space: 8 }) {
              ForEach(this.homeCompanions, (row: Companion) => {
                Button({ type: ButtonType.Normal }) {
                  Column({ space: 4 }) {
                    Stack({ alignContent: Alignment.TopEnd }) {
                      this.homePortrait(row,36)
                      if (row.pinned) {
                        Stack({ alignContent: Alignment.Center }) {
                          SymbolGlyph($r('sys.symbol.pin')).fontSize(9).fontColor([$r('app.color.ink')])
                        }.width(15).height(15).borderRadius(7.5).backgroundColor($r('app.color.panel'))
                          .border({ width: 1, color: $r('app.color.line') }).offset({ x: 2, y: -2 })
                      }
                    }.width(36).height(36)
                    Text(row.title).fontSize(12 * this.uiScale).lineHeight(16 * this.uiScale).fontWeight(FontWeight.Medium).fontColor($r('app.color.ink'))
                      .width('100%').maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis }).textAlign(TextAlign.Center)
                  }.width('100%')
                }.id('companion-strip-' + row.key).width(48).padding({ top: 6, bottom: 6 }).borderRadius(8).backgroundColor(Color.Transparent)
                  .priorityGesture(LongPressGesture({ repeat: false }).onAction(() => {
                    if (!row.canPin) return;
                    hapticLight();
                    this.companionActionRow = row;
                    this.panel = 'companion-actions';
                  }))
                  .accessibilityText(row.title).accessibilityDescription(this.companionDescription(row))
                  .onClick(() => this.openConversation('companion:' + row.key, () => this.workspace.openCompanion(row.key)))
              }, (row: Companion) => JSON.stringify([companionPortraitKey(row), row.badge, row.unread, row.unreadHint, !!row.pinned, row.pinnedAt || 0]))
              if (this.homeCanCreateBuddy) {
                Button({ type:ButtonType.Normal }) {
                  Column({space:4}) {
                    Stack({ alignContent: Alignment.Center }) {
                      SymbolGlyph($r('sys.symbol.plus')).fontSize(18).fontColor([$r('app.color.muted')])
                    }.width(36).height(36).border({ width: 1, style: BorderStyle.Dashed, color: $r('app.color.border_strong'), radius: 18 })
                    Row().height(16 * this.uiScale)
                  }.width('100%')
                }.id('companions-strip-add').width(48).padding({ top: 6, bottom: 6 }).borderRadius(8).backgroundColor(Color.Transparent)
                  .accessibilityText(this.homeLabel('add-buddy')).onClick(()=>{this.panel='home-add-buddy';})
              }
            }.padding({ left: 16, right: 16, bottom: 12 })
          }.id('companions-strip').width('100%').align(Alignment.Start).scrollable(ScrollDirection.Horizontal).scrollBar(BarState.Off).edgeEffect(EdgeEffect.Spring)
        }
      }
      ListItem() {
        Divider().strokeWidth('1px').color($r('app.color.line')).width('100%')
      }
    }
  }

  @Builder
  cloudConversation() {
    if (this.view.cloudCompanion || this.activeCloudCompanion) {
      ForEach([JSON.stringify([(this.view.cloudCompanion || this.activeCloudCompanion)!.key, (this.view.cloudCompanion ? this.view.cloudThread : this.lastCloudThread) || ''])], (_: string) => {
        RoomConversation({ workspace: this.workspace, buddy: (this.view.cloudCompanion || this.activeCloudCompanion)!,
          rows: this.view.cloudCompanion ? (this.view.cloudMessages || []) : this.lastCloudRows,
          profile: this.view.cloudProfile, root: this.view.cloudRoot, pending: this.view.cloudPending,
          more: this.view.cloudOlder || false, loading: this.view.cloudLoading || false, failed: this.view.cloudError || false,
          move: this.view.homeMove || '', target: this.view.homeTarget || '', homeName: this.hostName((this.view.cloudCompanion || this.activeCloudCompanion)!.host),
          connected: !(this.view.cloudCompanion || this.activeCloudCompanion)!.host || !this.hostOffline((this.view.cloudCompanion || this.activeCloudCompanion)!.host),
          sizes: this.attachmentSizes, preview: (row: Item, file: MediaInfo, thumbnail: string) => this.openMessagePreview(row, file, thumbnail),
          openLink: (url: string) => this.run(() => this.openPolicy(url)) })
      }, (key: string) => key)
    }
  }

  private triggerHomeRefresh(): void {
    const started = Date.now();
    Promise.all([
      this.workspace.refreshHome().catch(() => {}),
      this.workspace.refreshCompanions().catch(() => {})
    ]).finally(() => {
      const wait = Math.max(0, 420 - (Date.now() - started));
      clearTimeout(this.homeRefreshTimer);
      this.homeRefreshTimer = setTimeout(() => { this.refreshingHome = false; }, wait);
    });
  }

  private directoryKey(entry: DirectoryEntry, withPr: boolean, page: string = this.directoryPage): string {
    const data = this.directoryFor(page);
    if (entry.kind === 'device') {
      const host = entry.group!.head.host || '';
      return JSON.stringify([entry.key, !!entry.collapsed, this.hostConfirmedOffline(host, data), this.directoryHostName(host)]);
    }
    if (entry.kind === 'heading') {
      return JSON.stringify([entry.key, !!entry.collapsed, entry.group!.total, entry.attention, !!entry.topBorder, !!entry.sectionEnd, entry.group!.head.projectSettings, entry.group!.head.projectName, entry.group!.head.projectIcon, entry.group!.head.id]);
    }
    if (entry.kind === 'moreGroup') return JSON.stringify([entry.key, entry.group!.total, !!entry.sectionEnd]);
    if (entry.kind === 'moreAutomation') return JSON.stringify([entry.key, entry.automation!.total, this.interfaceLocale]);
    if (entry.kind === 'task' && entry.task?.automationGroup) {
      const g = entry.task.automationGroup;
      return JSON.stringify([entry.key, g.total, g.unreadCount, g.waitingCount, g.running, g.allStopped, g.nextFireAt || 0, this.expandedAutomations.includes(g.key), entry.task.rightStatus || '', entry.task.updated || '', this.interfaceLocale, !!entry.hideDivider, !!entry.sectionEnd]);
    }
    if (entry.kind === 'task' || entry.kind === 'automationChild') {
      const t = this.currentTask(entry, data);
      return JSON.stringify([entry.key, withPr, entry.swipe?.leading, entry.swipe?.trailing, this.rowStatus(t, data), !!t.running, t.scheduleUnreadCount || 0, t.title, t.summary || '', t.updated || '', t.pinnedAt || '', t.prLabel || '', !!entry.hideDivider, !!entry.sectionEnd, !!entry.inPinned]);
    }
    if (entry.kind === 'empty') {
      return JSON.stringify([entry.key, (page === 'share' ? this.shareQuery : this.query).trim() ? 1 : 0, data.devices.length ? 1 : 0, this.statusFilter, data.device && this.directoryOffline(data.device, data) ? 1 : 0]);
    }
    return entry.key;
  }

  @Builder
  directoryItem(page: string, entry: DirectoryEntry) {
    if (entry.kind === 'device') {
      ListItem() {
        Button({ type: ButtonType.Normal }) {
          Row({ space: 8 }) {
            DisclosureChevron({ expanded: !entry.collapsed, glyphSize: 12, boxSize: 20, tint: $r('app.color.faint') })
            SymbolGlyph($r('sys.symbol.desktop')).fontSize(15).fontColor([$r('app.color.muted')])
            Text(this.directoryHostName(entry.group!.head.host || '')).fontSize(13 * this.uiScale)
              .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis }).fontWeight(FontWeight.Medium).fontColor($r('app.color.muted')).layoutWeight(1)
            if (this.hostConfirmedOffline(entry.group!.head.host || '', this.directoryFor(page))) {
              Text($r('app.string.offline')).fontSize(12 * this.uiScale).fontColor($r('app.color.faint'))
            }
          }.width('100%')
        }.id('device-section-' + entry.group!.head.host).height(40).width('100%').padding(DIRECTORY_ROW_INSETS).backgroundColor(Color.Transparent)
          .opacity(this.hostConfirmedOffline(entry.group!.head.host || '', this.directoryFor(page)) ? 0.55 : 1)
          .onClick(() => this.toggleHomeGroup(entry.key))
      }
    } else if (entry.kind === 'heading') {
      ListItem() { this.projectHeading({ group: entry.group!, attention: entry.attention || '', expanded: !entry.collapsed, topBorder: !!entry.topBorder, sectionEnd: !!entry.sectionEnd }) }
        .swipeAction({
          end: entry.group!.kind === 'project' && entry.group!.head.projectSettings && !this.busy && homeTaskAccessible(entry.group!.head, this.directoryFor(page))
            ? () => { this.swipeProjectAction(entry.group!.head); } : undefined
        })
    } else if (entry.kind === 'task' || entry.kind === 'automationChild') {
      this.taskListItem({ item: this.currentTask(entry, this.directoryFor(page)), data: this.directoryFor(page), child: entry.kind === 'automationChild', entry: entry, hideDivider: !!entry.hideDivider, sectionEnd: !!entry.sectionEnd, inPinned: !!entry.inPinned })
    } else if (entry.kind === 'moreAutomation') {
      ListItem() {
        Button(automationViewAllText(entry.automation!.total, this.interfaceLocale)).id('view-all-auto-' + entry.automation!.key).height(44)
          .padding({ left: 28, right: 16 }).fontColor($r('app.color.muted')).fontSize(14 * this.uiScale).backgroundColor(Color.Transparent)
          .onClick(() => { this.automationList = entry.automation; })
      }
    } else if (entry.kind === 'moreGroup') {
      ListItem() {
        Stack({ alignContent: Alignment.Bottom }) {
          Button({ type: ButtonType.Normal }) {
            Row({ space: 8 }) {
              Text($r('app.string.view_group', entry.group!.total)).fontColor($r('app.color.muted')).fontSize(15 * this.uiScale)
                .fontWeight(FontWeight.Medium).layoutWeight(1).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
              SymbolGlyph($r('sys.symbol.chevron_right')).fontSize(14).fontColor([$r('app.color.faint')])
            }.width('100%')
          }.id('view-all-' + entry.group!.key).width('100%').height(50).padding({ left: 48, right: 16 }).backgroundColor(Color.Transparent)
            .onClick(() => this.run(async () => {
              if (entry.group!.kind === 'dialogue') {
                const scopeHost = this.groupDevices && this.directoryFor(page).devices.length > 1 && !this.scope && !this.query.trim()
                  ? (entry.group!.head.host || '') : '';
                if (scopeHost) await this.selectHost(scopeHost);
                if (!scopeHost || this.view.device === scopeHost) {
                  this.projectList = { id: 'dialogue', title: '', host: scopeHost, project: '' };
                }
              } else {
                const project = entry.group!.head;
                await this.selectHost(project.host || '');
                if (this.view.device === project.host) this.projectList = project;
              }
            }))
          if (entry.sectionEnd) {
            Divider().strokeWidth('1px').color($r('app.color.line')).width('100%').hitTestBehavior(HitTestMode.None)
          }
        }.width('100%')
      }
    } else if (entry.kind === 'empty') {
      ListItem() {
        Column({ space: 12 }) {
          Text((page === 'share' ? this.shareQuery : this.query).trim() ? $r('app.string.no_matches') : !this.directoryFor(page).devices.length ? $r('app.string.no_hosts') :
            this.directoryFor(page).device && this.directoryOffline(this.directoryFor(page).device, this.directoryFor(page)) ? $r('app.string.offline_empty') : $r('app.string.no_tasks')).fontSize(15 * this.uiScale).fontColor($r('app.color.muted'))
          if ((page === 'share' ? this.shareQuery : this.query).trim()) {
            PillAction({ label: $r('app.string.clear_search'), onTap: () => { if (page === 'share') this.shareQuery = ''; else this.query = ''; } })
          } else if (!this.directoryFor(page).devices.length) {
            PillAction({ label: $r('app.string.refresh'), onTap: () => this.run(() => this.workspace.devices()) })
          } else if (page !== 'share' && this.statusFilter !== 'active') {
            PillAction({ label: $r('app.string.ready_tasks'), onTap: () => { this.statusFilter = 'active'; } })
          }
        }.width('100%').padding(24)
      }
    }
  }

  @Builder
  directoryList(page: string) {
    List({ space: 0, scroller: page === 'project' || page === 'automation' ? this.projectScroller : page === 'share' ? this.shareScroller : this.homeScroller }) {
      if (page === 'home' && this.homeShowsBuddies) {
        this.companionSection()
      }
      LazyForEach(this.directorySource(page), (row: DirectoryItem<DirectoryEntry>) => {
        this.directoryItem(page, row.entry)
      }, (row: DirectoryItem<DirectoryEntry>) => row.key)
    }.width('100%').height('100%').cachedCount(4).edgeEffect(EdgeEffect.Spring).contentEndOffset(76)
      .onScrollStart(() => { if (page === 'home' && this.showSearch && !this.query.trim()) this.showSearch = false; })
  }

  private hasActiveHomeFilters(): boolean {
    const opts = this.listOptions();
    return this.statusFilter !== 'active' || opts.projects.length > 0 || opts.engines.length > 0 ||
      opts.days > 0 || opts.hideAutomation || !opts.hideBuddies;
  }
  @Builder
  directory(page: string) {
    if ((page === 'home' && this.showSearch) || page === 'share') {
      Row({ space: 8 }) {
        SymbolGlyph($r('sys.symbol.magnifyingglass')).fontSize(17).fontColor([$r('app.color.muted')]).accessibilityLevel('no')
        TextInput({
          placeholder: page === 'share' ? $r('app.string.search_task') : $r('app.string.search_home'),
          text: page === 'share' ? this.shareQuery : this.query,
        })
          .id('search-tasks')
          .layoutWeight(1)
          .height(40)
          .fontSize(15 * this.uiScale)
          .fontColor($r('app.color.ink'))
          .placeholderColor($r('app.color.faint'))
          .backgroundColor(Color.Transparent)
          .padding({ left: 0, right: 0 })
          .enableKeyboardOnFocus(true)
          .onAppear(() => { if (page === 'home') this.focusHomeSearch(); })
          .onChange((v: string) => { if (page === 'share') this.shareQuery = v; else this.query = v; })
        if ((page === 'share' ? this.shareQuery : this.query).trim()) {
          Button({ type: ButtonType.Circle }) {
            SymbolGlyph($r('sys.symbol.xmark')).fontSize(14).fontColor([$r('app.color.faint')])
          }.id('close-search').width(32).height(32).padding(0).backgroundColor(Color.Transparent)
            .accessibilityText($r('app.string.clear_search'))
            .onClick(() => { if (page === 'share') this.shareQuery = ''; else this.query = ''; })
        }
        if (page === 'home') {
          Button({ type: ButtonType.Circle }) {
            Stack({ alignContent: Alignment.TopEnd }) {
              SymbolGlyph($r('sys.symbol.slider_horizontal_2')).fontSize(18)
                .fontColor([this.hasActiveHomeFilters() ? $r('app.color.ink') : $r('app.color.muted')])
              if (this.hasActiveHomeFilters()) {
                Circle().width(6).height(6).fill($r('app.color.running')).margin({ top: -1, right: -1 })
              }
            }
          }.id('search-home-filters').width(36).height(36).padding(0).backgroundColor(Color.Transparent)
            .accessibilityText(this.homeLabel('filters'))
            .onClick(() => { this.panel = 'home-filters'; })
        }
      }
        .height(44)
        .margin({ left: 16, right: 16, top: 2, bottom: 8 })
        .padding({ left: 16, right: 6 })
        .backgroundColor($r('app.color.panel'))
        .borderRadius(22)
        .border({ width: '1px', color: $r('app.color.line') })
        .alignItems(VerticalAlign.Center)
        .transition(topBarTransition())
    }
    if (page === 'share' && this.directoryFor(page).devices.some((d: Item) => !this.directoryOffline(d.id, this.directoryFor(page)))) {
      OptionRow({ label: $r('app.string.create_new'), value: '', action: () => this.run(() => this.createShareTarget()), control: 'share-new-task' })
    }
    Stack({ alignContent: Alignment.Top }) {
      Stack({ alignContent: Alignment.BottomEnd }) {
        if (page === 'home') {
          Refresh({ refreshing: $$this.refreshingHome }) {
            this.directoryList(page)
          }.width('100%').height('100%').pullToRefresh(true)
            .onStateChange((state: RefreshStatus) => { if (state === RefreshStatus.OverDrag) hapticTick(); })
            .onRefreshing(() => this.triggerHomeRefresh())
        } else {
          this.directoryList(page)
        }
        if (page === 'home' && this.directoryData.devices.length) {
        Button({ type: ButtonType.Circle }) { SymbolGlyph($r('sys.symbol.square_and_pencil')).fontSize(23).fontColor([$r('app.color.on_action')]) }
          .id('new-task').width(55).height(55).margin({ right: 16, bottom: 8 }).backgroundColor($r('app.color.action'))
          .shadow({ radius: 16, color: $r('app.color.glass_shadow'), offsetY: 5 })
          .accessibilityText($r('app.string.create_new')).onClick(() => this.startNew())
      }
      }.width('100%').height('100%')
      if (page === 'home') {
        HomeConnectionNotice({
          notice: this.homeNotice(),
          busy: this.busy,
          onRefresh: () => this.run(() => this.workspace.refreshHome()),
        })
      }
    }.layoutWeight(1).width('100%')
  }

  private showArchiveUndo(item: Item): void {
    clearTimeout(this.archiveUndoTimer);
    this.archiveUndoHost = item.host || '';
    this.archiveUndoId = item.id;
    this.archiveUndoTitle = item.title || '';
    this.archiveUndoTimer = setTimeout(() => {
      this.dismissArchiveUndo();
    }, 8000);
  }

  private dismissArchiveUndo(): void {
    clearTimeout(this.archiveUndoTimer);
    this.archiveUndoTimer = 0;
    this.archiveUndoHost = '';
    this.archiveUndoId = '';
    this.archiveUndoTitle = '';
  }

  private async updateHomeTask(item: Item, action: string, title: string = ''): Promise<void> {
    const applied = await this.workspace.changeHomeTask(item.host || '', item.id, action, title, (names: string[]) => {
      return new Promise<boolean>((resolve) => this.getUIContext().showAlertDialog({
        message: $r('app.string.archive_schedules', names.join('、')), cancel: () => resolve(false),
        primaryButton: { value: $r('app.string.cancel'), action: () => resolve(false) },
        secondaryButton: { value: $r('app.string.archive_task'), action: () => resolve(true) }
      }));
    });
    if (applied && action === 'archive') {
      this.showArchiveUndo(item);
    } else if (applied && action === 'restore' && this.archiveUndoId === item.id && this.archiveUndoHost === (item.host || '')) {
      this.dismissArchiveUndo();
    }
  }

  private chooseRowAction(item: Item, action: string): void {
    if (this.busy || this.sharePicker() || !homeTaskAccessible(item, this.view)) return;
    const scroller = this.projectList || this.automationList ? this.projectScroller : this.homeScroller;
    scroller.closeAllSwipeActions();
    if (action === 'more') {
      this.actionRow = item; this.panel = 'row-actions';
    } else if (action === 'rename') {
      this.actionRow = item; this.renaming = item.title; this.openChild('rename');
    } else if (action === 'snooze') {
      this.actionRow = item; this.openChild('row-snooze');
    } else if (action === 'move' || action === 'tags') {
      this.actionRow = item;
      this.homeProjectEditor = undefined;
      this.run(async () => {
        this.sessionPanel = await this.workspace.homeTaskActions(item.host || '', item.id);
        this.openChild('x-' + action);
      });
    } else if (action === 'mark-read') {
      this.closePanel();
      this.run(() => this.workspace.markTaskRead(item.host || '', item.id));
    } else if (action === 'mark-unread') {
      this.closePanel();
      this.run(async () => {
        const marked = await this.workspace.markTaskUnread(item.host || '', item.id);
        if (marked) hapticLight();
      });
    } else if (action === 'copy-link') {
      const link = this.workspace.homeTaskLink(item.host || '', item.id);
      this.closePanel();
      if (link) {
        pasteboard.getSystemPasteboard().setData(pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN, link)).then(() => {
          hapticLight();
          this.getUIContext().getPromptAction().showToast({ message: $r('app.string.copied') });
        }).catch(() => {});
      }
    } else if (action === 'delete') {
      this.getUIContext().showAlertDialog({
        title: $r('app.string.session_delete_task'),
        message: $r('app.string.session_delete_task_confirm'),
        primaryButton: { value: $r('app.string.cancel'), action: () => {} },
        secondaryButton: { value: $r('app.string.session_delete_task'), action: () => {
          this.closePanel();
          this.run(() => this.updateHomeTask(item, 'delete'));
        } }
      });
    } else { this.closePanel(); this.run(() => this.updateHomeTask(item, action)); }
  }

  private pinLabel(item: Item): Resource {
    return item.pinnedAt ? $r('app.string.unpin_task') : $r('app.string.pin_task');
  }

  private archiveLabel(item: Item): Resource {
    return item.status === 'archived' ? $r('app.string.restore_task') : $r('app.string.archive_task');
  }

  @Builder
  taskRowMenu(item: Item) {
    Scroll() {
      Column() {
        if (!this.hostConfirmedOffline(item.host || '') && (this.rowStatus(item) === 'done' || this.rowStatus(item) === 'error' || (item.scheduleUnreadCount || 0) > 0)) {
          OptionRow({ label: $r('app.string.row_mark_read'), value: '', control: 'row-menu-mark-read',
            action: () => this.chooseRowAction(item, 'mark-read') })
        } else if (this.workspace.canMarkTaskUnread(item)) {
          OptionRow({ label: $r('app.string.row_mark_unread'), value: '', control: 'row-menu-mark-unread',
            action: () => this.chooseRowAction(item, 'mark-unread') })
        }
        if (item.status !== 'archived' || item.pinnedAt) {
          OptionRow({ label: this.pinLabel(item), value: '', control: 'row-menu-pin',
            action: () => this.chooseRowAction(item, item.pinnedAt ? 'unpin' : 'pin') })
        }
        OptionRow({ label: this.isRowSnoozed(item) ? $r('app.string.snooze_clear') : $r('app.string.snooze_task'), value: '',
          control: 'row-menu-snooze', action: () => this.chooseRowAction(item, 'snooze') })
        OptionRow({ label: $r('app.string.rename'), value: '', control: 'row-menu-rename', action: () => this.chooseRowAction(item, 'rename') })
        OptionRow({ label: $r('app.string.session_move'), value: '', control: 'row-menu-move', action: () => this.chooseRowAction(item, 'move') })
        OptionRow({ label: $r('app.string.session_tags'), value: '', control: 'row-menu-tags', action: () => this.chooseRowAction(item, 'tags') })
        OptionRow({ label: $r('app.string.session_link'), value: '', control: 'row-menu-link', action: () => this.chooseRowAction(item, 'copy-link') })
        OptionRow({ label: this.archiveLabel(item), value: '', control: 'row-menu-archive',
          action: () => this.chooseRowAction(item, item.status === 'archived' ? 'restore' : 'archive') })
        OptionRow({ label: $r('app.string.session_delete_task'), value: '', control: 'row-menu-delete',
          action: () => this.chooseRowAction(item, 'delete') })
      }.width('100%')
    }.width('100%').layoutWeight(1)
  }

  private chooseSwipeAction(entry: DirectoryEntry, action: string): void {
    const latest = this.view.homeIndex?.find((row: Item) => row.host === entry.task?.host && row.id === entry.task?.id);
    if (!latest) return;
    const swipe = homeTaskSwipe(latest, this.view, this.sharePicker());
    if (swipe && (action === 'more' || action === swipe.leading || action === swipe.trailing)) this.chooseRowAction(latest, action);
  }

  @Builder
  swipeTaskAction(entry: DirectoryEntry, leading: boolean) {
    Row() {
      if (!leading) {
        IconAction({ icon: $r('sys.symbol.ellipsis_circle'), label: $r('app.string.more_actions'),
          controlId: 'row-swipe-more', onTap: () => { hapticTick(); this.chooseSwipeAction(entry, 'more'); } })
      }
      Button(leading ? this.pinLabel(entry.task!) : this.archiveLabel(entry.task!)).id(leading ? 'row-swipe-pin' : 'row-swipe-archive')
        .height(44).fontSize(14 * this.uiScale).backgroundColor($r('app.color.chip')).fontColor($r('app.color.ink'))
        .onClick(() => { hapticTick(); this.chooseSwipeAction(entry, leading ? entry.swipe!.leading : entry.swipe!.trailing); })
    }.enabled(!this.busy)
  }

  private taskIdentity(item: Item): string {
    if (item.status === 'archived') return this.cachedString($r('app.string.archived'));
    if (item.lead) return this.cachedString($r('app.string.row_lead'));
    if (item.attached) return this.cachedString($r('app.string.row_attached'));
    if (item.agentKind === 'cc' || item.agentKind === 'claude-code') return 'Claude Code';
    if (item.agentKind === 'codex') return 'Codex';
    if (item.agentKind === 'pi') return 'Pi';
    return item.agentKind || this.cachedString($r('app.string.row_engine'));
  }

  private taskBuddy(item: Item, data: HomeDirectoryState = this.directoryData):Companion | undefined {
    return item.botId ? data.companions?.find((r:Companion) => r.host === item.host && r.id === item.botId) : undefined;
  }
  private rowDetails(item: Item, data: HomeDirectoryState = this.directoryData):string {
    const fields = this.listOptions(data).fields;
    const details:string[] = [];
    if (fields.includes('project') && !this.projectList && !this.automationList && (!this.groupProjects || this.listOptions(data).inbox) && item.project) details.push(item.projectName || this.basename(item.project));
    if (fields.includes('pr') && item.prLabel) details.push(item.prLabel);
    if (fields.includes('tokens') && item.tokenLabel) details.push(item.tokenLabel);
    if (fields.includes('cost') && item.costLabel) details.push(item.costLabel);
    return details.join(' · ');
  }
  private tagTint(color:string):ResourceColor {
    const cached = this.tagTintCache.get(color);
    if (cached !== undefined) return cached;
    let resolved: ResourceColor;
    try { resolved = this.getUIContext().getHostContext()!.resourceManager.getColorByNameSync('tag_' + color); }
    catch { resolved = $r('app.color.faint'); }
    this.tagTintCache.set(color, resolved);
    return resolved;
  }
  private taskPreviewText(item: Item): string {
    if (item.automationGroup) return automationPreviewText(item.automationGroup, this.interfaceLocale, Date.now());
    return item.summary || '';
  }

  private taskHasPreview(item: Item, data: HomeDirectoryState = this.directoryData): boolean {
    if (this.listOptions(data).layout === 'text') return false;
    const preview = this.taskPreviewText(item);
    return !!preview && (!!item.automationGroup || preview !== item.title);
  }

  private taskMarkColor(item: Item, data: HomeDirectoryState = this.directoryData): Resource {
    return item.status !== 'archived' && item.running && this.rowStatus(item, data) === 'running'
      ? $r('app.color.running') : $r('app.color.faint');
  }

  private showsCodexMark(item: Item): boolean {
    return item.agentKind === 'codex' && item.status !== 'archived' && !item.lead && !item.attached;
  }

  @Builder
  taskMark($$: TaskRowContent) {
    Stack({ alignContent: Alignment.Center }) {
      if ($$.item.status === 'archived' || $$.item.lead || $$.item.attached) {
        SymbolGlyph($$.item.status === 'archived' ? $r('sys.symbol.archivebox') : $$.item.lead ? $r('sys.symbol.person_2') : $r('sys.symbol.link'))
          .fontSize($$.item.lead && $$.item.status !== 'archived' ? 20 : 18).fontColor([this.taskMarkColor($$.item, $$.data)])
      } else if ($$.item.agentKind === 'codex' || $$.item.agentKind === 'pi' || $$.item.agentKind === 'cc' || $$.item.agentKind === 'claude-code') {
        if (deviceInfo.sdkApiVersion >= 21 && resolveGlyphColorFilter(this.getUIContext(), this.taskMarkColor($$.item, $$.data), this.glyphThemeEpoch)) {
          Image($$.item.agentKind === 'codex' ? $r('app.media.agent_codex') : $$.item.agentKind === 'pi' ? $r('app.media.agent_pi') : $r('app.media.agent_claude'))
            .width($$.item.agentKind === 'cc' || $$.item.agentKind === 'claude-code' ? 19 : 18).aspectRatio(1)
            .supportSvg2(true)
            .colorFilter(resolveGlyphColorFilter(this.getUIContext(), this.taskMarkColor($$.item, $$.data), this.glyphThemeEpoch)!)
        } else {
          Stack() {
            Image($$.item.agentKind === 'codex' ? $r('app.media.agent_codex') : $$.item.agentKind === 'pi' ? $r('app.media.agent_pi') : $r('app.media.agent_claude'))
              .width('100%').height('100%')
            Rect().width('100%').height('100%').fill(this.taskMarkColor($$.item, $$.data)).blendMode(BlendMode.SRC_IN)
          }.width($$.item.agentKind === 'cc' || $$.item.agentKind === 'claude-code' ? 19 : 18).aspectRatio(1)
            .blendMode(BlendMode.SRC_OVER, BlendApplyType.OFFSCREEN)
        }
      } else {
        SymbolGlyph($r('sys.symbol.square_grid_2x2')).fontSize(18).fontColor([this.taskMarkColor($$.item, $$.data)])
      }
      if ($$.item.status !== 'archived' && ($$.item.hasDraft || $$.item.localDraft)) {
        SymbolGlyph(this.showsCodexMark($$.item) ? $r('sys.symbol.pencil_line') : $r('sys.symbol.square_and_pencil'))
          .id('draft-' + $$.item.id).fontSize(9).fontColor([$r('app.color.muted')])
          .width(12).height(12).position({ x: 15, y: 15 })
          .backgroundColor(this.showsCodexMark($$.item) ? Color.Transparent : $r('app.color.canvas')).borderRadius(6)
          .accessibilityText($r('app.string.row_draft'))
      }
      if ($$.item.remote && $$.item.status !== 'archived' && !$$.item.lead && !$$.item.attached) {
        if ($$.item.agentKind === 'codex') {
          Image($r('app.media.codex_remote_signal')).width(24).height(24).fillColor(this.taskMarkColor($$.item, $$.data))
            .accessibilityText($r('app.string.row_remote'))
        } else {
          SymbolGlyph($r('sys.symbol.link')).fontSize(10).fontColor([this.taskMarkColor($$.item, $$.data)])
            .position({ x: 14, y: 0 }).backgroundColor($r('app.color.canvas')).accessibilityText($r('app.string.row_remote'))
        }
      }
    }.width(24).height(24)
      .translate({ y: this.taskHasPreview($$.item, $$.data) ? -5 : 0 }).id('identity-' + $$.item.id).accessibilityText(this.taskIdentity($$.item))
  }

  private openHomeProjectSettings(head: Item): void {
    if (!head.projectSettings || this.busy || !homeTaskAccessible(head, this.directoryData)) return;
    this.homeScroller.closeAllSwipeActions();
    this.run(async () => {
      this.homeProjectEditor = this.workspace.homeProject(head.host || '', head.id);
      this.sessionPanel = undefined;
      this.panel = 'x-project';
    });
  }

  @Builder
  swipeProjectAction(head: Item) {
    Row() {
      Button($r('app.string.session_project')).id('home-project-swipe-settings-' + head.id)
        .height(44).fontSize(14 * this.uiScale).backgroundColor($r('app.color.chip')).fontColor($r('app.color.ink'))
        .onClick(() => { hapticTick(); this.openHomeProjectSettings(head); })
    }.padding({ right: 8 })
  }

  @Builder
  taskInlineBadges($$: TaskRowContent) {
    Row({ space: 4 }) {
      if ($$.item.scheduled) {
        Stack({ alignContent: Alignment.BottomEnd }) {
          SymbolGlyph($r('sys.symbol.timer')).fontSize(15).fontColor([$r('app.color.muted')])
          if ($$.item.scheduleStopped) {
            SymbolGlyph($r('sys.symbol.pause_fill')).fontSize(8)
              .fontColor([$r('app.color.muted')]).backgroundColor($r('app.color.canvas'))
          }
        }.id('schedule-' + $$.item.id).accessibilityText($$.item.scheduleStopped ? $r('app.string.row_stopped_schedule') : $r('app.string.row_scheduled'))
      }
      if ($$.item.pinnedAt && !$$.inPinned) {
        SymbolGlyph($r('sys.symbol.pin')).id('pin-' + $$.item.id).fontSize(14).fontColor([$r('app.color.muted')]).accessibilityText($r('app.string.row_pinned'))
      }
    }
  }

  private taskHasLeadingIcon(item: Item, data: HomeDirectoryState = this.directoryData): boolean {
    const fields = this.listOptions(data).fields;
    if (fields.includes('project') && (!!item.projectImage || !!item.projectIcon)) return true;
    if (fields.includes('buddy') && !!this.taskBuddy(item, data)) return true;
    return fields.includes('harness');
  }

  @Builder
  taskProjectBadge($$: TaskRowContent) {
    Stack({ alignContent: Alignment.Center }) {
      if ($$.item.projectImage) {
        Image($$.item.projectImage).width(24).height(24).borderRadius(6).objectFit(ImageFit.Cover)
      } else {
        Text($$.item.projectIcon || '').fontSize(17).lineHeight(22).maxLines(1).textAlign(TextAlign.Center)
      }
    }
      .width(26).height(26).borderRadius(7)
      .border({
        width: $$.item.running ? 1.5 : 0,
        color: $$.item.running ? $r('app.color.running') : Color.Transparent,
        radius: 7,
      })
      .translate({ y: this.taskHasPreview($$.item, $$.data) ? -5 : 0 })
  }

  @Builder
  taskListItem($$: TaskListContent) {
    ListItem() {
      Stack({ alignContent: Alignment.Bottom }) {
        Button({ type: ButtonType.Normal }) {
          Row({ space: 12 }) {
            if (this.listOptions($$.data).fields.includes('project') && ($$.item.projectImage || $$.item.projectIcon)) {
              this.taskProjectBadge({ item: $$.item, data: $$.data })
            } else if (this.listOptions($$.data).fields.includes('buddy') && this.taskBuddy($$.item, $$.data)) {
              CompanionAvatar({row:this.taskBuddy($$.item, $$.data)!,portraitSize:24,load:(b:Companion,active:()=>boolean) => this.workspace.companionAvatar(b,active)})
            } else if (this.listOptions($$.data).fields.includes('harness')) { this.taskMark({ item: $$.item, data: $$.data }) }
            Column({ space: 2 }) {
              Row({ space: 8 }) {
                Row({ space: 4 }) {
                  Text($$.item.title).fontSize(16 * this.uiScale).lineHeight(24 * this.uiScale).fontWeight(FontWeight.Medium)
                    .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis }).fontColor($r('app.color.ink')).flexShrink(1)
                  if ($$.item.automationGroup) {
                    SymbolGlyph(this.expandedAutomations.includes($$.item.automationGroup.key) ? $r('sys.symbol.chevron_down') : $r('sys.symbol.chevron_right'))
                      .id('auto-chevron-' + $$.item.automationGroup.key).fontSize(14).fontColor([$r('app.color.muted')])
                  }
                  if ($$.item.tags?.length) {
                    Row() {
                      ForEach($$.item.tags, (tag: RowTag) => {
                        Circle().width(10).height(10).fill(this.tagTint(tag.color === 'none' ? 'white' : tag.color))
                          .stroke(tag.color === 'white' || tag.color === 'none' ? $r('app.color.line') : $r('app.color.canvas'))
                          .strokeWidth(1).margin({ left: -4 }).accessibilityText(tag.name)
                      }, (tag: RowTag) => tag.id)
                    }.padding({ left: 4 }).constraintSize({ maxWidth: '40%' }).clip(true)
                  }
                }.layoutWeight(1).alignItems(VerticalAlign.Center)
                Row({ space: 6 }) {
                  if (!this.taskHasPreview($$.item, $$.data) && ($$.item.scheduled || ($$.item.pinnedAt && !$$.inPinned))) {
                    this.taskInlineBadges({ item: $$.item, inPinned: $$.inPinned })
                  }
                  if (this.taskHasPreview($$.item, $$.data) || this.hostConfirmedOffline($$.item.host || '', $$.data) || this.rowStatus($$.item, $$.data) === 'time') {
                    if (this.hostConfirmedOffline($$.item.host || '', $$.data)) {
                      Text($r('app.string.offline')).fontSize(13 * this.uiScale).lineHeight(18 * this.uiScale).fontColor($r('app.color.faint'))
                    } else if (this.listOptions($$.data).fields.includes('time') && this.rowTime($$.item, $$.data)) {
                      Text(this.rowTime($$.item, $$.data)).fontSize(13 * this.uiScale).lineHeight(18 * this.uiScale).fontColor($r('app.color.faint'))
                    }
                  } else {
                    this.statusMark({ status: this.rowStatus($$.item, $$.data), key: $$.item.id })
                  }
                }.alignItems(VerticalAlign.Center)
              }.width('100%').alignItems(VerticalAlign.Center)
              if (this.rowDetails($$.item, $$.data)) {
                Text(this.rowDetails($$.item, $$.data)).fontSize(13 * this.uiScale).lineHeight(18 * this.uiScale).fontColor($r('app.color.faint')).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
              }
              if (this.taskHasPreview($$.item, $$.data)) {
                Row({ space: 8 }) {
                  Text(this.taskPreviewText($$.item)).fontSize(14 * this.uiScale).lineHeight(22 * this.uiScale).maxLines(1)
                    .textOverflow({ overflow: TextOverflow.Ellipsis }).fontColor($r('app.color.muted')).layoutWeight(1)
                  if ($$.item.scheduled || ($$.item.pinnedAt && !$$.inPinned)) {
                    this.taskInlineBadges({ item: $$.item, inPinned: $$.inPinned })
                  }
                  if (!this.hostConfirmedOffline($$.item.host || '', $$.data) && this.rowStatus($$.item, $$.data) !== 'time') {
                    this.statusMark({ status: this.rowStatus($$.item, $$.data), key: $$.item.id })
                  }
                }.width('100%').alignItems(VerticalAlign.Center)
              }
            }.alignItems(HorizontalAlign.Start).layoutWeight(1)
          }.padding({ top: 6, bottom: 6 }).width('100%').alignItems(VerticalAlign.Center)
        }.id($$.item.automationGroup ? 'auto-group-' + $$.item.automationGroup.key : (!this.scope && $$.data.devices.length > 1 ? JSON.stringify(['task', $$.item.host, $$.item.id]) : $$.item.id))
          .constraintSize({ minHeight: this.taskHasPreview($$.item, $$.data) ? 70 : 54 }).width('100%').padding($$.child ? AUTOMATION_CHILD_INSETS : DIRECTORY_ROW_INSETS).backgroundColor(Color.Transparent).enabled(this.rowAvailable($$.item, $$.data))
          .priorityGesture(LongPressGesture({ repeat: false }).onAction(() => { if (!$$.item.automationGroup) { hapticLight(); this.chooseRowAction($$.item, 'more'); } }))
          .accessibilityDescription(this.statusDescription($$.item, $$.data))
          .onClick(() => {
            if (this.panel) return;
            if ($$.item.automationGroup) this.toggleAutomationGroup($$.item.automationGroup.key);
            else this.openConversation('task:' + ($$.item.host || '') + ':' + $$.item.id, () => this.openRow($$.item));
          })
        if ($$.sectionEnd) {
          Divider().strokeWidth('1px').color($r('app.color.line')).width('100%').hitTestBehavior(HitTestMode.None)
        } else if (!$$.hideDivider && !($$.item.automationGroup && this.expandedAutomations.includes($$.item.automationGroup.key))) {
          Divider().strokeWidth('1px').color($r('app.color.line'))
            .padding({ left: $$.child ? 64 : (this.taskHasLeadingIcon($$.item, $$.data) ? 48 : 16) })
            .hitTestBehavior(HitTestMode.None)
        }
      }.width('100%')
    }.onVisibleAreaChange([0], (on:boolean,ratio:number) => { if (!$$.item.automationGroup) this.workspace.visibleHomePr($$.item.host || '',$$.item.id,on && ratio>0 && this.listOptions($$.data).fields.includes('pr')); })
      .onDisAppear(() => { if (!$$.item.automationGroup) this.workspace.visibleHomePr($$.item.host || '',$$.item.id,false); }).swipeAction({
      start: $$.entry.swipe?.leading ? () => { this.swipeTaskAction($$.entry, true); } : undefined,
      end: $$.entry.swipe?.trailing ? () => { this.swipeTaskAction($$.entry, false); } : undefined
    })
  }

  private rowStatus(row: Item, data: HomeDirectoryState = this.directoryData): string {
    if (!row.host || !data.liveHosts.includes(row.host)) return 'time';
    return row.rightStatus || (row.running ? 'running' : 'time');
  }

  private groupAttention(group: HomeGroup): string {
    for (const state of ['error', 'awaiting', 'done']) {
      if (group.rows.some((row: Item) => !this.directoryOffline(row.host || '', this.directoryData) && this.rowStatus(row, this.directoryData) === state)) return state;
    }
    return '';
  }

  private statusLabel(status: string): Resource {
    if (status === 'error') return $r('app.string.task_error');
    if (status === 'awaiting') return $r('app.string.task_awaiting');
    if (status === 'done') return $r('app.string.task_done');
    return $r('app.string.working');
  }

  private statusDescription(item: Item, data: HomeDirectoryState = this.directoryData): string {
    const parts: string[] = [this.taskIdentity(item)];
    if (item.status !== 'archived' && (item.hasDraft || item.localDraft)) parts.push(this.cachedString($r('app.string.row_draft')));
    if (item.remote && !item.attached && !item.lead && item.status !== 'archived') parts.push(this.cachedString($r('app.string.row_remote')));
    if (item.pinnedAt) parts.push(this.cachedString($r('app.string.row_pinned')));
    if (item.scheduled) parts.push(this.cachedString(item.scheduleStopped ? $r('app.string.row_stopped_schedule') : $r('app.string.row_scheduled')));
    const status = this.rowStatus(item, data);
    const offline = this.hostConfirmedOffline(item.host || '', data);
    parts.push(offline || status === 'time' ? this.rowTime(item, data) : this.cachedString(this.statusLabel(status)));
    if (offline) parts.push(this.cachedString($r('app.string.offline')));
    return parts.filter((part: string) => !!part).join(' · ');
  }

  @Builder
  statusMark($$: StatusContent) {
    Stack() {
      if ($$.status === 'running') {
        LoadingProgress().width(16).height(16).color($r('app.color.muted'))
      } else {
        Row().width(10).height(10).borderRadius(5).backgroundColor($$.status === 'error' ? $r('app.color.status_error') :
          $$.status === 'awaiting' ? $r('app.color.status_awaiting') : $r('app.color.status_done'))
      }
    }.id('status-' + $$.key + '-' + $$.status).width(18).height(18).accessibilityText(this.statusLabel($$.status))
  }

  private showsProjectSummary(group: HomeGroup, expanded?: boolean): boolean {
    return group.kind === 'inbox' && !expanded && !!group.projectSummary && this.listOptions().fields.includes('project');
  }

  @Builder
  projectHeading($$: HeadingContent) {
    Column() {
      if ($$.topBorder) {
        Divider().strokeWidth('1px').color($r('app.color.line')).width('100%')
      }
      Button({ type: ButtonType.Normal }) {
        Row({ space: 8 }) {
          DisclosureChevron({ expanded: $$.expanded, glyphSize: 14, boxSize: 22 })
          if ($$.group.kind === 'project') {
            if ($$.group.head.projectIcon) {
              Text($$.group.head.projectIcon).fontSize(18)
            } else {
              SymbolGlyph($r('sys.symbol.folder')).fontSize(18).width(22).fontColor([$r('app.color.muted')])
            }
          } else if ($$.group.kind === 'dialogue') {
            Row() {
              MessageActionGlyph({ icon: $r('app.media.task_dialogue'), glyphSize: 18 })
            }.width(22).justifyContent(FlexAlign.Center).alignItems(VerticalAlign.Center)
          }
          Text($$.group.kind === 'inbox' ? this.homeLabel($$.group.key) : $$.group.kind === 'pinned' ? $r('app.string.pinned_tasks') : $$.group.kind === 'dialogue' ? $r('app.string.dialogue') : $$.group.head.projectName || this.basename($$.group.head.project || ''))
            .fontSize(16 * this.uiScale).fontWeight(FontWeight.Medium).fontColor($r('app.color.ink')).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis }).layoutWeight(this.showsProjectSummary($$.group, $$.expanded) ? 0 : 1)
          if (this.showsProjectSummary($$.group, $$.expanded)) {
            Text($$.group.projectSummary || '').fontSize(12.5 * this.uiScale).fontColor($r('app.color.faint')).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis }).layoutWeight(1)
          }
          if ($$.group.kind === 'project' && !this.scope && (!this.groupDevices || !!this.query.trim()) && this.directoryData.devices.length > 1) {
            Text(this.directoryHostName($$.group.head.host || '')).fontSize(12 * this.uiScale).fontColor($r('app.color.faint')).maxLines(1).constraintSize({maxWidth:'34%'})
          }
          Text($$.group.total.toString()).fontSize(13 * this.uiScale).fontColor($r('app.color.faint'))
          if ($$.attention) { this.statusMark({ status: $$.attention, key: $$.group.key }) }
        }.width('100%').alignItems(VerticalAlign.Center)
      }.width('100%').constraintSize({ minHeight: 56 }).padding({ left: 12, right: 16, top: 8, bottom: 8 }).backgroundColor(Color.Transparent)
        .gesture(LongPressGesture({ repeat: false }).onAction(() => {
          if ($$.group.kind === 'project' && $$.group.head.projectSettings && !this.busy && homeTaskAccessible($$.group.head, this.directoryData)) {
            hapticLight();
            this.openHomeProjectSettings($$.group.head);
          }
        }))
        .onClick(() => this.toggleHomeGroup($$.group.key))
      if ($$.sectionEnd) {
        Divider().strokeWidth('1px').color($r('app.color.line')).width('100%')
      }
    }.width('100%')
  }

  private toggleHomeGroup(key: string): void {
    this.collapsed = this.collapsed.includes(key) ? this.collapsed.filter((g: string) => g !== key) : this.collapsed.concat(key);
  }

  @Builder
  errorNotice() {
    if (this.notice || (this.panel !== 'settings' && this.view.error && !(this.view.reconnecting && this.view.displayedLinkNotice === 'none'))) {
      Text(/no invoke-result|first socket write|timed? ?out|socket.*closed/i.test(this.notice || this.view.error) ? this.homeLabel('network') : this.notice || this.view.error).fontSize(14 * this.uiScale).lineHeight(20 * this.uiScale).fontColor($r('app.color.danger')).width('100%')
        .padding(8).backgroundColor($r('app.color.chip')).borderRadius(8).copyOption(CopyOptions.LocalDevice)
    }
  }

  @Builder
  floatingConnectionNotice(page: string) {
    if (page !== 'home' && page !== 'settings' && this.view.device && this.view.displayedLinkNotice === 'reconnecting') {
      Row({ space: 6 }) {
        LoadingProgress().width(13).height(13).color($r('app.color.muted'))
        Text($r('app.string.reconnecting_notice'))
          .fontSize(12.5 * this.uiScale)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.muted'))
          .maxLines(1)
      }
        .id('floating-connection-notice')
        .padding({ left: 12, right: 14, top: 6, bottom: 6 })
        .margin({ top: page === 'task' || page === 'cloud' ? 58 : 6 })
        .backdropBlur(28)
        .backgroundColor($r('app.color.glass_surface'))
        .borderRadius(16)
        .borderWidth(0.75)
        .borderColor($r('app.color.glass_rim'))
        .shadow({ radius: 10, color: $r('app.color.glass_shadow'), offsetY: 2 })
        .hitTestBehavior(HitTestMode.None)
        .transition(topBarTransition())
    } else if (page !== 'home' && page !== 'settings' && this.view.device && this.view.displayedLinkNotice === 'offline') {
      Button({ type: ButtonType.Capsule }) {
        Row({ space: 6 }) {
          Row().width(6).height(6).borderRadius(3).backgroundColor('#C7C7BF')
          Text($r('app.string.reconnect'))
            .fontSize(12.5 * this.uiScale)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.ink'))
            .maxLines(1)
        }.padding({ left: 12, right: 14, top: 6, bottom: 6 })
      }
        .id('floating-reconnect-notice')
        .margin({ top: page === 'task' || page === 'cloud' ? 58 : 6 })
        .backdropBlur(28)
        .backgroundColor($r('app.color.glass_surface'))
        .borderWidth(0.75)
        .borderColor($r('app.color.glass_rim'))
        .shadow({ radius: 10, color: $r('app.color.glass_shadow'), offsetY: 2 })
        .enabled(!this.busy && this.view.relay === 'online')
        .opacity(!this.busy && this.view.relay === 'online' ? 1 : 0.65)
        .transition(topBarTransition())
        .onClick(() => this.run(() => this.workspace.reconnect()))
    } else if (page !== 'home' && page !== 'settings' && !this.view.device && this.view.relay !== 'online' && this.shownAvatarConnection() !== 'connected') {
      Row({ space: 6 }) {
        LoadingProgress().width(13).height(13).color($r('app.color.muted'))
        Text($r('app.string.connecting'))
          .fontSize(12.5 * this.uiScale)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.muted'))
          .maxLines(1)
      }
        .id('floating-connecting-notice')
        .padding({ left: 12, right: 14, top: 6, bottom: 6 })
        .margin({ top: page === 'task' || page === 'cloud' ? 58 : 6 })
        .backdropBlur(28)
        .backgroundColor($r('app.color.glass_surface'))
        .borderRadius(16)
        .borderWidth(0.75)
        .borderColor($r('app.color.glass_rim'))
        .shadow({ radius: 10, color: $r('app.color.glass_shadow'), offsetY: 2 })
        .hitTestBehavior(HitTestMode.None)
        .transition(topBarTransition())
    }
  }

  @Builder
  pageNotices(page: string) {
    if (this.view.shareLabel && (page === 'share' || page === 'task')) {
      Column({ space: 4 }) {
        if (this.view.shareText) { Text(this.view.shareText).maxLines(3).textOverflow({ overflow: TextOverflow.Ellipsis }).fontSize(15 * this.uiScale).fontColor($r('app.color.ink')) }
        if (this.view.shareFiles?.length) {
          Text($r('app.string.file_count', this.view.shareFiles.length)).fontSize(13 * this.uiScale).fontColor($r('app.color.muted'))
          Scroll() {
            Row({ space: 8 }) {
              ForEach(this.view.shareFiles, (name: string, i: number) => {
                Row({ space: 4 }) {
                  if (this.workspace.shareImage(i)) {
                    Image(this.workspace.shareImage(i)).width(42).height(42).borderRadius(6).objectFit(ImageFit.Cover)
                  } else { SymbolGlyph($r('sys.symbol.doc')).fontSize(20) }
                  Text(name).fontSize(13 * this.uiScale).maxLines(1).constraintSize({ maxWidth: 130 }).textOverflow({ overflow: TextOverflow.Ellipsis })
                }.padding(6).backgroundColor($r('app.color.chip')).borderRadius(8)
              }, (name: string, i: number) => i.toString() + name)
            }
          }.scrollable(ScrollDirection.Horizontal).scrollBar(BarState.Off).width('100%')
        }
        Flex({ wrap: FlexWrap.Wrap, alignItems: ItemAlign.Center, space: { main: LengthMetrics.vp(6) } }) {
          if (page === 'task') {
            PillAction({ label: $r('app.string.choose_target'), onTap: () => { this.pickingShareTarget = true; } })
            PillAction({ label: $r('app.string.share_draft'), available: !this.busy && this.view.linked, onTap: () => this.run(() => this.workspace.acceptShare()) })
            PillAction({ label: $r('app.string.share_drop'), onTap: () => this.workspace.dismissShare() })
          }
        }
      }.width('100%').alignItems(HorizontalAlign.Start).padding(8).backgroundColor($r('app.color.panel')).borderRadius(12)
    }
    this.errorNotice()
  }

  @Builder
  screen(page: string) {
    Stack({ alignContent: Alignment.Top }) {
      Column({ space: 6 }) {
        if (page !== 'task') { this.pageNotices(page) }
        if (page === 'new') {
          if (this.creating) { this.newForm() }
        } else if (page === 'task') {
          if (this.view.shareLabel) {
            Column({ space: 6 }) {
              this.pageNotices(page)
              this.infoRow($r('app.string.choose_target'), this.headerTitle())
            }.width('100%').padding({ top: 58 })
          } else {
            this.taskContent()
          }
        } else if (page === 'settings') {
          SettingsPage({ settingsService: this.workspace.settings, dictionary: () => this.workspace.voiceDictionary(), prompts: !!this.view.promptEnabled, changePrompts: (v: boolean) => this.run(() => this.workspace.changePrompts(v)), scroller: this.settingsScroller, account: this.view.account, email: this.view.accountEmail || '', avatar: this.view.accountAvatar || '',
              relay: this.view.relay, pushEnabled: this.view.pushEnabled, pushStatus: this.view.pushStatus, pushDetail: this.view.pushDetail || '', busy: this.busy,
              selfName: this.view.selfName || 'Cindy HarmonyOS', pushPreview: this.view.pushPreview ?? true,
              editDeviceName: () => { this.panel = 'device-name'; },
              changePreview: (enabled: boolean) => this.run(() => this.workspace.changePushPreview(enabled)),
              changePush: (enabled: boolean) => this.run(() => this.workspace.changePush(enabled)),
              openNotifications: () => this.run(() => this.workspace.notificationSettings()),
              openSharedTasks: () => { this.panel = 'shared-guest'; },
              openPrivacy: () => this.run(() => this.openPolicy(PRIVACY_URL)), openTerms: () => this.run(() => this.openPolicy(TERMS_URL)),
              logout: () => this.confirmLogout() }).layoutWeight(1)
        } else {
          this.directory(page)
        }
      }.width('100%').height('100%').backgroundColor($r('app.color.canvas'))
      if (page === 'task') {
        Column({ space: 4 }) {
          this.floatingGlassHeader(false)
          if (!this.view.shareLabel) {
            Column({ space: 4 }) {
              this.pageNotices(page)
              if (this.taskSearchOpen) { this.searchToolbar() }
            }.width('100%').padding({ left: 12, right: 12 })
          }
        }.width('100%').hitTestBehavior(HitTestMode.Transparent)
      }
      this.floatingConnectionNotice(page)
    }.width('100%').height('100%')
  }

  @Builder
  destination(page: string) {
    if (page === 'task') {
      NavDestination() { this.screen(page) }
        .hideTitleBar(true)
        .onBackPressed(() => this.onBackPress())
        .onDisAppear(() => {
          if (!this.view.task) {
            this.historySource.replace([]);
            this.lastTaskTitle = '';
            this.lastTaskCompanion = undefined;
          }
        })
    } else if (page === 'cloud') {
      NavDestination() {
        Stack({ alignContent: Alignment.Top }) {
          this.cloudConversation()
          this.floatingGlassHeader(true)
          this.floatingConnectionNotice('cloud')
        }.width('100%').height('100%').backgroundColor($r('app.color.canvas'))
      }
        .hideTitleBar(true)
        .onBackPressed(() => this.onBackPress())
        .onDisAppear(() => {
          if (!this.view.cloudCompanion) {
            this.activeCloudCompanion = undefined;
            this.lastCloudRows = [];
            this.lastCloudThread = '';
          }
        })
    } else if (page === 'manage-desktop' || page === 'home-desktop') {
      TaskDesktopPage({workspace:this.workspace, deviceId:this.managementDesktopId, hostName:this.hostName(this.managementDesktopId),
        topInset:this.topInset, bottomInset:this.bottomInset, keyboardShown:this.keyboardShown, close:()=>this.closePanel()})
    } else if (page === 'manage-terminal') {
      TaskTerminalPage({workspace:this.workspace, deviceId:this.managementTerminalId, hostName:this.hostName(this.managementTerminalId), close:()=>this.closePanel()})
    } else if(page.startsWith('manage-')) {
      HomeManagementPage({workspace:this.workspace,openTask:async(host:string,id:string)=>{this.closePanel();await this.openRow({id,host,title:''});},openUrl:(url:string)=>{this.openPolicy(url);},kind:page.slice(7), initialHost:page==='manage-usage' ? this.drawerUsageHost : '',locale:this.interfaceLocale,devices:this.view.devices,
        openDesktop:(id:string)=>{this.managementDesktopId=id;this.panel='manage-desktop';},
        openTerminal:(id:string)=>{this.managementTerminalId=id;this.panel='manage-terminal';},
        showDeviceTasks:(id:string)=>this.run(async()=>{const owner=this.view.account;await this.selectHost(id);if(this.view.account===owner && this.view.device===id)this.changeScope(id);}),close:()=>this.closePanel()})
    } else if (page === 'shared-guest') {
      SharedGuestPage({workspace:this.workspace,locale:this.interfaceLocale, revision:this.view.guestRevision || 0, lost:this.view.guestLost||0, incoming:this.view.invitationRevision||0, close:()=>this.closePanel()})
    } else if (page === 'task-files') {
      TaskFilesPage({ workspace: this.workspace, initial: this.linkedFile,
        hasWorkdirBrowser: !!this.view.taskDirectory && !!this.view.taskTools,
        rootTitle: this.view.taskDirectory?.split(/[\\/]/).filter((name: string) => !!name).pop() || '',
        locale: this.interfaceLocale, openLink: (url: string) => this.run(() => this.openTaskLink(url)),
        openAsFile: (filePath: string, isAbs: boolean) => {
          const workdir = this.view.taskDirectory || this.view.taskWorkdir || '';
          const sep = workdir.includes('\\') ? '\\' : '/';
          const absPath = isAbs ? filePath : (workdir ? workdir.replace(/[\\/]+$/, '') + sep + filePath.replace(/^[\\/]+/, '') : filePath);
          const name = filePath.split(/[\\/]/).filter((s: string) => !!s).pop() || filePath;
          const mediaUrl = absFileMediaUrl(absPath, {
            workdir,
            ssh: this.view.taskRemoteHostId,
            task: this.view.task,
            baseDir: !isAbs && workdir ? workdir : undefined,
          });
          this.closePanel();
          this.openMessagePreview({ id: '', title: '' }, {
            path: mediaUrl,
            name,
            image: false,
            mimeType: '',
            messageId: 'link:' + mediaUrl,
          }, '');
        },
        close: () => this.closePanel(), addToDraft: (path:string) => {
          this.workspace.addFilePathToDraft(path); this.closePanel(); this.inputOpen=true;
        } })
    } else if (page === 'task-desktop') {
      TaskDesktopPage({ workspace: this.workspace, hostName: this.hostName(this.view.device),
        topInset: this.topInset, bottomInset: this.bottomInset, keyboardShown: this.keyboardShown, close: () => this.closePanel() })
    } else if (page === 'task-terminal') {
      TaskTerminalPage({ workspace: this.workspace, hostName: this.hostName(this.view.device), close: () => this.closePanel() })
    } else if (page === 'group-profile') {
      if (this.view.cloudCompanion?.group) {
        GroupProfilePage({
          workspace: this.workspace,
          older: !!this.view.cloudOlder,
          openTopic: (id: string) => { this.groupProfileKey = ''; this.run(() => this.workspace.openRoomThread(id)); },
          group: this.titleCompanion(true)!,
          profile: this.view.cloudProfile,
          loading: this.busy || !!this.view.cloudLoading,
          backHandler: this.groupProfileBack,
          onExited: () => { this.groupProfileKey = ''; },
          onBack: () => this.onBackPress(),
          load: (member: Companion, visible: () => boolean) => this.workspace.companionAvatar(member, visible),
          retry: () => this.run(() => this.workspace.retryGroupProfile()),
        })
      } else {
        NavDestination() {}.hideTitleBar(true).onBackPressed(() => this.onBackPress())
      }
    } else if (page === 'preview') {
      NavDestination() {
        if (this.selectedFile) {
          AttachmentPreviewPage({ file: this.selectedFile, source: this.previewSource, thumbnail: this.previewThumbnail,
            generation: this.previewGeneration, loading: this.previewLoading, close: () => this.closePreview(),
            backHandler:this.previewBack, fromDraft:!this.selectedFile.messageId,
            resolveOriginal:async (path:string):Promise<string> => (await this.workspace.previewMedia(path,true)).uri,
            canCompose: !!this.view.task && this.view.linked && !this.view.cloudCompanion &&
              (!!this.selectedFile.messageId || this.view.attachments.some((a:Attachment) => a.id === this.selectedFile?.id)),
            addPicture: async (asset: PreparedAsset): Promise<void> => {
              const selected = this.previewGeneration;
              const replace = this.selectedFile?.messageId ? undefined : this.selectedFile?.id;
              if (await this.workspace.addPicture(asset,replace) && selected === this.previewGeneration) { this.closePreview(); this.inputOpen = true; }
            }, move: (offset: number) => this.moveImage(offset),
            retry: () => { if (this.selectedFile) this.loadPreview(this.selectedFile, '', this.previewThumbnail); } })
        }
      }.hideTitleBar(true).onBackPressed(() => this.onBackPress())
    } else if (page === 'device-name') {
      DeviceNamePage({ currentName: this.view.selfName || 'Cindy HarmonyOS',
        saveName: (value: string | null) => this.workspace.renameSelf(value),
        close: () => { if (this.panel === 'device-name') this.panel = 'settings'; } })
    } else if (page === 'settings' && deviceInfo.sdkApiVersion >= 14) {
      NavDestination() { this.screen(page) }
        .title($r('app.string.settings'), titleTypography(this.uiScale, $r('app.color.canvas')))
        .onBackPressed(() => this.onBackPress())
    } else if (page === 'settings') {
      NavDestination() { this.screen(page) }
        .title(this.getUIContext().getHostContext()!.resourceManager.getStringSync($r('app.string.settings').id),
          titleTypography(this.uiScale, $r('app.color.canvas'))).onBackPressed(() => this.onBackPress())
    } else {
      NavDestination() { this.screen(page) }
        .title(page === 'project' ? (this.projectList?.project ? (this.projectList.projectName || this.basename(this.projectList.project)) : $r('app.string.dialogue')) :
          page === 'automation' ? (this.automationList?.title || '') :
          page === 'share' ? $r('app.string.choose_target') : $r('app.string.create_new'), titleTypography(this.uiScale))
        .onBackPressed(() => this.onBackPress())
    }
  }

  @Builder
  homeNavigation() {
    Navigation(this.paths) {
      Column() {
        this.homeBar()
        Column() { this.screen('home') }.width('100%').layoutWeight(1)
      }.width('100%').height('100%').backgroundColor($r('app.color.canvas'))
    }
      .mode(NavigationMode.Stack).hideTitleBar(true).hideBackButton(true)
      .navDestination(this.destination).width('100%').height('100%')
  }

  private isDesktopPanel(): boolean {
    return this.panel === 'task-desktop' || this.panel === 'manage-desktop' || this.panel === 'home-desktop';
  }

  @Builder
  workspacePages() {
    HomeDrawerFrame({
      open: $drawerOpen, closed:()=>this.drawerClosed(),
      pageTop: this.isDesktopPanel() ? 0 : this.topInset,
      pageBottom: this.isDesktopPanel() ? 0 : (this.keyboardShown ? 0 : this.bottomInset) + 8,
      menuInsets:this.drawerInsets, keyboardShown:this.keyboardShown,
      edgeEnabled: !this.view.cloudCompanion && !this.view.task && !this.creating && !this.projectList && !this.automationList &&
        !this.selectedFile && !this.panel && !this.showSearch && !this.view.shareLabel,
      page: () => { this.homeNavigation(); },
      menu: () => { this.drawer(); }
    })
  }

  build() {
    Stack() {
      Column().width('100%').height('100%').backgroundColor(this.view.account ? $r('app.color.canvas') : $r('app.color.login_bg'))
        .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
      Column({ space: 6 }) {
        if (!this.initializing) {
          if (!this.view.account) { this.login() }
          else {
            Stack() { this.workspacePages() }
              .width('100%').height('100%')
              .scale({ x: this.homeRevealScale, y: this.homeRevealScale })
          }
        }
      }.padding({ top: this.view.account && !this.initializing ? 0 : this.topInset, bottom: this.view.account && !this.initializing || this.keyboardShown ? 0 : this.bottomInset })
        .width('100%').height('100%').onAreaChange((_: Area, area: Area) => {
          this.availableHeight = Number(area.height); this.composerInset = Number(area.width) < 380 ? 12 : 16;
          if (this.initializing || this.splashMounted) this.loginWidth = Math.min(440, Number(area.width));
        })
      if (this.archiveUndoId && !this.splashMounted && !!this.view.account) {
        Column() {
          Blank()
          Row({ space: 12 }) {
            Text($r('app.string.task_archived_notice', this.archiveUndoTitle))
              .fontSize(13.5 * this.uiScale)
              .fontColor($r('app.color.ink'))
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .layoutWeight(1)
            Button({ type: ButtonType.Capsule }) {
              Text($r('app.string.task_archive_undo'))
                .fontSize(13.5 * this.uiScale)
                .fontWeight(FontWeight.Medium)
                .fontColor($r('app.color.action'))
            }
              .id('task-archive-undo-btn')
              .height(34)
              .padding({ left: 12, right: 12 })
              .backgroundColor(Color.Transparent)
              .onClick(() => {
                const host = this.archiveUndoHost;
                const id = this.archiveUndoId;
                const title = this.archiveUndoTitle;
                this.dismissArchiveUndo();
                hapticTick();
                this.run(async () => {
                  await this.workspace.changeHomeTask(host, id, 'restore', title, async () => true);
                });
              })
          }
            .id('task-archive-undo-pill')
            .width('100%')
            .constraintSize({ maxWidth: 460, minHeight: 44 })
            .padding({ left: 16, right: 8, top: 5, bottom: 5 })
            .backgroundColor($r('app.color.panel'))
            .borderRadius(22)
            .borderWidth(0.5)
            .borderColor($r('app.color.line'))
            .shadow({ radius: 14, color: $r('app.color.glass_shadow'), offsetY: 4 })
            .alignItems(VerticalAlign.Center)
        }
          .width('100%')
          .height('100%')
          .padding({ left: 16, right: 16, bottom: (this.keyboardShown ? 0 : this.bottomInset) + (this.view.task ? 84 : 24) })
          .alignItems(HorizontalAlign.Center)
          .hitTestBehavior(HitTestMode.Transparent)
      }
      if (this.splashMounted) {
        StartupSplash({
          stageWidth: this.loginWidth,
          stageHeight: this.availableHeight,
          topInset: this.topInset,
          bottomInset: this.bottomInset,
          phase: this.splashPhase,
          hasAccountHint: !!this.view.account,
          showSlowSpinner: this.splashSlowSpinner,
          onBridgeHidden: () => {
            if (this.splashBridgeActive) {
              this.splashBridgeActive = false;
              this.updateBars();
            }
          },
          onLoginCardReveal: () => { this.revealLoginAfterHandoff(); },
          onFinished: () => { this.finishStartupSplash(); },
        })
      }
    }.bindSheet(this.isSheet(), this.sheetContent(), {
      height: ['detail','x-questions','model','browse','x-tags','x-collab','x-queue','x-info','x-tree','companion-profile','companion-import','voice-call-settings','buddy-call','group-topics','maker-memory'].includes(this.panel) ? SheetSize.LARGE : SheetSize.MEDIUM, dragBar: true, showClose: false,
      radius: { topLeft: 24, topRight: 24, bottomLeft: 0, bottomRight: 0 },
      backgroundColor: this.panel === 'model' || this.panel === 'companion-glance' ? $r('app.color.panel') : $r('app.color.canvas'), onWillDismiss: (event: DismissSheetAction) => {
        this.closePanel();
        if (!this.isSheet()) event.dismiss();
      }
    }).width('100%').height('100%').backgroundColor(this.view.account ? $r('app.color.canvas') : $r('app.color.login_bg'))
  }
}

@Extend(Button) function primaryLogin() {
  .width('100%').fontWeight(FontWeight.Medium)
    .fontColor($r('app.color.on_action')).backgroundColor($r('app.color.action'))
}

@Extend(Text) function sectionTitle(scale: number) {
  .fontSize(20 * scale).lineHeight(28 * scale).fontWeight(FontWeight.Medium).fontColor($r('app.color.ink'))
}

@Extend(ListItem) function sheetInset() {
  .padding({ left: 16, right: 16 })
}
