export interface StartupTimingContract {
  readonly bridgeFadeMs: number;
  readonly heroBloomMs: number;
  readonly wordmarkDelayMs: number;
  readonly wordmarkInMs: number;
  readonly sloganDelayMs: number;
  readonly sloganInMs: number;
  readonly spinnerShowDelayMs: number;
  readonly minHomeDisplayMs: number;
  readonly homeHydrationGraceMs: number;
  readonly homeExitMs: number;
  readonly loginMoveDelayMs: number;
  readonly loginMoveMs: number;
  readonly loginCardDelayMs: number;
  readonly loginCardInMs: number;
  readonly loginSloganDelayMs: number;
  readonly loginSloganInMs: number;
  readonly loginOverlayFadeMs: number;
  readonly maxSplashFallbackMs: number;
}

export interface StartupEasingContract {
  readonly brandMove: readonly [number, number, number, number];
  readonly panelIn: readonly [number, number, number, number];
  readonly sloganIn: readonly [number, number, number, number];
}

export interface SplashStageBox {
  x: number;
  y: number;
  w: number;
  h: number;
}

export interface SplashStageLayout {
  scale: number;
  cindy: SplashStageBox;
  word: SplashStageBox;
  slogan: SplashStageBox;
  loginY: number;
}

export interface HomeReleaseInput {
  startedAtMs: number;
  initDoneAtMs: number;
  nowMs: number;
  hydrated: boolean;
  reducedMotion: boolean;
}

export interface LoginHandoffSchedule {
  moveDelayMs: number;
  moveMs: number;
  cardDelayMs: number;
  cardInMs: number;
  sloganDelayMs: number;
  sloganInMs: number;
  overlayFadeDelayMs: number;
  overlayFadeMs: number;
  totalMs: number;
}

export declare const STARTUP_TIMING: StartupTimingContract;
export declare const STARTUP_EASING: StartupEasingContract;
export declare function resolveSplashBrandOffset(stage: SplashStageLayout, viewportHeight: number): number;
export declare function hasHydratedHomeContent(view: object | undefined): boolean;
export declare function resolveHomeReleaseDelayMs(input: HomeReleaseInput): number;
export declare function resolveLoginHandoffSchedule(reducedMotion: boolean): LoginHandoffSchedule;
