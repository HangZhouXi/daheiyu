import { webview } from '@kit.ArkWeb';
import { router, window, promptAction } from '@kit.ArkUI';
import { common } from '@kit.AbilityKit';
import { pasteboard } from '@kit.BasicServicesKit';
import { hilog } from '@kit.PerformanceAnalysisKit';

const TAG = 'DSBrowser';
const DOMAIN = 0x0002;

/**
 * 内置网页浏览器页。
 *
 * 布局对齐主页/侧栏：整体让开状态栏，工具栏在状态栏下方，
 * 左「×」关闭、中间标题、右「分享」。
 */
@Entry
@Component
struct Browser {
  private controller: webview.WebviewController = new webview.WebviewController();

  @State targetUrl: string = '';
  @State title: string = '';
  @State progress: number = 0;
  @State loading: boolean = true;
  @State safeTop: number = 0;
  @State isDark: boolean = false;
  private fallbackDone: boolean = false;

  aboutToAppear(): void {
    const params = router.getParams() as Record<string, Object>;
    if (params !== undefined && params !== null) {
      const u = params['url'] as string;
      if (u !== undefined && u !== null) {
        this.targetUrl = u;
        this.title = this.domainOf(u);
      }
      const t = params['title'] as string;
      if (t !== undefined && t !== null && t.length > 0) {
        this.title = t;
      }
      const dark = params['dark'] as boolean;
      if (dark !== undefined && dark !== null) {
        this.isDark = dark;
      } else {
        this.isDark = this.detectDark();
      }
    }
    this.measureSafeTop();
  }

  private detectDark(): boolean {
    try {
      const ctx = getContext(this) as common.UIAbilityContext;
      return ctx.config.colorMode === 1;
    } catch (e) {
      return false;
    }
  }

  private measureSafeTop(): void {
    try {
      const win = window.getLastWindow(getContext(this));
      win.then((w: window.Window) => {
        try {
          const sys = w.getWindowAvoidArea(window.AvoidAreaType.TYPE_SYSTEM);
          this.safeTop = px2vp(sys.topRect.height);
          w.setWindowSystemBarProperties({
            statusBarColor: '#00000000',
            navigationBarColor: '#00000000',
            statusBarContentColor: this.isDark ? '#FFFFFF' : '#000000',
            navigationBarContentColor: this.isDark ? '#FFFFFF' : '#000000'
          });
        } catch (e) {
          hilog.error(DOMAIN, TAG, 'avoid area failed');
        }
      });
    } catch (e) {
      hilog.error(DOMAIN, TAG, 'getLastWindow failed');
    }
  }

  /** 从 URL 里取域名，作为没有标题时的兜底显示 */
  private domainOf(url: string): string {
    try {
      const noScheme = url.replace(/^https?:\/\//, '');
      const host = noScheme.split('/')[0];
      return host.length > 0 ? host : url;
    } catch (e) {
      return url;
    }
  }

  private bg(): string {
    return this.isDark ? '#151517' : '#FFFFFF';
  }

  private fg(): string {
    return this.isDark ? '#F9FAFB' : '#0F1115';
  }

  private sub(): string {
    return this.isDark ? '#8A8F98' : '#61666B';
  }

  /** 分享：优先系统分享面板，失败则复制链接 */
  private async share(): Promise<void> {
    const url = this.targetUrl;
    try {
      const share = await import('@hms.collaboration.systemShare');
      const utd = await import('@kit.ArkData');
      const data = new share.default.SharedData({
        utd: utd.uniformTypeDescriptor.UniformDataType.HYPERLINK,
        content: url,
        title: this.title
      });
      const controller = new share.default.ShareController(data);
      await controller.show(getContext(this) as common.UIAbilityContext, {
        previewMode: share.default.SharePreviewMode.DETAIL,
        selectionMode: share.default.SelectionMode.SINGLE
      });
    } catch (e) {
      hilog.error(DOMAIN, TAG, 'share failed, fallback to clipboard');
      try {
        const pd = pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN, url);
        await pasteboard.getSystemPasteboard().setData(pd);
        promptAction.showToast({ message: '链接已复制' });
      } catch (e2) {
        promptAction.showToast({ message: '分享失败' });
      }
    }
  }

  onBackPress(): boolean {
    try {
      if (this.controller.accessBackward()) {
        this.controller.backward();
        return true;
      }
    } catch (e) {
      hilog.error(DOMAIN, TAG, 'back failed');
    }
    router.back();
    return true;
  }

  /** GitHub 打不开时，自动切换到应用内本地副本（仅限三份法律文档） */
  private tryLocalFallback(): void {
    if (this.fallbackDone) {
      return;
    }
    const u = this.targetUrl === undefined ? '' : this.targetUrl;
    let local = '';
    if (u.indexOf('example.github.io/chatclient/terms.html') >= 0) {
      local = 'resource://rawfile/legal/terms.html';
    } else if (u.indexOf('example.github.io/chatclient/privacy.html') >= 0) {
      local = 'resource://rawfile/legal/privacy.html';
    } else if (u.indexOf('example.github.io/chatclient/compliance.html') >= 0) {
      local = 'resource://rawfile/legal/compliance.html';
    }
    if (local.length === 0) {
      return;
    }
    this.fallbackDone = true;
    hilog.info(DOMAIN, TAG, 'network failed, load local copy');
    try {
      this.controller.loadUrl(local);
      promptAction.showToast({ message: '网络不可用，已显示本地版本' });
    } catch (e) {
      hilog.error(DOMAIN, TAG, 'local fallback failed');
    }
  }
  build() {
    Column() {
      // 工具栏：× | 标题 | 分享
      Row() {
        Row() {
          Image($r(this.isDark ? 'app.media.ic_close_dark' : 'app.media.ic_close_light'))
            .width(22)
            .height(22)
        }
        .width(48)
        .height(48)
        .justifyContent(FlexAlign.Center)
        .onClick(() => {
          router.back();
        })

        Column() {
          Text(this.title.length > 0 ? this.title : this.domainOf(this.targetUrl))
            .fontSize(15)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.fg())
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .textAlign(TextAlign.Center)
            .width('100%')
          Text(this.targetUrl.startsWith('resource://') ? '' : this.domainOf(this.targetUrl))
            .fontSize(11)
            .fontColor(this.sub())
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .textAlign(TextAlign.Center)
            .width('100%')
            .margin({ top: 1 })
        }
        .layoutWeight(1)
        .padding({ left: 4, right: 4 })

        Row() {
          Image($r(this.isDark ? 'app.media.ic_share_dark' : 'app.media.ic_share_light'))
            .width(22)
            .height(22)
        }
        .width(48)
        .height(48)
        .justifyContent(FlexAlign.Center)
        .onClick(() => {
          this.share();
        })
      }
      .width('100%')
      .height(56)
      .alignItems(VerticalAlign.Center)

      // 进度条
      if (this.loading) {
        Progress({ value: this.progress, total: 100, type: ProgressType.Linear })
          .color('#3964FE')
          .width('100%')
          .height(2)
      }

      Web({ src: this.targetUrl, controller: this.controller })
        .onControllerAttached(() => {
        })
        .javaScriptAccess(true)
        .domStorageAccess(true)
        .fileAccess(true)
        .imageAccess(true)
        .mixedMode(MixedMode.Compatible)
        .zoomAccess(true)
        .databaseAccess(false)
        .geolocationAccess(false)
        .cacheMode(CacheMode.Default)
        .darkMode(WebDarkMode.Auto)
        .onProgressChange((ev: OnProgressChangeEvent) => {
          this.progress = ev.newProgress;
        })
        .onPageBegin(() => {
          this.loading = true;
        })
        .onPageEnd(() => {
          this.loading = false;
          try {
            const t = this.controller.getTitle();
            if (t !== undefined && t !== null && t.length > 0) {
              this.title = t;
            }
          } catch (e) {
            hilog.error(DOMAIN, TAG, 'getTitle failed');
          }
        })
        // 网页里再开新窗口：仍在当前浏览器里打开
        .onWindowNew((event: OnWindowNewEvent) => {
          try {
            const u = event.targetUrl;
            event.handler.setWebController(null);
            if (u !== undefined && u !== null && u.length > 0) {
              this.controller.loadUrl(u);
            }
          } catch (e) {
            hilog.error(DOMAIN, TAG, 'windowNew failed');
          }
        })
        .onErrorReceive((ev: OnErrorReceiveEvent) => {
          if (ev.error.getErrorCode() !== 0 && ev.request.isMainFrame()) {
            this.loading = false;
            this.tryLocalFallback();
          }
        })
        .onHttpErrorReceive((ev: OnHttpErrorReceiveEvent) => {
          try {
            const mainFrame = ev.request.isMainFrame();
            const code = ev.response.getResponseCode();
            if (mainFrame && code >= 400) {
              this.tryLocalFallback();
            }
          } catch (e) {
            hilog.error(DOMAIN, TAG, 'httpError failed');
          }
        })
        .width('100%')
        .layoutWeight(1)
        .backgroundColor(this.bg())
    }
    .width('100%')
    .height('100%')
    .padding({ top: this.safeTop })
    .backgroundColor(this.bg())
  }
}





