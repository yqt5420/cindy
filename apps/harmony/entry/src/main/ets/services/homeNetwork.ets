import { connection } from '@kit.NetworkKit';

const OFFLINE_DEBOUNCE_MS = 400;
export class HomeNetwork {
  private monitor?: connection.NetConnection;
  private registered: boolean = false;
  private revision: number = 0;
  private routeSignature: string = '';
  private offlineTimer: number = -1;
  private reportedOffline: boolean = false;

  private clearOfflineTimer(): void {
    if (this.offlineTimer !== -1) {
      clearTimeout(this.offlineTimer);
      this.offlineTimer = -1;
    }
  }

  start(report: (unavailable: boolean) => void, onRouteChange?: () => void): void {
    if (this.monitor) return;
    try {
      const monitor = connection.createNetConnection();
      this.monitor = monitor;
      const read = (): void => {
        const revision = ++this.revision;
        connection.hasDefaultNet().then(async (online: boolean) => {
          if (this.monitor !== monitor || revision !== this.revision) return;
          if (!online) {
            this.routeSignature = '';
            if (this.reportedOffline || this.offlineTimer !== -1) return;
            this.offlineTimer = setTimeout(() => {
              this.offlineTimer = -1;
              if (this.monitor !== monitor) return;
              this.reportedOffline = true;
              report(true);
            }, OFFLINE_DEBOUNCE_MS);
            return;
          }
          this.clearOfflineTimer();
          let nextSig = '';
          try {
            const handle = await connection.getDefaultNet();
            if (handle.netId > 0) {
              // On HarmonyOS, each physical network interface (Wi-Fi vs 5G vs VPN) has a
              // distinct netId. Keying on netId avoids false-positive route-change probes
              // when LinkTurbo / dual-channel flips bearer capabilities on the same socket.
              nextSig = `net:${handle.netId}`;
            } else {
              try {
                const caps = await connection.getNetCapabilities(handle);
                if (caps.bearerTypes && caps.bearerTypes.length) {
                  nextSig = `bearers:${caps.bearerTypes.slice().sort().join(',')}`;
                }
              } catch { /* Best-effort fallback when netId is unavailable. */ }
            }
          } catch { /* Fall back to online boolean when handle inspection is unavailable. */ }
          if (this.monitor !== monitor || revision !== this.revision) return;
          const switched = !!this.routeSignature && !!nextSig && this.routeSignature !== nextSig;
          if (nextSig) this.routeSignature = nextSig;
          this.reportedOffline = false;
          report(false);
          if (switched) onRouteChange?.();
        }).catch(() => {
          if (this.monitor === monitor && revision === this.revision) {
            this.clearOfflineTimer();
            this.reportedOffline = false;
            report(false);
          }
        });
      };
      monitor.register(error => {
        if (error) {
          if (this.monitor === monitor) {
            this.clearOfflineTimer();
            this.reportedOffline = false;
            report(false);
            this.monitor = undefined;
          }
          return;
        }
        if (this.monitor !== monitor) { monitor.unregister(() => {}); return; }
        this.registered = true;
        monitor.on('netAvailable', read);
        monitor.on('netLost', read);
        monitor.on('netUnavailable', read);
        monitor.on('netConnectionPropertiesChange', read);
        read();
      });
    } catch {
      this.monitor = undefined;
      this.clearOfflineTimer();
      this.reportedOffline = false;
      report(false);
    }
  }

  stop(): void {
    const monitor = this.monitor;
    this.monitor = undefined;
    this.routeSignature = '';
    this.clearOfflineTimer();
    this.reportedOffline = false;
    ++this.revision;
    if (this.registered) monitor?.unregister(() => {});
    this.registered = false;
  }
}
