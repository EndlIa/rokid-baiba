import wx from 'wx'
import { capturePhoto } from './camera.js'
import { analyzeFeature } from './featureAnalysis.js'
import { roomFrame } from './roomTransition.js'
import { createHeadGestureController } from './headGesture.js'

const DECISIONS = ['待决定', '保留', '捐赠', '回收', '待定']
export function createFeaturePage(mode, goals) {
  return {
    data: { mode, goals, goalIndex: 0, goal: goals[0], phase: 'ready', index: 0, total: 0, title: '', detail: '', uncertainty: '', errorStage: '', errorMsg: '', decision: 0, decisionText: DECISIONS[0], review: '', pulse: 0, roomCanvasError: false, headFeedback: '' },
    onLoad() { this._disposed = false; this._visible = true; this._busy = false; this._items = []; this._decisions = []; this._armedAt = Date.now(); this._lastMove = 0; this._headActive = false; this._headController = createHeadGestureController({ get: () => ({ enabled: true }) }); this._startPulse() },
    onShow() { this._visible = true; this._armedAt = Date.now(); this._startPulse(); if (typeof this.enableWorldAwareness === 'function') { try { this.enableWorldAwareness(); this._headActive = true; this._headController.show() } catch (e) { this._headActive = false } } if (this.data.phase === 'result' && mode === 'room') this.setData({ pulse: this.data.pulse }, () => this._drawRoom()) },
    onReady() { if (this.data.phase === 'result' && mode === 'room') this._drawRoom() },
    onHide() { this._visible = false; this._stopPulse(); this._stopRoomTransition(); if (this._headController) this._headController.hide(); if (this._headActive && typeof this.disableWorldAwareness === 'function') { try { this.disableWorldAwareness() } catch (e) {} } this._headActive = false },
    onUnload() { this._disposed = true; this._visible = false; this._stopPulse(); this._stopRoomTransition(); if (this._headController) this._headController.hide(); if (this._headActive && typeof this.disableWorldAwareness === 'function') { try { this.disableWorldAwareness() } catch (e) {} } this._headActive = false; this._items = []; this._decisions = []; this._camera = null },
    onHeadGesture(event) { if (!this._visible || !this._headActive || this._disposed || !this._headController) return; const action = this._headController.handle(event); if (!action) return; const phase = this.data.phase; if (action === 'shake') { if (phase === 'ready') this._move(1); else if (phase === 'result' && mode === 'declutter') this._move(1); else if (phase === 'result' || phase === 'review') this._next(); this.setData({ headFeedback: '摇头：已切换' }) } else if (action === 'nod') { if (phase === 'ready') this.setData({ headFeedback: '点头：已确认，请单击拍照' }); else if (phase === 'result') this._primary(); else if (phase === 'review' && this.data.index === this._items.length) this._primary(); } },
    _startPulse() { if (this._timer) return; this._timer = setInterval(() => { if (this._visible && !this._disposed) this.setData({ pulse: (this.data.pulse + 1) % 4 }) }, 600) },
    _stopPulse() { if (this._timer) clearInterval(this._timer); this._timer = null },
    onKeyDown(event) {
      if (Date.now() - this._armedAt < 800 || Date.now() - this._lastMove < 450) return
      const code = event.code
      if (code === 'ArrowLeft' || code === 'ArrowUp' || code === 'ArrowRight' || code === 'ArrowDown') { this._lastMove = Date.now(); this._move(code === 'ArrowLeft' || code === 'ArrowUp' ? -1 : 1) }
    },
    onKeyUp(event) { if (Date.now() - this._armedAt < 800) return; if (event.code === 'Enter') { event.preventDefault(); this._primary() } else if (event.code === 'ArrowLeft' || event.code === 'ArrowRight' || event.code === 'ArrowUp' || event.code === 'ArrowDown') event.preventDefault() },
    _move(delta) {
      if (this.data.phase === 'ready') { const goalIndex = (this.data.goalIndex + delta + goals.length) % goals.length; this.setData({ goalIndex, goal: goals[goalIndex] }); return }
      if (this.data.phase === 'result' && mode === 'declutter') { const decision = (this.data.decision + delta + DECISIONS.length) % DECISIONS.length; this.setData({ decision, decisionText: DECISIONS[decision] }); return }
      if (this.data.phase === 'result' || this.data.phase === 'review') this._show(Math.max(0, Math.min(this._items.length - (this.data.phase === 'review' ? 0 : 1), this.data.index + delta)), this.data.phase)
    },
    _show(index, phase) {
      if (mode === 'declutter' && phase === 'review' && index === this._items.length) {
        this.setData({ phase: 'review', index, total: this._items.length, title: '选择清单已完成', detail: '向前滑动浏览并修改；单击完成退出。', decisionText: '完成' }); return
      }
      const item = this._items[index]; if (!item) return
      const decision = this._decisions[index] || 0
      const old = mode === 'room' && this.data.phase === 'result' ? this._items[this.data.index] : null
      this.setData({ phase: phase || 'result', index, total: this._items.length, title: item.title, detail: item.detail, decision, decisionText: DECISIONS[decision] }, () => { if (mode === 'room') this._animateRoom(old && old.nodes, item.nodes) })
    },
    _primary() {
      if (this._busy) return
      if (this.data.phase === 'ready' || this.data.phase === 'error') { this._capture(); return }
      if (this.data.phase === 'empty') { this.setData({ phase: 'ready' }); return }
      if (this.data.phase === 'done') { this._back(); return }
      if (this.data.phase === 'review') { if (this.data.index === this._items.length) this._back(); else this._editReview(); return }
      if (this.data.phase !== 'result') return
      if (mode === 'declutter') this._decisions[this.data.index] = this.data.decision
      if (this.data.index + 1 < this._items.length) this._show(this.data.index + 1)
      else if (mode === 'declutter') this._show(this._items.length, 'review')
      else { this._stopRoomTransition(); this.setData({ phase: 'done' }) }
    },
    async _capture() {
      this._busy = true; this._items = []; this._decisions = []; let stage = '打开相机'
      this.setData({ phase: 'capturing', uncertainty: '', errorStage: '', errorMsg: '' })
      try {
        if (!this._camera) this._camera = wx.media.createCameraContext()
        const report = s => { stage = s }
        const photo = await capturePhoto(this._camera, report)
        if (this._disposed) return
        this.setData({ phase: 'analyzing' })
        const result = await analyzeFeature({ mode, dataUrl: photo.dataUrl, goal: this.data.goal, onStage: report })
        if (this._disposed) return
        this._items = mode === 'room' ? result.plans : result.items
        this.setData({ uncertainty: result.uncertainties.join('；') })
        if (this._items.length) this._show(0)
        else this.setData({ phase: 'empty' })
      } catch (error) { if (!this._disposed) this.setData({ phase: 'error', errorStage: (error && error.stage) || stage, errorMsg: (error && error.message) || '处理失败' }) }
      finally { this._busy = false }
    },
    _stopRoomTransition() { if (this._roomTimer) clearInterval(this._roomTimer); this._roomTimer = null },
    _animateRoom(from, to) {
      this._stopRoomTransition()
      if (!this._visible || this._disposed) return
      const start = Date.now()
      this._drawRoom(roomFrame(from, to, 0))
      this._roomTimer = setInterval(() => {
        if (!this._visible || this._disposed || this.data.phase !== 'result') { this._stopRoomTransition(); return }
        const t = Math.min(1, (Date.now() - start) / 450)
        const eased = t * t * (3 - 2 * t)
        this._drawRoom(roomFrame(from, to, eased))
        if (t >= 1) this._stopRoomTransition()
      }, 33)
    },
    _drawRoom(nodes) {
      if (mode !== 'room' || !this._visible || this.data.phase !== 'result' || !this._items[this.data.index]) return
      try {
        const ctx = wx.createCanvasContext('roomCanvas'); if (!ctx) { if (!this.data.roomCanvasError) this.setData({ roomCanvasError: true }); return }
        if (this.data.roomCanvasError) this.setData({ roomCanvasError: false })
        const plan = this._items[this.data.index]; const w = 190; const h = 140
        ctx.clearRect(0, 0, w, h); ctx.fillStyle = '#001809'; ctx.fillRect(0, 0, w, h)
        ctx.strokeStyle = 'rgba(64,255,94,0.24)'; ctx.lineWidth = 1
        for (let i = 1; i < 4; i++) { ctx.beginPath(); ctx.moveTo(i * w / 4, 0); ctx.lineTo(i * w / 4, h); ctx.stroke(); ctx.beginPath(); ctx.moveTo(0, i * h / 4); ctx.lineTo(w, i * h / 4); ctx.stroke() }
        for (const n of nodes || plan.nodes) { const x = 8 + n.x * 1.3; const y = 8 + n.y * 0.95; const alpha = n.alpha === undefined ? 1 : n.alpha; ctx.fillStyle = 'rgba(64,255,94,' + (0.14 * alpha) + ')'; ctx.fillRect(x, y, 48, 25); ctx.strokeStyle = 'rgba(64,255,94,' + alpha + ')'; ctx.strokeRect(x, y, 48, 25); ctx.fillStyle = 'rgba(64,255,94,' + alpha + ')'; ctx.font = '10px sans-serif'; ctx.fillText(n.label, x + 3, y + 16, 42) }
        ctx.flush()
      } catch (error) { if (!this.data.roomCanvasError) this.setData({ roomCanvasError: true }) }
    },
    _previous() { if (this.data.phase === 'result' && mode === 'declutter') this._decisions[this.data.index] = this.data.decision; if (this.data.phase === 'result' || this.data.phase === 'review') this._show(Math.max(0, this.data.index - 1), this.data.phase) },
    _next() { if (this.data.phase === 'result' || this.data.phase === 'review') this._show(Math.min(this._items.length - (this.data.phase === 'review' ? 0 : 1), this.data.index + 1), this.data.phase) },
    _editReview() { if (mode === 'declutter' && this.data.phase === 'review') this._show(this.data.index, 'result') },
    _choose(value) { if (this.data.phase !== 'result' || mode !== 'declutter') return; const decision = Math.max(0, Math.min(4, Number(value) || 0)); this.setData({ decision, decisionText: DECISIONS[decision] }) },
    _restart() { if (!this._busy) { this._stopRoomTransition(); this._items = []; this._decisions = []; this.setData({ phase: 'ready', uncertainty: '' }) } },
    _back() { wx.navigateBack() }
  }
}
