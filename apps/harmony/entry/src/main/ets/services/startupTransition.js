// Startup splash & handoff timing/geometry contract for HarmonyOS NEXT.
// Aligns with apps/mobile/src/components/StartupSplashOverlay.tsx and
// apps/mobile/src/auth/loginHandoff.ts while respecting reduced motion.

export const STARTUP_TIMING = Object.freeze({
  bridgeFadeMs: 200,
  heroBloomMs: 320,
  wordmarkDelayMs: 65,
  wordmarkInMs: 280,
  sloganDelayMs: 140,
  sloganInMs: 240,
  spinnerShowDelayMs: 420,
  minHomeDisplayMs: 540,
  homeHydrationGraceMs: 180,
  homeExitMs: 300,
  loginMoveDelayMs: 240,
  loginMoveMs: 560,
  loginCardDelayMs: 240,
  loginCardInMs: 420,
  loginSloganDelayMs: 320,
  loginSloganInMs: 440,
  loginOverlayFadeMs: 200,
  maxSplashFallbackMs: 2800,
});

export const STARTUP_EASING = Object.freeze({
  brandMove: Object.freeze([0.33, 0, 0.18, 1]),
  panelIn: Object.freeze([0.35, 0.1, 0.25, 1]),
  sloganIn: Object.freeze([0.55, 0.06, 0.38, 0.96]),
});

export function resolveSplashBrandOffset(stage, viewportHeight) {
  if (!stage || !(stage.scale > 0) || !(viewportHeight > 0)) return 0;
  const topVp = stage.cindy.y * stage.scale;
  const bottomVp = (stage.word.y + stage.word.h) * stage.scale;
  const clusterCenter = (topVp + bottomVp) / 2;
  const targetCenter = viewportHeight * 0.45;
  const raw = targetCenter - clusterCenter;
  const maxOffset = Math.max(0, viewportHeight - bottomVp - 48);
  return Math.max(0, Math.min(maxOffset, Math.round(raw)));
}

export function hasHydratedHomeContent(view) {
  if (!view || typeof view !== 'object') return false;
  if (Array.isArray(view.homeIndex) && view.homeIndex.length > 0) return true;
  if (Array.isArray(view.devices) && view.devices.length > 0) return true;
  if (Array.isArray(view.companions) && view.companions.length > 0) return true;
  return view.relay === 'online';
}

export function resolveHomeReleaseDelayMs(input) {
  if (!input || !(input.initDoneAtMs >= 0)) return -1;
  if (input.reducedMotion) return 0;
  const elapsedMs = Math.max(0, input.nowMs - input.startedAtMs);
  const sinceInitMs = Math.max(0, input.nowMs - input.initDoneAtMs);
  const minBeatRemain = Math.max(0, STARTUP_TIMING.minHomeDisplayMs - elapsedMs);
  const hydrationRemain = input.hydrated
    ? 0
    : Math.max(0, STARTUP_TIMING.homeHydrationGraceMs - sinceInitMs);
  return Math.max(minBeatRemain, hydrationRemain);
}

export function resolveLoginHandoffSchedule(reducedMotion) {
  if (reducedMotion) {
    return {
      moveDelayMs: 0,
      moveMs: 0,
      cardDelayMs: 0,
      cardInMs: 0,
      sloganDelayMs: 0,
      sloganInMs: 0,
      overlayFadeDelayMs: 0,
      overlayFadeMs: 0,
      totalMs: 0,
    };
  }
  const moveDelayMs = STARTUP_TIMING.loginMoveDelayMs;
  const moveMs = STARTUP_TIMING.loginMoveMs;
  const cardDelayMs = moveDelayMs + STARTUP_TIMING.loginCardDelayMs;
  const sloganDelayMs = moveDelayMs + STARTUP_TIMING.loginSloganDelayMs;
  const overlayFadeDelayMs = moveDelayMs + moveMs;
  const overlayFadeMs = STARTUP_TIMING.loginOverlayFadeMs;
  const totalMs = Math.max(
    overlayFadeDelayMs + overlayFadeMs,
    cardDelayMs + STARTUP_TIMING.loginCardInMs,
    sloganDelayMs + STARTUP_TIMING.loginSloganInMs,
  );
  return {
    moveDelayMs,
    moveMs,
    cardDelayMs,
    cardInMs: STARTUP_TIMING.loginCardInMs,
    sloganDelayMs,
    sloganInMs: STARTUP_TIMING.loginSloganInMs,
    overlayFadeDelayMs,
    overlayFadeMs,
    totalMs,
  };
}
