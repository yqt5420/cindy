import type { AutomationGroup, Companion, Row, ViewState } from './workspace';
export interface HomeDirectoryState {
  account: string; devices: Row[]; device: string; relay: string; linked: boolean; liveHosts: string[];
  tasks: Map<string, Row>; homeDisplay?: HomeDisplay; hostProjectOrders?: Record<string, HostProjectOrder>; homeIndex?: Row[]; companions?: Companion[]; companionsCollapsed: boolean;
  showCollapsedCompanionAvatars: boolean; companionError?: boolean; networkUnavailable?: boolean;
  connectionIssue?: string; manualUnsyncedHosts?: string[]; sharing: boolean; canCreateBuddy: boolean;
}
export interface HomeTaskSwipe { leading: 'pin' | 'unpin' | ''; trailing: 'archive' | 'restore' }
export function homeTaskKey(task: Row): string;
export function canMarkTaskUnread(item?: Row, offline?: boolean, hasUnread?: boolean): boolean;
export function homeTaskAccessible(item: Row, state: HomeDirectoryState | ViewState): boolean;
export function homeDirectoryState(state: ViewState, previous?: HomeDirectoryState, visible?: boolean): HomeDirectoryState;
export function homeTaskSwipe(item: Row, directory: HomeDirectoryState | ViewState, pickingShareTarget: boolean): HomeTaskSwipe | undefined;
export interface HomeGroup { key: string; kind: string; head: Row; rows: Row[]; total: number; hiddenCount?: number; projectSummary?: string }
export interface AutomationCollapseView { rows: Row[]; hiddenCount: number; total: number }
export function groupHomeRows(rows: Row[], groupProjects: boolean, flat: boolean, searching: boolean, deviceOrder?: string[], collapsed?: string[], foldAutomations?: boolean, groupDialogue?: boolean): HomeGroup[];
export function matchingCompanions(rows: Companion[], query: string, scope?: string): Companion[];
export function formatDeviceLabel(item: Row, devices: Row[], locale: string): string;
export function automationPreviewText(group: AutomationGroup, locale: string, now?: number): string;
export function automationViewAllText(count: number, locale: string): string;
export function collapseAutomationChildren(items: Row[], nowMs?: number): AutomationCollapseView;

export interface HomeDisplay {
  layout:string; inbox:boolean; projectOrder:string; projectOrderSet?:boolean; manual:string[]; projects:string[]; engines:string[]; days:number;
  fields:string[]; hideAutomation:boolean; hideBuddies:boolean; priority:boolean;
}
export interface HostProjectOrder {
  available: boolean;
  authoritative: boolean;
  projectOrder: string;
  manualPaths: string[];
  manualHostKeys?: string[];
}
export interface ResolvedProjectOrder {
  source: string;
  projectOrder: string;
  manual: string[];
}
export function readHomeDisplay(raw?:string): HomeDisplay;
export function matchesHomeDisplay(row:Row, opts:HomeDisplay, now:number):boolean;
export function resolveHomeProjectOrder(viewerOrder:string, viewerManual:string[], hostProjectOrders?:Record<string, HostProjectOrder>, activeHost?:string):ResolvedProjectOrder;
export function orderHomeGroups(groups:HomeGroup[], manual:string[]):HomeGroup[];
export function inboxGroups(rows:Row[], now:number):HomeGroup[];
export function sortHomeRows(rows:Row[], byCreated:boolean, byPriority:boolean):Row[];

export function buddySidebarTime(timestamp:number, localize:(resource:string,count:number)=>string):string;
