/**
 * 全局数据类型定义
 */

export type Role = 'system' | 'user' | 'assistant';

/** 一条对话消息 */
export interface ChatMessage {
  id: string;
  /** 'system' | 'user' | 'assistant'（用 string 便于与 UI 模型互转） */
  role: string;
  content: string;
  /** 深度思考内容（deepseek-reasoner / 思考模式） */
  reasoning: string;
  /** 毫秒时间戳 */
  ts: number;
}

/** 会话 */
export interface Session {
  id: string;
  title: string;
  messages: ChatMessage[];
  updatedAt: number;
}

/** 模型标识 */
export class Models {
  static readonly CHAT: string = 'deepseek-chat';
  static readonly REASONER: string = 'deepseek-reasoner';
  static readonly FLASH: string = 'deepseek-flash';

  static readonly ALL: string[] = [Models.CHAT, Models.REASONER, Models.FLASH];

  static label(model: string): string {
    if (model === Models.CHAT) {
      return 'DeepSeek Chat';
    }
    if (model === Models.REASONER) {
      return 'DeepSeek Reasoner';
    }
    if (model === Models.FLASH) {
      return 'DeepSeek Flash';
    }
    return model;
  }
}

/** 应用设置 */
export interface AppSettings {
  apiKey: string;
  baseUrl: string;
  model: string;
  systemPrompt: string;
  /** 联网搜索（deepseek_web_search） */
  webSearch: boolean;
  /** 阅读链接（deepseek_read_url） */
  readUrl: boolean;
  theme: string; // 'system' | 'light' | 'dark'
}
