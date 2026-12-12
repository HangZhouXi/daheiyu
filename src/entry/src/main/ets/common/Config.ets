import { preferences } from '@kit.ArkData';
import { common } from '@kit.AbilityKit';
import { AppSettings, Session, Models } from './Types';

const STORE_NAME = 'deepseek_store';
const KEY_API = 'api_key';
const KEY_BASE = 'base_url';
const KEY_MODEL = 'model';
const KEY_SYSTEM = 'system_prompt';
const KEY_WEB = 'web_search';
const KEY_READ = 'read_url';
const KEY_THEME = 'theme';
const KEY_SESSIONS = 'sessions';
const KEY_ACTIVE = 'active_session';

const DEFAULT_BASE = 'https://api.deepseek.com';
const DEFAULT_SYSTEM = '';

/**
 * 设置与本地数据的持久化封装。
 *
 * 关键点（用户明确要求）：API Key 只需填一次，写入 preferences 后
 * 下次启动直接读到，不再弹输入页。
 */
export class ConfigStore {
  private static store: preferences.Preferences | null = null;
  private static settings: AppSettings = ConfigStore.defaults();

  static defaults(): AppSettings {
    const s: AppSettings = {
      apiKey: '',
      baseUrl: DEFAULT_BASE,
      model: Models.CHAT,
      systemPrompt: DEFAULT_SYSTEM,
      webSearch: true,
      readUrl: true,
      theme: 'system'
    };
    return s;
  }

  /** 应用启动时调用一次 */
  static async init(context: common.UIAbilityContext): Promise<void> {
    ConfigStore.store = await preferences.getPreferences(context, STORE_NAME);
    const st = ConfigStore.store;

    ConfigStore.settings.apiKey = await st.get(KEY_API, '') as string;
    ConfigStore.settings.baseUrl = await st.get(KEY_BASE, DEFAULT_BASE) as string;
    ConfigStore.settings.model = await st.get(KEY_MODEL, Models.CHAT) as string;
    ConfigStore.settings.systemPrompt = await st.get(KEY_SYSTEM, DEFAULT_SYSTEM) as string;
    ConfigStore.settings.webSearch = await st.get(KEY_WEB, true) as boolean;
    ConfigStore.settings.readUrl = await st.get(KEY_READ, true) as boolean;
    ConfigStore.settings.theme = await st.get(KEY_THEME, 'system') as string;
  }

  static get(): AppSettings {
    return ConfigStore.settings;
  }

  static hasApiKey(): boolean {
    return ConfigStore.settings.apiKey.length > 0;
  }

  static async save(patch: AppSettings): Promise<void> {
    ConfigStore.settings = patch;
    const st = ConfigStore.store;
    if (st === null) {
      return;
    }
    await st.put(KEY_API, patch.apiKey);
    await st.put(KEY_BASE, patch.baseUrl);
    await st.put(KEY_MODEL, patch.model);
    await st.put(KEY_SYSTEM, patch.systemPrompt);
    await st.put(KEY_WEB, patch.webSearch);
    await st.put(KEY_READ, patch.readUrl);
    await st.put(KEY_THEME, patch.theme);
    await st.flush();
  }

  /** 会话列表读写（JSON 字符串存 preferences，量小够用） */
  static async saveSessions(sessions: Session[], activeId: string): Promise<void> {
    const st = ConfigStore.store;
    if (st === null) {
      return;
    }
    await st.put(KEY_SESSIONS, JSON.stringify(sessions));
    await st.put(KEY_ACTIVE, activeId);
    await st.flush();
  }

  static async loadSessions(): Promise<string> {
    const st = ConfigStore.store;
    if (st === null) {
      return '';
    }
    const raw = await st.get(KEY_SESSIONS, '') as string;
    return raw;
  }

  static async loadActiveId(): Promise<string> {
    const st = ConfigStore.store;
    if (st === null) {
      return '';
    }
    return await st.get(KEY_ACTIVE, '') as string;
  }
}
