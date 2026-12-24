// Pure-JS RFC 1951 (raw DEFLATE + preset dictionary) and RFC 1952 (gzip) decoder
// for Device Link weak-network transfer compression (`transfer.gzip`, `push-deflate-v1`,
// `invokeDelta` compressed patches) and gzipped file-browser reads.
// Zero third-party dependencies so it runs synchronously in both ArkTS and Node tests.

const DEFAULT_MAX_CHARS = 4 * 1024 * 1024;
const WINDOW_SIZE = 32768;
const WINDOW_MASK = WINDOW_SIZE - 1;
const CHUNK_SIZE = 4096;
const FAST_BITS = 9;
const FAST_MASK = (1 << FAST_BITS) - 1;

const CODE_LENGTH_ORDER = new Uint8Array([
  16, 17, 18, 0, 8, 7, 9, 6, 10, 5, 11, 4, 12, 3, 13, 2, 14, 1, 15,
]);
const LEN_BASE = new Uint16Array([
  3, 4, 5, 6, 7, 8, 9, 10, 11, 13, 15, 17, 19, 23, 27, 31,
  35, 43, 51, 59, 67, 83, 99, 115, 131, 163, 195, 227, 258,
]);
const LEN_EXTRA = new Uint8Array([
  0, 0, 0, 0, 0, 0, 0, 0, 1, 1, 1, 1, 2, 2, 2, 2,
  3, 3, 3, 3, 4, 4, 4, 4, 5, 5, 5, 5, 0,
]);
const DIST_BASE = new Uint16Array([
  1, 2, 3, 4, 5, 7, 9, 13, 17, 25, 33, 49, 65, 97, 129, 193,
  257, 385, 513, 769, 1025, 1537, 2049, 3073, 4097, 6145, 8193, 12289, 16385, 24577,
]);
const DIST_EXTRA = new Uint8Array([
  0, 0, 0, 0, 1, 1, 2, 2, 3, 3, 4, 4, 5, 5, 6, 6,
  7, 7, 8, 8, 9, 9, 10, 10, 11, 11, 12, 12, 13, 13,
]);

const B64_TABLE = new Uint8Array(128).fill(255);
for (let i = 0; i < 26; i++) {
  B64_TABLE[65 + i] = i;
  B64_TABLE[97 + i] = 26 + i;
}
for (let i = 0; i < 10; i++) B64_TABLE[48 + i] = 52 + i;
B64_TABLE[43] = 62;
B64_TABLE[47] = 63;

const CRC32_TABLE = new Uint32Array(256);
for (let i = 0; i < 256; i++) {
  let c = i;
  for (let k = 0; k < 8; k++) c = (c & 1) ? (0xedb88320 ^ (c >>> 1)) : (c >>> 1);
  CRC32_TABLE[i] = c >>> 0;
}

function updateCrc32(crc, buf, len) {
  let c = crc ^ 0xffffffff;
  for (let i = 0; i < len; i++) c = CRC32_TABLE[(c ^ buf[i]) & 0xff] ^ (c >>> 8);
  return (c ^ 0xffffffff) >>> 0;
}

export function decodeBase64ToBytes(base64) {
  if (typeof base64 !== 'string') throw new TypeError('base64 input must be a string');
  const n = base64.length;
  // Pass 1: count non-whitespace chars and validate padding.
  let cleanLen = 0;
  let pad = 0;
  for (let i = 0; i < n; i++) {
    const ch = base64.charCodeAt(i);
    if (ch === 32 || ch === 10 || ch === 13 || ch === 9) continue;
    if (ch === 61) {
      pad++;
      if (pad > 2) throw new Error('invalid base64 padding');
      cleanLen++;
      continue;
    }
    if (pad > 0 || ch >= 128 || B64_TABLE[ch] === 255) throw new Error('invalid base64 character');
    cleanLen++;
  }
  if (cleanLen === 0) return new Uint8Array(0);
  if ((cleanLen & 3) !== 0) throw new Error('invalid base64 length');
  const outLen = (cleanLen >>> 2) * 3 - pad;
  const out = new Uint8Array(outLen);
  let outPos = 0;
  let acc = 0;
  let group = 0;
  for (let i = 0; i < n; i++) {
    const ch = base64.charCodeAt(i);
    if (ch === 32 || ch === 10 || ch === 13 || ch === 9) continue;
    const val = ch === 61 ? 0 : B64_TABLE[ch];
    acc = (acc << 6) | val;
    group++;
    if (group === 4) {
      if (outPos < outLen) out[outPos++] = (acc >>> 16) & 0xff;
      if (outPos < outLen) out[outPos++] = (acc >>> 8) & 0xff;
      if (outPos < outLen) out[outPos++] = acc & 0xff;
      acc = 0;
      group = 0;
    }
  }
  return out;
}

function encodeUtf8Bytes(text) {
  const bytes = [];
  for (let i = 0; i < text.length; i++) {
    let cp = text.charCodeAt(i);
    if (cp >= 0xd800 && cp <= 0xdbff && i + 1 < text.length) {
      const lo = text.charCodeAt(i + 1);
      if (lo >= 0xdc00 && lo <= 0xdfff) {
        cp = 0x10000 + ((cp - 0xd800) << 10) + (lo - 0xdc00);
        i++;
      }
    }
    if (cp < 0x80) {
      bytes.push(cp);
    } else if (cp < 0x800) {
      bytes.push(0xc0 | (cp >>> 6), 0x80 | (cp & 0x3f));
    } else if (cp < 0x10000) {
      bytes.push(0xe0 | (cp >>> 12), 0x80 | ((cp >>> 6) & 0x3f), 0x80 | (cp & 0x3f));
    } else {
      bytes.push(
        0xf0 | (cp >>> 18),
        0x80 | ((cp >>> 12) & 0x3f),
        0x80 | ((cp >>> 6) & 0x3f),
        0x80 | (cp & 0x3f),
      );
    }
  }
  return new Uint8Array(bytes);
}

class BoundedUtf8Decoder {
  constructor(maxChars) {
    this.maxChars = maxChars;
    this.chunks = [];
    this.charCount = 0;
    this.codeUnits = new Uint16Array(2048);
    this.unitLen = 0;
    this.cp = 0;
    this.needed = 0;
    this.lower = 0x80;
    this.upper = 0xbf;
  }

  flushUnits() {
    if (this.unitLen === 0) return;
    this.charCount += this.unitLen;
    if (this.charCount > this.maxChars) throw new RangeError('decompressed text exceeds limit');
    let str = '';
    const end = this.unitLen;
    const buf = this.codeUnits;
    for (let i = 0; i < end; i += 512) {
      const slice = buf.subarray(i, Math.min(i + 512, end));
      str += String.fromCharCode.apply(null, slice);
    }
    this.chunks.push(str);
    this.unitLen = 0;
  }

  emitUnit(u) {
    this.codeUnits[this.unitLen++] = u;
    if (this.unitLen === this.codeUnits.length) this.flushUnits();
  }

  emitCodePoint(cp) {
    if (cp <= 0xffff) {
      this.emitUnit(cp);
    } else {
      const v = cp - 0x10000;
      this.emitUnit(0xd800 | (v >>> 10));
      this.emitUnit(0xdc00 | (v & 0x3ff));
    }
  }

  push(bytes, len) {
    for (let i = 0; i < len; i++) {
      const b = bytes[i];
      if (this.needed === 0) {
        if (b < 0x80) {
          this.emitUnit(b);
        } else if (b >= 0xc2 && b <= 0xdf) {
          this.needed = 1;
          this.cp = b & 0x1f;
          this.lower = 0x80;
          this.upper = 0xbf;
        } else if (b >= 0xe0 && b <= 0xef) {
          this.needed = 2;
          this.cp = b & 0x0f;
          this.lower = b === 0xe0 ? 0xa0 : 0x80;
          this.upper = b === 0xed ? 0x9f : 0xbf;
        } else if (b >= 0xf0 && b <= 0xf4) {
          this.needed = 3;
          this.cp = b & 0x07;
          this.lower = b === 0xf0 ? 0x90 : 0x80;
          this.upper = b === 0xf4 ? 0x8f : 0xbf;
        } else {
          this.emitUnit(0xfffd);
        }
      } else if (b < this.lower || b > this.upper) {
        this.needed = 0;
        this.cp = 0;
        this.lower = 0x80;
        this.upper = 0xbf;
        this.emitUnit(0xfffd);
        i--; // Re-process current byte as a fresh lead byte.
      } else {
        this.lower = 0x80;
        this.upper = 0xbf;
        this.cp = (this.cp << 6) | (b & 0x3f);
        this.needed--;
        if (this.needed === 0) {
          this.emitCodePoint(this.cp);
          this.cp = 0;
        }
      }
    }
    this.flushUnits();
  }

  finish() {
    if (this.needed > 0) {
      this.needed = 0;
      this.emitUnit(0xfffd);
    }
    this.flushUnits();
    return this.chunks.length === 1 ? this.chunks[0] : this.chunks.join('');
  }
}

function reverseBits(code, len) {
  let out = 0;
  for (let i = 0; i < len; i++) {
    out = (out << 1) | (code & 1);
    code >>>= 1;
  }
  return out;
}

function buildHuffmanTable(lengths, count) {
  const blCount = new Uint16Array(16);
  let maxBits = 0;
  let used = 0;
  for (let i = 0; i < count; i++) {
    const len = lengths[i];
    if (len > 15) throw new Error('invalid huffman code length');
    if (len > 0) {
      blCount[len]++;
      if (len > maxBits) maxBits = len;
      used++;
    }
  }
  if (used === 0) {
    return { empty: true, maxBits: 0, fast: new Int32Array(1 << FAST_BITS), count: blCount, symbols: new Uint16Array(0) };
  }
  let left = 1;
  for (let bits = 1; bits <= maxBits; bits++) {
    left <<= 1;
    left -= blCount[bits];
    if (left < 0) throw new Error('oversubscribed huffman tree');
  }
  // Incomplete trees are only permitted when a single 1-bit symbol exists (RFC 1951 / zlib).
  if (left > 0 && !(used === 1 && maxBits === 1)) {
    throw new Error('incomplete huffman tree');
  }

  const offsets = new Uint16Array(16);
  let total = 0;
  for (let bits = 1; bits <= maxBits; bits++) {
    offsets[bits] = total;
    total += blCount[bits];
  }
  const symbols = new Uint16Array(total);
  const nextCode = new Uint16Array(16);
  let code = 0;
  for (let bits = 1; bits <= maxBits; bits++) {
    code = (code + blCount[bits - 1]) << 1;
    nextCode[bits] = code;
  }

  const fast = new Int32Array(1 << FAST_BITS);
  const pos = offsets.slice();
  for (let sym = 0; sym < count; sym++) {
    const len = lengths[sym];
    if (len === 0) continue;
    symbols[pos[len]++] = sym;
    const c = nextCode[len]++;
    if (len <= FAST_BITS) {
      const rev = reverseBits(c, len);
      const step = 1 << len;
      const entry = (sym << 4) | len;
      for (let idx = rev; idx < fast.length; idx += step) fast[idx] = entry;
    }
  }
  return { empty: false, maxBits, fast, count: blCount, symbols };
}

const FIXED_LIT_TABLE = (() => {
  const lengths = new Uint8Array(288);
  lengths.fill(8, 0, 144);
  lengths.fill(9, 144, 256);
  lengths.fill(7, 256, 280);
  lengths.fill(8, 280, 288);
  return buildHuffmanTable(lengths, 288);
})();

const FIXED_DIST_TABLE = (() => {
  const lengths = new Uint8Array(32);
  lengths.fill(5);
  return buildHuffmanTable(lengths, 32);
})();

function inflateRawStream(src, startOffset, dictionaryBytes, onChunk) {
  let pos = startOffset;
  const end = src.length;
  let bitBuf = 0;
  let bitLen = 0;

  const ensureBits = (n) => {
    while (bitLen < n) {
      if (pos >= end) throw new Error('unexpected end of deflate stream');
      bitBuf |= src[pos++] << bitLen;
      bitLen += 8;
    }
  };
  const readBits = (n) => {
    if (n === 0) return 0;
    ensureBits(n);
    const val = bitBuf & ((1 << n) - 1);
    bitBuf >>>= n;
    bitLen -= n;
    return val;
  };
  const alignByte = () => {
    const discard = bitLen & 7;
    bitBuf >>>= discard;
    bitLen -= discard;
    const extraBytes = bitLen >>> 3;
    pos -= extraBytes;
    bitBuf = 0;
    bitLen = 0;
  };
  const decodeSymbol = (table) => {
    if (table.empty) throw new Error('empty huffman table');
    while (bitLen < FAST_BITS && pos < end) {
      bitBuf |= src[pos++] << bitLen;
      bitLen += 8;
    }
    const entry = table.fast[bitBuf & FAST_MASK];
    if (entry !== 0) {
      const len = entry & 15;
      if (len <= bitLen) {
        bitBuf >>>= len;
        bitLen -= len;
        return entry >>> 4;
      }
    }
    let code = 0;
    let first = 0;
    let index = 0;
    for (let len = 1; len <= table.maxBits; len++) {
      if (bitLen === 0) {
        if (pos >= end) throw new Error('unexpected end of deflate stream');
        bitBuf = src[pos++];
        bitLen = 8;
      }
      code |= bitBuf & 1;
      bitBuf >>>= 1;
      bitLen--;
      const count = table.count[len];
      if (code - count < first) return table.symbols[index + (code - first)];
      index += count;
      first = (first + count) << 1;
      code <<= 1;
    }
    throw new Error('invalid huffman code');
  };

  const win = new Uint8Array(WINDOW_SIZE);
  let winPos = 0;
  let winFill = 0;
  if (dictionaryBytes && dictionaryBytes.length > 0) {
    const dictStart = dictionaryBytes.length > WINDOW_SIZE ? dictionaryBytes.length - WINDOW_SIZE : 0;
    const dictLen = dictionaryBytes.length - dictStart;
    win.set(dictionaryBytes.subarray(dictStart), 0);
    winPos = dictLen & WINDOW_MASK;
    winFill = dictLen;
  }

  const out = new Uint8Array(CHUNK_SIZE);
  let outLen = 0;
  const flushOut = () => {
    if (outLen > 0) {
      onChunk(out, outLen);
      outLen = 0;
    }
  };
  const emitByte = (b) => {
    win[winPos] = b;
    winPos = (winPos + 1) & WINDOW_MASK;
    if (winFill < WINDOW_SIZE) winFill++;
    out[outLen++] = b;
    if (outLen === CHUNK_SIZE) flushOut();
  };

  let bfinal = 0;
  while (bfinal === 0) {
    bfinal = readBits(1);
    const btype = readBits(2);
    if (btype === 0) {
      alignByte();
      if (pos + 4 > end) throw new Error('truncated stored block');
      const len = src[pos] | (src[pos + 1] << 8);
      const nlen = src[pos + 2] | (src[pos + 3] << 8);
      pos += 4;
      if ((len ^ 0xffff) !== nlen) throw new Error('invalid stored block length');
      if (pos + len > end) throw new Error('truncated stored block payload');
      for (let i = 0; i < len; i++) emitByte(src[pos++]);
    } else if (btype === 1 || btype === 2) {
      let litTable = FIXED_LIT_TABLE;
      let distTable = FIXED_DIST_TABLE;
      if (btype === 2) {
        const hlit = readBits(5) + 257;
        const hdist = readBits(5) + 1;
        const hclen = readBits(4) + 4;
        if (hlit > 286 || hdist > 30) throw new Error('invalid dynamic huffman header');
        const codeLens = new Uint8Array(19);
        for (let i = 0; i < hclen; i++) codeLens[CODE_LENGTH_ORDER[i]] = readBits(3);
        const codeLenTable = buildHuffmanTable(codeLens, 19);
        const totalLens = hlit + hdist;
        const allLens = new Uint8Array(totalLens);
        let idx = 0;
        while (idx < totalLens) {
          const sym = decodeSymbol(codeLenTable);
          if (sym < 16) {
            allLens[idx++] = sym;
          } else if (sym === 16) {
            if (idx === 0) throw new Error('invalid repeat code length');
            const repeat = readBits(2) + 3;
            const prev = allLens[idx - 1];
            if (idx + repeat > totalLens) throw new Error('code length repeat overflow');
            allLens.fill(prev, idx, idx + repeat);
            idx += repeat;
          } else if (sym === 17) {
            const repeat = readBits(3) + 3;
            if (idx + repeat > totalLens) throw new Error('code length zero overflow');
            idx += repeat;
          } else if (sym === 18) {
            const repeat = readBits(7) + 11;
            if (idx + repeat > totalLens) throw new Error('code length zero overflow');
            idx += repeat;
          } else {
            throw new Error('invalid code length symbol');
          }
        }
        if (allLens[256] === 0) throw new Error('missing end-of-block symbol');
        litTable = buildHuffmanTable(allLens.subarray(0, hlit), hlit);
        distTable = buildHuffmanTable(allLens.subarray(hlit), hdist);
      }

      for (;;) {
        const sym = decodeSymbol(litTable);
        if (sym < 256) {
          emitByte(sym);
        } else if (sym === 256) {
          break;
        } else {
          const lenIdx = sym - 257;
          if (lenIdx >= 29) throw new Error('invalid length symbol');
          const matchLen = LEN_BASE[lenIdx] + readBits(LEN_EXTRA[lenIdx]);
          const distSym = decodeSymbol(distTable);
          if (distSym >= 30) throw new Error('invalid distance symbol');
          const dist = DIST_BASE[distSym] + readBits(DIST_EXTRA[distSym]);
          if (dist > winFill) throw new Error('distance exceeds sliding window');
          for (let i = 0; i < matchLen; i++) {
            emitByte(win[(winPos - dist) & WINDOW_MASK]);
          }
        }
      }
    } else {
      throw new Error('invalid deflate block type');
    }
  }
  flushOut();
  alignByte();
  return pos;
}

function readUint32LE(bytes, offset) {
  return (
    bytes[offset]
    | (bytes[offset + 1] << 8)
    | (bytes[offset + 2] << 16)
    | (bytes[offset + 3] << 24)
  ) >>> 0;
}

export function gunzipBytesToText(input, maxChars = DEFAULT_MAX_CHARS) {
  const bytes = input instanceof Uint8Array ? input : new Uint8Array(input);
  if (bytes.length < 18) throw new Error('truncated gzip stream');
  if (bytes[0] !== 0x1f || bytes[1] !== 0x8b || bytes[2] !== 0x08) {
    throw new Error('invalid gzip header');
  }
  const flg = bytes[3];
  if ((flg & 0xe0) !== 0) throw new Error('unsupported gzip flags');
  let offset = 10;
  if (flg & 0x04) {
    if (offset + 2 > bytes.length) throw new Error('truncated gzip extra');
    const xlen = bytes[offset] | (bytes[offset + 1] << 8);
    offset += 2 + xlen;
  }
  if (flg & 0x08) {
    while (offset < bytes.length && bytes[offset] !== 0) offset++;
    offset++;
  }
  if (flg & 0x10) {
    while (offset < bytes.length && bytes[offset] !== 0) offset++;
    offset++;
  }
  if (flg & 0x02) offset += 2;
  if (offset > bytes.length - 8) throw new Error('truncated gzip header');

  const decoder = new BoundedUtf8Decoder(maxChars);
  let crc = 0;
  let totalOutBytes = 0;
  const trailerOffset = inflateRawStream(bytes, offset, null, (chunk, len) => {
    crc = updateCrc32(crc, chunk, len);
    totalOutBytes = (totalOutBytes + len) >>> 0;
    decoder.push(chunk, len);
  });
  if (trailerOffset + 8 > bytes.length) throw new Error('truncated gzip trailer');
  const expectedCrc = readUint32LE(bytes, trailerOffset);
  const expectedSize = readUint32LE(bytes, trailerOffset + 4);
  if (crc !== expectedCrc) throw new Error('gzip crc mismatch');
  if (totalOutBytes !== expectedSize) throw new Error('gzip size mismatch');
  return decoder.finish();
}

export function gunzipBase64(base64, maxChars = DEFAULT_MAX_CHARS) {
  return gunzipBytesToText(decodeBase64ToBytes(base64), maxChars);
}

const DICT_CACHE = new Map();
function dictionaryToBytes(dictionary) {
  if (!dictionary) return null;
  let cached = DICT_CACHE.get(dictionary);
  if (!cached) {
    cached = encodeUtf8Bytes(dictionary);
    if (DICT_CACHE.size >= 8) DICT_CACHE.delete(DICT_CACHE.keys().next().value);
    DICT_CACHE.set(dictionary, cached);
  }
  return cached;
}

export function inflateRawBase64(base64, maxChars = DEFAULT_MAX_CHARS, dictionary = '') {
  const bytes = decodeBase64ToBytes(base64);
  const decoder = new BoundedUtf8Decoder(maxChars);
  const dictBytes = dictionaryToBytes(dictionary);
  inflateRawStream(bytes, 0, dictBytes, (chunk, len) => {
    decoder.push(chunk, len);
  });
  return decoder.finish();
}

export function decodeGzipBase64Text(base64, maxChars = 8 * 1024 * 1024) {
  return gunzipBase64(base64, maxChars);
}

export function decodeUtf8Bytes(input, maxChars = 8 * 1024 * 1024) {
  const bytes = input instanceof Uint8Array ? input : new Uint8Array(input);
  const decoder = new BoundedUtf8Decoder(maxChars);
  decoder.push(bytes, bytes.length);
  return decoder.finish();
}

export const harmonyTransferCodec = {
  gunzipBase64,
  inflateRawBase64,
};
