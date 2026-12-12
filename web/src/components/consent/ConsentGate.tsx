import { useState } from 'react'
import { Modal } from '../base/Modal.js'
import { Button } from '../base/Button.js'

export const CONSENT_KEY = 'ds-consent-v4'

const TERMS_URL = 'https://example.github.io/chatclient/terms.html'
const PRIVACY_URL = 'https://example.github.io/chatclient/privacy.html'
const COMPLIANCE_URL = 'https://example.github.io/chatclient/compliance.html'

/** 是否已经同意过（供 App 判断要不要渲染主界面） */
export const hasConsented = (): boolean => {
  try {
    return localStorage.getItem(CONSENT_KEY) === '1'
  } catch {
    return false
  }
}

/** 退出应用：走原生桥；没有桥（普通浏览器调试）时退化为提示 */
const quitApp = () => {
  try {
    const bridge = (window as unknown as { dsbridge?: { exitApp?: () => void } }).dsbridge
    if (bridge?.exitApp) {
      bridge.exitApp()
      return
    }
  } catch {
    /* 忽略 */
  }
  document.body.innerHTML =
    '<div style="padding:48px 24px;font-size:15px;line-height:1.8;color:#888;font-family:sans-serif">' +
    '你未同意用户协议，本应用无法继续使用。<br><br>请关闭本页面。' +
    '</div>'
}

const link: React.CSSProperties = {
  color: 'inherit',
  textDecoration: 'underline',
  textUnderlineOffset: 2,
}

const h: React.CSSProperties = {
  margin: '18px 0 6px',
  fontWeight: 600,
  fontSize: 14,
}

const p: React.CSSProperties = {
  margin: '0 0 8px',
  fontSize: 13.5,
  lineHeight: 1.75,
  opacity: 0.88,
}

const checkRow: React.CSSProperties = {
  display: 'flex',
  alignItems: 'flex-start',
  gap: 8,
  fontSize: 13,
  lineHeight: 1.5,
  cursor: 'pointer',
}

const box: React.CSSProperties = {
  marginTop: 3,
  width: 16,
  height: 16,
  flex: '0 0 auto',
}

/**
 * 首次启动的用户协议与隐私告知。
 *
 * 合规要点（华为审核 7.5 / PIPL 单独同意）：
 *  - 用户协议、隐私政策**分别**提供空白复选框，不得捆绑
 *  - 全部勾选后「同意并继续」才可点击
 *  - 提供「不同意」，拒绝后退出应用，不能继续使用
 *  - 点遮罩 / Esc / 返回键都不会关闭弹窗
 */
export const ConsentGate = ({ onAgreed }: { onAgreed: () => void }) => {
  const [agreeing, setAgreeing] = useState(false)
  const [rejected, setRejected] = useState(false)
  const [termsOk, setTermsOk] = useState(false)
  const [privacyOk, setPrivacyOk] = useState(false)
  const [complianceOk, setComplianceOk] = useState(false)

  const canAgree = termsOk && privacyOk && complianceOk

  const agree = () => {
    if (!canAgree) {
      return
    }
    try {
      localStorage.setItem(CONSENT_KEY, '1')
    } catch {
      /* 存不进去也放行，避免卡死 */
    }
    setAgreeing(true)
    onAgreed()
  }

  if (agreeing) {
    return null
  }

  // 已拒绝：只能退出，不能继续使用
  if (rejected) {
    return (
      <Modal
        title="未同意用户协议"
        onClose={() => undefined}
        footer={
          <Button variant="primary" size="l" block onClick={quitApp}>
            退出应用
          </Button>
        }
      >
        <div style={{ padding: '0 20px 24px' }}>
          <p style={{ ...p, opacity: 1, fontWeight: 500 }}>
            你未同意《用户协议》与《隐私政策》，本应用无法继续使用。
          </p>
          <p style={p}>
            我们不会在未取得你同意的情况下收集或处理任何信息。
            如改变主意，请退出后重新打开应用。
          </p>
        </div>
      </Modal>
    )
  }

  return (
    <Modal
      title="用户协议与隐私告知"
      onClose={() => undefined}
      footer={
        <div style={{ display: 'flex', flexDirection: 'column', gap: 10, padding: '0 20px 8px' }}>
          <label style={{ ...checkRow, opacity: termsOk ? 1 : 0.85 }}>
            <input
              type="checkbox"
              checked={termsOk}
              onChange={(e) => setTermsOk(e.target.checked)}
              style={box}
            />
            <span>
              我已阅读并同意
              <a href={TERMS_URL} target="_blank" rel="noreferrer" style={link}>
                《用户协议》
              </a>
            </span>
          </label>

          <label style={{ ...checkRow, opacity: privacyOk ? 1 : 0.85 }}>
            <input
              type="checkbox"
              checked={privacyOk}
              onChange={(e) => setPrivacyOk(e.target.checked)}
              style={box}
            />
            <span>
              我已阅读并同意
              <a href={PRIVACY_URL} target="_blank" rel="noreferrer" style={link}>
                《隐私政策》
              </a>
            </span>
          </label>

          <label style={{ ...checkRow, opacity: complianceOk ? 1 : 0.85 }}>
            <input
              type="checkbox"
              checked={complianceOk}
              onChange={(e) => setComplianceOk(e.target.checked)}
              style={box}
            />
            <span>
              我已阅读并知晓
              <a href={COMPLIANCE_URL} target="_blank" rel="noreferrer" style={link}>
                《合规声明》
              </a>
            </span>
          </label>

          <div style={{ display: 'flex', gap: 10, marginTop: 4 }}>
            <div style={{ flex: 1 }}>
              <Button variant="outlined" size="l" block onClick={() => setRejected(true)}>
                不同意
              </Button>
            </div>
            <div style={{ flex: 1 }}>
              <Button variant="primary" size="l" block disabled={!canAgree} onClick={agree}>
                同意并继续
              </Button>
            </div>
          </div>
        </div>
      }
    >
      <div style={{ padding: '0 20px 8px', maxHeight: '50vh', overflowY: 'auto' }}>
        <p style={{ ...p, opacity: 1, fontWeight: 500 }}>
          本软件为<strong>第三方客户端</strong>，并非 DeepSeek 官方应用。
          请在继续使用前完整阅读以下内容。
        </p>

        <p style={{ ...p, marginTop: -4 }}>
          完整条款请先阅读：
          <a href={TERMS_URL} target="_blank" rel="noreferrer" style={link}>
            《用户协议》
          </a>
          、
          <a href={PRIVACY_URL} target="_blank" rel="noreferrer" style={link}>
            《隐私政策》
          </a>
          与
          <a href={COMPLIANCE_URL} target="_blank" rel="noreferrer" style={link}>
            《合规声明》
          </a>
        </p>

        <div style={h}>一、软件来源</div>
        <p style={p}>
          界面基于 DeepSeek 官方开源的 chat-demo 项目构建，遵循 MIT 许可证，
          已保留原作者版权声明。官方说明见
          <a
            href="https://api-docs.deepseek.com/zh-cn/news/news261113/"
            target="_blank"
            rel="noreferrer"
            style={link}
          >
            DeepSeek API 开放公告
          </a>
          ，源码仓库见
          <a
            href="https://github.com/deepseek-ai/chat-demo"
            target="_blank"
            rel="noreferrer"
            style={link}
          >
            deepseek-ai/chat-demo
          </a>
          。
        </p>

        <div style={h}>二、使用方式</div>
        <p style={p}>
          本软件<strong>不提供任何模型服务</strong>，仅提供界面与交互框架。
          你需要在设置中填入<strong>你自己的 DeepSeek API Key</strong>，
          由本软件直接向 DeepSeek 官方接口发起请求，
          产生的调用费用由你的账号自行承担。
        </p>

        <div style={h}>三、申请的权限</div>
        <p style={p}>
          · <strong>麦克风</strong>：仅在你点击语音输入时申请，用于把语音转成文字。
          你可以拒绝，拒绝后仍可正常打字使用。
          <br />· <strong>相机 / 相册</strong>：拍照与选图由系统相机、系统相册完成，
          本软件不直接申请相机权限，也不会读取你未选择的照片。
          <br />· <strong>网络</strong>：仅用于访问 DeepSeek 官方接口与你点开的网页。
        </p>

        <div style={h}>四、隐私与数据</div>
        <p style={p}>
          你的 API Key、聊天记录、上传的附件，
          <strong>全部仅保存在本机</strong>（应用沙箱内的浏览器存储），
          本软件不上传、不收集、不分析任何个人数据，开发者也无法读取。
          卸载应用或清除应用数据会导致上述内容<strong>永久丢失且无法恢复</strong>。
        </p>

        <div style={h}>五、版本说明</div>
        <p style={p}>
          本应用为 <strong>1.0.0 版本</strong>，功能可能随版本调整，也可能存在缺陷。
          请自行做好数据保护，重要内容建议定期导出备份。
          因版本更新、误操作、卸载或设备故障导致的
          <strong>数据丢失，开发者不承担责任</strong>。
        </p>

        <div style={h}>六、免责声明</div>
        <p style={p}>
          对话内容由第三方大模型生成，可能存在错误、过时或不当信息，
          请自行甄别并合法使用。因使用本软件产生的一切后果，
          包括但不限于内容风险、账号风险、费用支出与数据损失，
          均由使用者自行承担。开发者不对第三方服务的可用性、稳定性与合规性作出任何承诺。
        </p>

        <p style={{ ...p, marginTop: 16, opacity: 0.6 }}>
          勾选上方三项并点击「同意并继续」后，即表示你已阅读、理解并同意《用户协议》《隐私政策》，并已知晓《合规声明》。
          若不同意，请点击「不同意」退出。
        </p>
      </div>
    </Modal>
  )
}


