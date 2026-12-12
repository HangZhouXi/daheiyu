import { Block, Inline, MarkdownParser } from '../common/Markdown';
import { Theme } from '../common/Theme';

/**
 * Markdown 渲染组件，字号/行高对齐官方 chat-demo 的 markdown.css：
 *   正文 16 / 行高 28，标题 20-24，代码块等宽 14。
 */
@Component
export struct MarkdownView {
  @Prop @Watch('onContentChange') content: string = '';
  @Prop isDark: boolean = false;

  @State blocks: Block[] = [];

  aboutToAppear(): void {
    this.blocks = MarkdownParser.parse(this.content);
  }

  onContentChange(): void {
    this.blocks = MarkdownParser.parse(this.content);
  }

  @Builder
  inlineText(inlines: Inline[], size: number, weight: FontWeight) {
    Text() {
      ForEach(inlines, (ins: Inline) => {
        if (ins.code) {
          Span(ins.text)
            .fontFamily('monospace')
            .fontSize(size - 1.5)
            .fontColor(Theme.labelPrimary(this.isDark))
            .backgroundColor(Theme.codeBg(this.isDark))
        } else if (ins.link.length > 0) {
          Span(ins.text)
            .fontSize(size)
            .fontColor(Theme.brand(this.isDark))
            .decoration({ type: TextDecorationType.Underline })
        } else if (ins.bold) {
          Span(ins.text).fontSize(size).fontWeight(FontWeight.Bold).fontColor(Theme.labelPrimary(this.isDark))
        } else if (ins.italic) {
          Span(ins.text).fontSize(size).fontStyle(FontStyle.Italic).fontColor(Theme.labelPrimary(this.isDark))
        } else {
          Span(ins.text).fontSize(size).fontColor(Theme.labelPrimary(this.isDark))
        }
      }, (ins: Inline, idx: number) => idx.toString() + ins.text.length.toString())
    }
    .width('100%')
    .fontSize(size)
    .fontWeight(weight)
    .lineHeight(size + 12)
    .textAlign(TextAlign.Start)
  }

  @Builder
  codeBlock(b: Block) {
    Column() {
      Row() {
        Text(b.lang.length > 0 ? b.lang : 'code')
          .fontSize(12)
          .fontColor(Theme.labelTertiary(this.isDark))
        Blank()
        Text('复制')
          .fontSize(12)
          .fontColor(Theme.labelTertiary(this.isDark))
      }
      .width('100%')
      .padding({ left: 14, right: 14, top: 8, bottom: 4 })

      Scroll() {
        Text(b.code)
          .fontFamily('monospace')
          .fontSize(14)
          .fontColor(Theme.labelPrimary(this.isDark))
          .lineHeight(21)
          .padding({ left: 14, right: 14, bottom: 12 })
      }
      .scrollable(ScrollDirection.Horizontal)
      .scrollBar(BarState.Auto)
      .width('100%')
    }
    .width('100%')
    .backgroundColor(Theme.codeBg(this.isDark))
    .borderRadius(12)
    .border({ width: 1, color: Theme.borderL1(this.isDark) })
    .margin({ top: 8, bottom: 8 })
    .alignItems(HorizontalAlign.Start)
  }

  build() {
    Column() {
      ForEach(this.blocks, (b: Block, idx: number) => {
        if (b.kind === 'code') {
          this.codeBlock(b)
        } else if (b.kind === 'hr') {
          Divider().color(Theme.borderL1(this.isDark)).margin({ top: 12, bottom: 12 })
        } else if (b.kind === 'quote') {
          Row() {
            Column()
              .width(3)
              .height('100%')
              .backgroundColor(Theme.borderL1(this.isDark))
              .borderRadius(2)
            Column() {
              this.inlineText(b.inlines, 15, FontWeight.Normal)
            }
            .layoutWeight(1)
            .padding({ left: 12 })
          }
          .width('100%')
          .padding({ top: 6, bottom: 6 })
          .alignItems(VerticalAlign.Top)
        } else if (b.kind === 'h1') {
          this.inlineText(b.inlines, 24, FontWeight.Bold)
        } else if (b.kind === 'h2') {
          this.inlineText(b.inlines, 21, FontWeight.Bold)
        } else if (b.kind === 'h3') {
          this.inlineText(b.inlines, 18, FontWeight.Bold)
        } else if (b.kind === 'ul' || b.kind === 'ol') {
          Column() {
            ForEach(b.items, (item: Inline[], i: number) => {
              Row() {
                Text(b.kind === 'ul' ? '•' : (i + 1).toString() + '.')
                  .fontSize(16)
                  .fontColor(Theme.labelSecondary(this.isDark))
                  .width(22)
                Column() {
                  this.inlineText(item, 16, FontWeight.Normal)
                }
                .layoutWeight(1)
              }
              .width('100%')
              .alignItems(VerticalAlign.Top)
              .margin({ bottom: 4 })
            }, (item: Inline[], i: number) => i.toString())
          }
          .width('100%')
          .alignItems(HorizontalAlign.Start)
          .margin({ top: 4, bottom: 4 })
        } else {
          this.inlineText(b.inlines, 16, FontWeight.Normal)
          Column().height(8)
        }
      }, (b: Block, idx: number) => idx.toString() + b.kind)
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }
}
