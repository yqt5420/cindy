import { accessibility } from '@kit.AccessibilityKit';
import { curves } from '@kit.ArkUI';
import { deviceInfo } from '@kit.BasicServicesKit';
import { vibrator } from '@kit.SensorServiceKit';

// Align with official apps/mobile/src/theme/tokens.ts & DESIGN.md §14.4
export const MOTION_FAST_MS: number = 150;
export const MOTION_BASE_MS: number = 200;
export const MOTION_DISCLOSURE_MS: number = 225;

export const EASE_OUT: ICurve = curves.cubicBezierCurve(0.16, 1, 0.3, 1);
export const EASE_IN: ICurve = curves.cubicBezierCurve(0.4, 0, 1, 1);
export const EASE_MOVE: ICurve = curves.cubicBezierCurve(0.4, 0, 0.2, 1);

export const HIGH_REFRESH_RATE: ExpectedFrameRateRange = {
  expected: 120,
  min: 60,
  max: 120
};

let cachedReduced: boolean | undefined = undefined;
const REDUCED_PARAM: AnimateParam = { duration: 0 };
const FLOATING_ACTIVE: TransitionEffect = TransitionEffect.asymmetric(
  TransitionEffect.OPACITY.combine(TransitionEffect.scale({ x: 0.9, y: 0.9 }))
    .animation({ duration: MOTION_FAST_MS, curve: EASE_OUT, expectedFrameRateRange: HIGH_REFRESH_RATE }),
  TransitionEffect.OPACITY.combine(TransitionEffect.scale({ x: 0.9, y: 0.9 }))
    .animation({ duration: MOTION_FAST_MS, curve: EASE_IN, expectedFrameRateRange: HIGH_REFRESH_RATE })
);
const DISCLOSURE_ACTIVE: TransitionEffect = TransitionEffect.asymmetric(
  TransitionEffect.OPACITY.combine(TransitionEffect.translate({ y: -6 }))
    .animation({ duration: MOTION_BASE_MS, curve: EASE_OUT, expectedFrameRateRange: HIGH_REFRESH_RATE }),
  TransitionEffect.OPACITY
    .animation({ duration: MOTION_FAST_MS, curve: EASE_IN, expectedFrameRateRange: HIGH_REFRESH_RATE })
);
const TOP_BAR_ACTIVE: TransitionEffect = TransitionEffect.asymmetric(
  TransitionEffect.OPACITY.combine(TransitionEffect.translate({ y: -10 }))
    .animation({ duration: MOTION_FAST_MS, curve: EASE_OUT, expectedFrameRateRange: HIGH_REFRESH_RATE }),
  TransitionEffect.OPACITY.combine(TransitionEffect.translate({ y: -6 }))
    .animation({ duration: MOTION_FAST_MS, curve: EASE_IN, expectedFrameRateRange: HIGH_REFRESH_RATE })
);
const BADGE_SWAP_ACTIVE: TransitionEffect = TransitionEffect.asymmetric(
  TransitionEffect.OPACITY.combine(TransitionEffect.scale({ x: 0.78, y: 0.78 }))
    .animation({ duration: MOTION_FAST_MS, curve: EASE_OUT, expectedFrameRateRange: HIGH_REFRESH_RATE }),
  TransitionEffect.OPACITY.combine(TransitionEffect.scale({ x: 0.78, y: 0.78 }))
    .animation({ duration: MOTION_FAST_MS, curve: EASE_IN, expectedFrameRateRange: HIGH_REFRESH_RATE })
);
const FAST_MOVE_PARAM: AnimateParam = {
  duration: MOTION_FAST_MS,
  curve: EASE_MOVE,
  expectedFrameRateRange: HIGH_REFRESH_RATE
};
const FAST_OUT_PARAM: AnimateParam = {
  duration: MOTION_FAST_MS,
  curve: EASE_OUT,
  expectedFrameRateRange: HIGH_REFRESH_RATE
};
let lastHapticAt: number = 0;

function fireSoftHaptic(intensity: number): void {
  const now = Date.now();
  if (now - lastHapticAt < 35) return;
  lastHapticAt = now;
  try {
    vibrator.startVibration(
      { type: 'preset', effectId: vibrator.HapticFeedback.EFFECT_SOFT, count: 1, intensity },
      { usage: 'touch' }
    ).catch(() => {});
  } catch {
    // Device or emulator without vibrator support silently ignores haptics.
  }
}

export function hapticTick(): void {
  fireSoftHaptic(45);
}

export function hapticLight(): void {
  fireSoftHaptic(65);
}

export function refreshMotionReduced(): boolean {
  try {
    cachedReduced = deviceInfo.sdkApiVersion >= 23 && accessibility.isAnimationReduceEnabledSync();
  } catch {
    cachedReduced = false;
  }
  try {
    AppStorage.setOrCreate('reducedMotion', cachedReduced);
  } catch {}
  return cachedReduced;
}

export function isMotionReduced(): boolean {
  if (cachedReduced === undefined) {
    return refreshMotionReduced();
  }
  return cachedReduced;
}

// Critically damped spring (zeta = 49 / (2 * sqrt(600)) = 1.0002, zero overshoot).
// Settles in ~340ms from tap and ~230ms from flick (vs 568ms at stiffness=320 on ArkUI).
export function drawerSpringCurve(normalizedVelocity: number): ICurve {
  return curves.interpolatingSpring(normalizedVelocity, 1, 600, 49);
}

export function motionParam(duration: number, curve: ICurve = EASE_OUT): AnimateParam {
  if (isMotionReduced()) {
    return REDUCED_PARAM;
  }
  if (duration === MOTION_FAST_MS && curve === EASE_MOVE) {
    return FAST_MOVE_PARAM;
  }
  if (duration === MOTION_FAST_MS && curve === EASE_OUT) {
    return FAST_OUT_PARAM;
  }
  return { duration, curve, expectedFrameRateRange: HIGH_REFRESH_RATE };
}

export function animateMotion(ui: UIContext, duration: number, action: () => void, curve: ICurve = EASE_OUT): void {
  if (isMotionReduced()) {
    action();
    return;
  }
  ui.animateTo({ duration, curve, expectedFrameRateRange: HIGH_REFRESH_RATE }, action);
}

export function floatingButtonTransition(): TransitionEffect {
  return isMotionReduced() ? TransitionEffect.IDENTITY : FLOATING_ACTIVE;
}

export function disclosureTransition(duration: number = MOTION_BASE_MS): TransitionEffect {
  if (isMotionReduced()) return TransitionEffect.IDENTITY;
  if (duration === MOTION_BASE_MS) return DISCLOSURE_ACTIVE;
  return TransitionEffect.asymmetric(
    TransitionEffect.OPACITY.combine(TransitionEffect.translate({ y: -6 }))
      .animation({ duration, curve: EASE_OUT, expectedFrameRateRange: HIGH_REFRESH_RATE }),
    TransitionEffect.OPACITY
      .animation({ duration: Math.min(MOTION_FAST_MS, duration), curve: EASE_IN, expectedFrameRateRange: HIGH_REFRESH_RATE })
  );
}

export function topBarTransition(): TransitionEffect {
  return isMotionReduced() ? TransitionEffect.IDENTITY : TOP_BAR_ACTIVE;
}

export function badgeSwapTransition(): TransitionEffect {
  return isMotionReduced() ? TransitionEffect.IDENTITY : BADGE_SWAP_ACTIVE;
}
