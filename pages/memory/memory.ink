<script def>
{
  "navigationBarTitleText": "物品记忆"
}
</script>

<script setup>
import wx from 'wx'
import { readMemories, writeMemories, matchingMemories, upsertMemory } from '../../utils/memory.js'
import { createHeadGestureController } from '../../utils/headGesture.js'

export default {
  data: {
    phase: 'list', items: [], filtered: [], index: 0, current: null,
    query: '', searchDraft: '', name: '', location: '', editingId: '', recordedAt: '', error: '', notice: '', headNote: '', action: 0, deleteChoice: 0, searchAction: 0, editAction: 0, listening: false, voiceNote: '',
    actions: ['浏览下一条', '添加记录', '查找物品', '更正位置', '删除记录']
  },
  onLoad(query) {
    this._armedAt = Date.now()
    this._lastMove = 0
    this._disposed = false
    this._headController = createHeadGestureController({ get: () => ({ enabled: true }) })
    this._headActive = false
    this._addAfterLoad = !!(query && query.mode === 'add')
    this._load()
  },
  onShow() {
    this._armedAt = Date.now()
    this._visible = true
    if (this._headController && typeof this.enableWorldAwareness === 'function') {
      try { this.enableWorldAwareness(); this._headActive = true; this._headController.show(); this.setData({ headNote: '摇头浏览/选择 · 点头执行' }) }
      catch (error) { this._headActive = false; this.setData({ headNote: '头动不可用，请使用触控板' }) }
    }
    // Returning from another page should not silently overwrite newer records.
    if (this.data.phase === 'list') this._load()
  },
  onHide() {
    this._visible = false
    if (this._headController) this._headController.hide()
    if (this._headActive && typeof this.disableWorldAwareness === 'function') { try { this.disableWorldAwareness() } catch (error) {} }
    this._headActive = false
    this._abortVoice()
  },
  onUnload() {
    this._disposed = true
    if (this._headController) this._headController.hide()
    if (this._headActive && typeof this.disableWorldAwareness === 'function') { try { this.disableWorldAwareness() } catch (error) {} }
    this._headActive = false
    this._abortVoice()
  },
  onHeadGesture(event) {
    if (!this._visible || !this._headActive || this._disposed || !this._headController) return
    const gesture = this._headController.handle(event)
    if (gesture === 'shake') {
      if (this.data.phase === 'list') {
        this.setData({ action: (this.data.action + 1) % this.data.actions.length, notice: '', headNote: '摇头：已切换操作' })
      } else if (this.data.phase === 'confirmDelete') {
        this.setData({ deleteChoice: this.data.deleteChoice === 0 ? 1 : 0, headNote: '摇头：切换确认选项' })
      } else if (this.data.phase === 'search') {
        this.setData({ searchAction: (this.data.searchAction + 1) % 4, headNote: '摇头：已切换操作' })
      } else if (this.data.phase === 'edit') {
        this.setData({ editAction: this.data.editAction === 0 ? 1 : 0, headNote: '摇头：切换操作' })
      }
    } else if (gesture === 'nod') {
      this.setData({ headNote: '点头：执行当前操作' })
      if (this.data.phase === 'list') this._activate()
      else if (this.data.phase === 'confirmDelete') {
        if (this.data.deleteChoice === 1) this.onConfirmDelete()
        else this.onCancel()
      } else if (this.data.phase === 'search') {
        if (this.data.searchAction === 0) this.onVoiceSearch()
        else if (this.data.searchAction === 1) this.onSearchConfirm()
        else if (this.data.searchAction === 2) this.onShowAll()
        else this.onCancel()
      } else if (this.data.phase === 'edit') {
        if (this.data.editAction === 0) this.onSave()
        else this.onCancel()
      } else if (this.data.phase === 'blocked') this.onRetry()
    }
  },
  _abortVoice() {
    const recognition = this._recognition
    this._recognition = null
    if (recognition) { try { recognition.abort() } catch (error) {} }
    if (this.data.listening) this.setData({ listening: false })
  },
  onVoiceSearch() {
    if (this.data.listening || this.data.phase !== 'search') return
    if (typeof SpeechRecognition === 'undefined') {
      this.setData({ voiceNote: '当前环境不支持语音，请手动输入' })
      return
    }
    try {
      const recognition = new SpeechRecognition()
      this._recognition = recognition
      recognition.lang = 'zh-CN'
      recognition.continuous = false
      recognition.interimResults = false
      recognition.onresult = (event) => {
        if (this._recognition !== recognition || this.data.phase !== 'search') return
        const result = event.results && event.results[event.resultIndex || 0]
        const text = result && result[0] && result[0].transcript
        if (!result || result.isFinal === false) return
        this.setData({ searchDraft: typeof text === 'string' ? text.trim() : '', voiceNote: text ? '识别结果可修改，确认后查找' : '没有听清，请手动输入或重试' })
      }
      recognition.onerror = () => {
        if (this._recognition === recognition) this.setData({ listening: false, voiceNote: '语音不可用或权限被拒，请手动输入' })
      }
      recognition.onend = () => {
        if (this._recognition === recognition) {
          this._recognition = null
          this.setData({ listening: false })
        }
      }
      this.setData({ listening: true, voiceNote: '正在听，请说物品名称' })
      recognition.start()
    } catch (error) {
      this._abortVoice()
      this.setData({ voiceNote: '无法启动语音，请手动输入' })
    }
  },
  _load() {
    try {
      const items = readMemories(wx)
      this._refresh(items, this.data.query, 0)
      this.setData({ error: '', phase: 'list' })
      if (this._addAfterLoad) {
        this._addAfterLoad = false
        this.onAdd()
      }
    } catch (error) {
      this.setData({ error: error.message, phase: 'blocked' })
    }
  },
  _refresh(items, query, index) {
    const filtered = matchingMemories(items, query)
    const selected = Math.max(0, Math.min(index, filtered.length - 1))
    const current = filtered[selected] || null
    const date = current ? new Date(current.updatedAt) : null
    const recordedAt = date ? date.getFullYear() + '-' + (date.getMonth() + 1) + '-' + date.getDate() : ''
    this.setData({ items: items, filtered: filtered, index: selected, current: current, recordedAt: recordedAt, query: query })
  },
  onKeyDown(event) {
    if (Date.now() - this._armedAt < 800 || (this.data.phase !== 'list' && this.data.phase !== 'confirmDelete' && this.data.phase !== 'blocked' && this.data.phase !== 'search' && this.data.phase !== 'edit')) return
    const code = event.code
    if (code !== 'ArrowUp' && code !== 'ArrowLeft' && code !== 'ArrowDown' && code !== 'ArrowRight') return
    if (Date.now() - this._lastMove < 500) return
    this._lastMove = Date.now()
    const delta = code === 'ArrowUp' || code === 'ArrowLeft' ? -1 : 1
    if (this.data.phase === 'edit') {
      this.setData({ editAction: Math.max(0, Math.min(1, this.data.editAction + delta)) })
    } else if (this.data.phase === 'search') {
      this.setData({ searchAction: Math.max(0, Math.min(3, this.data.searchAction + delta)) })
    } else if (this.data.phase === 'list') {
      this.setData({ action: Math.max(0, Math.min(this.data.actions.length - 1, this.data.action + delta)), notice: '' })
    } else if (this.data.phase === 'confirmDelete') {
      this.setData({ deleteChoice: delta > 0 ? 1 : 0 })
    }
  },
  onKeyUp(event) {
    if (Date.now() - this._armedAt < 800) return
    if (this.data.phase === 'list' && event.code === 'Enter') {
      event.preventDefault()
      this._activate()
    } else if (this.data.phase === 'search' && event.code === 'Enter') {
      event.preventDefault()
      if (this.data.searchAction === 0) this.onVoiceSearch()
      else if (this.data.searchAction === 1) this.onSearchConfirm()
      else if (this.data.searchAction === 2) this.onShowAll()
      else this.onCancel()
    } else if (this.data.phase === 'edit' && event.code === 'Enter') {
      event.preventDefault()
      if (this.data.editAction === 0) this.onSave()
      else this.onCancel()
    } else if (this.data.phase === 'confirmDelete' && event.code === 'Enter') {
      event.preventDefault()
      if (this.data.deleteChoice === 1) this.onConfirmDelete()
      else this.onCancel()
    } else if (this.data.phase === 'blocked' && event.code === 'Enter') {
      event.preventDefault()
      this.onRetry()
    } else if ((this.data.phase === 'list' || this.data.phase === 'confirmDelete' || this.data.phase === 'search' || this.data.phase === 'edit') &&
      (event.code === 'ArrowUp' || event.code === 'ArrowDown' || event.code === 'ArrowLeft' || event.code === 'ArrowRight')) {
      event.preventDefault()
    }
  },
  _activate() {
    const action = this.data.action
    if (action === 0) this.onNext()
    else if (action === 1) this.onAdd()
    else if (action === 2) this.onSearch()
    else if (action === 3) this.onEdit()
    else if (action === 4) this.onDelete()
  },
  onNext() {
    if (!this.data.filtered.length) { this.setData({ notice: '没有可浏览的记录' }); return }
    this._refresh(this.data.items, this.data.query, (this.data.index + 1) % this.data.filtered.length)
    this.setData({ notice: '' })
  },
  onAdd() { this.setData({ phase: 'edit', editAction: 0, editingId: '', name: '', location: '', error: '', notice: '' }) },
  onEdit() {
    const item = this.data.current
    if (!item) { this.setData({ notice: '请先选择一条记录' }); return }
    this.setData({ phase: 'edit', editAction: 0, editingId: item.id, name: item.name, location: item.location, error: '', notice: '' })
  },
  onSearch() { this.setData({ phase: 'search', searchAction: 0, searchDraft: this.data.query, voiceNote: '', error: '', notice: '' }) },
  onNameInput(event) { this.setData({ name: event.detail.value }) },
  onLocationInput(event) { this.setData({ location: event.detail.value }) },
  onQueryInput(event) { this.setData({ searchDraft: event.detail.value }) },
  onSearchConfirm() {
    this._abortVoice()
    this._refresh(this.data.items, this.data.searchDraft, 0)
    this.setData({ phase: 'list', notice: this.data.searchDraft ? '按名称或位置查找' : '显示全部记录' })
  },
  onShowAll() {
    this._abortVoice()
    this._refresh(this.data.items, '', 0)
    this.setData({ phase: 'list', notice: '显示全部记录' })
  },
  onSave() {
    try {
      // 重读避免用页面内旧副本覆盖其它页面刚写入的记录。
      const latest = readMemories(wx)
      const next = upsertMemory(latest, this.data.editingId, this.data.name, this.data.location)
      writeMemories(wx, next)
      this._refresh(next, '', 0)
      this.setData({ phase: 'list', error: '', notice: '已保存用户确认的位置' })
    } catch (error) { this.setData({ error: error.message }) }
  },
  onDelete() {
    if (!this.data.current) { this.setData({ notice: '请先选择一条记录' }); return }
    this.setData({ phase: 'confirmDelete', deleteChoice: 0, error: '' })
  },
  onConfirmDelete() {
    try {
      const current = this.data.current
      const latest = readMemories(wx)
      if (!current || !latest.some(item => item.id === current.id)) throw new Error('记录已不存在，请返回刷新')
      const next = latest.filter(item => item.id !== current.id)
      writeMemories(wx, next)
      this._refresh(next, this.data.query, this.data.index)
      this.setData({ phase: 'list', error: '', notice: '记录已删除' })
    } catch (error) { this.setData({ error: error.message }) }
  },
  onCancel() { this._abortVoice(); this.setData({ phase: 'list', error: '', notice: '' }) },
  onRetry() { this._load() }
}
</script>

<page>
  <view class="page-root">
    <view class="header"><text class="eyebrow">摆摆 / 记忆</text><text class="title">物品在哪里</text></view>
    <view ink:if="{{phase === 'blocked'}}" class="panel">
      <text class="heading">暂时无法读取</text><text class="error">{{error}}</text>
      <view class="button" bindtap="onRetry"><text>重试读取</text></view>
    </view>
    <view ink:if="{{phase === 'list'}}" class="body">
      <view class="panel memory-card">
        <view class="card-top"><text class="eyebrow">{{filtered.length ? index + 1 : 0}} / {{filtered.length}} · MEMORY</text><text class="beacon">◉</text></view>
        <view ink:if="{{current}}"><text class="item-name">{{current.name}}</text><text class="location">{{current.location}}</text></view>
        <view ink:else><text class="item-name">还没有匹配的记录</text><text class="location">添加物品，或换个关键词</text></view>
        <text class="sub" ink:if="{{current}}">上次记录：{{recordedAt}} · 位置可能已变动</text>
        <text class="sub">{{notice}}</text><text class="sub">{{headNote}}</text>
      </view>
      <view class="actions">
        <view class="action {{action === 0 ? 'selected' : ''}}" bindtap="onNext"><text>下一条</text></view>
        <view class="action {{action === 1 ? 'selected' : ''}}" bindtap="onAdd"><text>添加</text></view>
        <view class="action {{action === 2 ? 'selected' : ''}}" bindtap="onSearch"><text>查找</text></view>
        <view class="action {{action === 3 ? 'selected' : ''}}" bindtap="onEdit"><text>更正</text></view>
        <view class="action {{action === 4 ? 'selected' : ''}}" bindtap="onDelete"><text>删除</text></view>
      </view>
      <text class="foot">摇头浏览/选择 · 点头执行 · 触控板也可用 · 双击返回</text>
    </view>
    <view ink:if="{{phase === 'edit'}}" class="panel form">
      <text class="heading">{{editingId ? '更正记录' : '添加记录'}}</text>
      <text class="sub">请自行填写实际位置并确认；建议不代表实际位置</text>
      <input class="input" value="{{name}}" placeholder="物品名称，如钥匙" maxLength="40" bindinput="onNameInput" />
      <input class="input" value="{{location}}" placeholder="具体位置，如书桌左侧抽屉" maxLength="100" bindinput="onLocationInput" />
      <text class="error">{{error}}</text>
      <view class="actions"><view class="button {{editAction === 0 ? 'selected' : ''}}" bindtap="onSave"><text>确认保存</text></view><view class="button quiet {{editAction === 1 ? 'selected' : ''}}" bindtap="onCancel"><text>取消</text></view></view>
      <text class="foot">键盘输入 · 滑动选择 · 单击确认 · 双击返回</text>
    </view>
    <view ink:if="{{phase === 'search'}}" class="panel form">
      <text class="heading">查找物品</text><text class="sub">名称或位置关键词</text>
      <input class="input" value="{{searchDraft}}" placeholder="输入关键词" maxLength="80" bindinput="onQueryInput" />
      <text class="sub">{{voiceNote}}</text>
      <view class="actions"><view class="button {{searchAction === 0 ? 'selected' : ''}}" bindtap="onVoiceSearch"><text>{{listening ? '正在听…' : '语音输入'}}</text></view></view>
      <view class="actions"><view class="button {{searchAction === 1 ? 'selected' : ''}}" bindtap="onSearchConfirm"><text>查找</text></view><view class="button {{searchAction === 2 ? 'selected' : ''}}" bindtap="onShowAll"><text>显示全部</text></view><view class="button {{searchAction === 3 ? 'selected' : ''}}" bindtap="onCancel"><text>取消</text></view></view>
      <text class="foot">滑动选择 · 单击执行；识别结果可修改后查找</text>
    </view>
    <view ink:if="{{phase === 'confirmDelete'}}" class="panel form">
      <text class="heading">删除这条记录？</text><text class="location">{{current.name}} · {{current.location}}</text>
      <text class="sub">仅删除本地文字记录，不能撤销</text><text class="error">{{error}}</text>
      <view class="actions"><view class="button {{deleteChoice === 0 ? 'selected' : ''}}" bindtap="onCancel"><text>取消</text></view><view class="button {{deleteChoice === 1 ? 'selected' : ''}}" bindtap="onConfirmDelete"><text>确认删除</text></view></view>
      <text class="foot">摇头切换 · 点头确认；默认取消，明确选择确认删除后才会删除</text>
    </view>
  </view>
</page>

<style>
.page-root { width: 480px; height: 352px; box-sizing: border-box; background-color: #000000; padding: 12px 16px; display: flex; flex-direction: column; }
.header { height: 32px; display: flex; flex-direction: row; align-items: center; justify-content: space-between; border-bottom: 1px solid rgba(64,255,94,0.3); }
.eyebrow { color: rgba(64,255,94,0.65); font-size: 10px; }
.title { color: #40ff5e; font-size: 17px; font-weight: 500; }
.body { flex: 1 1 auto; display: flex; flex-direction: column; justify-content: center; }
.panel { background-color: rgba(64,255,94,0.06); border: 1px solid rgba(64,255,94,0.45); padding: 12px 16px; }
.memory-card { min-height: 145px; border-left: 4px solid #40ff5e; animation: card-enter 400ms ease-out; }
.card-top { display: flex; flex-direction: row; align-items: center; justify-content: space-between; }
.beacon { color: #40ff5e; font-size: 18px; animation: beacon-pulse 1600ms ease-in-out infinite; }
.heading { display: block; font-size: 20px; color: #40ff5e; }
.item-name { display: block; font-size: 24px; color: #40ff5e; margin-top: 4px; }
.location { display: block; font-size: 16px; color: rgba(64,255,94,0.8); margin-top: 6px; }
.sub { display: block; color: rgba(64,255,94,0.6); font-size: 11px; margin-top: 6px; }
.error { display: block; color: #40ff5e; font-size: 12px; }
.actions { display: flex; flex-direction: row; gap: 5px; margin-top: 10px; }
.action, .button { background-color: rgba(64,255,94,0.05); color: #40ff5e; border: 1px solid rgba(64,255,94,0.35); padding: 8px; font-size: 12px; }
.selected { background-color: rgba(64,255,94,0.24); border-color: #40ff5e; }
.quiet { background-color: rgba(64,255,94,0.05); }
.input { height: 30px; margin-top: 7px; padding: 3px 8px; background-color: rgba(64,255,94,0.06); color: #40ff5e; border: 1px solid rgba(64,255,94,0.5); font-size: 14px; }
.form { margin-top: 12px; }
.foot { display: block; color: rgba(64,255,94,0.55); font-size: 10px; margin-top: 8px; }
@keyframes card-enter { from { opacity: 0; transform: translate(18px, 0); } to { opacity: 1; transform: translate(0, 0); } }
@keyframes beacon-pulse { from { opacity: 0.35; transform: scale(0.8); } 50% { opacity: 1; transform: scale(1.15); } to { opacity: 0.35; transform: scale(0.8); } }
</style>
