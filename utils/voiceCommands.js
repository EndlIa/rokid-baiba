// One explicit activation accepts at most one final, exact command.
export function parseVoiceCommand(text) {
  if (typeof text !== 'string') return ''
  const normalized = text.trim().replace(/[\s，。！？、,.!?]+/g, '')
  return ({ '下一步': 'next', '上一步': 'previous', '播报': 'speak', '停止': 'stop' })[normalized] || ''
}

export function createCommandRecognizer(Recognition, onStatus, onCommand) {
  let current = null
  function abort() {
    const instance = current
    current = null
    if (instance) { try { instance.abort() } catch (error) {} }
  }
  function start() {
    if (current) return
    if (typeof Recognition !== 'function') {
      onStatus('当前环境不支持语音指令，请使用按键')
      return
    }
    let instance
    try {
      instance = new Recognition()
      current = instance
      instance.lang = 'zh-CN'
      instance.continuous = false
      instance.interimResults = false
      instance.onresult = event => {
        if (current !== instance) return
        const result = event.results && event.results[event.resultIndex || 0]
        if (!result || result.isFinal === false) return
        const command = parseVoiceCommand(result[0] && result[0].transcript)
        abort()
        if (command) onCommand(command)
        else onStatus('不支持此指令，仅支持下一步、上一步、播报、停止')
      }
      instance.onerror = event => {
        if (current !== instance) return
        abort()
        const code = event && event.error
        onStatus(code === 'not-allowed' || code === 'service-not-allowed' ? '麦克风权限被拒，请检查权限后重试' : '语音识别失败，请检查麦克风权限或重试')
      }
      instance.onend = () => {
        if (current !== instance) return
        current = null
        onStatus('没有听清，请重试')
      }
      onStatus('正在听：下一步、上一步、播报、停止')
      instance.start()
    } catch (error) {
      abort()
      onStatus('无法启动语音，请检查麦克风权限或设备支持')
    }
  }
  return { start, abort }
}
