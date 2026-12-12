import { webview } from '@kit.ArkWeb';
import { abilityAccessCtrl, common, Permissions, ConfigurationConstant } from '@kit.AbilityKit';
import { fileIo, picker } from '@kit.CoreFileKit';
import { promptAction, router } from '@kit.ArkUI';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { util } from '@kit.ArkTS';
import { BusinessError } from '@kit.BasicServicesKit';
import { window } from '@kit.ArkUI';
import { DsBridge, OVERLAY_OBSERVER_JS, CLOSE_OVERLAY_JS, buildMediaOverlayJs, THEME_WATCHER_JS, BG_REPORTER_JS, buildImmersiveJs } from '../common/WebBridge';

const TAG = 'DSWeb';
/** 临时：启动即打开内置浏览器，用于看效果 */
const DOMAIN = 0x0001;

/**
 * 官方 chat-demo 的 Web 容器 + 原生适配。
 *
 * 布局约定（对齐官方 App）：
 *   窗口全屏、状态栏透明 -> 背景铺满
 *   内容区按"系统避让区"上下各让出一段 -> 顶栏按钮不与时间/电量重叠
 */
@Entry
@Component
struct WebApp {
  private controller: webview.WebviewController = new webview.WebviewController();
  private downloadDelegate: webview.WebDownloadDelegate = new webview.WebDownloadDelegate();
  private readonly onlineUrl: string = 'https://cdn.deepseek.com/chat-demo';
  private readonly offlineUrl: string = 'resource://rawfile/web/index.html';

  @State progress: number = 0;
  @State failed: boolean = false;
  @State offline: boolean = true;
  @State errMsg: string = '';
  @State overlayOpen: boolean = false;
  @State safeTop: number = 0;
  @State safeBottom: number = 0;
  @State isDark: boolean = false;
  @State pageBg: string = '#FFFFFF';
  @State darkBase: boolean = false;
  @State tailAngle: number = -7;
  /** 网页文字缩放百分比，跟随系统字体大小 */
  @StorageLink('fontScalePercent') textZoom: number = 100;
  private tailTimer: number = -1;

  private bridge: DsBridge = new DsBridge();

  aboutToAppear(): void {
    // 错误页那条尾巴左右摇一摇
    this.tailTimer = setInterval(() => {
      this.tailAngle = this.tailAngle === -7 ? 7 : -7;
    }, 900);
    // 权限改为按需申请：网页真正用到麦克风时再弹窗
    this.applySystemFontScale();
    this.isDark = this.detectDark();
    this.darkBase = this.isDark;
    this.measureSafeArea();
    this.paintSystemBars();
  }

  /** 给状态栏/导航条显式刷色（透明在某些版本上不生效，会露出白底） */
  /** 把 "rgb(21, 21, 23)" / "#151517" 统一转成 "#RRGGBB"（系统栏接口只认这种） */
  private toHex(color: string): string {
    const c = color.trim();
    if (c.startsWith('#')) {
      return c;
    }
    const m = c.match(/(\d+)\D+(\d+)\D+(\d+)/);
    if (m === null) {
      return '#FFFFFF';
    }
    const r = Math.min(255, parseInt(m[1], 10));
    const g = Math.min(255, parseInt(m[2], 10));
    const b = Math.min(255, parseInt(m[3], 10));
    const h = (n: number): string => {
      const s = n.toString(16);
      return s.length === 1 ? '0' + s : s;
    };
    return ('#' + h(r) + h(g) + h(b)).toUpperCase();
  }

  /** 判断颜色深浅，用来决定状态栏图标是黑还是白 */
  private isLightColor(hex: string): boolean {
    const h = hex.replace('#', '');
    if (h.length < 6) {
      return true;
    }
    const r = parseInt(h.substring(0, 2), 16);
    const g = parseInt(h.substring(2, 4), 16);
    const b = parseInt(h.substring(4, 6), 16);
    return (r * 299 + g * 587 + b * 114) / 1000 > 140;
  }

  /**
   * 底色归一：只区分"深/浅"两档，不跟着网页各面板的细微色差走。
   * 这样状态栏、内容区上下沿永远是同一个底色，侧边栏/设置面板也不会露馅。
   */
  private baseBg(): string {
    return this.darkBase ? '#151517' : '#FFFFFF';
  }

  private computeDark(color: string): boolean {
    const hex = this.toHex(color);
    const h = hex.replace('#', '');
    if (h.length < 6) {
      return this.darkBase;
    }
    const r = parseInt(h.substring(0, 2), 16);
    const g = parseInt(h.substring(2, 4), 16);
    const b = parseInt(h.substring(4, 6), 16);
    return (r * 299 + g * 587 + b * 114) / 1000 < 140;
  }

  private paintSystemBars(): void {
    const bg = '#00000000';
    const fg = this.darkBase ? '#FFFFFF' : '#000000';
    try {
      const win = window.getLastWindow(getContext(this));
      win.then((w: window.Window) => {
        w.setWindowLayoutFullScreen(true).catch((e: Object) => {
          hilog.error(DOMAIN, TAG, 'fullscreen rejected');
        });
        w.setWindowBackgroundColor(bg);
        w.setWindowSystemBarProperties({
          statusBarColor: bg,
          navigationBarColor: bg,
          statusBarContentColor: fg,
          navigationBarContentColor: fg
        }).then(() => {
          hilog.info(DOMAIN, TAG, 'bars ok base=%{public}s', bg);
        }).catch((e: Object) => {
          hilog.error(DOMAIN, TAG, 'bars rejected');
        });
      }).catch((e: Object) => {
        hilog.error(DOMAIN, TAG, 'getLastWindow rejected');
      });
    } catch (e) {
      hilog.error(DOMAIN, TAG, 'paintSystemBars threw');
    }
  }

  aboutToDisappear(): void {
    if (this.tailTimer !== -1) {
      clearInterval(this.tailTimer);
      this.tailTimer = -1;
    }
  }

  /** 把网页传来的 base64 落盘：走系统保存框，原生写字节（绕开 WebView 下载） */
  private async saveBase64File(b64: string, name: string): Promise<void> {
    try {
      const savePicker = new picker.DocumentViewPicker(getContext(this));
      const opts = new picker.DocumentSaveOptions();
      const fileName = name.length > 0 ? name : ("export-" + Date.now().toString() + ".zip");
      opts.newFileNames = [fileName];
      const uris = await savePicker.save(opts);
      if (uris === undefined || uris === null || uris.length === 0) {
        return;
      }
      // 原生侧兜底校验：只接受 .zip，且 base64 长度不超过 45MB（约 32MB 原文件）
      if (!fileName.toLowerCase().endsWith(".zip")) {
        promptAction.showToast({ message: "仅支持导出 ZIP 文件" });
        return;
      }
      if (b64.length > 45 * 1024 * 1024) {
        promptAction.showToast({ message: "文件过大，暂不支持导出" });
        return;
      }

      const helper: util.Base64Helper = new util.Base64Helper();
      const bytes: Uint8Array = helper.decodeSync(b64);
      const file: fileIo.File = fileIo.openSync(uris[0],
        fileIo.OpenMode.READ_WRITE | fileIo.OpenMode.CREATE | fileIo.OpenMode.TRUNC);
      fileIo.writeSync(file.fd, bytes.buffer);
      fileIo.closeSync(file);
      hilog.info(DOMAIN, TAG, "saved %{public}d bytes", bytes.length);
      promptAction.showToast({ message: "已导出：" + fileName });
    } catch (e) {
      hilog.error(DOMAIN, TAG, "saveBase64File failed");
      promptAction.showToast({ message: "导出失败，请重试" });
    }
  }

  /** 读系统字体大小档位（1.0 / 1.15 / 1.3 …），换算成百分比 */
  private applySystemFontScale(): void {
    try {
      const ctx = getContext(this) as common.UIAbilityContext;
      const scale = ctx.config.fontSizeScale;
      const percent = scale !== undefined && scale !== null ? Math.round(scale * 100) : 100;
      this.textZoom = Math.max(80, Math.min(200, percent));
      hilog.info(DOMAIN, TAG, 'fontScale=%{public}d', this.textZoom);
    } catch (e) {
      hilog.error(DOMAIN, TAG, 'fontScale failed');
    }
  }

  private detectDark(): boolean {
    try {
      const ctx = getContext(this) as common.UIAbilityContext;
      return ctx.config.colorMode === ConfigurationConstant.ColorMode.COLOR_MODE_DARK;
    } catch (e) {
      return false;
    }
  }

  /** 读取系统避让区高度（px → vp），用来给内容让位 */
  private measureSafeArea(): void {
    try {
      const win = window.getLastWindow(getContext(this));
      win.then((w: window.Window) => {
        try {
          const sys = w.getWindowAvoidArea(window.AvoidAreaType.TYPE_SYSTEM);
          const nav = w.getWindowAvoidArea(window.AvoidAreaType.TYPE_NAVIGATION_INDICATOR);
          this.safeTop = px2vp(sys.topRect.height);
          this.safeBottom = px2vp(nav.bottomRect.height);
          hilog.info(DOMAIN, TAG, 'safeTopPx=%{public}d safeTopVp=%{public}d navPx=%{public}d',
            sys.topRect.height, this.safeTop, nav.bottomRect.height);
        } catch (e) {
          hilog.error(DOMAIN, TAG, 'getWindowAvoidArea failed');
        }
      });
    } catch (e) {
      hilog.error(DOMAIN, TAG, 'getLastWindow failed');
    }
  }

  /** 只在网页真正要麦克风时申请；已授权则直接返回 true */
  private async ensureMicPermission(): Promise<boolean> {
    const ctx = getContext(this) as common.UIAbilityContext;
    const atManager = abilityAccessCtrl.createAtManager();
    const perms: Permissions[] = ['ohos.permission.MICROPHONE'];
    try {
      const res = await atManager.requestPermissionsFromUser(ctx, perms);
      return res.authResults.length > 0 && res.authResults[0] === 0;
    } catch (e) {
      hilog.error(DOMAIN, TAG, 'requestPermissions failed');
      return false;
    }
  }

  private setupDownload(): void {
    this.controller.setDownloadDelegate(this.downloadDelegate);

    this.downloadDelegate.onBeforeDownload((item: webview.WebDownloadItem) => {
      const name = item.getSuggestedFileName();
      hilog.info(DOMAIN, TAG, 'download start: %{public}s url=%{public}s mime=%{public}s',
        name, item.getUrl(), item.getMimeType());
      this.pickAndStart(item, name);
    });

    this.downloadDelegate.onDownloadUpdated((item: webview.WebDownloadItem) => {
      const state: webview.WebDownloadState = item.getState();
      if (state === webview.WebDownloadState.COMPLETED) {
        promptAction.showToast({ message: '下载完成：' + item.getSuggestedFileName() });
      } else if (state === webview.WebDownloadState.INTERRUPTED) {
        promptAction.showToast({ message: '下载中断' });
      }
    });
  }

  private async pickAndStart(item: webview.WebDownloadItem, name: string): Promise<void> {
    const fileName = name.length > 0 ? name : ('deepseek-export-' + Date.now().toString() + '.zip');
    try {
      const savePicker = new picker.DocumentViewPicker(getContext(this));
      const opts = new picker.DocumentSaveOptions();
      opts.newFileNames = [fileName];
      const uris = await savePicker.save(opts);
      if (uris !== undefined && uris.length > 0) {
        item.start(uris[0]);
        return;
      }
      item.cancel();
    } catch (e) {
      try {
        const ctx = getContext(this) as common.UIAbilityContext;
        const path = ctx.filesDir + '/' + fileName;
        item.start(path);
        promptAction.showToast({ message: '已保存到应用目录：' + path });
      } catch (e2) {
        item.cancel();
        promptAction.showToast({ message: '下载失败' });
      }
    }
  }

  onBackPress(): boolean {
    if (this.overlayOpen) {
      try {
        this.controller.runJavaScript(CLOSE_OVERLAY_JS);
      } catch (e) {
        hilog.error(DOMAIN, TAG, 'close overlay failed');
      }
      return true;
    }
    return false;
  }

  private url(): string {
    return this.offline ? this.offlineUrl : this.onlineUrl;
  }

  build() {
    Stack({ alignContent: Alignment.TopStart }) {
      Column() {
        Web({ src: this.url(), controller: this.controller })
          .onControllerAttached(() => {
            this.setupDownload();
            this.bridge.onOverlayChanged = (open: boolean) => {
              this.overlayOpen = open;
            };
            this.bridge.onThemeChanged = (dark: boolean) => {
              this.isDark = dark;
              this.paintSystemBars();
            };
            this.bridge.onExitApp = () => {
              const ctx = getContext(this) as common.UIAbilityContext;
              ctx.terminateSelf();
            };
            this.bridge.onSaveFile = (b64: string, name: string) => {
              this.saveBase64File(b64, name);
            };
            this.bridge.onBgChanged = (color: string) => {
              this.pageBg = color;
              const d = this.computeDark(color);
              if (d !== this.darkBase) {
                this.darkBase = d;
                this.paintSystemBars();
              }
            };
            try {
              this.controller.registerJavaScriptProxy(this.bridge, 'dsbridge', ['report', 'reportTheme', 'reportBg', 'saveFile', 'exitApp']);
              this.controller.refresh();
            } catch (e) {
              hilog.error(DOMAIN, TAG, 'register proxy failed');
            }
          })
          .javaScriptAccess(true)
          .domStorageAccess(true)
          .fileAccess(true)
          .imageAccess(true)
          .onlineImageAccess(true)
          .mixedMode(MixedMode.Compatible)
          .mediaPlayGestureAccess(true)
          .zoomAccess(false)
          .databaseAccess(true)
          .geolocationAccess(false)
          .cacheMode(CacheMode.Default)
          .darkMode(WebDarkMode.Auto)
          .forceDarkAccess(false)
          .textZoomRatio(this.textZoom)
          .textAutosizing(true)
          .onPermissionRequest((event: OnPermissionRequestEvent) => {
            // 用户点语音时才申请系统权限；同意后长期有效
            const resources = event.request.getAccessibleResource();
            this.ensureMicPermission().then((ok: boolean) => {
              try {
                if (ok) {
                  event.request.grant(resources);
                } else {
                  event.request.deny();
                }
              } catch (e) {
                hilog.error(DOMAIN, TAG, 'grant failed');
              }
            });
          })
          .onLoadIntercept((event: OnLoadInterceptEvent) => {
            const u = event.data.getRequestUrl();
            // 应用内法律文档：交给内置浏览器页打开
            if (u.startsWith('resource://rawfile/legal')) {
              try {
                router.pushUrl({ url: 'pages/Browser', params: { url: u, title: '条款', dark: this.darkBase } });
              } catch (e) {
                hilog.error(DOMAIN, TAG, 'push legal failed');
              }
              return true;
            }
            // 外部网页：交给内置浏览器页，别把对话页面替换掉
            if (u.startsWith('http://') || u.startsWith('https://')) {
              hilog.info(DOMAIN, TAG, 'open in browser %{public}s', u.substring(0, 32));
              try {
                router.pushUrl({ url: 'pages/Browser', params: { url: u, dark: this.darkBase } });
              } catch (e) {
                hilog.error(DOMAIN, TAG, 'push browser failed');
              }
              return true;
            }
            if (u.startsWith('blob:') || u.startsWith('data:')) {
              hilog.info(DOMAIN, TAG, 'intercept media %{public}s', u.substring(0, 24));
              try {
                this.controller.runJavaScript(buildMediaOverlayJs(u));
              } catch (e) {
                hilog.error(DOMAIN, TAG, 'overlay failed');
              }
              return true;
            }
            return false;
          })
          .onWindowNew((event: OnWindowNewEvent) => {
            try {
              const u = event.targetUrl;
              event.handler.setWebController(null);
              if (u !== undefined && u !== null && u.length > 0) {
                if (u.startsWith('http://') || u.startsWith('https://')) {
                  router.pushUrl({ url: 'pages/Browser', params: { url: u, dark: this.darkBase } });
                } else {
                  router.pushUrl({ url: 'pages/Preview', params: { url: u, title: '预览' } });
                }
              }
            } catch (e) {
              hilog.error(DOMAIN, TAG, 'windowNew failed');
            }
          })
          .onProgressChange((ev: OnProgressChangeEvent) => {
            this.progress = ev.newProgress;
          })
          .onPageEnd(() => {
            try {
              this.controller.runJavaScript(OVERLAY_OBSERVER_JS);
              this.controller.runJavaScript(THEME_WATCHER_JS);
              this.controller.runJavaScript(buildImmersiveJs(this.safeTop, this.safeBottom));
              // 周期性上报底色：用户在网页里切深浅色时，系统栏跟着变
              this.controller.runJavaScript(BG_REPORTER_JS);
              // 首屏再取一次底色，保证系统栏立刻正确
              const bgProbe = "var r=document.getElementById('root');var el=r?r.firstElementChild:document.body;var c=el?getComputedStyle(el).backgroundColor:'';if(!c||c==='rgba(0, 0, 0, 0)'){c=document.body?getComputedStyle(document.body).backgroundColor:'#FFFFFF';}c";
              this.controller.runJavaScript(bgProbe, (err: BusinessError, res: string) => {
                if (!err && res !== undefined && res !== null && res.length > 0) {
                  this.pageBg = res;
                  this.paintSystemBars();
                }
              });
            } catch (e) {
              hilog.error(DOMAIN, TAG, 'inject observer failed');
            }
          })
          .onErrorReceive((ev: OnErrorReceiveEvent) => {
            const code = ev.error.getErrorCode();
            if (code === 0) {
              return;
            }
            const mainFrame = ev.request.isMainFrame();
            const u = ev.request.getRequestUrl();
            hilog.info(DOMAIN, TAG, 'onErrorReceive code=%{public}d main=%{public}s',
              code, mainFrame ? 'Y' : 'N');
            if (mainFrame && !u.startsWith('blob:') && !u.startsWith('data:')) {
              this.errMsg = 'code ' + code.toString() + '：' + ev.error.getErrorInfo();
              this.failed = true;
            }
          })
          .width('100%')
          .height('100%')
      }
      .width('100%')
      .height('100%')
      // 关键：内容整体下移状态栏高度、上移导航条高度，背景仍然铺满
      .padding({ top: 0, bottom: 0 })
      .backgroundColor(this.baseBg())

      if (this.progress < 100 && !this.failed) {
        Progress({ value: this.progress, total: 100, type: ProgressType.Linear })
          .color('#3964FE')
          .width('100%')
          .height(2)
      }

      if (this.failed) {
        Column() {
          // 蓝尾巴摇摆动画（官方 APNG 染色版 = 满帧动画；外层再加轻微摇晃，确保"一摇一摇"）
          Image($r('app.media.tail_running'))
            .width(84)
            .height(84)
            .objectFit(ImageFit.Contain)
            .rotate({ angle: this.tailAngle })
            .animation({ duration: 900, curve: Curve.EaseInOut })

          Text('出了点小问题')
            .fontSize(18)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.isDark ? '#F9FAFB' : '#0F1115')
            .margin({ top: 24 })

          Text('ChatClient还在打磨中，偶尔出点小岔子很正常。' +
            '\n先点下面的按钮重试；还是不行就退出去重开一次。')
            .fontSize(14)
            .lineHeight(22)
            .fontColor(this.isDark ? 'rgba(249,250,251,0.62)' : '#61666B')
            .textAlign(TextAlign.Center)
            .padding({ left: 40, right: 40 })
            .margin({ top: 10 })

          Button('重试')
            .width(160)
            .height(44)
            .margin({ top: 28 })
            .backgroundColor('#3964FE')
            .fontColor('#FFFFFF')
            .fontSize(16)
            .onClick(() => {
              this.failed = false;
              this.controller.loadUrl(this.url());
            })
        }
        .width('100%').height('100%')
        .justifyContent(FlexAlign.Center)
        .backgroundColor(this.isDark ? '#000000' : '#FFFFFF')
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.isDark ? '#000000' : '#FFFFFF')
  }
}
















































