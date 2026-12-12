/**
 * SSE 增量解析器（纯逻辑，无平台依赖，可单测）。
 *
 * DeepSeek 的流式响应形如：
 *   data: {"choices":[{"delta":{"content":"你"}}]}
 *   data: [DONE]
 *
 * 网络分块不一定按行对齐，所以要缓存半行。
 */

export class SseEvent {
  /** 正文增量 */
  content: string = '';
  /** 思考过程增量 */
  reasoning: string = '';
  /** 是否收到 [DONE] */
  done: boolean = false;
  /** 是否是有效的 data 行（用于判断响应确实是 SSE） */
  valid: boolean = false;
}

export class SseParser {
  private buffer: string = '';
  private sawSse: boolean = false;

  /** 是否见过合法的 SSE data 行 */
  hasSse(): boolean {
    return this.sawSse;
  }

  /** 喂入一段原始文本，返回本次解析出的事件（可能多个） */
  feed(chunk: string): SseEvent[] {
    const out: SseEvent[] = [];
    this.buffer += chunk;
    let idx = this.buffer.indexOf('\n');
    while (idx >= 0) {
      const line = this.buffer.substring(0, idx);
      this.buffer = this.buffer.substring(idx + 1);
      const ev = this.parseLine(line);
      if (ev !== null) {
        out.push(ev);
      }
      idx = this.buffer.indexOf('\n');
    }
    return out;
  }

  /** 流结束时把残留的半行也处理掉 */
  flush(): SseEvent[] {
    const out: SseEvent[] = [];
    if (this.buffer.length > 0) {
      const ev = this.parseLine(this.buffer);
      this.buffer = '';
      if (ev !== null) {
        out.push(ev);
      }
    }
    return out;
  }

  private parseLine(line: string): SseEvent | null {
    const text = line.trim();
    if (text.length === 0 || !text.startsWith('data:')) {
      return null;
    }
    const payload = text.substring(5).trim();
    const ev = new SseEvent();
    ev.valid = true;
    this.sawSse = true;

    if (payload === '[DONE]') {
      ev.done = true;
      return ev;
    }

    try {
      const obj = JSON.parse(payload) as Record<string, Object>;
      const choices = obj['choices'] as Object[];
      if (choices === undefined || choices === null || choices.length === 0) {
        return ev;
      }
      const first = choices[0] as Record<string, Object>;
      const delta = first['delta'] as Record<string, Object>;
      if (delta === undefined || delta === null) {
        return ev;
      }
      const c = delta['content'] as string;
      if (c !== undefined && c !== null) {
        ev.content = c;
      }
      const r = delta['reasoning_content'] as string;
      if (r !== undefined && r !== null) {
        ev.reasoning = r;
      }
    } catch (e) {
      // 单行解析失败不影响后续
      return null;
    }
    return ev;
  }
}
