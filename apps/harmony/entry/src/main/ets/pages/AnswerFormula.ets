import { webview } from '@kit.ArkWeb';
import { common } from '@kit.AbilityKit';
import { gunzipBytesToText } from '../services/transferCodec';

const FORMULA_ORIGIN = 'https://cindy-formula.invalid';
const FORMULA_CSP = "default-src 'none'; script-src 'unsafe-inline'; style-src 'unsafe-inline'; img-src data:; font-src data:";
const FORMULA_MAX_CHARS = 8 * 1024 * 1024;
const FORMULA_HTML_CACHE: Map<string, string> = new Map();
const FORMULA_HTML_INFLIGHT: Map<string, Promise<string>> = new Map();

export function clearFormulaHtmlCache(): void {
  FORMULA_HTML_CACHE.clear();
}

function formulaAssetBase(kind: string): string {
  return kind === 'math'
    ? 'answer-math.generated.html'
    : kind === 'drawio'
      ? 'answer-drawio.generated.html'
      : 'answer-diagram.generated.html';
}

function loadFormulaHtml(context: common.Context | undefined, gzName: string): Promise<string> {
  const cached = FORMULA_HTML_CACHE.get(gzName);
  if (cached) return Promise.resolve(cached);
  const pending = FORMULA_HTML_INFLIGHT.get(gzName);
  if (pending) return pending;
  if (!context?.resourceManager) return Promise.reject(new Error('resource manager unavailable'));
  const work = context.resourceManager.getRawFileContent(gzName).then((bytes: Uint8Array) => {
    const html = gunzipBytesToText(bytes, FORMULA_MAX_CHARS);
    FORMULA_HTML_CACHE.set(gzName, html);
    return html;
  }).finally(() => {
    FORMULA_HTML_INFLIGHT.delete(gzName);
  });
  FORMULA_HTML_INFLIGHT.set(gzName, work);
  return work;
}

@Component
export struct AnswerFormula {
  @Prop @Watch('paint') text: string = '';
  @Prop kind: string = 'math';
  @Prop @Watch('paint') ink: string = '';
  @Prop dark: boolean = false;
  @State private boxHeight: number = 56;
  private controller: webview.WebviewController = new webview.WebviewController();
  private mounted: boolean = false;
  private revision: number = 0;

  private formulaUrl(): string {
    return FORMULA_ORIGIN + '/' + formulaAssetBase(this.kind);
  }

  private interceptResponse(url: string, method: string): WebResourceResponse {
    const response = new WebResourceResponse();
    if (method.toUpperCase() !== 'GET' || url !== this.formulaUrl()) {
      response.setResponseCode(404);
      response.setReasonMessage('Not Found');
      response.setResponseMimeType('text/plain');
      response.setResponseEncoding('utf-8');
      response.setResponseData('');
      response.setResponseIsReady(true);
      return response;
    }
    response.setResponseIsReady(false);
    const gzName = formulaAssetBase(this.kind) + '.gz';
    loadFormulaHtml(this.getUIContext().getHostContext(), gzName).then((html: string) => {
      response.setResponseCode(200);
      response.setReasonMessage('OK');
      response.setResponseHeader([
        { headerKey: 'Content-Security-Policy', headerValue: FORMULA_CSP },
        { headerKey: 'Cache-Control', headerValue: 'no-store' },
        { headerKey: 'X-Content-Type-Options', headerValue: 'nosniff' },
      ]);
      response.setResponseMimeType('text/html');
      response.setResponseEncoding('utf-8');
      response.setResponseData(html);
    }).catch(() => {
      response.setResponseCode(404);
      response.setReasonMessage('Not Found');
      response.setResponseMimeType('text/plain');
      response.setResponseEncoding('utf-8');
      response.setResponseData('');
    }).finally(() => {
      response.setResponseIsReady(true);
    });
    return response;
  }

  private async paint(): Promise<void> {
    if (!this.mounted) return;
    const revision = ++this.revision;
    try {
      const js = 'void window.paint(' + JSON.stringify(this.text) + ',' + JSON.stringify(this.ink) + ',' + this.dark + ')';
      await this.controller.runJavaScript(js);
      for (const delay of [40, 160, 450, 800]) {
        await new Promise<void>((resolve) => { setTimeout(resolve, delay); });
        if (!this.mounted || revision !== this.revision) return;
        const value = Number(await this.controller.runJavaScript('document.getElementById("root").getBoundingClientRect().height'));
        if (value > 0 && Number.isFinite(value)) this.boxHeight = Math.max(32, Math.min(620, value + 4));
      }
    } catch {}
  }

  aboutToDisappear(): void { this.mounted = false; this.revision++; }

  build() {
    Web({ src: this.formulaUrl(), controller: this.controller })
      .id('answer-' + this.kind).width('100%').height(this.boxHeight).backgroundColor(Color.Transparent)
      .darkMode(WebDarkMode.Off).javaScriptAccess(true).domStorageAccess(false).databaseAccess(false)
      .geolocationAccess(false).multiWindowAccess(false).blockNetwork(true).fileAccess(false)
      .onLoadIntercept(event => {
        const url = event?.data.getRequestUrl() || '';
        return url !== this.formulaUrl();
      })
      .onInterceptRequest(event => this.interceptResponse(event?.request.getRequestUrl() || '', event?.request.getRequestMethod() || ''))
      .onPageEnd(() => { this.mounted = true; this.paint(); })
  }
}
