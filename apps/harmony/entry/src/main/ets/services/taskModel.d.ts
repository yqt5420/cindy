export function workElapsed(milliseconds: number): string;
export interface ThinkingToken { kind: string; value: string }
export function tokenizeThinkingText(value: string): ThinkingToken[];
export interface CodeToken { text: string; kind: string }
export interface UserMessageCollapseInfo { collapsible: boolean; maxLines: number }
export interface SessionLinkTarget {
  sessionId: string;
  messageClientId: string | null;
  deviceId: string | null;
}
export function parseSessionLinkTarget(url: string): SessionLinkTarget | null;
export interface MessageOrigin {
  workdir?: string;
  ssh?: string;
  task?: string;
  cacheKey?: string;
  sessionTitles?: Record<string, string>;
}
export interface MessageSpan {
  text: string;
  url?: string;
  sessionLink?: boolean;
  image?: boolean;
  imageFile?: import('./workspace').MediaInfo;
  bold?: boolean;
  italic?: boolean;
  strike?: boolean;
  code?: boolean;
  math?: boolean;
  mention?: boolean;
  mentionTone?: string;
  memberId?: string;
}
export interface MessageBlock {
  kind: string;
  text: string;
  level?: number;
  ordered?: boolean;
  marker?: string;
  depth?: number;
  checked?: boolean;
  language?: string;
  svg?: string;
  aspect?: number;
  tokens?: CodeToken[];
  inlines?: MessageSpan[];
  imageFile?: import('./workspace').MediaInfo;
  rows?: string[][];
  spans?: MessageSpan[];
  cellInlines?: MessageSpan[][][];
  cellSpans?: MessageSpan[][][];
  colWidths?: number[];
  complete?: boolean;
  key?: number;
}
export function messageBlocks(text: string, components?: boolean, files?: boolean, origin?: MessageOrigin): MessageBlock[];
export function messageFileTarget(url: string, workdir?: string, allowOutside?: boolean): import('./workspace').TaskFileEntry | undefined;
export function clearMarkdownCaches(): void;
export function messageSpans(text: string, files?: boolean, origin?: MessageOrigin): MessageSpan[];
export function redactErrorDetails(text: string): string;
export function userMessageCollapseInfo(text: string, automation?: boolean): UserMessageCollapseInfo;
