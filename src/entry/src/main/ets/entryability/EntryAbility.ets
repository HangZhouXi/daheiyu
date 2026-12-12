import { AbilityConstant, UIAbility, Want, ConfigurationConstant, Configuration } from '@kit.AbilityKit';
import { window } from '@kit.ArkUI';
import { hilog } from '@kit.PerformanceAnalysisKit';

const DOMAIN = 0x0000;
const TAG = 'DeepSeek';

export default class EntryAbility extends UIAbility {
  onCreate(want: Want, launchParam: AbilityConstant.LaunchParam): void {
    hilog.info(DOMAIN, TAG, 'EntryAbility onCreate');
    // 跟随系统深浅色：不设置的话应用默认是浅色，WebView 也会报 light
    try {
      const ctxMode = this.context.config.colorMode;
      const resMode = this.context.resourceManager.getConfigurationSync().colorMode;
      hilog.info(DOMAIN, TAG, 'ctxColorMode=%{public}d resColorMode=%{public}d (1=dark 0=light -1=notset)',
        ctxMode, resMode);
      this.context.getApplicationContext().setColorMode(ConfigurationConstant.ColorMode.COLOR_MODE_NOT_SET);
      const after = this.context.resourceManager.getConfigurationSync().colorMode;
      hilog.info(DOMAIN, TAG, 'afterSetColorMode=%{public}d', after);
    } catch (e) {
      hilog.error(DOMAIN, TAG, 'setColorMode failed');
    }
  }

  onDestroy(): void {
    hilog.info(DOMAIN, TAG, 'EntryAbility onDestroy');
  }

  onWindowStageCreate(windowStage: window.WindowStage): void {
    // 沉浸式全屏：内容铺到状态栏和导航条区域
    try {
      const win = windowStage.getMainWindowSync();
      win.setWindowLayoutFullScreen(true).catch((e: Object) => {
        hilog.error(DOMAIN, TAG, 'setWindowLayoutFullScreen failed');
      });
      // 系统栏透明，深色主题下图标转白，浅色主题下转黑（先按深色给一套透明配置）
      win.setWindowSystemBarProperties({
        statusBarColor: '#00000000',
        navigationBarColor: '#00000000',
        statusBarContentColor: '#FFFFFF',
        navigationBarContentColor: '#FFFFFF'
      }).catch((e: Object) => {
        hilog.error(DOMAIN, TAG, 'setWindowSystemBarProperties failed');
      });
      // 窗口底色默认黑，避免首帧白闪
      win.setWindowBackgroundColor('#000000');
    } catch (e) {
      hilog.error(DOMAIN, TAG, 'window config failed');
    }

    windowStage.loadContent('pages/WebApp', (err) => {
      if (err.code) {
        hilog.error(DOMAIN, TAG, 'loadContent failed: %{public}s', JSON.stringify(err));
        return;
      }
      hilog.info(DOMAIN, TAG, 'loadContent ok');
      try {
        const win = windowStage.getMainWindowSync();
        win.setWindowSystemBarProperties({
          statusBarColor: '#00000000',
          navigationBarColor: '#00000000',
          statusBarContentColor: '#FFFFFF',
          navigationBarContentColor: '#FFFFFF'
        });
      } catch (e) {
        hilog.error(DOMAIN, TAG, 'post-load bar config failed');
      }
    });
  }

  onConfigurationUpdate(newConfig: Configuration): void {
    try {
      const scale = newConfig.fontSizeScale;
      const percent = scale !== undefined && scale !== null ? Math.round(scale * 100) : 100;
      AppStorage.setOrCreate('fontScalePercent', Math.max(80, Math.min(200, percent)));
      hilog.info(DOMAIN, TAG, 'config fontScale -> %{public}d', percent);
    } catch (e) {
      hilog.error(DOMAIN, TAG, 'onConfigurationUpdate failed');
    }
  }

  onWindowStageDestroy(): void {
    hilog.info(DOMAIN, TAG, 'EntryAbility onWindowStageDestroy');
  }

  onForeground(): void {
  }

  onBackground(): void {
  }
}



