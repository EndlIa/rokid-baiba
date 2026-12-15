<script def>
{
  "navigationBarTitleText": "摆摆"
}
</script>

<script setup>
import wx from 'wx'
import { appInfo } from '../../utils/appInfo.js'
import { createHeadGestureSettings, createHeadGestureController } from '../../utils/headGesture.js'
import { MASCOT, mascotFrameAt, mascotOffsetAt, loadMascotAtlas, drawMascot } from '../../utils/mascot.js'

const ACTIONS = [
  { key: 'organize', label: '整理空间', detail: '看见桌面 · 一步步整理', url: '/pages/organize/organize' },
  { key: 'ergonomics', label: '舒适办公', detail: '桌面体检 · 找到舒适摆法', url: '/pages/ergonomics/ergonomics' },
  { key: 'declutter', label: '断舍离', detail: '逐件整理 · 决定物品去向', url: '/pages/declutter/declutter' },
  { key: 'memory', label: '物品记忆', detail: '记录位置 · 随时找回', url: '/pages/memory/memory' },
  { key: 'room', label: '房间布局', detail: '规划空间 · 探索布局', url: '/pages/room/room' },
  { key: 'example', label: '查看示例', detail: '不拍照 · 体验整理流程', url: '/pages/organize/organize?mode=example' }
]

export default {
  data: {
    appName: appInfo.name,
    subtitle: appInfo.subtitle,
    description: appInfo.description,
    actions: ACTIONS,
    selectedIdx: 0,
    boundaryHint: '',
    activeLabel: ACTIONS[0].label,
    activeDetail: ACTIONS[0].detail,
    position: '01 / 06',
    mascotReady: false,
    cardMotion: false,
    headEnabled: false,
    headNote: '',
    headFocus: false
  },

  onLoad() {
    this._armedAt = Date.now()
    this._lastDirTime = 0
    this._lastDelta = 0
    this._mascotCtx = null
    this._mascotBitmap = null
    this._mascotTimer = null
    this._mascotStart = 0
    this._mascotVisible = true
    this._mascotLoading = false
    this._mascotGeneration = 0
    this._navigating = false
    this._disposed = false
    this._headSettings = createHeadGestureSettings(wx)
    const saved = this._headSettings.get()
    this._headController = createHeadGestureController(this._headSettings)
    this.setData({ headEnabled: saved.enabled })
    this._headActive = false
  },

  onReady() {
    this._startMascot()
  },

  onUnload() {
    this._disposed = true
    this._stopHead()
    this._stopMascot()
    if (this._mascotBitmap && typeof this._mascotBitmap.close === 'function') this._mascotBitmap.close()
    this._mascotBitmap = null
    this._mascotCtx = null
  },

  onHide() {
    this._stopHead()
    this._stopMascot()
  },

  onShow() {
    this._mascotVisible = true
    this._navigating = false
    this._armedAt = Date.now()
    this.setData({ boundaryHint: '', headFocus: false })
    this._startHead()
    this._startMascot()
  },

  _startHead() {
    if (!this._headSettings || !this._headController) return
    const setting = this._headSettings.get()
    this.setData({ headEnabled: setting.enabled })
    if (!setting.enabled) {
      this.setData({ headNote: setting.persistent ? '' : '设置未能保存，重启后请检查' })
      return
    }
    if (typeof this.enableWorldAwareness !== 'function') {
      this.setData({ headNote: '设备不支持头动，请使用按键' })
      return
    }
    try {
      this.enableWorldAwareness()
      this._headActive = true
      this._headController.show()
      this.setData({ headNote: setting.persistent ? '摇头切换 · 点头确认' : '头动开启但设置未保存，重启后检查' })
    } catch (error) {
      this._headActive = false
      this.setData({ headNote: '头动启动失败，请使用按键' })
    }
  },

  _stopHead() {
    if (this._headController) this._headController.hide()
    if (this._headActive && typeof this.disableWorldAwareness === 'function') {
      try { this.disableWorldAwareness() } catch (error) {}
    }
    this._headActive = false
  },

  onTapHeadToggle() {
    if (!this._headSettings) return
    const next = !this._headSettings.get().enabled
    this._stopHead()
    const setting = this._headSettings.set(next)
    this.setData({ headEnabled: setting.enabled, headFocus: false, headNote: setting.persistent ? (next ? '头动已开启' : '头动已关闭') : '设置未能保存，重启后请检查' })
    if (next) this._startHead()
  },

  onHeadGesture(event) {
    if (!this._headActive || !this._headController || this._navigating) return
    const gesture = this._headController.handle(event)
    if (gesture === 'shake') {
      this.setData({ headFocus: false })
      this._select((this.data.selectedIdx + 1) % ACTIONS.length)
      this.setData({ headNote: '摇头 · 已切换' })
    } else if (gesture === 'nod') {
      if (this.data.headFocus) return
      this.setData({ headNote: '点头 · 进入' })
      this._activate()
    }
  },

  // 图集只在第一次加载，之后复用；任何一步失败都保留文字兜底
  async _startMascot() {
    if (!this._mascotVisible || this._mascotTimer || this._mascotLoading) return
    if (typeof wx.createCanvasContext !== 'function') return
    if (!this._mascotCtx) {
      try {
        this._mascotCtx = wx.createCanvasContext('mascotCanvas')
      } catch (error) {
        this._mascotCtx = null
      }
    }
    if (!this._mascotCtx) return

    if (!this._mascotBitmap) {
      this._mascotLoading = true
      const generation = this._mascotGeneration
      const bitmap = await loadMascotAtlas()
      this._mascotLoading = false
      if (!bitmap) return
      if (this._disposed) {
        if (typeof bitmap.close === 'function') bitmap.close()
        return
      }
      this._mascotBitmap = bitmap
      if (!this._mascotVisible || generation !== this._mascotGeneration) {
        if (this._mascotVisible) this._startMascot()
        return
      }
      this.setData({ mascotReady: true })
    }
    if (!this._mascotVisible || this._mascotTimer) return
    this.setData({ mascotReady: true })
    this._mascotStart = Date.now()
    this._mascotTimer = setInterval(() => {
      const elapsed = Date.now() - this._mascotStart
      drawMascot(
        this._mascotCtx,
        this._mascotBitmap,
        mascotFrameAt(elapsed),
        MASCOT.size,
        mascotOffsetAt(elapsed)
      )
    }, MASCOT.frameMs)
  },

  _stopMascot() {
    this._mascotVisible = false
    this._mascotGeneration++
    if (this._mascotTimer) {
      clearInterval(this._mascotTimer)
      this._mascotTimer = null
    }
  },

  onKeyDown(event) {
    if (Date.now() - this._armedAt < 800) return
    const code = event.code
    if (code === 'ArrowUp' || code === 'ArrowLeft') {
      this._moveSelection(-1)
    } else if (code === 'ArrowDown' || code === 'ArrowRight') {
      this._moveSelection(1)
    }
  },

  onKeyUp(event) {
    if (Date.now() - this._armedAt < 800) return
    const code = event.code
    if (code === 'Enter') {
      event.preventDefault()
      this._activate()
    } else if (code === 'Backspace') {
      // 根页面：不拦截，交给主机默认行为关闭应用
    } else if (
      code === 'ArrowUp' ||
      code === 'ArrowLeft' ||
      code === 'ArrowDown' ||
      code === 'ArrowRight'
    ) {
      event.preventDefault()
    }
  },

  _moveSelection(delta, fromTap) {
    const stamp = Date.now()
    if (!fromTap && this._lastDirTime && stamp - this._lastDirTime < 350 && this._lastDelta === delta) return
    this._lastDirTime = stamp
    this._lastDelta = delta

    if ((delta > 0 && this.data.selectedIdx === ACTIONS.length - 1 && !this.data.headFocus) || (delta < 0 && this.data.headFocus)) {
      this.setData({ headFocus: delta > 0, boundaryHint: '' })
      return
    }
    const next = Math.min(ACTIONS.length - 1, Math.max(0, this.data.selectedIdx + delta))
    if (next === this.data.selectedIdx) {
      this.setData({ boundaryHint: delta < 0 ? '已经是第一个了' : '已经是最后一个了' })
      return
    }
    this._select(next)
  },

  _select(index) {
    const action = ACTIONS[index]
    if (!action) return
    this.setData({ selectedIdx: index, activeLabel: action.label, activeDetail: action.detail,
      position: '0' + (index + 1) + ' / 0' + ACTIONS.length, boundaryHint: '', cardMotion: !this.data.cardMotion })
  },

  _activate() {
    if (this.data.headFocus) { this.onTapHeadToggle(); return }
    const action = ACTIONS[this.data.selectedIdx]
    if (!action || this._navigating) return
    this._navigating = true
    wx.navigateTo({ url: action.url, fail: () => {
      this._navigating = false
      this.setData({ boundaryHint: '页面打开失败，请重试' })
    } })
  },

  onTapPrevious() {
    this._moveSelection(-1, true)
  },

  onTapNext() {
    this._moveSelection(1, true)
  },

  onTapActivate() {
    this._activate()
  }
}
</script>

<page>
  <view class="page-root">
    <view class="topbar">
      <text class="topbar-title">{{appName}}</text>
      <view class="head-toggle {{headFocus ? 'head-toggle-focus' : ''}}" bindtap="onTapHeadToggle"><text class="head-toggle-text">头动 {{headEnabled ? '开' : '关'}}</text></view>
    </view>

    <view class="body">
      <view class="intro">
        <text class="eyebrow">YOUR SPACE COMPANION</text>
        <text class="subtitle">{{subtitle}}</text>
        <text class="description">{{description}}</text>
        <view class="intro-line"></view>
        <text class="position">{{position}}　/　选择功能</text>
      </view>
      <view class="mascot-box">
        <canvas id="mascotCanvas" class="mascot-canvas" width="156" height="156"></canvas>
        <text class="mascot-fallback" ink:if="{{!mascotReady}}">吉祥物加载中</text>
      </view>
    </view>

    <view class="action-band">
      <view class="arrow" bindtap="onTapPrevious"><text class="arrow-text">‹</text></view>
      <view class="feature-card {{cardMotion ? 'card-in-a' : 'card-in-b'}}" bindtap="onTapActivate">
        <view class="feature-accent"></view>
        <view class="feature-copy">
          <text class="feature-title">{{activeLabel}}</text>
          <text class="feature-detail">{{activeDetail}}</text>
        </view>
        <text class="feature-go">进入  ›</text>
      </view>
      <view class="arrow" bindtap="onTapNext"><text class="arrow-text">›</text></view>
    </view>

    <view class="hint-bar">
      <text class="hint-text">{{headFocus ? '单击切换头动开关 · 滑动返回功能' : boundaryHint || headNote || '滑动切换 · 单击确认 · 双击返回'}}</text>
    </view>
  </view>
</page>

<style>
.page-root {
  width: 480px;
  height: 352px;
  background-color: #000000;
  display: flex;
  flex-direction: column;
  padding: 12px 16px;
  box-sizing: border-box;
}

.topbar {
  flex: 0 0 30px;
  display: flex;
  flex-direction: row;
  align-items: center;
  justify-content: space-between;
  padding: 0 0 0 2px;
}
.head-toggle { border: 1px solid rgba(64,255,94,0.35); padding: 4px 9px; }
.head-toggle-focus { border-color: #40ff5e; background-color: rgba(64,255,94,0.22); }
.head-toggle-text { color: #40ff5e; font-size: 10px; }

.topbar-title {
  font-size: 16px;
  font-weight: 500;
  color: rgba(64, 255, 94, 0.72);
}

.body {
  flex: 1 1 auto;
  min-height: 0;
  display: flex;
  flex-direction: row;
  align-items: center;
  gap: 12px;
  padding: 0 2px;
}

.intro {
  flex: 1 1 0;
  min-width: 0;
  display: flex;
  flex-direction: column;
  justify-content: center;
}

.mascot-box {
  flex: 0 0 156px;
  width: 156px;
  height: 156px;
  position: relative;
  display: flex;
  flex-direction: row;
  align-items: center;
  justify-content: center;
}

.mascot-canvas {
  width: 156px;
  height: 156px;
}

.mascot-fallback {
  position: absolute;
  font-size: 10px;
  color: rgba(64, 255, 94, 0.48);
}

.subtitle {
  font-size: 14px;
  font-weight: 400;
  color: rgba(64, 255, 94, 0.72);
  line-height: 19px;
  margin-bottom: 8px;
}

.description {
  font-size: 12px;
  font-weight: 400;
  color: rgba(64, 255, 94, 0.48);
  line-height: 17px;
}

.eyebrow { font-size: 9px; color: rgba(64,255,94,0.48); margin-bottom: 8px; }
.intro-line { width: 98px; height: 1px; background-color: rgba(64,255,94,0.48); margin: 12px 0 8px; }
.position { font-size: 10px; color: rgba(64,255,94,0.6); }
.action-band {
  flex: 0 0 60px;
  display: flex;
  flex-direction: row;
  align-items: center;
  gap: 8px;
  padding: 0 2px;
}
.arrow { width: 28px; height: 48px; display: flex; align-items: center; justify-content: center; border: 1px solid rgba(64,255,94,0.35); }
.arrow-text { font-size: 26px; color: #40ff5e; }
.feature-card { flex: 1 1 0; height: 54px; display: flex; flex-direction: row; align-items: center; border: 1px solid #40ff5e; background-color: rgba(64,255,94,0.09); }
.feature-accent { width: 4px; height: 38px; background-color: #40ff5e; margin: 0 12px 0 6px; }
.feature-copy { flex: 1 1 0; display: flex; flex-direction: column; }
.feature-title { font-size: 16px; color: #40ff5e; font-weight: 500; }
.feature-detail { font-size: 10px; color: rgba(64,255,94,0.62); }
.feature-go { font-size: 11px; color: #40ff5e; margin-right: 10px; }
.card-in-a { animation: card-enter-a 280ms ease-out; }
.card-in-b { animation: card-enter-b 280ms ease-out; }
@keyframes card-enter-a { from { opacity: 0.45; transform: translate(12px, 0); } to { opacity: 1; transform: translate(0, 0); } }
@keyframes card-enter-b { from { opacity: 0.45; transform: translate(-12px, 0); } to { opacity: 1; transform: translate(0, 0); } }

.btn-wrap {
  flex: 1 1 0;
  min-width: 0;
  display: flex;
  flex-direction: row;
  align-items: center;
  min-height: 32px;
  padding: 0 12px;
  border: 1px solid rgba(64, 255, 94, 0.24);
  border-radius: 4px;
}

.btn-marker {
  width: 16px;
  display: flex;
  flex-direction: row;
  align-items: center;
  justify-content: center;
}

.marker-text {
  font-size: 11px;
  color: #40ff5e;
}

.btn-label {
  font-size: 11px;
  font-weight: 500;
  color: rgba(64, 255, 94, 0.48);
}

.btn-label-active {
  color: #40ff5e;
}

.hint-bar {
  flex: 0 0 18px;
  display: flex;
  flex-direction: row;
  align-items: center;
  padding: 0 2px;
}

.hint-text {
  font-size: 10px;
  font-weight: 400;
  color: rgba(64, 255, 94, 0.48);
}
</style>
