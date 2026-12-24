import { Row } from '../services/workspace';

function sameHistoryRow(a: Row, b: Row): boolean {
  if (a === b) return true;
  return a.id === b.id && a.depth === b.depth && a.pendingDetails === b.pendingDetails && a.detailError === b.detailError && a.startedAt === b.startedAt && (a.workLines === b.workLines || JSON.stringify(a.workLines) === JSON.stringify(b.workLines)) && a.expanded === b.expanded && a.running === b.running && a.title === b.title && a.ownBubble === b.ownBubble && a.role === b.role && a.workStep === b.workStep && a.status === b.status && a.workOutput === b.workOutput && a.repeatCount === b.repeatCount && a.messageText === b.messageText && a.detail === b.detail && a.actions === b.actions && a.createdAt === b.createdAt &&
    a.stamp === b.stamp && a.continued === b.continued && a.author === b.author && a.authorId === b.authorId && a.bot === b.bot && a.interactive === b.interactive && a.replyCount === b.replyCount &&
    (a.topicReplies === b.topicReplies || JSON.stringify(a.topicReplies) === JSON.stringify(b.topicReplies)) &&
    (a.mentions === b.mentions || JSON.stringify(a.mentions) === JSON.stringify(b.mentions)) &&
    (a.quote === b.quote || JSON.stringify(a.quote) === JSON.stringify(b.quote)) &&
    (a.taskCard === b.taskCard || JSON.stringify(a.taskCard) === JSON.stringify(b.taskCard)) && a.editPlacement === b.editPlacement && a.forkable === b.forkable && a.rewindable === b.rewindable && a.clientId === b.clientId && (a.usage === b.usage || JSON.stringify(a.usage) === JSON.stringify(b.usage)) &&
    (a.todos === b.todos || JSON.stringify(a.todos) === JSON.stringify(b.todos)) &&
    (a.questionHistory === b.questionHistory || JSON.stringify(a.questionHistory) === JSON.stringify(b.questionHistory)) &&
    (a.voiceCall === b.voiceCall || JSON.stringify(a.voiceCall) === JSON.stringify(b.voiceCall)) &&
    a.botLetter === b.botLetter && a.botLetterSender === b.botLetterSender && a.botLetterPreview === b.botLetterPreview &&
    (a.sessionOrigin === b.sessionOrigin || JSON.stringify(a.sessionOrigin) === JSON.stringify(b.sessionOrigin)) &&
    (a.replyTarget === b.replyTarget || JSON.stringify(a.replyTarget) === JSON.stringify(b.replyTarget)) &&
    (a.botStartedTasks === b.botStartedTasks || JSON.stringify(a.botStartedTasks) === JSON.stringify(b.botStartedTasks)) &&
    (a.companionTask === b.companionTask || JSON.stringify(a.companionTask) === JSON.stringify(b.companionTask)) &&
    (a.botTaskResults === b.botTaskResults || JSON.stringify(a.botTaskResults) === JSON.stringify(b.botTaskResults)) &&
    (a.sessionLinkTitles === b.sessionLinkTitles || JSON.stringify(a.sessionLinkTitles) === JSON.stringify(b.sessionLinkTitles)) &&
    (a.memoryReceipts === b.memoryReceipts || JSON.stringify(a.memoryReceipts) === JSON.stringify(b.memoryReceipts)) &&
    (a.media === b.media || JSON.stringify(a.media) === JSON.stringify(b.media));
}

export type HistoryReplaceMode = 'none' | 'in-place' | 'patch' | 'reload';

interface HistoryOverlap {
  skip: number;
  tailDrop: number;
  anchorIndex: number;
  matchedLen: number;
}

function findHistoryOverlap(previous: Row[], rows: Row[]): HistoryOverlap | undefined {
  if (previous.length === 0 || rows.length === 0) return undefined;
  const nextIndexById = new Map<string, number>();
  for (let i = 0; i < rows.length; i++) {
    if (!nextIndexById.has(rows[i].id)) nextIndexById.set(rows[i].id, i);
  }
  let best: HistoryOverlap | undefined = undefined;
  const maxTailDrop = Math.min(4, previous.length - 1);
  for (let tailDrop = 0; tailDrop <= maxTailDrop; tailDrop++) {
    const end = previous.length - tailDrop;
    for (let skip = 0; skip < end; skip++) {
      const matchedLen = end - skip;
      if (best && matchedLen <= best.matchedLen) break;
      if (matchedLen > rows.length) continue;
      const anchorIndex = nextIndexById.get(previous[skip].id);
      if (anchorIndex === undefined || anchorIndex + matchedLen > rows.length) continue;
      let sameOrder = true;
      for (let i = 1; i < matchedLen; i++) {
        if (rows[anchorIndex + i].id !== previous[skip + i].id) {
          sameOrder = false;
          break;
        }
      }
      if (sameOrder) {
        best = { skip, tailDrop, anchorIndex, matchedLen };
        if (tailDrop === 0 && skip <= 3) return best;
        break;
      }
    }
  }
  return best;
}

@Observed
export class HistoryRowEntry {
  row: Row;
  isFirst: boolean;

  constructor(row: Row, isFirst: boolean = false) {
    this.row = row;
    this.isFirst = isFirst;
  }
}

// Streaming-friendly IDataSource: mutates existing @Observed HistoryRowEntry objects
// in place when a row updates (e.g. live token stream or disclosure toggle) so LazyForEach
// preserves the mounted ListItem, MessageBody, and its inner Markdown blocks.
export class ObservableHistorySource implements IDataSource {
  private entries: HistoryRowEntry[] = [];
  private rows: Row[] = [];
  private keys: Map<string, string> = new Map();
  private epoch: number = 0;
  private listeners: Set<DataChangeListener> = new Set();

  key(entry: HistoryRowEntry): string { return this.keys.get(entry.row.id) || entry.row.id; }
  totalCount(): number { return this.entries.length; }
  getData(index: number): HistoryRowEntry { return this.entries[index]; }
  registerDataChangeListener(listener: DataChangeListener): void { this.listeners.add(listener); }
  unregisterDataChangeListener(listener: DataChangeListener): void { this.listeners.delete(listener); }

  private emit(operations: DataOperation[]): void {
    if (!operations.length) return;
    this.listeners.forEach((listener: DataChangeListener) => listener.onDatasetChange(operations));
  }

  replace(rows: Row[]): HistoryReplaceMode {
    const previous = this.rows;
    if (previous === rows) return 'none';
    // Fast path: a streaming text delta or single-row toggle updates one existing row in place
    // without touching LazyForEach keys or destroying/remounting the ListItem.
    if (previous.length === rows.length) {
      const index = rows.findIndex((row: Row, i: number) => row !== previous[i]);
      if (index < 0) return 'none';
      if (rows[index].id === previous[index].id && rows.every((row: Row, i: number) => i === index || row === previous[i])) {
        this.rows = rows;
        if (sameHistoryRow(previous[index], rows[index])) return 'none';
        this.entries[index].row = rows[index];
        return 'in-place';
      }
      if (rows.every((row: Row, i: number) => row.id === previous[i].id)) {
        let mutated = false;
        for (let i = 0; i < rows.length; i++) {
          if (!sameHistoryRow(previous[i], rows[i])) {
            this.entries[i].row = rows[i];
            mutated = true;
          }
          if (this.entries[i].isFirst !== (i === 0)) this.entries[i].isFirst = (i === 0);
        }
        this.rows = rows;
        return mutated ? 'in-place' : 'none';
      }
    }
    const prior = new Map<string, Row>();
    const priorEntries = new Map<string, HistoryRowEntry>();
    previous.forEach((row: Row, i: number) => {
      prior.set(row.id, row);
      priorEntries.set(row.id, this.entries[i]);
    });
    const previousKeys = this.keys;

    const overlap = findHistoryOverlap(previous, rows);
    if (overlap) {
      const skip = overlap.skip;
      const tailDrop = overlap.tailDrop;
      const anchorIndex = overlap.anchorIndex;
      const matchedLen = overlap.matchedLen;

      const nextKeys = new Map<string, string>();
      const nextEntries: HistoryRowEntry[] = [];
      rows.forEach((row: Row, i: number) => {
        const existing = priorEntries.get(row.id);
        if (existing) {
          const old = prior.get(row.id);
          if (!old || !sameHistoryRow(old, row)) existing.row = row;
          if (existing.isFirst !== (i === 0)) existing.isFirst = (i === 0);
          nextEntries.push(existing);
          nextKeys.set(row.id, previousKeys.get(row.id) || (this.epoch + ':' + row.id));
        } else {
          nextEntries.push(new HistoryRowEntry(row, i === 0));
          nextKeys.set(row.id, this.epoch + ':' + row.id);
        }
      });
      this.keys = nextKeys;
      this.entries = nextEntries;
      this.rows = rows;

      if (tailDrop > 0) {
        this.emit([{ type: DataOperationType.DELETE, index: previous.length - tailDrop, count: tailDrop }]);
      }
      if (skip > 0) {
        this.emit([{ type: DataOperationType.DELETE, index: 0, count: skip }]);
      }
      const tailAdded = rows.length - (anchorIndex + matchedLen);
      if (tailAdded > 0) {
        this.emit([{ type: DataOperationType.ADD, index: matchedLen, count: tailAdded }]);
      }
      if (anchorIndex > 0) {
        this.emit([{ type: DataOperationType.ADD, index: 0, count: anchorIndex }]);
      }
      return (tailDrop > 0 || skip > 0 || tailAdded > 0 || anchorIndex > 0) ? 'patch' : 'in-place';
    }

    this.epoch++;
    const freshKeys = new Map<string, string>();
    const freshEntries: HistoryRowEntry[] = rows.map((row: Row, i: number) => {
      freshKeys.set(row.id, this.epoch + ':' + row.id);
      return new HistoryRowEntry(row, i === 0);
    });
    this.keys = freshKeys;
    this.entries = freshEntries;
    this.rows = rows;
    if (previous.length === 0 && rows.length === 0) return 'none';
    this.emit([{ type: DataOperationType.RELOAD }]);
    return 'reload';
  }
}

export class HistorySource implements IDataSource {
  private rows: Row[] = [];
  private keys: Map<string, number> = new Map();
  private generation: number = 0;

  key(row: Row): string { return row.id + ':' + this.keys.get(row.id); }
  private listeners: Set<DataChangeListener> = new Set();

  totalCount(): number { return this.rows.length; }
  getData(index: number): Row { return this.rows[index]; }
  registerDataChangeListener(listener: DataChangeListener): void { this.listeners.add(listener); }
  unregisterDataChangeListener(listener: DataChangeListener): void { this.listeners.delete(listener); }

  private sameRow(a: Row, b: Row): boolean { return sameHistoryRow(a, b); }

  private emit(operations: DataOperation[]): void {
    if (!operations.length) return;
    this.listeners.forEach((listener: DataChangeListener) => listener.onDatasetChange(operations));
  }

  replace(rows: Row[]): void {
    const previous = this.rows;
    if (previous === rows) return;
    if (previous.length === rows.length) {
      const index = rows.findIndex((row: Row, i: number) => row !== previous[i]);
      if (index < 0) return;
      if (rows[index].id === previous[index].id && rows.every((row: Row, i: number) => i === index || row === previous[i])) {
        this.rows = rows;
        if (this.sameRow(previous[index], rows[index])) return;
        this.keys.set(rows[index].id, ++this.generation);
        this.emit([{ type: DataOperationType.CHANGE, index: index }]);
        return;
      }
    }
    const prior = new Map<string, Row>();
    previous.forEach((row: Row) => { prior.set(row.id, row); });
    const previousKeys = this.keys;

    const overlap = findHistoryOverlap(previous, rows);
    if (overlap) {
      const skip = overlap.skip;
      const tailDrop = overlap.tailDrop;
      const anchorIndex = overlap.anchorIndex;
      const matchedLen = overlap.matchedLen;

      const keys = new Map<string, number>();
      rows.forEach((row: Row) => {
        const old = prior.get(row.id);
        keys.set(row.id, old && this.sameRow(old, row) ? previousKeys.get(row.id)! : ++this.generation);
      });
      this.keys = keys;
      this.rows = rows;

      // Apply minimal structural operations without RELOAD so LazyForEach preserves
      // mounted rows and maintainVisibleContentPosition keeps the viewport anchored.
      if (tailDrop > 0) {
        this.emit([{ type: DataOperationType.DELETE, index: previous.length - tailDrop, count: tailDrop }]);
      }
      if (skip > 0) {
        this.emit([{ type: DataOperationType.DELETE, index: 0, count: skip }]);
      }
      const tailAdded = rows.length - (anchorIndex + matchedLen);
      if (tailAdded > 0) {
        this.emit([{ type: DataOperationType.ADD, index: matchedLen, count: tailAdded }]);
      }
      if (anchorIndex > 0) {
        this.emit([{ type: DataOperationType.ADD, index: 0, count: anchorIndex }]);
      }
      const changed: DataOperation[] = [];
      for (let i = 0; i < matchedLen; i++) {
        const row = rows[anchorIndex + i];
        if (previousKeys.get(row.id) !== keys.get(row.id)) {
          changed.push({ type: DataOperationType.CHANGE, index: anchorIndex + i });
        }
      }
      if (changed.length > 0) {
        this.emit(changed);
      }
      return;
    }

    // Fallback full reload (e.g. task switch / clear): assign fresh keys so LazyForEach
    // never collides with previously cached index keys ("Use repeat key").
    const freshKeys = new Map<string, number>();
    rows.forEach((row: Row) => { freshKeys.set(row.id, ++this.generation); });
    this.keys = freshKeys;
    this.rows = rows;
    if (previous.length === 0 && rows.length === 0) return;
    this.emit([{ type: DataOperationType.RELOAD }]);
  }
}
