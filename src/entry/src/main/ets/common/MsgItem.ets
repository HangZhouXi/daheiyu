/**
 * 可观察的消息与会话模型。
 * @Observed + @ObjectLink 让流式增量只刷新单条气泡，不重建整个列表。
 */

@Observed
export class MsgItem {
  id: string = '';
  role: string = 'user';
  content: string = '';
  reasoning: string = '';
  ts: number = 0;
  streaming: boolean = false;
  error: string = '';

  static make(role: string, content: string): MsgItem {
    const m = new MsgItem();
    m.id = MsgItem.newId();
    m.role = role;
    m.content = content;
    m.ts = Date.now();
    return m;
  }

  static newId(): string {
    return Date.now().toString(36) + Math.floor(Math.random() * 1e6).toString(36);
  }
}

/** 会话（纯数据，序列化用） */
export class SessionData {
  id: string = '';
  title: string = '新对话';
  messages: MsgItem[] = [];
  updatedAt: number = 0;

  static create(): SessionData {
    const s = new SessionData();
    s.id = MsgItem.newId();
    s.title = '新对话';
    s.messages = [];
    s.updatedAt = Date.now();
    return s;
  }

  /** 用第一条用户消息自动生成标题 */
  autoTitle(): void {
    for (let i = 0; i < this.messages.length; i++) {
      const m = this.messages[i];
      if (m.role === 'user' && m.content.length > 0) {
        const t = m.content.replace(/\s+/g, ' ').trim();
        this.title = t.length > 18 ? t.substring(0, 18) + '…' : t;
        return;
      }
    }
  }
}
