import { http } from '@kit.NetworkKit';
import { util } from '@kit.ArkTS';
import { ChatMessage } from './Types';
import { SseEvent, SseParser } from './SseParser';

/** 请求体里的工具声明 */
interface ToolDecl {
  type: string;
  name: string;
}

interface ChatRequestBody {
  model: string;
  messages: WireMessage[];
  stream: boolean;
  temperature?: number;
  tools?: ToolDecl[];
}

interface WireMessage {
  role: string;
  content: string;
}

/** 流式增量回调 */
export interface StreamHandler {
  onContent: (delta: string) => void;
  onReasoning: (delta: string) => void;
  onFinish: (full: string) => void;
  onError: (code: number, msg: string) => void;
}

/**
 * DeepSeek Chat Completions 客户端（流式）。
 *
 * 协议：OpenAI 兼容，POST {base}/chat/completions，stream=true 返回 SSE。
 */
export class DeepSeekClient {
  private request: http.HttpRequest | null = null;
  private canceled: boolean = false;

  cancel(): void {
    this.canceled = true;
    if (this.request !== null) {
      try {
        this.request.destroy();
      } catch (e) {
        // 忽略销毁异常
      }
      this.request = null;
    }
  }

  async chat(
    baseUrl: string,
    apiKey: string,
    model: string,
    history: ChatMessage[],
    systemPrompt: string,
    tools: string[],
    handler: StreamHandler
  ): Promise<void> {
    this.canceled = false;

    const wire: WireMessage[] = [];
    if (systemPrompt.length > 0) {
      const sys: WireMessage = { role: 'system', content: systemPrompt };
      wire.push(sys);
    }
    for (let i = 0; i < history.length; i++) {
      const m = history[i];
      if (m.role === 'system') {
        continue;
      }
      const w: WireMessage = { role: m.role, content: m.content };
      wire.push(w);
    }

    const body: ChatRequestBody = {
      model: model,
      messages: wire,
      stream: true
    };
    if (tools.length > 0) {
      const decls: ToolDecl[] = [];
      for (let i = 0; i < tools.length; i++) {
        const t: ToolDecl = { type: tools[i], name: tools[i] };
        decls.push(t);
      }
      body.tools = decls;
    }

    const url = DeepSeekClient.normalizeBase(baseUrl) + '/chat/completions';
    const req = http.createHttp();
    this.request = req;

    const parser = new SseParser();
    const decoder = util.TextDecoder.create('utf-8');

    let full = '';
    let reasoning = '';
    let finished = false;
    let raw = '';

    const consume = (events: SseEvent[]): void => {
      for (let i = 0; i < events.length; i++) {
        const ev = events[i];
        if (ev.content.length > 0) {
          full += ev.content;
          handler.onContent(ev.content);
        }
        if (ev.reasoning.length > 0) {
          reasoning += ev.reasoning;
          handler.onReasoning(ev.reasoning);
        }
      }
    };

    req.on('dataReceive', (data: ArrayBuffer) => {
      if (this.canceled) {
        return;
      }
      const chunk = decoder.decodeToString(new Uint8Array(data), { stream: true });
      if (raw.length < 8192) {
        raw += chunk;
      }
      consume(parser.feed(chunk));
    });

    req.on('dataEnd', () => {
      if (finished) {
        return;
      }
      finished = true;
      this.request = null;
      consume(parser.flush());

      // 非 SSE（例如 401/402/429 的 JSON 错误）走这里，给出可读提示
      if (!parser.hasSse()) {
        if (raw.trim().length > 0) {
          handler.onError(-1, DeepSeekClient.extractError(raw));
        } else {
          handler.onError(-1, '服务端没有返回内容，请检查 API 地址与网络');
        }
        return;
      }
      handler.onFinish(full);
    });

    try {
      await req.request(url, {
        method: http.RequestMethod.POST,
        header: {
          'Content-Type': 'application/json',
          'Accept': 'text/event-stream',
          'Authorization': 'Bearer ' + apiKey
        },
        extraData: JSON.stringify(body),
        expectDataType: http.HttpDataType.STRING,
        usingCache: false,
        connectTimeout: 60000,
        readTimeout: 300000
      });
    } catch (e) {
      if (!this.canceled && !finished) {
        finished = true;
        this.request = null;
        const err = e as BusinessError;
        const code = err.code === undefined ? -1 : err.code;
        const msg = err.message === undefined ? '网络请求失败' : err.message;
        handler.onError(code, msg);
      }
      return;
    }

    if (!finished && full.length === 0) {
      finished = true;
      this.request = null;
      handler.onFinish(full);
    }
  }

  private static normalizeBase(base: string): string {
    let s = base.trim();
    if (s.length === 0) {
      s = 'https://api.deepseek.com';
    }
    while (s.endsWith('/')) {
      s = s.substring(0, s.length - 1);
    }
    return s;
  }

  /** 从 JSON 错误体里提取可读信息 */
  private static extractError(raw: string): string {
    try {
      const obj = JSON.parse(raw) as Record<string, Object>;
      const err = obj['error'] as Record<string, Object>;
      if (err !== undefined && err !== null) {
        const m = err['message'] as string;
        if (m !== undefined && m !== null && m.length > 0) {
          return m;
        }
      }
      const msg = obj['message'] as string;
      if (msg !== undefined && msg !== null && msg.length > 0) {
        return msg;
      }
    } catch (e) {
      // 不是 JSON，原样截断返回
    }
    const t = raw.trim();
    return t.length > 300 ? t.substring(0, 300) : t;
  }
}

interface BusinessError {
  code: number;
  message: string;
}
