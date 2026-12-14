// 页面 onLoad 创建控制器；仅在用户主动点选播报时调用 speak(text)。
// 页面隐藏、卸载或内容切换时调用 stop()，不要在 onShow 自动播报。
// 状态回调只表示请求/生成状态，不能证明音频已经播放完毕。
// 独立任务与播放器避免影响运行时共享的 speak 队列。
export function createVoiceController(onStatus) {
  let generation = 0
  let task = null
  let player = null
  let timer = null
  const notify = (message) => { if (onStatus) onStatus(message) }
  function stop() {
    generation++
    if (timer) clearTimeout(timer)
    timer = null
    if (player) { try { player.stop() } catch (error) {} try { player.destroy() } catch (error) {} }
    player = null
    if (task) { try { task.abort() } catch (error) {} }
    task = null
  }
  async function speak(text) {
    stop()
    const id = generation
    if (typeof text !== 'string' || !text.trim()) { notify('没有可播报的内容'); return }
    if (typeof speechSynthesis === 'undefined' || typeof speechSynthesis.synthesize !== 'function' || typeof SpeechSynthesisUtterance === 'undefined' || typeof SpeechAudioPlayer === 'undefined') { notify('当前环境不支持独立语音播报'); return }
    notify('正在准备语音，可随时停止')
    timer = setTimeout(() => { if (generation === id) { stop(); notify('语音准备超时，请重试') } }, 15000)
    try {
      const utterance = new SpeechSynthesisUtterance(text.trim())
      const created = await speechSynthesis.synthesize(utterance)
      if (generation !== id) { try { created.abort() } catch (error) {} return }
      task = created
      clearTimeout(timer); timer = null
      // finished 表示合成完成，不代表播放完成。
      if (created.finished && typeof created.finished.catch === 'function') created.finished.catch(() => { if (generation === id) { stop(); notify('语音生成失败，请重试') } })
      player = new SpeechAudioPlayer(created)
      player.play()
      notify('已请求播报，可手动停止')
    } catch (error) {
      if (generation === id) { stop(); notify('语音播报失败，请重试') }
    }
  }
  return { speak, stop }
}
