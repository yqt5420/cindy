import { Row } from './workspace';
import { PickerBrand } from './modelBrand';
export const offlinePreviewCount: number;
export function managementText(locale: string, key: string, values?: Record<string, string | number>): string;
export interface ManagedDevice {
  section: string;
  rawName: string;
  ready: boolean;
  online: boolean;
  isSelf: boolean;
  status: string;
  subtitle: string;
  platformRaw: string;
  platformLabel: string;
  modelLabel: string;
  osVersion: string;
  cpuLabel: string;
  memoryGb: number;
  appVersion: string;
  lastSeenText: string;
  path: string;
  pathLabel: string;
  transportLabel: string;
  rttMs: number;
  bars: number;
  qualityLabel: string;
  fields: Row[];
}
export interface ManagedScheduleMeta {
  status: string;
  subtitle: string;
  recurring: boolean;
  cronExpr: string;
}
export interface ManagedPluginMeta {
  installed: boolean;
  enabled: boolean;
  builtin: boolean;
  version: string;
  description: string;
  iconUrl: string;
  installState: string;
  author: string;
}
export interface ScheduleRunInfo {
  id: string;
  status: string;
  startedAt: string;
  finishedAt: string;
  sessionId: string;
  summary: string;
  error: string;
}
export interface ManageRow {
  id: string;
  title: string;
  detail: string;
  actions: string[];
  device?: ManagedDevice;
  run?: ScheduleRunInfo;
  schedule?: ManagedScheduleMeta;
  plugin?: ManagedPluginMeta;
}
export interface ScheduleFields {
  name: string;
  prompt: string;
  cron: string;
  zone: string;
  workingDir?: string;
  model?: string;
}
export interface PeerUpdateStatus {
  state: string;
  currentVersion: string;
  targetVersion: string;
  busy: boolean;
  activeTaskCount: number;
  autoRelaunchOnIdle: boolean;
  canManageAutoUpdate: boolean;
  errorCode: string;
}
export interface DeviceLiveCardState {
  headline: string;
  onBattery: boolean;
  alert: string;
  path: string;
  pathLabel: string;
  transportLabel: string;
  rttMs: number;
  bars: number;
  qualityLabel: string;
}
export interface MachineStatusInfo {
  cpuPercent: number;
  cpuCores: number;
  loadAvg1m: number;
  memTotalGb: number;
  memAvailGb: number;
  memUsedPercent: number;
  diskTotalGb: number;
  diskFreeGb: number;
  diskUsedPercent: number;
  runningTasks: number;
  onBattery: boolean | null;
  idleSeconds: number;
}
export interface SessionImportItem {
  id: string;
  title: string;
  subtitle: string;
}
export interface SessionImportList {
  items: SessionImportItem[];
  unsupported: boolean;
}
export interface SessionImportResult {
  importedCount: number;
  failedCount: number;
  sessionId: string;
}
export interface ManagedField {
  id: string;
  title: string;
  kind: string;
  required: boolean;
  options: Row[];
}
export interface ResourceAction {
  id: string;
  title: string;
  confirmation: string;
  fields: ManagedField[];
}
export interface ResourceDetail {
  title: string;
  detail: string;
  actions: ResourceAction[];
}
export interface PluginDetailInfo {
  id: string;
  pluginId: string;
  installed: boolean;
  builtin: boolean;
  enabled: boolean;
  name: string;
  version: string;
  author: string;
  description: string;
  permissions: string[];
  tools: string[];
  hasReadme: boolean;
  readmeText?: string;
  actions: ResourceAction[];
}
export interface PluginActionEffect {
  kind: string;
  value: string;
}
export class ManagementView {
  list(): Promise<ManageRow[]>;
  usageDashboard(hostName?: string): Promise<UsageDashboardData | null>;
  device(action: string, id: string, value?: string): Promise<void>;
  peerUpdateStatus(hostId: string, forceRefresh?: boolean): Promise<PeerUpdateStatus>;
  peerUpdateInstall(hostId: string, expectedVersion: string): Promise<void>;
  peerUpdatePolicy(hostId: string, autoRelaunchOnIdle: boolean): Promise<void>;
  deviceMachineStatus(hostId: string): Promise<MachineStatusInfo | null>;
  probeDeviceLive(hostId: string): Promise<DeviceLiveCardState | null>;
  listSessionImports(hostId: string): Promise<SessionImportList>;
  importSessions(hostId: string, keys: string[]): Promise<SessionImportResult>;
  schedule(id: string): Promise<ScheduleFields>;
  writeSchedule(id: string, fields: ScheduleFields): Promise<void>;
  scheduleAction(action: string, id: string): Promise<ManageRow[]>;
  plugin(action: string, id: string, confirm: (message: string) => Promise<boolean>): Promise<void>;
  pluginDetail(id: string): Promise<PluginDetailInfo>;
  pluginReadme(pluginId: string): Promise<string>;
  runPluginAction(pluginId: string, actionId: string, values?: Record<string, string>): Promise<PluginActionEffect[]>;
  collection(id: string, cursor?: string): Promise<{ rows: ManageRow[]; cursor: string }>;
  detail(id: string): Promise<ResourceDetail>;
  collectionActions(): ResourceAction[];
  act(
    id: string,
    action: string,
    values: Record<string, string>,
  ): Promise<{ kind: string; id: string; value: string }[]>;
  close(): void;
}
export interface DrawerPlan { id:string; name:string; value:string; rawValue?:string; unit?:string; fill:number; level:string; when:string; stale:boolean; emphasized?:boolean; brand?:PickerBrand }
export interface DrawerDay { fraction:number; segments:number[] }
export interface UsageBreakdownDetail { name:string; tokens:string }
export interface UsageBreakdownRow { label:string; color:string; percent:number; tokens:string; rest?:boolean; details?:UsageBreakdownDetail[] }
export interface UsageBalanceRow { id:string; title:string; value:string }
export interface UsageDashboardData {
  host:string; hostName:string; local:boolean; dayLabel:string; stale:string;
  plans:DrawerPlan[]; balances:UsageBalanceRow[];
  hasToday:boolean; todayTokens:string; estimatedValue:string; actualCost:string;
  dailyAverageLabel:string; averageFraction:number;
  bars:DrawerDay[]; colors:string[]; startDate:string; endDate:string;
  totalTokens:string; breakdown:UsageBreakdownRow[]; updatedLabel:string;
}
export interface ModelQuotaInfo {
  id:string; brandKind:string; title:string; shortLabel:string;
  valueText:string; when:string; fill:number; level:string; stale:boolean;
}
export interface DrawerUsage { kind:string; host?:string; name?:string; local?:boolean; day?:string; tokens?:string; plans?:DrawerPlan[]; bars?:DrawerDay[]; colors?:string[]; extra?:number; stale?:string }
export interface DrawerReads {
  binding():string;
  usage(visible:()=>boolean):Promise<DrawerUsage>;
  unread(visible:()=>boolean):Promise<boolean>;
  quotas(host:string):Promise<ModelQuotaInfo[]>;
}
export class HomeManagement {
  drawer:DrawerReads;
  open(kind: string, host?: string): ManagementView;
}
