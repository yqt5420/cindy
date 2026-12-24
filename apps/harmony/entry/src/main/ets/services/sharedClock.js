// Shared foreground-aware wall clocks for MessageFooter (minute resolution) and
// WorkElapsed (second resolution). Consolidating per-row intervals into a single
// timer per cadence avoids staggered JS wakeups and pauses cleanly in background.

const minuteListeners = new Set();
const secondListeners = new Set();
let minuteTimer = -1;
let secondTimer = -1;
let appForeground = true;

function notifyAll(listeners, now) {
  if (!listeners.size) return;
  for (const listener of [...listeners]) {
    try { listener(now); } catch { /* Isolate subscriber errors. */ }
  }
}

function stopMinuteTimer() {
  if (minuteTimer !== -1) {
    clearInterval(minuteTimer);
    minuteTimer = -1;
  }
}

function stopSecondTimer() {
  if (secondTimer !== -1) {
    clearInterval(secondTimer);
    secondTimer = -1;
  }
}

function syncMinuteTimer() {
  if (!appForeground || !minuteListeners.size) {
    stopMinuteTimer();
    return;
  }
  if (minuteTimer === -1) {
    minuteTimer = setInterval(() => notifyAll(minuteListeners, Date.now()), 60000);
  }
}

function syncSecondTimer() {
  if (!appForeground || !secondListeners.size) {
    stopSecondTimer();
    return;
  }
  if (secondTimer === -1) {
    secondTimer = setInterval(() => notifyAll(secondListeners, Date.now()), 1000);
  }
}

export function subscribeMinuteClock(listener) {
  if (typeof listener !== 'function') return () => {};
  minuteListeners.add(listener);
  syncMinuteTimer();
  let active = true;
  return () => {
    if (!active) return;
    active = false;
    minuteListeners.delete(listener);
    syncMinuteTimer();
  };
}

export function subscribeSecondClock(listener) {
  if (typeof listener !== 'function') return () => {};
  secondListeners.add(listener);
  syncSecondTimer();
  let active = true;
  return () => {
    if (!active) return;
    active = false;
    secondListeners.delete(listener);
    syncSecondTimer();
  };
}

export function setClockForeground(active) {
  const next = !!active;
  if (appForeground === next) return;
  appForeground = next;
  if (!appForeground) {
    stopMinuteTimer();
    stopSecondTimer();
    return;
  }
  const now = Date.now();
  notifyAll(minuteListeners, now);
  notifyAll(secondListeners, now);
  syncMinuteTimer();
  syncSecondTimer();
}

export function sharedClockStats() {
  return {
    foreground: appForeground,
    minuteListeners: minuteListeners.size,
    secondListeners: secondListeners.size,
    minuteTimerActive: minuteTimer !== -1,
    secondTimerActive: secondTimer !== -1,
  };
}
