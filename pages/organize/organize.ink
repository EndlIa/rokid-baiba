<script def>
{
  "navigationBarTitleText": "整理"
}
</script>

<script setup>
import wx from 'wx'
import { GOALS, EXAMPLE_PLAN, analyzeDesk } from '../../utils/organizer.js'
import { capturePhoto } from '../../utils/camera.js'
import { buildRadarState } from '../../utils/spatial.js'
import {
  PHASE,
  intentFor,
  chromeFor,
  stepAfterAdvance,
  clampStep,
  moveIndex
} from '../../utils/flow.js'

const ARM_MS = 800
const REPEAT_MS = 1000

function buildRadarView(step) {
  const radar = buildRadarState(step)
  return {
    radarBadge: radar.badge,
    radarVector: radar.vectorText,
    radarRow0: radar.cells.slice(0, 3),
    radarRow1: radar.cells.slice(3, 6),
    radarRow2: radar.cells.slice(6, 9)
  }
}

export default {
  data: {
    isExample: false,
    phase: PHASE.GOAL,
    goals: GOALS,
    goalIdx: 0,
    stepIdx: 0,
    stepTotal: 0,
    title: '',
    description: '',
    radarBadge: '空间视图',
    radarVector: '全桌面参考',
    radarRow0: [],
    radarRow1: [],
    radarRow2: [],
    errorStage: '',
    errorMsg: '',
    hint: '',
    primaryLabel: '',
    topRight: '',
    showSecondary: false
  },

  onLoad(query) {
    this._armedAt = Date.now()
    this._busy = false
    this._disposed = false
    this._cameraCtx = null
    this._plan = null
    this._lastDirTime = 0
    this._lastDelta = 0

    const isExample = !!(query && query.mode === 'example')
    this._state = {
      phase: PHASE.GOAL,
      stepIdx: 0,
      stepTotal: 0,
      isExample: isExample
    }

    if (isExample) {
      this._showPlan(EXAMPLE_PLAN)
    } else {
      this.setData(Object.assign({ isExample: isExample }, buildRadarView(null)))
      this._render()
    }
  },

  onShow() {
    this._armedAt = Date.now()
  },

  onUnload() {
    this._disposed = true
    this._cameraCtx = null
    this._plan = null
  },

  onKeyDown(event) {
    if (Date.now() - this._armedAt < ARM_MS) return
    const code = event.code
    if (code === 'ArrowUp' || code === 'ArrowLeft') {
      this._moveByDirection(-1)
    } else if (code === 'ArrowDown' || code === 'ArrowRight') {
      this._moveByDirection(1)
    }
  },

  onKeyUp(event) {
    if (Date.now() - this._armedAt < ARM_MS) return
    const code = event.code
    if (code === 'Enter') {
      event.preventDefault()
      this._primary()
    } else if (
      code === 'ArrowUp' ||
      code === 'ArrowLeft' ||
      code === 'ArrowDown' ||
      code === 'ArrowRight'
    ) {
      event.preventDefault()
    }
    // Backspace 不做拦截，保留宿主默认返回
  },

  // 段落状态和界面文案一起更新，避免读到旧的 data
  _render(patch) {
    this._state = Object.assign({}, this._state, patch || {})
    const chrome = chromeFor(this._state)
    const data = Object.assign({}, patch || {}, chrome)
    data.phase = this._state.phase
    data.isExample = this._state.isExample
    this.setData(data)
  },

  _primary() {
    const intent = intentFor(this.data.phase)
    if (intent === 'confirm') {
      this._render({ phase: PHASE.READY })
    } else if (intent === 'capture') {
      this._startCapture()
    } else if (intent === 'advance') {
      this._advanceStep()
    } else if (intent === 'exit') {
      wx.navigateBack()
    } else if (intent === 'retry') {
      this._render({ phase: PHASE.READY, errorStage: '', errorMsg: '' })
    }
  },

  _moveByDirection(delta) {
    const stamp = Date.now()
    if (this._lastDirTime && stamp - this._lastDirTime < REPEAT_MS && this._lastDelta === delta) return
    this._lastDirTime = stamp
    this._lastDelta = delta

    const phase = this.data.phase
    if (phase === PHASE.GOAL) {
      const next = moveIndex(this.data.goalIdx, delta, GOALS.length)
      if (next !== this.data.goalIdx) this.setData({ goalIdx: next })
    } else if (phase === PHASE.GUIDING) {
      this._moveStep(delta)
    }
  },

  _moveStep(delta) {
    if (!this._plan) return
    const target = moveIndex(this.data.stepIdx, delta, this.data.stepTotal)
    if (target === this.data.stepIdx) return
    this._setStep(target)
  },

  _setStep(index) {
    if (!this._plan) return
    const position = clampStep(index, this.data.stepTotal)
    const step = this._plan.steps[position]
    this._render(
      Object.assign(
        {
          stepIdx: position,
          title: step.title,
          description: step.description
        },
        buildRadarView(step)
      )
    )
  },

  _advanceStep() {
    const next = stepAfterAdvance(this.data.stepIdx, this.data.stepTotal)
    if (next < 0) {
      this._render({ phase: PHASE.DONE })
      return
    }
    this._setStep(next)
  },

  async _startCapture() {
    if (this._busy) return
    this._busy = true
    this._stage = '打开相机'
    this._render({ phase: PHASE.CAPTURING, errorStage: '', errorMsg: '' })
    try {
      if (!this._cameraCtx) {
        this._cameraCtx = wx.media.createCameraContext()
      }
      const reportStage = (stage) => { this._stage = stage }
      const photo = await capturePhoto(this._cameraCtx, reportStage)
      if (this._disposed) return

      this._render({ phase: PHASE.ANALYZING })
      const plan = await analyzeDesk({
        dataUrl: photo.dataUrl,
        goalId: GOALS[this.data.goalIdx].id,
        onStage: reportStage
      })
      if (this._disposed) return
      this._showPlan(plan)
    } catch (error) {
      if (this._disposed) return
      this._fail(error)
    } finally {
      this._busy = false
    }
  },

  _showPlan(plan) {
    if (!plan || !Array.isArray(plan.steps) || plan.steps.length === 0) {
      this._fail({ stage: '解析结果', message: '没有拿到可用的整理步骤' })
      return
    }
    this._plan = plan
    const first = plan.steps[0]
    this._state.stepTotal = plan.steps.length
    this._render(
      Object.assign(
        {
          phase: PHASE.GUIDING,
          stepIdx: 0,
          stepTotal: plan.steps.length,
          title: first.title,
          description: first.description,
          errorStage: '',
          errorMsg: ''
        },
        buildRadarView(first)
      )
    )
  },

  _fail(error) {
    const stage = (error && error.stage) || this._stage || '整理流程'
    const message = (error && error.message) || String(error)
    console.error('[摆摆] ' + stage + '：' + message)
    this._render({ phase: PHASE.ERROR, errorStage: stage, errorMsg: message })
  },

  onTapGoal(event) {
    const dataset = event.currentTarget && event.currentTarget.dataset
    const index = dataset ? Number(dataset.idx) : 0
    const goalIdx = clampStep(index, GOALS.length)
    this.setData({ goalIdx: goalIdx })
    this._render({ phase: PHASE.READY })
  },

  onTapPrimary() {
    this._primary()
  },

  onTapSecondary() {
    this._moveStep(-1)
  }
}
</script>

<page>
  <view class="page-root">
    <view class="topbar">
      <text class="topbar-title">{{isExample ? '示例流程' : '摆摆'}}</text>
      <text class="topbar-right" ink:if="{{topRight}}">{{topRight}}</text>
    </view>
    <view class="divider"></view>

    <view class="body" ink:if="{{phase === 'goal'}}">
      <text class="prompt">你想先做什么</text>
      <view
        class="goal-row {{goalIdx === index ? 'goal-row-active' : ''}}"
        ink:for="{{goals}}"
        ink:key="id"
        bindtap="onTapGoal"
        data-idx="{{index}}"
      >
        <text class="goal-name {{goalIdx === index ? 'goal-name-active' : ''}}">{{item.name}}</text>
        <text class="goal-hint">{{item.hint}}</text>
      </view>
    </view>

    <view class="body-split" ink:if="{{phase === 'ready'}}">
      <view class="split-left">
        <text class="prompt">{{goals[goalIdx].name}}</text>
        <text class="hero">看向书桌</text>
        <text class="desc">把桌面整体放进画面，单击拍照</text>
      </view>
      <view class="split-right">
        <view class="vf-box">
          <view class="vf-edge-row">
            <view class="vf-corner-tl"></view>
            <text class="vf-tag">SCAN 3×3</text>
            <view class="vf-corner-tr"></view>
          </view>
          <view class="vf-center">
            <view class="vf-horizon-line"></view>
            <text class="vf-cross">+</text>
            <view class="vf-horizon-line"></view>
          </view>
          <view class="vf-edge-row">
            <view class="vf-corner-bl"></view>
            <text class="vf-tag">FOV READY</text>
            <view class="vf-corner-br"></view>
          </view>
        </view>
      </view>
    </view>

    <view class="body" ink:if="{{phase === 'capturing'}}">
      <text class="hero">正在拍照</text>
      <text class="desc">保持不动，很快就好</text>
    </view>

    <view class="body" ink:if="{{phase === 'analyzing'}}">
      <text class="hero">正在分析桌面</text>
      <text class="desc">正在看照片里有什么，稍等一下</text>
    </view>

    <view class="body-split" ink:if="{{phase === 'guiding'}}">
      <view class="split-left">
        <text class="progress">{{stepIdx + 1}} / {{stepTotal}} · {{radarBadge}}</text>
        <text class="hero">{{title}}</text>
        <text class="desc">{{description}}</text>
      </view>
      <view class="split-right">
        <view class="radar-panel">
          <text class="radar-axis">里侧</text>
          <view class="radar-grid">
            <view class="radar-row">
              <view
                class="radar-cell {{item.roleClass}}"
                ink:for="{{radarRow0}}"
                ink:key="id"
              >
                <text class="radar-cell-tag {{item.isActive ? 'radar-text-bright' : ''}}">{{item.tag ? item.tag : item.label}}</text>
                <text class="radar-cell-glyph" ink:if="{{item.glyph}}">{{item.glyph}}</text>
              </view>
            </view>
            <view class="radar-row">
              <view
                class="radar-cell {{item.roleClass}}"
                ink:for="{{radarRow1}}"
                ink:key="id"
              >
                <text class="radar-cell-tag {{item.isActive ? 'radar-text-bright' : ''}}">{{item.tag ? item.tag : item.label}}</text>
                <text class="radar-cell-glyph" ink:if="{{item.glyph}}">{{item.glyph}}</text>
              </view>
            </view>
            <view class="radar-row">
              <view
                class="radar-cell {{item.roleClass}}"
                ink:for="{{radarRow2}}"
                ink:key="id"
              >
                <text class="radar-cell-tag {{item.isActive ? 'radar-text-bright' : ''}}">{{item.tag ? item.tag : item.label}}</text>
                <text class="radar-cell-glyph" ink:if="{{item.glyph}}">{{item.glyph}}</text>
              </view>
            </view>
          </view>
          <text class="radar-axis">桌沿</text>
          <text class="radar-vector">{{radarVector}}</text>
        </view>
      </view>
    </view>

    <view class="body" ink:if="{{phase === 'done'}}">
      <text class="hero">这一步走完了</text>
      <text class="desc">桌面是你最清楚的，觉得差不多就可以收工</text>
    </view>

    <view class="body" ink:if="{{phase === 'error'}}">
      <text class="hero">没能完成</text>
      <text class="desc">失败环节：{{errorStage}}</text>
      <text class="desc">{{errorMsg}}</text>
    </view>

    <view class="divider"></view>

    <view class="action-band">
      <view class="btn btn-ghost" ink:if="{{showSecondary}}" bindtap="onTapSecondary">
        <text class="btn-label">上一步</text>
      </view>
      <view class="btn btn-primary" bindtap="onTapPrimary">
        <text class="btn-label btn-label-active">{{primaryLabel}}</text>
      </view>
    </view>

    <view class="hint-bar">
      <text class="hint-text">{{hint}}</text>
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
  flex: 0 0 26px;
  display: flex;
  flex-direction: row;
  align-items: center;
  justify-content: space-between;
  padding: 0 2px;
}

.topbar-title {
  font-size: 14px;
  font-weight: 500;
  color: rgba(64, 255, 94, 0.72);
}

.topbar-right {
  font-size: 11px;
  font-weight: 500;
  color: rgba(64, 255, 94, 0.48);
}

.divider {
  flex: 0 0 1px;
  height: 1px;
  background-color: rgba(64, 255, 94, 0.24);
}

.body {
  flex: 1 1 auto;
  min-height: 0;
  display: flex;
  flex-direction: column;
  justify-content: center;
  padding: 0 2px;
}

.body-split {
  flex: 1 1 auto;
  min-height: 0;
  display: flex;
  flex-direction: row;
  align-items: center;
  padding: 6px 2px;
}

.split-left {
  flex: 1 1 0;
  min-width: 0;
  display: flex;
  flex-direction: column;
  justify-content: center;
  padding-right: 12px;
}

.split-right {
  flex: 0 0 176px;
  display: flex;
  flex-direction: column;
  align-items: center;
  justify-content: center;
}

.vf-box {
  width: 172px;
  height: 146px;
  border: 1px solid rgba(64, 255, 94, 0.28);
  border-radius: 6px;
  padding: 8px;
  box-sizing: border-box;
  display: flex;
  flex-direction: column;
  justify-content: space-between;
  background-color: rgba(64, 255, 94, 0.03);
}

.vf-edge-row {
  display: flex;
  flex-direction: row;
  align-items: center;
  justify-content: space-between;
}

.vf-corner-tl {
  width: 12px;
  height: 12px;
  border-top-width: 2px;
  border-top-style: solid;
  border-top-color: #40ff5e;
  border-left-width: 2px;
  border-left-style: solid;
  border-left-color: #40ff5e;
}

.vf-corner-tr {
  width: 12px;
  height: 12px;
  border-top-width: 2px;
  border-top-style: solid;
  border-top-color: #40ff5e;
  border-right-width: 2px;
  border-right-style: solid;
  border-right-color: #40ff5e;
}

.vf-corner-bl {
  width: 12px;
  height: 12px;
  border-bottom-width: 2px;
  border-bottom-style: solid;
  border-bottom-color: #40ff5e;
  border-left-width: 2px;
  border-left-style: solid;
  border-left-color: #40ff5e;
}

.vf-corner-br {
  width: 12px;
  height: 12px;
  border-bottom-width: 2px;
  border-bottom-style: solid;
  border-bottom-color: #40ff5e;
  border-right-width: 2px;
  border-right-style: solid;
  border-right-color: #40ff5e;
}

.vf-tag {
  font-size: 9px;
  font-weight: 500;
  color: rgba(64, 255, 94, 0.56);
}

.vf-center {
  display: flex;
  flex-direction: row;
  align-items: center;
  justify-content: center;
  animation: hud-pulse 1800ms ease-in-out infinite;
}

.vf-horizon-line {
  width: 34px;
  height: 1px;
  background-color: rgba(64, 255, 94, 0.36);
}

.vf-cross {
  font-size: 16px;
  font-weight: 500;
  color: #40ff5e;
  margin: 0 10px;
}

.radar-panel {
  width: 176px;
  height: 182px;
  border: 1px solid rgba(64, 255, 94, 0.36);
  border-radius: 6px;
  padding: 5px 7px;
  box-sizing: border-box;
  display: flex;
  flex-direction: column;
  background-color: rgba(64, 255, 94, 0.03);
}

.radar-axis {
  font-size: 9px;
  font-weight: 500;
  color: rgba(64, 255, 94, 0.52);
  text-align: center;
  line-height: 12px;
}

.radar-grid {
  flex: 1 1 auto;
  min-height: 0;
  display: flex;
  flex-direction: column;
  margin: 3px 0;
}

.radar-row {
  flex: 1 1 0;
  min-height: 0;
  display: flex;
  flex-direction: row;
}

.radar-cell {
  flex: 1 1 0;
  min-width: 0;
  margin: 1.5px;
  border-width: 1px;
  border-style: solid;
  border-color: rgba(64, 255, 94, 0.22);
  border-radius: 3px;
  background-color: rgba(64, 255, 94, 0.03);
  display: flex;
  flex-direction: column;
  align-items: center;
  justify-content: center;
}

.radar-cell-from {
  border-style: dashed;
  border-color: rgba(64, 255, 94, 0.85);
  background-color: rgba(64, 255, 94, 0.10);
}

.radar-cell-path {
  border-style: solid;
  border-color: rgba(64, 255, 94, 0.48);
  background-color: rgba(64, 255, 94, 0.08);
}

.radar-cell-to {
  border-style: solid;
  border-color: #40ff5e;
  background-color: rgba(64, 255, 94, 0.24);
  animation: hud-pulse 1500ms ease-in-out infinite;
}

.radar-cell-focus {
  border-style: solid;
  border-color: #40ff5e;
  background-color: rgba(64, 255, 94, 0.22);
  animation: hud-pulse 1500ms ease-in-out infinite;
}

.radar-cell-tag {
  font-size: 9px;
  font-weight: 500;
  color: rgba(64, 255, 94, 0.38);
  line-height: 11px;
}

.radar-text-bright {
  color: #40ff5e;
  font-weight: 700;
}

.radar-cell-glyph {
  font-size: 12px;
  font-weight: 700;
  color: #40ff5e;
  line-height: 14px;
}

.radar-vector {
  font-size: 10px;
  font-weight: 600;
  color: #40ff5e;
  text-align: center;
  line-height: 14px;
  margin-top: 2px;
}

@keyframes hud-pulse {
  from { opacity: 1; }
  50% { opacity: 0.45; }
  to { opacity: 1; }
}

.prompt {
  font-size: 12px;
  color: rgba(64, 255, 94, 0.48);
  margin-bottom: 8px;
}

.hero {
  font-size: 21px;
  font-weight: 700;
  color: #40ff5e;
  line-height: 27px;
  margin-bottom: 8px;
}

.desc {
  font-size: 13px;
  color: rgba(64, 255, 94, 0.72);
  line-height: 19px;
}

.progress {
  font-size: 11px;
  font-weight: 500;
  color: rgba(64, 255, 94, 0.56);
  margin-bottom: 6px;
}

.goal-row {
  display: flex;
  flex-direction: column;
  border: 1px solid rgba(64, 255, 94, 0.24);
  border-radius: 4px;
  padding: 5px 8px;
  margin-bottom: 6px;
}

.goal-row-active {
  border-color: rgba(64, 255, 94, 0.72);
}

.goal-name {
  font-size: 13px;
  font-weight: 500;
  color: rgba(64, 255, 94, 0.48);
  line-height: 18px;
}

.goal-name-active {
  color: #40ff5e;
}

.goal-hint {
  font-size: 10px;
  color: rgba(64, 255, 94, 0.48);
  line-height: 14px;
}

.action-band {
  flex: 0 0 40px;
  display: flex;
  flex-direction: row;
  align-items: center;
  gap: 8px;
  padding: 0 2px;
}

.btn {
  flex: 1 1 0;
  min-width: 0;
  display: flex;
  flex-direction: row;
  align-items: center;
  justify-content: center;
  min-height: 32px;
  border: 1px solid rgba(64, 255, 94, 0.24);
  border-radius: 4px;
}

.btn-primary {
  border-color: rgba(64, 255, 94, 0.72);
}

.btn-ghost {
  flex: 0 0 96px;
}

.btn-label {
  font-size: 12px;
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
  color: rgba(64, 255, 94, 0.48);
}
</style>
