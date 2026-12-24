export function subscribeMinuteClock(listener: (now: number) => void): () => void;
export function subscribeSecondClock(listener: (now: number) => void): () => void;
export function setClockForeground(active: boolean): void;
