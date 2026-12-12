import { promptAction, router } from '@kit.ArkUI';
import { ConfigStore } from '../common/Config';
import { AppSettings, Models } from '../common/Types';

@Entry
@Component
struct Settings {
  @State apiKey: string = '';
  @State baseUrl: string = 'https://api.deepseek.com';
  @State model: string = Models.CHAT;
  @State systemPrompt: string = '';
  @State webSearch: boolean = true;
  @State readUrl: boolean = true;
  @State showKey: boolean = false;
  @State ready: boolean = false;
  @State theme: string = 'system';

  private themeName(t: string): string {
    if (t === 'dark') {
      return '深色';
    }
    if (t === 'light') {
      return '浅色';
    }
    return '跟随系统';
  }

  aboutToAppear(): void {
    const st = ConfigStore.get();
    this.apiKey = st.apiKey;
    this.baseUrl = st.baseUrl;
    this.model = st.model;
    this.systemPrompt = st.systemPrompt;
    this.webSearch = st.webSearch;
    this.readUrl = st.readUrl;
    this.theme = st.theme;
    this.ready = true;
  }

  private async save(): Promise<void> {
    const patch: AppSettings = {
      apiKey: this.apiKey.trim(),
      baseUrl: this.baseUrl.trim(),
      model: this.model,
      systemPrompt: this.systemPrompt,
      webSearch: this.webSearch,
      readUrl: this.readUrl,
      theme: this.theme
    };
    await ConfigStore.save(patch);
    promptAction.showToast({ message: '已保存' });
    router.back();
  }

  @Builder
  field(label: string, placeholder: string, value: string, onChange: (v: string) => void, isSecret: boolean) {
    Column() {
      Text(label).fontSize(13).fontColor('#8DA1B9').margin({ bottom: 6 })
      if (isSecret) {
        Row() {
          TextInput({ placeholder: placeholder, text: value })
            .type(this.showKey ? InputType.Normal : InputType.Password)
            .onChange(onChange)
            .layoutWeight(1)
            .backgroundColor('#F1F3F5')
            .borderRadius(10)
          Button(this.showKey ? '隐藏' : '显示')
            .fontSize(12)
            .height(36)
            .margin({ left: 8 })
            .backgroundColor('#EBEEF2')
            .fontColor('#3964FE')
            .onClick(() => { this.showKey = !this.showKey; })
        }
        .width('100%')
      } else {
        TextInput({ placeholder: placeholder, text: value })
          .onChange(onChange)
          .width('100%')
          .backgroundColor('#F1F3F5')
          .borderRadius(10)
      }
    }
    .alignItems(HorizontalAlign.Start)
    .width('100%')
    .margin({ bottom: 18 })
  }

  build() {
    Column() {
      Row() {
        Button('←').fontSize(18).backgroundColor(Color.Transparent).fontColor('#3964FE')
          .onClick(() => { router.back(); })
        Text('设置').fontSize(17).fontWeight(FontWeight.Medium)
        Blank()
        Button('保存').fontSize(14).backgroundColor('#3964FE')
          .onClick(() => { this.save(); })
      }
      .width('100%')
      .height(56)
      .padding({ left: 8, right: 8 })

      Scroll() {
        Column() {
          this.field('API Key', 'sk-...', this.apiKey, (v: string) => { this.apiKey = v; }, true)
          this.field('API 地址', 'https://api.deepseek.com', this.baseUrl,
            (v: string) => { this.baseUrl = v; }, false)

          Text('模型').fontSize(13).fontColor('#8DA1B9').margin({ bottom: 6 })
          Row() {
            ForEach(Models.ALL, (m: string) => {
              Text(Models.label(m))
                .fontSize(13)
                .padding({ left: 12, right: 12, top: 8, bottom: 8 })
                .margin({ right: 8 })
                .borderRadius(16)
                .fontColor(this.model === m ? Color.White : '#3964FE')
                .backgroundColor(this.model === m ? '#3964FE' : '#EBEEF2')
                .onClick(() => { this.model = m; })
            }, (m: string) => m)
          }
          .width('100%')
          .margin({ bottom: 18 })

          Text('系统提示词').fontSize(13).fontColor('#8DA1B9').margin({ bottom: 6 })
          TextArea({ placeholder: '可选，例如：回答尽量简洁', text: this.systemPrompt })
            .onChange((v: string) => { this.systemPrompt = v; })
            .width('100%')
            .height(90)
            .backgroundColor('#F1F3F5')
            .borderRadius(10)
            .margin({ bottom: 18 })

          Text('主题').fontSize(13).fontColor('#8DA1B9').margin({ bottom: 6 })
          Row() {
            ForEach(['system', 'light', 'dark'], (t: string) => {
              Text(this.themeName(t))
                .fontSize(13)
                .padding({ left: 12, right: 12, top: 8, bottom: 8 })
                .margin({ right: 8 })
                .borderRadius(16)
                .fontColor(this.theme === t ? Color.White : '#3964FE')
                .backgroundColor(this.theme === t ? '#3964FE' : '#EBEEF2')
                .onClick(() => { this.theme = t; })
            }, (t: string) => t)
          }
          .width('100%')
          .margin({ bottom: 18 })

          Row() {
            Column() {
              Text('联网搜索').fontSize(15)
              Text('deepseek_web_search（需 deepseek-flash）').fontSize(11).fontColor('#8DA1B9')
            }
            .alignItems(HorizontalAlign.Start)
            .layoutWeight(1)
            Toggle({ type: ToggleType.Switch, isOn: this.webSearch })
              .onChange((on: boolean) => { this.webSearch = on; })
          }
          .width('100%')
          .margin({ bottom: 12 })

          Row() {
            Column() {
              Text('阅读链接').fontSize(15)
              Text('deepseek_read_url（需 deepseek-flash）').fontSize(11).fontColor('#8DA1B9')
            }
            .alignItems(HorizontalAlign.Start)
            .layoutWeight(1)
            Toggle({ type: ToggleType.Switch, isOn: this.readUrl })
              .onChange((on: boolean) => { this.readUrl = on; })
          }
          .width('100%')
          .margin({ bottom: 24 })

          Text('API Key 只保存在本机的 Preferences 中，不会上传到任何第三方。')
            .fontSize(11)
            .fontColor('#8DA1B9')
            .width('100%')
        }
        .width('100%')
        .padding({ left: 16, right: 16, top: 8, bottom: 24 })
        .alignItems(HorizontalAlign.Start)
      }
      .layoutWeight(1)
      .scrollBar(BarState.Off)
    }
    .width('100%')
    .height('100%')
    .backgroundColor('#FFFFFF')
  }
}
