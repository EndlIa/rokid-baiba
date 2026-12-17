<script def>
{"navigationBarTitleText":"房间布局"}
</script>
<script setup>
import { createFeaturePage } from '../../utils/featurePage.js'
export default {
  ...createFeaturePage('room', ['腾出活动空间', '优化日常动线', '划分功能区域']),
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
    <view class="header"><text class="brand">摆摆  /  房间布局</text><text class="micro">SPACE CONCEPT LAB</text></view><view class="line"></view>
    <view class="stage" ink:if="{{phase === 'ready'}}"><view class="copy"><text class="overline">IMAGINE THE SPACE</text><text class="hero">换个方式看房间</text><text class="body">选择一个目标，拍下需要调整的区域。摆摆会根据可见内容构思布局。</text><view class="selector"><text bindtap="onGoalLeft">‹</text><text class="goal">{{goal}}</text><text bindtap="onGoalRight">›</text></view></view><view class="blueprint"><view class="tile a"></view><view class="tile b"></view><view class="tile c"></view><text class="blueprint-label">CONCEPT</text></view></view>
    <view class="stage" ink:if="{{phase === 'capturing' || phase === 'analyzing'}}"><view class="copy"><text class="overline">CONCEPT GENERATION</text><text class="hero">{{phase === 'capturing' ? '正在拍照' : '正在构思方案'}}</text><text class="body">仅分析本次照片。网格是等待动画，不代表实测或实时扫描。</text></view><view class="blueprint"><view class="tile a"></view><view class="tile b"></view><view class="tile c"></view><text class="blueprint-label">{{pulse + 1}} / 4</text></view></view>
    <view class="stage" ink:if="{{phase === 'result'}}"><view class="copy"><text class="overline">概念方案  {{index + 1}} / {{total}}</text><text class="hero">{{title}}</text><text class="body">{{detail}}</text><text class="small" ink:if="{{uncertainty}}">待确认：{{uncertainty}}</text><text class="small" ink:if="{{headFeedback}}">{{headFeedback}}</text><text class="small">概念示意非比例图；请实地核对尺寸、通道及安全。</text></view><view class="map"><canvas id="roomCanvas" width="190" height="140" class="map-canvas"></canvas><text class="small">{{roomCanvasError ? '图示不可用，请参考文字方案' : '物品相对位置 · 非实测'}}</text></view></view>
    <view class="stage" ink:if="{{phase === 'error' || phase === 'empty' || phase === 'done'}}"><view class="copy"><text class="overline">{{phase === 'error' ? errorStage : 'SPACE CONCEPT'}}</text><text class="hero">{{phase === 'error' ? '分析未完成' : phase === 'empty' ? '暂时无法构思' : '方案查看完毕'}}</text><text class="body">{{phase === 'error' ? errorMsg : phase === 'empty' ? uncertainty : '概念图不代表实测，调整前请核对现场。'}}</text></view></view>
    <view class="line"></view><view class="actions"><view class="button minor" ink:if="{{phase === 'result' && index > 0}}" bindtap="onPrevious"><text>上一方案</text></view><view class="button minor" ink:if="{{phase === 'done'}}" bindtap="onRestart"><text>再看一次</text></view><view class="button" bindtap="onPrimary" ink:if="{{phase !== 'done'}}"><text>{{phase === 'ready' ? '确认拍照' : phase === 'error' ? '重试拍照' : phase === 'empty' ? '重新选择' : phase === 'result' ? '下一方案 / 完成' : '请稍候'}}</text></view><view class="button" ink:if="{{phase === 'done'}}" bindtap="onBack"><text>返回</text></view><view class="button minor" ink:if="{{phase === 'result'}}" bindtap="onNext"><text>切换</text></view></view><text class="hint">滑动切换 · 单击确认 · 双击返回</text>
  </view>
</page>
<style>
.root { width:480px; height:352px; background-color:#000; padding:12px 16px; box-sizing:border-box; display:flex; flex-direction:column; }.header { height:26px; display:flex; flex-direction:row; justify-content:space-between; align-items:center; }.brand { font-size:14px; color:#40ff5e; }.micro,.overline { font-size:10px; color:rgba(64,255,94,0.55); }.line { height:1px; background-color:rgba(64,255,94,0.25); }
.stage { flex:1 1 auto; min-height:0; display:flex; flex-direction:row; align-items:center; }.copy { flex:1 1 0; min-width:0; display:flex; flex-direction:column; padding-right:12px; }.hero { font-size:21px; color:#40ff5e; margin:7px 0; }.body { font-size:13px; line-height:19px; color:rgba(64,255,94,0.8); }.small { font-size:10px; line-height:14px; color:rgba(64,255,94,0.55); margin-top:6px; }.selector { margin-top:12px; display:flex; flex-direction:row; justify-content:space-around; border:1px solid rgba(64,255,94,0.6); padding:5px; color:#40ff5e; }.goal { font-size:14px; color:#40ff5e; }
.blueprint { position:relative; width:160px; height:145px; border:1px solid rgba(64,255,94,0.5); transform:skew(-10deg); display:flex; align-items:center; justify-content:center; }.tile { position:absolute; border:1px solid #40ff5e; background-color:rgba(64,255,94,0.1); animation:tiles 2s ease-in-out infinite; }.a { width:60px; height:30px; left:12px; top:15px; }.b { width:46px; height:48px; right:12px; top:25px; }.c { width:80px; height:22px; left:25px; bottom:20px; }.blueprint-label { color:#40ff5e; font-size:10px; }.map { width:190px; display:flex; flex-direction:column; align-items:center; animation:arrive 400ms ease-out; }.map-canvas { width:190px; height:140px; border:1px solid rgba(64,255,94,0.5); }
.actions { height:42px; display:flex; flex-direction:row; gap:8px; align-items:center; }.button { flex:1 1 0; height:30px; border:1px solid #40ff5e; display:flex; align-items:center; justify-content:center; color:#40ff5e; font-size:12px; }.minor { flex:0 0 70px; border-color:rgba(64,255,94,0.4); }.hint { height:18px; font-size:10px; color:rgba(64,255,94,0.48); }
@keyframes tiles { from { opacity:0.4; transform:translate(0,0); } 50% { opacity:1; transform:translate(3px,-3px); } to { opacity:0.4; transform:translate(0,0); } } @keyframes arrive { from { opacity:0; transform:translate(12px,0); } to { opacity:1; transform:translate(0,0); } }
</style>
