/**
 * 轻量 Markdown 解析器。
 *
 * 只覆盖聊天里真正会用到的语法，避免引入重依赖：
 *   - 代码围栏 ```lang ... ```
 *   - 标题 # ## ###
 *   - 无序/有序列表
 *   - 引用 > 
 *   - 分割线 ---
 *   - 行内 **粗体**、`代码`、*斜体*、[文字](链接)
 *
 * 流式输出时调用方应先用纯文本渲染，结束后再切到本解析器，
 * 避免每来一个 token 就重新解析整段。
 */

export class Inline {
  text: string = '';
  bold: boolean = false;
  italic: boolean = false;
  code: boolean = false;
  link: string = '';

  static plain(t: string): Inline {
    const i = new Inline();
    i.text = t;
    return i;
  }
}

export class Block {
  /** p | h1 | h2 | h3 | code | ul | ol | quote | hr */
  kind: string = 'p';
  inlines: Inline[] = [];
  /** 代码块内容 */
  code: string = '';
  lang: string = '';
  /** 列表项 */
  items: Inline[][] = [];
}

export class MarkdownParser {
  static parse(src: string): Block[] {
    const blocks: Block[] = [];
    const lines: string[] = src.replace(/\r\n/g, '\n').split('\n');
    let i = 0;

    while (i < lines.length) {
      const raw = lines[i];
      const line = raw.trimEnd();

      // 代码围栏
      if (line.trim().startsWith('```')) {
        const lang = line.trim().substring(3).trim();
        const buf: string[] = [];
        i++;
        while (i < lines.length && !lines[i].trim().startsWith('```')) {
          buf.push(lines[i]);
          i++;
        }
        if (i < lines.length) {
          i++; // 跳过结束围栏
        }
        const b = new Block();
        b.kind = 'code';
        b.lang = lang;
        b.code = buf.join('\n');
        blocks.push(b);
        continue;
      }

      // 空行
      if (line.trim().length === 0) {
        i++;
        continue;
      }

      // 分割线
      if (line.trim() === '---' || line.trim() === '***') {
        const b = new Block();
        b.kind = 'hr';
        blocks.push(b);
        i++;
        continue;
      }

      // 标题
      if (line.startsWith('### ')) {
        blocks.push(MarkdownParser.heading(line.substring(4), 'h3'));
        i++;
        continue;
      }
      if (line.startsWith('## ')) {
        blocks.push(MarkdownParser.heading(line.substring(3), 'h2'));
        i++;
        continue;
      }
      if (line.startsWith('# ')) {
        blocks.push(MarkdownParser.heading(line.substring(2), 'h1'));
        i++;
        continue;
      }

      // 引用
      if (line.trim().startsWith('> ')) {
        const buf: string[] = [];
        while (i < lines.length && lines[i].trim().startsWith('> ')) {
          buf.push(lines[i].trim().substring(2));
          i++;
        }
        const b = new Block();
        b.kind = 'quote';
        b.inlines = MarkdownParser.inline(buf.join('\n'));
        blocks.push(b);
        continue;
      }

      // 无序列表
      if (MarkdownParser.isBullet(line)) {
        const b = new Block();
        b.kind = 'ul';
        while (i < lines.length && MarkdownParser.isBullet(lines[i])) {
          b.items.push(MarkdownParser.inline(MarkdownParser.stripBullet(lines[i])));
          i++;
        }
        blocks.push(b);
        continue;
      }

      // 有序列表
      if (MarkdownParser.isOrdered(line)) {
        const b = new Block();
        b.kind = 'ol';
        while (i < lines.length && MarkdownParser.isOrdered(lines[i])) {
          b.items.push(MarkdownParser.inline(MarkdownParser.stripOrdered(lines[i])));
          i++;
        }
        blocks.push(b);
        continue;
      }

      // 普通段落（连续非空行合并）
      const buf: string[] = [];
      while (i < lines.length && lines[i].trim().length > 0
        && !lines[i].trim().startsWith('```')
        && !MarkdownParser.isBullet(lines[i])
        && !MarkdownParser.isOrdered(lines[i])
        && !lines[i].trim().startsWith('> ')
        && !lines[i].startsWith('#')) {
        buf.push(lines[i]);
        i++;
      }
      const b = new Block();
      b.kind = 'p';
      b.inlines = MarkdownParser.inline(buf.join('\n'));
      blocks.push(b);
    }

    return blocks;
  }

  private static heading(text: string, kind: string): Block {
    const b = new Block();
    b.kind = kind;
    b.inlines = MarkdownParser.inline(text);
    return b;
  }

  private static isBullet(l: string): boolean {
    const t = l.trim();
    return t.startsWith('- ') || t.startsWith('* ') || t.startsWith('+ ');
  }

  private static stripBullet(l: string): string {
    return l.trim().substring(2);
  }

  private static isOrdered(l: string): boolean {
    const t = l.trim();
    let d = 0;
    while (d < t.length && t.charCodeAt(d) >= 48 && t.charCodeAt(d) <= 57) {
      d++;
    }
    return d > 0 && t.substring(d).startsWith('. ');
  }

  private static stripOrdered(l: string): string {
    const t = l.trim();
    let d = 0;
    while (d < t.length && t.charCodeAt(d) >= 48 && t.charCodeAt(d) <= 57) {
      d++;
    }
    return t.substring(d + 2);
  }

  /** 行内样式解析 */
  static inline(text: string): Inline[] {
    const out: Inline[] = [];
    let i = 0;
    let plain = '';

    const pushPlain = (): void => {
      if (plain.length > 0) {
        out.push(Inline.plain(plain));
        plain = '';
      }
    };

    while (i < text.length) {
      const c = text.charAt(i);

      // 行内代码
      if (c === '`') {
        const end = text.indexOf('`', i + 1);
        if (end > i) {
          pushPlain();
          const ins = new Inline();
          ins.text = text.substring(i + 1, end);
          ins.code = true;
          out.push(ins);
          i = end + 1;
          continue;
        }
      }

      // 粗体
      if (c === '*' && i + 1 < text.length && text.charAt(i + 1) === '*') {
        const end = text.indexOf('**', i + 2);
        if (end > i) {
          pushPlain();
          const ins = new Inline();
          ins.text = text.substring(i + 2, end);
          ins.bold = true;
          out.push(ins);
          i = end + 2;
          continue;
        }
      }

      // 斜体
      if (c === '*' && i + 1 < text.length) {
        const end = text.indexOf('*', i + 1);
        if (end > i + 1) {
          pushPlain();
          const ins = new Inline();
          ins.text = text.substring(i + 1, end);
          ins.italic = true;
          out.push(ins);
          i = end + 1;
          continue;
        }
      }

      // 链接
      if (c === '[') {
        const close = text.indexOf('](', i + 1);
        if (close > i) {
          const end = text.indexOf(')', close + 2);
          if (end > close) {
            pushPlain();
            const ins = new Inline();
            ins.text = text.substring(i + 1, close);
            ins.link = text.substring(close + 2, end);
            out.push(ins);
            i = end + 1;
            continue;
          }
        }
      }

      plain += c;
      i++;
    }
    pushPlain();
    return out;
  }
}
