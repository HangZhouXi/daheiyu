import { common, ConfigurationConstant } from '@kit.AbilityKit';
import { router, promptAction } from '@kit.ArkUI';
import { ConfigStore } from '../common/Config';
import { DeepSeekClient, StreamHandler } from '../common/DeepSeekApi';
import { MsgItem, SessionData } from '../common/MsgItem';
import { AppSettings, Models, ChatMessage, Session } from '../common/Types';
import { Theme } from '../common/Theme';
import { MessageBubble } from '../components/MessageBubble';

@Entry
@Component
struct Index {
  @State sessions: SessionData[] = [];
  @State activeIdx: number = 0;
  @State inputText: string = '';
  @State sending: boolean = false;
  @State needKey: boolean = false;
  @State keyDraft: string = '';
  @State showSider: boolean = false;
  @State isDark: boolean = false;
  @State model: string = Models.CHAT;
  @State ready: boolean = false;

  private client: DeepSeekClient = new DeepSeekClient();
  private ctx: common.UIAbilityContext | null = null;
  private scroller: Scroller = new Scroller();

  aboutToAppear(): void {
    this.boot();
  }

  onPageShow(): void {
    if (!this.ready) {
      return;
    }
    const st = ConfigStore.get();
    this.model = st.model;
    this.isDark = Index.resolveDark(st.theme);
  }

  private static resolveDark(theme: string): boolean {
    if (theme === 'dark') {
      return true;
    }
    if (theme === 'light') {
      return false;
    }
    try {
      const ctx = getContext() as common.UIAbilityContext;
      return ctx.config.colorMode === ConfigurationConstant.ColorMode.COLOR_MODE_DARK;
    } catch (e) {
      return false;
    }
  }

  private async boot(): Promise<void> {
    this.ctx = getContext(this) as common.UIAbilityContext;
    await ConfigStore.init(this.ctx);
    const st = ConfigStore.get();
    this.model = st.model;
    this.isDark = Index.resolveDark(st.theme);

    const raw = await ConfigStore.loadSessions();
    if (raw.length > 0) {
      try {
        const arr = JSON.parse(raw) as Session[];
        const list: SessionData[] = [];
        for (let i = 0; i < arr.length; i++) {
          const s = arr[i];
          const sd = new SessionData();
          sd.id = s.id;
          sd.title = s.title;
          sd.updatedAt = s.updatedAt;
          const msgs: MsgItem[] = [];
          for (let j = 0; j < s.messages.length; j++) {
            const m = s.messages[j];
            const mi = new MsgItem();
            mi.id = m.id;
            mi.role = m.role;
            mi.content = m.content;
            mi.reasoning = m.reasoning;
            mi.ts = m.ts;
            msgs.push(mi);
          }
          sd.messages = msgs;
          list.push(sd);
        }
        if (list.length > 0) {
          this.sessions = list;
        }
      } catch (e) {
        this.sessions = [];
      }
    }

    if (this.sessions.length === 0) {
      this.sessions = [SessionData.create()];
    }

    this.needKey = !ConfigStore.hasApiKey();
    this.ready = true;
  }

  private active(): SessionData {
    return this.sessions[this.activeIdx];
  }

  private async persist(): Promise<void> {
    const plain: Session[] = [];
    for (let i = 0; i < this.sessions.length; i++) {
      const sd = this.sessions[i];
      const msgs: ChatMessage[] = [];
      for (let j = 0; j < sd.messages.length; j++) {
        const m = sd.messages[j];
        const cm: ChatMessage = {
          id: m.id, role: m.role, content: m.content, reasoning: m.reasoning, ts: m.ts
        };
        msgs.push(cm);
      }
      const s: Session = { id: sd.id, title: sd.title, messages: msgs, updatedAt: sd.updatedAt };
      plain.push(s);
    }
    await ConfigStore.saveSessions(plain, this.active().id);
  }

  private scrollToBottom(): void {
    this.scroller.scrollEdge(Edge.Bottom);
  }

  private async onSend(): Promise<void> {
    const text = this.inputText.trim();
    if (text.length === 0 || this.sending) {
      return;
    }
    this.inputText = '';
    this.sending = true;

    const s = this.active();
    s.messages.push(MsgItem.make('user', text));
    s.autoTitle();
    s.updatedAt = Date.now();

    const aiMsg = MsgItem.make('assistant', '');
    aiMsg.streaming = true;
    s.messages.push(aiMsg);
    this.sessions = this.sessions.slice();
    this.scrollToBottom();

    const st = ConfigStore.get();
    const tools: string[] = [];
    if (st.webSearch) {
      tools.push('deepseek_web_search');
    }
    if (st.readUrl) {
      tools.push('deepseek_read_url');
    }
    if (tools.length > 0 && this.model !== Models.FLASH) {
      this.model = Models.FLASH;
      promptAction.showToast({ message: '联网工具仅支持 deepseek-flash，已自动切换' });
      const patch: AppSettings = {
        apiKey: st.apiKey, baseUrl: st.baseUrl, model: Models.FLASH, systemPrompt: st.systemPrompt,
        webSearch: st.webSearch, readUrl: st.readUrl, theme: st.theme
      };
      ConfigStore.save(patch);
    }

    const handler: StreamHandler = {
      onContent: (delta: string): void => {
        aiMsg.content = aiMsg.content + delta;
      },
      onReasoning: (delta: string): void => {
        aiMsg.reasoning = aiMsg.reasoning + delta;
      },
      onFinish: (full: string): void => {
        aiMsg.streaming = false;
        if (aiMsg.content.length === 0 && full.length > 0) {
          aiMsg.content = full;
        }
        this.sending = false;
        s.updatedAt = Date.now();
        this.persist();
      },
      onError: (code: number, msg: string): void => {
        aiMsg.streaming = false;
        aiMsg.error = msg;
        this.sending = false;
        this.persist();
      }
    };

    const history: ChatMessage[] = [];
    for (let i = 0; i < s.messages.length; i++) {
      const m = s.messages[i];
      if (m === aiMsg) {
        continue;
      }
      const cm: ChatMessage = {
        id: m.id, role: m.role, content: m.content, reasoning: m.reasoning, ts: m.ts
      };
      history.push(cm);
    }

    await this.client.chat(st.baseUrl, st.apiKey, this.model, history, st.systemPrompt, tools, handler);
  }

  private stopSend(): void {
    this.client.cancel();
    this.sending = false;
  }

  private async regenerate(): Promise<void> {
    if (this.sending) {
      return;
    }
    const s = this.active();
    while (s.messages.length > 0 && s.messages[s.messages.length - 1].role === 'assistant') {
      s.messages.pop();
    }
    if (s.messages.length === 0) {
      return;
    }
    const last = s.messages[s.messages.length - 1];
    if (last.role !== 'user') {
      return;
    }
    this.inputText = last.content;
    s.messages.pop();
    this.sessions = this.sessions.slice();
    await this.onSend();
  }

  private newSession(): void {
    const s = SessionData.create();
    this.sessions = this.sessions.concat([s]);
    this.activeIdx = this.sessions.length - 1;
    this.showSider = false;
    this.persist();
  }

  private deleteSession(idx: number): void {
    if (this.sessions.length <= 1) {
      promptAction.showToast({ message: '至少保留一个会话' });
      return;
    }
    const list: SessionData[] = [];
    for (let i = 0; i < this.sessions.length; i++) {
      if (i !== idx) {
        list.push(this.sessions[i]);
      }
    }
    this.sessions = list;
    if (this.activeIdx >= list.length) {
      this.activeIdx = list.length - 1;
    } else if (this.activeIdx > idx) {
      this.activeIdx = this.activeIdx - 1;
    }
    this.persist();
  }

  private async saveKey(): Promise<void> {
    const k = this.keyDraft.trim();
    if (k.length === 0) {
      promptAction.showToast({ message: '请填写 API Key' });
      return;
    }
    const st = ConfigStore.get();
    const patch: AppSettings = {
      apiKey: k, baseUrl: st.baseUrl, model: st.model, systemPrompt: st.systemPrompt,
      webSearch: st.webSearch, readUrl: st.readUrl, theme: st.theme
    };
    await ConfigStore.save(patch);
    this.needKey = false;
    promptAction.showToast({ message: '已保存，下次打开直接进对话' });
  }

  // ---------------- UI ----------------

  @Builder
  header() {
    Row() {
      Button() {
        Text('☰')
          .fontSize(18)
          .fontColor(Theme.labelPrimary(this.isDark))
      }
      .type(ButtonType.Circle)
      .backgroundColor(Color.Transparent)
      .width(36)
      .height(36)
      .onClick(() => { this.showSider = true; })

      Text(this.active().title.length > 0 ? this.active().title : '新对话')
        .fontSize(14)
        .fontWeight(FontWeight.Medium)
        .fontColor(Theme.labelPrimary(this.isDark))
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .layoutWeight(1)
        .margin({ left: 8 })

      Button() {
        Text('⚙')
          .fontSize(17)
          .fontColor(Theme.labelPrimary(this.isDark))
      }
      .type(ButtonType.Circle)
      .backgroundColor(Color.Transparent)
      .width(36)
      .height(36)
      .onClick(() => { router.pushUrl({ url: 'pages/Settings' }); })
    }
    .width('100%')
    .height(60)
    .padding({ left: 8, right: 8, top: 12 })
  }

  @Builder
  welcome() {
    Column() {
      Image($r('app.media.icon'))
        .width(72)
        .height(72)
        .borderRadius(18)
        .margin({ bottom: 20 })
      Text('有什么可以帮你的？')
        .fontSize(22)
        .fontWeight(FontWeight.Medium)
        .fontColor(Theme.labelPrimary(this.isDark))
        .margin({ bottom: 24 })
      ForEach(['帮我写一段自我介绍', '解释一下傅里叶变换', '把这段话翻译成英文'],
        (t: string) => {
          Text(t)
            .fontSize(14)
            .fontColor(Theme.labelSecondary(this.isDark))
            .padding({ left: 16, right: 16, top: 10, bottom: 10 })
            .backgroundColor(Theme.codeBg(this.isDark))
            .borderRadius(100)
            .margin({ bottom: 10 })
            .onClick(() => {
              this.inputText = t;
              this.onSend();
            })
        }, (t: string) => t)
    }
    .width('100%')
    .layoutWeight(1)
    .justifyContent(FlexAlign.Center)
    .alignItems(HorizontalAlign.Center)
    .padding(24)
  }

  @Builder
  composer() {
    Column() {
      Column() {
        TextInput({ placeholder: '给 DeepSeek 发送消息', text: this.inputText })
          .fontSize(16)
          .fontColor(Theme.labelPrimary(this.isDark))
          .placeholderColor(Theme.labelTertiary(this.isDark))
          .backgroundColor(Color.Transparent)
          .padding({ left: 16, right: 16, top: 12, bottom: 4 })
          .height(48)
          .onChange((v: string) => { this.inputText = v; })

        Row() {
          Blank()
          if (this.sending) {
            Button() {
              Text('■').fontSize(14).fontColor(Color.White)
            }
            .type(ButtonType.Circle)
            .width(34)
            .height(34)
            .backgroundColor(Theme.labelSecondary(this.isDark))
            .onClick(() => { this.stopSend(); })
          } else {
            Button() {
              Text('↑').fontSize(17).fontColor(Color.White).fontWeight(FontWeight.Bold)
            }
            .type(ButtonType.Circle)
            .width(34)
            .height(34)
            .backgroundColor(this.inputText.trim().length > 0
              ? Theme.brand(this.isDark) : '#9AA0A6')
            .enabled(this.inputText.trim().length > 0)
            .onClick(() => { this.onSend(); })
          }
        }
        .width('100%')
        .padding({ left: 10, right: 10, bottom: 10 })
      }
      .width('100%')
      .borderRadius(24)
      .border({ width: 1, color: Theme.borderL1(this.isDark) })
      .backgroundColor(Theme.inputFill(this.isDark))
      .shadow({ radius: 12, color: '#0F11150F', offsetY: 2 })

      Text('内容由 AI 生成，请仔细甄别')
        .fontSize(11)
        .fontColor(Theme.labelTertiary(this.isDark))
        .margin({ top: 8, bottom: 8 })
    }
    .width('100%')
    .padding({ left: 16, right: 16 })
    .alignItems(HorizontalAlign.Center)
  }

  @Builder
  sider() {
    Column() {
      Row() {
        Text('DeepSeek')
          .fontSize(20)
          .fontWeight(FontWeight.Bold)
          .fontColor(Theme.brand(this.isDark))
      }
      .width('100%')
      .height(48)
      .padding({ left: 4 })
      .margin({ bottom: 16 })

      Button('新对话')
        .width('100%')
        .height(40)
        .fontSize(14)
        .fontWeight(FontWeight.Medium)
        .fontColor(Theme.labelPrimary(this.isDark))
        .backgroundColor(Theme.elevated(this.isDark))
        .borderRadius(100)
        .shadow({ radius: 6, color: '#48576B1A', offsetY: 1 })
        .onClick(() => { this.newSession(); })

      List() {
        ForEach(this.sessions, (item: SessionData, idx: number) => {
          ListItem() {
            Row() {
              Text(item.title.length > 0 ? item.title : '新对话')
                .fontSize(14)
                .fontColor(Theme.labelPrimary(this.isDark))
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
                .layoutWeight(1)
              Text('✕')
                .fontSize(12)
                .fontColor(Theme.labelTertiary(this.isDark))
                .padding(6)
                .onClick(() => { this.deleteSession(idx); })
            }
            .width('100%')
            .padding({ left: 12, right: 8, top: 10, bottom: 10 })
            .borderRadius(10)
            .backgroundColor(idx === this.activeIdx ? Theme.hover(this.isDark) : Color.Transparent)
            .onClick(() => {
              this.activeIdx = idx;
              this.showSider = false;
            })
          }
        }, (item: SessionData) => item.id)
      }
      .layoutWeight(1)
      .width('100%')
      .margin({ top: 12 })
      .scrollBar(BarState.Off)
    }
    .width(261)
    .height('100%')
    .padding({ left: 12, right: 12, top: 6 })
    .backgroundColor(Theme.sidebarFill(this.isDark))
    .border({ width: { right: 1 }, color: { right: Theme.borderL1(this.isDark) } })
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  firstRun() {
    Column() {
      Image($r('app.media.icon'))
        .width(72).height(72).borderRadius(18).margin({ bottom: 20 })
      Text('DeepSeek').fontSize(26).fontWeight(FontWeight.Bold).fontColor(Theme.brand(this.isDark))
      Text('填入一次 API Key，之后自动保存，下次打开直接开始对话')
        .fontSize(13)
        .fontColor(Theme.labelSecondary(this.isDark))
        .margin({ top: 10, bottom: 24 })
        .textAlign(TextAlign.Center)

      TextInput({ placeholder: 'sk-...', text: this.keyDraft })
        .type(InputType.Password)
        .onChange((v: string) => { this.keyDraft = v; })
        .width('100%')
        .height(48)
        .fontSize(14)
        .backgroundColor(Theme.codeBg(this.isDark))
        .borderRadius(12)

      Button('保存并开始')
        .width('100%')
        .height(46)
        .margin({ top: 16 })
        .fontSize(15)
        .backgroundColor(Theme.brand(this.isDark))
        .borderRadius(23)
        .onClick(() => { this.saveKey(); })

      Text('Key 只保存在本机，不会上传到任何第三方')
        .fontSize(11)
        .fontColor(Theme.labelTertiary(this.isDark))
        .margin({ top: 12 })
    }
    .width('100%')
    .layoutWeight(1)
    .padding(32)
    .justifyContent(FlexAlign.Center)
  }

  build() {
    Stack({ alignContent: Alignment.TopStart }) {
      Column() {
        this.header()

        if (!this.ready) {
          Column() {
            LoadingProgress().width(36).height(36).color(Theme.brand(this.isDark))
          }
          .layoutWeight(1)
          .justifyContent(FlexAlign.Center)
          .width('100%')
        } else if (this.needKey) {
          this.firstRun()
        } else if (this.active().messages.length === 0) {
          this.welcome()
          this.composer()
        } else {
          List({ scroller: this.scroller }) {
            ForEach(this.active().messages, (m: MsgItem, idx: number) => {
              ListItem() {
                MessageBubble({
                  msg: m,
                  isDark: this.isDark,
                  isLast: idx === this.active().messages.length - 1 && m.role === 'assistant',
                  onRegenerate: () => { this.regenerate(); }
                })
              }
            }, (m: MsgItem) => m.id)
          }
          .layoutWeight(1)
          .width('100%')
          .scrollBar(BarState.Off)
          .padding({ top: 8 })

          this.composer()
        }
      }
      .width('100%')
      .height('100%')
      .backgroundColor(Theme.bgBase(this.isDark))

      if (this.showSider) {
        Row() {
          this.sider()
          Column()
            .layoutWeight(1)
            .height('100%')
            .backgroundColor('#00000040')
            .onClick(() => { this.showSider = false; })
        }
        .width('100%')
        .height('100%')
      }
    }
    .width('100%')
    .height('100%')
  }
}
