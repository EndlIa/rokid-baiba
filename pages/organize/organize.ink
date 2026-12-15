<script def>
{
  "navigationBarTitleText": "整理"
}
</script>

<script setup>
import wx from 'wx'
import { GOALS, EXAMPLE_PLAN, analyzeDesk, reviewDesk } from '../../utils/organizer.js'
import { capturePhoto } from '../../utils/camera.js'
import { resolveStepOverlay } from '../../utils/spatial.js'
import { buildPhotoEdgeLayer, renderArScene } from '../../utils/visionCanvas.js'
import { createVoiceController } from '../../utils/voice.js'
import { createCommandRecognizer } from '../../utils/voiceCommands.js'
import { createHeadGestureSettings, createHeadGestureController } from '../../utils/headGesture.js'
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
const CANVAS_W = 200
const CANVAS_H = 150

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
    arBadge: '实拍空间叠加',
    arVector: '全桌面扫描参考',
    errorStage: '',
    errorMsg: '',
    doneIdx: 0,
    reviewFeedback: '',
    reviewModeNote: '',
    reviewUncertainty: '',
    hint: '',
    primaryLabel: '',
    secondaryLabel: '',
    topRight: '',
    showSecondary: false,
    motionFrame: 0,
    edgeReady: false,
    canvasUnavailable: false,
    voiceStatus: '',
    commandStatus: '',
    headFeedback: ''
  },

  onLoad(query) {
    this._armedAt = Date.now()
    this._busy = false
    this._disposed = false
    this._cameraCtx = null
    this._plan = null
    this._beforePhoto = null
    this._errorContext = 'analyze'
    this._lastDirTime = 0
    this._lastDelta = 0
    this._edgeLayer = null
    this._canvasCtx = null
    this._photoVersion = 0
    this._motionTimer = null
    this._visible = true
    this._voice = createVoiceController(message => { if (!this._disposed) this.setData({ voiceStatus: message }) })
    this._commandVoice = createCommandRecognizer(typeof SpeechRecognition === 'undefined' ? null : SpeechRecognition,
      message => { if (!this._disposed && this._visible && this.data.phase === PHASE.GUIDING) this.setData({ commandStatus: message }) },
      command => this._handleVoiceCommand(command))

    this._headSettings = createHeadGestureSettings(wx)
    this._headController = createHeadGestureController(this._headSettings)
    this._headActive = false

    const isExample = !!(query && query.mode === 'example')
    this._state = {
      phase: PHASE.GOAL,
      stepIdx: 0,
      stepTotal: 0,
      doneIdx: 0,
      isExample: isExample
    }

    if (isExample) {
      this._showPlan(EXAMPLE_PLAN)
    } else {
      this.setData({ isExample: isExample })
      this._render()
    }
  },

  onReady() {
    this._initCanvas()
    if (this._plan && this.data.phase === PHASE.GUIDING) {
      this._redrawArCanvas()
    }
  },

  onShow() {
    this._armedAt = Date.now()
    this._visible = true
    if (this._headSettings && this._headSettings.get().enabled && typeof this.enableWorldAwareness === 'function') {
      try { this.enableWorldAwareness(); this._headActive = true; this._headController.show() } catch (e) { this._headActive = false }
    }
    if (this._state && this._state.phase === PHASE.GOAL) this._render()
    else this._syncMotion()
  },

  onHide() {
    if (this._enterTimer) clearTimeout(this._enterTimer)
    this._enterTimer = null
    this._longEnter = false
    this._visible = false
    if (this._headController) this._headController.hide()
    if (this._headActive && typeof this.disableWorldAwareness === 'function') { try { this.disableWorldAwareness() } catch (e) {} }
    this._headActive = false
    if (this._voice) this._voice.stop()
    if (this._commandVoice) this._commandVoice.abort()
    this.setData({ commandStatus: '' })
    this._stopMotion()
  },

  onUnload() {
    this._disposed = true
    if (this._headController) this._headController.hide()
    if (this._enterTimer) clearTimeout(this._enterTimer)
    this._enterTimer = null
    if (this._commandVoice) this._commandVoice.abort()
    if (this._voice) this._voice.stop()
    this._photoVersion++
    this._stopMotion()
    this._cameraCtx = null
    this._plan = null
    this._beforePhoto = null
    this._edgeLayer = null
    this._canvasCtx = null
  },

  onHeadGesture(event) {
    // 只允许目标选择阶段处理头动，不能通过点头触发拍照或后续操作。
    if (!this._visible || !this._headActive || this._disposed || !this._state || this._state.phase !== PHASE.GOAL || !this._headController) return
    const action = this._headController.handle(event)
    if (action === 'shake') {
      const next = (this.data.goalIdx + 1) % GOALS.length
      this.setData({ goalIdx: next, headFeedback: '摇头：已切换至' + GOALS[next].name })
    } else if (action === 'nod') {
      this._render({ phase: PHASE.READY, headFeedback: '点头：已确认目标，请单击拍照' })
    }
  },

  onKeyDown(event) {
    if (Date.now() - this._armedAt < ARM_MS) return
    const code = event.code
    if (code === 'Enter' && this.data.phase === PHASE.GUIDING && !this._enterTimer && !this._longEnter) {
      this._enterTimer = setTimeout(() => {
        this._enterTimer = null
        this._longEnter = true
        this.onTapVoiceCommand()
      }, 900)
    }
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
      if (this._enterTimer) { clearTimeout(this._enterTimer); this._enterTimer = null }
      event.preventDefault()
      if (this._longEnter) { this._longEnter = false; return }
      this._primary()
    } else if (
      code === 'ArrowUp' ||
      code === 'ArrowLeft' ||
      code === 'ArrowDown' ||
      code === 'ArrowRight'
    ) {
      event.preventDefault()
    }
    // Backspace 不拦截，保留默认返回
  },

  _initCanvas() {
    if (!this._canvasCtx && typeof wx.createCanvasContext === 'function') {
      try {
        this._canvasCtx = wx.createCanvasContext('arCanvas')
      } catch (e) {}
    }
  },

  // 仅作为等待提示，不表示识别进度或实时追踪。
  _syncMotion() {
    if (!this._state) return
    const phase = this._state.phase
    const active = phase === PHASE.READY || phase === PHASE.CAPTURING ||
      phase === PHASE.ANALYZING || phase === PHASE.REVIEWING
    if (!this._visible || this._disposed || !active) {
      this._stopMotion()
      return
    }
    if (this._motionTimer) return
    this._motionTimer = setInterval(() => {
      if (!this._visible || this._disposed) return
      this.setData({ motionFrame: (this.data.motionFrame + 1) % 4 })
    }, 450)
  },

  _stopMotion() {
    if (this._motionTimer) {
      clearInterval(this._motionTimer)
      this._motionTimer = null
    }
  },

  _render(patch, callback) {
    const oldPhase = this._state.phase
    this._state = Object.assign({}, this._state, patch || {})
    if (oldPhase === PHASE.GUIDING && this._state.phase !== PHASE.GUIDING) {
      this._canvasCtx = null
      if (this._commandVoice) this._commandVoice.abort()
      if (this._voice) this._voice.stop()
    }
    const chrome = chromeFor(this._state)
    const data = Object.assign({}, patch || {}, chrome)
    // 头动仅用于目标选择，其他阶段不应提示点头操作。
    if (this._state.phase === PHASE.GOAL) data.hint = this._headActive
      ? '摇头切换 · 单击或点头确认' : '滑动选择 · 单击确认'
    else if (data.hint) data.hint = data.hint.replace(/单击或点头/g, '单击')
    data.phase = this._state.phase
    data.isExample = this._state.isExample
    if (typeof callback === 'function') this.setData(data, callback)
    else this.setData(data)
    this._syncMotion()
  },

  _primary() {
    const intent = intentFor(this.data.phase, this._state)
    if (intent === 'confirm') {
      this._render({ phase: PHASE.READY, headFeedback: '' })
    } else if (intent === 'capture') {
      this._startCapture()
    } else if (intent === 'advance') {
      this._advanceStep()
    } else if (intent === 'retake') {
      this._startRetakeCapture()
    } else if (intent === 'remember') {
      this.onTapRemember()
    } else if (intent === 'exit') {
      this._finishOrganizing()
    } else if (intent === 'retry') {
      if (this._errorContext === 'review') {
        this._render({ phase: PHASE.DONE, doneIdx: 1, errorStage: '', errorMsg: '' })
      } else {
        this._render({ phase: PHASE.READY, errorStage: '', errorMsg: '' })
      }
    }
  },

  _finishOrganizing() {
    wx.navigateBack()
  },

  onTapRemember() {
    if (this._navigatingMemory) return
    this._navigatingMemory = true
    wx.navigateTo({
      url: '/pages/memory/memory?mode=add',
      fail: () => {
        this._navigatingMemory = false
        this.setData({ hint: '无法打开物品记忆，请重试或返回首页进入' })
      },
      complete: () => { this._navigatingMemory = false }
    })
  },

  _moveByDirection(delta) {
    const stamp = Date.now()
    if (this._lastDirTime && stamp - this._lastDirTime < REPEAT_MS && this._lastDelta === delta) return
    this._lastDirTime = stamp
    this._lastDelta = delta

    const phase = this.data.phase
    if (phase === PHASE.GOAL) {
      const next = moveIndex(this.data.goalIdx, delta, GOALS.length)
      if (next !== this.data.goalIdx) this.setData({ goalIdx: next, headFeedback: '' })
    } else if (phase === PHASE.GUIDING) {
      this._moveStep(delta)
    } else if (phase === PHASE.DONE && !this.data.isExample) {
      const nextDone = moveIndex(this.data.doneIdx, delta, 3)
      if (nextDone !== this.data.doneIdx) {
        this._render({ doneIdx: nextDone })
      }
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
    if (this._commandVoice) this._commandVoice.abort()
    if (this._voice) this._voice.stop()
    this.setData({ voiceStatus: '', commandStatus: '' })
    const position = clampStep(index, this.data.stepTotal)
    const step = this._plan.steps[position]
    const overlay = resolveStepOverlay(step)
    this._render({
      stepIdx: position,
      title: step.title,
      description: step.description,
      arBadge: overlay.sourceOrigin === 'zone' || overlay.targetOrigin === 'zone' ? '方位示意' : overlay.badge,
      arVector: overlay.vectorText
    })
    this._redrawArCanvas(step)
  },

  onTapVoiceCommand() {
    if (!this._visible || this._disposed || this.data.phase !== PHASE.GUIDING || !this._commandVoice) return
    if (this._voice) this._voice.stop()
    this._commandVoice.start()
  },

  _handleVoiceCommand(command) {
    if (!this._visible || this._disposed || this.data.phase !== PHASE.GUIDING) return
    if (command === 'next') {
      if (this.data.stepIdx + 1 < this.data.stepTotal) {
        this._moveStep(1)
        this.setData({ commandStatus: '已切换下一步' })
      } else this.setData({ commandStatus: '已是最后一步；完成请手动确认' })
    } else if (command === 'previous') {
      if (this.data.stepIdx > 0) {
        this._moveStep(-1)
        this.setData({ commandStatus: '已切换上一步' })
      } else this.setData({ commandStatus: '已是第一步' })
    } else if (command === 'speak') {
      this.onTapSpeak()
      this.setData({ commandStatus: '语音识别已结束' })
    } else if (command === 'stop') {
      this.onTapStopVoice()
      this.setData({ commandStatus: '语音识别已结束' })
    }
  },

  onTapSpeak() {
    if (this._commandVoice) this._commandVoice.abort()
    if (this.data.phase === PHASE.GUIDING && this._voice) this._voice.speak(this.data.title + '。' + this.data.description)
  },

  onTapStopVoice() {
    if (this._commandVoice) this._commandVoice.abort()
    if (this._voice) this._voice.stop()
    this.setData({ voiceStatus: '已停止语音' })
  },

  _advanceStep() {
    if (this._voice) this._voice.stop()
    const next = stepAfterAdvance(this.data.stepIdx, this.data.stepTotal)
    if (next < 0) {
      this._render({ phase: PHASE.DONE, doneIdx: 0 })
      return
    }
    this._setStep(next)
  },

  _redrawArCanvas(stepToDraw) {
    this._initCanvas()
    if (!this._canvasCtx) {
      if (this.data.phase === PHASE.GUIDING && !this.data.canvasUnavailable) this.setData({ canvasUnavailable: true })
      return
    }
    if (this.data.canvasUnavailable) this.setData({ canvasUnavailable: false })
    const curStep = stepToDraw || (this._plan && this._plan.steps[this.data.stepIdx])
    try {
      renderArScene(this._canvasCtx, CANVAS_W, CANVAS_H, {
        step: curStep,
        edgeLayer: this._edgeLayer
      })
    } catch (e) {
      console.error('[摆摆] 绘制 AR 画布失败', e)
      this.setData({ canvasUnavailable: true })
    }
  },

  async _startCapture() {
    if (this._busy) return
    this._busy = true
    this._stage = '打开相机'
    this._errorContext = 'analyze'
    this._edgeLayer = null
    this._beforePhoto = null
    this._photoVersion++
    this._render({ phase: PHASE.CAPTURING, errorStage: '', errorMsg: '' })
    try {
      if (!this._cameraCtx) {
        this._cameraCtx = wx.media.createCameraContext()
      }
      const reportStage = (stage) => { this._stage = stage }
      const photo = await capturePhoto(this._cameraCtx, reportStage)
      if (this._disposed) return
      this._beforePhoto = photo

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
      this._handleError(error)
    } finally {
      this._busy = false
    }
  },

  _showPlan(plan) {
    this._plan = plan
    const step = plan.steps[0]
    const overlay = resolveStepOverlay(step)
    this._render({
      phase: PHASE.GUIDING,
      stepIdx: 0,
      stepTotal: plan.steps.length,
      title: step.title,
      description: step.description,
      arBadge: overlay.sourceOrigin === 'zone' || overlay.targetOrigin === 'zone' ? '方位示意' : overlay.badge,
      arVector: overlay.vectorText,
      errorStage: '',
      errorMsg: '',
      edgeReady: false,
      canvasUnavailable: false
    }, () => {
      if (this._disposed || this._state.phase !== PHASE.GUIDING) return
      this._initCanvas()
      this._redrawArCanvas()
      const canvas = this._canvasCtx
      const version = this._photoVersion
      const photo = this._beforePhoto
      if (!canvas || !photo || !photo.data) return
      buildPhotoEdgeLayer(canvas, photo, CANVAS_W, CANVAS_H).then((layer) => {
        if (this._disposed || version !== this._photoVersion || this._state.phase !== PHASE.GUIDING || canvas !== this._canvasCtx) return
        this._edgeLayer = layer
        this.setData({ edgeReady: !!layer })
        this._redrawArCanvas()
      }).catch(() => {})
    })
  },

  _handleError(error) {
    const stage = (error && error.stage) || this._stage || '处理'
    const message = (error && error.message) || String(error)
    console.error('[摆摆] ' + stage + '：' + message)
    this._render({ phase: PHASE.ERROR, errorStage: stage, errorMsg: message })
  },

  async _startRetakeCapture() {
    if (this._busy || this.data.isExample) return
    this._busy = true
    this._stage = '打开相机'
    this._errorContext = 'review'
    this._render({ phase: PHASE.CAPTURING, errorStage: '', errorMsg: '' })
    try {
      if (!this._cameraCtx) {
        this._cameraCtx = wx.media.createCameraContext()
      }
      const reportStage = (stage) => { this._stage = stage }
      const afterPhoto = await capturePhoto(this._cameraCtx, reportStage)
      if (this._disposed) return

      this._render({ phase: PHASE.REVIEWING })

      const review = await reviewDesk({
        beforeDataUrl: this._beforePhoto && this._beforePhoto.dataUrl,
        afterDataUrl: afterPhoto && afterPhoto.dataUrl,
        goalId: GOALS[this.data.goalIdx].id,
        planSummary: this._plan && this._plan.summary,
        onStage: reportStage
      })
      if (this._disposed) return

      const uncertaintyText = review.uncertainties.length > 0
        ? '不确定项：' + review.uncertainties.join('；')
        : ''

      this._render({
        phase: PHASE.REVIEW_RESULT,
        reviewFeedback: review.feedback,
        reviewModeNote: review.modeNote,
        reviewUncertainty: uncertaintyText,
        errorStage: '',
        errorMsg: ''
      })
    } catch (error) {
      if (!this._disposed) this._handleError(error)
    } finally {
      this._busy = false
    }
  },

  onTapGoal(event) {
    const dataset = (event.currentTarget && event.currentTarget.dataset) || (event.target && event.target.dataset)
    const index = dataset ? Number(dataset.idx) : this.data.goalIdx
    const goalIdx = Number.isFinite(index) ? clampStep(index, GOALS.length) : this.data.goalIdx
    this._render({ goalIdx: goalIdx, phase: PHASE.READY, headFeedback: '' })
  },

  onTapDoneOption(event) {
    const dataset = event.currentTarget && event.currentTarget.dataset
    const index = dataset ? Number(dataset.idx) : 0
    if (index === 1) {
      this._render({ doneIdx: 1 })
      this._startRetakeCapture()
    } else {
      this._finishOrganizing()
    }
  },

  onTapPrimary() {
    this._primary()
  },

  onTapSecondary() {
    if (this.data.phase === PHASE.GUIDING) {
      this._moveStep(-1)
    } else if (this.data.phase === PHASE.DONE && !this.data.isExample) {
      if (this.data.doneIdx === 1) {
        this._finishOrganizing()
      } else {
        this._startRetakeCapture()
      }
    } else if (this.data.phase === PHASE.REVIEW_RESULT) {
      this._startRetakeCapture()
    }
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
            <view class="vf-corner-tr"></view>
          </view>
          <view class="vf-center-row">
            <view class="vf-line-h"></view>
            <text class="vf-cross {{motionFrame === 0 || motionFrame === 1 ? 'vf-cross-bright' : ''}}">+</text>
            <view class="vf-line-h"></view>
          </view>
          <view class="vf-edge-row">
            <view class="vf-corner-bl"></view>
            <view class="vf-corner-br"></view>
          </view>
        </view>
        <text class="radar-axis">AR 取景准星</text>
      </view>
    </view>

    <view class="body" ink:if="{{phase === 'capturing'}}">
      <text class="hero">正在拍照</text>
      <text class="desc">保持不动，很快就好</text>
      <view class="motion-dots">
        <view class="motion-dot {{motionFrame === 0 ? 'motion-dot-active' : ''}}"></view>
        <view class="motion-dot {{motionFrame === 1 ? 'motion-dot-active' : ''}}"></view>
        <view class="motion-dot {{motionFrame === 2 ? 'motion-dot-active' : ''}}"></view>
        <view class="motion-dot {{motionFrame === 3 ? 'motion-dot-active' : ''}}"></view>
      </view>
    </view>

    <view class="body" ink:if="{{phase === 'analyzing'}}">
      <text class="hero">正在分析桌面空间</text>
      <text class="desc">基于这次拍摄的照片规划整理步骤，请稍候。</text>
      <view class="motion-dots">
        <view class="motion-dot {{motionFrame === 0 ? 'motion-dot-active' : ''}}"></view>
        <view class="motion-dot {{motionFrame === 1 ? 'motion-dot-active' : ''}}"></view>
        <view class="motion-dot {{motionFrame === 2 ? 'motion-dot-active' : ''}}"></view>
        <view class="motion-dot {{motionFrame === 3 ? 'motion-dot-active' : ''}}"></view>
      </view>
      <text class="motion-note">等待提示 · 不代表实际进度</text>
    </view>

    <view class="body-split" ink:if="{{phase === 'guiding'}}">
      <view class="split-left">
        <text class="progress">第 {{stepIdx + 1}} 步 · 共 {{stepTotal}} 步</text>
        <text class="hero">{{title}}</text>
        <text class="desc">{{description}}</text>
        <view class="voice-actions"><text class="voice-control" bindtap="onTapSpeak">播报此步</text><text class="voice-control" bindtap="onTapStopVoice">停止</text></view>
        <text class="voice-control" bindtap="onTapVoiceCommand">语音指令（镜腿长按）</text>
        <text class="voice-status">{{commandStatus || '支持：下一步、上一步、播报、停止'}}</text>
        <text class="voice-status">{{voiceStatus}}</text>
      </view>
      <view class="split-right">
        <view class="ar-canvas-panel">
          <canvas id="arCanvas" class="ar-canvas" width="200" height="150"></canvas>
          <view class="ar-meta-bar">
            <text class="ar-meta-badge">{{canvasUnavailable ? '图示不可用' : edgeReady ? '照片线稿·静态' : '示意底图·非实时'}}</text>
            <text class="ar-meta-vector">{{arBadge}} {{arVector}}</text>
          </view>
        </view>
      </view>
    </view>

    <view class="body" ink:if="{{phase === 'reviewing'}}">
      <text class="hero">正在回看</text>
      <text class="desc">正在结合整理目标评估桌面变化，请稍候。</text>
      <view class="motion-dots">
        <view class="motion-dot {{motionFrame === 0 ? 'motion-dot-active' : ''}}"></view>
        <view class="motion-dot {{motionFrame === 1 ? 'motion-dot-active' : ''}}"></view>
        <view class="motion-dot {{motionFrame === 2 ? 'motion-dot-active' : ''}}"></view>
        <view class="motion-dot {{motionFrame === 3 ? 'motion-dot-active' : ''}}"></view>
      </view>
      <text class="motion-note">等待提示 · 不代表实际进度</text>
    </view>

    <view class="body" ink:if="{{phase === 'done'}}">
      <text class="hero">步骤已看完</text>
      <text class="desc" ink:if="{{isExample}}">示例流程演示到这里。真实整理后可再拍一张对比变化。</text>
      <view ink:if="{{!isExample}}">
        <view
          class="goal-row {{doneIdx === 0 ? 'goal-row-active' : ''}}"
          bindtap="onTapDoneOption"
          data-idx="0"
        >
          <text class="goal-name {{doneIdx === 0 ? 'goal-name-active' : ''}}">结束整理</text>
          <text class="goal-hint">返回首页；也可在下方记录物品位置</text>
        </view>
        <view
          class="goal-row {{doneIdx === 1 ? 'goal-row-active' : ''}}"
          bindtap="onTapDoneOption"
          data-idx="1"
        >
          <text class="goal-name {{doneIdx === 1 ? 'goal-name-active' : ''}}">再拍一张</text>
          <text class="goal-hint">拍下整理后的桌面，看看变化与建议</text>
        </view>
        <view class="goal-row {{doneIdx === 2 ? 'goal-row-active' : ''}}" bindtap="onTapRemember"><text class="goal-name {{doneIdx === 2 ? 'goal-name-active' : ''}}">记录物品位置 ›</text></view>
      </view>
    </view>

    <view class="body" ink:if="{{phase === 'review_result'}}">
      <text class="prompt">{{reviewModeNote}}</text>
      <text class="hero">回看反馈</text>
      <text class="desc">{{reviewFeedback}}</text>
      <text class="review-note" ink:if="{{reviewUncertainty}}">{{reviewUncertainty}}</text>
    </view>

    <view class="body" ink:if="{{phase === 'error'}}">
      <text class="hero">{{errorStage || '出错了'}}</text>
      <text class="desc">{{errorMsg}}</text>
    </view>

    <view class="divider"></view>

    <view class="action-band">
      <view class="btn btn-ghost" ink:if="{{showSecondary}}" bindtap="onTapSecondary">
        <text class="btn-label">{{secondaryLabel || '上一步'}}</text>
      </view>
      <view class="btn btn-primary" bindtap="onTapPrimary">
        <text class="btn-label btn-label-active">{{primaryLabel}}</text>
      </view>
    </view>

    <view class="hint-bar">
      <text class="hint-text">{{headFeedback && (phase === 'goal' || phase === 'ready') ? headFeedback : hint}}</text>
    </view>
  </view>
</page>

<style>
.voice-actions { display: flex; flex-direction: row; gap: 12px; margin-top: 10px; }
.voice-control { color: #40ff5e; font-size: 11px; border: 1px solid rgba(64,255,94,0.45); padding: 4px 6px; }
.voice-status { font-size: 9px; color: rgba(64,255,94,0.6); margin-top: 4px; }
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
  flex: 0 0 206px;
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

.vf-center-row {
  display: flex;
  flex-direction: row;
  align-items: center;
  justify-content: center;
}

.vf-line-h {
  flex: 1 1 0;
  height: 1px;
  background-color: rgba(64, 255, 94, 0.28);
}

.vf-cross {
  font-size: 16px;
  font-weight: 500;
  color: rgba(64, 255, 94, 0.48);
  margin: 0 10px;
}

.vf-cross-bright {
  color: #40ff5e;
}

.motion-dots {
  display: flex;
  flex-direction: row;
  align-items: center;
  gap: 8px;
  margin-top: 18px;
}

.motion-dot {
  width: 12px;
  height: 3px;
  background-color: rgba(64, 255, 94, 0.24);
}

.motion-dot-active {
  background-color: #40ff5e;
}

.motion-note {
  font-size: 10px;
  color: rgba(64, 255, 94, 0.48);
  margin-top: 8px;
}

.ar-canvas-panel {
  width: 204px;
  border: 1px solid rgba(64, 255, 94, 0.36);
  border-radius: 6px;
  padding: 2px;
  box-sizing: border-box;
  display: flex;
  flex-direction: column;
  background-color: rgba(64, 255, 94, 0.03);
}

.ar-canvas {
  width: 200px;
  height: 150px;
  border-radius: 4px;
  background-color: #000000;
}

.ar-meta-bar {
  display: flex;
  flex-direction: row;
  align-items: center;
  justify-content: space-between;
  padding: 3px 4px 1px 4px;
}

.ar-meta-badge {
  font-size: 9px;
  font-weight: 600;
  color: #40ff5e;
}

.ar-meta-vector {
  font-size: 9px;
  font-weight: 500;
  color: rgba(64, 255, 94, 0.72);
}

.radar-axis {
  font-size: 9px;
  font-weight: 500;
  color: rgba(64, 255, 94, 0.52);
  text-align: center;
  line-height: 12px;
  margin-top: 4px;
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

.review-note {
  font-size: 11px;
  color: rgba(64, 255, 94, 0.56);
  line-height: 16px;
  margin-top: 6px;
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
