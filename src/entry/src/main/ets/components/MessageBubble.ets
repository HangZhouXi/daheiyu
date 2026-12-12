import { pasteboard } from '@kit.BasicServicesKit';
import { promptAction } from '@kit.ArkUI';
import { MsgItem } from '../common/MsgItem';
import { Theme } from '../common/Theme';
import { MarkdownView } from './MarkdownView';

/**
 * 消息条目，样式对齐官方 chat-demo：
 *   用户   —— 右对齐、圆角 22、内边距 10/16、字号 16/行高 24、蓝色浅底
 *   助手   —— 左对齐、无气泡、正文 16/行高 28
 *   操作条 —— 高 28、间距 10、次要色 12 号
 */
@Component
export struct MessageBubble {
  @ObjectLink msg: MsgItem;
  @Prop isDark: boolean = false;
  @Prop isLast: boolean = false;
  onRegenerate: () => void = () => {};

  private copyAll(): void {
    const data = pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN, this.msg.content);
    pasteboard.getSystemPasteboard().setData(data).then(() => {
      promptAction.showToast({ message: '已复制' });
    }).catch(() => {
      promptAction.showToast({ message: '复制失败' });
    });
  }

  @Builder
  actionRow() {
    Row() {
      Text('复制')
        .fontSize(12)
        .fontColor(Theme.labelTertiary(this.isDark))
        .padding({ left: 6, right: 6, top: 4, bottom: 4 })
        .onClick(() => { this.copyAll(); })
      if (this.isLast) {
        Text('重新生成')
          .fontSize(12)
          .fontColor(Theme.labelTertiary(this.isDark))
          .padding({ left: 6, right: 6, top: 4, bottom: 4 })
          .margin({ left: 4 })
          .onClick(() => { this.onRegenerate(); })
      }
    }
    .height(28)
    .margin({ top: 6 })
  }

  build() {
    Column() {
      if (this.msg.role === 'user') {
        Row() {
          Blank()
          Text(this.msg.content)
            .fontSize(16)
            .lineHeight(24)
            .fontColor(Theme.labelPrimary(this.isDark))
            .padding({ left: 16, right: 16, top: 10, bottom: 10 })
            .backgroundColor(Theme.bubble(this.isDark))
            .borderRadius(22)
            .constraintSize({ maxWidth: '88%' })
            .copyOption(CopyOptions.LocalDevice)
        }
        .width('100%')
        .alignItems(VerticalAlign.Top)
      } else {
        Column() {
          // 深度思考折叠块
          if (this.msg.reasoning.length > 0) {
            Column() {
              Text('已深度思考')
                .fontSize(12)
                .fontColor(Theme.labelTertiary(this.isDark))
                .margin({ bottom: 6 })
              Text(this.msg.reasoning)
                .fontSize(13)
                .lineHeight(21)
                .fontColor(Theme.labelSecondary(this.isDark))
            }
            .alignItems(HorizontalAlign.Start)
            .width('100%')
            .padding(12)
            .backgroundColor(Theme.codeBg(this.isDark))
            .borderRadius(12)
            .margin({ bottom: 12 })
          }

          if (this.msg.content.length > 0) {
            if (this.msg.streaming) {
              Text(this.msg.content)
                .fontSize(16)
                .lineHeight(28)
                .fontColor(Theme.labelPrimary(this.isDark))
                .width('100%')
                .copyOption(CopyOptions.LocalDevice)
            } else {
              MarkdownView({ content: this.msg.content, isDark: this.isDark })
            }
          } else if (this.msg.streaming) {
            // 等待动画：三个渐隐圆点（官方 waitingDot）
            Row() {
              ForEach([0, 1, 2], (i: number) => {
                Circle({ width: 6, height: 6 })
                  .fill(Theme.labelTertiary(this.isDark))
                  .margin({ right: 6 })
                  .opacity(0.4 + i * 0.2)
              }, (i: number) => i.toString())
            }
            .height(34)
            .alignItems(VerticalAlign.Center)
          }

          if (this.msg.error.length > 0) {
            Text(this.msg.error)
              .fontSize(14)
              .fontColor('#EC1313')
              .width('100%')
              .margin({ top: 6 })
          }

          if (!this.msg.streaming && this.msg.content.length > 0) {
            this.actionRow()
          }
        }
        .alignItems(HorizontalAlign.Start)
        .width('100%')
      }
    }
    .width('100%')
    .padding({
      left: 20,
      right: 20,
      top: this.msg.role === 'user' ? 0 : 8,
      bottom: this.msg.role === 'user' ? 16 : 8
    })
    .alignItems(this.msg.role === 'user' ? HorizontalAlign.End : HorizontalAlign.Start)
  }
}
