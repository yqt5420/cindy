import { planUploadImageResize } from './protocol.generated';

// Pure image upload preprocessing planner matching apps/mobile/src/session/mobileImagePreprocess.ts.
// Normal photos/screenshots downsample to 2048px long edge at JPEG quality 80; tall screenshots
// keep at least 800px short edge under 12MP / 16384px hard caps; GIF is skipped to preserve animation;
// PNG/WebP only process when resize is needed and encode to PNG to preserve alpha transparency.
export const IMAGE_PREPROCESS_SKIP_BYTES = 400 * 1024;
export const IMAGE_PREPROCESS_MAX_BYTES = 30 * 1024 * 1024;
export const IMAGE_PREPROCESS_JPEG_QUALITY = 80;

export function planImageUploadPreprocess({ mimeType, size, width, height }) {
  const mime = String(mimeType || '').trim().toLowerCase();
  if (!mime.startsWith('image/') || mime === 'image/gif') return null;
  if (!Number.isFinite(size) || size <= 0 || size > IMAGE_PREPROCESS_MAX_BYTES) return null;

  const resize = planUploadImageResize(width, height);
  const needsResize = resize !== null;
  const isBig = size > IMAGE_PREPROCESS_SKIP_BYTES;

  if (mime === 'image/png' || mime === 'image/webp') {
    if (!needsResize) return null;
    return {
      resize: { width: resize.width, height: resize.height },
      format: 'png',
      mimeType: 'image/png',
      quality: 100,
    };
  }

  if (!needsResize && !isBig) return null;
  return {
    resize: resize ? { width: resize.width, height: resize.height } : null,
    format: 'jpeg',
    mimeType: 'image/jpeg',
    quality: IMAGE_PREPROCESS_JPEG_QUALITY,
  };
}

export function renameForImagePreprocess(name, format) {
  const targetExt = format === 'png' ? 'png' : 'jpg';
  const raw = String(name || '图片');
  const dotIdx = raw.lastIndexOf('.');
  const base = dotIdx > 0 ? raw.slice(0, dotIdx) : raw;
  return `${base}.${targetExt}`;
}
