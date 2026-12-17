<script def>
{"navigationBarTitleText":"舒适办公"}
</script>
<script setup>
import { createFeaturePage } from '../../utils/featurePage.js'
export default {
  ...createFeaturePage('ergonomics', ['电脑办公', '阅读学习', '创作绘图']),
  onPrimary() { this._primary() },
  onPrevious() { this._previous() },
  onNext() { this._next() },
  onGoalLeft() { this._move(-1) },
  onGoalRight() { this._move(1) },
  onRestart() { this._restart() },
  onBack() { this._back() }
}
</script>
<page>
  <view class="root">
    <view class="header"><text class="brand">摆摆  /  舒适办公</text><text class="micro">DESK CHECK  ·  01</text></view>
    <view class="line"></view>
    <view class="stage" ink:if="{{phase === 'ready'}}">
      <view class="copy"><text class="overline">WORKSPACE WELLBEING</text><text class="hero">给桌面做个体检</text><text class="body">选择使用场景，看向桌面拍照。摆摆会检查可见设备，并提示需要你确认的细节。</text><view class="selector"><text bindtap="onGoalLeft">‹</text><text class="goal">{{goal}}</text><text bindtap="onGoalRight">›</text></view></view>
      <view class="radar"><view class="ring outer"></view><view class="ring inner"></view><view class="cross"></view><text class="radar-label">DESK</text></view>
    </view>
    <view class="stage" ink:if="{{phase === 'capturing' || phase === 'analyzing'}}"><view class="copy"><text class="overline">PHOTO ANALYSIS</text><text class="hero">{{phase === 'capturing' ? '正在拍照' : '正在分析桌面'}}</text><text class="body">画面仅用于本次分析。动画是等待提示，不代表实时扫描。</text></view><view class="radar"><view class="ring outer"></view><view class="ring inner"></view><view class="sweep"></view><text class="radar-label">{{pulse + 1}} / 4</text></view></view>
    <view class="stage" ink:if="{{phase === 'result'}}"><view class="copy"><text class="overline">观察  {{index + 1}} / {{total}}</text><text class="hero">{{title}}</text><text class="body">{{detail}}</text><text class="small" ink:if="{{uncertainty}}">待确认：{{uncertainty}}</text><text class="small">非医疗判断，不适请咨询专业人员。</text><text class="small" ink:if="{{headFeedback}}">{{headFeedback}}</text></view><view class="report"><text class="report-tag">CHECK</text><text class="report-number">0{{index + 1}}</text><view class="bar"></view><text class="small">逐项查看建议</text></view></view>
    <view class="stage" ink:if="{{phase === 'error' || phase === 'empty' || phase === 'done'}}"><view class="copy"><text class="overline">{{phase === 'error' ? errorStage : 'DESK CHECK'}}</text><text class="hero">{{phase === 'error' ? '分析未完成' : phase === 'empty' ? '暂时无法判断' : '体检完成'}}</text><text class="body">{{phase === 'error' ? errorMsg : phase === 'empty' ? uncertainty : '根据自己的感受调整，需要时可重新拍照。'}}</text></view></view>
    <view class="line"></view><view class="actions"><view class="button minor" ink:if="{{phase === 'result' && index > 0}}" bindtap="onPrevious"><text>上一项</text></view><view class="button minor" ink:if="{{phase === 'done'}}" bindtap="onRestart"><text>再看一次</text></view><view class="button" bindtap="onPrimary" ink:if="{{phase !== 'done'}}"><text>{{phase === 'ready' ? '确认拍照' : phase === 'error' ? '重试拍照' : phase === 'empty' ? '重新选择' : phase === 'result' ? '下一项' : '请稍候'}}</text></view><view class="button" ink:if="{{phase === 'done'}}" bindtap="onBack"><text>返回</text></view><view class="button minor" ink:if="{{phase === 'result'}}" bindtap="onNext"><text>切换</text></view></view>
    <text class="hint">滑动切换 · 单击确认 · 双击返回</text>
  </view>
</page>
<style>
.root { width:480px; height:352px; background-color:#000000; padding:12px 16px; box-sizing:border-box; display:flex; flex-direction:column; }
.header { height:26px; display:flex; flex-direction:row; justify-content:space-between; align-items:center; }.brand { font-size:14px; color:#40ff5e; }.micro,.overline { font-size:10px; color:rgba(64,255,94,0.55); }.line { height:1px; background-color:rgba(64,255,94,0.28); }
.stage { flex:1 1 auto; min-height:0; display:flex; flex-direction:row; align-items:center; }.copy { flex:1 1 0; min-width:0; padding-right:14px; display:flex; flex-direction:column; }.hero { font-size:22px; color:#40ff5e; margin:7px 0; }.body { font-size:13px; line-height:19px; color:rgba(64,255,94,0.8); }.small { font-size:10px; line-height:14px; color:rgba(64,255,94,0.55); margin-top:6px; }.selector { margin-top:12px; display:flex; flex-direction:row; justify-content:space-around; border:1px solid rgba(64,255,94,0.6); padding:5px; color:#40ff5e; }.goal { font-size:14px; color:#40ff5e; }
.radar { position:relative; width:150px; height:150px; display:flex; justify-content:center; align-items:center; }.ring { position:absolute; border:1px solid rgba(64,255,94,0.45); border-radius:50%; }.outer { width:140px; height:140px; animation:pulse 2s ease-in-out infinite; }.inner { width:90px; height:90px; }.cross { position:absolute; width:50px; height:50px; border:1px solid #40ff5e; transform:rotate(45deg); }.radar-label { color:#40ff5e; font-size:12px; }.sweep { position:absolute; width:100px; height:2px; background-color:#40ff5e; animation:spin 2s linear infinite; }.report { width:145px; height:145px; border:1px solid rgba(64,255,94,0.5); display:flex; flex-direction:column; align-items:center; justify-content:center; animation:arrive 400ms ease-out; }.report-tag { font-size:10px; color:rgba(64,255,94,0.55); }.report-number { font-size:52px; color:#40ff5e; }.bar { height:2px; width:95px; background-color:#40ff5e; }
.actions { height:42px; display:flex; flex-direction:row; gap:8px; align-items:center; }.button { flex:1 1 0; height:30px; border:1px solid #40ff5e; display:flex; align-items:center; justify-content:center; color:#40ff5e; font-size:12px; }.minor { flex:0 0 70px; border-color:rgba(64,255,94,0.4); }.hint { height:18px; font-size:10px; color:rgba(64,255,94,0.48); }
@keyframes pulse { from { opacity:0.4; transform:scale(0.92); } 50% { opacity:1; transform:scale(1); } to { opacity:0.4; transform:scale(0.92); } } @keyframes spin { from { transform:rotate(0deg); } to { transform:rotate(360deg); } } @keyframes arrive { from { opacity:0; transform:translate(12px,0); } to { opacity:1; transform:translate(0,0); } }
</style>
