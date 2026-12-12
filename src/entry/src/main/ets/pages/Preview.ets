import { webview } from '@kit.ArkWeb';
import { router } from '@kit.ArkUI';

/**
 * 文件/图片预览页。
 *
 * 网页里点开图片、PDF 时走的是"新窗口"，如果直接把地址塞进主 WebView，
 * 主对话就被顶掉，返回时只能回到新会话。
 *
 * 所以改成：新开这一个页面来显示预览，主对话保持在后台不动，
 * 返回时 router.back() 回到原来的对话和滚动位置。
 */
@Entry
@Component
struct Preview {
  private controller: webview.WebviewController = new webview.WebviewController();
  @State targetUrl: string = '';
  @State title: string = '预览';

  aboutToAppear(): void {
    const params = router.getParams() as Record<string, Object>;
    if (params !== undefined && params !== null) {
      const u = params['url'] as string;
      if (u !== undefined && u !== null) {
        this.targetUrl = u;
      }
      const t = params['title'] as string;
      if (t !== undefined && t !== null && t.length > 0) {
        this.title = t;
      }
    }
  }

  onBackPress(): boolean {
    router.back();
    return true;
  }

  build() {
    Column() {
      Row() {
        Text('←')
          .fontSize(20)
          .fontColor('#3964FE')
          .padding({ left: 16, right: 16, top: 8, bottom: 8 })
          .onClick(() => { router.back(); })
        Text(this.title)
          .fontSize(15)
          .fontWeight(FontWeight.Medium)
          .fontColor('#0F1115')
          .layoutWeight(1)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        Text('')
          .width(48)
      }
      .width('100%')
      .height(52)
      .backgroundColor('#FFFFFF')

      Web({ src: this.targetUrl, controller: this.controller })
        .javaScriptAccess(true)
        .domStorageAccess(true)
        .fileAccess(true)
        .imageAccess(true)
        .mixedMode(MixedMode.All)
        .zoomAccess(true)
        .width('100%')
        .layoutWeight(1)
    }
    .width('100%')
    .height('100%')
    .backgroundColor('#FFFFFF')
  }
}
