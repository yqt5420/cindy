export function decodeBase64ToBytes(base64: string): Uint8Array;
export function gunzipBytesToText(input: Uint8Array | ArrayBuffer, maxChars?: number): string;
export function gunzipBase64(base64: string, maxChars?: number): string;
export function inflateRawBase64(base64: string, maxChars?: number, dictionary?: string): string;
export function decodeGzipBase64Text(base64: string, maxChars?: number): string;
export function decodeUtf8Bytes(input: Uint8Array | ArrayBuffer, maxChars?: number): string;
