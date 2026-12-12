import { create } from 'zustand'

/**
 * 编辑消息时的全局状态。
 *
 * 目的：编辑某条消息时，底部主输入框收起成一条「正在编辑」提示条，
 * 避免两个输入框同时存在、用户不知道自己在改哪一条。
 */
type EditingState = {
  /** 正在编辑的消息 id；null 表示没有在编辑 */
  messageId: string | null
  /** 由消息组件提供的取消回调 */
  cancel: (() => void) | null
}

export const useEditing = create<EditingState>(() => ({
  messageId: null,
  cancel: null,
}))

export const startEditing = (messageId: string, cancel: () => void) => {
  useEditing.setState({ messageId, cancel })
}

export const stopEditing = () => {
  useEditing.setState({ messageId: null, cancel: null })
}
