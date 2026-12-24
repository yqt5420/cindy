import { DesktopPoint, TaskFileEntry } from './workspace';
export interface AbsMediaOrigin { workdir?: string; ssh?: string; task?: string; baseDir?: string }
export const PREVIEW_TEXT_MAX_BYTES: number;
export const PREVIEW_TEXT_FETCH_MAX_BYTES: number;
export function isBinaryFilePath(filePath: string): boolean;
export function isBinaryMime(mimeType: string): boolean;
export function isBinaryBytes(input: ArrayBuffer | Uint8Array): boolean;
export function isBinaryText(text: string): boolean;
export function chunkPreviewText(text: string, maxLines?: number, maxChars?: number): string[];
export function absFileMediaUrl(absPath: string, origin?: AbsMediaOrigin): string;
export function directoryRows(entries: TaskFileEntry[], sort: string, locale: string): TaskFileEntry[];
export function desktopPoint(x: number, y: number, width: number, height: number, screenWidth: number, screenHeight: number): DesktopPoint | undefined;
